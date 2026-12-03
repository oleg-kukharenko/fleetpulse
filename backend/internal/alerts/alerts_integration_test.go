//go:build integration

package alerts

import (
	"context"
	"os"
	"sync"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"fleetpulse/backend/internal/config"
	"fleetpulse/backend/internal/db"
	"fleetpulse/backend/internal/notify"
)

type recorder struct {
	mu   sync.Mutex
	sent []notify.Alert
}

func (*recorder) Name() string { return "test" }
func (r *recorder) Send(_ context.Context, a notify.Alert) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.sent = append(r.sent, a)
	return nil
}
func (*recorder) Update(context.Context, notify.Alert) error { return nil }

func setup(t *testing.T) (*pgxpool.Pool, uuid.UUID) {
	t.Helper()
	ctx := context.Background()
	p, err := pgxpool.New(ctx, os.Getenv("DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(p.Close)
	if err := db.Migrate(ctx, p); err != nil {
		t.Fatal(err)
	}
	if _, err := p.Exec(ctx, `TRUNCATE insights, notifications, alerts, events, summaries, clock_anchors, trips, drivers, vehicles`); err != nil {
		t.Fatal(err)
	}
	var v uuid.UUID
	if err := p.QueryRow(ctx, `INSERT INTO vehicles (name, device_id) VALUES ('t', 'fp-test') RETURNING id`).Scan(&v); err != nil {
		t.Fatal(err)
	}
	return p, v
}

func insertEvent(t *testing.T, p *pgxpool.Pool, v uuid.UUID, seq int, typ, sev string, at time.Time) Event {
	t.Helper()
	var id uuid.UUID
	err := p.QueryRow(context.Background(), `INSERT INTO events (time, vehicle_id, seq_epoch, device_seq, boot_id, event_type, severity)
		VALUES ($1, $2, 1, $3, 1, $4, $5) RETURNING id`, at, v, seq, typ, sev).Scan(&id)
	if err != nil {
		t.Fatal(err)
	}
	return Event{ID: id, VehicleID: v, DeviceID: "fp-test", Time: at, Type: typ, Severity: sev}
}

func rules(t *testing.T) []config.AlertRule {
	t.Helper()
	cfg, err := config.LoadWith("../../../config", "", func(string) (string, bool) { return "test", true })
	if err != nil {
		t.Fatal(err)
	}
	return cfg.Alerts.Rules
}

func TestEventAndBurstRules(t *testing.T) {
	p, v := setup(t)
	rec := &recorder{}
	now := time.Now()
	e := &Engine{Pool: p, Rules: rules(t), Notify: &notify.Dispatcher{Channels: []notify.Channel{rec}},
		Now: func() time.Time { return now }}
	ctx := context.Background()

	impact := insertEvent(t, p, v, 1, "IMPACT", "CRITICAL", now)
	e.OnEvents(ctx, []Event{impact})
	e.OnEvents(ctx, []Event{impact}) // re-evaluated (e.g. a replay): no second alert
	var harsh []Event
	for i := 0; i < 4; i++ {
		harsh = append(harsh, insertEvent(t, p, v, 10+i, "HARSH_BRAKING", "WARN", now.Add(time.Duration(i)*time.Second)))
	}
	e.OnEvents(ctx, harsh)

	byRule := map[string]int{}
	for _, a := range rec.sent {
		byRule[a.Rule]++
	}
	if byRule["impact"] != 1 {
		t.Errorf("impact alerts: %d, want 1", byRule["impact"])
	}
	if byRule["harsh_burst"] != 1 {
		t.Errorf("harsh_burst alerts: %d, want 1 per window", byRule["harsh_burst"])
	}
	if byRule["harsh_critical"] != 0 {
		t.Errorf("harsh_critical for WARN events: %d", byRule["harsh_critical"])
	}
}

func TestOfflineInTrip(t *testing.T) {
	p, v := setup(t)
	ctx := context.Background()
	old := time.Now().Add(-10 * time.Minute)
	if _, err := p.Exec(ctx, `UPDATE vehicles SET last_seen_at = $2 WHERE id = $1`, v, old); err != nil {
		t.Fatal(err)
	}
	if _, err := p.Exec(ctx, `INSERT INTO summaries (time, vehicle_id, seq_epoch, boot_id, summary_seq, trip_state)
		VALUES ($1, $2, 1, 1, 1, 3)`, old, v); err != nil { // 3 = IN_TRIP
		t.Fatal(err)
	}
	rec := &recorder{}
	e := &Engine{Pool: p, Rules: rules(t), Notify: &notify.Dispatcher{Channels: []notify.Channel{rec}}, Now: time.Now}
	e.CheckOffline(ctx)
	e.CheckOffline(ctx) // still open: no second alert
	if len(rec.sent) != 1 || rec.sent[0].Rule != "offline_in_trip" {
		t.Fatalf("alerts: %+v", rec.sent)
	}
}

func TestUnacknowledgedAlertsExpire(t *testing.T) {
	p, v := setup(t)
	ctx := context.Background()
	if _, err := p.Exec(ctx, `INSERT INTO alerts (vehicle_id, rule, severity, message, created_at)
		VALUES ($1, 'impact', 'CRITICAL', 'old', now() - interval '2 hours'),
		       ($1, 'impact', 'CRITICAL', 'new', now())`, v); err != nil {
		t.Fatal(err)
	}
	e := &Engine{Pool: p, Notify: &notify.Dispatcher{}, Now: time.Now, ExpireAfter: 30 * time.Minute}
	e.Expire(ctx)
	var open, expired int
	if err := p.QueryRow(ctx, `SELECT count(*) FILTER (WHERE acked_at IS NULL),
		count(*) FILTER (WHERE closed_reason = 'expired') FROM alerts`).Scan(&open, &expired); err != nil {
		t.Fatal(err)
	}
	if open != 1 || expired != 1 {
		t.Fatalf("open %d expired %d, want 1 and 1", open, expired)
	}
}
