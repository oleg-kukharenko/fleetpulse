# FleetPulse — driver-behaviour and vehicle telemetry for a small delivery fleet

**Role:** sole developer, from requirements and hardware to deployment ·
**Stack:** ESP-IDF (C), NimBLE, CAN (J1939, OBD-II / ISO-TP), Go, TimescaleDB,
SvelteKit, Flutter, Protobuf · **Period:** November–December 2026

## The problem

A delivery company runs 5 to 20 cars and vans. It wants to know:

- how each van is driven: harsh braking, harsh acceleration, harsh cornering,
  impacts;
- what the vehicle itself reports: engine speed, fuel, mileage, engine hours,
  fault codes;
- which van is likely to have an incident next.

The answers must come without an expensive telematics contract and without
losing data in a dead zone. Drivers already carry smartphones, which can be
the uplink. When the phone is not there, the device must reach the server
another way.

## The solution

Two small devices sit in each vehicle. The driver's phone is the gateway. A
server, a live dashboard and a driver app complete the system.

**The module** (ESP32-S3 + ICM-20948 IMU + GPS):

- samples the IMU at 100 Hz and calibrates its mounting orientation by itself;
- detects harsh braking, acceleration, cornering and impacts, and tracks trips
  from ignition and motion;
- numbers every record and keeps it in PSRAM until the server acknowledges it.

**The bus adapter** (ESP32-S3 + SN65HVD230 on the built-in CAN controller):

- **OBD-II (J1962)**, the default for cars and vans: polls the mode 01 PIDs
  0.5–2 times a second and reads the VIN over ISO-TP;
- **J1939** for trucks: decodes the broadcast parameter groups and the DM1
  fault codes and lamps over BAM, and requests engine hours, VIN, component
  and software IDs (transport protocol with RTS/CTS);
- gives the values to the module over BLE and serves its own web page over
  Wi-Fi;
- switches protocol on a command from the app.

**Delivery that does not lose data:**

- The normal path is module → BLE → phone (with its own offline queue) →
  HTTPS → server.
- Once a second the module checks the phone link. If the phone has been gone
  for a minute, the module brings up PPP on its **LTE modem** (SIM7600E) and
  uploads its outbox itself.
- When the phone returns, the module drops back to BLE.
- The server's acknowledgement frees the records on every path, so nothing is
  lost or duplicated.

**Server** (Go, TimescaleDB):

- idempotent ingest, with boot-anchored timestamps (the devices have no clock);
- a live WebSocket feed and history;
- an alert rules engine with descriptions and recommendations; unacknowledged
  alerts expire;
- per-vehicle predictive analytics: risk trend, expected incidents over the
  next 30 minutes, and anomalies against the fleet;
- the driver app's self-update.

**Dashboard** (SvelteKit, Leaflet):

- the fleet on a map;
- for the selected vehicle: a live acceleration chart with events, bus data
  (VIN, fault codes), alerts and predictions.

**Driver app** (Flutter, native Android):

- **Monitor:** the vehicle's state, trip, acceleration, CAN values and
  warnings;
- **Map:** the fleet;
- **Analytics:** alerts with explanations and predictions;
- **Service:** app update, module health check and settings;
- alerts blink in the header on every screen, and the app keeps working with
  the screen off.

**Virtual fleet.** Nine simulated vans drive real London streets next to the
real device, so the dashboard shows a working fleet.

## Results (measured on the bench)

| What | Result |
|---|---|
| Module → phone → server | MTU 247; 1,063 stored records uploaded on the first connection, none lost |
| Bus adapter on a J1939 truck emulator | ~198 frames/s received, 0 errors; engine speed, road speed, fuel rate, odometer decoded |
| J1939 requests | Engine hours answered about 1 ms after the request; VIN over RTS/CTS (3 packets); unsupported groups NACKed and reported |
| Fault codes | DM1 over BAM: 3 active codes and the amber lamp shown in the app and on the dashboard |
| End-to-end vehicle data | VIN, engine hours and fault codes of the real vehicle in the database and on the dashboard |
| LTE modem | SIM ready, registered on LTE, −55 dBm |
| Fleet on the dashboard | 10 vehicles live: 1 real, 9 simulated on OSRM street routes |
| Automated checks | 14 local CI gates in pinned containers; 8 firmware host-test suites under ASan/UBSan; integration tests on a real TimescaleDB |

## Engineering decisions

- **One wire contract.** Protobuf v1 is generated for C (nanopb), Go,
  TypeScript and Dart. Golden vectors check that the device and the server
  encode byte for byte the same.
- **Settings are data.** Every tunable value lives in YAML, checked by a JSON
  Schema and cross-field rules. Firmware headers, sdkconfig fragments, app,
  dashboard and brand constants are generated from it. A CI gate rejects
  hard-coded tunables and secrets in code.
- **At-least-once delivery without a clock.** Records carry a sequence number,
  an epoch and a boot id. The gateway anchors each boot to wall time once, and
  the first anchor wins. Replays after a reconnect are idempotent.
- **Safe bus access.** The adapter only reads by default. Requests are limited
  to a whitelist of standard read-only parameter groups and PIDs, each rate
  limited, and nothing is ever written to an ECU. The request and
  transport-protocol code was proven earlier on the same truck emulator.
- **Two BLE roles at once.** The module is a peripheral for the phone and a
  central for the bus adapter.
- **Local CI:**
  - every tool runs in a pinned container image;
  - firmware for both boards is built on every change;
  - pure-C modules are host-tested under sanitizers;
  - a hardware-in-the-loop gate tests the real module over the laptop's
    Bluetooth.

## Screenshots (`img/`)

1. `dashboard.png` — the fleet on the London map; the real vehicle and nine
   simulated ones; alerts.
2. `dashboard_vehicle.png` — the selected vehicle: the live acceleration chart
   with events, the vehicle bus block (VIN, engine hours, fault codes) and
   predictions.
3. `app_monitor.png` — the driver app's Monitor screen: state, trip,
   acceleration chart and CAN values.
4. `app_analytics.png` — alerts with explanations and predictions.
5. `adapter_page.png` — the bus adapter's web page: protocol, bus statistics,
   requests and answers, last frames.

The map shows a demo route in London; no real locations are published.
