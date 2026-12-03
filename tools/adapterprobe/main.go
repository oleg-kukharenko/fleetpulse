// Command adapterprobe checks the bus adapter (ESP32-C3, spec §6.14) from this
// machine's Bluetooth: finds it by the adapter service UUID, reads
// VehicleData, subscribes and prints every notification for a while. It
// stands in for the module (S3) central when the module is not at hand.
// With -set-bus it writes AdapterControl (the bus protocol; the adapter
// stores it and restarts). UUIDs come from config/protocol.yaml ble.adapter.
//
//	tools/adapterprobe.sh [-listen 15s]
//	tools/adapterprobe.sh -set-bus j1939|obd2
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
	setBus := flag.String("set-bus", "", "write AdapterControl: j1939 | obd2 (the adapter restarts)")
	flag.Parse()
	if err := run(*cfgDir, *scanTimeout, *listen, *setBus); err != nil {
		fmt.Fprintln(os.Stderr, "adapterprobe:", err)
		os.Exit(1)
	}
}

type adapterUUIDs struct {
	service, vehicle, control bluetooth.UUID
	prefix                    string
}

func uuids(cfgDir string) (u adapterUUIDs, err error) {
	doc, err := config.Load(cfgDir, "protocol", "")
	if err != nil {
		return u, err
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
		return u, err
	}
	for name, dst := range map[string]*bluetooth.UUID{"service": &u.service, "vehicle_data": &u.vehicle, "control": &u.control} {
		if *dst, err = bluetooth.ParseUUID(p.BLE.Adapter.UUIDs[name]); err != nil {
			return u, fmt.Errorf("ble.adapter.uuids.%s: %w", name, err)
		}
	}
	u.prefix = p.BLE.Adapter.DeviceNamePrefix
	return u, nil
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
	add("fuel level", v.FuelLevelPct != nil, v.GetFuelLevelPct(), " %")
	return fmt.Sprintf("%s | bus %s, %d frames/s, REC %d, listen-only %v, VIN %q, DTCs %d",
		strings.Join(parts, ", "), v.GetBus(), v.GetFramesPerS(), v.GetRxErrors(), v.GetListenOnly(), v.GetVin(),
		v.GetActiveDtcs())
}

func run(cfgDir string, scanTimeout, listen time.Duration, setBus string) error {
	u, err := uuids(cfgDir)
	if err != nil {
		return err
	}
	service, vehicle, prefix := u.service, u.vehicle, u.prefix
	var control []byte
	if setBus != "" {
		bus := map[string]fpv1.VehicleBus{"j1939": fpv1.VehicleBus_J1939, "obd2": fpv1.VehicleBus_OBD2}[setBus]
		if bus == fpv1.VehicleBus_VEHICLE_BUS_UNSPECIFIED {
			return fmt.Errorf("-set-bus: j1939 | obd2, not %q", setBus)
		}
		if control, err = proto.Marshal(&fpv1.AdapterControl{Bus: bus}); err != nil {
			return err
		}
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
	if control != nil {
		cc, err := svcs[0].DiscoverCharacteristics([]bluetooth.UUID{u.control})
		if err != nil || len(cc) != 1 {
			return fmt.Errorf("control characteristic: %d, %w", len(cc), err)
		}
		if _, err := cc[0].Write(control); err != nil {
			return fmt.Errorf("write AdapterControl: %w", err)
		}
		fmt.Printf("AdapterControl written: bus %s (the adapter restarts)\n", setBus)
		return nil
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
