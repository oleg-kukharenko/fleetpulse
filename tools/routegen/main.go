// Command routegen turns the waypoint loops of
// data/simulator/route_waypoints.yaml into street geometry with OSRM (as
// OMNIS osrm_roadgen does) and writes data/simulator/routes/<name>.geojson.
// Run once when the waypoints change; the output is committed data.
//
//	go run ./tools/routegen -osrm https://router.project-osrm.org
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"go.yaml.in/yaml/v3"
)

type waypoints struct {
	Routes []struct {
		Name      string       `yaml:"name"`
		Waypoints [][2]float64 `yaml:"waypoints"`
	} `yaml:"routes"`
}

type osrmResponse struct {
	Code   string `json:"code"`
	Routes []struct {
		Distance float64 `json:"distance"`
		Geometry struct {
			Coordinates [][2]float64 `json:"coordinates"` // lon, lat
		} `json:"geometry"`
	} `json:"routes"`
}

func main() {
	in := flag.String("in", "data/simulator/route_waypoints.yaml", "waypoint loops")
	out := flag.String("out", "data/simulator/routes", "output directory")
	osrm := flag.String("osrm", "", "OSRM base URL (required)")
	pause := flag.Duration("pause", 1500*time.Millisecond, "pause between requests (public server etiquette)")
	flag.Parse()
	if *osrm == "" {
		flag.Usage()
		os.Exit(2)
	}
	if err := run(*in, *out, *osrm, *pause); err != nil {
		fmt.Fprintln(os.Stderr, "routegen:", err)
		os.Exit(1)
	}
}

func run(in, out, osrm string, pause time.Duration) error {
	raw, err := os.ReadFile(in)
	if err != nil {
		return err
	}
	var w waypoints
	if err := yaml.Unmarshal(raw, &w); err != nil {
		return err
	}
	client := &http.Client{Timeout: 30 * time.Second}
	for i, r := range w.Routes {
		if i > 0 {
			time.Sleep(pause)
		}
		pts := append(append([][2]float64{}, r.Waypoints...), r.Waypoints[0]) // a loop
		coords := make([]string, len(pts))
		for k, p := range pts {
			coords[k] = fmt.Sprintf("%.5f,%.5f", p[1], p[0])
		}
		url := fmt.Sprintf("%s/route/v1/driving/%s?overview=full&geometries=geojson&continue_straight=true",
			strings.TrimRight(osrm, "/"), strings.Join(coords, ";"))
		req, err := http.NewRequest(http.MethodGet, url, nil)
		if err != nil {
			return err
		}
		req.Header.Set("User-Agent", "fleetpulse-routegen/1.0")
		resp, err := client.Do(req)
		if err != nil {
			return fmt.Errorf("%s: %w", r.Name, err)
		}
		var o osrmResponse
		err = json.NewDecoder(resp.Body).Decode(&o)
		_ = resp.Body.Close()
		if err != nil {
			return fmt.Errorf("%s: OSRM response: %w", r.Name, err)
		}
		if o.Code != "Ok" || len(o.Routes) == 0 {
			return fmt.Errorf("%s: OSRM %s", r.Name, o.Code)
		}
		feature := map[string]any{
			"type": "Feature",
			"properties": map[string]any{
				"name": r.Name, "distance_m": o.Routes[0].Distance, "source": "OSRM, © OpenStreetMap contributors (ODbL)",
			},
			"geometry": map[string]any{"type": "LineString", "coordinates": o.Routes[0].Geometry.Coordinates},
		}
		b, err := json.Marshal(feature)
		if err != nil {
			return err
		}
		path := filepath.Join(out, r.Name+".geojson")
		if err := os.WriteFile(path, append(b, '\n'), 0o644); err != nil {
			return err
		}
		fmt.Printf("%s: %.1f km, %d points -> %s\n", r.Name, o.Routes[0].Distance/1000,
			len(o.Routes[0].Geometry.Coordinates), path)
	}
	return nil
}
