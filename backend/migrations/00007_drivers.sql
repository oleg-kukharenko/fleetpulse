-- Drivers are known by phone number (the app signs in with it; the seed file
-- adds the demo company's drivers and keeps their HR record current); the card and the score read their summaries and
-- events.

-- +goose Up
ALTER TABLE drivers ADD COLUMN phone TEXT;               -- the driver's key: the app signs in with it
CREATE UNIQUE INDEX drivers_phone ON drivers (phone);
CREATE INDEX summaries_driver_time ON summaries (driver_id, time DESC);
ALTER TABLE drivers
    ADD COLUMN licensed_since    DATE,                       -- driving licence: experience
    ADD COLUMN hired_on          DATE,                       -- with the company since
    ADD COLUMN history_km        REAL NOT NULL DEFAULT 0,    -- driven for the company before FleetPulse
    ADD COLUMN history_incidents INT  NOT NULL DEFAULT 0,    -- road incidents on record before FleetPulse
    ADD COLUMN photo             TEXT;                       -- file name in the photos dir

-- +goose Down
ALTER TABLE drivers DROP COLUMN photo, DROP COLUMN history_incidents, DROP COLUMN history_km,
    DROP COLUMN hired_on, DROP COLUMN licensed_since;
DROP INDEX summaries_driver_time;
DROP INDEX drivers_phone;
ALTER TABLE drivers DROP COLUMN phone;
