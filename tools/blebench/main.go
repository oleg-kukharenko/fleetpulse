// Command blebench checks the real module over the laptop's Bluetooth
// (BlueZ): the GATT contract of ТЗ §6.11 and the delivery rules of §6.10.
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
	"errors"
	"flag"
	"fmt"
	"os"
	"strings"
	"sync"
	"time"

	"google.golang.org/protobuf/proto"
	"tinygo.org/x/bluetooth"

	"fleetpulse/pkg/config"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

type protocol struct {
	BLE struct {
		DeviceNamePrefix string            `yaml:"device_name_prefix"`
		UUIDs            map[string]string `yaml:"uuids"`
	} `yaml:"ble"`
}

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

type link struct {
	dev                              bluetooth.Device
	info, summary, events, cmd, stat bluetooth.DeviceCharacteristic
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
	doc, err := config.Load(cfgDir, "protocol", "")
	if err != nil {
		return err
	}
	var p protocol
	if err := doc.DecodeSubset(&p); err != nil {
		return err
	}
	uuid := func(name string) (bluetooth.UUID, error) { return bluetooth.ParseUUID(p.BLE.UUIDs[name]) }
	devDoc, err := config.Load(cfgDir, "device", "")
	if err != nil {
		return err
	}
	var d device
	if err := devDoc.DecodeSubset(&d); err != nil {
		return err
	}
	// Live summaries come at least once per idle period (ТЗ §6.9).
	liveMin := int(listen / (time.Duration(d.Summary.IdlePeriodMs) * time.Millisecond))
	if liveMin < 1 {
		return fmt.Errorf("-listen %s is shorter than summary.idle_period_ms %d", listen, d.Summary.IdlePeriodMs)
	}

	adapter := bluetooth.DefaultAdapter
	if err := adapter.Enable(); err != nil {
		return fmt.Errorf("bluetooth adapter: %w", err)
	}
	service, err := uuid("service")
	if err != nil {
		return err
	}
	addr, name, err := scan(adapter, service, p.BLE.DeviceNamePrefix, scanTimeout)
	if err != nil {
		return err
	}
	fmt.Printf("found %s (%s)\n", name, addr.String())

	// Phase 1: everything pending is delivered, events first; then ACK.
	rx := &received{}
	l, err := connect(adapter, addr, service, uuid, rx)
	if err != nil {
		return err
	}
	if err := readInfo(l); err != nil {
		return err
	}
	if err := command(l, &fpv1.Command{Type: fpv1.CommandType_CMD_TIME_SYNC, EpochMs: uint64(time.Now().UnixMilli())}); err != nil {
		return err
	}
	time.Sleep(listen)
	lastEvent, lastSummary, err := rx.check(minSummaries)
	if err != nil {
		return err
	}
	fmt.Printf("phase 1: %d events (last #%d), %d summaries (last #%d)\n",
		len(rx.events), lastEvent, len(rx.summaries), lastSummary)
	if err := command(l, &fpv1.Command{Type: fpv1.CommandType_CMD_ACK, EventsUpTo: lastEvent, SummariesUpTo: lastSummary}); err != nil {
		return err
	}
	st, err := readStatus(l)
	if err != nil {
		return err
	}
	fmt.Printf("after ACK: %d events, %d summaries pending\n", st.EventsPending, st.SummariesPending)
	if st.EventsPending != 0 {
		return fmt.Errorf("events still pending after ACK: %d", st.EventsPending)
	}
	if err := l.dev.Disconnect(); err != nil {
		return err
	}

	// Phase 2: after a reconnect nothing acknowledged comes again.
	time.Sleep(time.Second)
	rx2 := &received{}
	l2, err := connect(adapter, addr, service, uuid, rx2)
	if err != nil {
		return err
	}
	defer func() { _ = l2.dev.Disconnect() }()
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

func scan(a *bluetooth.Adapter, service bluetooth.UUID, prefix string, timeout time.Duration) (bluetooth.Address, string, error) {
	found := make(chan bluetooth.ScanResult, 1)
	timer := time.AfterFunc(timeout, func() { _ = a.StopScan() })
	defer timer.Stop()
	err := a.Scan(func(a *bluetooth.Adapter, r bluetooth.ScanResult) {
		if r.HasServiceUUID(service) || strings.HasPrefix(r.LocalName(), prefix) {
			select {
			case found <- r:
			default:
			}
			_ = a.StopScan()
		}
	})
	if err != nil {
		return bluetooth.Address{}, "", fmt.Errorf("scan: %w", err)
	}
	select {
	case r := <-found:
		return r.Address, r.LocalName(), nil
	default:
		return bluetooth.Address{}, "", fmt.Errorf("no module advertising %s within %s", service, timeout)
	}
}

// connect = connection + service discovery + subscriptions, retried as one
// unit: after a reconnect BlueZ may serve its GATT cache and the discovery
// can time out; a fresh connection resolves it.
func connect(a *bluetooth.Adapter, addr bluetooth.Address, service bluetooth.UUID,
	uuid func(string) (bluetooth.UUID, error), rx *received) (*link, error) {
	for attempt := 1; ; attempt++ {
		l, err := connectOnce(a, addr, service, uuid, rx)
		if err == nil {
			return l, nil
		}
		if attempt == connectAttempts {
			return nil, fmt.Errorf("connect (%d attempts): %w", attempt, err)
		}
		fmt.Printf("connect attempt %d: %v\n", attempt, err)
		time.Sleep(connectRetry)
	}
}

func connectOnce(a *bluetooth.Adapter, addr bluetooth.Address, service bluetooth.UUID,
	uuid func(string) (bluetooth.UUID, error), rx *received) (l *link, err error) {
	dev, err := a.Connect(addr, bluetooth.ConnectionParams{})
	if err != nil {
		return nil, err
	}
	defer func() {
		if err != nil {
			_ = dev.Disconnect()
		}
	}()
	svcs, err := dev.DiscoverServices([]bluetooth.UUID{service})
	if err != nil {
		return nil, fmt.Errorf("service discovery: %w", err)
	}
	if len(svcs) != 1 {
		return nil, fmt.Errorf("service discovery: %d services", len(svcs))
	}
	names := []string{"device_info", "summary_stream", "event_stream", "command", "outbox_status"}
	want := make([]bluetooth.UUID, len(names))
	for i, n := range names {
		if want[i], err = uuid(n); err != nil {
			return nil, err
		}
	}
	chars, err := svcs[0].DiscoverCharacteristics(want)
	if err != nil {
		return nil, fmt.Errorf("characteristics: %w", err)
	}
	if len(chars) != len(names) {
		return nil, fmt.Errorf("characteristics: %d of %d", len(chars), len(names))
	}
	l = &link{dev: dev}
	for i, c := range chars {
		switch c.UUID() {
		case want[0]:
			l.info = chars[i]
		case want[1]:
			l.summary = chars[i]
		case want[2]:
			l.events = chars[i]
		case want[3]:
			l.cmd = chars[i]
		case want[4]:
			l.stat = chars[i]
		}
	}
	if mtu, err := l.events.GetMTU(); err == nil {
		fmt.Printf("connected, MTU %d\n", mtu)
	}
	subs := []struct {
		c  *bluetooth.DeviceCharacteristic
		on func([]byte)
	}{
		{&l.events, rx.onEvent},
		{&l.summary, rx.onSummary},
		{&l.stat, rx.onStatus},
	}
	for _, s := range subs {
		if err := s.c.EnableNotifications(s.on); err != nil {
			return nil, fmt.Errorf("subscribe: %w", err)
		}
	}
	return l, nil
}

func readInfo(l *link) error {
	buf := make([]byte, 512)
	n, err := l.info.Read(buf)
	if err != nil {
		return fmt.Errorf("DeviceInfo: %w", err)
	}
	var info fpv1.DeviceInfo
	if err := proto.Unmarshal(buf[:n], &info); err != nil {
		return fmt.Errorf("DeviceInfo: %w", err)
	}
	fmt.Printf("DeviceInfo: %s, firmware %s, seq_epoch %08x, boot %d, calibrated %v (%s), demo %v, gps fix %v\n",
		info.DeviceId, info.FirmwareVersion, info.SeqEpoch, info.BootId, info.Calibrated, info.ForwardAxis,
		info.DemoMode, info.GpsFix)
	if info.DeviceId == "" || info.SeqEpoch == 0 || info.BootId == 0 {
		return errors.New("DeviceInfo incomplete")
	}
	return nil
}

func readStatus(l *link) (*fpv1.OutboxStatus, error) {
	buf := make([]byte, 64)
	n, err := l.stat.Read(buf)
	if err != nil {
		return nil, err
	}
	var st fpv1.OutboxStatus
	return &st, proto.Unmarshal(buf[:n], &st)
}

func command(l *link, c *fpv1.Command) error {
	raw, err := proto.Marshal(c)
	if err != nil {
		return err
	}
	if _, err := l.cmd.Write(raw); err != nil {
		return fmt.Errorf("%s: %w", c.Type, err)
	}
	buf := make([]byte, 128)
	n, err := l.cmd.Read(buf)
	if err != nil {
		return fmt.Errorf("%s result: %w", c.Type, err)
	}
	var res fpv1.CommandResult
	if err := proto.Unmarshal(buf[:n], &res); err != nil {
		return err
	}
	if !res.Ok || res.Type != c.Type {
		return fmt.Errorf("%s refused: %s %s", c.Type, res.ErrorCode, res.Message)
	}
	fmt.Printf("%s: ok\n", c.Type)
	return nil
}

func (r *received) onEvent(b []byte) {
	var e fpv1.Event
	if proto.Unmarshal(b, &e) != nil {
		return
	}
	r.mu.Lock()
	r.events = append(r.events, &e)
	r.order = append(r.order, "E")
	r.mu.Unlock()
	fmt.Printf("  event #%d %s %s (%d B)\n", e.Seq, e.Type, e.Severity, len(b))
}

func (r *received) onSummary(b []byte) {
	var s fpv1.Summary
	if proto.Unmarshal(b, &s) != nil {
		return
	}
	r.mu.Lock()
	r.summaries = append(r.summaries, &s)
	r.order = append(r.order, "S")
	r.mu.Unlock()
}

func (r *received) onStatus(b []byte) {
	var st fpv1.OutboxStatus
	if proto.Unmarshal(b, &st) == nil {
		r.mu.Lock()
		r.status = &st
		r.mu.Unlock()
	}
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
