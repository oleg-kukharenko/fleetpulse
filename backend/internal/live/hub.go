// Package live fans stored data out to dashboards over WebSocket
// (spec §8.2 /api/v1/ws): every summary and new event, as JSON, right after
// the ingest transaction commits.
package live

import (
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"sync"
	"time"

	"github.com/coder/websocket"
	"github.com/google/uuid"

	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

// Message is one WebSocket frame: {"type": "...", "data": {...}}.
type Message struct {
	Type string `json:"type"`
	Data any    `json:"data"`
}

// Summary is the live view of one summary (map position + IMU window).
type Summary struct {
	VehicleID    uuid.UUID  `json:"vehicle_id"`
	Time         time.Time  `json:"time"`
	Lat          *float64   `json:"lat,omitempty"`
	Lon          *float64   `json:"lon,omitempty"`
	SpeedMps     float32    `json:"speed_mps"`
	HeadingDeg   float32    `json:"heading_deg"`
	GPSSimulated bool       `json:"gps_simulated"`
	ALongMin     float32    `json:"a_long_min"`
	ALongMax     float32    `json:"a_long_max"`
	ALongMean    float32    `json:"a_long_mean"`
	ALatMin      float32    `json:"a_lat_min"`
	ALatMax      float32    `json:"a_lat_max"`
	ALatMean     float32    `json:"a_lat_mean"`
	APeak        float32    `json:"a_peak"`
	TripState    string     `json:"trip_state"`
	Ignition     bool       `json:"ignition"`
	Calibrated   bool       `json:"calibrated"`
	DemoMode     bool       `json:"demo_mode"`
	Bus          *Bus       `json:"bus,omitempty"`
	Link         string     `json:"link,omitempty"`      // phone | lte: the channel of the batch
	DriverID     *uuid.UUID `json:"driver_id,omitempty"` // who drives (the app's or the simulator's choice)
}

// Bus is the vehicle bus data of a summary from the bus adapter (spec §6.14):
// only the values the bus reported.
type Bus struct {
	EngineRPM   *float32 `json:"engine_rpm,omitempty"`
	SpeedKmh    *float32 `json:"speed_kmh,omitempty"`
	CoolantC    *float32 `json:"coolant_c,omitempty"`
	FuelRateLph *float32 `json:"fuel_rate_lph,omitempty"`
	EngineHours *float32 `json:"engine_hours,omitempty"`
	FuelUsedL   *float32 `json:"fuel_used_l,omitempty"`
	OdometerKm  *float32 `json:"odometer_km,omitempty"`
	FramesPerS  *int32   `json:"frames_per_s,omitempty"`
	ActiveDTCs  *int16   `json:"active_dtcs,omitempty"` // DM1 codes now
	DM1Lamps    *int16   `json:"dm1_lamps,omitempty"`   // MIL 7-6, red stop 5-4, amber 3-2, protect 1-0
	VIN         string   `json:"vin,omitempty"`
}

// NewBus converts the adapter data of a summary; nil without an adapter.
func NewBus(v *fpv1.VehicleData) *Bus {
	if v == nil {
		return nil
	}
	fps := int32(v.GetFramesPerS())
	dtcs, lamps := int16(v.GetActiveDtcs()), int16(v.GetDm1Lamps())
	return &Bus{
		EngineRPM: v.EngineRpm, SpeedKmh: v.SpeedKmh, CoolantC: v.CoolantC, FuelRateLph: v.FuelRateLph,
		EngineHours: v.EngineHours, FuelUsedL: v.FuelUsedL, OdometerKm: v.OdometerKm, FramesPerS: &fps,
		ActiveDTCs: &dtcs, DM1Lamps: &lamps, VIN: v.GetVin(),
	}
}

// Event is the live view of a new (not replayed) event.
type Event struct {
	ID        uuid.UUID `json:"id"`
	VehicleID uuid.UUID `json:"vehicle_id"`
	Time      time.Time `json:"time"`
	Type      string    `json:"type"`
	Severity  string    `json:"severity"`
	PeakG     float32   `json:"peak_g,omitempty"`
	Injected  bool      `json:"injected"`
}

// NewSummary converts a stored summary for the dashboards.
func NewSummary(vehicle uuid.UUID, at time.Time, s *fpv1.Summary) Summary {
	out := Summary{
		VehicleID: vehicle, Time: at,
		ALongMin: s.ALongMin, ALongMax: s.ALongMax, ALongMean: s.ALongMean,
		ALatMin: s.ALatMin, ALatMax: s.ALatMax, ALatMean: s.ALatMean, APeak: s.APeak,
		TripState: s.TripState.String(), Ignition: s.Ignition, Calibrated: s.Calibrated, DemoMode: s.DemoMode,
		Bus: NewBus(s.Vehicle),
	}
	if g := s.Gps; g != nil {
		out.Lat, out.Lon = &g.Lat, &g.Lon
		out.SpeedMps, out.HeadingDeg, out.GPSSimulated = g.SpeedMps, g.HeadingDeg, g.Simulated
	}
	return out
}

// Hub keeps the connected clients; a slow client loses frames, never blocks ingest.
type Hub struct {
	mu        sync.Mutex
	clients   map[chan []byte]struct{}
	queueLen  int
	writeWait time.Duration
}

// NewHub creates a hub: queueLen frames are buffered per client, writeWait bounds one write.
func NewHub(queueLen int, writeWait time.Duration) *Hub {
	return &Hub{clients: map[chan []byte]struct{}{}, queueLen: queueLen, writeWait: writeWait}
}

// Publish sends a message to every client (non-blocking).
func (h *Hub) Publish(m Message) {
	b, err := json.Marshal(m)
	if err != nil {
		slog.Error("live: encode", "err", err)
		return
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	for c := range h.clients {
		select {
		case c <- b:
		default: // the client is behind: drop this frame for it
		}
	}
}

// Clients is the number of connected dashboards.
func (h *Hub) Clients() int {
	h.mu.Lock()
	defer h.mu.Unlock()
	return len(h.clients)
}

// ServeHTTP upgrades GET /api/v1/ws and streams messages until the client goes.
func (h *Hub) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	conn, err := websocket.Accept(w, r, nil)
	if err != nil {
		return
	}
	c := make(chan []byte, h.queueLen)
	h.mu.Lock()
	h.clients[c] = struct{}{}
	h.mu.Unlock()
	defer func() {
		h.mu.Lock()
		delete(h.clients, c)
		h.mu.Unlock()
	}()
	ctx := conn.CloseRead(r.Context()) // dashboards only listen
	for {
		select {
		case <-ctx.Done():
			_ = conn.Close(websocket.StatusNormalClosure, "")
			return
		case b := <-c:
			wctx, cancel := context.WithTimeout(ctx, h.writeWait)
			err := conn.Write(wctx, websocket.MessageText, b)
			cancel()
			if err != nil {
				return
			}
		}
	}
}
