-- How an alert was closed: by an operator's acknowledgement or by expiry
-- (alerts.expire_after_ms in config/backend.yaml).

-- +goose Up
ALTER TABLE alerts ADD COLUMN closed_reason TEXT;  -- ack | expired; NULL while open

-- +goose Down
ALTER TABLE alerts DROP COLUMN closed_reason;
