-- name: UpsertDriver :exec
-- The seed file (keyed by phone) keeps the HR record of its drivers current.
INSERT INTO drivers (phone, name, is_simulated, licensed_since, hired_on, history_km, history_incidents, photo)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
ON CONFLICT (phone) DO UPDATE SET name = EXCLUDED.name, is_simulated = EXCLUDED.is_simulated, licensed_since = EXCLUDED.licensed_since,
    hired_on = EXCLUDED.hired_on, history_km = EXCLUDED.history_km,
    history_incidents = EXCLUDED.history_incidents,
    photo = COALESCE(drivers.photo, EXCLUDED.photo); -- a photo uploaded from the app wins

-- name: RegisterDriver :one
-- The app signs in: a known phone gets its name updated, a new one a new driver.
INSERT INTO drivers (phone, name, is_simulated, hired_on) VALUES ($1, $2, FALSE, CURRENT_DATE)
ON CONFLICT (phone) DO UPDATE SET name = EXCLUDED.name
RETURNING id, phone, name, photo;

-- name: SetDriverPhoto :execrows
UPDATE drivers SET photo = $2 WHERE id = $1;

-- name: ListDrivers :many
SELECT id, phone, name, is_simulated, licensed_since, hired_on, history_km, history_incidents, photo
FROM drivers ORDER BY name;

-- name: DriverPhoto :one
SELECT photo FROM drivers WHERE id = $1;

-- name: DriverDriving :many
-- Time in a trip and distance per driver since @since: the windows of their
-- summaries and speed x window (the GPS speed of each 1 s window).
SELECT driver_id::uuid AS driver_id, COALESCE(sum(window_ms), 0)::bigint AS driven_ms,
       COALESCE(sum(speed_mps * window_ms) / 1e6, 0)::float8 AS km
FROM summaries
WHERE driver_id IS NOT NULL AND time > @since::timestamptz AND trip_state = ANY(@states::smallint[])
GROUP BY driver_id;

-- name: DriverEventCounts :many
SELECT driver_id::uuid AS driver_id, event_type, count(*)::bigint AS n
FROM events
WHERE driver_id IS NOT NULL AND time > @since::timestamptz AND (NOT injected OR NOT @exclude_injected::bool)
GROUP BY driver_id, event_type;

-- name: DriverLastVehicle :many
-- The vehicle each driver was in last (since @since) and when.
SELECT DISTINCT ON (driver_id) driver_id::uuid AS driver_id, vehicle_id, time
FROM summaries
WHERE driver_id IS NOT NULL AND time > @since::timestamptz
ORDER BY driver_id, time DESC;
