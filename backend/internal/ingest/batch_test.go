package ingest

import (
	"errors"
	"testing"

	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

func batch() *fpv1.TelemetryBatch {
	return &fpv1.TelemetryBatch{
		DeviceId: "fp-7c4fadbbe828", SeqEpoch: 0xA1B2C3D4, BootId: 3, ClockOffsetMs: 1_700_000_000_000,
		Summaries: []*fpv1.Summary{{Seq: 10, UptimeMs: 5000, BootId: 3}, {Seq: 11, UptimeMs: 6000, BootId: 3}},
		Events: []*fpv1.Event{
			{Seq: 7, SeqEpoch: 0xA1B2C3D4, UptimeMs: 4000, BootId: 2, Type: fpv1.EventType_IMPACT},
			{Seq: 8, SeqEpoch: 0xA1B2C3D4, UptimeMs: 5500, BootId: 3, Type: fpv1.EventType_HARSH_BRAKING},
		},
	}
}

func TestAnchorCandidates(t *testing.T) {
	got := anchorCandidates(batch(), 1_800_000_000_000)
	if a := got[3]; a.source != "gateway" || a.offsetMs != 1_700_000_000_000 {
		t.Errorf("boot of the gateway offset: %+v", a)
	}
	// boot 2 has no offset: estimated so that its newest record (4000) is "now"
	if a := got[2]; a.source != "estimated" || a.offsetMs != 1_800_000_000_000-4000 {
		t.Errorf("previous boot: %+v", a)
	}
	b := batch()
	b.ClockOffsetMs = 0 // no TIME_SYNC yet
	if a := anchorCandidates(b, 1_800_000_000_000)[3]; a.source != "estimated" {
		t.Errorf("without offset: %+v", a)
	}
}

func TestAck(t *testing.T) {
	a := ack(batch())
	if a.AckedEventSeq != 8 || a.AckedSummarySeq != 11 {
		t.Errorf("ack = %+v", a)
	}
}

func TestValidate(t *testing.T) {
	if err := validate(batch()); err != nil {
		t.Fatal(err)
	}
	cases := map[string]func(*fpv1.TelemetryBatch){
		"no device":   func(b *fpv1.TelemetryBatch) { b.DeviceId = "" },
		"no epoch":    func(b *fpv1.TelemetryBatch) { b.SeqEpoch = 0 },
		"empty":       func(b *fpv1.TelemetryBatch) { b.Summaries, b.Events = nil, nil },
		"mixed epoch": func(b *fpv1.TelemetryBatch) { b.Events[0].SeqEpoch = 1 },
		"no type":     func(b *fpv1.TelemetryBatch) { b.Events[0].Type = fpv1.EventType_EVENT_TYPE_UNSPECIFIED },
	}
	for name, mutate := range cases {
		b := batch()
		mutate(b)
		if err := validate(b); !errors.Is(err, ErrInvalid) {
			t.Errorf("%s: %v", name, err)
		}
	}
}
