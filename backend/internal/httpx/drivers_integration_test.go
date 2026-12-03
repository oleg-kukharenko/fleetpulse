//go:build integration

package httpx

import (
	"bytes"
	"context"
	"encoding/json"
	"image"
	"image/png"
	"net/http"
	"net/http/httptest"
	"os"
	"testing"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"fleetpulse/backend/internal/config"
	"fleetpulse/backend/internal/db"
)

// The app signs a driver in by phone, changes the name, uploads a photo; the
// board shows the driver with the photo.
func TestDriverSignInAndPhoto(t *testing.T) {
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, os.Getenv("DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	if err := db.Migrate(ctx, pool); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `TRUNCATE insights, notifications, alerts, events, summaries, clock_anchors, trips, drivers, vehicles`); err != nil {
		t.Fatal(err)
	}
	h := &DriversHandler{Pool: pool, Tokens: []string{"tok"}, MinPhoneDigits: 8, MaxPhotoBytes: 1 << 20, MaxRegisterBytes: 4096, Now: time.Now,
		Scoring: config.Scoring{PeriodDays: 30, PenaltyScale: 10, DriverHoursFloor: 1},
		Drivers: config.Drivers{PhotosDir: t.TempDir(), ActiveWindowMs: 300000, ShiftWindowMs: 3600000}}
	r := chi.NewRouter()
	r.Get("/drivers", h.List)
	r.Post("/drivers/register", h.Register)
	r.Get("/drivers/{id}/photo", h.Photo)
	r.Put("/drivers/{id}/photo", h.UploadPhoto)
	srv := httptest.NewServer(r)
	defer srv.Close()

	do := func(method, path, token string, body []byte) *http.Response {
		t.Helper()
		req, _ := http.NewRequest(method, srv.URL+path, bytes.NewReader(body))
		if token != "" {
			req.Header.Set("Authorization", "Bearer "+token)
		}
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		return resp
	}
	register := func(phone, name string) string {
		t.Helper()
		body, _ := json.Marshal(map[string]string{"phone": phone, "name": name})
		resp := do(http.MethodPost, "/drivers/register", "tok", body)
		defer func() { _ = resp.Body.Close() }()
		if resp.StatusCode != http.StatusOK {
			t.Fatalf("register: %s", resp.Status)
		}
		var d struct {
			ID string `json:"id"`
		}
		_ = json.NewDecoder(resp.Body).Decode(&d)
		return d.ID
	}
	if resp := do(http.MethodPost, "/drivers/register", "", []byte(`{}`)); resp.StatusCode != http.StatusUnauthorized {
		t.Fatalf("no token: %s", resp.Status)
	}
	id := register("+44 0744 000 001", "John Doe")
	if again := register("+440744000001", "John A. Doe"); again != id { // the same phone, written differently
		t.Fatalf("the same phone gave another driver: %s vs %s", again, id)
	}
	if resp := do(http.MethodGet, "/drivers/"+id+"/photo", "", nil); resp.StatusCode != http.StatusNotFound {
		t.Fatalf("photo before upload: %s", resp.Status)
	}
	var img bytes.Buffer
	_ = png.Encode(&img, image.NewRGBA(image.Rect(0, 0, 8, 8)))
	if resp := do(http.MethodPut, "/drivers/"+id+"/photo", "tok", img.Bytes()); resp.StatusCode != http.StatusNoContent {
		t.Fatalf("upload: %s", resp.Status)
	}
	if resp := do(http.MethodPut, "/drivers/"+id+"/photo", "tok", []byte("not an image")); resp.StatusCode != http.StatusUnsupportedMediaType {
		t.Fatalf("a text as a photo: %s", resp.Status)
	}
	if resp := do(http.MethodGet, "/drivers/"+id+"/photo", "", nil); resp.StatusCode != http.StatusOK ||
		resp.Header.Get("Content-Type") != "image/png" {
		t.Fatalf("photo: %s %s", resp.Status, resp.Header.Get("Content-Type"))
	}
	resp := do(http.MethodGet, "/drivers", "", nil)
	defer func() { _ = resp.Body.Close() }()
	var board struct {
		Drivers []struct {
			Name     string `json:"name"`
			HasPhoto bool   `json:"has_photo"`
			HiredOn  string `json:"hired_on"`
		} `json:"drivers"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&board)
	if len(board.Drivers) != 1 || board.Drivers[0].Name != "John A. Doe" || !board.Drivers[0].HasPhoto || board.Drivers[0].HiredOn == "" {
		t.Fatalf("board: %+v", board.Drivers)
	}
}
