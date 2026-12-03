// Package drivers is who drives the fleet (spec §8.5): the demo company's
// drivers from the seed file (with their HR record), their card and their
// score — events per hour of driving over a period, weighted by type.
package drivers

import (
	"context"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
	"go.yaml.in/yaml/v3"

	"fleetpulse/backend/internal/config"
	"fleetpulse/backend/internal/store"
	fpv1 "fleetpulse/pkg/proto/fleetpulse/v1"
)

// SeedDriver is one entry of the seed file (data/drivers/drivers.yaml).
type SeedDriver struct {
	Name      string `yaml:"name"`
	Phone     string `yaml:"phone"` // the driver's key
	Simulated bool   `yaml:"simulated"`
	Profile   string `yaml:"profile"`  // simulated drivers: simulator.yaml drivers.profiles
	Licensed  int    `yaml:"licensed"` // year of the driving licence
	Hired     string `yaml:"hired"`    // YYYY-MM-DD
	History   struct {
		Km        float32 `yaml:"km"`
		Incidents int32   `yaml:"incidents"`
	} `yaml:"history"` // before FleetPulse was fitted
	Photo string `yaml:"photo"`
}

// ReadSeed reads the seed file.
func ReadSeed(path string) ([]SeedDriver, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var doc struct {
		Drivers []SeedDriver `yaml:"drivers"`
	}
	if err := yaml.Unmarshal(raw, &doc); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	return doc.Drivers, nil
}

// Seed upserts the drivers of the seed file (keyed by phone) and keeps their
// HR record current. Their photos are copied from photosSrc into photosDir; a
// photo uploaded from the app wins over the seed's.
func Seed(ctx context.Context, pool *pgxpool.Pool, path, photosSrc, photosDir string) error {
	list, err := ReadSeed(path)
	if err != nil {
		return err
	}
	if err := copyPhotos(list, photosSrc, photosDir); err != nil {
		return err
	}
	q := store.New(pool)
	for _, d := range list {
		if d.Phone == "" {
			return fmt.Errorf("%s: phone is required", d.Name)
		}
		phone := NormalizePhone(d.Phone)
		p := store.UpsertDriverParams{Phone: &phone, Name: d.Name, IsSimulated: d.Simulated,
			HistoryKm: d.History.Km, HistoryIncidents: d.History.Incidents}
		if d.Licensed > 0 {
			p.LicensedSince = pgtype.Date{Time: time.Date(d.Licensed, 1, 1, 0, 0, 0, 0, time.UTC), Valid: true}
		}
		if d.Hired != "" {
			t, err := time.Parse(time.DateOnly, d.Hired)
			if err != nil {
				return fmt.Errorf("%s: hired: %w", d.Name, err)
			}
			p.HiredOn = pgtype.Date{Time: t, Valid: true}
		}
		if d.Photo != "" {
			p.Photo = &d.Photo
		}
		if err := q.UpsertDriver(ctx, p); err != nil {
			return err
		}
	}
	return nil
}

// copyPhotos puts the seed's photo files where the API serves photos from.
func copyPhotos(list []SeedDriver, src, dst string) error {
	for _, d := range list {
		if d.Photo == "" {
			continue
		}
		raw, err := os.ReadFile(filepath.Join(src, filepath.Base(d.Photo)))
		if err != nil {
			return fmt.Errorf("%s: photo: %w", d.Name, err)
		}
		if err := os.MkdirAll(dst, 0o755); err != nil {
			return err
		}
		if err := os.WriteFile(filepath.Join(dst, filepath.Base(d.Photo)), raw, 0o644); err != nil {
			return fmt.Errorf("%s: photo: %w", d.Name, err)
		}
	}
	return nil
}

// Driver is one row of the leaderboard and the driver's card.
type Driver struct {
	ID              uuid.UUID        `json:"id"`
	Name            string           `json:"name"`
	Phone           *string          `json:"phone,omitempty"`
	IsSimulated     bool             `json:"is_simulated"`
	LicensedSince   *int             `json:"licensed_since,omitempty"`   // year
	ExperienceYears *int             `json:"experience_years,omitempty"` // since the licence
	HiredOn         *string          `json:"hired_on,omitempty"`         // YYYY-MM-DD
	HasPhoto        bool             `json:"has_photo"`                  // GET /api/v1/drivers/{id}/photo
	Hours           float64          `json:"hours"`                      // in a trip, over the period
	Km              float64          `json:"km"`                         // over the period
	Events          map[string]int64 `json:"events"`                     // by type, over the period
	Penalty         float64          `json:"penalty"`                    // weighted events
	Score           float64          `json:"score"`                      // 0..100
	LowData         bool             `json:"low_data"`                   // fewer hours than the floor
	Shift           Stint            `json:"shift"`                      // the current shift window
	TotalKm         float64          `json:"total_km"`                   // with the company: record + measured
	Incidents       Incidents        `json:"incidents"`
	VehicleID       *uuid.UUID       `json:"vehicle_id,omitempty"` // driving now (data within the active window)
	LastSeenAt      *time.Time       `json:"last_seen_at,omitempty"`
}

// Stint is time in a trip and distance over a window.
type Stint struct {
	Hours float64 `json:"hours"`
	Km    float64 `json:"km"`
}

// Incidents are road incidents: on record before FleetPulse, impacts it detected since.
type Incidents struct {
	Total    int64 `json:"total"`
	OnRecord int64 `json:"on_record"`
	Detected int64 `json:"detected"`
}

// Board is GET /api/v1/drivers.
type Board struct {
	PeriodDays int                `json:"period_days"`
	ShiftHours float64            `json:"shift_hours"`
	Formula    string             `json:"formula"`
	Weights    map[string]float64 `json:"weights"`
	Drivers    []Driver           `json:"drivers"`
}

// Score is clamp(100 - scale * penalty / max(hours, floor), 0, 100) (spec §8.5).
func Score(c config.Scoring, penalty, hours float64) float64 {
	return math.Max(0, math.Min(100, 100-c.PenaltyScale*penalty/math.Max(hours, c.DriverHoursFloor)))
}

// Penalty weighs the event counts by type.
func Penalty(c config.Scoring, events map[string]int64) float64 {
	p := 0.0
	for t, n := range events {
		p += c.Weights[t] * float64(n)
	}
	return p
}

// drivingStates are the trip states that count as driving time.
var drivingStates = []int16{int16(fpv1.TripState_IN_TRIP), int16(fpv1.TripState_STOPPING)}

// impactType is the event type counted as a road incident.
const impactType = "IMPACT"

// Leaderboard computes the board at now: best score first, low-data drivers last.
func Leaderboard(ctx context.Context, pool *pgxpool.Pool, sc config.Scoring, dc config.Drivers, now time.Time) (*Board, error) {
	q := store.New(pool)
	since := now.Add(-time.Duration(sc.PeriodDays) * 24 * time.Hour)
	shiftSince := now.Add(-time.Duration(dc.ShiftWindowMs) * time.Millisecond)
	list, err := q.ListDrivers(ctx)
	if err != nil {
		return nil, err
	}
	driving := func(from time.Time) (map[uuid.UUID]store.DriverDrivingRow, error) {
		rows, err := q.DriverDriving(ctx, store.DriverDrivingParams{Since: from, States: drivingStates})
		out := make(map[uuid.UUID]store.DriverDrivingRow, len(rows))
		for _, r := range rows {
			out[r.DriverID] = r
		}
		return out, err
	}
	events := func(from time.Time) (map[uuid.UUID]map[string]int64, error) {
		rows, err := q.DriverEventCounts(ctx, store.DriverEventCountsParams{Since: from, ExcludeInjected: sc.ExcludeInjected})
		out := map[uuid.UUID]map[string]int64{}
		for _, r := range rows {
			if _, weighted := sc.Weights[r.EventType]; !weighted {
				continue // trip, ignition, boot events do not score
			}
			if out[r.DriverID] == nil {
				out[r.DriverID] = map[string]int64{}
			}
			out[r.DriverID][r.EventType] = r.N
		}
		return out, err
	}
	period, err := driving(since)
	if err != nil {
		return nil, err
	}
	shift, err := driving(shiftSince)
	if err != nil {
		return nil, err
	}
	ever, err := driving(time.Unix(0, 0))
	if err != nil {
		return nil, err
	}
	ev, err := events(since)
	if err != nil {
		return nil, err
	}
	evEver, err := events(time.Unix(0, 0))
	if err != nil {
		return nil, err
	}
	last, err := q.DriverLastVehicle(ctx, since)
	if err != nil {
		return nil, err
	}
	lastBy := map[uuid.UUID]store.DriverLastVehicleRow{}
	for _, r := range last {
		lastBy[r.DriverID] = r
	}
	board := &Board{PeriodDays: sc.PeriodDays, Weights: sc.Weights, ShiftHours: hoursOf(int64(dc.ShiftWindowMs)),
		Formula: fmt.Sprintf("score = 100 − %g · penalty / max(hours, %g)", sc.PenaltyScale, sc.DriverHoursFloor)}
	active := time.Duration(dc.ActiveWindowMs) * time.Millisecond
	for _, d := range list {
		e := ev[d.ID]
		if e == nil {
			e = map[string]int64{}
		}
		hours := hoursOf(period[d.ID].DrivenMs)
		pen := Penalty(sc, e)
		detected := evEver[d.ID][impactType]
		row := Driver{ID: d.ID, Name: d.Name, Phone: d.Phone, IsSimulated: d.IsSimulated, HasPhoto: d.Photo != nil,
			Hours: round(hours, 2), Km: round(period[d.ID].Km, 1),
			Events: e, Penalty: pen, Score: round(Score(sc, pen, hours), 1), LowData: hours < sc.DriverHoursFloor,
			Shift:   Stint{Hours: round(hoursOf(shift[d.ID].DrivenMs), 2), Km: round(shift[d.ID].Km, 1)},
			TotalKm: round(float64(d.HistoryKm)+ever[d.ID].Km, 0),
			Incidents: Incidents{Total: int64(d.HistoryIncidents) + detected,
				OnRecord: int64(d.HistoryIncidents), Detected: detected}}
		if d.LicensedSince.Valid {
			y := d.LicensedSince.Time.Year()
			exp := now.Year() - y
			row.LicensedSince, row.ExperienceYears = &y, &exp
		}
		if d.HiredOn.Valid {
			h := d.HiredOn.Time.Format(time.DateOnly)
			row.HiredOn = &h
		}
		if l, ok := lastBy[d.ID]; ok {
			t := l.Time
			row.LastSeenAt = &t
			if now.Sub(t) < active {
				v := l.VehicleID
				row.VehicleID = &v
			}
		}
		board.Drivers = append(board.Drivers, row)
	}
	sort.SliceStable(board.Drivers, func(i, j int) bool {
		a, b := board.Drivers[i], board.Drivers[j]
		if a.LowData != b.LowData {
			return !a.LowData
		}
		return a.Score > b.Score
	})
	return board, nil
}

func hoursOf(ms int64) float64 { return float64(ms) / float64(time.Hour/time.Millisecond) }

func round(v float64, digits int) float64 {
	k := math.Pow(10, float64(digits))
	return math.Round(v*k) / k
}

// Photo is the photo file of a driver ("" when none).
func Photo(ctx context.Context, pool *pgxpool.Pool, dir string, id uuid.UUID) (string, error) {
	p, err := store.New(pool).DriverPhoto(ctx, id)
	if err != nil || p == nil || *p == "" {
		return "", err
	}
	return filepath.Join(dir, filepath.Base(*p)), nil
}

// NormalizePhone keeps the digits and a leading +: "+44 0744 000-001" -> "+440744000001".
func NormalizePhone(s string) string {
	var b strings.Builder
	for i, r := range strings.TrimSpace(s) {
		if (r >= '0' && r <= '9') || (r == '+' && i == 0) {
			b.WriteRune(r)
		}
	}
	return b.String()
}
