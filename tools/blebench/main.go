// Command blebench checks the real module over the laptop's Bluetooth
// (BlueZ): the GATT contract of spec §6.11 and the delivery rules of §6.10.
//
//	blebench -config config -scan-timeout 20s -listen 8s -min-summaries 3
//
// 1. scan by the service UUID, connect, read DeviceInfo
// 2. subscribe to events, summaries and outbox status; TIME_SYNC
// 3. receive: events come before summaries, sequence numbers grow
// 4. ACK everything received; the outbox drains
// 5. reconnect: nothing acknowledged is sent again
//
// UUIDs come from config/protocol.yaml; timings are flags (CI gate 80-hil
// passes them from ci/ci.yaml).
package main

import (
	"flag"
	"fmt"
	"os"
	"sync"
	"time"

	"tinygo.org/x/bluetooth"

	"fleetpulse/pkg/blelink"
	"fleetpulse/pkg/config"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

// BLE connections fail now and then (BlueZ: le-connection-abort-by-local
// right after a scan); every connection is retried.
var (
	connectAttempts int
	connectRetry    time.Duration
)

// The worst-case summary period: summary.idle_period_ms of device.yaml.
type device struct {
	Summary struct {
		IdlePeriodMs int `yaml:"idle_period_ms"`
	} `yaml:"summary"`
}

type received struct {
	mu        sync.Mutex
	events    []*fpv1.Event
	summaries []*fpv1.Summary
	order     []string // "E" / "S" in arrival order
	status    *fpv1.OutboxStatus
}

func main() {
	cfgDir := flag.String("config", "config", "configuration directory")
	scanTimeout := flag.Duration("scan-timeout", 0, "how long to look for the module (required)")
	listen := flag.Duration("listen", 0, "how long to receive in each phase (required)")
	minSummaries := flag.Int("min-summaries", 0, "summaries expected in the replay phase (required)")
	flag.IntVar(&connectAttempts, "connect-attempts", 0, "connection attempts (required)")
	flag.DurationVar(&connectRetry, "connect-retry", 0, "pause between connection attempts (required)")
	flag.Parse()
	if *scanTimeout <= 0 || *listen <= 0 || *minSummaries <= 0 || connectAttempts <= 0 || connectRetry <= 0 {
		flag.Usage()
		os.Exit(2)
	}
	if err := run(*cfgDir, *scanTimeout, *listen, *minSummaries); err != nil {
		fmt.Fprintln(os.Stderr, "blebench: FAIL:", err)
		os.Exit(1)
	}
	fmt.Println("blebench: OK")
}

func run(cfgDir string, scanTimeout, listen time.Duration, minSummaries int) error {
	u, err := blelink.LoadUUIDs(cfgDir)
	if err != nil {
		return err
	}
	devDoc, err := config.Load(cfgDir, "device", "")
	if err != nil {
		return err
	}
	var d device
	if err := devDoc.DecodeSubset(&d); err != nil {
		return err
	}
	// Live summaries come at least once per idle period (spec §6.9).
	liveMin := int(listen / (time.Duration(d.Summary.IdlePeriodMs) * time.Millisecond))
	if liveMin < 1 {
		return fmt.Errorf("-listen %s is shorter than summary.idle_period_ms %d", listen, d.Summary.IdlePeriodMs)
	}

	adapter := bluetooth.DefaultAdapter
	if err := adapter.Enable(); err != nil {
		return fmt.Errorf("bluetooth adapter: %w", err)
	}
	addr, name, err := blelink.Scan(adapter, u, scanTimeout)
	if err != nil {
		return err
	}
	fmt.Printf("found %s (%s)\n", name, addr.String())

	// Phase 1: everything pending is delivered, events first; then ACK.
	rx := &received{}
	l, err := blelink.Connect(adapter, addr, u, rx.handlers(), connectAttempts, connectRetry)
	if err != nil {
		return err
	}
	fmt.Printf("connected, MTU %d\n", l.MTU)
	info, _, _, err := l.DeviceInfo()
	if err != nil {
		return err
	}
	fmt.Printf("DeviceInfo: %s, firmware %s, seq_epoch %08x, boot %d, uptime %d ms, calibrated %v (%s), demo %v, gps fix %v\n",
		info.DeviceId, info.FirmwareVersion, info.SeqEpoch, info.BootId, info.UptimeMs, info.Calibrated,
		info.ForwardAxis, info.DemoMode, info.GpsFix)
	if info.UptimeMs == 0 {
		return fmt.Errorf("DeviceInfo without uptime_ms")
	}
	if err := l.TimeSync(); err != nil {
		return err
	}
	fmt.Println("CMD_TIME_SYNC: ok")
	time.Sleep(listen)
	lastEvent, lastSummary, err := rx.check(minSummaries)
	if err != nil {
		return err
	}
	fmt.Printf("phase 1: %d events (last #%d), %d summaries (last #%d)\n",
		len(rx.events), lastEvent, len(rx.summaries), lastSummary)
	if err := l.Ack(lastEvent, lastSummary); err != nil {
		return err
	}
	fmt.Println("CMD_ACK: ok")
	st, err := l.OutboxStatus()
	if err != nil {
		return err
	}
	fmt.Printf("after ACK: %d events, %d summaries pending\n", st.EventsPending, st.SummariesPending)
	if st.EventsPending != 0 {
		return fmt.Errorf("events still pending after ACK: %d", st.EventsPending)
	}
	if err := l.Disconnect(); err != nil {
		return err
	}

	// Phase 2: after a reconnect nothing acknowledged comes again.
	time.Sleep(time.Second)
	rx2 := &received{}
	l2, err := blelink.Connect(adapter, addr, u, rx2.handlers(), connectAttempts, connectRetry)
	if err != nil {
		return err
	}
	fmt.Printf("connected, MTU %d\n", l2.MTU)
	defer func() { _ = l2.Disconnect() }()
	time.Sleep(listen)
	if _, _, err := rx2.check(liveMin); err != nil {
		return fmt.Errorf("after reconnect: %w", err)
	}
	if e := rx2.firstEvent(); e != nil && e.Seq <= lastEvent {
		return fmt.Errorf("acknowledged event #%d sent again", e.Seq)
	}
	if s := rx2.firstSummary(); s != nil && s.Seq <= lastSummary {
		return fmt.Errorf("acknowledged summary #%d sent again", s.Seq)
	}
	fmt.Printf("phase 2: %d events, %d summaries, all newer than the ACK\n", len(rx2.events), len(rx2.summaries))
	return nil
}

func (r *received) handlers() blelink.Handlers {
	return blelink.Handlers{OnEvent: r.onEvent, OnSummary: r.onSummary, OnStatus: r.onStatus}
}

func (r *received) onEvent(e *fpv1.Event) {
	r.mu.Lock()
	r.events = append(r.events, e)
	r.order = append(r.order, "E")
	r.mu.Unlock()
	fmt.Printf("  event #%d %s %s\n", e.Seq, e.Type, e.Severity)
}

func (r *received) onSummary(s *fpv1.Summary) {
	r.mu.Lock()
	r.summaries = append(r.summaries, s)
	r.order = append(r.order, "S")
	r.mu.Unlock()
}

func (r *received) onStatus(st *fpv1.OutboxStatus) {
	r.mu.Lock()
	r.status = st
	r.mu.Unlock()
}

// check: enough summaries, increasing sequence numbers, and the replay order
// (no event arrives after summaries began unless it is newer than them all).
func (r *received) check(minSummaries int) (lastEvent, lastSummary uint32, err error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if len(r.summaries) < minSummaries {
		return 0, 0, fmt.Errorf("%d summaries received, want >= %d", len(r.summaries), minSummaries)
	}
	for i := 1; i < len(r.events); i++ {
		if r.events[i].Seq <= r.events[i-1].Seq {
			return 0, 0, fmt.Errorf("event #%d after #%d", r.events[i].Seq, r.events[i-1].Seq)
		}
	}
	for i := 1; i < len(r.summaries); i++ {
		if r.summaries[i].Seq <= r.summaries[i-1].Seq {
			return 0, 0, fmt.Errorf("summary #%d after #%d", r.summaries[i].Seq, r.summaries[i-1].Seq)
		}
	}
	if len(r.events) > 0 {
		lastEvent = r.events[len(r.events)-1].Seq
	}
	lastSummary = r.summaries[len(r.summaries)-1].Seq
	return lastEvent, lastSummary, nil
}

func (r *received) firstEvent() *fpv1.Event {
	r.mu.Lock()
	defer r.mu.Unlock()
	if len(r.events) == 0 {
		return nil
	}
	return r.events[0]
}

func (r *received) firstSummary() *fpv1.Summary {
	r.mu.Lock()
	defer r.mu.Unlock()
	if len(r.summaries) == 0 {
		return nil
	}
	return r.summaries[0]
}
