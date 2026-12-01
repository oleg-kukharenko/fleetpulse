// Package blelink is a BLE central for the FleetPulse module over the host's
// Bluetooth (BlueZ via tinygo.org/x/bluetooth): scan, connect, DeviceInfo,
// subscriptions, commands. Used by the HIL check (tools/blebench) and the
// laptop gateway (tools/blegw). UUIDs come from config/protocol.yaml.
package blelink

import (
	"errors"
	"fmt"
	"log/slog"
	"strings"
	"time"

	"google.golang.org/protobuf/proto"
	"tinygo.org/x/bluetooth"

	"fleetpulse/pkg/config"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

// UUIDs of the FleetPulse service (protocol.yaml ble.uuids).
type UUIDs struct {
	Service, DeviceInfo, Summaries, Events, Command, Status bluetooth.UUID
	NamePrefix                                              string
}

// LoadUUIDs reads protocol.yaml from cfgDir.
func LoadUUIDs(cfgDir string) (UUIDs, error) {
	doc, err := config.Load(cfgDir, "protocol", "")
	if err != nil {
		return UUIDs{}, err
	}
	var p struct {
		BLE struct {
			DeviceNamePrefix string            `yaml:"device_name_prefix"`
			UUIDs            map[string]string `yaml:"uuids"`
		} `yaml:"ble"`
	}
	if err := doc.DecodeSubset(&p); err != nil {
		return UUIDs{}, err
	}
	u := UUIDs{NamePrefix: p.BLE.DeviceNamePrefix}
	for name, dst := range map[string]*bluetooth.UUID{
		"service": &u.Service, "device_info": &u.DeviceInfo, "summary_stream": &u.Summaries,
		"event_stream": &u.Events, "command": &u.Command, "outbox_status": &u.Status,
	} {
		if *dst, err = bluetooth.ParseUUID(p.BLE.UUIDs[name]); err != nil {
			return UUIDs{}, fmt.Errorf("protocol.yaml ble.uuids.%s: %w", name, err)
		}
	}
	return u, nil
}

// Handlers receive the decoded notifications (from the BlueZ goroutine).
type Handlers struct {
	OnEvent   func(*fpv1.Event)
	OnSummary func(*fpv1.Summary)
	OnStatus  func(*fpv1.OutboxStatus)
}

// Link is one connection to a module.
type Link struct {
	dev                              bluetooth.Device
	info, summary, events, cmd, stat bluetooth.DeviceCharacteristic
	MTU                              uint16
}

// Scan finds the first module advertising the service (or the name prefix).
func Scan(a *bluetooth.Adapter, u UUIDs, timeout time.Duration) (bluetooth.Address, string, error) {
	found := make(chan bluetooth.ScanResult, 1)
	timer := time.AfterFunc(timeout, func() { _ = a.StopScan() })
	defer timer.Stop()
	err := a.Scan(func(a *bluetooth.Adapter, r bluetooth.ScanResult) {
		if r.HasServiceUUID(u.Service) || strings.HasPrefix(r.LocalName(), u.NamePrefix) {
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
		return bluetooth.Address{}, "", fmt.Errorf("no module advertising %s within %s", u.Service, timeout)
	}
}

// Connect = connection + discovery + subscriptions, retried as one unit:
// after a reconnect BlueZ may serve its GATT cache and the discovery can
// time out; a fresh connection resolves it.
func Connect(a *bluetooth.Adapter, addr bluetooth.Address, u UUIDs, h Handlers, attempts int,
	retry time.Duration) (*Link, error) {
	for attempt := 1; ; attempt++ {
		l, err := connectOnce(a, addr, u, h)
		if err == nil {
			return l, nil
		}
		if attempt >= attempts {
			return nil, fmt.Errorf("connect (%d attempts): %w", attempt, err)
		}
		slog.Warn("connect failed, retrying", "attempt", attempt, "err", err)
		time.Sleep(retry)
	}
}

func decode[T proto.Message](b []byte, m T, on func(T)) {
	if on != nil && proto.Unmarshal(b, m) == nil {
		on(m)
	}
}

func connectOnce(a *bluetooth.Adapter, addr bluetooth.Address, u UUIDs, h Handlers) (l *Link, err error) {
	dev, err := a.Connect(addr, bluetooth.ConnectionParams{})
	if err != nil {
		return nil, err
	}
	defer func() {
		if err != nil {
			_ = dev.Disconnect()
		}
	}()
	svcs, err := dev.DiscoverServices([]bluetooth.UUID{u.Service})
	if err != nil {
		return nil, fmt.Errorf("service discovery: %w", err)
	}
	if len(svcs) != 1 {
		return nil, fmt.Errorf("service discovery: %d services", len(svcs))
	}
	want := []bluetooth.UUID{u.DeviceInfo, u.Summaries, u.Events, u.Command, u.Status}
	chars, err := svcs[0].DiscoverCharacteristics(want)
	if err != nil {
		return nil, fmt.Errorf("characteristics: %w", err)
	}
	if len(chars) != len(want) {
		return nil, fmt.Errorf("characteristics: %d of %d", len(chars), len(want))
	}
	l = &Link{dev: dev}
	for i, c := range chars {
		switch c.UUID() {
		case u.DeviceInfo:
			l.info = chars[i]
		case u.Summaries:
			l.summary = chars[i]
		case u.Events:
			l.events = chars[i]
		case u.Command:
			l.cmd = chars[i]
		case u.Status:
			l.stat = chars[i]
		}
	}
	if mtu, err := l.events.GetMTU(); err == nil {
		l.MTU = mtu
	}
	subs := []struct {
		c  *bluetooth.DeviceCharacteristic
		on func([]byte)
	}{
		{&l.events, func(b []byte) { decode(b, &fpv1.Event{}, h.OnEvent) }},
		{&l.summary, func(b []byte) { decode(b, &fpv1.Summary{}, h.OnSummary) }},
		{&l.stat, func(b []byte) { decode(b, &fpv1.OutboxStatus{}, h.OnStatus) }},
	}
	for _, s := range subs {
		if err := s.c.EnableNotifications(s.on); err != nil {
			return nil, fmt.Errorf("subscribe: %w", err)
		}
	}
	return l, nil
}

// Disconnect closes the link.
func (l *Link) Disconnect() error { return l.dev.Disconnect() }

// Connected reports whether BlueZ still holds the connection.
func (l *Link) Connected() bool {
	ok, err := l.dev.Connected()
	return err == nil && ok
}

// DeviceInfo reads the module's identity with the wall-clock interval of
// the read (ADR 0003: offset = midpoint - uptime_ms).
func (l *Link) DeviceInfo() (info *fpv1.DeviceInfo, start, end time.Time, err error) {
	buf := make([]byte, 512)
	start = time.Now()
	n, err := l.info.Read(buf)
	end = time.Now()
	if err != nil {
		return nil, start, end, fmt.Errorf("DeviceInfo: %w", err)
	}
	info = &fpv1.DeviceInfo{}
	if err := proto.Unmarshal(buf[:n], info); err != nil {
		return nil, start, end, fmt.Errorf("DeviceInfo: %w", err)
	}
	if info.DeviceId == "" || info.SeqEpoch == 0 || info.BootId == 0 {
		return nil, start, end, errors.New("DeviceInfo incomplete")
	}
	return info, start, end, nil
}

// OutboxStatus reads the module's outbox counters.
func (l *Link) OutboxStatus() (*fpv1.OutboxStatus, error) {
	buf := make([]byte, 64)
	n, err := l.stat.Read(buf)
	if err != nil {
		return nil, err
	}
	var st fpv1.OutboxStatus
	return &st, proto.Unmarshal(buf[:n], &st)
}

// Command writes a command and reads its result; a refusal is an error.
func (l *Link) Command(c *fpv1.Command) error {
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
	return nil
}

// TimeSync sends CMD_TIME_SYNC with the current time.
func (l *Link) TimeSync() error {
	return l.Command(&fpv1.Command{Type: fpv1.CommandType_CMD_TIME_SYNC, EpochMs: uint64(time.Now().UnixMilli())})
}

// Ack sends CMD_ACK.
func (l *Link) Ack(events, summaries uint32) error {
	return l.Command(&fpv1.Command{Type: fpv1.CommandType_CMD_ACK, EventsUpTo: events, SummariesUpTo: summaries})
}
