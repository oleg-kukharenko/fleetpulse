// Package ingest stores TelemetryBatches idempotently (spec §8.3, ADR 0003).
package ingest

import (
	"errors"
	"fmt"
	"regexp"

	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

// ErrInvalid marks a batch that can never be stored (HTTP 400).
var ErrInvalid = errors.New("invalid batch")

// ErrUnknownDevice means the device is not registered and auto_register is off (HTTP 404).
var ErrUnknownDevice = errors.New("unknown device")

// deviceID is the form of a device id ("fp-7c4fadbbe828", "sim-01"): it is
// shown on the dashboards and must stay plain text.
var deviceID = regexp.MustCompile(`^[A-Za-z0-9._-]{1,64}$`)

// anchor is the clock of one boot: epoch_ms = uptime_ms + offsetMs.
type anchor struct {
	offsetMs int64
	source   string // "gateway" | "estimated"
}

// validate rejects batches that are malformed as a whole.
func validate(b *fpv1.TelemetryBatch) error {
	switch {
	case !deviceID.MatchString(b.DeviceId):
		return fmt.Errorf("%w: device_id", ErrInvalid)
	case b.SeqEpoch == 0:
		return fmt.Errorf("%w: seq_epoch", ErrInvalid)
	case len(b.Summaries) == 0 && len(b.Events) == 0:
		return fmt.Errorf("%w: empty", ErrInvalid)
	}
	for _, e := range b.Events {
		if e.SeqEpoch != b.SeqEpoch {
			return fmt.Errorf("%w: event #%d of seq_epoch %08x in a batch of %08x", ErrInvalid, e.Seq, e.SeqEpoch, b.SeqEpoch)
		}
		if e.Type == fpv1.EventType_EVENT_TYPE_UNSPECIFIED {
			return fmt.Errorf("%w: event #%d without a type", ErrInvalid, e.Seq)
		}
	}
	return nil
}

// anchorCandidates proposes a clock anchor for every boot in the batch: the
// gateway's offset for the boot it belongs to, otherwise an estimate from
// the reception time (the newest record of that boot taken as "now"). The
// database keeps the first anchor of a boot, so these are only candidates.
func anchorCandidates(b *fpv1.TelemetryBatch, receivedAtMs int64) map[uint32]anchor {
	maxUptime := map[uint32]uint64{}
	note := func(boot uint32, uptime uint64) {
		if cur, ok := maxUptime[boot]; !ok || uptime > cur {
			maxUptime[boot] = uptime
		}
	}
	for _, s := range b.Summaries {
		note(s.BootId, s.UptimeMs)
	}
	for _, e := range b.Events {
		note(e.BootId, e.UptimeMs)
	}
	out := make(map[uint32]anchor, len(maxUptime))
	for boot, up := range maxUptime {
		if boot == b.BootId && b.ClockOffsetMs != 0 {
			out[boot] = anchor{offsetMs: b.ClockOffsetMs, source: "gateway"}
		} else {
			out[boot] = anchor{offsetMs: receivedAtMs - int64(up), source: "estimated"}
		}
	}
	return out
}

// ack: everything up to the highest sequence numbers of the batch is stored
// (inserted now or already present).
func ack(b *fpv1.TelemetryBatch) *fpv1.IngestAck {
	a := &fpv1.IngestAck{}
	for _, e := range b.Events {
		a.AckedEventSeq = max(a.AckedEventSeq, e.Seq)
	}
	for _, s := range b.Summaries {
		a.AckedSummarySeq = max(a.AckedSummarySeq, s.Seq)
	}
	return a
}
