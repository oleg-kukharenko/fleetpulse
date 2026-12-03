package sim

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"strings"
	"sync"
	"time"

	"google.golang.org/protobuf/proto"

	"fleetpulse/backend/internal/drivers"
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
	crew, err := loadCrew(ctx, cfg)
	if err != nil {
		return err
	}
	start := time.Now().UnixMilli()
	var wg sync.WaitGroup
	for i := range cfg.Fleet.Vehicles {
		n := NewNode(cfg, i, start)
		wg.Add(1)
		go func() {
			defer wg.Done()
			runNode(ctx, cfg, n, up, crew, i)
		}()
	}
	slog.Info("simulator running", "vehicles", cfg.Fleet.Vehicles, "ingest", up.URL)
	wg.Wait()
	return nil
}

// crewMember is a simulated driver with their id in the database.
type crewMember struct {
	id    string
	name  string
	rates Rates
}

// loadCrew reads the simulated drivers of the seed file and looks up their ids
// on the API (it adds them at start), retrying until the API answers.
func loadCrew(ctx context.Context, cfg *Config) ([]crewMember, error) {
	if cfg.Drivers.SeedFile == "" {
		return nil, nil
	}
	seed, err := drivers.ReadSeed(cfg.Drivers.SeedFile)
	if err != nil {
		return nil, err
	}
	url := strings.TrimRight(cfg.API.BaseURL, "/") + cfg.Gateway.API.DriversPath
	client := &http.Client{Timeout: time.Duration(cfg.API.RequestTimeoutMs) * time.Millisecond}
	wait := time.Duration(cfg.API.Retry.InitialBackoffMs) * time.Millisecond
	for {
		ids, err := driverIDs(ctx, client, url)
		if err == nil {
			var crew []crewMember
			for _, d := range seed {
				if id, ok := ids[d.Name]; ok && d.Simulated {
					rates, ok := cfg.Drivers.Profiles[d.Profile]
					if !ok {
						return nil, fmt.Errorf("driver %s: unknown profile %q", d.Name, d.Profile)
					}
					crew = append(crew, crewMember{id: id, name: d.Name, rates: rates})
				}
			}
			if len(crew) < cfg.Fleet.Vehicles {
				slog.Warn("fewer simulated drivers than vehicles: some drive two at once", "drivers", len(crew))
			}
			return crew, nil
		}
		slog.Warn("drivers not available yet", "err", err, "retry_in", wait)
		select {
		case <-ctx.Done():
			return nil, ctx.Err()
		case <-time.After(wait):
		}
	}
}

func driverIDs(ctx context.Context, client *http.Client, url string) (map[string]string, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return nil, err
	}
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer func() { _ = resp.Body.Close() }()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("drivers: %s", resp.Status)
	}
	var board struct {
		Drivers []struct {
			ID   string `json:"id"`
			Name string `json:"name"`
		} `json:"drivers"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&board); err != nil {
		return nil, err
	}
	ids := make(map[string]string, len(board.Drivers))
	for _, d := range board.Drivers {
		ids[d.Name] = d.ID
	}
	return ids, nil
}

// shiftDriver is who drives vehicle i at time t: the crew rotates by one
// vehicle every shift, so a driver meets several vehicles over a day.
func shiftDriver(crew []crewMember, i int, t time.Time, shiftMs int64) (crewMember, bool) {
	if len(crew) == 0 {
		return crewMember{}, false
	}
	return crew[(i+int(t.UnixMilli()/shiftMs))%len(crew)], true
}

func runNode(ctx context.Context, cfg *Config, n *Node, up *Uploader, crew []crewMember, i int) {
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
			if d, ok := shiftDriver(crew, i, now, cfg.Drivers.ShiftMs); ok && d.id != n.driverID {
				n.SetDriver(d.id, d.rates)
				slog.Info("driver", "device_id", n.DeviceID, "driver", d.name)
			}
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
