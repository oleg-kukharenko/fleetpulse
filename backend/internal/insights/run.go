package insights

import (
	"context"
	"encoding/json"
	"log/slog"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"fleetpulse/backend/internal/config"
	"fleetpulse/backend/internal/live"
	"fleetpulse/backend/internal/store"
)

// View is an insight as the API and the WebSocket give it.
type View struct {
	VehicleID   uuid.UUID      `json:"vehicle_id"`
	DeviceID    string         `json:"device_id"`
	IsSimulated bool           `json:"is_simulated"`
	Kind        string         `json:"kind"`
	Severity    string         `json:"severity"`
	Value       float64        `json:"value"`
	Message     string         `json:"message"`
	Details     map[string]any `json:"details"`
	ComputedAt  time.Time      `json:"computed_at"`
}

// AlertSink receives every recomputed insight (the alert engine's insight rules).
type AlertSink func(ctx context.Context, vehicle uuid.UUID, device string, simulated bool, kind, severity, message string)

// Runner recomputes the insights of the active fleet periodically.
type Runner struct {
	Pool   *pgxpool.Pool
	Cfg    config.Insights
	Hub    *live.Hub
	Alerts AlertSink
	Now    func() time.Time

	last map[string]string // vehicle/kind -> severity|message, to publish changes only
}

// Run recomputes every Cfg.PeriodMs until ctx ends.
func (r *Runner) Run(ctx context.Context) {
	r.last = map[string]string{}
	t := time.NewTicker(time.Duration(r.Cfg.PeriodMs) * time.Millisecond)
	defer t.Stop()
	for {
		if err := r.Once(ctx); err != nil {
			slog.Error("insights", "err", err)
		}
		select {
		case <-ctx.Done():
			return
		case <-t.C:
		}
	}
}

// Once recomputes all active vehicles.
func (r *Runner) Once(ctx context.Context) error {
	if r.last == nil {
		r.last = map[string]string{}
	}
	now := r.Now()
	ms := func(v int) time.Time { return now.Add(-time.Duration(v) * time.Millisecond) }
	q := store.New(r.Pool)
	rows, err := q.HarshCounts(ctx, store.HarshCountsParams{
		RecentSince: ms(r.Cfg.RecentWindowMs), BaselineSince: ms(r.Cfg.BaselineWindowMs),
		BurstSince: ms(r.Cfg.BurstWindowMs), Types: r.Cfg.EventTypes, ActiveSince: ms(r.Cfg.ActiveWindowMs),
	})
	if err != nil {
		return err
	}
	rates := make([]float64, 0, len(rows))
	for _, v := range rows {
		rates = append(rates, perHour(v.Recent, r.Cfg.RecentWindowMs))
	}
	if _, err := q.DeleteStaleInsights(ctx, ms(r.Cfg.ActiveWindowMs)); err != nil {
		return err
	}
	median := Median(rates)
	for _, v := range rows {
		for _, in := range Compute(r.Cfg, Counts{Recent: v.Recent, Baseline: v.Baseline, Burst: v.Burst}, median) {
			details, _ := json.Marshal(in.Details)
			if _, err := q.UpsertInsight(ctx, store.UpsertInsightParams{VehicleID: v.ID, Kind: in.Kind,
				Severity: in.Severity, Value: in.Value, Message: in.Message, Details: details}); err != nil {
				return err
			}
			if r.Alerts != nil {
				r.Alerts(ctx, v.ID, v.DeviceID, v.IsSimulated, in.Kind, in.Severity, in.Message)
			}
			key := v.ID.String() + "/" + in.Kind
			if state := in.Severity + "|" + in.Message; r.last[key] != state {
				r.last[key] = state
				r.Hub.Publish(live.Message{Type: "insight", Data: View{VehicleID: v.ID, DeviceID: v.DeviceID,
					IsSimulated: v.IsSimulated, Kind: in.Kind, Severity: in.Severity, Value: in.Value,
					Message: in.Message, Details: in.Details, ComputedAt: now}})
			}
		}
	}
	return nil
}

// List reads the stored insights (all vehicles, or one).
func List(ctx context.Context, pool *pgxpool.Pool, vehicle uuid.UUID) ([]View, error) {
	rows, err := store.New(pool).ListInsights(ctx, vehicle)
	if err != nil {
		return nil, err
	}
	out := make([]View, 0, len(rows))
	for _, x := range rows {
		v := View{VehicleID: x.VehicleID, DeviceID: x.DeviceID, IsSimulated: x.IsSimulated, Kind: x.Kind,
			Severity: x.Severity, Value: x.Value, Message: x.Message, ComputedAt: x.ComputedAt}
		_ = json.Unmarshal(x.Details, &v.Details)
		out = append(out, v)
	}
	return out, nil
}
