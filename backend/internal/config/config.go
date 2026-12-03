// Package config is the typed configuration of the backend process
// (config/backend.yaml + config/env/<env>/backend.yaml, ADR 0001).
package config

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"fleetpulse/pkg/config"
)

// Backend is the whole backend.yaml.
type Backend struct {
	Server   Server   `yaml:"server"`
	Log      Log      `yaml:"log"`
	Database Database `yaml:"database"`
	Auth     Auth     `yaml:"auth"`
	Ingest   Ingest   `yaml:"ingest"`
	Fleet    Fleet    `yaml:"fleet"`
	Live     Live     `yaml:"live"`
	Releases Releases `yaml:"app_releases"`
	Trips    Trips    `yaml:"trips"`
	Scoring  Scoring  `yaml:"scoring"`
	Drivers  Drivers  `yaml:"drivers"`
	Alerts   Alerts   `yaml:"alerts"`
	Insights Insights `yaml:"insights"`
	Storage  Storage  `yaml:"storage"`
}

// Server is the HTTP listener.
type Server struct {
	Listen              string `yaml:"listen"`
	PublicBaseURL       string `yaml:"public_base_url"`
	ReadHeaderTimeoutMs int    `yaml:"read_header_timeout_ms"`
	ShutdownTimeoutMs   int    `yaml:"shutdown_timeout_ms"`
}

// Log selects the slog level and format.
type Log struct {
	Level  string `yaml:"level"`
	Format string `yaml:"format"`
}

// Database is the PostgreSQL / TimescaleDB connection.
type Database struct {
	URL            string `yaml:"url"`
	MigrateOnStart bool   `yaml:"migrate_on_start"`
}

// Auth holds the access secrets (from the environment).
type Auth struct {
	IngestTokens      string `yaml:"ingest_tokens"` // comma-separated
	AdminPasswordHash string `yaml:"admin_password_hash"`
	GuestReadOnly     bool   `yaml:"guest_read_only"`
}

// Tokens splits IngestTokens; empty entries are dropped.
func (a Auth) Tokens() []string {
	var out []string
	for _, t := range strings.Split(a.IngestTokens, ",") {
		if t = strings.TrimSpace(t); t != "" {
			out = append(out, t)
		}
	}
	return out
}

// Ingest configures POST /api/v1/ingest.
type Ingest struct {
	AutoRegister bool `yaml:"auto_register"`
	MaxBodyBytes int  `yaml:"max_body_bytes"`
}

// Fleet configures the vehicle status.
type Fleet struct {
	RegistryFile       string `yaml:"registry_file"` // relative to the config dir; "" = none
	OnlineThresholdMs  int    `yaml:"online_threshold_ms"`
	HistoryMaxWindowMs int    `yaml:"history_max_window_ms"`
	HistoryMaxRows     int    `yaml:"history_max_rows"`
}

// Releases is where the driver app's APKs are published.
type Releases struct {
	Dir string `yaml:"dir"`
}

// Live configures the WebSocket hub.
type Live struct {
	ClientQueueLen int `yaml:"client_queue_len"`
	WriteTimeoutMs int `yaml:"write_timeout_ms"`
}

// Trips configures trip processing (spec §8.4).
type Trips struct {
	Distance struct {
		MinSpeedMps float64 `yaml:"min_speed_mps"`
		MaxHdop     float64 `yaml:"max_hdop"`
		MaxJumpMps  float64 `yaml:"max_jump_mps"`
	} `yaml:"distance"`
	BackfillIntervalMs int `yaml:"backfill_interval_ms"`
	StaleAfterMs       int `yaml:"stale_after_ms"`
}

// Scoring configures the driver score (spec §8.5).
type Scoring struct {
	PeriodDays       int                `yaml:"period_days"`
	PenaltyScale     float64            `yaml:"penalty_scale"`
	DriverHoursFloor float64            `yaml:"driver_hours_floor"`
	TripHoursFloor   float64            `yaml:"trip_hours_floor"`
	ExcludeInjected  bool               `yaml:"exclude_injected"`
	Weights          map[string]float64 `yaml:"weights"`
}

// Drivers configures who drives which vehicle (the app and the simulator tell it in the batch).
type Drivers struct {
	SeedFile         string `yaml:"seed_file"`        // relative to the config dir; "" = none
	SeedPhotosDir    string `yaml:"seed_photos_dir"`  // the seed's photo files, relative to the config dir
	ActiveWindowMs   int    `yaml:"active_window_ms"` // a driver with data this recent is "driving now"
	ShiftWindowMs    int    `yaml:"shift_window_ms"`  // "this shift" on the driver's card: the last this long
	PhotosDir        string `yaml:"photos_dir"`       // relative to the config dir
	MinPhoneDigits   int    `yaml:"min_phone_digits"` // sign-in: a shorter number is refused
	MaxPhotoBytes    int    `yaml:"max_photo_bytes"`
	MaxRegisterBytes int    `yaml:"max_register_bytes"` // sign-in request body
}

// AlertRule is one rule of spec §8.6; the fields used depend on Kind.
type AlertRule struct {
	Name               string   `yaml:"name"`
	Title              string   `yaml:"title"`
	Description        string   `yaml:"description"`
	Recommendation     string   `yaml:"recommendation"`
	Kind               string   `yaml:"kind"`
	EventTypes         []string `yaml:"event_types"`
	MinEventSeverity   string   `yaml:"min_event_severity"`
	Count              int      `yaml:"count"`
	WindowMs           int      `yaml:"window_ms"`
	TripStates         []string `yaml:"trip_states"`
	TimeoutMs          int      `yaml:"timeout_ms"`
	InsightKinds       []string `yaml:"insight_kinds"`
	MinInsightSeverity string   `yaml:"min_insight_severity"`
	CooldownMs         int      `yaml:"cooldown_ms"` // insight: no new alert this long after the last one
	Severity           string   `yaml:"severity"`
}

// Alerts lists the alert rules.
type Alerts struct {
	AckRequiresAdmin bool        `yaml:"ack_requires_admin"`
	ExpireAfterMs    int         `yaml:"expire_after_ms"`
	OfflineCheckMs   int         `yaml:"offline_check_ms"`
	ListMaxRows      int         `yaml:"list_max_rows"`
	Rules            []AlertRule `yaml:"rules"`
}

// Insights configures the predictive analytics (spec §8.6.2, R15).
type Insights struct {
	PeriodMs          int      `yaml:"period_ms"`
	EventTypes        []string `yaml:"event_types"`
	RecentWindowMs    int      `yaml:"recent_window_ms"`
	BaselineWindowMs  int      `yaml:"baseline_window_ms"`
	RisingRatio       float64  `yaml:"rising_ratio"`
	FallingRatio      float64  `yaml:"falling_ratio"`
	MinEvents         int      `yaml:"min_events"`
	BurstWindowMs     int      `yaml:"burst_window_ms"`
	BurstElevated     int      `yaml:"burst_elevated"`
	BurstHigh         int      `yaml:"burst_high"`
	ForecastHorizonMs int      `yaml:"forecast_horizon_ms"`
	AnomalyRatio      float64  `yaml:"anomaly_ratio"`
	ActiveWindowMs    int      `yaml:"active_window_ms"`
}

// Storage holds the TimescaleDB policies of the summaries hypertable.
type Storage struct {
	ChunkIntervalDays int `yaml:"chunk_interval_days"`
	CompressAfterDays int `yaml:"compress_after_days"`
	RetainDays        int `yaml:"retain_days"`
}

// Load reads and validates config/backend.yaml for env and resolves secrets
// from the process environment.
func Load(dir, env string) (*Backend, error) {
	return LoadWith(dir, env, os.LookupEnv)
}

// LoadWith is Load with an explicit secret source (tests use placeholders).
func LoadWith(dir, env string, lookup func(string) (string, bool)) (*Backend, error) {
	doc, err := config.Load(dir, "backend", env)
	if err != nil {
		return nil, err
	}
	var b Backend
	if err := doc.DecodeWith(&b, lookup); err != nil {
		return nil, err
	}
	if f := b.Drivers.SeedFile; f != "" && !filepath.IsAbs(f) {
		b.Drivers.SeedFile = filepath.Join(dir, f)
	}
	if f := b.Fleet.RegistryFile; f != "" && !filepath.IsAbs(f) {
		b.Fleet.RegistryFile = filepath.Join(dir, f)
	}
	if f := b.Drivers.SeedPhotosDir; f != "" && !filepath.IsAbs(f) {
		b.Drivers.SeedPhotosDir = filepath.Join(dir, f)
	}
	if f := b.Drivers.PhotosDir; f != "" && !filepath.IsAbs(f) {
		b.Drivers.PhotosDir = filepath.Join(dir, f)
	}
	if len(b.Auth.Tokens()) == 0 {
		return nil, fmt.Errorf("backend: auth.ingest_tokens resolves to no token")
	}
	return &b, nil
}
