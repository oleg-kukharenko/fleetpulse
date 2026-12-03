// Package sim is the virtual fleet (spec §8.7): nodes that behave like a
// module behind its gateway and send real TelemetryBatches to the ingest.
// The backend has no simulator-specific path; only is_simulated differs.
package sim

import (
	"os"
	"path/filepath"

	"fleetpulse/pkg/config"
)

// Range is a closed interval of a config value.
type Range struct {
	Min float64 `yaml:"min"`
	Max float64 `yaml:"max"`
}

// Rates are the event rates of a driver while driving.
type Rates struct {
	HarshPerHour  float64 `yaml:"harsh_per_hour"`
	ImpactPerHour float64 `yaml:"impact_per_hour"`
}

// Backoff is an exponential retry schedule.
type Backoff struct {
	InitialBackoffMs int     `yaml:"initial_backoff_ms"`
	MaxBackoffMs     int     `yaml:"max_backoff_ms"`
	Multiplier       float64 `yaml:"multiplier"`
}

// Config is simulator.yaml plus what the simulator shares with the device
// (summary periods, detector thresholds) and the gateway (ingest path).
type Config struct {
	API struct {
		BaseURL          string  `yaml:"base_url"`
		Token            string  `yaml:"token"`
		RequestTimeoutMs int     `yaml:"request_timeout_ms"`
		Retry            Backoff `yaml:"retry"`
	} `yaml:"api"`
	Fleet struct {
		Vehicles       int    `yaml:"vehicles"`
		DeviceIDPrefix string `yaml:"device_id_prefix"`
		Seed           int64  `yaml:"seed"`
	} `yaml:"fleet"`
	BatchPeriodMs     int    `yaml:"batch_period_ms"`
	MaxPendingRecords int    `yaml:"max_pending_records"`
	RoutesDir         string `yaml:"routes_dir"`
	Motion            struct {
		SpeedMps         Range   `yaml:"speed_mps"`
		LatComfortG      float64 `yaml:"lat_comfort_g"`
		AccelG           float64 `yaml:"accel_g"`
		BrakeG           float64 `yaml:"brake_g"`
		LookaheadM       float64 `yaml:"lookahead_m"`
		CurvatureWindowM float64 `yaml:"curvature_window_m"`
		UTurnMps         float64 `yaml:"u_turn_mps"`
		NoiseG           float64 `yaml:"noise_g"`
		GPS              struct {
			Satellites uint32  `yaml:"satellites"`
			Hdop       float32 `yaml:"hdop"`
			AltM       float32 `yaml:"alt_m"`
		} `yaml:"gps"`
	} `yaml:"motion"`
	Cycle struct {
		TripS   Range `yaml:"trip_s"`
		ParkedS Range `yaml:"parked_s"`
	} `yaml:"cycle"`
	Events struct {
		HarshPerHour    float64 `yaml:"harsh_per_hour"`
		ImpactPerHour   float64 `yaml:"impact_per_hour"`
		HarshPeakRatio  Range   `yaml:"harsh_peak_ratio"`
		HarshDurationMs Range   `yaml:"harsh_duration_ms"`
		ImpactPeakRatio Range   `yaml:"impact_peak_ratio"`
	} `yaml:"events"`
	Drivers struct {
		SeedFile string           `yaml:"seed_file"`
		ShiftMs  int64            `yaml:"shift_ms"`
		Profiles map[string]Rates `yaml:"profiles"`
	} `yaml:"drivers"`
	PhoneLink struct {
		LostPerHour float64 `yaml:"lost_per_hour"`
		LostS       Range   `yaml:"lost_s"`
	} `yaml:"phone_link"`

	Routes  []*Route `yaml:"-"`
	Device  Device   `yaml:"-"`
	Gateway struct {
		API struct {
			IngestPath  string `yaml:"ingest_path"`
			DriversPath string `yaml:"drivers_path"`
		} `yaml:"api"`
	} `yaml:"-"`
}

// Device is the part of device.yaml a virtual node reproduces.
type Device struct {
	Summary struct {
		PeriodMs     int `yaml:"period_ms"`
		IdlePeriodMs int `yaml:"idle_period_ms"`
	} `yaml:"summary"`
	Detector struct {
		HarshBraking struct {
			EnterG float64 `yaml:"enter_g"`
		} `yaml:"harsh_braking"`
		HarshAccel struct {
			EnterG float64 `yaml:"enter_g"`
		} `yaml:"harsh_accel"`
		HarshCornering struct {
			EnterG float64 `yaml:"enter_g"`
		} `yaml:"harsh_cornering"`
		ImpactG       float64 `yaml:"impact_g"`
		CriticalRatio float64 `yaml:"critical_ratio"`
	} `yaml:"detector"`
}

// Load reads simulator.yaml (+ env overlay), device.yaml and gateway.yaml.
func Load(dir, env string) (*Config, error) {
	return LoadWith(dir, env, os.LookupEnv)
}

// LoadWith is Load with an explicit secret source (tests).
func LoadWith(dir, env string, lookup func(string) (string, bool)) (*Config, error) {
	doc, err := config.Load(dir, "simulator", env)
	if err != nil {
		return nil, err
	}
	var c Config
	if err := doc.DecodeWith(&c, lookup); err != nil {
		return nil, err
	}
	dev, err := config.Load(dir, "device", "")
	if err != nil {
		return nil, err
	}
	if err := dev.DecodeSubset(&c.Device); err != nil {
		return nil, err
	}
	routesDir := c.RoutesDir
	if !filepath.IsAbs(routesDir) {
		routesDir = filepath.Join(dir, routesDir)
	}
	if c.Routes, err = LoadRoutes(routesDir); err != nil {
		return nil, err
	}
	if c.Drivers.SeedFile != "" && !filepath.IsAbs(c.Drivers.SeedFile) {
		c.Drivers.SeedFile = filepath.Join(dir, c.Drivers.SeedFile)
	}
	gw, err := config.Load(dir, "gateway", "")
	if err != nil {
		return nil, err
	}
	if err := gw.DecodeSubset(&c.Gateway); err != nil {
		return nil, err
	}
	return &c, nil
}
