-- name: ListVehicles :many
SELECT v.id, v.name, v.license_plate, v.device_id, v.is_simulated, v.last_seen_at, v.vin, v.link,
       s.driver_id, d.name AS driver_name,
       s.time AS summary_time, s.ignition, s.trip_state, s.calibrated, s.demo_mode,
       s.lat, s.lon, s.speed_mps, s.gps_simulated,
       s.bus_engine_rpm, s.bus_speed_kmh, s.bus_coolant_c, s.bus_fuel_rate_lph, s.bus_engine_hours,
       s.bus_fuel_used_l, s.bus_odometer_km, s.bus_frames_per_s, s.bus_active_dtcs, s.bus_dm1_lamps
FROM vehicles v
LEFT JOIN LATERAL (
    SELECT time, driver_id, ignition, trip_state, calibrated, demo_mode, lat, lon, speed_mps, gps_simulated,
           bus_engine_rpm, bus_speed_kmh, bus_coolant_c, bus_fuel_rate_lph, bus_engine_hours,
           bus_fuel_used_l, bus_odometer_km, bus_frames_per_s, bus_active_dtcs, bus_dm1_lamps
    FROM summaries
    WHERE summaries.vehicle_id = v.id
    ORDER BY time DESC
    LIMIT 1
) s ON TRUE
LEFT JOIN drivers d ON d.id = s.driver_id
ORDER BY v.is_simulated, v.name;

-- name: CountSummaries :one
SELECT count(*) FROM summaries WHERE vehicle_id = $1;

-- name: CountEvents :one
SELECT count(*) FROM events WHERE vehicle_id = $1;

-- name: RecentSummaries :many
SELECT time, lat, lon, speed_mps, heading_deg, gps_simulated,
       a_long_min, a_long_max, a_long_mean, a_lat_min, a_lat_max, a_lat_mean, a_peak,
       trip_state, ignition, calibrated, demo_mode
FROM summaries
WHERE vehicle_id = $1 AND time > @since::timestamptz
ORDER BY time
LIMIT @max_rows::int;

-- name: RecentEvents :many
SELECT id, time, event_type, severity, peak_g, injected
FROM events
WHERE vehicle_id = $1 AND time > @since::timestamptz
ORDER BY time
LIMIT @max_rows::int;
