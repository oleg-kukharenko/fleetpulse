# FleetPulse — full project description

*Full technical description of the project. Every result listed in section 10
was confirmed on the test bench or by automated tests.*

---

## 1. Overview

FleetPulse is a telematics system for small fleets. It shows **how drivers
drive** (harsh braking, acceleration, cornering, impacts), **what the vehicle
reports** (engine speed, road speed, fuel rate and fuel level, odometer,
engine hours, VIN, fault codes) and **which vehicle is at higher risk of an
incident**.

**Goal:** link the vehicle, the driver and the fleet operator's management in
one information system. The vehicle reports its state, the driver's app
carries the data and shows warnings, and management sees the fleet, driver
behaviour, alerts and forecasts on the dashboard.

The target customer is a delivery company with **5–20 cars and vans**. It
needs an inexpensive device and a clear dashboard rather than a telematics
contract with a monthly per-vehicle fee. Data must not be lost when the driver
forgets the phone or drives out of coverage.

**A low budget is a requirement of the spec.** The on-board kit (logger
module, CAN / OBD-II bus adapter and LTE modem) costs **under $50 per
vehicle**, which makes the system affordable for a small delivery company.

One developer built the project from hardware to cloud: electronics selection
and wiring, firmware for two ESP32-S3 devices, the driver's mobile app, a
server with a time-series database, a live dashboard, a fleet simulator, VPS
deployment and a local CI.

**Key properties:**
- **delivery without loss or duplicates** through the driver's phone, with an
  LTE fallback channel;
- **vehicle bus data**: OBD-II for cars and vans, J1939 for trucks; the
  protocol is selected in the app;
- **events and analytics**: detection on the device, alert rules and
  predictive risk assessment on the server;
- **vehicles**: a fleet registry with make/model, UK registration plate and
  VIN for each module's vehicle;
- **drivers**: sign-in from the app, the current driver on each vehicle, a
  driver leaderboard and a driver card;
- a **live dashboard** with a fleet map and a **native driver app**;
- **one YAML configuration** for every part of the system and **one data
  contract** (Protobuf) for C, Go, TypeScript and Dart.

---

## 2. The problem

**The fleet owner wants to:**
- see the fleet on a map in real time;
- know who drives aggressively: harsh braking, acceleration and cornering,
  impacts;
- get alerts with an explanation and a recommendation;
- see in advance which vehicles have a rising incident risk;
- read data from the vehicle itself: odometer and engine hours for service
  planning, fuel consumption, fault codes.

**Constraints:**
- The in-vehicle device is inexpensive and has no SIM card in the base
  configuration: drivers already carry smartphones, and data reaches the
  server through them.
- A phone may be switched off, forgotten or out of coverage. Data must not be
  lost, and if a modem is fitted it must arrive without delay.
- Vehicles have different buses: cars and vans use OBD-II (J1962), trucks use
  J1939.
- The device only reads; nothing is written to the ECU.
- The real location of the test bench is never published.

---

## 3. Architecture

### 3.1 Overview

```mermaid
flowchart LR
  subgraph Vehicle
    BA["Bus adapter<br/>ESP32-S3 + SN65HVD230<br/>OBD-II / J1939"]
    M["Logger module<br/>ESP32-S3 + ICM-20948 + GPS<br/>events · trips · outbox"]
    LTE["LTE modem<br/>SIM7600E (bench) / A7670E"]
    BA -- "BLE: VehicleData" --> M
    M -- "UART / PPP" --> LTE
  end
  P["Driver app<br/>Flutter, Android<br/>BLE gateway + offline queue"]
  S["Server (Go)<br/>ingest · alerts · forecasts · drivers<br/>TimescaleDB"]
  D["Dashboard<br/>SvelteKit + Leaflet"]
  SIM["Fleet simulator<br/>9 vehicles on real streets"]
  M -- "BLE: summaries and events" --> P
  P -- "HTTPS Protobuf" --> S
  LTE -. "HTTPS when there is no phone" .-> S
  SIM -- "Protobuf" --> S
  S -- "REST + WebSocket" --> D
  S -- "REST" --> P
```

### 3.2 In-vehicle devices

**The logger module** is the main on-board device.
- ESP32-S3-DevKitC-1 (N16R8: 16 MB flash, 8 MB PSRAM).
- **ICM-20948:** accelerometer and gyroscope, I²C, 100 Hz.
- **u-blox GPS** (UART, automatic baud-rate detection).
- **Controls:** "ignition" and "demo" DIP switches, a calibration button, an
  RGB status LED.

Functions:
1. **Mounting calibration:** "down" from gravity, "forward" from the first
   confident acceleration. Accelerations are then split into longitudinal and
   lateral components.
2. **Event detection:** harsh braking, acceleration, cornering (enter and exit
   thresholds, minimum duration), impact. Severity levels WARN and CRITICAL.
3. **Trip tracking** from ignition and motion: state machine IDLE → ARMED →
   IN_TRIP → STOPPING.
4. **Summaries** once a second: acceleration window (min / max / mean), peak,
   yaw rate, GPS, state, bus data.
5. **Outbox:** records are kept (rings in PSRAM, counters in NVS) until the
   server acknowledges them.
6. **Two BLE roles at once:** peripheral for the phone, central for the bus
   adapter.
7. **LTE switch-over** when there is no phone.

**The bus adapter** is a separate device at the diagnostic connector.
- ESP32-S3 + an SN65HVD230 transceiver module (3.3 V) on the built-in CAN
  controller (TWAI).
- **OBD-II (J1962)**, the default mode: mode 01 PIDs polled 0.5–2 times a
  second (engine speed, road speed, coolant temperature, fuel rate, fuel
  level, odometer, MIL and the number of fault codes); VIN over ISO-TP
  (mode 09).
- **J1939:**
  - broadcast groups: EEC1, CCVS, ET1, LFE, LFC, VD / VDHR;
  - DM1: active fault codes and lamps over BAM;
  - PGN 59904 requests: engine hours, VIN (RTS/CTS), Component ID, Software
    ID, DM2.
- Sends `VehicleData` to the module over BLE; a second BLE connection is
  reserved for a service client.
- Serves its own web page over Wi-Fi: on the home or depot network, or on its
  own access point for setup.
- Stores the selected protocol in NVS and switches it on command from the
  app.

**The LTE modem** is an optional second channel. The bench prototype uses a
SIM7600E HAT; the printed enclosure is sized for a compact A7670E Cat-1
board. The firmware drives both with the same AT/PPP commands.
- UART2, power-on control.
- 5 V supply from the module: on the bench from a 60 W USB-C supply, in the
  vehicle from a 12–36 V → 5 V DC/DC converter.

### 3.3 The driver's phone

Native Android app in Flutter:
- **BLE gateway:**
  - scans for and auto-connects to the module, reconnects after a pause;
  - time synchronisation;
  - subscriptions to events (indicate) and summaries (notify).
- **Offline queue** in SQLite. Events are uploaded at once, summaries in
  batches. After the server's response the app forwards the acknowledgement
  (ACK) to the module.
- **Background service** (foreground service + wake lock): runs with the
  screen off.
- **Driver sign-in:** on first start the driver enters a phone number and
  full name and can take a photo with the camera or pick one from the gallery
  (John Doe by default). The server identifies the driver by phone number;
  the driver ID goes into every batch, and events, trips and the score are
  attributed to that driver. The account button in the header (photo or
  initials) opens the Account page for changing these details.
- **Vehicles** are identified by registration plate and make/model.
- **Four screens:** Monitor · Map · Analytics · Service, plus the Account
  page.
- **Self-update** from the server: Check reports the result (up to date, no
  release, server unreachable); Update downloads the release APK, verifies its
  SHA-256 and opens the system installer.

### 3.4 Server

Go service on TimescaleDB:
- **Ingest** `POST /api/v1/ingest`:
  - Protobuf `TelemetryBatch`, Bearer token;
  - idempotent inserts;
  - each device boot anchored to wall-clock time (ADR 0003);
  - automatic registration of new devices;
  - the uplink of each batch (phone or LTE) recorded per vehicle.
- **Fleet registry:** `data/vehicles/fleet.yaml` gives each module's vehicle
  a make/model, a UK registration plate and a VIN; the API upserts it at
  start (`backend.yaml` `fleet.registry_file`). A VIN read from the vehicle
  bus is used only when the registry has none.
- **Read API:**
  - vehicle list with the latest state, position, bus data, phone-link state
    and the current driver;
  - summary and event history;
  - alerts (with `vehicle_name` and `license_plate`) and forecasts;
  - drivers: leaderboard and driver cards (`GET /api/v1/drivers`), sign-in
    from the app (`POST /api/v1/drivers/register`), driver photos.
- **Driver photos:** at start the API copies the seed photos into its photos
  volume (`drivers.seed_photos_dir`); a photo uploaded from the app takes
  precedence.
- **Live stream** over WebSocket: summaries, events, alerts, alert updates,
  forecasts.
- **Alert engine** (rules in YAML):
  - impact; critical harsh event;
  - a series of events within a window; a vehicle silent during a trip;
  - incident forecast.

  Notification channels are pluggable modules. Unacknowledged alerts expire.
- **Predictive analytics**, calculated periodically for each vehicle:
  - risk trend (last 15 minutes against the last hour);
  - expected number of incidents over the next 30 minutes, with a risk level;
  - anomaly relative to the fleet median.

  A high risk raises a "predicted incident" alert.
- **Driver scoring:** 0–100 over the last 30 days, from weighted harsh events
  per hour of driving; drivers with too little driving time are marked "not
  enough data".
- **App releases:** version and APK for self-update.

### 3.5 Dashboard

SvelteKit (static build), Svelte 5, Tailwind, Leaflet, Observable Plot. Four
pages; each fits the screen without scrolling, only the tables inside panels
scroll. Vehicles are identified by registration plate and make/model.
- **Header:**
  - logo and name, page switcher, vehicle selector;
  - status pills: online, in a trip, alerts, link; a separate orange
    "Phone lost · LTE" pill counts vehicles currently without the driver's
    phone;
  - help, app download, clock.
- **Fleet:** the fleet map (OSM, central London; smooth marker movement,
  heading, colour by state, the registration plate as the label), the vehicle
  list (the plate styled as a UK plate, make/model under it), open alerts.
  Each vehicle has a **phone-link indicator**: data goes through the driver's
  phone; the phone is lost and data goes through the module's LTE modem; or
  there is no link. The server determines the channel from each batch.
- **Vehicle:** the selected vehicle:
  - live acceleration chart (min–max bands and means, event markers);
  - position on the map;
  - bus data as large values, VIN, fault codes and lamps;
  - forecasts and events.
- **Drivers:**
  - 30-day leaderboard: rank, avatar, score bar, hours, events, current
    vehicle; drivers with little driving time are listed in a separate block;
  - **driver card:** photo (or initials), full name, phone, driving
    experience, with the company since, road incidents (from the HR record and
    recorded by the system), this shift's time on the road and distance, total
    mileage since joining, event statistics by type, the score formula, and
    the vehicle the driver is driving now (plate, make/model, VIN, with a link
    to the vehicle page).
  - The driver is also shown on each vehicle, in the vehicle list and on the
    Vehicle page; a click opens the driver card.
- **Alerts & Analytics:**
  - all open alerts; a click expands "what it means" and the recommendation,
    with an acknowledge button;
  - forecasts for the whole fleet (risk, trend, comparison with the fleet);
  - live event feed.

### 3.6 Demo fleet and simulator

The demo fleet is ten typical London delivery vans. The real module is fitted
to a Ford Transit Custom (plate LN73 FPV). The nine simulated vehicles are a
Ford Transit Custom, Mercedes-Benz Sprinter, Vauxhall Vivaro, Volkswagen
Transporter, Ford E-Transit, Renault Trafic, Citroën ë-Dispatch, Peugeot
Expert and Toyota Proace. Plates are fictional London "L" plates. VINs are
fictional but valid by ISO 3779: the maker's real WMI, the check digit in
position 9, and the model-year code in position 10 matching the plate's age
identifier. A unit test checks them.

The nine simulated vehicles drive **on real London streets** (loops built
with OSRM) alongside the real module:
- speed follows a braking curve before bends;
- virtual drivers occasionally "lose" their phone (about 0.5 times an hour,
  for 2–8 minutes); the vehicle then uploads over LTE and the dashboard shows
  the channel switch;
- IMU accelerations are derived from the motion (longitudinal from the change
  of speed, lateral as v²κ);
- trips, stops and events are random processes with parameters from YAML;
- **15 fictional drivers** of the demo company (`data/drivers/drivers.yaml`)
  with an HR record: experience, hiring date, mileage and incidents before
  the system was fitted. They have illustrated avatars (not photographs)
  drawn by `tools/avatars` from `data/drivers/avatars.yaml`. Twelve of them
  drive the virtual vehicles and change vehicles every shift; each has a
  behaviour profile with an absolute rate of harsh events per hour of
  driving: calm 0.3, normal 1, aggressive 4 (`config/simulator.yaml`,
  `drivers.profiles`). The dashboard leaderboard separates them from the data
  alone.

The simulator sends real `TelemetryBatch` messages to the same ingest as the
phone. To the server, real and virtual vehicles differ only by a flag.

---

## 4. Data flows and reliability

### 4.1 At-least-once delivery without loss

1. The module gives each record (event or summary) a sequence number, an
   epoch (`seq_epoch`) and a boot number (`boot_id`). Records stay in the
   outbox until acknowledged.
2. The phone puts the records into its SQLite queue and sends them to the
   server.
3. The server responds with an `IngestAck` carrying the numbers of the last
   stored records. Repeated records create no duplicates
   (`ON CONFLICT DO NOTHING`).
4. The phone forwards the acknowledgement (ACK) to the module, which frees the
   outbox.
5. When the link drops, everything unacknowledged is resent: events first
   (indicate), then summaries.

### 4.2 Time without a clock

The module has no real-time clock and counts time from power-on. The gateway
(the phone, or the server on LTE) anchors each boot to wall-clock time once;
the first anchor stays in force (ADR 0003). Records sent late or resent get
the correct time.

### 4.3 LTE fallback

1. Once a second the module checks whether a phone is connected and taking
   the summary stream.
2. If there has been no phone for longer than a set time (60 s by default),
   the module brings up PPP through the modem, gets the time over NTP and
   uploads the outbox itself. The batch (`TelemetryBatch`, marked `lte`) and
   the acknowledgement are the same.
3. When the phone returns, PPP is closed and data goes through the phone
   again.

### 4.4 Bus data

1. The bus adapter receives CAN frames, decodes the values and sends
   `VehicleData` over BLE once a second.
2. The module adds the latest bus data to every summary (`Summary.vehicle`).
3. The server stores the values in separate typed columns (for fuel, engine
   hours and mileage analytics) and the VIN on the vehicle record, unless the
   fleet registry already provides one.
4. The app and the dashboard show the values, VIN, fault codes and lamps.

---

## 5. Rule engine: alerts and forecasts

**How it works.** Server alerts come from a rule engine. Each rule is an
entry in `config/backend.yaml`, not code: name, kind, condition, severity
(INFO, WARN or CRITICAL) and three texts — a title, "what it means" and a
recommendation for the driver or dispatcher. Adding or changing a rule is a
YAML edit. The configuration schema checks every rule before the server
starts; an unknown kind, a wrong event type or a missing text fail a CI step.

**Rule kinds:**

| Kind | When it fires |
|---|---|
| **event** | An event of the given types arrived at or above the given severity. Fires immediately on ingest. |
| **burst** | A vehicle has N events of the given types within a sliding window. |
| **offline** | A vehicle in one of the given states (for example "in a trip") has been silent longer than the given time. Checked periodically. |
| **insight** | A predictive-analytics forecast reached the given level. |

**Rules in the current configuration:**

| Rule | Condition | Severity |
|---|---|---|
| Impact detected | an IMPACT event | CRITICAL |
| Severe harsh manoeuvre | harsh braking, acceleration or cornering at CRITICAL level | WARN |
| Series of harsh events | 3 harsh events within 10 minutes | WARN |
| Vehicle silent during a trip | no data for 2 minutes while "in a trip" | WARN |
| High incident risk predicted | an "incident risk" forecast at HIGH | CRITICAL |

**Engine properties:**
- **No duplicates.** A redelivered event (after the phone reconnects, or over
  LTE) creates no second alert. A burst rule raises at most one alert per
  vehicle per window; the forecast rule at most one per vehicle per
  30 minutes while the risk stays high, acknowledged or not.
- **Resent records raise no alarms.** Rules consider only the new records of
  each batch.
- **Pluggable delivery channels.** An alert goes to every connected channel.
  Currently this is the WebSocket live stream (a pop-up notification and a
  blinking indicator in the app and on the dashboard); the next channel is a
  Telegram bot. Every dispatch is written to a notification log.
- **Acknowledgement and expiry.** A dispatcher acknowledges an alert (Ack) on
  the dashboard or in the app; a setting can require the admin password. An
  unacknowledged alert closes after a set time (30 minutes by default) and is
  marked "expired". The open list stays current; the history is kept in the
  database.

**Predictive analytics** (section 6) feeds the insight rules: a high-risk
incident forecast becomes an alert in the same way as an event or a series of
events.

## 6. Predictive analytics

**Task.** Show the dispatcher a vehicle whose incident likelihood is rising
before an incident happens. An impact or crash is usually preceded by a
series of harsh manoeuvres (fatigue, haste, a difficult stretch of road), so
the forecast is built from the vehicle's own harsh-event rate and its
comparison with the rest of the fleet.

**Principle.** Forecasts are deterministic and explainable:
- each forecast is a rule over stored events, not a black box;
- each forecast states its basis (numbers and windows);
- all thresholds and windows are set in the `insights` section of
  `config/backend.yaml`.

This works from day one, needs no training history and is easy to verify.

**Calculation.** Every 10 seconds the server takes each active vehicle (data
within the last 5 minutes) and counts braking, acceleration, cornering and
impact events in the database over three windows. The median event rate
across the active fleet is computed separately. Three forecasts are built
from these numbers:

| Forecast | Calculation | Levels |
|---|---|---|
| **Risk trend** | Events per hour over the last 15 minutes against the rate over the last hour | 1.5× or more — "risk rising" (WARN); down to 0.67× or less — "risk falling"; fewer than 2 events — "too little data for a trend" |
| **Incident risk** | Number of events in the last 10 minutes; expected events over the next 30 minutes = current rate × 30 min | 2 events — ELEVATED (WARN), 4 — HIGH (CRITICAL), otherwise LOW |
| **Fleet comparison** | The vehicle's event rate divided by the median rate across the active fleet | twice the median or more — "unusual" (WARN), otherwise "normal" |

Example of the wording the dispatcher sees: *"Incident risk HIGH: 4 harsh
events in 10 min, 8 more expected in 30 min"*.

**Output:**
- the latest value of each forecast is stored in the `insights` table (one
  row per vehicle and forecast kind, calculation details in JSON);
- changes go to the dashboard over WebSocket;
- forecasts are available through `GET /api/v1/insights` (for the app and
  external systems);
- an "incident risk" forecast at HIGH raises the "High incident risk
  predicted" alert through the rule engine (section 5), with a description
  and a recommendation.

**Where it is shown:**
- **dashboard, Vehicle:** the three forecasts for the selected vehicle;
- **dashboard, Alerts & Analytics:** a fleet-wide table, riskiest vehicles
  first;
- **app, Analytics:** forecasts for the driver's own vehicle next to the
  alerts.

**Next steps.** With accumulated data, a statistical model can replace the
thresholds (incident probability from features: event rate and strength,
time of day, road section, driver), and predictive maintenance can be added
from the engine hours and mileage supplied by the bus adapter. The interface
stays the same: forecast kind, level, explanation.

## 7. Features by role

**Driver (app):**
- **Monitor:**
  - module indicators (Bluetooth, ignition, IMU, calibration, GPS, upload);
  - warnings;
  - the trip: speed, time, distance, number of events;
  - live acceleration chart;
  - a CAN line: tap for all bus data and the OBD-II / J1939 protocol choice;
  - event feed.
- **Map:** the fleet on a map, the driver's own vehicle highlighted; tap a
  marker for the vehicle card.
- **Analytics:** alerts with description, conclusion and recommendation (on
  tap) and risk forecasts.
- **Service:**
  - app update;
  - module health check (Bluetooth / MTU, response time, DeviceInfo, IMU,
    calibration, GPS, outbox, server);
  - server settings, developer panel.
- A blinking alert indicator in the header on every screen.

**Driver (sign-in and account):** phone number, full name, photo; changed
through the account button.

**Dispatcher or owner (dashboard):**
- the fleet on a map in real time, the list and counters, vehicles identified
  by plate and make/model;
- who is driving each vehicle, the driver leaderboard and the driver card;
- which vehicles have lost the driver's phone and are uploading over LTE;
- the selected vehicle: acceleration chart with events, bus data, VIN and
  fault codes;
- alerts with acknowledgement, notifications of new ones.

**Service (bus adapter):** a web page with bus data, statistics, ECU requests
and responses, the latest frames, the protocol choice and Wi-Fi setup.

---

## 8. Technology stack

| Layer | Technologies |
|---|---|
| Firmware | C, ESP-IDF 5.5, FreeRTOS, NimBLE (peripheral and central at once), nanopb, TWAI (built-in CAN), esp_modem (PPP), esp_http_client (TLS), mDNS, HTTP server |
| Bus protocols | OBD-II (SAE J1979, ISO 15765-2/-4, ISO-TP), J1939 (-21 transport BAM/RTS-CTS, -71 parameters, -73 DM1/DM2) |
| Data contract | Protobuf v1 (buf): nanopb for C, Go, TypeScript (protoc-gen-es), Dart (protoc-gen-dart); golden vectors |
| Server | Go: chi, pgx/v5, sqlc, goose; TimescaleDB 2 on PostgreSQL 16 (hypertables, compression and retention); WebSocket; bcrypt |
| Dashboard | SvelteKit (adapter-static), Svelte 5 runes, TypeScript, Tailwind 4, Leaflet, Observable Plot, vitest |
| App | Flutter (Android, minSdk 26): flutter_reactive_ble, sqflite, flutter_map, image_picker, protobuf; Kotlin for the foreground service |
| Configuration | YAML + JSON Schema + cross-field rules; the `cfggen` generator (C headers, sdkconfig fragments, TS, Dart, brand SVG and PNG, the demo track route) |
| Infrastructure | Docker Compose, nginx + Let's Encrypt on a VPS, container resource limits |
| Quality | Local CI in pinned containers; golangci-lint; firmware host tests under ASan/UBSan (Unity); integration tests on TimescaleDB; a BLE HIL test; svelte-check; flutter analyze/test |
| Map data | OpenStreetMap; OSRM routes |
| Enclosures | OpenSCAD (parametric), STL for 3D printing; Blender Cycles renders |

---

## 9. Hardware and wiring

| Unit | Parts | Document |
|---|---|---|
| Logger module | ESP32-S3-DevKitC-1 N16R8, ICM-20948, u-blox GPS, DIP ×2, button, RGB LED | `hardware/FleetPulse_wiring_v1.2.pdf` |
| Bus adapter | ESP32-S3-DevKitC-1, SN65HVD230, 2×22 socket | `hardware/bus_adapter/WIRING.md`, PDF |
| LTE | Bench: SIM7600E-H HAT, LTE antennas, nano-SIM; the enclosure is sized for a compact A7670E Cat-1 board | `hardware/lte/WIRING.md`, PDF |
| Power | USB-C 5 V (bench), DC/DC 12–36 V → 5 V (vehicle) | same |
| Enclosures | 3D-printable: logger 132 × 62 × 31 mm, bus adapter in two variants (direct plug, on a cable) | `hardware/enclosures/README.md` |

Vehicle connection:
- **OBD-II (J1962):** CAN-H — pin 6, CAN-L — 14, GND — 4/5, +12 V — 16 (for
  future power from the connector).
- **J1939 (Deutsch 9-pin):** C, D, A.

---

## 10. Test results

Testing covered two levels: the bench with real hardware (module, bus
adapter, bus emulator, LTE modem, phone, production server) and the
automated tests of the local CI, which run before every change.

### 10.1 Bench: real hardware and the production server

| What | Result |
|---|---|
| Module → phone → server | MTU 247; on first connection 1,063 buffered records were uploaded with no loss |
| Bus adapter on a J1939 truck emulator | ~198 frames/s, 0 bus errors |
| J1939 decoding | Engine speed 1,200 rpm, road speed 60 km/h, fuel rate 17.5 l/h, total fuel used, odometer |
| J1939 requests | Engine hours — answer in about 1 ms; VIN over RTS/CTS (3 packets); unsupported requests — NACK |
| DM1 | 3 active fault codes and the amber lamp — in the app and on the dashboard |
| Bus → server | VIN, engine hours and fault codes of the vehicle in the database and on the dashboard |
| Protocol switch | A BLE command: the adapter saved the protocol, restarted, and the module reconnected by itself |
| LTE | SIM ready, registered on LTE (−51…−55 dBm); after 60 s without the phone PPP came up and data reached the server through the modem; the phone came back — PPP closed |
| Fleet | 10 vehicles on the dashboard: 1 real, 9 simulated on the streets |
| Deployment | A VPS: TLS (Let's Encrypt), the API behind nginx; the dashboard can be password-protected |

### 10.2 Automated tests (local CI)

The local CI runs **13 gates** (`ci/gates/`): format, proto, config, sqlc,
lint, unit tests, integration tests, hygiene, firmware build, firmware host
tests, app, dashboard, HIL.

| Level | What is checked | Result |
|---|---|---|
| Firmware: host tests on a PC | 8 suites, 55 tests: NMEA parsing, the event detector, trips, the ring buffer, Protobuf, J1939 requests, J1939/DM1 decoding, OBD-II | all pass; built with AddressSanitizer and UBSan — no memory errors or undefined behaviour |
| Firmware: build | Both firmwares (module and bus adapter) build with ESP-IDF 5.5 | bus adapter — 1.07 MB, 29 % partition headroom |
| Data contract | Protobuf golden vectors: the C and Go encoders produce the same bytes | match |
| Server: unit tests | 35 tests in 9 Go packages: ingest and the phone-link state, forecasts, the live hub, the simulator, drivers, app releases, configuration, the code generator, golden vectors | all pass; `go vet` and golangci-lint clean |
| Server: integration tests | 11 tests on a real TimescaleDB in a container: ingest without duplicates, bus data, the alert lifecycle (deduplication, acknowledgement, expiry), drivers (sign-in, leaderboard), a simulator run | all pass |
| App | 8 Flutter tests (offline queue, clock anchoring, uploader), static analysis, APK build | all pass |
| Dashboard | Svelte/TypeScript type checking, 5 unit tests (vitest), build | all pass |
| Hardware in the loop (HIL) | The flashed module over the laptop's Bluetooth: device info, upload order, an acknowledgement clears the queue, nothing acknowledged is resent after a reconnect | pass: the queue is empty after the acknowledgement, only new records arrive after the reconnect |
| Hygiene | Search for hard-coded configurable values, YAML validation against the schemas, generated code up to date | clean |

Every CI step in the pinned containers is green. A change is accepted only
with a green run.

### 10.3 What the bench showed

- **Delivery without loss.** On the phone's first connection the module
  uploaded 1,063 buffered records. The server has no gaps or duplicates.
- **Bus.** The adapter handles ~198 frames/s at 250 kbit/s without errors. A
  J1939 request is answered in about 1 ms.
- **Fallback channel.** After 60 s without the phone the module brings up
  LTE and sends the data; when the phone returns it switches back.
- **Server under a live stream.** 10 vehicles (1 real, 9 simulated) at once;
  the dashboard, alerts and forecasts update in real time.

---

## 11. Engineering decisions

1. **The driver's phone as the gateway, LTE as the fallback.** No SIM card is
   needed in every vehicle, and periods without a phone are still covered.
2. **All detection on the device.** Summaries and events go over BLE instead
   of raw 100 Hz data: the channel stays lean, and events are recorded while
   there is no link.
3. **Protobuf as the single contract.** One schema for four languages; golden
   vectors catch divergence between the C and Go encoders.
4. **Settings are data.** No configurable value lives in code:
   - everything is in YAML with schemas;
   - headers and constants are generated from the YAML;
   - secrets come only from the environment;
   - a separate CI step searches for hard-coded values.
5. **Time by boot**, not by the device clock: see 4.2.
6. **Safe bus access:**
   - read-only by default;
   - requests only from an allow-list of standard parameters;
   - request rate limiting;
   - no writes to the ECU.
7. **The J1939 request code** comes, with its tests, from a library already
   proven on the same emulator.
8. **OBD-II by default** for the target customer (cars and vans); J1939 is
   one button away.
9. **The simulator sends real batches** through the same ingest, so the
   dashboard, alerts and analytics are tested on a live stream.
10. **Bench privacy:** the device's real position never reaches the public
    dashboard. In demo mode the module drives a street route in London.
11. **Local CI in pinned containers:**
    - the same tool versions on any machine;
    - a change is done only when CI is green.

---

## 12. Limitations and next steps

**Limitations of the current version:**
- Event detection uses thresholds (with calibration and hysteresis); there is
  no ML model on the device.
- Vehicle power (DC/DC) is at the prototype stage, and the 3D-printable
  enclosures are designed but not yet tested in a vehicle; the bench runs
  from USB-C.
- LTE was tested on the bench with one SIM (on the SIM7600E HAT); there have
  been no long-term in-vehicle trials.
- The bench generator emulates only J1939 so far; the OBD-II mode is covered
  by the client's unit tests.

**Next steps:**
- automatic detection of the protocol and bus speed (J1962 / J1939);
- "Explain alert": an explanation of the alert by a language model;
- context on the dashboard (weather, cameras, road infrastructure);
- a Telegram bot for incidents;
- phone number confirmation by SMS code at sign-in (in the prototype the
  number only identifies the driver);
- driver coaching reports based on the driver card;
- predictive maintenance from engine hours and mileage.

---

## 13. Repository layout

| Directory | Contents |
|---|---|
| `firmware/esp32s3/` | Module firmware: IMU, GPS, motion (calibration, detector, trips), outbox, BLE, the bus-adapter link, LTE |
| `firmware/bus_adapter/` | Bus adapter firmware: TWAI, J1939 (decoder, requests), OBD-II, BLE, Wi-Fi, web page |
| `backend/` | Server (ingest, fleet, history, alerts, forecasts, drivers, releases) and the simulator |
| `app/` | Driver app (Flutter) |
| `dashboard/` | Dashboard (SvelteKit) |
| `proto/` | Data contract (Protobuf v1), golden vectors |
| `config/` | All settings: YAML, schemas, rules, code generation |
| `data/` | Demo data: the fleet registry, the drivers of the demo company and their avatars, simulator routes |
| `hardware/` | Wiring diagrams (PDF, HTML sources), wiring notes, 3D-printable enclosures |
| `tools/` | Generator, BLE tools, route generator, avatar generator, build and deployment |
| `ci/` | Local CI |
| `docs/adr/` | Architecture decision records |
| `docs/description/` | Project description, screenshots and renders |

---

## 14. Screenshots (`docs/description/img/`)

### Dashboard

- [`dashboard_1_fleet.jpg`](img/dashboard_1_fleet.jpg) — Fleet: the fleet on
  the London map, the vehicle list with plates, drivers and phone-link
  indicators, open alerts.
- [`dashboard_2_vehicle_real.jpg`](img/dashboard_2_vehicle_real.jpg) —
  Vehicle: the real module with its acceleration chart and bus data.
- [`dashboard_3_alerts_analytics.jpg`](img/dashboard_3_alerts_analytics.jpg) —
  Alerts & Analytics: open alerts, fleet-wide forecasts, live event feed.
- [`dashboard_4_vehicle_sim.jpg`](img/dashboard_4_vehicle_sim.jpg) —
  Vehicle: a simulated van from the latest alert, with its forecasts and events.
- [`dashboard_5_drivers.jpg`](img/dashboard_5_drivers.jpg) — Drivers: the
  leaderboard and a driver card.
- [`dashboard_6_about.jpg`](img/dashboard_6_about.jpg) — About: the pages
  in one paragraph each.

![Dashboard: Fleet](img/dashboard_1_fleet.jpg)

### Driver app

- [`app_1_signin.jpg`](img/app_1_signin.jpg) — Sign-in: phone number, full
  name, photo.
- [`app_2_monitor.jpg`](img/app_2_monitor.jpg) — Monitor: module status, the
  trip, the acceleration chart, the CAN line, events.
- [`app_3_map.jpg`](img/app_3_map.jpg) — Map: the fleet, with the driver's own
  vehicle highlighted.
- [`app_4_analytics.jpg`](img/app_4_analytics.jpg) — Analytics: alerts and risk
  forecasts.
- [`app_5_service_health.jpg`](img/app_5_service_health.jpg) — Service: the
  module health check.
- [`app_6_account.jpg`](img/app_6_account.jpg) — Account: the driver's phone,
  name and photo.
- [`app_7_vehicle_bus.jpg`](img/app_7_vehicle_bus.jpg) — Vehicle bus: all bus
  data and the OBD-II / J1939 protocol choice.

### Hardware

3D-printable enclosures for the in-vehicle kit, in parametric OpenSCAD with
ready STL files: the logger module (132 × 62 × 31 mm) and the bus adapter in
two variants, plugged directly into the diagnostic connector or on a cable.
Details, print settings and dimensions to verify are in
[`hardware/enclosures/README.md`](../../hardware/enclosures/README.md).

![FleetPulse in-vehicle hardware](img/hardware_annotated.jpg)

The images below are renders of the enclosure models (Blender Cycles).

- [`hardware_annotated.jpg`](img/hardware_annotated.jpg) — the in-vehicle kit
  with its parts labelled.
- [`hardware_hero.jpg`](img/hardware_hero.jpg) — the logger module (LTE and
  GPS antennas, power connector) and the bus adapter together.
- [`hardware_logger.jpg`](img/hardware_logger.jpg) — the logger module
  enclosure.
- [`hardware_adapter_direct.jpg`](img/hardware_adapter_direct.jpg) — the bus
  adapter, variant A: the plug underneath.
- [`hardware_adapter_cable.jpg`](img/hardware_adapter_cable.jpg) — the bus
  adapter, variant B: on a cable.
