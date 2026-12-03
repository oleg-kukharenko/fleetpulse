// Package notify delivers alerts through channels (spec §8.6.1). The alert
// engine knows nothing about channels; a new channel (Telegram, e-mail, SMS)
// implements Channel and is listed in the dispatcher — no change to alerts.
package notify

import (
	"context"
	"log/slog"
	"time"

	"github.com/google/uuid"
)

// Alert is what a channel delivers.
type Alert struct {
	ID          uuid.UUID `json:"id"`
	CreatedAt   time.Time `json:"created_at"`
	VehicleID   uuid.UUID `json:"vehicle_id"`
	DeviceID    string    `json:"device_id"`
	IsSimulated bool      `json:"is_simulated"`
	// VehicleName and LicensePlate come from the fleet registry (lists only).
	VehicleName  string     `json:"vehicle_name,omitempty"`
	LicensePlate *string    `json:"license_plate,omitempty"`
	EventID      *uuid.UUID `json:"event_id,omitempty"`
	Rule         string     `json:"rule"`
	Severity     string     `json:"severity"`
	Message      string     `json:"message"` // the conclusion: what happened, with the numbers
	AckedAt      *time.Time `json:"acked_at,omitempty"`
	// ClosedReason is "expired" when nobody acknowledged it in time.
	ClosedReason string `json:"closed_reason,omitempty"`
	// From the rule (backend.yaml): shown when an alert is opened.
	Title          string `json:"title,omitempty"`
	Description    string `json:"description,omitempty"`
	Recommendation string `json:"recommendation,omitempty"`
}

// Channel delivers alerts and their updates (an acknowledgement).
type Channel interface {
	Name() string
	Send(ctx context.Context, a Alert) error
	Update(ctx context.Context, a Alert) error
}

// Dispatcher sends every alert to every channel; a failing channel is
// logged and never blocks the others. (The persistent outbox with retries
// of §8.6.1 arrives with the first remote channel, Telegram.)
type Dispatcher struct {
	Channels []Channel
}

func (d *Dispatcher) each(ctx context.Context, a Alert, f func(Channel) error) {
	for _, c := range d.Channels {
		if err := f(c); err != nil {
			slog.Error("notify", "channel", c.Name(), "alert", a.ID, "err", err)
		}
	}
	_ = ctx
}

// Send delivers a new alert.
func (d *Dispatcher) Send(ctx context.Context, a Alert) {
	d.each(ctx, a, func(c Channel) error { return c.Send(ctx, a) })
}

// Update delivers a changed alert.
func (d *Dispatcher) Update(ctx context.Context, a Alert) {
	d.each(ctx, a, func(c Channel) error { return c.Update(ctx, a) })
}
