package notify

import (
	"context"

	"fleetpulse/backend/internal/live"
)

// WS is the dashboard channel: alerts as WebSocket messages (P0).
type WS struct{ Hub *live.Hub }

// Name of the channel in logs and routes.
func (WS) Name() string { return "ws" }

// Send publishes {"type":"alert"}.
func (w WS) Send(_ context.Context, a Alert) error {
	w.Hub.Publish(live.Message{Type: "alert", Data: a})
	return nil
}

// Update publishes {"type":"alert_update"}.
func (w WS) Update(_ context.Context, a Alert) error {
	w.Hub.Publish(live.Message{Type: "alert_update", Data: a})
	return nil
}
