// Command api is the FleetPulse backend process (ТЗ §8.1): ingest, REST,
// (next: WebSocket hub, trips, alerts). Settings: config/backend.yaml.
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

	"fleetpulse/backend/internal/config"
	"fleetpulse/backend/internal/db"
	"fleetpulse/backend/internal/httpx"
	"fleetpulse/backend/internal/ingest"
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
	ingestH := &httpx.IngestHandler{
		Service: ingest.NewService(pool, cfg.Ingest.AutoRegister), Tokens: cfg.Auth.Tokens(),
		MaxBytes: int64(cfg.Ingest.MaxBodyBytes),
	}

	r := chi.NewRouter()
	r.Use(middleware.Recoverer)
	r.Get("/health", httpx.Health)
	r.Get("/ready", fleet.Ready)
	r.Route("/api/v1", func(r chi.Router) {
		r.Post("/ingest", ingestH.ServeHTTP)
		r.Get("/vehicles", fleet.Vehicles)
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
	if err := srv.Shutdown(shutdown); err != nil && !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	return nil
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
