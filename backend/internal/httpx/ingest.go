package httpx

import (
	"crypto/subtle"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"google.golang.org/protobuf/proto"

	"fleetpulse/backend/internal/ingest"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

const contentTypeProtobuf = "application/x-protobuf"

// IngestHandler serves POST /api/v1/ingest: TelemetryBatch -> 202 IngestAck (spec §8.2).
type IngestHandler struct {
	Service  *ingest.Service
	Tokens   []string
	MaxBytes int64
	// OnStored is called after a commit (live hub, alerts); may be nil.
	OnStored func(*ingest.Result, *fpv1.TelemetryBatch)
}

func (h *IngestHandler) authorized(r *http.Request) bool { return tokenOK(r, h.Tokens) }

// tokenOK checks the Bearer token of a gateway (the app, the module, the simulator).
func tokenOK(r *http.Request, tokens []string) bool {
	token, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	if !ok {
		return false
	}
	valid := 0
	for _, t := range tokens { // compare against all: no early exit by timing
		valid |= subtle.ConstantTimeCompare([]byte(token), []byte(t))
	}
	return valid == 1
}

func (h *IngestHandler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	start := time.Now()
	if !h.authorized(r) {
		writeProblem(w, http.StatusUnauthorized, "ingest token required")
		return
	}
	if ct := r.Header.Get("Content-Type"); ct != contentTypeProtobuf {
		writeProblem(w, http.StatusUnsupportedMediaType, "Content-Type must be "+contentTypeProtobuf)
		return
	}
	body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, h.MaxBytes))
	if err != nil {
		var tooLarge *http.MaxBytesError
		if errors.As(err, &tooLarge) {
			writeProblem(w, http.StatusRequestEntityTooLarge, err.Error())
			return
		}
		writeProblem(w, http.StatusBadRequest, err.Error())
		return
	}
	var batch fpv1.TelemetryBatch
	if err := proto.Unmarshal(body, &batch); err != nil {
		writeProblem(w, http.StatusBadRequest, "TelemetryBatch: "+err.Error())
		return
	}
	res, err := h.Service.Ingest(r.Context(), &batch)
	switch {
	case errors.Is(err, ingest.ErrInvalid):
		writeProblem(w, http.StatusBadRequest, err.Error())
		return
	case errors.Is(err, ingest.ErrUnknownDevice):
		writeProblem(w, http.StatusNotFound, err.Error())
		return
	case err != nil:
		slog.Error("ingest", "device_id", batch.DeviceId, "err", err)
		writeProblem(w, http.StatusInternalServerError, "storage failure")
		return
	}
	if h.OnStored != nil {
		h.OnStored(res, &batch)
	}
	out, err := proto.Marshal(res.Ack)
	if err != nil {
		writeProblem(w, http.StatusInternalServerError, err.Error())
		return
	}
	slog.Info("ingest", "device_id", batch.DeviceId, "vehicle_id", res.VehicleID, "gateway", batch.Gateway,
		"batch_summaries", len(batch.Summaries), "batch_events", len(batch.Events), "new_events", len(res.NewEvents),
		"latency_ms", time.Since(start).Milliseconds())
	w.Header().Set("Content-Type", contentTypeProtobuf)
	w.WriteHeader(http.StatusAccepted)
	_, _ = w.Write(out)
}
