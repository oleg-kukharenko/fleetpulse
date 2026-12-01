package sim

import (
	"encoding/json"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"sort"
)

// Route is a closed street loop (a GeoJSON LineString from tools/routegen)
// in local metres around its first point, with cumulative distance.
type Route struct {
	Name   string
	lat0   float64
	lon0   float64
	kx     float64   // metres per degree of longitude at lat0
	x, y   []float64 // metres east / north
	cum    []float64 // distance from the start to point i
	Length float64
}

// LoadRoutes reads every *.geojson of dir (sorted by name).
func LoadRoutes(dir string) ([]*Route, error) {
	files, err := filepath.Glob(filepath.Join(dir, "*.geojson"))
	if err != nil {
		return nil, err
	}
	if len(files) == 0 {
		return nil, fmt.Errorf("no routes in %s (tools/routegen)", dir)
	}
	sort.Strings(files)
	out := make([]*Route, 0, len(files))
	for _, f := range files {
		raw, err := os.ReadFile(f)
		if err != nil {
			return nil, err
		}
		var feature struct {
			Properties struct {
				Name string `json:"name"`
			} `json:"properties"`
			Geometry struct {
				Coordinates [][2]float64 `json:"coordinates"`
			} `json:"geometry"`
		}
		if err := json.Unmarshal(raw, &feature); err != nil {
			return nil, fmt.Errorf("%s: %w", f, err)
		}
		r, err := NewRoute(feature.Properties.Name, feature.Geometry.Coordinates)
		if err != nil {
			return nil, fmt.Errorf("%s: %w", f, err)
		}
		out = append(out, r)
	}
	return out, nil
}

// NewRoute builds a route from lon,lat points; repeated points are dropped.
func NewRoute(name string, lonlat [][2]float64) (*Route, error) {
	if len(lonlat) < 3 {
		return nil, fmt.Errorf("route %s: %d points", name, len(lonlat))
	}
	r := &Route{Name: name, lat0: lonlat[0][1], lon0: lonlat[0][0]}
	r.kx = metersPerDegLat * math.Cos(r.lat0*math.Pi/180)
	for _, p := range lonlat {
		x, y := (p[0]-r.lon0)*r.kx, (p[1]-r.lat0)*metersPerDegLat
		if n := len(r.x); n > 0 && math.Hypot(x-r.x[n-1], y-r.y[n-1]) < 0.5 {
			continue
		}
		r.x, r.y = append(r.x, x), append(r.y, y)
	}
	// close the loop
	if math.Hypot(r.x[0]-r.x[len(r.x)-1], r.y[0]-r.y[len(r.y)-1]) > 0.5 {
		r.x, r.y = append(r.x, r.x[0]), append(r.y, r.y[0])
	}
	r.cum = make([]float64, len(r.x))
	for i := 1; i < len(r.x); i++ {
		r.cum[i] = r.cum[i-1] + math.Hypot(r.x[i]-r.x[i-1], r.y[i]-r.y[i-1])
	}
	r.Length = r.cum[len(r.cum)-1]
	return r, nil
}

func (r *Route) wrap(s float64) float64 {
	s = math.Mod(s, r.Length)
	if s < 0 {
		s += r.Length
	}
	return s
}

// at returns the local position and the segment heading (radians, from north
// clockwise) at distance s along the loop.
func (r *Route) at(s float64) (x, y, heading float64) {
	s = r.wrap(s)
	i := sort.SearchFloat64s(r.cum, s)
	if i == 0 {
		i = 1
	}
	if i >= len(r.cum) {
		i = len(r.cum) - 1
	}
	seg := r.cum[i] - r.cum[i-1]
	t := 0.0
	if seg > 0 {
		t = (s - r.cum[i-1]) / seg
	}
	dx, dy := r.x[i]-r.x[i-1], r.y[i]-r.y[i-1]
	return r.x[i-1] + dx*t, r.y[i-1] + dy*t, math.Atan2(dx, dy)
}

// LatLon of distance s.
func (r *Route) LatLon(s float64) (lat, lon, headingDeg float64) {
	x, y, h := r.at(s)
	deg := math.Mod(h*180/math.Pi+360, 360)
	return r.lat0 + y/metersPerDegLat, r.lon0 + x/r.kx, deg
}

// Curvature at s (1/m, signed: positive turning right): the turn between
// the chords p(s-w/2)->p(s) and p(s)->p(s+w/2), divided by w/2. Chords
// rather than segment headings: OSRM geometry has short kinks at junctions
// that would make the curvature jump from point to point.
func (r *Route) Curvature(s, window float64) float64 {
	h := window / 2
	x0, y0, _ := r.at(s - h)
	x1, y1, _ := r.at(s)
	x2, y2, _ := r.at(s + h)
	a := math.Atan2(x1-x0, y1-y0)
	b := math.Atan2(x2-x1, y2-y1)
	return math.Remainder(b-a, 2*math.Pi) / h
}

// lookaheadStepM: fine enough that a sharp bend is not missed between samples.
const lookaheadStepM = 0.5

// uTurn: a turn sharper than this at a point is a U-turn — a delivery van
// into a side street and back out; it is taken at uTurnMps.
const uTurn = 150 * math.Pi / 180

// AllowedSpeed is the highest speed at s from which every bend within
// ahead metres can still be taken at its comfort speed sqrt(g·latG/κ) (a
// U-turn at uTurnMps), braking at brakeMps2: min of sqrt(v_bend² + 2·a·d).
func (r *Route) AllowedSpeed(s, ahead, window, latG, brakeMps2, uTurnMps float64) float64 {
	allowed := math.Inf(1)
	for d := 0.0; d <= ahead; d += lookaheadStepM {
		k := math.Abs(r.Curvature(s+d, window))
		if k == 0 {
			continue
		}
		vBend := math.Sqrt(gravity * latG / k)
		if k*window/2 > uTurn {
			vBend = uTurnMps
		}
		allowed = math.Min(allowed, math.Sqrt(vBend*vBend+2*brakeMps2*d))
	}
	return allowed
}
