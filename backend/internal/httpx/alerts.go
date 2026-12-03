package httpx

import (
	"errors"
	"log/slog"
	"net/http"
	"strconv"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"golang.org/x/crypto/bcrypt"

	"fleetpulse/backend/internal/config"
	"fleetpulse/backend/internal/notify"
	"fleetpulse/backend/internal/store"
)

// AdminHeader carries the admin password for write actions until the
// cookie session of P1 (spec §8.8 Auth).
const AdminHeader = "X-Admin-Password"

// AlertsHandler serves the alert list and acknowledgements.
type AlertsHandler struct {
	Pool         *pgxpool.Pool
	AdminHash    string
	RequireAdmin bool     // alerts.ack_requires_admin
	Tokens       []string // gateway tokens: the driver app acknowledges too
	MaxRows      int32
	Rules        map[string]config.AlertRule // texts of each rule by name
	Notify       *notify.Dispatcher
}

// admin checks the admin password against the bcrypt hash from the environment.
func (h *AlertsHandler) admin(r *http.Request) bool { return adminOK(r, h.AdminHash) }

// adminOK checks the X-Admin-Password header against the bcrypt hash.
func adminOK(r *http.Request, hash string) bool {
	pw := r.Header.Get(AdminHeader)
	return pw != "" && bcrypt.CompareHashAndPassword([]byte(hash), []byte(pw)) == nil
}

// List serves GET /api/v1/alerts?open=1.
func (h *AlertsHandler) List(w http.ResponseWriter, r *http.Request) {
	open, _ := strconv.ParseBool(r.URL.Query().Get("open"))
	rows, err := store.New(h.Pool).ListAlerts(r.Context(), store.ListAlertsParams{OpenOnly: open, MaxRows: h.MaxRows})
	if err != nil {
		slog.Error("alerts", "err", err)
		writeProblem(w, http.StatusInternalServerError, "storage failure")
		return
	}
	out := make([]notify.Alert, 0, len(rows))
	for _, a := range rows {
		out = append(out, notify.Alert{ID: a.ID, CreatedAt: a.CreatedAt, VehicleID: a.VehicleID, DeviceID: a.DeviceID,
			IsSimulated: a.IsSimulated, EventID: a.EventID, Rule: a.Rule, Severity: a.Severity, Message: a.Message,
			AckedAt: a.AckedAt, VehicleName: a.VehicleName, LicensePlate: a.LicensePlate, ClosedReason: deref(a.ClosedReason),
			Title: h.Rules[a.Rule].Title, Description: h.Rules[a.Rule].Description,
			Recommendation: h.Rules[a.Rule].Recommendation})
	}
	writeJSON(w, http.StatusOK, map[string]any{"alerts": out})
}

// Ack serves POST /api/v1/alerts/{id}/ack (the admin password or the driver
// app's gateway token); repeating it is harmless.
func (h *AlertsHandler) Ack(w http.ResponseWriter, r *http.Request) {
	if h.RequireAdmin && !h.admin(r) && !tokenOK(r, h.Tokens) {
		writeProblem(w, http.StatusUnauthorized, "admin password required")
		return
	}
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		writeProblem(w, http.StatusBadRequest, "alert id")
		return
	}
	row, err := store.New(h.Pool).AckAlert(r.Context(), id)
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		writeJSON(w, http.StatusOK, map[string]any{"id": id, "already_acked": true})
		return
	case err != nil:
		slog.Error("ack", "err", err)
		writeProblem(w, http.StatusInternalServerError, "storage failure")
		return
	}
	h.Notify.Update(r.Context(), notify.Alert{ID: row.ID, AckedAt: row.AckedAt})
	writeJSON(w, http.StatusOK, map[string]any{"id": row.ID, "acked_at": row.AckedAt})
}

func deref(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}
