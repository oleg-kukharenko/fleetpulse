# FleetPulse

[![ci](https://github.com/oleg-kukharenko/fleetpulse/actions/workflows/ci.yml/badge.svg)](https://github.com/oleg-kukharenko/fleetpulse/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue)](LICENSE)

FleetPulse is driver-behaviour and vehicle telemetry for small fleets, such as
a delivery company with 5–20 vans. It links the vehicle, the driver and the
fleet operator in one system, with an on-board kit of about $50 per vehicle.

**Status: working prototype.** The full chain runs on a bench: one real logger
module with a bus adapter on a J1939 emulator, the driver app on a phone, the
server and the dashboard on a VPS, and nine simulated vans. It has not been
installed in a vehicle. Published as is, without support ([SUPPORT.md](SUPPORT.md)).

**Live demo:** [fleet.starflow.team](https://fleet.starflow.team/guest?t=3Fk-iG2_up70ySieij3NkFJS)
(the browser passes a short automated check first; read-only).

Each vehicle carries two small devices:

- **The module** (ESP32-S3 + IMU + GPS) detects harsh braking, harsh
  acceleration, harsh cornering and impacts, and tracks trips.
- **The bus adapter** (ESP32-S3 + CAN transceiver) reads the vehicle's OBD-II
  or J1939 bus.

The driver's phone carries the data to the server over BLE. When the phone is
gone, the module switches to its own LTE modem. The server stores the data,
runs alert rules and predictive analytics, and feeds a live fleet dashboard
and the driver app.

![Dashboard: fleet](docs/description/img/dashboard_1_fleet.jpg)

## Results

Measured on the bench; details in [docs/testing.md](docs/testing.md).

| What | Result |
|---|---|
| Bus adapter on a J1939 emulator | ~198 frames/s, 0 bus errors; engine speed, road speed, fuel rate, odometer decoded; engine hours and VIN requested (RTS/CTS); DM1 codes and lamps reported |
| Offline buffering | 1 063 records buffered on the module, uploaded on the phone's first connection with no gaps and no duplicates |
| Phone lost | after 60 s without the phone the module uploads over LTE; it returns to the phone when it reconnects |
| Fleet on the dashboard | 10 vehicles: 1 real bench module, 9 simulated |
| Automated tests | 116 (Go unit 37, Go integration 11, firmware host 55, Flutter 8, dashboard 5) plus a hardware-in-the-loop BLE test |
| On-board kit | about $50 per vehicle ([BOM](docs/hardware.md)) |

## What it does

| Feature | Details |
|---|---|
| **Driving events** | Harsh braking, harsh acceleration, harsh cornering and impacts are detected on the device from 100 Hz IMU data. The device calibrates its own mounting orientation. Trips start and end from ignition and motion. |
| **Vehicle data** | Engine speed, road speed, coolant temperature, fuel rate and fuel level, odometer, engine hours, VIN, fault codes and warning lamps. They come from **OBD-II (J1962)**, the default for cars and vans, or from **J1939** for trucks, chosen in the app. |
| **Delivery that does not lose data** | Every record is numbered and kept on the device until the server acknowledges it. The path is device → BLE → phone (with its own offline queue) → server. If the phone is gone, the device uploads over its **LTE modem** and goes back to BLE when the phone returns. Nothing is lost or duplicated. |
| **Live dashboard** | A map of the whole fleet; vehicles are listed by registration plate and model, with their driver and the link to the driver's phone (phone or LTE). Selecting a vehicle shows its live acceleration chart with events, its bus data, alerts and predictions. |
| **Drivers** | The driver signs in from the app with a phone number, a name and a photo. Every record carries the driver id. A leaderboard ranks drivers by a score over 30 days (weighted events per hour of driving); the driver card shows the record, this shift, total mileage, statistics and the vehicle driven now. |
| **Alerts** | A rules engine handles impacts, critical harsh events, bursts of events, a vehicle going offline during a trip, and predicted incidents. Each alert carries a description and a recommendation. Notification channels are pluggable. Unacknowledged alerts expire. |
| **Predictive analytics** | Explainable heuristics and linear extrapolation, not machine learning. For each vehicle, the server computes a risk trend, the expected incident count over the next 30 minutes with a risk level, and anomalies against the fleet median. A high risk raises a *predicted incident* alert. |
| **Driver app** | A native Android app (Flutter) with driver sign-in and an account page. **Monitor** shows the vehicle, trip, acceleration chart, CAN data, warnings and events. **Map** shows the fleet. **Analytics** shows alerts and predictions. **Service** covers app self-update, a module health check and settings. It keeps working with the screen off. |
| **Virtual fleet** | Nine simulated vans drive real London streets (OSRM routes) next to the real device, driven by twelve fictional drivers in shifts with calm, normal or aggressive profiles. Vehicles come from a fleet registry (make, model, plate, VIN). |

## Architecture

```mermaid
flowchart LR
  subgraph Vehicle
    BA["Bus adapter<br/>ESP32-S3 + SN65HVD230<br/>OBD-II / J1939"]
    M["Module<br/>ESP32-S3 + ICM-20948 + GPS<br/>events · trips · outbox"]
    LTE["A7670E LTE modem<br/>(bench: SIM7600E-H)"]
    BA -- "BLE: VehicleData" --> M
    M -- UART / PPP --> LTE
  end
  P["Driver app<br/>Flutter, Android<br/>BLE gateway + offline queue"]
  S["Server (Go)<br/>ingest · alerts · predictions<br/>TimescaleDB"]
  D["Dashboard<br/>SvelteKit + Leaflet"]
  SIM["Fleet simulator<br/>9 vehicles, OSRM routes"]
  M -- "BLE: Summary / Event" --> P
  P -- "HTTPS protobuf" --> S
  LTE -. "HTTPS when no phone" .-> S
  SIM -- protobuf --> S
  S -- "REST + WebSocket" --> D
  S -- REST --> P
```

- **One wire contract.** Protobuf v1 is generated for the firmware (nanopb),
  the server and simulator (Go), the dashboard (TypeScript) and the app
  (Dart). Golden vectors are cross-checked between the C and Go codecs.
- **One source of settings.** Every tunable value lives in `config/*.yaml`,
  checked by a JSON Schema plus cross-field rules. The firmware headers,
  sdkconfig fragments and app, dashboard and brand constants are generated
  from it. Secrets come only from the environment.
  ([ADR 0001](docs/adr/0001-yaml-configuration-and-codegen.md))
- **Time without a clock.** Devices count uptime per boot. The gateway
  anchors each boot to wall time once, and the first anchor wins.
  ([ADR 0003](docs/adr/0003-boot-id-time-anchoring.md))

## Hardware

| Part | Details |
|---|---|
| Module | ESP32-S3-DevKitC-1 N16R8, ICM-20948 (I²C, 100 Hz), u-blox GPS (UART, autobaud), DIP switches and a button (ignition / demo / calibration), RGB status LED — [wiring](hardware/FleetPulse_wiring_v1.2.pdf) |
| Bus adapter | ESP32-S3-DevKitC-1 + SN65HVD230 on the built-in CAN controller (TWAI). BLE to the module and Wi-Fi with its own web page — [wiring](hardware/bus_adapter/WIRING.md) |
| LTE | SIMCom A7670E (LTE Cat-1) in the series design; a SIM7600E-H HAT on the bench. Both over UART with PPP (esp_modem), the uplink when the phone is gone — [wiring](hardware/lte/WIRING.md) |
| Power | Logger: 12–36 V vehicle supply → 5 V DC/DC. Adapter: 12 V from OBD-II pin 16 → 5 V DC/DC. USB-C on both is a service port only |
| Enclosures | 3D-printable (PETG/ASA), parametric OpenSCAD: the logger and the bus adapter in two variants — [enclosures](hardware/enclosures/README.md) |

![Hardware](docs/description/img/hardware_hero.jpg)

The bus adapter was checked on a CAN test stand with a J1939 truck emulator.
It received about 198 frames/s with no errors and decoded engine speed, road
speed, fuel rate and odometer. It requested engine hours and the VIN (over
RTS/CTS). It reported the DM1 fault codes and warning lamps. The values
reached the dashboard and the app.

## Technology

| Area | Stack |
|---|---|
| Firmware | ESP-IDF 5.5 (C), FreeRTOS, NimBLE (peripheral and central), nanopb, esp_modem, TWAI, J1939 (with transport protocol), OBD-II / ISO-TP |
| Server | Go: chi, pgx/v5, sqlc, goose; TimescaleDB (hypertables, compression and retention policies); WebSocket live hub |
| Dashboard | SvelteKit, Svelte 5, Tailwind 4, Leaflet, Observable Plot |
| App | Flutter (Android): flutter_reactive_ble, Kotlin foreground service, SQLite outbox, self-update |
| Tooling | Protobuf (buf), JSON Schema config with code generation, local containerized CI (pinned images), host tests with ASan/UBSan, hardware-in-the-loop BLE test |

## Repository

| Path | What |
|---|---|
| `firmware/esp32s3/` | Module firmware: IMU, GPS, motion (calibration, detector, trip state machine), outbox, BLE, adapter link, LTE |
| `firmware/bus_adapter/` | Bus adapter firmware: TWAI, J1939 decoder and requests, OBD-II client, BLE, Wi-Fi and web page |
| `backend/` | API server (ingest, fleet, history, alerts, insights, app releases) and fleet simulator |
| `app/` | Driver app (Flutter) |
| `dashboard/` | Fleet dashboard (SvelteKit) |
| `proto/` | Wire contract (protobuf v1) and golden vectors |
| `config/` | All settings: YAML, schemas, rules, code generation |
| `hardware/` | Wiring diagrams (PDF; HTML sources), 3D-printable enclosures |
| `data/` | Demo data: simulator routes, the fleet registry, the fictional drivers and their avatars |
| `deploy/` | Docker Compose stack, nginx example, public demo set-up |
| `tools/` | Code generator, BLE bench tools, route generator, build and deploy scripts |
| `ci/` | Local CI: gates, pinned images ([ADR 0002](docs/adr/0002-local-containerized-ci.md)) |
| `docs/adr/` | Architecture decisions |
| `docs/description/` | [Full project description](docs/description/FleetPulse_full_description.md), screenshots, renders |

## Quick start (no hardware needed)

Requirements: Docker with Compose, Bash, Python 3 with PyYAML.

```bash
git clone https://github.com/oleg-kukharenko/fleetpulse && cd fleetpulse
cp deploy/.env.example deploy/.env                  # local defaults work as they are
tools/stack.sh --profile demo --profile web up -d --build
# open http://localhost:8000 — nine simulated vans in London within 2–3 minutes
```

The first build takes a few minutes. Stop with `tools/stack.sh --profile demo --profile web down`.

## Building the firmware and the app

```bash
tools/idf.sh -p /dev/ttyACM0 flash            # logger module (ESP-IDF 5.5 in a container)
tools/idf.sh --adapter -p /dev/ttyACM1 flash  # bus adapter
tools/app.sh build                            # driver app APK (needs Flutter and Android SDKs)
```

Full installation — server, nginx, guest access, app, firmware, verification
and maintenance: [docs/deployment.md](docs/deployment.md).

## Testing

`ci/run.sh` runs every check in pinned containers: format, proto, config, sqlc,
lint, unit and integration tests, hygiene (no hard-coded tunables, no
secrets), both firmware builds, firmware host tests, app, dashboard and
hardware-in-the-loop. GitHub Actions runs the checks that need no SDK on the
host and no hardware. What is and is not verified: [docs/testing.md](docs/testing.md).

## Limitations

- Bench prototype: bus data verified on a J1939 emulator
  ([canlog](https://github.com/oleg-kukharenko/canlog)), not on a real truck or car;
  the enclosures are designed, not printed and fitted in a vehicle.
- One shared gateway token in the app and the firmware; driver sign-in without
  SMS verification; read endpoints are public. See [SECURITY.md](SECURITY.md).
- Android only; iOS is not supported.
- Risk predictions are heuristics, not a trained model.

## Safety

The bus adapter only reads the bus. It sends OBD-II requests (modes 01 and 09)
and, when enabled, J1939 requests (PGN 59904); it sends no control commands.
A transmitting node on a bus with a different bit rate can disturb other
nodes. Install it at your own risk, do not connect it to a bus where requests
are not allowed, and test it on a bench first. The project is not certified
for use in vehicles.

## Related project

[canlog](https://github.com/oleg-kukharenko/canlog): a two-bus CAN logger and bench traffic generator
on a Raspberry Pi Zero 2 W by the same author. Its generator and ECU simulator are the J1939 bench
this project's bus adapter was tested against.

## Documentation

[Architecture](docs/architecture.md) · [Protocol](docs/protocol.md) ·
[Hardware and BOM](docs/hardware.md) · [Testing](docs/testing.md) ·
[Deployment](docs/deployment.md) · [FAQ](docs/faq.md) ·
[Development](docs/development.md) · [Decisions](docs/adr/) ·
[Full description](docs/description/FleetPulse_full_description.md) ·
[Changelog](CHANGELOG.md)

## Screenshots

| Dashboard | |
|---|---|
| ![Vehicle: the real module](docs/description/img/dashboard_2_vehicle_real.jpg) | ![Drivers](docs/description/img/dashboard_4_drivers.jpg) |

| Driver app | | |
|---|---|---|
| ![Sign-in](docs/description/img/app_1_signin.jpg) | ![Monitor](docs/description/img/app_2_monitor.jpg) | ![Analytics](docs/description/img/app_3_analytics.jpg) |

## Commercial work

Paid engineering work only: [Upwork](https://www.upwork.com/freelancers/~01b961457b9b5559b1) · info@starflow.team
(not a support channel, see [SUPPORT.md](SUPPORT.md)).

## Licence

Apache License 2.0 — see [LICENSE](LICENSE) and [NOTICE](NOTICE). Third-party
material: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Security notes and
known limitations: [SECURITY.md](SECURITY.md). Published as is, without support:
[SUPPORT.md](SUPPORT.md).
