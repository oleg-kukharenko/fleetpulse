package ingest

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"fleetpulse/backend/internal/store"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

// Service stores batches. Every batch is one transaction.
type Service struct {
	pool         *pgxpool.Pool
	autoRegister bool
	now          func() time.Time
}

// NewService stores batches in pool; autoRegister creates unknown vehicles.
func NewService(pool *pgxpool.Pool, autoRegister bool) *Service {
	return &Service{pool: pool, autoRegister: autoRegister, now: time.Now}
}

// Result of a stored batch.
type Result struct {
	Ack          *fpv1.IngestAck
	VehicleID    uuid.UUID
	Driver       *uuid.UUID             // the batch's driver, if known
	NewEvents    []store.InsertEventRow // inserted now, not replays
	NewSummaries []StoredSummary        // inserted now, not replays
}

// StoredSummary is a summary with its resolved time.
type StoredSummary struct {
	Time    time.Time
	Summary *fpv1.Summary
}

// Ingest stores the batch; duplicates (replays) are ignored row by row.
func (s *Service) Ingest(ctx context.Context, b *fpv1.TelemetryBatch) (*Result, error) {
	if err := validate(b); err != nil {
		return nil, err
	}
	receivedAt := s.now()
	var res *Result
	err := pgx.BeginFunc(ctx, s.pool, func(tx pgx.Tx) error {
		q := store.New(tx)
		vehicle, err := s.vehicle(ctx, q, b)
		if err != nil {
			return err
		}
		driver, err := s.driver(ctx, q, b.DriverId)
		if err != nil {
			return err
		}
		offsets, err := s.anchors(ctx, q, vehicle, b, receivedAt.UnixMilli())
		if err != nil {
			return err
		}
		summaries, err := insertSummaries(ctx, q, vehicle, driver, b, offsets)
		if err != nil {
			return err
		}
		fresh, err := insertEvents(ctx, q, vehicle, driver, b, offsets)
		if err != nil {
			return err
		}
		link := Link(b.Gateway)
		if err := q.TouchVehicle(ctx, store.TouchVehicleParams{ID: vehicle, Link: &link}); err != nil {
			return err
		}
		if vin := latestVIN(b); vin != "" {
			if err := q.SetVehicleVIN(ctx, store.SetVehicleVINParams{ID: vehicle, Vin: &vin}); err != nil {
				return err
			}
		}
		res = &Result{Ack: ack(b), VehicleID: vehicle, Driver: driver, NewEvents: fresh, NewSummaries: summaries}
		return nil
	})
	return res, err
}

func (s *Service) vehicle(ctx context.Context, q *store.Queries, b *fpv1.TelemetryBatch) (uuid.UUID, error) {
	v, err := q.VehicleByDevice(ctx, b.DeviceId)
	if err == nil {
		return v.ID, nil
	}
	if !errors.Is(err, pgx.ErrNoRows) {
		return uuid.Nil, err
	}
	if !s.autoRegister {
		return uuid.Nil, fmt.Errorf("%w: %s", ErrUnknownDevice, b.DeviceId)
	}
	created, err := q.CreateVehicle(ctx, store.CreateVehicleParams{
		Name: b.DeviceId, DeviceID: b.DeviceId, IsSimulated: IsSimulator(b.Gateway),
	})
	return created.ID, err
}

// latestVIN is the VIN the bus adapter reported in the batch's newest summary
// that carries one ("" when none did).
func latestVIN(b *fpv1.TelemetryBatch) string {
	for i := len(b.Summaries) - 1; i >= 0; i-- {
		if vin := b.Summaries[i].GetVehicle().GetVin(); vin != "" {
			return vin
		}
	}
	return ""
}

// TelemetryBatch.gateway: the virtual fleet (spec §8.7) sends "simulator", or
// "simulator/lte" while its phone is gone; the module's own modem sends "lte";
// the driver app sends "app/<version>".
const (
	GatewaySimulator = "simulator"
	GatewayLTE       = "lte"
)

// The channel of an upload (vehicles.link).
const (
	LinkPhone = "phone"
	LinkLTE   = "lte"
)

// IsSimulator tells a batch of the virtual fleet.
func IsSimulator(gateway string) bool {
	return gateway == GatewaySimulator || strings.HasPrefix(gateway, GatewaySimulator+"/")
}

// Link is the channel a batch came over: the module's modem or the driver's phone.
func Link(gateway string) string {
	if gateway == GatewayLTE || strings.HasSuffix(gateway, "/"+GatewayLTE) {
		return LinkLTE
	}
	return LinkPhone
}

func (s *Service) driver(ctx context.Context, q *store.Queries, id string) (*uuid.UUID, error) {
	if id == "" {
		return nil, nil
	}
	d, err := uuid.Parse(id)
	if err != nil {
		return nil, fmt.Errorf("%w: driver_id", ErrInvalid)
	}
	ok, err := q.DriverExists(ctx, d)
	if err != nil || !ok {
		return nil, err // an unknown driver is not an error: the data still counts
	}
	return &d, nil
}

// anchors stores the candidates (first one wins) and returns the effective offsets.
func (s *Service) anchors(ctx context.Context, q *store.Queries, vehicle uuid.UUID, b *fpv1.TelemetryBatch,
	receivedAtMs int64) (map[uint32]int64, error) {
	cands := anchorCandidates(b, receivedAtMs)
	boots := make([]int64, 0, len(cands))
	for boot, a := range cands {
		boots = append(boots, int64(boot))
		if err := q.InsertClockAnchor(ctx, store.InsertClockAnchorParams{
			VehicleID: vehicle, SeqEpoch: int64(b.SeqEpoch), BootID: int64(boot), OffsetMs: a.offsetMs, Source: a.source,
		}); err != nil {
			return nil, err
		}
	}
	rows, err := q.ClockAnchors(ctx, store.ClockAnchorsParams{VehicleID: vehicle, SeqEpoch: int64(b.SeqEpoch), BootIds: boots})
	if err != nil {
		return nil, err
	}
	out := make(map[uint32]int64, len(rows))
	for _, r := range rows {
		out[uint32(r.BootID)] = r.OffsetMs
	}
	return out, nil
}

func at(uptimeMs uint64, offsetMs int64) time.Time {
	return time.UnixMilli(int64(uptimeMs) + offsetMs).UTC()
}

func ptr[T any](v T) *T { return &v }

func insertSummaries(ctx context.Context, q *store.Queries, vehicle uuid.UUID, driver *uuid.UUID,
	b *fpv1.TelemetryBatch, offsets map[uint32]int64) ([]StoredSummary, error) {
	if len(b.Summaries) == 0 {
		return nil, nil
	}
	params := make([]store.InsertSummaryParams, 0, len(b.Summaries))
	for _, s := range b.Summaries {
		p := store.InsertSummaryParams{
			Time: at(s.UptimeMs, offsets[s.BootId]), VehicleID: vehicle, SeqEpoch: int64(b.SeqEpoch),
			BootID: int64(s.BootId), SummarySeq: int64(s.Seq), DriverID: driver,
			WindowMs:  ptr(int32(s.WindowMs)),
			ALongMean: ptr(s.ALongMean), ALongMin: ptr(s.ALongMin), ALongMax: ptr(s.ALongMax),
			ALatMean: ptr(s.ALatMean), ALatMin: ptr(s.ALatMin), ALatMax: ptr(s.ALatMax),
			APeak: ptr(s.APeak), YawRateDps: ptr(s.YawRateDps), Samples: ptr(int32(s.Samples)),
			Ignition: ptr(s.Ignition), TripState: ptr(int16(s.TripState)), Calibrated: ptr(s.Calibrated),
			DemoMode: ptr(s.DemoMode), BatteryMv: ptr(int32(s.BatteryMv)), OutboxPending: ptr(int32(s.OutboxPending)),
		}
		if s.TripSeq != 0 {
			p.TripSeq = ptr(int64(s.TripSeq))
		}
		if v := s.Vehicle; v != nil {
			p.BusEngineRpm, p.BusSpeedKmh, p.BusCoolantC = v.EngineRpm, v.SpeedKmh, v.CoolantC
			p.BusFuelRateLph, p.BusEngineHours, p.BusFuelUsedL = v.FuelRateLph, v.EngineHours, v.FuelUsedL
			p.BusOdometerKm, p.BusFramesPerS = v.OdometerKm, ptr(int32(v.GetFramesPerS()))
			p.BusActiveDtcs, p.BusDm1Lamps = ptr(int16(v.GetActiveDtcs())), ptr(int16(v.GetDm1Lamps()))
		}
		if g := s.Gps; g != nil {
			p.Lat, p.Lon, p.AltM = ptr(g.Lat), ptr(g.Lon), ptr(g.AltM)
			p.SpeedMps, p.HeadingDeg, p.Hdop = ptr(g.SpeedMps), ptr(g.HeadingDeg), ptr(g.Hdop)
			p.Satellites, p.GpsSimulated = ptr(int16(g.Satellites)), ptr(g.Simulated)
		}
		params = append(params, p)
	}
	var fresh []StoredSummary
	var batchErr error
	q.InsertSummary(ctx, params).QueryRow(func(i int, row store.InsertSummaryRow, err error) {
		switch {
		case err == nil:
			fresh = append(fresh, StoredSummary{Time: row.Time, Summary: b.Summaries[i]})
		case errors.Is(err, pgx.ErrNoRows): // already stored: a replay
		case batchErr == nil:
			batchErr = err
		}
	})
	return fresh, batchErr
}

func insertEvents(ctx context.Context, q *store.Queries, vehicle uuid.UUID, driver *uuid.UUID,
	b *fpv1.TelemetryBatch, offsets map[uint32]int64) ([]store.InsertEventRow, error) {
	if len(b.Events) == 0 {
		return nil, nil
	}
	params := make([]store.InsertEventParams, 0, len(b.Events))
	for _, e := range b.Events {
		p := store.InsertEventParams{
			Time: at(e.UptimeMs, offsets[e.BootId]), VehicleID: vehicle, SeqEpoch: int64(e.SeqEpoch),
			DeviceSeq: int64(e.Seq), BootID: int64(e.BootId), DriverID: driver,
			EventType: e.Type.String(), Severity: e.Severity.String(),
			Injected: e.Injected, DemoMode: e.DemoMode,
		}
		if e.TripSeq != 0 {
			p.TripSeq = ptr(int64(e.TripSeq))
		}
		if e.PeakG != 0 {
			p.PeakG = ptr(e.PeakG)
		}
		if e.DurationMs != 0 {
			p.DurationMs = ptr(int32(e.DurationMs))
		}
		if e.Axis != fpv1.Axis_AXIS_UNSPECIFIED {
			p.Axis = ptr(e.Axis.String())
		}
		if e.Reason != "" {
			p.Reason = ptr(e.Reason)
		}
		if g := e.Gps; g != nil {
			p.Lat, p.Lon, p.SpeedMps = ptr(g.Lat), ptr(g.Lon), ptr(g.SpeedMps)
		}
		params = append(params, p)
	}
	var fresh []store.InsertEventRow
	var batchErr error
	q.InsertEvent(ctx, params).QueryRow(func(_ int, row store.InsertEventRow, err error) {
		switch {
		case err == nil:
			fresh = append(fresh, row)
		case errors.Is(err, pgx.ErrNoRows): // already stored: a replay
		case batchErr == nil:
			batchErr = err
		}
	})
	return fresh, batchErr
}
