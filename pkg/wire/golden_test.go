// Package wire holds cross-language checks of the protocol: the same messages
// encoded by the backend (Go) and by the firmware (nanopb, host_test/
// test_proto.c) must produce the bytes in proto/testdata/golden.
package wire

import (
	"encoding/hex"
	"flag"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"google.golang.org/protobuf/proto"

	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

var update = flag.Bool("update", false, "rewrite the golden files")

const goldenDir = "../../proto/testdata/golden"

// Golden messages. The firmware test builds exactly the same values.
func goldens() map[string]proto.Message {
	return map[string]proto.Message{
		"event_impact": &fpv1.Event{
			Seq: 101, SeqEpoch: 0xA1B2C3D4, UptimeMs: 123456789,
			Type: fpv1.EventType_IMPACT, Severity: fpv1.Severity_CRITICAL,
			PeakG: 2.5, Axis: fpv1.Axis_MAGNITUDE, DemoMode: true, TripSeq: 7, BootId: 3,
		},
		"event_trip_end": &fpv1.Event{
			Seq: 102, SeqEpoch: 0xA1B2C3D4, UptimeMs: 123999000,
			Type: fpv1.EventType_TRIP_END, Severity: fpv1.Severity_INFO, TripSeq: 7,
			Gps:    &fpv1.GpsFix{Lat: 51.5072, Lon: -0.1276, AltM: 35, SpeedMps: 0.25, Satellites: 6, Hdop: 1.5},
			Reason: "IGNITION_OFF", BootId: 3,
		},
		"summary_in_trip": &fpv1.Summary{
			Seq: 4242, UptimeMs: 123500000, WindowMs: 1000,
			ALongMean: -0.125, ALongMin: -0.5, ALongMax: 0.25,
			ALatMean: 0.0625, ALatMin: -0.25, ALatMax: 0.375,
			APeak: 0.75, YawRateDps: -3.5, Samples: 100,
			Gps:      &fpv1.GpsFix{Lat: 51.5072, Lon: -0.1276, AltM: 35, SpeedMps: 11.5, HeadingDeg: 90, Satellites: 6, Hdop: 1.5},
			Ignition: true, TripState: fpv1.TripState_IN_TRIP, TripSeq: 7, Calibrated: true, BootId: 3,
		},
	}
}

func TestGoldenEncoding(t *testing.T) {
	for name, msg := range goldens() {
		got, err := proto.MarshalOptions{Deterministic: true}.Marshal(msg)
		if err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		path := filepath.Join(goldenDir, name+".hex")
		if *update {
			if err := os.WriteFile(path, []byte(hex.EncodeToString(got)+"\n"), 0o644); err != nil {
				t.Fatal(err)
			}
			continue
		}
		raw, err := os.ReadFile(path)
		if err != nil {
			t.Fatalf("%s: %v (run go test ./pkg/wire -update)", name, err)
		}
		want, err := hex.DecodeString(strings.TrimSpace(string(raw)))
		if err != nil {
			t.Fatalf("%s: %v", path, err)
		}
		if string(got) != string(want) {
			t.Errorf("%s: encoding changed\n got  %x\n want %x", name, got, want)
		}
		decoded := msg.ProtoReflect().New().Interface()
		if err := proto.Unmarshal(want, decoded); err != nil || !proto.Equal(decoded, msg) {
			t.Errorf("%s: golden bytes do not decode to the message (%v)", name, err)
		}
	}
}
