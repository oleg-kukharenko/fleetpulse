# FleetPulse

FleetPulse is driver-behaviour and vehicle telemetry for small fleets, such as
a delivery company with 5–20 vans. It links the vehicle, the driver and the
fleet operator in one system, with an on-board kit under $50 per vehicle.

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

## What it does

| Feature | Details |
|---|---|
| **Driving events** | Harsh braking, harsh acceleration, harsh cornering and impacts are detected on the device from 100 Hz IMU data. The device calibrates its own mounting orientation. Trips start and end from ignition and motion. |
| **Vehicle data** | Engine speed, road speed, coolant temperature, fuel rate and fuel level, odometer, engine hours, VIN, fault codes and warning lamps. They come from **OBD-II (J1962)**, the default for cars and vans, or from **J1939** for trucks, chosen in the app. |
| **Delivery that does not lose data** | Every record is numbered and kept on the device until the server acknowledges it. The path is device → BLE → phone (with its own offline queue) → server. If the phone is gone, the device uploads over its **LTE modem** and goes back to BLE when the phone returns. Nothing is lost or duplicated. |
| **Live dashboard** | A map of the whole fleet; vehicles are listed by registration plate and model, with their driver and the link to the driver's phone (phone or LTE). Selecting a vehicle shows its live acceleration chart with events, its bus data, alerts and predictions. |
| **Drivers** | The driver signs in from the app with a phone number, a name and a photo. Every record carries the driver id. A leaderboard ranks drivers by a score over 30 days (weighted events per hour of driving); the driver card shows the record, this shift, total mileage, statistics and the vehicle driven now. |
| **Alerts** | A rules engine handles impacts, critical harsh events, bursts of events, a vehicle going offline during a trip, and predicted incidents. Each alert carries a description and a recommendation. Notification channels are pluggable. Unacknowledged alerts expire. |
| **Predictive analytics** | For each vehicle, the server computes a risk trend, the expected incident count over the next 30 minutes with a risk level, and anomalies against the fleet median. A high risk raises a *predicted incident* alert. |
| **Driver app** | A native Android app (Flutter) with driver sign-in and an account page. **Monitor** shows the vehicle, trip, acceleration chart, CAN data, warnings and events. **Map** shows the fleet. **Analytics** shows alerts and predictions. **Service** covers app self-update, a module health check and settings. It keeps working with the screen off. |
| **Virtual fleet** | Nine simulated vans drive real London streets (OSRM routes) next to the real device, driven by twelve fictional drivers in shifts with calm, normal or aggressive profiles. Vehicles come from a fleet registry (make, model, plate, VIN). |

## Architecture

```mermaid
flowchart LR
  subgraph Vehicle
    BA["Bus adapter<br/>ESP32-S3 + SN65HVD230<br/>OBD-II / J1939"]
    M["Module<br/>ESP32-S3 + ICM-20948 + GPS<br/>events · trips · outbox"]
    LTE["SIM7600E<br/>LTE modem"]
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
| LTE | SIM7600E HAT on UART2 with PPP; an optional uplink when the phone is gone — [wiring](hardware/lte/WIRING.md) |
| Power | USB-C 5 V on the bench; a 12–36 V → 5 V DC/DC converter in a vehicle |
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

## Run it

Host requirements: Docker, git, bash, and python3 with PyYAML. Every tool
runs in a pinned container (`ci/ci.yaml`). No hardware is needed to see the
system: the simulated fleet feeds the dashboard.

```bash
cp deploy/.env.example deploy/.env            # set passwords and tokens
tools/stack.sh --profile demo up -d --build   # database, API and the simulated fleet
tools/dashboard.sh dev                        # dashboard on http://localhost:5173
tools/idf.sh -p /dev/ttyACM0 flash            # module firmware
tools/idf.sh --adapter -p /dev/ttyACM1 flash  # bus adapter firmware
tools/app.sh run                              # build the app and install it on a phone (adb)
ci/run.sh                                     # full local CI; ci/run.sh lint test — a selection
```

A change is done when `ci/run.sh` is green. The CI gates are format, proto,
config, sqlc, lint, unit and integration tests, hygiene (no hard-coded
tunables, no secrets), both firmware builds, firmware host tests, app,
dashboard, and hardware-in-the-loop. GitHub Actions runs the gates that need
no SDK on the host or hardware.

Full installation — server, nginx, guest access, app, firmware, verification
and maintenance: [docs/deployment.md](docs/deployment.md).

## Screenshots

| Dashboard | |
|---|---|
| ![Vehicle: the real module](docs/description/img/dashboard_2_vehicle_real.jpg) | ![Alerts and analytics](docs/description/img/dashboard_3_alerts_analytics.jpg) |
| ![Drivers](docs/description/img/dashboard_5_drivers.jpg) | ![Vehicle: a simulated van](docs/description/img/dashboard_4_vehicle_sim.jpg) |

| Driver app | | | |
|---|---|---|---|
| ![Sign-in](docs/description/img/app_1_signin.jpg) | ![Monitor](docs/description/img/app_2_monitor.jpg) | ![Map](docs/description/img/app_3_map.jpg) | ![Analytics](docs/description/img/app_4_analytics.jpg) |

## Licence

Apache License 2.0 — see [LICENSE](LICENSE) and [NOTICE](NOTICE). Third-party
material: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Security notes and
known limitations: [SECURITY.md](SECURITY.md). Contributing:
[CONTRIBUTING.md](CONTRIBUTING.md).
