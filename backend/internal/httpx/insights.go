package httpx

import (
	"log/slog"
	"net/http"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"fleetpulse/backend/internal/insights"
)

// InsightsHandler serves GET /api/v1/insights[?vehicle_id=].
type InsightsHandler struct{ Pool *pgxpool.Pool }

// ServeHTTP lists the insights.
func (h *InsightsHandler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	var id uuid.UUID
	if q := r.URL.Query().Get("vehicle_id"); q != "" {
		var err error
		if id, err = uuid.Parse(q); err != nil {
			writeProblem(w, http.StatusBadRequest, "vehicle_id")
			return
		}
	}
	out, err := insights.List(r.Context(), h.Pool, id)
	if err != nil {
		slog.Error("insights", "err", err)
		writeProblem(w, http.StatusInternalServerError, "storage failure")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"insights": out})
}
