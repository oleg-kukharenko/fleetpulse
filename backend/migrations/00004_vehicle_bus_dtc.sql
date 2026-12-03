-- Bus adapter, second step (spec §6.14): DM1 active codes and lamps per summary;
-- the VIN (requested from the ECU) belongs to the vehicle.

-- +goose Up
ALTER TABLE summaries
    ADD COLUMN bus_active_dtcs SMALLINT,
    ADD COLUMN bus_dm1_lamps   SMALLINT;
ALTER TABLE vehicles ADD COLUMN vin TEXT;

-- +goose Down
ALTER TABLE vehicles DROP COLUMN vin;
ALTER TABLE summaries
    DROP COLUMN bus_active_dtcs,
    DROP COLUMN bus_dm1_lamps;
