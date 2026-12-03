-- The channel of a vehicle's last upload: phone (the driver's app over BLE)
-- or lte (the module's own modem while the phone is gone).

-- +goose Up
ALTER TABLE vehicles ADD COLUMN link TEXT CHECK (link IN ('phone', 'lte'));

-- +goose Down
ALTER TABLE vehicles DROP COLUMN link;
