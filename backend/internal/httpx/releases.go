package httpx

import (
	"encoding/json"
	"net/http"
	"os"
	"path/filepath"
	"regexp"

	"github.com/go-chi/chi/v5"
)

// ReleasesHandler serves the driver app's self-update (as in telemetry_poc):
// version.json of the latest APK and the APK itself, from one directory
// that tools/app.sh publish fills.
type ReleasesHandler struct {
	Dir string
}

var apkName = regexp.MustCompile(`^[A-Za-z0-9._-]+\.apk$`)

// Version serves GET /api/v1/app/version.
func (h *ReleasesHandler) Version(w http.ResponseWriter, _ *http.Request) {
	raw, err := os.ReadFile(filepath.Join(h.Dir, "version.json"))
	if err != nil {
		writeProblem(w, http.StatusNotFound, "no app release published")
		return
	}
	var v map[string]any
	if err := json.Unmarshal(raw, &v); err != nil {
		writeProblem(w, http.StatusInternalServerError, "version.json is not valid JSON")
		return
	}
	writeJSON(w, http.StatusOK, v)
}

// APK serves GET /api/v1/app/apk/{file}.
func (h *ReleasesHandler) APK(w http.ResponseWriter, r *http.Request) {
	name := chi.URLParam(r, "file")
	if !apkName.MatchString(name) {
		writeProblem(w, http.StatusBadRequest, "file name")
		return
	}
	path := filepath.Join(h.Dir, name)
	if _, err := os.Stat(path); err != nil {
		writeProblem(w, http.StatusNotFound, "no such APK")
		return
	}
	w.Header().Set("Content-Type", "application/vnd.android.package-archive")
	http.ServeFile(w, r, path)
}
