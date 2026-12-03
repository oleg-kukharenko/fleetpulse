package main

import (
	"encoding/json"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"strings"

	"fleetpulse/pkg/config"
)

// emitRouteC renders one street loop of data/simulator/routes (OSRM GeoJSON)
// as a C array of microdegree points for the firmware's demo track. Points
// closer than options.spacing_m to the last kept one are dropped unless the
// direction turns by more than options.keep_turn_deg there (bends survive).
// Options: route (GeoJSON path, repository-relative), spacing_m,
// keep_turn_deg, prefix, guard.
func emitRouteC(root string, out output, sources []*config.Document) ([]byte, error) {
	o := out.Options
	route, _ := o["route"].(string)
	prefix, _ := o["prefix"].(string)
	guard, _ := o["guard"].(string)
	spacing, turn := toF(o["spacing_m"]), toF(o["keep_turn_deg"])
	if route == "" || prefix == "" || guard == "" || spacing <= 0 || turn <= 0 {
		return nil, fmt.Errorf("route_c: options route, prefix, guard, spacing_m, keep_turn_deg are required")
	}
	raw, err := os.ReadFile(filepath.Join(root, route))
	if err != nil {
		return nil, err
	}
	var f struct {
		Properties struct {
			Name   string `json:"name"`
			Source string `json:"source"`
		} `json:"properties"`
		Geometry struct {
			Coordinates [][2]float64 `json:"coordinates"` // lon, lat
		} `json:"geometry"`
	}
	if err := json.Unmarshal(raw, &f); err != nil {
		return nil, fmt.Errorf("%s: %w", route, err)
	}
	pts := decimate(f.Geometry.Coordinates, spacing, turn)
	if len(pts) < 3 {
		return nil, fmt.Errorf("%s: %d points after decimation", route, len(pts))
	}
	var b strings.Builder
	b.WriteString(banner("//", sources))
	fmt.Fprintf(&b, "// Demo track: %s (%s), %d of %d points kept (spacing %.0f m, bends > %.0f deg).\n",
		f.Properties.Name, f.Properties.Source, len(pts), len(f.Geometry.Coordinates), spacing, turn)
	fmt.Fprintf(&b, "#ifndef %s\n#define %s\n\n#include <stdint.h>\n\n", guard, guard)
	fmt.Fprintf(&b, "#define %s_LEN %d\n", prefix, len(pts))
	fmt.Fprintf(&b, "/* {lat, lon} in microdegrees; the loop closes from the last point to the first */\n")
	fmt.Fprintf(&b, "static const int32_t %s[%s_LEN][2] = {\n", prefix, prefix)
	for i, p := range pts {
		sep := ","
		if i == len(pts)-1 {
			sep = ""
		}
		fmt.Fprintf(&b, "    {%d, %d}%s\n", int32(math.Round(p[1]*1e6)), int32(math.Round(p[0]*1e6)), sep)
	}
	fmt.Fprintf(&b, "};\n\n#endif /* %s */\n", guard)
	return []byte(b.String()), nil
}

// decimate keeps the first point, then each point at least spacing metres
// from the last kept one, or where the direction turns sharper than turnDeg.
func decimate(c [][2]float64, spacing, turnDeg float64) [][2]float64 {
	if len(c) == 0 {
		return nil
	}
	if c[0] == c[len(c)-1] && len(c) > 1 { // closed loop: the wrap is implicit
		c = c[:len(c)-1]
	}
	out := [][2]float64{c[0]}
	for i := 1; i < len(c); i++ {
		last := out[len(out)-1]
		bend := false
		if i+1 < len(c) {
			bend = math.Abs(angleDiff(bearing(c[i-1], c[i]), bearing(c[i], c[i+1]))) > turnDeg
		}
		if bend || distM(last, c[i]) >= spacing {
			if distM(last, c[i]) > 0.5 { // drop duplicates
				out = append(out, c[i])
			}
		}
	}
	return out
}

func distM(a, b [2]float64) float64 {
	const r = 6371000.0
	lat := (a[1] + b[1]) / 2 * math.Pi / 180
	dx := (b[0] - a[0]) * math.Pi / 180 * math.Cos(lat) * r
	dy := (b[1] - a[1]) * math.Pi / 180 * r
	return math.Hypot(dx, dy)
}

func bearing(a, b [2]float64) float64 {
	lat := (a[1] + b[1]) / 2 * math.Pi / 180
	return math.Atan2((b[0]-a[0])*math.Cos(lat), b[1]-a[1]) * 180 / math.Pi
}

func angleDiff(a, b float64) float64 {
	d := math.Mod(b-a+540, 360) - 180
	return d
}
