-- FleetPulse schema v1 (spec §8.3, ADR 0003). Policies of the summaries
-- hypertable (chunk interval, columnstore, retention) are applied at start-up
-- from config/backend.yaml: storage — no tunable numbers in migrations.

-- +goose Up
CREATE EXTENSION IF NOT EXISTS timescaledb;

CREATE TABLE vehicles (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name          TEXT NOT NULL,
    license_plate TEXT,
    device_id     TEXT UNIQUE NOT NULL,
    is_simulated  BOOLEAN NOT NULL DEFAULT FALSE,
    last_seen_at  TIMESTAMPTZ,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE drivers (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name         TEXT NOT NULL,
    is_simulated BOOLEAN NOT NULL DEFAULT FALSE,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE trips (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    vehicle_id   UUID NOT NULL REFERENCES vehicles (id),
    driver_id    UUID REFERENCES drivers (id),
    seq_epoch    BIGINT NOT NULL,
    trip_seq     BIGINT NOT NULL,
    started_at   TIMESTAMPTZ NOT NULL,
    ended_at     TIMESTAMPTZ,
    end_reason   TEXT,
    distance_m   DOUBLE PRECISION,
    duration_s   INT,
    events_count INT NOT NULL DEFAULT 0,
    score        REAL,
    UNIQUE (vehicle_id, seq_epoch, trip_seq)
);
CREATE INDEX trips_driver_started ON trips (driver_id, started_at DESC);

-- One clock anchor per boot of a device: uptime_ms + offset_ms = epoch ms.
-- The first value stays, so a replayed record always gets the same time.
CREATE TABLE clock_anchors (
    vehicle_id UUID NOT NULL REFERENCES vehicles (id),
    seq_epoch  BIGINT NOT NULL,
    boot_id    BIGINT NOT NULL,
    offset_ms  BIGINT NOT NULL,
    source     TEXT NOT NULL CHECK (source IN ('gateway', 'estimated')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (vehicle_id, seq_epoch, boot_id)
);

CREATE TABLE summaries (
    time          TIMESTAMPTZ NOT NULL,
    vehicle_id    UUID NOT NULL,
    seq_epoch     BIGINT NOT NULL,
    boot_id       BIGINT NOT NULL,
    summary_seq   BIGINT NOT NULL,
    trip_id       UUID,
    driver_id     UUID,
    window_ms     INT,
    a_long_mean   REAL, a_long_min REAL, a_long_max REAL,
    a_lat_mean    REAL, a_lat_min REAL, a_lat_max REAL,
    a_peak        REAL,
    yaw_rate_dps  REAL,
    samples       INT,
    lat           DOUBLE PRECISION, lon DOUBLE PRECISION,
    alt_m         REAL,
    speed_mps     REAL, heading_deg REAL, satellites SMALLINT, hdop REAL,
    gps_simulated BOOLEAN,
    ignition      BOOLEAN,
    trip_state    SMALLINT,
    trip_seq      BIGINT,
    calibrated    BOOLEAN,
    demo_mode     BOOLEAN,
    battery_mv    INT,
    outbox_pending INT,
    UNIQUE (vehicle_id, seq_epoch, summary_seq, time)
);
SELECT create_hypertable('summaries', by_range('time'));
CREATE INDEX summaries_vehicle_time ON summaries (vehicle_id, time DESC);

CREATE TABLE events (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    time        TIMESTAMPTZ NOT NULL,
    vehicle_id  UUID NOT NULL REFERENCES vehicles (id),
    seq_epoch   BIGINT NOT NULL,
    device_seq  BIGINT NOT NULL,
    boot_id     BIGINT NOT NULL,
    trip_id     UUID REFERENCES trips (id),
    trip_seq    BIGINT,
    driver_id   UUID REFERENCES drivers (id),
    event_type  TEXT NOT NULL,
    severity    TEXT NOT NULL,
    peak_g      REAL,
    duration_ms INT,
    axis        TEXT,
    reason      TEXT,
    lat         DOUBLE PRECISION, lon DOUBLE PRECISION, speed_mps REAL,
    injected    BOOLEAN NOT NULL DEFAULT FALSE,
    demo_mode   BOOLEAN NOT NULL DEFAULT FALSE,
    UNIQUE (vehicle_id, seq_epoch, device_seq)
);
CREATE INDEX events_vehicle_time ON events (vehicle_id, time DESC);
CREATE INDEX events_driver_time ON events (driver_id, time DESC);

CREATE TABLE alerts (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    vehicle_id UUID NOT NULL REFERENCES vehicles (id),
    event_id   UUID REFERENCES events (id),
    rule       TEXT NOT NULL,
    severity   TEXT NOT NULL,
    message    TEXT NOT NULL,
    acked_at   TIMESTAMPTZ,
    UNIQUE (event_id, rule)
);

CREATE TABLE notifications (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    alert_id        UUID NOT NULL REFERENCES alerts (id),
    channel         TEXT NOT NULL,
    recipient       TEXT NOT NULL DEFAULT '',
    state           TEXT NOT NULL CHECK (state IN ('pending', 'sent', 'failed')),
    attempts        INT NOT NULL DEFAULT 0,
    next_attempt_at TIMESTAMPTZ,
    external_ref    TEXT,
    last_error      TEXT,
    repeats         INT NOT NULL DEFAULT 0,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (alert_id, channel, recipient)
);

-- +goose Down
DROP TABLE notifications;
DROP TABLE alerts;
DROP TABLE events;
DROP TABLE summaries;
DROP TABLE clock_anchors;
DROP TABLE trips;
DROP TABLE drivers;
DROP TABLE vehicles;
