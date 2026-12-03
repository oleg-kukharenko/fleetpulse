-- name: HarshCounts :many
-- Harsh events per vehicle in three windows ending now.
SELECT v.id, v.device_id, v.is_simulated,
       count(e.id) FILTER (WHERE e.time > @recent_since::timestamptz)   AS recent,
       count(e.id) FILTER (WHERE e.time > @baseline_since::timestamptz) AS baseline,
       count(e.id) FILTER (WHERE e.time > @burst_since::timestamptz)    AS burst
FROM vehicles v
LEFT JOIN events e ON e.vehicle_id = v.id
    AND e.event_type = ANY(@types::text[])
    AND e.time > @baseline_since::timestamptz
WHERE v.last_seen_at > @active_since::timestamptz
GROUP BY v.id, v.device_id, v.is_simulated;

-- name: UpsertInsight :one
INSERT INTO insights (vehicle_id, kind, severity, value, message, details, computed_at)
VALUES ($1, $2, $3, $4, $5, $6, now())
ON CONFLICT (vehicle_id, kind) DO UPDATE
SET severity = EXCLUDED.severity, value = EXCLUDED.value, message = EXCLUDED.message,
    details = EXCLUDED.details, computed_at = EXCLUDED.computed_at
RETURNING (xmax = 0) AS inserted;

-- name: ListInsights :many
SELECT i.vehicle_id, v.device_id, v.is_simulated, i.kind, i.severity, i.value, i.message, i.details, i.computed_at
FROM insights i JOIN vehicles v ON v.id = i.vehicle_id
WHERE (@vehicle_id::uuid = '00000000-0000-0000-0000-000000000000'::uuid OR i.vehicle_id = @vehicle_id::uuid)
ORDER BY v.is_simulated, v.device_id, i.kind;

-- name: DeleteStaleInsights :execrows
-- Vehicles that went quiet are no longer evaluated: drop their last insights.
DELETE FROM insights WHERE computed_at < @before::timestamptz;
