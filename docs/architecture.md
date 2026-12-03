# Architecture

This document describes how FleetPulse is put together: the components, the
data paths between them, how delivery is made reliable, how time is assigned
to records from devices without a clock, how settings reach every component,
and how the server turns stored data into alerts, insights and driver scores.

FleetPulse is a prototype. The data path was exercised end to end on a bench
(one real logger module, one bus adapter on a J1939 emulator, an LTE modem, a
phone and a server); the rest of the demo fleet is simulated. See
[testing.md](testing.md) for what has and has not been verified.

## 1. Components

```mermaid
flowchart LR
  subgraph Vehicle
    BA["Bus adapter<br/>ESP32-S3 + SN65HVD230<br/>OBD-II / J1939"]
    M["Logger module<br/>ESP32-S3 + ICM-20948 + GPS<br/>events · trips · outbox"]
    LTE["LTE modem<br/>A7670E (series) / SIM7600E-H (bench)"]
    BA -- "BLE: VehicleData" --> M
    M -- "UART / PPP" --> LTE
  end
  P["Driver app<br/>Flutter, Android<br/>BLE gateway + offline queue"]
  S["API server (Go)<br/>ingest · alerts · insights · drivers"]
  DB[("TimescaleDB<br/>PostgreSQL 16")]
  D["Dashboard<br/>SvelteKit + Leaflet"]
  SIM["Fleet simulator<br/>9 vehicles, OSRM routes"]
  M -- "BLE: Summary / Event" --> P
  P -- "HTTPS protobuf" --> S
  LTE -. "HTTPS protobuf, after 60 s without the phone" .-> S
  SIM -- "HTTPS protobuf" --> S
  S --- DB
  S -- "REST + WebSocket" --> D
  S -- "REST" --> P
```

| Component | Runs on | Source | Role |
|---|---|---|---|
| Logger module | ESP32-S3 in the vehicle | `firmware/esp32s3/` | IMU sampling at 100 Hz, mounting calibration, harsh-event and impact detection, trip state machine, GPS, one-second summaries, the outbox, BLE peripheral (to the phone) and BLE central (to the bus adapter), LTE fallback |
| Bus adapter | ESP32-S3 at the diagnostic connector | `firmware/bus_adapter/` | Reads OBD-II or J1939 through the built-in CAN controller (TWAI), decodes values, sends `VehicleData` to the module over BLE once a second; own web page over Wi-Fi |
| Driver app | Android phone | `app/` | BLE gateway with an SQLite offline queue, uploader, driver sign-in, monitor/map/analytics/service screens, self-update |
| API server | Docker | `backend/cmd/api` | Ingest, read API, WebSocket live hub, alert engine, insights, drivers and scoring, fleet registry, app releases |
| Database | Docker | `deploy/docker-compose.yml` | TimescaleDB 2 on PostgreSQL 16; summaries are a hypertable with compression and retention |
| Fleet simulator | Docker (optional) | `backend/cmd/simulator` | Nine virtual vans that send real `TelemetryBatch` messages through the same ingest |
| Dashboard | Static files behind nginx | `dashboard/` | Fleet map, vehicle page, drivers, alerts and analytics |

The wire contract for every hop except the bus adapter's CAN side is
Protobuf v1 (`proto/fleetpulse/v1/fleetpulse.proto`). It is generated for C
(nanopb, firmware), Go (server, simulator, tools), TypeScript (dashboard) and
Dart (app). Message details: [protocol.md](protocol.md).

## 2. Data paths

### 2.1 Vehicle bus to logger module

1. The bus adapter receives CAN frames. In OBD-II mode it polls mode 01 PIDs
   (by default the whole list once a second) and the VIN (mode 09, every
   60 s). In J1939 mode it listens to broadcast parameter groups and, when
   enabled, sends requests (PGN 59904) for a whitelisted set of PGNs.
2. Decoded values are kept with their timestamps. A value not refreshed by the
   bus for 5 s (`stale_after_ms`) is dropped; cumulative counters and DM1 are
   kept longer (`counter_valid_ms`, 150 s).
3. The adapter notifies `VehicleData` on its GATT characteristic once a second
   while the module is subscribed.
4. The module is the BLE central for this link. It scans for the adapter's
   service UUID and ignores adapters weaker than −85 dBm (another vehicle).
5. The module puts the latest `VehicleData` into every `Summary`
   (`Summary.vehicle`).

The adapter's protocol (OBD-II or J1939) is chosen from the app. The app sends
`CMD_SET_VEHICLE_BUS` to the module, the module writes `AdapterControl` to the
adapter, and the adapter stores the choice in NVS and restarts its CAN
controller at that protocol's bit rate.

### 2.2 Logger module to phone

1. The module produces a `Summary` once a second (every 5 s when idle) and an
   `Event` for each detected event (harsh braking, acceleration, cornering,
   impact, ignition, trip start/end, calibration, boot).
2. Each record is numbered, encoded and stored in the outbox (section 3)
   before it is sent.
3. Events go out as GATT indications (confirmed by the phone's BLE stack);
   summaries as notifications. After a reconnection the outbox is replayed:
   events first, then summaries.
4. The app writes each record into its SQLite queue. Events are uploaded at
   once; summaries every 2 s, at most 60 per batch.

### 2.3 Phone to server

1. The app sends a `TelemetryBatch` to `POST /api/v1/ingest` over HTTPS with
   a Bearer token. The batch carries the device id, the driver id, the
   `seq_epoch`, the `boot_id` and `clock_offset_ms` of the current boot, and
   `gateway = "app/<version>"`.
2. The server stores the batch in one transaction and answers `202` with an
   `IngestAck` (highest stored event and summary sequence numbers).
3. The app removes acknowledged records from its queue and forwards the
   acknowledgement to the module as `CMD_ACK`; the module frees its outbox.
4. A failed upload keeps the records and retries with exponential back-off
   (1 s to 60 s). The app queue holds up to 50 000 records; on overflow the
   oldest summaries are evicted, never events.

### 2.4 LTE fallback

The LTE modem is an optional second uplink of the logger module.

1. Once a second the module checks whether a phone is connected and
   subscribed to the summary stream.
2. If there has been no phone for longer than `lte.fallback_after_ms`
   (60 000 ms in `config/device.yaml`), the module brings up PPP through the
   modem, takes wall-clock time from NTP, and uploads its outbox directly:
   one batch every 10 s, at most 40 records, events first.
3. The batch is the same `TelemetryBatch` with `gateway = "lte"`, and the
   `IngestAck` frees the outbox exactly as the phone's `CMD_ACK` does.
4. When the phone returns, PPP is closed and records flow through the phone
   again.

The server records the channel of each batch per vehicle (`phone` or `lte`);
the dashboard shows it as a link badge.

### 2.5 Server to dashboard and app

- **REST** (`/api/v1/...`): vehicle list with latest state, summary and event
  history of one vehicle, alerts, insights, drivers, driver photos, app
  releases.
- **WebSocket** (`/api/v1/ws`): JSON messages of type `summary`, `event`,
  `alert`, `alert_update` and `insight`, published after the ingest
  transaction commits. Replayed records are not re-broadcast. A slow client
  loses frames; it never blocks ingest.
- The app polls the vehicle list every 2 s for its map page and reads alerts
  and insights over REST.

## 3. Reliable delivery: outbox, acknowledgement, idempotent ingest

Delivery is at-least-once from the device and idempotent on the server, so the
end result is that each record is stored exactly once.

**On the module** (`firmware/esp32s3/components/fp_outbox`):

- Every record gets a sequence number. Events and summaries have separate
  counters. Every record also carries the `seq_epoch` (a random 32-bit value
  chosen on the first boot after an NVS erase) and the `boot_id` (a counter
  incremented on every boot).
- Records are kept in two rings in PSRAM: 1 000 events and 7 200 summaries
  (two hours at one per second). When the summary ring is full, the oldest
  summary is overwritten and counted in `OutboxStatus.dropped_summaries`.
- Sequence counters are written to NVS every 32 records; after a reboot
  counting resumes at the saved value plus 32, so numbers are never reused
  within an epoch.
- `CMD_ACK(events_up_to, summaries_up_to)` drops every record up to those
  numbers.

**On the phone** (`app/lib/gateway`): the SQLite queue ignores a record it
already holds (same kind, epoch and sequence), so a BLE replay does not queue
it twice. Acknowledgement removes records by kind and epoch.

**On the server** (`backend/internal/ingest`):

- A batch is validated as a whole: the device id matches
  `^[A-Za-z0-9._-]{1,64}$`, `seq_epoch` is non-zero, the batch is not empty,
  every event has a type and the batch's `seq_epoch`.
- Summaries are unique on `(vehicle_id, seq_epoch, summary_seq, time)`;
  events on `(vehicle_id, seq_epoch, device_seq)`. Inserts use
  `ON CONFLICT DO NOTHING`, and a conflicting row is treated as a replay, not
  an error.
- The `IngestAck` carries the highest event and summary sequence numbers of
  the batch: everything up to them is stored, either now or before.
- Only rows inserted by this batch are published to the WebSocket and passed
  to the alert rules, so a replay raises no second alert.
- An unknown device is created on first upload when `ingest.auto_register`
  is true; otherwise the server answers `404`.

On the bench, the module uploaded 1 063 buffered records on the phone's first
connection, with no gaps or duplicates on the server.

## 4. Time without a clock

The logger module has no real-time clock. Records carry `uptime_ms` since
boot. The scheme is defined in [ADR 0003](adr/0003-boot-id-time-anchoring.md):

- The gateway reads `DeviceInfo.uptime_ms` on every connection and computes
  `clock_offset_ms = wall-clock time at the midpoint of the read − uptime_ms`.
  It sends that offset with the `boot_id` it belongs to in every batch. On
  LTE, the module takes the wall clock from NTP.
- The server keeps one anchor per `(vehicle_id, seq_epoch, boot_id)` in
  `clock_anchors`. The first value is stored and never changed
  (`INSERT … ON CONFLICT DO NOTHING`).
- Every record of that boot gets `time = uptime_ms + anchor.offset_ms`.
  Because the time is deterministic per record, a replayed record produces the
  same unique key and is recognised as a duplicate.
- Records of a boot that arrive without an offset (for example, from a
  previous boot replayed from the outbox) get an estimated anchor:
  reception time minus the highest uptime of that boot in the batch. The
  anchor is marked `source = estimated`.

The limitation: an estimated anchor stays estimated, because the first anchor
wins.

## 5. Settings as data and code generation

Defined in [ADR 0001](adr/0001-yaml-configuration-and-codegen.md).

- Every tunable value lives in `config/<name>.yaml`: `device`, `bus_adapter`,
  `protocol`, `gateway`, `backend`, `simulator`, `dashboard`, `brand`.
- Each document has a JSON Schema (`config/schema/*.schema.yaml`,
  `additionalProperties: false`, all keys required) and may have cross-field
  rules (`*.rules.yaml`), for example `exit_g < enter_g` for hysteresis, or
  no GPIO used twice.
- Environment overlays in `config/env/<env>/` (`dev`, `demo`) are deep-merged
  over the base.
- Secrets are never in YAML. A value may reference `${VAR}`, resolved from the
  environment at start; an unset variable stops the start. A document that
  contains `${VAR}` cannot be a code-generation source, so secrets cannot be
  compiled into firmware.
- The server and simulator load YAML at start (`pkg/config`). The firmware,
  app, dashboard and brand assets receive generated files from `tools/cfggen`,
  driven by `config/codegen/codegen.yaml`: C headers
  (`fp_config_gen.h`, `ba_config_gen.h`), sdkconfig fragments, a TypeScript
  module, a Dart file, the adapter's web page, brand SVG and PNG, and the demo
  route as a C header.
- Generated files are committed. CI gate `20-config` regenerates them in
  memory and fails on any difference; gate `50-hygiene` searches program
  sources for values that belong in configuration.

## 6. Events and trips on the device

- **Calibration.** "Down" is taken from gravity with the vehicle standing
  level (button held 2–7 s); "forward" from the first confident acceleration.
  Until calibrated, only impacts are detected.
- **Detection.** Longitudinal and lateral accelerations are low-pass filtered
  (2nd-order Butterworth, 4 Hz) and compared with enter/exit thresholds and a
  minimum duration (`config/device.yaml`, `detector`): harsh braking and
  acceleration 0.40 g enter / 0.30 g exit / 300 ms; cornering 0.50 / 0.40 g /
  500 ms; impact 1.5 g on a single unfiltered sample. A peak at 1.5 times the
  enter threshold or more is CRITICAL, otherwise WARN.
- **Trips.** A state machine `IDLE → ARMED → IN_TRIP → STOPPING` driven by
  ignition and motion. With the ignition off, a trip ends after the vehicle
  has been stationary for 60 s (switching the ignition back on before that
  continues the same trip); with the ignition on, it ends after 30 minutes
  stationary. Demo mode uses shorter timeouts.

Detection is threshold-based. There is no machine-learning model on the device.

## 7. Alerts

The alert engine (`backend/internal/alerts`) applies rules defined in
`config/backend.yaml`. Each rule has a name, kind, condition, severity and
three texts: a title, what it means, and a recommendation.

| Kind | Fires when |
|---|---|
| `event` | A new event of the listed types arrives at or above a severity |
| `burst` | A vehicle has N events of the listed types within a sliding window |
| `offline` | A vehicle in one of the listed trip states has been silent longer than a timeout (checked every 10 s) |
| `insight` | An insight reaches a severity |

Rules in the shipped configuration: `impact` (CRITICAL), `harsh_critical`
(WARN), `harsh_burst` (3 harsh events in 10 minutes, WARN),
`predicted_incident` (incident-risk insight at HIGH, CRITICAL, at most one per
vehicle per 30 minutes), `offline_in_trip` (no data for 2 minutes in a trip,
WARN).

- Rules see only the new rows of a batch, so redelivery does not re-alert.
- Delivery goes through pluggable channels (`backend/internal/notify`). The
  only channel implemented is the WebSocket stream to the dashboard and app.
- An alert is acknowledged with `POST /api/v1/alerts/{id}/ack` (admin
  password or gateway token). An unacknowledged alert is closed after
  30 minutes with the reason `expired`.

## 8. Insights (risk heuristics)

The insights runner (`backend/internal/insights`) recomputes, every 10 s, three
values for each vehicle with data in the last 5 minutes. It counts harsh
braking, acceleration, cornering and impact events in the database.

| Insight | Calculation | Levels |
|---|---|---|
| Risk trend | Events per hour over the last 15 minutes against the last hour | ratio ≥ 1.5: rising (WARN); ≤ 0.67: falling; fewer than 2 events: not enough data |
| Incident risk | Events in the last 10 minutes; "expected in the next 30 minutes" is the current rate extrapolated linearly | 2 events: ELEVATED (WARN); 4: HIGH (CRITICAL); otherwise LOW |
| Fleet comparison | The vehicle's event rate divided by the median rate of the active fleet | ≥ 2: unusual (WARN) |

These are explainable heuristics over counted events and a linear
extrapolation of the current rate. **They are not machine learning**: nothing
is trained, and every number shown can be recomputed by hand from the stored
events and the thresholds in the `insights` section of `config/backend.yaml`.
The labels "prediction" and "forecast" in the UI refer to this extrapolation.
Whether these heuristics actually anticipate incidents has not been measured.

The latest value per vehicle and kind is stored in the `insights` table,
served by `GET /api/v1/insights`, and pushed over WebSocket when it changes.

## 9. Drivers and scoring

- **Sign-in.** The app registers a driver with a phone number and a name
  (`POST /api/v1/drivers/register`). A known phone number returns the existing
  driver. The number is not verified (no SMS check).
- **Attribution.** The app puts the driver id into every batch; summaries,
  events and trips are attributed to that driver. The simulator does the same
  for its virtual drivers.
- **Score.** Over the last 30 days:
  `score = clamp(100 − 10 × penalty / max(hours, 1), 0, 100)`, where
  `penalty` is the sum of event weights (harsh braking 2, harsh acceleration 2,
  harsh cornering 1, impact 3) and `hours` is time in trips. Drivers with
  less than one hour of driving are marked "not enough data". Events injected
  for testing are excluded. All values are in `config/backend.yaml`,
  `scoring`.
- **Driver card.** Record from the seed file (licence year, hire date,
  mileage and incidents before FleetPulse), this shift (the last 12 hours),
  totals, events by type and the vehicle being driven now.

## 10. Fleet registry

`data/vehicles/fleet.yaml` maps each module's `device_id` to a vehicle: make,
model, registration plate and, optionally, VIN. The API upserts it at start
(`fleet.registry_file` in `config/backend.yaml`). A real module's id is
`fp-<MAC>`; simulated ones are `sim-NN`. A VIN read from the vehicle bus is
stored only when the registry has none.

`data/drivers/drivers.yaml` seeds the drivers of the demo company in the same
way, keyed by phone number; `data/drivers/avatars.yaml` describes their
illustrated avatars. All people, plates and VINs in these files are fictional.

## 11. Simulator

The simulator (`backend/cmd/simulator`, `config/simulator.yaml`) drives nine
virtual vans along loops on London streets (routes built with OSRM, stored in
`data/simulator/routes/`). It derives accelerations from the motion, generates
trips, stops and events as random processes with per-driver rates (calm 0.3,
normal 1, aggressive 4 harsh events per hour of driving), and occasionally
"loses" a phone so that the vehicle switches to `simulator/lte`. It sends real
`TelemetryBatch` messages to the same ingest endpoint; to the server, a
simulated vehicle differs from a real one only by a flag.

## 12. Storage

Migrations are in `backend/migrations/` (goose, applied at start when
`database.migrate_on_start` is true). Database access code is generated by
sqlc from `backend/internal/store/queries/`. TimescaleDB policies from
`config/backend.yaml`: one-day chunks, compression after 7 days, retention of
90 days.
