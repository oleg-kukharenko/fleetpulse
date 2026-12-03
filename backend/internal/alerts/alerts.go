// Package alerts turns stored events into alerts by the rules of
// config/backend.yaml (spec §8.6): event, burst, offline. Detection stays on
// the device; here only the fleet-level rules run.
package alerts

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"sync"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"fleetpulse/backend/internal/config"
	"fleetpulse/backend/internal/notify"
	"fleetpulse/backend/internal/store"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

// Event is a new stored event to evaluate.
type Event struct {
	ID        uuid.UUID
	VehicleID uuid.UUID
	DeviceID  string
	Time      time.Time
	Type      string
	Severity  string
	PeakG     float32
	Injected  bool
	Simulated bool
}

var severityRank = map[string]int{"INFO": 1, "WARN": 2, "CRITICAL": 3}

// Engine evaluates the rules and hands new alerts to the dispatcher.
type Engine struct {
	Pool   *pgxpool.Pool
	Rules  []config.AlertRule
	Notify *notify.Dispatcher
	Now    func() time.Time
	// ExpireAfter closes unacknowledged alerts (config alerts.expire_after_ms).
	ExpireAfter time.Duration

	burstMu sync.Mutex     // the burst check and its insert run as one step
	running sync.WaitGroup // OnEventsAsync calls in flight
}

// OnEventsAsync evaluates the events in the background; Wait waits for them.
func (e *Engine) OnEventsAsync(ctx context.Context, events []Event) {
	e.running.Go(func() { e.OnEvents(ctx, events) })
}

// Wait returns when every OnEventsAsync call has finished (shutdown).
func (e *Engine) Wait() { e.running.Wait() }

// OnEvents evaluates the event and burst rules for new events of one batch.
func (e *Engine) OnEvents(ctx context.Context, events []Event) {
	for _, ev := range events {
		for _, r := range e.Rules {
			if !slices.Contains(r.EventTypes, ev.Type) {
				continue
			}
			var err error
			switch r.Kind {
			case "event":
				if severityRank[ev.Severity] >= severityRank[r.MinEventSeverity] {
					err = e.raise(ctx, r, ev.VehicleID, ev.DeviceID, ev.Simulated, &ev.ID, message(ev))
				}
			case "burst":
				err = e.burst(ctx, r, ev)
			}
			if err != nil {
				slog.Error("alert rule", "rule", r.Name, "event", ev.ID, "err", err)
			}
		}
	}
}

func message(ev Event) string {
	m := fmt.Sprintf("%s on %s", ev.Type, ev.DeviceID)
	if ev.PeakG > 0 {
		m += fmt.Sprintf(", peak %.2f g", ev.PeakG)
	}
	if ev.Injected {
		m += " (demo injection)"
	}
	return m
}

// burst: count events of the rule's types in its window; at most one alert
// per vehicle and rule per window (two batches of a vehicle arriving together
// must not both raise it, hence the lock).
func (e *Engine) burst(ctx context.Context, r config.AlertRule, ev Event) error {
	e.burstMu.Lock()
	defer e.burstMu.Unlock()
	q := store.New(e.Pool)
	since := e.Now().Add(-time.Duration(r.WindowMs) * time.Millisecond)
	n, err := q.CountEventsSince(ctx, store.CountEventsSinceParams{VehicleID: ev.VehicleID, Types: r.EventTypes, Since: since})
	if err != nil || n < int64(r.Count) {
		return err
	}
	recent, err := q.AlertSince(ctx, store.AlertSinceParams{VehicleID: ev.VehicleID, Rule: r.Name, Since: since})
	if err != nil || recent {
		return err
	}
	return e.raise(ctx, r, ev.VehicleID, ev.DeviceID, ev.Simulated, &ev.ID,
		fmt.Sprintf("%d harsh events on %s within %s", n, ev.DeviceID, minutes(r.WindowMs)))
}

// OnInsight evaluates the insight rules for a recomputed insight: at most one
// alert per vehicle and rule within the rule's cooldown, acknowledged or not.
func (e *Engine) OnInsight(ctx context.Context, vehicle uuid.UUID, device string, simulated bool, kind, severity,
	message string) {
	for _, r := range e.Rules {
		if r.Kind != "insight" || !slices.Contains(r.InsightKinds, kind) ||
			severityRank[severity] < severityRank[r.MinInsightSeverity] {
			continue
		}
		since := e.Now().Add(-time.Duration(r.CooldownMs) * time.Millisecond)
		recent, err := store.New(e.Pool).AlertSince(ctx, store.AlertSinceParams{VehicleID: vehicle, Rule: r.Name, Since: since})
		if err != nil || recent {
			continue
		}
		if err := e.raise(ctx, r, vehicle, device, simulated, nil, "Predicted: "+message); err != nil {
			slog.Error("insight rule", "rule", r.Name, "err", err)
		}
	}
}

// CheckOffline evaluates the offline rules (run periodically): one alert per
// silence, acknowledged or not, until the vehicle sends data again.
func (e *Engine) CheckOffline(ctx context.Context) {
	q := store.New(e.Pool)
	for _, r := range e.Rules {
		if r.Kind != "offline" {
			continue
		}
		states := make([]int16, 0, len(r.TripStates))
		for _, s := range r.TripStates {
			states = append(states, int16(fpv1.TripState_value[s]))
		}
		before := e.Now().Add(-time.Duration(r.TimeoutMs) * time.Millisecond)
		rows, err := q.SilentInStates(ctx, store.SilentInStatesParams{Before: before, States: states})
		if err != nil {
			slog.Error("offline rule", "err", err)
			continue
		}
		for _, v := range rows {
			if v.LastSeenAt == nil {
				continue // never sent anything: not silent in a trip
			}
			raised, err := q.AlertSince(ctx, store.AlertSinceParams{VehicleID: v.ID, Rule: r.Name, Since: *v.LastSeenAt})
			if err != nil || raised {
				continue
			}
			msg := fmt.Sprintf("%s silent for %s while in a trip", v.DeviceID, minutes(r.TimeoutMs))
			if err := e.raise(ctx, r, v.ID, v.DeviceID, v.IsSimulated, nil, msg); err != nil {
				slog.Error("offline rule", "vehicle", v.DeviceID, "err", err)
			}
		}
	}
}

// RunOffline checks the offline rules every period until ctx ends.
func (e *Engine) RunOffline(ctx context.Context, period time.Duration) {
	t := time.NewTicker(period)
	defer t.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-t.C:
			e.CheckOffline(ctx)
			e.Expire(ctx)
		}
	}
}

// Expire closes the open alerts nobody acknowledged within ExpireAfter
// (closed_reason 'expired'); zero disables it.
func (e *Engine) Expire(ctx context.Context) {
	if e.ExpireAfter <= 0 {
		return
	}
	rows, err := store.New(e.Pool).ExpireAlerts(ctx, e.Now().Add(-e.ExpireAfter))
	if err != nil {
		slog.Error("alerts: expire", "err", err)
		return
	}
	for _, a := range rows {
		e.Notify.Update(ctx, notify.Alert{ID: a.ID, AckedAt: a.AckedAt, ClosedReason: "expired"})
	}
	if len(rows) > 0 {
		slog.Info("alerts expired", "count", len(rows))
	}
}

// minutes formats a rule window for a message: "10 min", "1.5 min".
func minutes(ms int) string {
	return fmt.Sprintf("%g min", float64(ms)/60000)
}

func (e *Engine) raise(ctx context.Context, r config.AlertRule, vehicle uuid.UUID, device string, simulated bool,
	event *uuid.UUID, msg string) error {
	row, err := store.New(e.Pool).InsertAlert(ctx, store.InsertAlertParams{
		VehicleID: vehicle, EventID: event, Rule: r.Name, Severity: r.Severity, Message: msg,
	})
	if err != nil {
		return ignoreDuplicate(err)
	}
	a := notify.Alert{ID: row.ID, CreatedAt: row.CreatedAt, VehicleID: vehicle, DeviceID: device, EventID: event,
		Rule: r.Name, Severity: r.Severity, Message: msg, IsSimulated: simulated,
		Title: r.Title, Description: r.Description, Recommendation: r.Recommendation}
	slog.Info("alert", "rule", r.Name, "severity", r.Severity, "vehicle", device, "message", msg)
	e.Notify.Send(ctx, a)
	return nil
}

// ignoreDuplicate: ON CONFLICT DO NOTHING returns no row for an alert that
// already exists (the same event re-evaluated after a replay).
func ignoreDuplicate(err error) error {
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	}
	return err
}
