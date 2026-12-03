//go:build integration

package drivers

import (
	"context"
	"os"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"fleetpulse/backend/internal/config"
	"fleetpulse/backend/internal/db"
)

// Seeded drivers, their summaries and events -> hours, events by type, score,
// the vehicle they drive now; low-data drivers last.
func TestLeaderboard(t *testing.T) {
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, os.Getenv("DATABASE_URL"))
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	if err := db.Migrate(ctx, pool); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `TRUNCATE insights, notifications, alerts, events, summaries, clock_anchors, trips, drivers, vehicles`); err != nil {
		t.Fatal(err)
	}
	if err := Seed(ctx, pool, "../../../data/drivers/drivers.yaml", "../../../data/drivers/photos", t.TempDir()); err != nil {
		t.Fatal(err)
	}
	if err := Seed(ctx, pool, "../../../data/drivers/drivers.yaml", "../../../data/drivers/photos", t.TempDir()); err != nil { // idempotent
		t.Fatal(err)
	}
	var calm, wild, veh string
	q := func(sql string, args ...any) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql, args...); err != nil {
			t.Fatal(err)
		}
	}
	if err := pool.QueryRow(ctx, `SELECT id FROM drivers WHERE name = 'Amelia Clarke' AND phone LIKE '+44%'`).Scan(&calm); err != nil {
		t.Fatal(err)
	}
	if err := pool.QueryRow(ctx, `SELECT id FROM drivers WHERE name = 'Sofia Rossi'`).Scan(&wild); err != nil {
		t.Fatal(err)
	}
	if err := pool.QueryRow(ctx, `INSERT INTO vehicles (name, device_id) VALUES ('v', 'v') RETURNING id`).Scan(&veh); err != nil {
		t.Fatal(err)
	}
	now := time.Now()
	// 2 h in a trip each: 120 summaries of 60 s; the calm driver's last one is recent
	for i, d := range []string{calm, wild} {
		q(`INSERT INTO summaries (time, vehicle_id, seq_epoch, boot_id, summary_seq, driver_id, window_ms, trip_state)
		   SELECT $1::timestamptz - make_interval(mins => g), $2, 1, 1, $3 * 1000 + g, $4, 60000, 3
		   FROM generate_series(0, 119) g`, now.Add(-time.Duration(i)*time.Hour), veh, i, d)
	}
	// the wild one: 4 harsh brakings and an impact (and an injected one that does not count)
	for k, typ := range []string{"HARSH_BRAKING", "HARSH_BRAKING", "HARSH_BRAKING", "HARSH_BRAKING", "IMPACT", "IMPACT"} {
		q(`INSERT INTO events (time, vehicle_id, seq_epoch, device_seq, boot_id, driver_id, event_type, severity, injected)
		   VALUES ($1, $2, 1, $3, 1, $4, $5, 'WARN', $6)`, now.Add(-time.Duration(k)*time.Minute), veh, k+1, wild, typ, k == 5)
	}
	sc := config.Scoring{PeriodDays: 30, PenaltyScale: 10, DriverHoursFloor: 1, ExcludeInjected: true,
		Weights: map[string]float64{"HARSH_BRAKING": 2, "HARSH_ACCEL": 2, "HARSH_CORNERING": 1, "IMPACT": 3}}
	board, err := Leaderboard(ctx, pool, sc, config.Drivers{ActiveWindowMs: 300000, ShiftWindowMs: 3600000}, now)
	if err != nil {
		t.Fatal(err)
	}
	if board.Drivers[0].Name != "Amelia Clarke" || board.Drivers[0].Score != 100 || board.Drivers[0].Hours != 2 {
		t.Fatalf("first: %+v", board.Drivers[0])
	}
	if board.Drivers[0].VehicleID == nil {
		t.Fatal("the calm driver drives now: vehicle missing")
	}
	w := board.Drivers[1]
	// penalty 4·2 + 1·3 = 11 over 2 h -> 100 − 10·11/2 = 45
	if w.Name != "Sofia Rossi" || w.Penalty != 11 || w.Score != 45 || w.Events["IMPACT"] != 1 || w.VehicleID != nil {
		t.Fatalf("second: %+v", w)
	}
	// card: Amelia Clarke drove 2 h at 0 m/s here (no speed) -> 0 km; the shift (1 h) sees 1 h of her trip
	if c := board.Drivers[0]; c.Shift.Hours < 0.98 || c.Shift.Hours > 1.02 || c.ExperienceYears == nil || c.HiredOn == nil ||
		c.TotalKm != 143800 || c.Incidents.Total != 0 {
		t.Fatalf("card: %+v", c)
	}
	if w.Incidents.OnRecord != 2 || w.Incidents.Detected != 1 || w.Incidents.Total != 3 {
		t.Fatalf("incidents: %+v", w.Incidents)
	}
	last := board.Drivers[len(board.Drivers)-1]
	if !last.LowData || last.Hours != 0 {
		t.Fatalf("a driver without data last and low-data: %+v", last)
	}
}
