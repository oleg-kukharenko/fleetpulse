// Command simulator runs the virtual fleet (spec §8.7): config/simulator.yaml.
//
//	simulator --config-dir config --env dev
package main

import (
	"context"
	"flag"
	"log/slog"
	"os"
	"os/signal"
	"syscall"

	"fleetpulse/backend/internal/sim"
)

func main() {
	dir := flag.String("config-dir", "config", "configuration directory")
	env := flag.String("env", "", "environment overlay (config/env/<env>)")
	flag.Parse()
	if err := run(*dir, *env); err != nil {
		slog.Error("simulator", "err", err)
		os.Exit(1)
	}
}

func run(dir, env string) error {
	cfg, err := sim.Load(dir, env)
	if err != nil {
		return err
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	return sim.Run(ctx, cfg)
}
