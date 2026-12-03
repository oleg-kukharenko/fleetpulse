package ingest

import "testing"

func TestLinkAndSimulator(t *testing.T) {
	cases := []struct {
		gateway, link string
		sim           bool
	}{
		{"app/0.4.0+abc1234", LinkPhone, false},
		{"lte", LinkLTE, false},
		{"simulator", LinkPhone, true},
		{"simulator/lte", LinkLTE, true},
		{"simulatorx", LinkPhone, false},
	}
	for _, c := range cases {
		if got := Link(c.gateway); got != c.link {
			t.Errorf("Link(%q) = %q, want %q", c.gateway, got, c.link)
		}
		if got := IsSimulator(c.gateway); got != c.sim {
			t.Errorf("IsSimulator(%q) = %v, want %v", c.gateway, got, c.sim)
		}
	}
}
