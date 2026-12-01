-- name: ListVehicles :many
SELECT v.id, v.name, v.license_plate, v.device_id, v.is_simulated, v.last_seen_at,
       s.time AS summary_time, s.ignition, s.trip_state, s.calibrated, s.demo_mode,
       s.lat, s.lon, s.speed_mps, s.gps_simulated
FROM vehicles v
LEFT JOIN LATERAL (
    SELECT time, ignition, trip_state, calibrated, demo_mode, lat, lon, speed_mps, gps_simulated
    FROM summaries
    WHERE summaries.vehicle_id = v.id
    ORDER BY time DESC
    LIMIT 1
) s ON TRUE
ORDER BY v.is_simulated, v.name;

-- name: CountSummaries :one
SELECT count(*) FROM summaries WHERE vehicle_id = $1;

-- name: CountEvents :one
SELECT count(*) FROM events WHERE vehicle_id = $1;
