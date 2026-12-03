// Command api is the FleetPulse backend process (spec §8.1): ingest, REST, the
// WebSocket hub, alerts, insights and drivers. Settings: config/backend.yaml.
//
//	api --config-dir config --env dev
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"

	"fleetpulse/backend/internal/alerts"
	"fleetpulse/backend/internal/config"
	"fleetpulse/backend/internal/db"
	"fleetpulse/backend/internal/drivers"
	"fleetpulse/backend/internal/httpx"
	"fleetpulse/backend/internal/ingest"
	"fleetpulse/backend/internal/insights"
	"fleetpulse/backend/internal/live"
	"fleetpulse/backend/internal/notify"
	"fleetpulse/backend/internal/vehicles"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

func main() {
	dir := flag.String("config-dir", "config", "configuration directory")
	env := flag.String("env", "", "environment overlay (config/env/<env>)")
	flag.Parse()
	if err := run(*dir, *env); err != nil {
		slog.Error("api stopped", "err", err)
		os.Exit(1)
	}
}

func run(dir, env string) error {
	cfg, err := config.Load(dir, env)
	if err != nil {
		return err
	}
	if err := setupLog(cfg.Log); err != nil {
		return err
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	pool, err := db.Open(ctx, cfg.Database, cfg.Storage)
	if err != nil {
		return err
	}
	defer pool.Close()

	fleet := &httpx.FleetHandler{
		Pool: pool, OnlineThreshold: time.Duration(cfg.Fleet.OnlineThresholdMs) * time.Millisecond, Now: time.Now,
	}
	history := &httpx.HistoryHandler{
		FleetHandler: *fleet,
		MaxWindow:    time.Duration(cfg.Fleet.HistoryMaxWindowMs) * time.Millisecond,
		MaxRows:      int32(cfg.Fleet.HistoryMaxRows),
	}
	releases := &httpx.ReleasesHandler{Dir: cfg.Releases.Dir}
	hub := live.NewHub(cfg.Live.ClientQueueLen, time.Duration(cfg.Live.WriteTimeoutMs)*time.Millisecond)
	dispatcher := &notify.Dispatcher{Channels: []notify.Channel{notify.WS{Hub: hub}}}
	engine := &alerts.Engine{Pool: pool, Rules: cfg.Alerts.Rules, Notify: dispatcher, Now: time.Now,
		ExpireAfter: time.Duration(cfg.Alerts.ExpireAfterMs) * time.Millisecond}
	go engine.RunOffline(ctx, time.Duration(cfg.Alerts.OfflineCheckMs)*time.Millisecond)
	predictor := &insights.Runner{Pool: pool, Cfg: cfg.Insights, Hub: hub, Alerts: engine.OnInsight, Now: time.Now}
	go predictor.Run(ctx)
	alertsH := &httpx.AlertsHandler{Pool: pool, AdminHash: cfg.Auth.AdminPasswordHash, RequireAdmin: cfg.Alerts.AckRequiresAdmin,
		Tokens:  cfg.Auth.Tokens(),
		MaxRows: int32(cfg.Alerts.ListMaxRows), Notify: dispatcher, Rules: rulesByName(cfg.Alerts.Rules)}
	ingestH := &httpx.IngestHandler{
		Service: ingest.NewService(pool, cfg.Ingest.AutoRegister), Tokens: cfg.Auth.Tokens(),
		MaxBytes: int64(cfg.Ingest.MaxBodyBytes),
		OnStored: func(res *ingest.Result, b *fpv1.TelemetryBatch) {
			events := publish(hub, res, b)
			// after the response path: the gateway does not wait for the rules
			engine.OnEventsAsync(context.WithoutCancel(ctx), events)
		},
	}

	if f := cfg.Fleet.RegistryFile; f != "" {
		if err := vehicles.Seed(ctx, pool, f); err != nil {
			return fmt.Errorf("fleet registry: %w", err)
		}
	}
	if f := cfg.Drivers.SeedFile; f != "" {
		if err := drivers.Seed(ctx, pool, f, cfg.Drivers.SeedPhotosDir, cfg.Drivers.PhotosDir); err != nil {
			return fmt.Errorf("drivers seed: %w", err)
		}
	}
	driversH := &httpx.DriversHandler{Pool: pool, Scoring: cfg.Scoring, Drivers: cfg.Drivers,
		Tokens: cfg.Auth.Tokens(), MinPhoneDigits: cfg.Drivers.MinPhoneDigits,
		MaxPhotoBytes: int64(cfg.Drivers.MaxPhotoBytes), MaxRegisterBytes: int64(cfg.Drivers.MaxRegisterBytes),
		Now: time.Now}

	r := chi.NewRouter()
	r.Use(middleware.Recoverer)
	r.Get("/health", httpx.Health)
	r.Get("/ready", fleet.Ready)
	r.Route("/api/v1", func(r chi.Router) {
		r.Post("/ingest", ingestH.ServeHTTP)
		r.Get("/vehicles", fleet.Vehicles)
		r.Get("/ws", hub.ServeHTTP)
		r.Get("/vehicles/{id}/summaries", history.Summaries)
		r.Get("/vehicles/{id}/events", history.Events)
		r.Get("/alerts", alertsH.List)
		r.Get("/drivers", driversH.List)
		r.Post("/drivers/register", driversH.Register)
		r.Get("/drivers/{id}/photo", driversH.Photo)
		r.Put("/drivers/{id}/photo", driversH.UploadPhoto)
		r.Get("/insights", (&httpx.InsightsHandler{Pool: pool}).ServeHTTP)
		r.Post("/alerts/{id}/ack", alertsH.Ack)
		r.Get("/app/version", releases.Version)
		r.Get("/app/apk/{file}", releases.APK)
	})

	srv := &http.Server{
		Addr:              cfg.Server.Listen,
		Handler:           r,
		ReadHeaderTimeout: time.Duration(cfg.Server.ReadHeaderTimeoutMs) * time.Millisecond,
	}
	errc := make(chan error, 1)
	go func() { errc <- srv.ListenAndServe() }()
	slog.Info("api listening", "addr", cfg.Server.Listen, "env", env, "auto_register", cfg.Ingest.AutoRegister)

	select {
	case err := <-errc:
		return err
	case <-ctx.Done():
	}
	shutdown, cancel := context.WithTimeout(context.Background(),
		time.Duration(cfg.Server.ShutdownTimeoutMs)*time.Millisecond)
	defer cancel()
	err = srv.Shutdown(shutdown)
	engine.Wait() // alert rules of the last batches, before the pool closes
	if err != nil && !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	return nil
}

// publish sends what a batch added to the dashboards: new summaries (map,
// IMU chart) and new events; replays are not re-broadcast.
func publish(hub *live.Hub, res *ingest.Result, b *fpv1.TelemetryBatch) []alerts.Event {
	for _, s := range res.NewSummaries {
		ls := live.NewSummary(res.VehicleID, s.Time, s.Summary)
		ls.Link = ingest.Link(b.Gateway)
		ls.DriverID = res.Driver
		hub.Publish(live.Message{Type: "summary", Data: ls})
	}
	bySeq := make(map[int64]*fpv1.Event, len(b.Events))
	for _, e := range b.Events {
		bySeq[int64(e.Seq)] = e
	}
	out := make([]alerts.Event, 0, len(res.NewEvents))
	for _, row := range res.NewEvents {
		ev := live.Event{ID: row.ID, VehicleID: res.VehicleID, Time: row.Time, Type: row.EventType, Severity: row.Severity}
		if e := bySeq[row.DeviceSeq]; e != nil {
			ev.PeakG, ev.Injected = e.PeakG, e.Injected
		}
		hub.Publish(live.Message{Type: "event", Data: ev})
		out = append(out, alerts.Event{ID: ev.ID, VehicleID: ev.VehicleID, DeviceID: b.DeviceId, Time: ev.Time,
			Type: ev.Type, Severity: ev.Severity, PeakG: ev.PeakG, Injected: ev.Injected,
			Simulated: ingest.IsSimulator(b.Gateway)})
	}
	return out
}

func setupLog(c config.Log) error {
	var level slog.Level
	if err := level.UnmarshalText([]byte(c.Level)); err != nil {
		return fmt.Errorf("log.level: %w", err)
	}
	opts := &slog.HandlerOptions{Level: level}
	var h slog.Handler = slog.NewJSONHandler(os.Stdout, opts)
	if c.Format == "text" {
		h = slog.NewTextHandler(os.Stdout, opts)
	}
	slog.SetDefault(slog.New(h))
	return nil
}

func rulesByName(rules []config.AlertRule) map[string]config.AlertRule {
	out := make(map[string]config.AlertRule, len(rules))
	for _, r := range rules {
		out[r.Name] = r
	}
	return out
}
