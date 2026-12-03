-- Predictive analytics (spec §8.6.2, R15): the latest insight of each kind per
-- vehicle, recomputed periodically by internal/insights.

-- +goose Up
CREATE TABLE insights (
    vehicle_id  UUID NOT NULL REFERENCES vehicles (id),
    kind        TEXT NOT NULL,          -- risk_trend | incident_risk | anomaly
    severity    TEXT NOT NULL,          -- INFO | WARN | CRITICAL
    value       DOUBLE PRECISION NOT NULL,
    message     TEXT NOT NULL,
    details     JSONB NOT NULL DEFAULT '{}',
    computed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (vehicle_id, kind)
);

-- +goose Down
DROP TABLE insights;
