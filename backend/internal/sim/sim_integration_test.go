//go:build integration

package sim

import (
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"

	"fleetpulse/backend/internal/db"
	"fleetpulse/backend/internal/httpx"
	"fleetpulse/backend/internal/ingest"
)

// The virtual fleet through the real ingest handler: N vehicles x M seconds
// -> exactly their records in the database; a repeated batch adds nothing.
func TestFleetThroughIngest(t *testing.T) {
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
	h := &httpx.IngestHandler{Service: ingest.NewService(pool, true), Tokens: []string{"tok"}, MaxBytes: 1 << 20}
	srv := httptest.NewServer(h)
	defer srv.Close()
	up := &Uploader{URL: srv.URL, Token: "tok", Client: http.DefaultClient}

	cfg := testConfig(t, "dev")
	const vehicles, seconds = 3, 300
	wantS, wantE := 0, 0
	for i := range vehicles {
		n := NewNode(cfg, i, 1_800_000_000_000)
		for s := 0; s < seconds; s += 2 { // a batch every 2 s, as the runner does
			run(n, 2000)
			b := n.Batch(ingest.GatewaySimulator)
			if b == nil {
				continue
			}
			wantS, wantE = wantS+len(b.Summaries), wantE+len(b.Events)
			ack, err := up.Send(ctx, b)
			if err != nil {
				t.Fatal(err)
			}
			if _, err := up.Send(ctx, b); err != nil { // a lost ACK: the same batch again
				t.Fatal(err)
			}
			n.Ack(ack)
		}
		if len(n.Summaries)+len(n.Events) != 0 {
			t.Fatalf("%s: %d records left after ACKs", n.DeviceID, len(n.Summaries)+len(n.Events))
		}
	}
	var gotS, gotE, sims int
	if err := pool.QueryRow(ctx, `SELECT (SELECT count(*) FROM summaries), (SELECT count(*) FROM events),
		(SELECT count(*) FROM vehicles WHERE is_simulated)`).Scan(&gotS, &gotE, &sims); err != nil {
		t.Fatal(err)
	}
	if gotS != wantS || gotE != wantE || sims != vehicles {
		t.Fatalf("db: %d summaries (want %d), %d events (want %d), %d simulated vehicles (want %d)",
			gotS, wantS, gotE, wantE, sims, vehicles)
	}
}
