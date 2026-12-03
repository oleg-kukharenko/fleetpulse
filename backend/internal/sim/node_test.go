package sim

import (
	"math"
	"testing"
	"time"

	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

func testConfig(t *testing.T, env string) *Config {
	t.Helper()
	cfg, err := LoadWith("../../../config", env, func(string) (string, bool) { return "test", true })
	if err != nil {
		t.Fatal(err)
	}
	return cfg
}

func run(n *Node, ms int) {
	for i := 0; i < ms/stepMs; i++ {
		n.Step(stepMs)
	}
}

func TestNodeCycleAndSequences(t *testing.T) {
	cfg := testConfig(t, "demo") // the fastest cycles: several trips in half an hour
	n := NewNode(cfg, 0, 1_800_000_000_000)
	run(n, 30*60*1000)

	counts := map[fpv1.EventType]int{}
	var prev uint32
	for _, e := range n.Events {
		if e.Seq <= prev {
			t.Fatalf("event seq %d after %d", e.Seq, prev)
		}
		prev = e.Seq
		if e.SeqEpoch != n.SeqEpoch() || e.BootId != 1 {
			t.Fatalf("event identity: %+v", e)
		}
		counts[e.Type]++
	}
	if counts[fpv1.EventType_DEVICE_BOOT] != 1 {
		t.Errorf("DEVICE_BOOT: %d", counts[fpv1.EventType_DEVICE_BOOT])
	}
	starts, ends := counts[fpv1.EventType_TRIP_START], counts[fpv1.EventType_TRIP_END]
	if starts < 5 || starts-ends > 1 || ends > starts {
		t.Errorf("trips: %d started, %d ended", starts, ends)
	}
	if counts[fpv1.EventType_IGNITION_ON] != starts {
		t.Errorf("IGNITION_ON %d vs %d trips", counts[fpv1.EventType_IGNITION_ON], starts)
	}
	harsh := counts[fpv1.EventType_HARSH_BRAKING] + counts[fpv1.EventType_HARSH_ACCEL] + counts[fpv1.EventType_HARSH_CORNERING]
	if harsh == 0 {
		t.Error("no harsh events in half an hour of dev rates")
	}

	prev = 0
	for _, s := range n.Summaries {
		if s.Seq != prev+1 {
			t.Fatalf("summary seq %d after %d", s.Seq, prev)
		}
		prev = s.Seq
		if s.Gps == nil || s.Samples == 0 {
			t.Fatalf("summary without data: %+v", s)
		}
		if s.TripState == fpv1.TripState_IN_TRIP && (s.TripSeq == 0 || !s.Ignition) {
			t.Fatalf("in-trip summary: %+v", s)
		}
	}
}

func TestDetectionsPassTheDeviceThresholds(t *testing.T) {
	cfg := testConfig(t, "dev")
	cfg.Events.HarshPerHour, cfg.Events.ImpactPerHour = 600, 60
	n := NewNode(cfg, 1, 0)
	run(n, 60*60*1000)
	det := cfg.Device.Detector
	enter := map[fpv1.EventType]float64{
		fpv1.EventType_HARSH_BRAKING:   det.HarshBraking.EnterG,
		fpv1.EventType_HARSH_ACCEL:     det.HarshAccel.EnterG,
		fpv1.EventType_HARSH_CORNERING: det.HarshCornering.EnterG,
		fpv1.EventType_IMPACT:          det.ImpactG,
	}
	seen := 0
	for _, e := range n.Events {
		th, ok := enter[e.Type]
		if !ok {
			continue
		}
		seen++
		if float64(e.PeakG) < th {
			t.Errorf("%s peak %.2f below the device threshold %.2f", e.Type, e.PeakG, th)
		}
		if e.TripSeq == 0 {
			t.Errorf("%s outside a trip", e.Type)
		}
		critical := e.Type == fpv1.EventType_IMPACT || float64(e.PeakG) >= det.CriticalRatio*th-1e-6
		if (e.Severity == fpv1.Severity_CRITICAL) != critical {
			t.Errorf("%s peak %.2f severity %s", e.Type, e.PeakG, e.Severity)
		}
	}
	if seen < 50 {
		t.Fatalf("only %d detections", seen)
	}
}

func TestAckAndTrim(t *testing.T) {
	n := NewNode(testConfig(t, "dev"), 2, 0)
	run(n, 120*1000)
	b := n.Batch("simulator")
	lastE, lastS := b.Events[len(b.Events)-1].Seq, b.Summaries[len(b.Summaries)-1].Seq
	run(n, 10*1000)
	n.Ack(&fpv1.IngestAck{AckedEventSeq: lastE, AckedSummarySeq: lastS})
	for _, e := range n.Events {
		if e.Seq <= lastE {
			t.Fatalf("acked event %d kept", e.Seq)
		}
	}
	if len(n.Summaries) == 0 || n.Summaries[0].Seq != lastS+1 {
		t.Fatalf("summaries after ack start at %v", n.Summaries)
	}

	run(n, 600*1000)
	events := len(n.Events)
	n.Trim(events + 3)
	if len(n.Events) != events || len(n.Summaries) != 3 {
		t.Fatalf("trim: %d events (want %d), %d summaries", len(n.Events), events, len(n.Summaries))
	}
}

func TestSameSeedSameFleet(t *testing.T) {
	cfg := testConfig(t, "dev")
	a, b := NewNode(cfg, 0, 0), NewNode(cfg, 0, 0)
	run(a, 300*1000)
	run(b, 300*1000)
	if a.SeqEpoch() != b.SeqEpoch() || len(a.Events) != len(b.Events) || len(a.Summaries) != len(b.Summaries) {
		t.Fatal("same seed, different fleet")
	}
	if c := NewNode(cfg, 1, 0); c.SeqEpoch() == a.SeqEpoch() || c.DeviceID == a.DeviceID {
		t.Fatal("two vehicles share an identity")
	}
}

func TestRestartIsANewEpoch(t *testing.T) {
	cfg := testConfig(t, "dev")
	first, second := NewNode(cfg, 0, 1_800_000_000_000), NewNode(cfg, 0, 1_800_000_600_000)
	if first.SeqEpoch() == second.SeqEpoch() {
		t.Fatal("a restarted simulator reuses the outbox epoch: its records would collide with the first run")
	}
}

func TestDrivingFollowsTheStreets(t *testing.T) {
	cfg := testConfig(t, "dev")
	cfg.Events.HarshPerHour, cfg.Events.ImpactPerHour = 0, 0
	cfg.Motion.NoiseG = 0
	n := NewNode(cfg, 0, 0)
	n.state, n.ignition = fpv1.TripState_IN_TRIP, true
	n.phaseLeftMs = 1e12 // stay in the trip
	maxLat, minV, maxV := 0.0, 1e9, 0.0
	for i := 0; i < 600*10; i++ { // 10 min
		_, lat, _ := n.drive(0.1)
		maxLat = math.Max(maxLat, math.Abs(lat))
		if i > 300 { // after the start-up
			minV, maxV = math.Min(minV, n.v), math.Max(maxV, n.v)
		}
		la, lo, _ := n.route.LatLon(n.s)
		if math.Abs(la-51.51) > 0.05 || math.Abs(lo+0.12) > 0.08 {
			t.Fatalf("left central London: %.4f, %.4f", la, lo)
		}
	}
	// the bend speed limit keeps cornering near the comfort level (U-turns
	// out of side streets and the 100 ms step overshoot it a little)
	if maxLat > cfg.Motion.LatComfortG*2 {
		t.Errorf("max lateral %.2f g, comfort %.2f g", maxLat, cfg.Motion.LatComfortG)
	}
	if maxLat < 0.05 {
		t.Errorf("no cornering at all: %.3f g", maxLat)
	}
	if !(minV < maxV*0.7) {
		t.Errorf("no slowing for bends: speed %.1f..%.1f m/s", minV, maxV)
	}
}

func TestPhoneLossAndReturn(t *testing.T) {
	cfg := testConfig(t, "dev")
	cfg.PhoneLink.LostPerHour = 3600 * 10 // lost within the first steps
	cfg.PhoneLink.LostS = Range{Min: 5, Max: 5}
	n := NewNode(cfg, 0, 0)
	if !n.PhoneLinked() {
		t.Fatal("a new node starts with its phone")
	}
	for i := 0; i < 10 && n.PhoneLinked(); i++ {
		n.Step(100)
	}
	if n.PhoneLinked() {
		t.Fatal("phone never lost")
	}
	cfg.PhoneLink.LostPerHour = 0
	for i := 0; i < 49; i++ {
		n.Step(100)
	}
	if n.PhoneLinked() {
		t.Fatal("phone back before lost_s")
	}
	n.Step(200)
	if !n.PhoneLinked() {
		t.Fatal("phone not back after lost_s")
	}
}

func TestShiftRotation(t *testing.T) {
	crew := []crewMember{{id: "a"}, {id: "b"}, {id: "c"}, {id: "d"}}
	at := time.UnixMilli
	const shift = 1000
	// in one shift every vehicle has its own driver
	seen := map[string]bool{}
	for i := 0; i < 3; i++ {
		d, _ := shiftDriver(crew, i, at(500), shift)
		if seen[d.id] {
			t.Fatalf("driver %s on two vehicles in one shift", d.id)
		}
		seen[d.id] = true
	}
	// the next shift moves everyone by one vehicle
	d0, _ := shiftDriver(crew, 0, at(500), shift)
	d1, _ := shiftDriver(crew, 0, at(1500), shift)
	if d0.id == d1.id {
		t.Fatal("no rotation between shifts")
	}
	if _, ok := shiftDriver(nil, 0, at(0), shift); ok {
		t.Fatal("a driver without a crew")
	}
}

func TestDriverProfileScalesEvents(t *testing.T) {
	cfg := testConfig(t, "dev")
	count := func(p string) int {
		n := NewNode(cfg, 0, 0)
		n.SetDriver("d", cfg.Drivers.Profiles[p])
		n.state, n.ignition = fpv1.TripState_IN_TRIP, true
		n.phaseLeftMs = 1e12
		run(n, 4*3600*1000)
		harsh := 0
		for _, e := range n.Events {
			if e.Type == fpv1.EventType_HARSH_BRAKING || e.Type == fpv1.EventType_HARSH_ACCEL || e.Type == fpv1.EventType_HARSH_CORNERING {
				harsh++
			}
		}
		return harsh
	}
	if calm, aggressive := count("calm"), count("aggressive"); aggressive <= 3*calm || aggressive == 0 {
		t.Fatalf("aggressive %d harsh events vs calm %d in 4 h", aggressive, calm)
	}
}
