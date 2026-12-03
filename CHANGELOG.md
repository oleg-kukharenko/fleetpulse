# Changelog

## 0.1.0 — 2026-12-04 — first public release

### Included

- **Logger module firmware** (ESP32-S3, ESP-IDF 5.5): ICM-20948 at 100 Hz,
  mounting calibration, harsh braking / acceleration / cornering and impact
  detection, trip state machine, u-blox GPS with autobaud, one-second
  summaries, an outbox with sequence numbers and acknowledgement, BLE
  peripheral and central at the same time, LTE fallback over PPP after 60 s
  without the phone.
- **Bus adapter firmware** (ESP32-S3 + SN65HVD230): OBD-II mode 01 PIDs and
  VIN (default), J1939 broadcast groups, DM1 and requests over PGN 59904,
  protocol switch from the app, own web page over Wi-Fi.
- **Driver app** (Flutter, Android): BLE gateway with an SQLite offline queue,
  driver sign-in, monitor, map, analytics and service screens, self-update.
- **Server** (Go, TimescaleDB): idempotent protobuf ingest with per-boot clock
  anchors, read API, WebSocket live stream, YAML-defined alert rules,
  heuristic risk insights, driver scoring and leaderboard, fleet registry,
  app releases.
- **Dashboard** (SvelteKit): fleet map, vehicle page, drivers, alerts and
  analytics.
- **Fleet simulator**: nine virtual vans on London street routes with
  fictional drivers and behaviour profiles.
- **Wire contract**: Protobuf v1 for C, Go, TypeScript and Dart, with golden
  vectors.
- **Configuration**: all settings in `config/*.yaml` with JSON Schemas and
  code generation.
- **Hardware**: wiring sheets, parametric OpenSCAD enclosures with STL files.
- **Tooling**: local CI in pinned containers (13 gates), GitHub Actions for
  the gates that need no host SDK or hardware, Docker Compose deployment.
- **Documentation**: README, deployment guide, architecture, protocol,
  testing, hardware, FAQ, four ADRs, security notes.

### Known limitations

- Prototype. Tested on a bench only: the bus adapter on a J1939 emulator, LTE
  on a SIM7600E-H HAT; no real vehicle. The OBD-II mode is covered by host
  tests only.
- The series LTE modem (A7670E), the vehicle power supply and the enclosures
  are designed but not built or tested.
- All dashboard vehicles except one bench module are simulated.
- Risk insights are threshold heuristics and a linear extrapolation, not
  machine learning; their predictive value has not been measured.
- Security: one shared gateway token in the app and firmware, unverified
  driver sign-in, public read endpoints, unencrypted BLE, development signing
  key. See `SECURITY.md`.
- Android only; no iOS app.
- The bus adapter can transmit on the CAN bus and does not recover from
  bus-off.
