package httpx

import (
	"log/slog"
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"

	"fleetpulse/backend/internal/live"
	"fleetpulse/backend/internal/store"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

// HistoryHandler serves the recent window of one vehicle (dashboard chart
// and map trail on selection; the live part comes over /api/v1/ws).
type HistoryHandler struct {
	FleetHandler
	MaxWindow time.Duration
	MaxRows   int32
}

// window parses {id} and ?since= (RFC 3339; default and lower bound: MaxWindow ago).
func (h *HistoryHandler) window(w http.ResponseWriter, r *http.Request) (uuid.UUID, time.Time, bool) {
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		writeProblem(w, http.StatusBadRequest, "vehicle id")
		return uuid.Nil, time.Time{}, false
	}
	floor := h.Now().Add(-h.MaxWindow)
	since := floor
	if q := r.URL.Query().Get("since"); q != "" {
		t, err := time.Parse(time.RFC3339Nano, q)
		if err != nil {
			writeProblem(w, http.StatusBadRequest, "since: RFC 3339 time")
			return uuid.Nil, time.Time{}, false
		}
		if t.After(floor) {
			since = t
		}
	}
	return id, since, true
}

// Summaries serves GET /api/v1/vehicles/{id}/summaries?since=.
func (h *HistoryHandler) Summaries(w http.ResponseWriter, r *http.Request) {
	id, since, ok := h.window(w, r)
	if !ok {
		return
	}
	rows, err := store.New(h.Pool).RecentSummaries(r.Context(),
		store.RecentSummariesParams{VehicleID: id, Since: since, MaxRows: h.MaxRows})
	if err != nil {
		slog.Error("summaries", "err", err)
		writeProblem(w, http.StatusInternalServerError, "storage failure")
		return
	}
	out := make([]live.Summary, 0, len(rows))
	for _, r := range rows {
		out = append(out, live.Summary{
			VehicleID: id, Time: r.Time, Lat: r.Lat, Lon: r.Lon,
			SpeedMps: val(r.SpeedMps), HeadingDeg: val(r.HeadingDeg), GPSSimulated: val(r.GpsSimulated),
			ALongMin: val(r.ALongMin), ALongMax: val(r.ALongMax), ALongMean: val(r.ALongMean),
			ALatMin: val(r.ALatMin), ALatMax: val(r.ALatMax), ALatMean: val(r.ALatMean), APeak: val(r.APeak),
			TripState: fpv1.TripState(val(r.TripState)).String(), Ignition: val(r.Ignition),
			Calibrated: val(r.Calibrated), DemoMode: val(r.DemoMode),
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{"summaries": out})
}

// Events serves GET /api/v1/vehicles/{id}/events?since=.
func (h *HistoryHandler) Events(w http.ResponseWriter, r *http.Request) {
	id, since, ok := h.window(w, r)
	if !ok {
		return
	}
	rows, err := store.New(h.Pool).RecentEvents(r.Context(),
		store.RecentEventsParams{VehicleID: id, Since: since, MaxRows: h.MaxRows})
	if err != nil {
		slog.Error("events", "err", err)
		writeProblem(w, http.StatusInternalServerError, "storage failure")
		return
	}
	out := make([]live.Event, 0, len(rows))
	for _, r := range rows {
		out = append(out, live.Event{ID: r.ID, VehicleID: id, Time: r.Time, Type: r.EventType, Severity: r.Severity,
			PeakG: val(r.PeakG), Injected: r.Injected})
	}
	writeJSON(w, http.StatusOK, map[string]any{"events": out})
}

// val reads a nullable column; NULL is the zero value.
func val[T any](p *T) T {
	var zero T
	if p == nil {
		return zero
	}
	return *p
}
