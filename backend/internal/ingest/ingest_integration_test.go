//go:build integration

// Integration tests against TimescaleDB (CI gate 45-integration provides
// DATABASE_URL): idempotency of ingest and the clock anchors of ADR 0003.
package ingest

import (
	"context"
	"errors"
	"os"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"google.golang.org/protobuf/proto"

	"fleetpulse/backend/internal/config"
	"fleetpulse/backend/internal/db"
	"fleetpulse/backend/internal/store"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

func pool(t *testing.T) *pgxpool.Pool {
	t.Helper()
	ctx := context.Background()
	p, err := pgxpool.New(ctx, os.Getenv("DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(p.Close)
	if err := db.Migrate(ctx, p); err != nil {
		t.Fatal(err)
	}
	// Only the storage policies are needed here; secrets get placeholders.
	cfg, err := config.LoadWith("../../../config", "", func(string) (string, bool) { return "test", true })
	if err != nil {
		t.Fatal(err)
	}
	if err := db.ApplyPolicies(ctx, p, cfg.Storage); err != nil {
		t.Fatal(err)
	}
	if _, err := p.Exec(ctx, `TRUNCATE insights, notifications, alerts, events, summaries, clock_anchors, trips, drivers, vehicles`); err != nil {
		t.Fatal(err)
	}
	return p
}

func counts(t *testing.T, p *pgxpool.Pool, r *Result) (summaries, events int64) {
	t.Helper()
	q := store.New(p)
	s, err := q.CountSummaries(context.Background(), r.VehicleID)
	if err != nil {
		t.Fatal(err)
	}
	e, err := q.CountEvents(context.Background(), r.VehicleID)
	if err != nil {
		t.Fatal(err)
	}
	return s, e
}

func TestRepeatedBatchCreatesNoDuplicates(t *testing.T) {
	p := pool(t)
	svc := NewService(p, true)
	ctx := context.Background()

	first, err := svc.Ingest(ctx, batch())
	if err != nil {
		t.Fatal(err)
	}
	if len(first.NewEvents) != 2 || first.Ack.AckedEventSeq != 8 || first.Ack.AckedSummarySeq != 11 {
		t.Fatalf("first: %d new events, ack %+v", len(first.NewEvents), first.Ack)
	}
	s1, e1 := counts(t, p, first)

	// A replay after a reconnect: same records, a new TIME_SYNC offset.
	again := batch()
	again.ClockOffsetMs += 37
	second, err := svc.Ingest(ctx, again)
	if err != nil {
		t.Fatal(err)
	}
	s2, e2 := counts(t, p, second)
	if s1 != 2 || e1 != 2 || s2 != s1 || e2 != e1 {
		t.Fatalf("rows: summaries %d -> %d, events %d -> %d", s1, s2, e1, e2)
	}
	if len(second.NewEvents) != 0 {
		t.Fatalf("replayed events reported as new: %d", len(second.NewEvents))
	}
	if !proto.Equal(first.Ack, second.Ack) {
		t.Fatalf("ack changed: %+v vs %+v", first.Ack, second.Ack)
	}
}

func TestAnchorKeepsTheFirstOffset(t *testing.T) {
	p := pool(t)
	svc := NewService(p, true)
	ctx := context.Background()
	b := batch()
	if _, err := svc.Ingest(ctx, b); err != nil {
		t.Fatal(err)
	}
	var t1 time.Time
	if err := p.QueryRow(ctx, `SELECT time FROM summaries WHERE summary_seq = 10`).Scan(&t1); err != nil {
		t.Fatal(err)
	}
	want := time.UnixMilli(int64(b.Summaries[0].UptimeMs) + b.ClockOffsetMs).UTC()
	if !t1.Equal(want) {
		t.Fatalf("time %v, want uptime + gateway offset %v", t1, want)
	}
	// A new summary of the same boot with another offset keeps the anchor.
	b2 := batch()
	b2.ClockOffsetMs += 5000
	b2.Summaries = []*fpv1.Summary{{Seq: 12, UptimeMs: 7000, BootId: 3}}
	b2.Events = nil
	if _, err := svc.Ingest(ctx, b2); err != nil {
		t.Fatal(err)
	}
	var t2 time.Time
	if err := p.QueryRow(ctx, `SELECT time FROM summaries WHERE summary_seq = 12`).Scan(&t2); err != nil {
		t.Fatal(err)
	}
	if got := t2.Sub(t1); got != 2*time.Second {
		t.Fatalf("12 - 10 = %v, want the uptime difference 2s", got)
	}
}

func TestUnknownDeviceWithoutAutoRegister(t *testing.T) {
	p := pool(t)
	_, err := NewService(p, false).Ingest(context.Background(), batch())
	if !errors.Is(err, ErrUnknownDevice) {
		t.Fatalf("err = %v", err)
	}
}

func TestSimulatorGatewayMarksTheVehicle(t *testing.T) {
	p := pool(t)
	b := batch()
	b.DeviceId, b.Gateway = "sim-01", GatewaySimulator
	if _, err := NewService(p, true).Ingest(context.Background(), b); err != nil {
		t.Fatal(err)
	}
	v, err := store.New(p).VehicleByDevice(context.Background(), "sim-01")
	if err != nil || !v.IsSimulated {
		t.Fatalf("sim-01: %+v %v", v, err)
	}
}

func TestBusAdapterDataIsStored(t *testing.T) {
	p := pool(t)
	ctx := context.Background()
	b := batch()
	b.Summaries[0].Vehicle = &fpv1.VehicleData{
		Bus: fpv1.VehicleBus_J1939, EngineRpm: proto.Float32(1200), EngineHours: proto.Float32(18734.35),
		OdometerKm: proto.Float32(812464.6), FramesPerS: 198, ActiveDtcs: 3, Dm1Lamps: 0x04,
		Vin: "NM0GE7SX6PA418230",
	}
	r, err := NewService(p, true).Ingest(ctx, b)
	if err != nil {
		t.Fatal(err)
	}
	var rpm, hours float32
	var coolant *float32
	var dtcs, lamps int16
	err = p.QueryRow(ctx, `SELECT bus_engine_rpm, bus_engine_hours, bus_coolant_c, bus_active_dtcs, bus_dm1_lamps
		FROM summaries WHERE summary_seq = $1`, b.Summaries[0].Seq).Scan(&rpm, &hours, &coolant, &dtcs, &lamps)
	if err != nil {
		t.Fatal(err)
	}
	if rpm != 1200 || hours != 18734.35 || coolant != nil || dtcs != 3 || lamps != 4 {
		t.Fatalf("rpm %v hours %v coolant %v dtcs %d lamps %d", rpm, hours, coolant, dtcs, lamps)
	}
	var vin *string
	if err := p.QueryRow(ctx, `SELECT vin FROM vehicles WHERE id = $1`, r.VehicleID).Scan(&vin); err != nil {
		t.Fatal(err)
	}
	if vin == nil || *vin != "NM0GE7SX6PA418230" {
		t.Fatalf("vin %v", vin)
	}
}
