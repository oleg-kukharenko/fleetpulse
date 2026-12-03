package httpx

import (
	"log/slog"
	"net/http"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"fleetpulse/backend/internal/live"
	"fleetpulse/backend/internal/store"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

// FleetHandler serves the fleet read API.
type FleetHandler struct {
	Pool            *pgxpool.Pool
	OnlineThreshold time.Duration
	Now             func() time.Time
}

type position struct {
	Lat       float64  `json:"lat"`
	Lon       float64  `json:"lon"`
	SpeedMps  *float32 `json:"speed_mps,omitempty"`
	Simulated bool     `json:"simulated"`
}

type vehicle struct {
	ID          uuid.UUID  `json:"id"`
	Name        string     `json:"name"`
	DeviceID    string     `json:"device_id"`
	Plate       *string    `json:"license_plate,omitempty"`
	VIN         *string    `json:"vin,omitempty"` // from the bus adapter (J1939 VI)
	IsSimulated bool       `json:"is_simulated"`
	Online      bool       `json:"online"`
	LastSeenAt  *time.Time `json:"last_seen_at,omitempty"`
	Link        *string    `json:"link,omitempty"`      // phone | lte: the channel of the last upload
	DriverID    *uuid.UUID `json:"driver_id,omitempty"` // driver of the latest summary
	DriverName  *string    `json:"driver_name,omitempty"`
	Ignition    *bool      `json:"ignition,omitempty"`
	TripState   string     `json:"trip_state,omitempty"`
	Calibrated  *bool      `json:"calibrated,omitempty"`
	DemoMode    *bool      `json:"demo_mode,omitempty"`
	Position    *position  `json:"position,omitempty"`
	Bus         *live.Bus  `json:"bus,omitempty"` // latest summary's vehicle bus data (adapter)
}

// Vehicles serves GET /api/v1/vehicles.
func (h *FleetHandler) Vehicles(w http.ResponseWriter, r *http.Request) {
	rows, err := store.New(h.Pool).ListVehicles(r.Context())
	if err != nil {
		slog.Error("list vehicles", "err", err)
		writeProblem(w, http.StatusInternalServerError, "storage failure")
		return
	}
	now := h.Now()
	out := make([]vehicle, 0, len(rows))
	for _, v := range rows {
		item := vehicle{
			ID: v.ID, Name: v.Name, DeviceID: v.DeviceID, Plate: v.LicensePlate, VIN: v.Vin, IsSimulated: v.IsSimulated,
			LastSeenAt: v.LastSeenAt, Link: v.Link, DriverID: v.DriverID, DriverName: v.DriverName, Online: v.LastSeenAt != nil && now.Sub(*v.LastSeenAt) < h.OnlineThreshold,
			Ignition: v.Ignition, Calibrated: v.Calibrated, DemoMode: v.DemoMode,
		}
		if v.TripState != nil {
			item.TripState = fpv1.TripState(*v.TripState).String()
		}
		if v.BusFramesPerS != nil {
			item.Bus = &live.Bus{
				EngineRPM: v.BusEngineRpm, SpeedKmh: v.BusSpeedKmh, CoolantC: v.BusCoolantC,
				FuelRateLph: v.BusFuelRateLph, EngineHours: v.BusEngineHours, FuelUsedL: v.BusFuelUsedL,
				OdometerKm: v.BusOdometerKm, FramesPerS: v.BusFramesPerS,
				ActiveDTCs: v.BusActiveDtcs, DM1Lamps: v.BusDm1Lamps,
			}
		}
		if v.Lat != nil && v.Lon != nil {
			item.Position = &position{Lat: *v.Lat, Lon: *v.Lon, SpeedMps: v.SpeedMps,
				Simulated: v.GpsSimulated != nil && *v.GpsSimulated}
		}
		out = append(out, item)
	}
	writeJSON(w, http.StatusOK, map[string]any{"vehicles": out})
}

// Health is the liveness probe.
func Health(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

// Ready is the readiness probe: the database answers.
func (h *FleetHandler) Ready(w http.ResponseWriter, r *http.Request) {
	if err := h.Pool.Ping(r.Context()); err != nil {
		writeProblem(w, http.StatusServiceUnavailable, "database unavailable")
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "ready"})
}
