package sim

import (
	"fmt"
	"math"
	"math/rand/v2"

	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

const (
	metersPerDegLat = 111_320.0
	msPerHour       = 3_600_000.0
)

// Node is one virtual vehicle: the module (trip state, sequence numbers,
// detections reported as events) and its pending records, advanced by Step.
// It is not safe for concurrent use; the runner owns it.
type Node struct {
	DeviceID string
	cfg      *Config
	rng      *rand.Rand
	linkRng  *rand.Rand // a stream of its own: phone loss does not shift the motion and the events

	phoneLostLeftMs float64 // > 0 while the driver's phone is gone

	driverID string // who drives now ("" = unknown); goes into the batch
	rates    Rates  // event rates: the driver's profile, else events.*

	seqEpoch, bootID uint32
	seq, summarySeq  uint32
	tripSeq          uint32
	uptimeMs         uint64
	startEpochMs     int64
	ignition         bool
	state            fpv1.TripState
	phaseLeftMs      float64
	sinceSummaryMs   float64

	// position on the node's street loop: distance along it, speed
	route        *Route
	s, v, cruise float64
	vPrev        float64

	// the current summary window
	win window

	Summaries []*fpv1.Summary
	Events    []*fpv1.Event
}

type window struct {
	samples                              uint32
	sumLong, minLong, maxLong            float64
	sumLat, minLat, maxLat, peak, sumYaw float64
}

func (w *window) reset() {
	*w = window{minLong: math.Inf(1), maxLong: math.Inf(-1), minLat: math.Inf(1), maxLat: math.Inf(-1)}
}

func (w *window) add(long, lat, yaw float64) {
	w.samples++
	w.sumLong += long
	w.sumLat += lat
	w.sumYaw += yaw
	w.minLong, w.maxLong = math.Min(w.minLong, long), math.Max(w.maxLong, long)
	w.minLat, w.maxLat = math.Min(w.minLat, lat), math.Max(w.maxLat, lat)
	w.peak = math.Max(w.peak, math.Hypot(long, lat))
}

// NewNode creates vehicle index i (0-based) of the fleet; startEpochMs is the
// wall time of its uptime 0 (what TIME_SYNC tells a gateway).
func NewNode(cfg *Config, i int, startEpochMs int64) *Node {
	rng := rand.New(rand.NewPCG(uint64(cfg.Fleet.Seed), uint64(i)))
	n := &Node{
		DeviceID:     fmt.Sprintf("%s%02d", cfg.Fleet.DeviceIDPrefix, i+1),
		cfg:          cfg,
		rng:          rng,
		bootID:       1,
		seq:          1,
		summarySeq:   1,
		startEpochMs: startEpochMs,
		rates:        Rates{HarshPerHour: cfg.Events.HarshPerHour, ImpactPerHour: cfg.Events.ImpactPerHour},
		state:        fpv1.TripState_IDLE,
	}
	// A run of the simulator is a fresh install of its devices: the outbox
	// epoch depends on the start time too. Reusing an epoch would map new
	// records onto the clock anchor of an earlier run (ADR 0003) and the
	// backend would drop them as duplicates.
	epochRng := rand.New(rand.NewPCG(uint64(cfg.Fleet.Seed)^uint64(startEpochMs), uint64(i)))
	for n.seqEpoch == 0 {
		n.seqEpoch = epochRng.Uint32()
	}
	n.linkRng = rand.New(rand.NewPCG(uint64(cfg.Fleet.Seed), uint64(cfg.Fleet.Vehicles+i)))
	n.route = cfg.Routes[i%len(cfg.Routes)]
	n.s = rng.Float64() * n.route.Length // spread the vehicles of a loop
	n.cruise = n.uniform(cfg.Motion.SpeedMps)
	// Start parked, part-way through, so the fleet does not move in lockstep.
	n.phaseLeftMs = n.uniform(cfg.Cycle.ParkedS) * 1000 * rng.Float64()
	n.win.reset()
	n.event(fpv1.EventType_DEVICE_BOOT, fpv1.Severity_INFO, nil)
	return n
}

func (n *Node) uniform(r Range) float64 { return r.Min + n.rng.Float64()*(r.Max-r.Min) }

// SeqEpoch is the node's outbox epoch (constant for its lifetime).
func (n *Node) SeqEpoch() uint32 { return n.seqEpoch }

// BootID is the node's current boot.
func (n *Node) BootID() uint32 { return n.bootID }

// ClockOffsetMs is epoch_ms - uptime_ms of the current boot.
func (n *Node) ClockOffsetMs() int64 { return n.startEpochMs }

// State is the node's trip state.
func (n *Node) State() fpv1.TripState { return n.state }

// Step advances the node by dtMs (a few hundred ms at most for smooth data).
func (n *Node) Step(dtMs float64) {
	n.uptimeMs += uint64(dtMs)
	n.phaseLeftMs -= dtMs
	n.stepPhone(dtMs)
	if n.phaseLeftMs <= 0 {
		n.switchPhase()
	}
	long, lat, yaw := n.drive(dtMs / 1000)
	if n.state == fpv1.TripState_IN_TRIP {
		long += n.rng.NormFloat64() * n.cfg.Motion.NoiseG
		lat += n.rng.NormFloat64() * n.cfg.Motion.NoiseG
		long, lat = n.maybeDetect(dtMs, long, lat)
	}
	n.win.add(long, lat, yaw)

	n.sinceSummaryMs += dtMs
	period := float64(n.cfg.Device.Summary.PeriodMs)
	if n.state == fpv1.TripState_IDLE {
		period = float64(n.cfg.Device.Summary.IdlePeriodMs)
	}
	if n.sinceSummaryMs >= period {
		n.summary(uint32(n.sinceSummaryMs))
		n.sinceSummaryMs = 0
	}
}

const gravity = 9.80665

// stepPhone draws the loss of the driver's phone (Poisson) and counts it down.
func (n *Node) stepPhone(dtMs float64) {
	pl := n.cfg.PhoneLink
	if n.phoneLostLeftMs > 0 {
		n.phoneLostLeftMs -= dtMs
		return
	}
	if n.linkRng.Float64() < pl.LostPerHour*dtMs/msPerHour {
		r := pl.LostS
		n.phoneLostLeftMs = (r.Min + n.linkRng.Float64()*(r.Max-r.Min)) * 1000
	}
}

// SetDriver puts a driver at the wheel: their id goes into the batches, their
// profile sets the event rates.
func (n *Node) SetDriver(id string, r Rates) { n.driverID, n.rates = id, r }

// PhoneLinked tells whether the driver's phone is with the vehicle; without
// it the node uploads over its own modem.
func (n *Node) PhoneLinked() bool { return n.phoneLostLeftMs <= 0 }

// drive moves the vehicle along its loop for dt seconds and returns the
// vehicle-frame acceleration (g) and yaw rate (deg/s) of that motion: the
// speed aims at the cruise speed, limited by the bends ahead (braking curve
// to each bend's comfort speed), changing at the accel / brake limits.
func (n *Node) drive(dt float64) (long, lat, yaw float64) {
	m := n.cfg.Motion
	target := 0.0
	if n.state == fpv1.TripState_IN_TRIP {
		target = math.Min(n.cruise,
			n.route.AllowedSpeed(n.s, m.LookaheadM, m.CurvatureWindowM, m.LatComfortG, m.BrakeG*gravity, m.UTurnMps))
	}
	switch {
	case n.v < target:
		n.v = math.Min(target, n.v+m.AccelG*gravity*dt)
	case n.v > target:
		n.v = math.Max(target, n.v-m.BrakeG*gravity*dt)
	}
	long = (n.v - n.vPrev) / dt / gravity
	n.vPrev = n.v
	n.s = n.route.wrap(n.s + n.v*dt)
	k := n.route.Curvature(n.s, m.CurvatureWindowM)
	lat = n.v * n.v * k / gravity
	yaw = n.v * k * 180 / math.Pi
	return long, lat, yaw
}

func (n *Node) switchPhase() {
	if n.state == fpv1.TripState_IN_TRIP {
		n.tripEvent(fpv1.EventType_TRIP_END, "IGNITION_OFF")
		n.ignition = false
		n.event(fpv1.EventType_IGNITION_OFF, fpv1.Severity_INFO, nil)
		n.state = fpv1.TripState_IDLE
		n.phaseLeftMs = n.uniform(n.cfg.Cycle.ParkedS) * 1000
		return
	}
	n.ignition = true
	n.event(fpv1.EventType_IGNITION_ON, fpv1.Severity_INFO, nil)
	n.tripSeq++
	n.state = fpv1.TripState_IN_TRIP
	n.tripEvent(fpv1.EventType_TRIP_START, "")
	n.phaseLeftMs = n.uniform(n.cfg.Cycle.TripS) * 1000
}

// maybeDetect draws the detections of this step (Poisson) and shapes the
// signal of the window around them, the way the module would see it.
func (n *Node) maybeDetect(dtMs, long, lat float64) (float64, float64) {
	ev := n.cfg.Events
	det := n.cfg.Device.Detector
	if n.rng.Float64() < n.rates.ImpactPerHour*dtMs/msPerHour {
		peak := det.ImpactG * n.uniform(ev.ImpactPeakRatio)
		n.detection(fpv1.EventType_IMPACT, fpv1.Axis_MAGNITUDE, peak, 0, fpv1.Severity_CRITICAL)
		return long - peak, lat
	}
	if n.rng.Float64() >= n.rates.HarshPerHour*dtMs/msPerHour {
		return long, lat
	}
	kinds := []struct {
		t     fpv1.EventType
		axis  fpv1.Axis
		enter float64
		sign  float64
	}{
		{fpv1.EventType_HARSH_BRAKING, fpv1.Axis_LONGITUDINAL, det.HarshBraking.EnterG, -1},
		{fpv1.EventType_HARSH_ACCEL, fpv1.Axis_LONGITUDINAL, det.HarshAccel.EnterG, 1},
		{fpv1.EventType_HARSH_CORNERING, fpv1.Axis_LATERAL, det.HarshCornering.EnterG, sign(lat)},
	}
	k := kinds[n.rng.IntN(len(kinds))]
	ratio := n.uniform(ev.HarshPeakRatio)
	sev := fpv1.Severity_WARN
	if ratio >= det.CriticalRatio {
		sev = fpv1.Severity_CRITICAL
	}
	peak := k.enter * ratio
	n.detection(k.t, k.axis, peak, uint32(n.uniform(ev.HarshDurationMs)), sev)
	if k.axis == fpv1.Axis_LATERAL {
		return long, k.sign * peak
	}
	return k.sign * peak, lat
}

func (n *Node) gps() *fpv1.GpsFix {
	g := n.cfg.Motion.GPS
	lat, lon, heading := n.route.LatLon(n.s)
	return &fpv1.GpsFix{Lat: lat, Lon: lon, AltM: g.AltM, SpeedMps: float32(n.v),
		HeadingDeg: float32(heading), Satellites: g.Satellites, Hdop: g.Hdop}
}

func sign(v float64) float64 {
	if v < 0 {
		return -1
	}
	return 1
}

func (n *Node) currentTrip() uint32 {
	if n.state == fpv1.TripState_IN_TRIP {
		return n.tripSeq
	}
	return 0
}

func (n *Node) event(t fpv1.EventType, sev fpv1.Severity, mutate func(*fpv1.Event)) {
	e := &fpv1.Event{Seq: n.seq, SeqEpoch: n.seqEpoch, UptimeMs: n.uptimeMs, Type: t, Severity: sev,
		TripSeq: n.currentTrip(), Gps: n.gps(), BootId: n.bootID}
	if mutate != nil {
		mutate(e)
	}
	n.seq++
	n.Events = append(n.Events, e)
}

func (n *Node) tripEvent(t fpv1.EventType, reason string) {
	trip := n.tripSeq
	n.event(t, fpv1.Severity_INFO, func(e *fpv1.Event) { e.TripSeq, e.Reason = trip, reason })
}

func (n *Node) detection(t fpv1.EventType, axis fpv1.Axis, peak float64, durationMs uint32, sev fpv1.Severity) {
	n.event(t, sev, func(e *fpv1.Event) {
		e.PeakG, e.Axis, e.DurationMs = float32(peak), axis, durationMs
	})
}

func (n *Node) summary(windowMs uint32) {
	w := &n.win
	s := &fpv1.Summary{
		Seq: n.summarySeq, UptimeMs: n.uptimeMs, WindowMs: windowMs, Samples: w.samples,
		Gps: n.gps(), Ignition: n.ignition, TripState: n.state, TripSeq: n.currentTrip(),
		Calibrated: true, BootId: n.bootID,
	}
	if w.samples > 0 {
		k := float64(w.samples)
		s.ALongMean, s.ALongMin, s.ALongMax = float32(w.sumLong/k), float32(w.minLong), float32(w.maxLong)
		s.ALatMean, s.ALatMin, s.ALatMax = float32(w.sumLat/k), float32(w.minLat), float32(w.maxLat)
		s.APeak, s.YawRateDps = float32(w.peak), float32(w.sumYaw/k)
	}
	n.summarySeq++
	n.Summaries = append(n.Summaries, s)
	w.reset()
}

// Batch returns the pending records as a TelemetryBatch (nil if none).
func (n *Node) Batch(gateway string) *fpv1.TelemetryBatch {
	if len(n.Summaries) == 0 && len(n.Events) == 0 {
		return nil
	}
	return &fpv1.TelemetryBatch{
		DeviceId: n.DeviceID, ClockOffsetMs: n.startEpochMs, SeqEpoch: n.seqEpoch, BootId: n.bootID,
		Summaries: n.Summaries, Events: n.Events, Gateway: gateway, DriverId: n.driverID,
	}
}

// Ack drops what the backend acknowledged.
func (n *Node) Ack(a *fpv1.IngestAck) {
	n.Events = dropUpTo(n.Events, a.AckedEventSeq, func(e *fpv1.Event) uint32 { return e.Seq })
	n.Summaries = dropUpTo(n.Summaries, a.AckedSummarySeq, func(s *fpv1.Summary) uint32 { return s.Seq })
}

// Trim keeps at most limit records while the API is unreachable: the oldest
// summaries go first, events are never dropped (spec §7.3).
func (n *Node) Trim(limit int) {
	if over := len(n.Summaries) + len(n.Events) - limit; over > 0 {
		n.Summaries = n.Summaries[min(over, len(n.Summaries)):]
	}
}

func dropUpTo[T any](xs []T, upTo uint32, seq func(T) uint32) []T {
	i := 0
	for i < len(xs) && seq(xs[i]) <= upTo {
		i++
	}
	return xs[i:]
}
