package drivers

import (
	"testing"

	"fleetpulse/backend/internal/config"
)

func TestScore(t *testing.T) {
	c := config.Scoring{PenaltyScale: 10, DriverHoursFloor: 1,
		Weights: map[string]float64{"HARSH_BRAKING": 2, "HARSH_ACCEL": 2, "HARSH_CORNERING": 1, "IMPACT": 3}}
	ev := map[string]int64{"HARSH_BRAKING": 1, "HARSH_CORNERING": 2, "IMPACT": 1, "TRIP_START": 5}
	if p := Penalty(c, ev); p != 7 { // 2 + 2·1 + 3; trip events weigh nothing
		t.Fatalf("penalty %v, want 7", p)
	}
	cases := []struct{ penalty, hours, want float64 }{
		{0, 5, 100},
		{7, 10, 93},  // 100 − 10·7/10
		{7, 0.5, 30}, // below the floor: divided by 1 h
		{50, 2, 0},   // clamped
	}
	for _, k := range cases {
		if got := Score(c, k.penalty, k.hours); got != k.want {
			t.Errorf("Score(%v, %v) = %v, want %v", k.penalty, k.hours, got, k.want)
		}
	}
}

func TestSeedFile(t *testing.T) {
	list, err := ReadSeed("../../../data/drivers/drivers.yaml")
	if err != nil {
		t.Fatal(err)
	}
	humans, sims := 0, 0
	names := map[string]bool{}
	for _, d := range list {
		if names[d.Name] {
			t.Errorf("duplicate driver %q", d.Name)
		}
		names[d.Name] = true
		if d.Simulated {
			sims++
			if d.Profile == "" {
				t.Errorf("%s: a simulated driver needs a profile", d.Name)
			}
		} else {
			humans++
		}
	}
	if humans == 0 || sims < 9 {
		t.Fatalf("%d real and %d simulated drivers: the app needs real ones, the 9 sim vehicles a crew", humans, sims)
	}
}

func TestNormalizePhone(t *testing.T) {
	for in, want := range map[string]string{
		"+44 0744 000 001": "+440744000001",
		" 07700-900 101 ":  "07700900101",
		"+44 (7700) 900+1": "+4477009001",
	} {
		if got := NormalizePhone(in); got != want {
			t.Errorf("NormalizePhone(%q) = %q, want %q", in, got, want)
		}
	}
}
