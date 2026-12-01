package httpx

import (
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"

	"github.com/go-chi/chi/v5"
)

func TestReleases(t *testing.T) {
	dir := t.TempDir()
	h := &ReleasesHandler{Dir: dir}
	r := chi.NewRouter()
	r.Get("/version", h.Version)
	r.Get("/apk/{file}", h.APK)
	get := func(path string) int {
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, path, nil))
		return rec.Code
	}
	if c := get("/version"); c != http.StatusNotFound {
		t.Fatalf("no release: %d", c)
	}
	if err := os.WriteFile(filepath.Join(dir, "version.json"), []byte(`{"version":"0.1.0","build":12}`), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "fleetpulse-12.apk"), []byte("apk"), 0o644); err != nil {
		t.Fatal(err)
	}
	for path, want := range map[string]int{
		"/version":               http.StatusOK,
		"/apk/fleetpulse-12.apk": http.StatusOK,
		"/apk/missing.apk":       http.StatusNotFound,
		"/apk/..%2Fversion.json": http.StatusBadRequest,
		"/apk/version.json":      http.StatusBadRequest,
	} {
		if c := get(path); c != want {
			t.Errorf("%s: %d, want %d", path, c, want)
		}
	}
}
