// Package vehicles is the fleet registry: the vehicle each module is fitted to
// (make, model, registration plate, VIN), loaded from data/vehicles/fleet.yaml.
package vehicles

import (
	"context"
	"fmt"
	"os"

	"github.com/jackc/pgx/v5/pgxpool"
	"go.yaml.in/yaml/v3"

	"fleetpulse/backend/internal/store"
)

// Vehicle is one entry of the registry.
type Vehicle struct {
	DeviceID  string `yaml:"device_id"`
	Make      string `yaml:"make"`
	Model     string `yaml:"model"`
	Plate     string `yaml:"plate"`
	VIN       string `yaml:"vin"`
	Simulated bool   `yaml:"simulated"`
}

// Name is how the dashboards call the vehicle: "Ford Transit Custom".
func (v Vehicle) Name() string { return v.Make + " " + v.Model }

// Read reads the registry file.
func Read(path string) ([]Vehicle, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var doc struct {
		Vehicles []Vehicle `yaml:"vehicles"`
	}
	if err := yaml.Unmarshal(raw, &doc); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	for _, v := range doc.Vehicles {
		if v.DeviceID == "" || v.Make == "" || v.Model == "" || v.Plate == "" {
			return nil, fmt.Errorf("%s: %q: device_id, make, model and plate are required", path, v.DeviceID)
		}
	}
	return doc.Vehicles, nil
}

// Seed upserts the registry's vehicles by device_id.
func Seed(ctx context.Context, pool *pgxpool.Pool, path string) error {
	list, err := Read(path)
	if err != nil {
		return err
	}
	q := store.New(pool)
	for _, v := range list {
		p := store.UpsertVehicleParams{DeviceID: v.DeviceID, Name: v.Name(), IsSimulated: v.Simulated}
		plate := v.Plate
		p.LicensePlate = &plate
		if v.VIN != "" {
			vin := v.VIN
			p.Vin = &vin
		}
		if err := q.UpsertVehicle(ctx, p); err != nil {
			return fmt.Errorf("%s: %w", v.DeviceID, err)
		}
	}
	return nil
}
