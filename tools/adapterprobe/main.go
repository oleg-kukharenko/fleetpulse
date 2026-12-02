// Command adapterprobe checks the bus adapter (ESP32-C3, ТЗ §6.14) from this
// machine's Bluetooth: finds it by the adapter service UUID, reads
// VehicleData, subscribes and prints every notification for a while. It
// stands in for the module (S3) central when the module is not at hand.
// UUIDs come from config/protocol.yaml ble.adapter.
//
//	tools/adapterprobe.sh [-listen 15s]
package main

import (
	"flag"
	"fmt"
	"os"
	"strings"
	"time"

	"google.golang.org/protobuf/proto"
	"tinygo.org/x/bluetooth"

	"fleetpulse/pkg/config"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

func main() {
	cfgDir := flag.String("config", "config", "config directory")
	scanTimeout := flag.Duration("scan-timeout", 20*time.Second, "how long to look for the adapter")
	listen := flag.Duration("listen", 15*time.Second, "how long to print notifications")
	flag.Parse()
	if err := run(*cfgDir, *scanTimeout, *listen); err != nil {
		fmt.Fprintln(os.Stderr, "adapterprobe:", err)
		os.Exit(1)
	}
}

func uuids(cfgDir string) (service, vehicle bluetooth.UUID, prefix string, err error) {
	doc, err := config.Load(cfgDir, "protocol", "")
	if err != nil {
		return service, vehicle, "", err
	}
	var p struct {
		BLE struct {
			Adapter struct {
				DeviceNamePrefix string            `yaml:"device_name_prefix"`
				UUIDs            map[string]string `yaml:"uuids"`
			} `yaml:"adapter"`
		} `yaml:"ble"`
	}
	if err = doc.DecodeSubset(&p); err != nil {
		return service, vehicle, "", err
	}
	if service, err = bluetooth.ParseUUID(p.BLE.Adapter.UUIDs["service"]); err != nil {
		return service, vehicle, "", fmt.Errorf("ble.adapter.uuids.service: %w", err)
	}
	if vehicle, err = bluetooth.ParseUUID(p.BLE.Adapter.UUIDs["vehicle_data"]); err != nil {
		return service, vehicle, "", fmt.Errorf("ble.adapter.uuids.vehicle_data: %w", err)
	}
	return service, vehicle, p.BLE.Adapter.DeviceNamePrefix, nil
}

func show(b []byte) string {
	var v fpv1.VehicleData
	if err := proto.Unmarshal(b, &v); err != nil {
		return "undecodable: " + err.Error()
	}
	var parts []string
	add := func(name string, ok bool, val float32, unit string) {
		if ok {
			parts = append(parts, fmt.Sprintf("%s %.1f%s", name, val, unit))
		}
	}
	add("rpm", v.EngineRpm != nil, v.GetEngineRpm(), "")
	add("speed", v.SpeedKmh != nil, v.GetSpeedKmh(), " km/h")
	add("coolant", v.CoolantC != nil, v.GetCoolantC(), " °C")
	add("fuel rate", v.FuelRateLph != nil, v.GetFuelRateLph(), " L/h")
	add("hours", v.EngineHours != nil, v.GetEngineHours(), " h")
	add("fuel used", v.FuelUsedL != nil, v.GetFuelUsedL(), " L")
	add("odometer", v.OdometerKm != nil, v.GetOdometerKm(), " km")
	if len(parts) == 0 {
		parts = append(parts, "no values")
	}
	return fmt.Sprintf("%s | bus %s, %d frames/s, REC %d, age %d ms, listen-only %v",
		strings.Join(parts, ", "), v.GetBus(), v.GetFramesPerS(), v.GetRxErrors(), v.GetAgeMs(), v.GetListenOnly())
}

func run(cfgDir string, scanTimeout, listen time.Duration) error {
	service, vehicle, prefix, err := uuids(cfgDir)
	if err != nil {
		return err
	}
	a := bluetooth.DefaultAdapter
	if err := a.Enable(); err != nil {
		return fmt.Errorf("bluetooth: %w", err)
	}
	found := make(chan bluetooth.ScanResult, 1)
	timer := time.AfterFunc(scanTimeout, func() { _ = a.StopScan() })
	err = a.Scan(func(a *bluetooth.Adapter, r bluetooth.ScanResult) {
		if r.HasServiceUUID(service) || strings.HasPrefix(r.LocalName(), prefix) {
			select {
			case found <- r:
			default:
			}
			_ = a.StopScan()
		}
	})
	timer.Stop()
	if err != nil {
		return fmt.Errorf("scan: %w", err)
	}
	var r bluetooth.ScanResult
	select {
	case r = <-found:
	default:
		return fmt.Errorf("no adapter advertising %s within %s", service, scanTimeout)
	}
	fmt.Printf("found %s %s, RSSI %d dBm\n", r.LocalName(), r.Address, r.RSSI)

	dev, err := a.Connect(r.Address, bluetooth.ConnectionParams{})
	if err != nil {
		return fmt.Errorf("connect: %w", err)
	}
	defer func() { _ = dev.Disconnect() }()
	svcs, err := dev.DiscoverServices([]bluetooth.UUID{service})
	if err != nil || len(svcs) != 1 {
		return fmt.Errorf("service discovery: %d services, %w", len(svcs), err)
	}
	chars, err := svcs[0].DiscoverCharacteristics([]bluetooth.UUID{vehicle})
	if err != nil || len(chars) != 1 {
		return fmt.Errorf("characteristic discovery: %d, %w", len(chars), err)
	}
	buf := make([]byte, 256)
	n, err := chars[0].Read(buf)
	if err != nil {
		return fmt.Errorf("read: %w", err)
	}
	fmt.Println("read  ", show(buf[:n]))
	got := 0
	if err := chars[0].EnableNotifications(func(b []byte) {
		got++
		fmt.Println("notify", show(b))
	}); err != nil {
		return fmt.Errorf("subscribe: %w", err)
	}
	time.Sleep(listen)
	fmt.Printf("%d notifications in %s\n", got, listen)
	if got == 0 {
		return fmt.Errorf("no notifications")
	}
	return nil
}
