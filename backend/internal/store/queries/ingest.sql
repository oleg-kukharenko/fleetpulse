-- name: VehicleByDevice :one
SELECT id, is_simulated FROM vehicles WHERE device_id = $1;

-- name: CreateVehicle :one
INSERT INTO vehicles (name, device_id, is_simulated)
VALUES ($1, $2, $3)
ON CONFLICT (device_id) DO UPDATE SET device_id = EXCLUDED.device_id
RETURNING id, is_simulated;

-- name: TouchVehicle :exec
UPDATE vehicles SET last_seen_at = now(), link = $2 WHERE id = $1;

-- name: SetVehicleVIN :exec
-- The VIN from the vehicle bus, when the fleet registry has none.
UPDATE vehicles SET vin = $2 WHERE id = $1 AND vin IS NULL;

-- name: DriverExists :one
SELECT EXISTS (SELECT 1 FROM drivers WHERE id = $1);

-- name: InsertClockAnchor :exec
INSERT INTO clock_anchors (vehicle_id, seq_epoch, boot_id, offset_ms, source)
VALUES ($1, $2, $3, $4, $5)
ON CONFLICT DO NOTHING;

-- name: ClockAnchors :many
SELECT boot_id, offset_ms, source FROM clock_anchors
WHERE vehicle_id = $1 AND seq_epoch = $2 AND boot_id = ANY(@boot_ids::bigint[]);

-- name: InsertSummary :batchone
INSERT INTO summaries (
    time, vehicle_id, seq_epoch, boot_id, summary_seq, driver_id, window_ms,
    a_long_mean, a_long_min, a_long_max, a_lat_mean, a_lat_min, a_lat_max,
    a_peak, yaw_rate_dps, samples,
    lat, lon, alt_m, speed_mps, heading_deg, satellites, hdop, gps_simulated,
    ignition, trip_state, trip_seq, calibrated, demo_mode, battery_mv, outbox_pending,
    bus_engine_rpm, bus_speed_kmh, bus_coolant_c, bus_fuel_rate_lph, bus_engine_hours,
    bus_fuel_used_l, bus_odometer_km, bus_frames_per_s, bus_active_dtcs, bus_dm1_lamps
) VALUES (
    $1, $2, $3, $4, $5, $6, $7,
    $8, $9, $10, $11, $12, $13,
    $14, $15, $16,
    $17, $18, $19, $20, $21, $22, $23, $24,
    $25, $26, $27, $28, $29, $30, $31,
    $32, $33, $34, $35, $36,
    $37, $38, $39, $40, $41
)
ON CONFLICT DO NOTHING
RETURNING time, summary_seq;

-- name: InsertEvent :batchone
INSERT INTO events (
    time, vehicle_id, seq_epoch, device_seq, boot_id, trip_seq, driver_id,
    event_type, severity, peak_g, duration_ms, axis, reason,
    lat, lon, speed_mps, injected, demo_mode
) VALUES (
    $1, $2, $3, $4, $5, $6, $7,
    $8, $9, $10, $11, $12, $13,
    $14, $15, $16, $17, $18
)
ON CONFLICT DO NOTHING
RETURNING id, time, device_seq, event_type, severity;

-- name: UpsertVehicle :exec
-- The fleet registry (data/vehicles/fleet.yaml) names each module's vehicle;
-- its VIN wins over one read from the vehicle bus.
INSERT INTO vehicles (device_id, name, license_plate, vin, is_simulated)
VALUES (@device_id, @name, @license_plate, @vin, @is_simulated)
ON CONFLICT (device_id) DO UPDATE SET name = EXCLUDED.name, license_plate = EXCLUDED.license_plate,
    vin = COALESCE(EXCLUDED.vin, vehicles.vin), is_simulated = EXCLUDED.is_simulated;
