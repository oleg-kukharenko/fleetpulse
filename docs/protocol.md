# Protocol

This document describes every interface between FleetPulse components: the
BLE GATT services of the logger module and the bus adapter, the Protobuf v1
messages, sequence numbers and acknowledgement, and the HTTP and WebSocket API
of the server. It is derived from the code and the configuration:

- messages: `proto/fleetpulse/v1/fleetpulse.proto` (nanopb sizes in
  `fleetpulse.options`);
- BLE parameters: `config/protocol.yaml`;
- uploader and app settings: `config/gateway.yaml`;
- server routes: `backend/cmd/api/main.go`, handlers in
  `backend/internal/httpx/`;
- server limits: `config/backend.yaml`.

If this document and the code disagree, the code is right.

## 1. Overview

| Hop | Transport | Payload |
|---|---|---|
| Bus adapter → logger module | BLE GATT (module is central) | `VehicleData` (notify), `AdapterControl` (write) |
| Logger module ↔ phone | BLE GATT (module is peripheral) | `DeviceInfo`, `Summary`, `Event`, `OutboxStatus`, `Command`, `CommandResult` |
| Phone, LTE modem or simulator → server | HTTPS `POST /api/v1/ingest` | `TelemetryBatch` → `IngestAck` |
| Server → dashboard, app | HTTPS REST (JSON), WebSocket (JSON) | vehicles, history, alerts, insights, drivers, live messages |

All Protobuf payloads use `proto3` binary encoding. On BLE, one characteristic
value carries exactly one encoded message; there is no extra framing.

## 2. Logger module GATT service

The module advertises as `FleetPulse-XXXX` (the last two bytes of its MAC in
the scan response). It accepts two connections: the phone (module as
peripheral) and the bus adapter (module as central).

Service UUID: `45730001-9a70-41dd-81d8-ae393c8b5e0b`.

| Characteristic | UUID | Properties | Payload |
|---|---|---|---|
| device_info | `45730002-9a70-41dd-81d8-ae393c8b5e0b` | read | `DeviceInfo` |
| summary_stream | `45730003-9a70-41dd-81d8-ae393c8b5e0b` | notify | `Summary` |
| event_stream | `45730004-9a70-41dd-81d8-ae393c8b5e0b` | indicate | `Event` |
| command | `45730005-9a70-41dd-81d8-ae393c8b5e0b` | write, read | write `Command`, read `CommandResult` of the last command |
| outbox_status | `45730006-9a70-41dd-81d8-ae393c8b5e0b` | read, notify | `OutboxStatus` (notified every 5 s while subscribed) |
| secure_session | `45730007-…` | — | reserved, not registered |
| debug_stream | `45730008-…` | — | reserved, not registered |

Link parameters (`config/protocol.yaml`):

- Preferred ATT MTU 247; the firmware checks at build time that the largest
  encoded message fits. The minimum MTU the design assumes is 128.
- Connection interval 30–50 ms, latency 0, supervision timeout 4 s.
- Advertising: 100 ms for the first 30 s, then 500 ms.
- Stream: an indication not confirmed within 2 s is treated as a lost link;
  records are resent after the reconnection. The stream pauses when fewer
  than 6 NimBLE buffers are free, so command writes and reads always get an
  ATT response.

The BLE link is neither encrypted nor authenticated (see `SECURITY.md`).

## 3. Bus adapter GATT service

The adapter advertises as `FP-Bus-XXXX` every 200 ms. It accepts two
connections: the logger module and one service client (for example
`tools/adapterprobe`).

Service UUID: `45730101-9a70-41dd-81d8-ae393c8b5e0b`.

| Characteristic | UUID | Properties | Payload |
|---|---|---|---|
| vehicle_data | `45730102-9a70-41dd-81d8-ae393c8b5e0b` | read, notify | `VehicleData`, notified every 1 000 ms while subscribed |
| control | `45730103-9a70-41dd-81d8-ae393c8b5e0b` | write | `AdapterControl` |

The module requests a connection interval of 50–100 ms, latency 0,
supervision timeout 4 s. It searches for the adapter with a passive scan
(300 ms interval, 60 ms window, so that advertising to the phone continues),
for 10 s at a time, with 15 s between searches. Adapters weaker than −85 dBm
are ignored.

After an `AdapterControl` write the adapter answers the write, waits 300 ms,
stores the protocol in NVS and restarts the CAN controller at that protocol's
bit rate.

## 4. Messages (Protobuf v1)

Package `fleetpulse.v1`. Enum values carry no type prefix: they are used
verbatim in the database, `config/backend.yaml` and the UI.

### 4.1 Enums

| Enum | Values |
|---|---|
| `EventType` | `HARSH_BRAKING` 1, `HARSH_ACCEL` 2, `HARSH_CORNERING` 3, `OVERREV` 4 (reserved, not produced), `IMPACT` 5, `IGNITION_ON` 10, `IGNITION_OFF` 11, `TRIP_START` 20, `TRIP_END` 21, `CALIBRATED` 30, `CALIBRATION_FAILED` 31, `DEVICE_BOOT` 40 |
| `Severity` | `INFO` 1, `WARN` 2, `CRITICAL` 3 |
| `Axis` | `LONGITUDINAL` 1, `LATERAL` 2, `MAGNITUDE` 3 |
| `TripState` | `IDLE` 1, `ARMED` 2, `IN_TRIP` 3, `STOPPING` 4 |
| `VehicleBus` | `J1939` 1, `OBD2` 2 |
| `CommandType` | see 4.4 |
| `CommandError` | `MALFORMED` 1, `UNSUPPORTED` 2, `INVALID_ARGUMENT` 3, `NOT_ALLOWED` 4 |

Value 0 of every enum is `…_UNSPECIFIED`.

### 4.2 Device → phone

**`DeviceInfo`** (read on every connection)

| # | Field | Notes |
|---|---|---|
| 1 | `device_id` | `fp-` + MAC in hex, max 15 characters |
| 2 | `firmware_version` | semver + git short hash |
| 3 | `build_date` | |
| 4 | `calibrated` | |
| 5 | `forward_axis` | e.g. `+X` |
| 6 | `seq_epoch` | see section 5 |
| 7 | `demo_mode` | DIP-2 |
| 8 | `gps_fix` | |
| 9 | `boot_id` | see section 5 |
| 10 | `uptime_ms` | uptime at the read; used for the clock offset |

**`Summary`** (one per `summary.period_ms`, 1 000 ms by default; 5 000 ms when idle)

| # | Field | Notes |
|---|---|---|
| 1 | `seq` | summary sequence number |
| 2 | `uptime_ms` | end of the window |
| 3 | `window_ms` | |
| 4–9 | `a_long_mean/min/max`, `a_lat_mean/min/max` | g, vehicle frame |
| 10 | `a_peak` | max of the linear acceleration magnitude |
| 11 | `yaw_rate_dps` | |
| 12 | `samples` | IMU samples in the window |
| 13 | `gps` | `GpsFix`; absent without a fix |
| 14 | `ignition` | |
| 15 | `trip_state` | |
| 16 | `trip_seq` | |
| 17 | `calibrated` | |
| 18 | `demo_mode` | |
| 19 | `battery_mv` | 0: not measured (not fitted on the bench) |
| 20 | `outbox_pending` | |
| 21 | `boot_id` | |
| 22 | `vehicle` | `VehicleData`; absent without a bus adapter |

**`GpsFix`**: `lat` 1, `lon` 2, `alt_m` 3, `speed_mps` 4, `heading_deg` 5,
`satellites` 6, `hdop` 7, `simulated` 8 (true for the demo track). A fix older
than 3 s is not attached.

**`Event`**

| # | Field | Notes |
|---|---|---|
| 1 | `seq` | event sequence number |
| 2 | `seq_epoch` | |
| 3 | `uptime_ms` | |
| 4 | `type` | `EventType` |
| 5 | `severity` | |
| 6 | `peak_g` | |
| 7 | `duration_ms` | |
| 8 | `axis` | |
| 9 | `injected` | produced by `CMD_INJECT_EVENT` (demo); excluded from scoring |
| 10 | `demo_mode` | |
| 11 | `trip_seq` | |
| 12 | `gps` | |
| 13 | `reason` | `TRIP_END`: `IGNITION_OFF` or `TIMEOUT` |
| 14 | `boot_id` | |

**`OutboxStatus`**: `events_pending` 1, `summaries_pending` 2,
`oldest_age_ms` 3, `dropped_summaries` 4, `last_acked_event_seq` 5.

### 4.3 Bus adapter → device

**`VehicleData`**. An `optional` value is present only when the bus reported
it recently; the adapter drops values older than 5 s (`stale_after_ms`), and
cumulative counters and DM1 after 150 s (`counter_valid_ms`).

| # | Field | Source |
|---|---|---|
| 1 | `bus` | the protocol the adapter is set to |
| 2 | — | reserved (was `age_ms`) |
| 3 | `engine_rpm` | J1939 EEC1 (PGN 61444); OBD-II PID 0x0C |
| 4 | `speed_kmh` | J1939 CCVS (65265); OBD-II PID 0x0D |
| 5 | `coolant_c` | J1939 ET1 (65262); OBD-II PID 0x05 |
| 6 | `fuel_rate_lph` | J1939 LFE (65266); OBD-II PID 0x5E |
| 7 | `engine_hours` | J1939 HOURS (65253), on request |
| 8 | `fuel_used_l` | J1939 LFC (65257) |
| 9 | `odometer_km` | J1939 VDHR (65217) or VD (65248); OBD-II PID 0xA6 |
| 10 | `frames_per_s` | bus load seen by the adapter |
| 11 | `rx_errors` | receive error counter of the CAN controller |
| 12 | `listen_only` | true when the adapter never acknowledges or transmits |
| 13 | `vin` | J1939 VI (65260) on request; OBD-II mode 09 PID 02; empty until answered |
| 14 | `active_dtcs` | J1939 DM1 (65226) active codes; OBD-II PID 0x01 DTC count |
| 15 | `dm1_lamps` | DM1 lamp byte: MIL bits 7–6, red stop 5–4, amber warning 3–2, protect 1–0 |
| 16 | `fuel_level_pct` | OBD-II PID 0x2F (J1939 not decoded) |

**`AdapterControl`**: `bus` 1 (`J1939` or `OBD2`).

### 4.4 Phone → device: commands

The phone writes a `Command` to the command characteristic and may read the
`CommandResult` (`type` 1, `ok` 2, `error_code` 3, `message` 4).

| Command | Fields used | Effect |
|---|---|---|
| `CMD_TIME_SYNC` 1 | `epoch_ms` | The module stores the phone's wall-clock offset. Record times on the server do not depend on it; they come from `TelemetryBatch.clock_offset_ms` (section 5) |
| `CMD_ACK` 2 | `events_up_to`, `summaries_up_to` | Drops acknowledged records from the outbox |
| `CMD_CALIBRATE_LEVEL` 3 | — | Starts level calibration; the result arrives as a `CALIBRATED` or `CALIBRATION_FAILED` event |
| `CMD_CALIBRATE_FORWARD` 4 | `axis` | Sets the forward axis (`+X`, `-X`, `+Y`, `-Y`); otherwise `INVALID_ARGUMENT` |
| `CMD_IGNITION_ON` / `_OFF` 5 / 6 | — | Software ignition; `NOT_ALLOWED` while DIP-1 is on |
| `CMD_INJECT_EVENT` 7 | `event_type` | Synthetic harsh event or impact, demo mode only |
| `CMD_SET_SUMMARY_PERIOD` 8 | `period_ms` | 1 000–5 000 ms |
| `CMD_SET_VEHICLE_BUS` 12 | `vehicle_bus` | Forwarded to the bus adapter as `AdapterControl`; `NOT_ALLOWED` without a linked adapter |
| `CMD_SET_DRIVER` 9, `CMD_SET_THRESHOLDS` 10, `CMD_SET_GPS_RATE` 11 | — | Defined, not implemented: `UNSUPPORTED` |

The driver id is not sent to the module; the app adds it to each batch.

### 4.5 Gateway → server

**`TelemetryBatch`** (never sent over BLE)

| # | Field | Notes |
|---|---|---|
| 1 | `device_id` | must match `^[A-Za-z0-9._-]{1,64}$` |
| 2 | `driver_id` | UUID of the signed-in driver, or empty; an unknown UUID is ignored |
| 3 | `clock_offset_ms` | `epoch_ms − uptime_ms` of boot `boot_id`; 0 when unknown |
| 4 | `seq_epoch` | must be non-zero; every event must carry the same value |
| 5 | `summaries` | |
| 6 | `events` | |
| 7 | `gateway` | `app/<version>`, `lte`, `simulator` or `simulator/lte` |
| 8 | `boot_id` | the boot `clock_offset_ms` belongs to |

**`IngestAck`**: `acked_event_seq` 1, `acked_summary_seq` 2 — the highest
sequence numbers of the batch, all of which are now stored.

### 4.6 Golden vectors

`proto/testdata/golden/*.hex` hold reference encodings of three messages
(an impact event, a trip-end event, an in-trip summary). The C encoder
(nanopb, `firmware/esp32s3/host_test/test_proto.c`) and the Go encoder
(`pkg/wire/golden_test.go`) must both produce these bytes.

## 5. Sequence numbers, epochs and boots

| Identifier | Scope | Where it comes from |
|---|---|---|
| `seq_epoch` | One device identity | Random non-zero 32-bit value, chosen on the first boot after an NVS erase, kept in NVS |
| `boot_id` | One boot within an epoch | NVS counter incremented on every boot |
| `Event.seq` | Events of an epoch | Counter, persisted every 32 records; after a reboot it resumes at the saved value + 32 |
| `Summary.seq` | Summaries of an epoch | Separate counter, same rule |

Server-side identity: a summary is `(vehicle, seq_epoch, summary_seq)`, an
event `(vehicle, seq_epoch, device_seq)`. A record's time is
`uptime_ms + offset` of the clock anchor of `(vehicle, seq_epoch, boot_id)`;
the first anchor of a boot wins
([ADR 0003](adr/0003-boot-id-time-anchoring.md)).

The gateway computes `clock_offset_ms` from the `DeviceInfo` read on each
connection: wall-clock time at the midpoint of the read minus
`DeviceInfo.uptime_ms`. It keeps the first measurement of a boot and sends no
offset for records of a previous epoch.

## 6. Acknowledgement sequence

```mermaid
sequenceDiagram
  participant M as Logger module
  participant P as Phone app
  participant S as Server
  P->>M: read DeviceInfo (seq_epoch, boot_id, uptime_ms)
  P->>M: Command CMD_TIME_SYNC
  M-->>P: Event (indicate), replay of pending events first
  M-->>P: Summary (notify), then pending and new summaries
  P->>P: store in SQLite queue (duplicates ignored)
  P->>S: POST /api/v1/ingest TelemetryBatch
  S->>S: one transaction, ON CONFLICT DO NOTHING
  S-->>P: 202 IngestAck(acked_event_seq, acked_summary_seq)
  P->>P: delete acknowledged records
  P->>M: Command CMD_ACK(events_up_to, summaries_up_to)
  M->>M: drop acknowledged records from the outbox
```

On LTE the module plays both the gateway and the device role: it posts the
batch itself and applies the `IngestAck` to its outbox directly.

If any step fails, nothing is deleted. The next connection or upload resends
the pending records; the server stores them once.

## 7. HTTP API

Base path `/api/v1`, except the probes. Errors use
`application/problem+json` (RFC 9457): `{"type", "title", "status", "detail"}`.

### 7.1 Authentication

| Credential | How it is sent | Used for |
|---|---|---|
| Gateway token | `Authorization: Bearer <token>`; any token from `INGEST_TOKENS` (comma-separated) | Ingest, driver sign-in, photo upload; also accepted for alert acknowledgement |
| Admin password | `X-Admin-Password: <password>`, checked against the bcrypt hash in `ADMIN_PASSWORD_HASH` | Alert acknowledgement when `alerts.ack_requires_admin` is true |

Tokens are compared in constant time against every configured token. Read
endpoints need no credential. The API refuses to start without a token.

### 7.2 Endpoints

| Method and path | Auth | Request | Response |
|---|---|---|---|
| `GET /health` | — | — | `200 {"status":"ok"}` |
| `GET /ready` | — | — | `200 {"status":"ready"}`, or `503` when the database does not answer |
| `POST /api/v1/ingest` | token | `Content-Type: application/x-protobuf`, body `TelemetryBatch`, at most 1 MiB | `202`, `Content-Type: application/x-protobuf`, body `IngestAck` |
| `GET /api/v1/vehicles` | — | — | `{"vehicles":[…]}`: id, name, device_id, license_plate, vin, is_simulated, online, last_seen_at, link (`phone` or `lte`), driver_id, driver_name, ignition, trip_state, calibrated, demo_mode, position, bus |
| `GET /api/v1/vehicles/{id}/summaries?since=` | — | `since`: RFC 3339, at most 1 h back (default) | `{"summaries":[…]}`, at most 7 200 rows |
| `GET /api/v1/vehicles/{id}/events?since=` | — | as above | `{"events":[…]}` |
| `GET /api/v1/alerts?open=1` | — | `open`: only open alerts | `{"alerts":[…]}`, at most 200; each with the rule's title, description and recommendation |
| `POST /api/v1/alerts/{id}/ack` | admin password or token | — | `200 {"id","acked_at"}`; repeating returns `{"id","already_acked":true}` |
| `GET /api/v1/insights?vehicle_id=` | — | optional vehicle UUID | `{"insights":[…]}`: vehicle_id, device_id, is_simulated, kind, severity, value, message, details, computed_at |
| `GET /api/v1/drivers` | — | — | Leaderboard: period_days, shift_hours, formula, weights, drivers[] |
| `POST /api/v1/drivers/register` | token | JSON `{"phone","name"}`, at most 4 096 bytes; phone at least 8 digits | `200 {"id","phone","name","has_photo"}` |
| `GET /api/v1/drivers/{id}/photo` | — | — | the image, or `404` |
| `PUT /api/v1/drivers/{id}/photo` | token | JPEG or PNG body, at most 2 MiB | `204` |
| `GET /api/v1/app/version` | — | — | `version.json` of the latest app release: version, build, sha256, size_mb, release_notes, apk_url |
| `GET /api/v1/app/apk/{file}` | — | — | the APK, `application/vnd.android.package-archive` |
| `GET /api/v1/ws` | — | WebSocket upgrade | see section 8 |

### 7.3 Ingest status codes

| Status | Meaning | What the gateway does |
|---|---|---|
| 202 | Stored (or already stored); body is `IngestAck` | Deletes acknowledged records, forwards `CMD_ACK` |
| 400 | Not decodable, or invalid as a whole (device id, `seq_epoch`, empty batch, event without type, mixed epochs, bad `driver_id`) | The batch will never be accepted as is |
| 401 | Missing or unknown token | Check the token |
| 404 | Unknown device and `ingest.auto_register` is false | Add the device to `data/vehicles/fleet.yaml` |
| 413 | Body above `ingest.max_body_bytes` | Smaller batches |
| 415 | Content type is not `application/x-protobuf` | — |
| 500 | Storage failure | Retry with back-off |

## 8. WebSocket

`GET /api/v1/ws` upgrades to a WebSocket. The server only sends; client
messages are ignored. Each frame is a JSON text message:

```json
{"type": "summary", "data": { … }}
```

| `type` | `data` | Sent when |
|---|---|---|
| `summary` | vehicle_id, time, lat, lon, speed_mps, heading_deg, gps_simulated, a_long_min/max/mean, a_lat_min/max/mean, a_peak, trip_state, ignition, calibrated, demo_mode, bus, link, driver_id | A new summary is stored |
| `event` | id, vehicle_id, time, type, severity, peak_g, injected | A new event is stored |
| `alert` | id, created_at, vehicle_id, device_id, is_simulated, event_id, rule, severity, message, title, description, recommendation | An alert is raised |
| `alert_update` | id, acked_at or closed_reason | An alert is acknowledged or expires |
| `insight` | same fields as `GET /api/v1/insights` | An insight's severity or message changes |

Replayed records are not published. Each client has a queue of 256 frames; a
client that falls behind loses frames rather than slowing ingest. A write
that takes longer than 5 s closes the connection. There is no authentication
on the WebSocket.
