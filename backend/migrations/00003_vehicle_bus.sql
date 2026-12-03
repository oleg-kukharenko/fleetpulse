-- Vehicle bus data from the bus adapter (spec §6.14): Summary.vehicle, one
-- nullable column per value (NULL: the bus did not report it / no adapter).
-- Typed columns, not JSON: the values feed analytics (fuel, hours, mileage).

-- +goose Up
ALTER TABLE summaries
    ADD COLUMN bus_engine_rpm    REAL,
    ADD COLUMN bus_speed_kmh     REAL,
    ADD COLUMN bus_coolant_c     REAL,
    ADD COLUMN bus_fuel_rate_lph REAL,
    ADD COLUMN bus_engine_hours  REAL,
    ADD COLUMN bus_fuel_used_l   REAL,
    ADD COLUMN bus_odometer_km   REAL,
    ADD COLUMN bus_frames_per_s  INT;

-- +goose Down
ALTER TABLE summaries
    DROP COLUMN bus_engine_rpm,
    DROP COLUMN bus_speed_kmh,
    DROP COLUMN bus_coolant_c,
    DROP COLUMN bus_fuel_rate_lph,
    DROP COLUMN bus_engine_hours,
    DROP COLUMN bus_fuel_used_l,
    DROP COLUMN bus_odometer_km,
    DROP COLUMN bus_frames_per_s;
