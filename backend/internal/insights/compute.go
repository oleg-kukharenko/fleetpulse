// Package insights is the predictive analytics of the fleet (spec §8.6.2,
// R15): deterministic, explainable rules over the stored events, recomputed
// on the VPS for every active vehicle. Every insight says what it is based on.
package insights

import (
	"fmt"
	"math"
	"sort"

	"fleetpulse/backend/internal/config"
)

// Counts are a vehicle's harsh events in the windows of the config.
type Counts struct {
	Recent, Baseline, Burst int64
}

// Insight is one result for one vehicle.
type Insight struct {
	Kind     string         `json:"kind"`
	Severity string         `json:"severity"`
	Value    float64        `json:"value"`
	Message  string         `json:"message"`
	Details  map[string]any `json:"details"`
}

// Kinds of insights.
const (
	KindRiskTrend    = "risk_trend"
	KindIncidentRisk = "incident_risk"
	KindAnomaly      = "anomaly"
)

func perHour(n int64, windowMs int) float64 { return float64(n) * 3_600_000 / float64(windowMs) }

// Compute derives the insights of one vehicle; fleetMedianPerHour is the
// median recent rate of the active fleet (for the anomaly rule).
func Compute(c config.Insights, n Counts, fleetMedianPerHour float64) []Insight {
	recent := perHour(n.Recent, c.RecentWindowMs)
	base := perHour(n.Baseline, c.BaselineWindowMs)
	out := make([]Insight, 0, 3)

	// Risk trend: recent rate against the baseline rate.
	trend := Insight{Kind: KindRiskTrend, Severity: "INFO",
		Details: map[string]any{"recent_per_hour": round1(recent), "baseline_per_hour": round1(base),
			"recent_window_min": c.RecentWindowMs / 60000, "baseline_window_min": c.BaselineWindowMs / 60000}}
	switch {
	case n.Recent < int64(c.MinEvents) && n.Baseline < int64(c.MinEvents):
		trend.Message = "Not enough driving data for a trend yet"
	case base == 0 || recent/base >= c.RisingRatio:
		ratio := math.Inf(1)
		if base > 0 {
			ratio = recent / base
		}
		trend.Severity, trend.Value = "WARN", math.Min(ratio, 99)
		trend.Message = fmt.Sprintf("Risk rising: %.1f harsh events/h in the last %d min vs %.1f/h over %d min",
			recent, c.RecentWindowMs/60000, base, c.BaselineWindowMs/60000)
	case recent/base <= c.FallingRatio:
		trend.Value = recent / base
		trend.Message = fmt.Sprintf("Risk falling: %.1f harsh events/h now vs %.1f/h before", recent, base)
	default:
		trend.Value = recent / base
		trend.Message = fmt.Sprintf("Risk stable: %.1f harsh events/h", recent)
	}
	out = append(out, trend)

	// Incident risk: a burst of harsh events precedes incidents; the recent
	// rate projects the next horizon.
	expected := recent * float64(c.ForecastHorizonMs) / 3_600_000
	level, sev := "LOW", "INFO"
	switch {
	case n.Burst >= int64(c.BurstHigh):
		level, sev = "HIGH", "CRITICAL"
	case n.Burst >= int64(c.BurstElevated):
		level, sev = "ELEVATED", "WARN"
	}
	out = append(out, Insight{Kind: KindIncidentRisk, Severity: sev, Value: float64(n.Burst),
		Message: fmt.Sprintf("Incident risk %s: %d harsh events in %d min, %.0f more expected in %d min",
			level, n.Burst, c.BurstWindowMs/60000, expected, c.ForecastHorizonMs/60000),
		Details: map[string]any{"level": level, "burst": n.Burst, "burst_window_min": c.BurstWindowMs / 60000,
			"expected": round1(expected), "horizon_min": c.ForecastHorizonMs / 60000}})

	// Anomaly: this vehicle against the fleet.
	if fleetMedianPerHour > 0 {
		ratio := recent / fleetMedianPerHour
		a := Insight{Kind: KindAnomaly, Severity: "INFO", Value: ratio,
			Details: map[string]any{"vehicle_per_hour": round1(recent), "fleet_median_per_hour": round1(fleetMedianPerHour)}}
		if ratio >= c.AnomalyRatio {
			a.Severity = "WARN"
			a.Message = fmt.Sprintf("Unusual: %.1f× the fleet's harsh-event rate", ratio)
		} else {
			a.Message = fmt.Sprintf("In line with the fleet (%.1f× median)", ratio)
		}
		out = append(out, a)
	}
	return out
}

// Median of the recent per-hour rates.
func Median(rates []float64) float64 {
	if len(rates) == 0 {
		return 0
	}
	s := append([]float64(nil), rates...)
	sort.Float64s(s)
	m := len(s) / 2
	if len(s)%2 == 1 {
		return s[m]
	}
	return (s[m-1] + s[m]) / 2
}

func round1(v float64) float64 { return math.Round(v*10) / 10 }
