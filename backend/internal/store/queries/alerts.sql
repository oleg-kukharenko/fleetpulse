-- name: InsertAlert :one
INSERT INTO alerts (vehicle_id, event_id, rule, severity, message)
VALUES ($1, $2, $3, $4, $5)
ON CONFLICT (event_id, rule) DO NOTHING
RETURNING id, created_at, vehicle_id, event_id, rule, severity, message, acked_at;

-- name: CountEventsSince :one
SELECT count(*) FROM events
WHERE vehicle_id = $1 AND event_type = ANY(@types::text[]) AND time > @since::timestamptz;

-- name: AlertSince :one
SELECT EXISTS (
    SELECT 1 FROM alerts WHERE vehicle_id = $1 AND rule = $2 AND created_at > @since::timestamptz
);

-- name: OpenAlertExists :one
SELECT EXISTS (SELECT 1 FROM alerts WHERE vehicle_id = $1 AND rule = $2 AND acked_at IS NULL);

-- name: SilentInStates :many
-- Vehicles whose last summary is in one of the states and that sent nothing since @before.
SELECT v.id, v.device_id, v.is_simulated, v.last_seen_at
FROM vehicles v
JOIN LATERAL (
    SELECT trip_state FROM summaries s WHERE s.vehicle_id = v.id ORDER BY time DESC LIMIT 1
) last ON TRUE
WHERE v.last_seen_at < @before::timestamptz AND last.trip_state = ANY(@states::smallint[]);

-- name: ListAlerts :many
SELECT a.id, a.created_at, a.vehicle_id, a.event_id, a.rule, a.severity, a.message, a.acked_at,
       a.closed_reason, v.device_id, v.is_simulated, v.name AS vehicle_name, v.license_plate
FROM alerts a JOIN vehicles v ON v.id = a.vehicle_id
WHERE (NOT @open_only::boolean OR a.acked_at IS NULL)
ORDER BY a.created_at DESC
LIMIT @max_rows::int;

-- name: AckAlert :one
UPDATE alerts SET acked_at = now(), closed_reason = 'ack'
WHERE id = $1 AND acked_at IS NULL
RETURNING id, acked_at;

-- name: ExpireAlerts :many
-- Open alerts nobody acknowledged within the configured time are closed.
UPDATE alerts SET acked_at = now(), closed_reason = 'expired'
WHERE acked_at IS NULL AND created_at < @before::timestamptz
RETURNING id, acked_at;
