package httpx

import (
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"fleetpulse/backend/internal/config"
	"fleetpulse/backend/internal/drivers"
	"fleetpulse/backend/internal/store"
)

// DriversHandler serves the drivers: the leaderboard and cards (guest), sign-in
// and photos from the app (gateway token).
type DriversHandler struct {
	Pool           *pgxpool.Pool
	Tokens         []string // gateway tokens: the app registers drivers and uploads photos
	MinPhoneDigits int
	MaxPhotoBytes  int64
	Scoring        config.Scoring
	Drivers        config.Drivers
	Now            func() time.Time
}

// List serves the leaderboard.
func (h *DriversHandler) List(w http.ResponseWriter, r *http.Request) {
	board, err := drivers.Leaderboard(r.Context(), h.Pool, h.Scoring, h.Drivers, h.Now())
	if err != nil {
		slog.Error("drivers", "err", err)
		writeProblem(w, http.StatusInternalServerError, "storage failure")
		return
	}
	writeJSON(w, http.StatusOK, board)
}

// Photo serves GET /api/v1/drivers/{id}/photo (404 when the driver has none).
func (h *DriversHandler) Photo(w http.ResponseWriter, r *http.Request) {
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		writeProblem(w, http.StatusBadRequest, "id")
		return
	}
	path, err := drivers.Photo(r.Context(), h.Pool, h.Drivers.PhotosDir, id)
	if err != nil || path == "" {
		writeProblem(w, http.StatusNotFound, "no photo")
		return
	}
	w.Header().Set("Cache-Control", "public, max-age=3600")
	http.ServeFile(w, r, path)
}

// Register serves POST /api/v1/drivers/register (gateway token): the app
// signs a driver in with {"phone", "name"}; a known phone keeps its driver
// and takes the new name. Returns the driver (id for the batches).
func (h *DriversHandler) Register(w http.ResponseWriter, r *http.Request) {
	if !tokenOK(r, h.Tokens) {
		writeProblem(w, http.StatusUnauthorized, "gateway token required")
		return
	}
	var body struct {
		Phone string `json:"phone"`
		Name  string `json:"name"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 4096)).Decode(&body); err != nil {
		writeProblem(w, http.StatusBadRequest, "body")
		return
	}
	phone, name := drivers.NormalizePhone(body.Phone), strings.TrimSpace(body.Name)
	if len(phone) < h.MinPhoneDigits || name == "" {
		writeProblem(w, http.StatusBadRequest, "phone and name are required")
		return
	}
	d, err := store.New(h.Pool).RegisterDriver(r.Context(), store.RegisterDriverParams{Phone: &phone, Name: name})
	if err != nil {
		slog.Error("register driver", "err", err)
		writeProblem(w, http.StatusInternalServerError, "storage failure")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"id": d.ID, "phone": d.Phone, "name": d.Name, "has_photo": d.Photo != nil})
}

// UploadPhoto serves PUT /api/v1/drivers/{id}/photo (gateway token): a JPEG
// or PNG from the app, at most MaxPhotoBytes.
func (h *DriversHandler) UploadPhoto(w http.ResponseWriter, r *http.Request) {
	if !tokenOK(r, h.Tokens) {
		writeProblem(w, http.StatusUnauthorized, "gateway token required")
		return
	}
	id, err := uuid.Parse(chi.URLParam(r, "id"))
	if err != nil {
		writeProblem(w, http.StatusBadRequest, "id")
		return
	}
	raw, err := io.ReadAll(http.MaxBytesReader(w, r.Body, h.MaxPhotoBytes))
	if err != nil {
		writeProblem(w, http.StatusRequestEntityTooLarge, "photo too large")
		return
	}
	ext := map[string]string{"image/jpeg": ".jpg", "image/png": ".png"}[http.DetectContentType(raw)]
	if ext == "" {
		writeProblem(w, http.StatusUnsupportedMediaType, "JPEG or PNG")
		return
	}
	file := id.String() + ext
	if err := os.MkdirAll(h.Drivers.PhotosDir, 0o755); err != nil {
		slog.Error("photos dir", "err", err)
		writeProblem(w, http.StatusInternalServerError, "storage failure")
		return
	}
	tmp := filepath.Join(h.Drivers.PhotosDir, "."+file)
	if err := os.WriteFile(tmp, raw, 0o644); err != nil || os.Rename(tmp, filepath.Join(h.Drivers.PhotosDir, file)) != nil {
		slog.Error("save photo", "err", err)
		writeProblem(w, http.StatusInternalServerError, "storage failure")
		return
	}
	if err := store.New(h.Pool).SetDriverPhoto(r.Context(), store.SetDriverPhotoParams{ID: id, Photo: &file}); err != nil {
		writeProblem(w, http.StatusInternalServerError, "storage failure")
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
