package insights

import (
	"testing"

	"fleetpulse/backend/internal/config"
)

func cfg() config.Insights {
	return config.Insights{RecentWindowMs: 900_000, BaselineWindowMs: 3_600_000, RisingRatio: 1.5, FallingRatio: 0.67,
		MinEvents: 2, BurstWindowMs: 600_000, BurstElevated: 2, BurstHigh: 4, ForecastHorizonMs: 1_800_000,
		AnomalyRatio: 2}
}

func byKind(xs []Insight) map[string]Insight {
	m := map[string]Insight{}
	for _, x := range xs {
		m[x.Kind] = x
	}
	return m
}

func TestRisingTrendAndHighIncidentRisk(t *testing.T) {
	// 6 in the last 15 min (24/h) vs 8 in the hour (8/h): rising; 5 in 10 min: HIGH
	got := byKind(Compute(cfg(), Counts{Recent: 6, Baseline: 8, Burst: 5}, 6))
	if got[KindRiskTrend].Severity != "WARN" || got[KindRiskTrend].Value < 2.9 {
		t.Errorf("trend: %+v", got[KindRiskTrend])
	}
	ir := got[KindIncidentRisk]
	if ir.Severity != "CRITICAL" || ir.Details["level"] != "HIGH" || ir.Details["expected"] != 12.0 {
		t.Errorf("incident risk: %+v", ir)
	}
	if got[KindAnomaly].Severity != "WARN" { // 24/h vs fleet median 6/h
		t.Errorf("anomaly: %+v", got[KindAnomaly])
	}
}

func TestQuietVehicle(t *testing.T) {
	got := byKind(Compute(cfg(), Counts{Recent: 0, Baseline: 1, Burst: 0}, 4))
	if got[KindRiskTrend].Severity != "INFO" || got[KindIncidentRisk].Details["level"] != "LOW" {
		t.Errorf("%+v", got)
	}
	if got[KindAnomaly].Severity != "INFO" {
		t.Errorf("anomaly: %+v", got[KindAnomaly])
	}
}

func TestElevatedAndFalling(t *testing.T) {
	got := byKind(Compute(cfg(), Counts{Recent: 2, Baseline: 20, Burst: 2}, 0))
	if got[KindIncidentRisk].Details["level"] != "ELEVATED" {
		t.Errorf("incident: %+v", got[KindIncidentRisk])
	}
	if got[KindRiskTrend].Value >= 0.67 {
		t.Errorf("falling trend: %+v", got[KindRiskTrend])
	}
	if _, ok := got[KindAnomaly]; ok {
		t.Error("anomaly without a fleet median")
	}
}

func TestMedian(t *testing.T) {
	if Median([]float64{5, 1, 3}) != 3 || Median([]float64{4, 1, 3, 2}) != 2.5 || Median(nil) != 0 {
		t.Fatal("median")
	}
}
