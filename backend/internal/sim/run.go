package sim

import (
	"bytes"
	"context"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"strings"
	"sync"
	"time"

	"google.golang.org/protobuf/proto"

	"fleetpulse/backend/internal/ingest"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

// stepMs is the simulation step: fine enough for event shapes in summaries.
const stepMs = 100

// Uploader posts batches to the ingest API, like the driver app does.
type Uploader struct {
	URL, Token string
	Client     *http.Client
}

// Send posts one batch and returns the backend's acknowledgement.
func (u *Uploader) Send(ctx context.Context, b *fpv1.TelemetryBatch) (*fpv1.IngestAck, error) {
	body, err := proto.Marshal(b)
	if err != nil {
		return nil, err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, u.URL, bytes.NewReader(body))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/x-protobuf")
	req.Header.Set("Authorization", "Bearer "+u.Token)
	resp, err := u.Client.Do(req)
	if err != nil {
		return nil, err
	}
	defer func() { _ = resp.Body.Close() }()
	raw, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, err
	}
	if resp.StatusCode != http.StatusAccepted {
		return nil, fmt.Errorf("ingest: %s: %s", resp.Status, strings.TrimSpace(string(raw)))
	}
	var ack fpv1.IngestAck
	if err := proto.Unmarshal(raw, &ack); err != nil {
		return nil, err
	}
	return &ack, nil
}

// Run drives the whole fleet in real time until ctx ends.
func Run(ctx context.Context, cfg *Config) error {
	up := &Uploader{
		URL:    strings.TrimRight(cfg.API.BaseURL, "/") + cfg.Gateway.API.IngestPath,
		Token:  cfg.API.Token,
		Client: &http.Client{Timeout: time.Duration(cfg.API.RequestTimeoutMs) * time.Millisecond},
	}
	start := time.Now().UnixMilli()
	var wg sync.WaitGroup
	for i := range cfg.Fleet.Vehicles {
		n := NewNode(cfg, i, start)
		wg.Add(1)
		go func() {
			defer wg.Done()
			runNode(ctx, cfg, n, up)
		}()
	}
	slog.Info("simulator running", "vehicles", cfg.Fleet.Vehicles, "ingest", up.URL)
	wg.Wait()
	return nil
}

func runNode(ctx context.Context, cfg *Config, n *Node, up *Uploader) {
	step := time.NewTicker(stepMs * time.Millisecond)
	defer step.Stop()
	batchEvery := time.Duration(cfg.BatchPeriodMs) * time.Millisecond
	backoff := time.Duration(cfg.API.Retry.InitialBackoffMs) * time.Millisecond
	nextSend := time.Now().Add(batchEvery)
	lastState := n.State()
	// The node advances by the time that really passed, in steps of stepMs:
	// a ticker drops ticks on a busy machine, and a node counting ticks would
	// fall behind the wall clock (its summaries would look stale).
	last, behind := time.Now(), 0.0
	for {
		select {
		case <-ctx.Done():
			return
		case now := <-step.C:
			behind += float64(now.Sub(last)) / float64(time.Millisecond)
			last = now
			for ; behind >= stepMs; behind -= stepMs {
				n.Step(stepMs)
			}
			if s := n.State(); s != lastState {
				slog.Info("trip state", "device_id", n.DeviceID, "state", s.String())
				lastState = s
			}
			if now.Before(nextSend) {
				continue
			}
			gw := ingest.GatewaySimulator
			if !n.PhoneLinked() {
				gw += "/" + ingest.GatewayLTE
			}
			b := n.Batch(gw)
			if b == nil {
				nextSend = now.Add(batchEvery)
				continue
			}
			ack, err := up.Send(ctx, b)
			if err != nil {
				slog.Warn("upload failed", "device_id", n.DeviceID, "err", err, "retry_in", backoff)
				n.Trim(cfg.MaxPendingRecords)
				nextSend = now.Add(backoff)
				backoff = min(time.Duration(float64(backoff)*cfg.API.Retry.Multiplier),
					time.Duration(cfg.API.Retry.MaxBackoffMs)*time.Millisecond)
				continue
			}
			n.Ack(ack)
			backoff = time.Duration(cfg.API.Retry.InitialBackoffMs) * time.Millisecond
			nextSend = now.Add(batchEvery)
		}
	}
}
