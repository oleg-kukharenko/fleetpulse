# Frequently asked questions

FleetPulse is published as is, without support. This page answers the
questions a reader would otherwise ask the author. For the installation steps
see [deployment.md](deployment.md); for what was and was not tested see
[testing.md](testing.md).

## Scope and status

### Is it production-ready?

No. It is a prototype built to show the whole chain from the vehicle bus to
the dashboard. Known gaps include one shared gateway token built into the app
and firmware, driver sign-in without verification, public read endpoints
(including driver phone numbers), an unencrypted BLE link, and app builds
signed with a development key. [SECURITY.md](../SECURITY.md) lists them. Do
not store real personal data on it without closing those gaps.

### Has it been used in a real vehicle?

No. Everything was tested on a bench: one logger module, one bus adapter on a
J1939 truck emulator, an LTE modem on a HAT, a phone and a server. The other
nine vehicles on the dashboard are simulated. The enclosures and the vehicle
power supply are designed but not built.

### Will you add feature X, fix bug Y, or answer questions?

No. The project is published as is. Issues and pull requests may not be
answered. Fork it and change what you need; the licence allows that.

### What is the licence?

See the Licence section of the [README](../README.md), the `LICENSE`,
`NOTICE` and `THIRD_PARTY_NOTICES.md` files.

## Vehicles and hardware

### Does it work with my car, van or truck?

Possibly, but it has not been tried on any real vehicle.

- **Cars and vans:** the adapter speaks OBD-II over CAN (ISO 15765-4) at
  500 kbit/s with 11-bit identifiers on the J1962 connector. Vehicles whose
  diagnostic port uses another protocol (K-line, J1850) or another bit rate
  are not supported. Which PIDs answer depends on the vehicle; unsupported
  values stay empty.
- **Trucks:** the adapter speaks J1939 at 250 kbit/s (500 kbit/s can be set
  in `config/bus_adapter.yaml`).
- **Electric vehicles** may not answer engine PIDs at all.

The bus data was verified only on a J1939 emulator. The OBD-II mode is
covered only by host tests. Try the adapter on a bench first: it transmits on
the bus, and on a bus with a different bit rate it can disturb other nodes
(see `SECURITY.md`).

### Which signals does it read?

Engine speed, road speed, coolant temperature, fuel rate, fuel level (OBD-II
only), total fuel used, odometer, engine hours (J1939), VIN, active fault
codes and warning lamps. The exact PIDs and PGNs are listed in
[hardware.md](hardware.md), section 3.

### Can it write to the ECU, clear fault codes or change settings?

No. It sends only read requests: OBD-II mode 01 and 09, and J1939 requests
(PGN 59904) for a fixed list of PGNs. There is no code that writes to an ECU.

### Why two devices instead of one?

The IMU must be fixed rigidly to the vehicle body to measure the vehicle's
accelerations; a device hanging from the diagnostic connector is not. The
diagnostic connector is also often in an awkward place for GPS and LTE
antennas. The bus adapter is small and optional: the logger module works
without it, and then summaries simply carry no bus data.

### Can I use another microcontroller?

Not without porting work. The firmware is written for ESP-IDF 5.5 on the
ESP32-S3 and uses NimBLE (peripheral and central at the same time), the
built-in CAN controller (TWAI), PSRAM for the outbox and `esp_modem` for LTE.
The logic modules are plain C11 with no ESP-IDF dependency and are tested on
a PC: the event detector, calibration, the trip state machine, the NMEA
parser, the outbox ring, the J1939 decoder and request library, and the
OBD-II client. Those can be reused on another platform; the drivers, BLE and
task code must be rewritten.

### Where can I buy the parts?

From any electronics distributor or online marketplace. The part numbers are
in [hardware.md](hardware.md), section 5, with approximate prices. The
enclosure dimensions for the A7670E board and the J1962 plug are estimates;
measure your parts before printing.

### Do I need the LTE modem?

No. Without it the module depends on the driver's phone and keeps records in
its outbox (up to 1 000 events and 7 200 summaries, about two hours of
summaries) until the phone returns. Set `lte.enabled: false` in
`config/device.yaml`.

## Design choices

### Why use the driver's phone as the gateway?

Drivers already carry smartphones, so no SIM card and data plan are needed in
every vehicle. The LTE modem covers the time when the phone is missing: after
60 s without a phone the module uploads by itself, and returns to the phone
when it comes back.

### Is there an iOS app?

No. The app is Android only (Flutter, Android 8.0 / API 26 or later). Running
as a BLE gateway in the background on iOS needs CoreBluetooth background
modes, which were left out. See [ADR 0004](adr/0004-native-driver-app.md).

### Why not machine learning?

There is no training data: no real fleet has used the system. Event detection
on the device uses thresholds with calibration and hysteresis. The server's
"predictions" are explainable heuristics: event counts over time windows, a
linear extrapolation of the current event rate, and a comparison with the
fleet median. Every number can be checked by hand from the stored events and
the thresholds in `config/backend.yaml`. See
[architecture.md](architecture.md), section 8.

### Why TimescaleDB?

Summaries arrive once a second per vehicle and are almost always read by time
range. TimescaleDB adds partitioning by time, compression and retention
policies to PostgreSQL, while keeping plain SQL, transactions and unique
constraints, which the idempotent ingest relies on.

### Why Protobuf?

One schema generates code for C (nanopb, fixed-size, no heap on the device),
Go, TypeScript and Dart. The encoding is compact enough for one message per
BLE notification at an MTU of 247 bytes. Golden vectors check that the C and
Go encoders produce identical bytes.

## Building and running

### Can I run it without any hardware?

Yes. The simulator drives nine virtual vans on London streets and sends real
batches to the same ingest:

```sh
cp deploy/.env.example deploy/.env            # set passwords and tokens
tools/stack.sh --profile demo up -d --build   # database, API and the simulator
tools/dashboard.sh dev                        # dashboard on http://localhost:5173
```

### The build fails. What are the common causes?

| Symptom | Cause and fix |
|---|---|
| `docker: command not found`, or permission denied on the Docker socket | Every tool runs in a container. Install Docker and add your user to the `docker` group (log out and in again). The host also needs git, bash and python3 with PyYAML |
| Flashing fails with permission denied on `/dev/ttyACM0` | Add your user to the `dialout` group and log in again; check the port with `ls /dev/ttyACM*` |
| Gate `70-app` reports a Flutter version mismatch, or the app build cannot find Flutter | The app needs Flutter 3.50.1 and the Android SDK on the host. Set `FLUTTER_SDK` in `ci/local.env` if Flutter is not in `~/flutter`; the Android SDK is expected in `~/android-sdk` |
| The app build fails on signing | Create `~/.android/debug.keystore` (Android Studio or `keytool` creates it). Every build is signed with this key so that updates install over each other |
| `adb install` reports a signature mismatch | The installed app was signed with another key. Uninstall it once (its local data is lost); later builds install over it |
| The API exits with "ingest_tokens resolves to no token" | `INGEST_TOKENS` is empty in `deploy/.env` |
| Uploads fail with 401 | The app or module has a token that is not in `INGEST_TOKENS` |
| Uploads fail with 404 "unknown device" | The device is not in `data/vehicles/fleet.yaml` and `ingest.auto_register` is false |
| A firmware setting change has no effect | Settings are not changed through `menuconfig`. Edit `config/*.yaml`, run `tools/generate.sh`, and rebuild |

More in [deployment.md](deployment.md), section 12.

### Can I skip the local CI and use GitHub Actions only?

GitHub Actions runs every gate except the app build (`70-app`, needs host
SDKs) and the hardware-in-the-loop test (`80-hil`, needs a board). Run those
two locally if you change the app or the module's BLE code.

## Configuration and data

### How do I add my vehicles and drivers?

- Vehicles: `data/vehicles/fleet.yaml`. Add one entry per logger module with
  its `device_id` (`fp-<MAC>`, shown on the module's console and in the app
  under Service → Module), make, model, plate and, optionally, VIN.
- Drivers: `data/drivers/drivers.yaml` (name, phone, licence year, hire date,
  history). Real drivers can also sign in from the app with their phone
  number. Avatars: `data/drivers/avatars.yaml` and `tools/avatars`.
- Restart the API; it upserts both files at start.
- Remove the demo entries and the simulator (`--profile demo`) if you do not
  want the fictional fleet.

### How do I change thresholds and rules?

Every tunable value is in `config/*.yaml`:

| What | Where |
|---|---|
| Harsh-event and impact thresholds, trip timeouts, GPIO, LTE APN and server URL | `config/device.yaml` |
| Bus protocol, bit rates, OBD-II PIDs, J1939 request PGNs | `config/bus_adapter.yaml` |
| Alert rules and their texts, insight thresholds, scoring weights, retention | `config/backend.yaml` |
| Upload intervals, queue size, retries in the app | `config/gateway.yaml` |
| BLE UUIDs, MTU, advertising and connection parameters | `config/protocol.yaml` |
| The simulated fleet | `config/simulator.yaml` |

Schemas in `config/schema/` reject unknown keys and invalid combinations. For
the server, restart it. For firmware, the app or the dashboard, run
`tools/generate.sh` and rebuild, because their settings are compiled in.

### Where is location data stored, and for how long?

Every summary carries the GPS fix when there is one. Summaries and events are
kept for 90 days (`storage.retain_days` in `config/backend.yaml`). Read
endpoints are public in this prototype, so anyone who can reach the API can
read positions. In demo mode (DIP-2) the module sends a synthetic route
instead of its real position.

### Why are some timestamps marked as estimated?

The module has no clock. Each boot is anchored to wall-clock time by the
phone or by NTP on LTE. Records of a boot that reach the server without an
anchor (for example, replayed after a reboot) get an estimate from the
reception time, and the first anchor of a boot is kept. See
[ADR 0003](adr/0003-boot-id-time-anchoring.md).
