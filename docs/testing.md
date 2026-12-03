# Testing

This document lists what is tested, how to run it, and what has not been
verified. Test counts are taken from the source tree at release 0.1.0; they
are counts of test functions, not of assertions.

## 1. Summary

| Level | Where | Count | Runs in |
|---|---|---|---|
| Go unit tests | `*_test.go` without a build tag | 37 tests in 10 packages | gate `40-test` |
| Go integration tests | `*_test.go` with `//go:build integration` | 11 tests in 5 packages | gate `45-integration` |
| Firmware host tests | `firmware/esp32s3/host_test/` | 55 tests in 8 suites | gate `65-host-test` |
| Protobuf golden vectors | `proto/testdata/golden/` | 3 vectors, checked from C and Go | gates `40-test`, `65-host-test` |
| Flutter tests | `app/test/` | 8 tests | gate `70-app` |
| Dashboard tests | `dashboard/src/**/*.test.ts` | 5 tests | gate `75-dashboard` |
| Hardware in the loop | `tools/blebench` | 1 scenario | gate `80-hil` (needs a board) |

## 2. Go tests

**Unit tests** (gate `40-test`: `go test -race -count=1 ./...` in the pinned Go
image).

| Package | Tests | What they check |
|---|---|---|
| `backend/internal/ingest` | 4 | Batch validation, clock-anchor candidates, the acknowledgement, phone/LTE/simulator link detection |
| `backend/internal/insights` | 4 | Rising trend and high incident risk, a quiet vehicle, elevated and falling levels, the fleet median |
| `backend/internal/drivers` | 3 | Score formula, seed file, phone-number normalisation |
| `backend/internal/live` | 2 | WebSocket hub delivery; a slow client does not block |
| `backend/internal/sim` | 9 | Simulator node: sequences, detections pass the device thresholds, ACK and trimming, determinism from a seed, restart as a new epoch, driving on the route, phone loss and return, shift rotation, per-profile event rates |
| `backend/internal/vehicles` | 2 | Fleet registry file; ISO 3779 VIN check digits |
| `backend/internal/httpx` | 1 | App release endpoints |
| `pkg/config` | 6 | Overlay merge, unknown keys rejected by the schema, unknown environment, cross-field invariants, missing `${VAR}`, YAML aliases allowed and merge keys rejected |
| `pkg/wire` | 1 | Go encoding equals the golden vectors |
| `tools/cfggen` | 5 | UUID byte order, C scalars, the repository's configuration, stale generated output detected, Dart emitter |

**Integration tests** (gate `45-integration`: `go test -tags integration`
against a throwaway TimescaleDB container on a private Docker network, removed
afterwards).

| Package | Tests | What they check |
|---|---|---|
| `backend/internal/ingest` | 5 | A repeated batch creates no duplicates; the first clock anchor is kept; unknown device without auto-registration; simulator gateway marks the vehicle; bus adapter data is stored |
| `backend/internal/alerts` | 3 | Event and burst rules (with deduplication); offline-in-trip; unacknowledged alerts expire |
| `backend/internal/drivers` | 1 | Leaderboard |
| `backend/internal/httpx` | 1 | Driver sign-in and photo upload |
| `backend/internal/sim` | 1 | A simulated fleet through the real ingest |

Static analysis: `go vet` via golangci-lint (gate `30-lint`, `.golangci.yml`),
`go mod tidy -diff`, `gofmt` (gate `10-format`).

## 3. Firmware host tests

The platform-independent C modules are compiled with the host compiler and
run under AddressSanitizer and UndefinedBehaviorSanitizer
(`-fsanitize=address,undefined -fno-sanitize-recover=all`, warnings as
errors). LeakSanitizer is disabled because a container does not grant ptrace.
Unity comes from the ESP-IDF tree; `ctest` runs the suites.

| Suite | Module under test | Tests |
|---|---|---|
| `test_nmea` | GPS NMEA parser, with recorded fixtures from NEO-6M, NEO-M8N and NEO-M10 | 6 |
| `test_detector` | Calibration and harsh-event / impact detector | 13 |
| `test_trip` | Trip state machine | 7 |
| `test_ring` | Outbox ring buffer | 5 |
| `test_proto` | nanopb encoding against the golden vectors | 3 |
| `test_ba_vehicle` | Bus adapter J1939 and DM1 decoding | 6 |
| `test_ba_obd2` | Bus adapter OBD-II client | 5 |
| `test_j1939req` | J1939 request library (own harness, not Unity): single frame, BAM, RTS/CTS, NACK, time-outs, aborts, foreign sessions, refusals | 10 |

Total: 55 tests in 8 suites (45 `RUN_TEST` calls in seven Unity suites, plus
10 test functions in `test_j1939req.c`).

Both firmware images are also built in CI (gate `60-firmware`, pinned
`espressif/idf` image), each with a freshly derived `sdkconfig`.

## 4. Protobuf

- Gate `15-proto`: `buf lint`; the generated Go, TypeScript, nanopb and Dart
  code matches a fresh generation; the Go protobuf runtime version equals the
  generator version.
- Golden vectors: `proto/testdata/golden/event_impact.hex`,
  `event_trip_end.hex`, `summary_in_trip.hex`. The C encoder
  (`test_proto.c`) and the Go encoder (`pkg/wire/golden_test.go`) must both
  produce these bytes, which catches divergence between the two codecs.

## 5. App and dashboard

**App** (gate `70-app`, pinned image with the Flutter and Android SDKs mounted
from the host): Flutter version check against `ci/ci.yaml` (3.50.1),
`pub get --enforce-lockfile`, `flutter analyze --fatal-infos`,
`dart format` check, `flutter test`, debug APK build. The 8 tests in
`app/test/gateway_test.dart` cover the SQLite queue (a replayed record is not
queued twice; acknowledgement by kind and epoch; trimming drops the oldest
summaries, never events), the clock anchor (first measurement of a boot is
kept; no offset for a previous epoch) and the uploader (acknowledged records
are removed and the ACK reported; the per-batch cap; a failure keeps the
records and backs off).

**Dashboard** (gate `75-dashboard`, pinned Node image): `npm ci`,
`svelte-check` (warnings fail), `vitest`, production build. The 5 tests in
`dashboard/src/lib/fleet.test.ts` cover the chart window, ordered insertion
without duplicates, status derivation, position interpolation and demo
accelerations.

## 6. Hardware in the loop

Gate `80-hil` runs `tools/blebench` against a flashed logger module over the
workstation's Bluetooth (BlueZ via D-Bus, passed into the container). It
checks `DeviceInfo`, the replay order, that an acknowledgement empties the
outbox, and that nothing acknowledged is sent again after a reconnection. It
needs a powered, flashed board within range; without one the gate fails. It
does not run on GitHub Actions.

## 7. CI gates

Entry point `ci/run.sh`, settings `ci/ci.yaml`, gates `ci/gates/NN-name.sh`
run in name order ([ADR 0002](adr/0002-local-containerized-ci.md)). Every
tool runs in a container image pinned in `ci/ci.yaml`. Logs and the report go
to `.cache/ci/`. Exit codes: 0 green, 1 failed, 3 green but incomplete (a
subset of gates was selected).

| Gate | Checks | Needs |
|---|---|---|
| `10-format` | gofmt, shellcheck | Docker |
| `15-proto` | buf lint, generated code up to date, runtime = generator version | Docker |
| `20-config` | Every config document valid in every environment; generated files up to date | Docker |
| `25-sqlc` | Database access code matches migrations and queries | Docker |
| `30-lint` | golangci-lint, `go mod tidy -diff` | Docker |
| `40-test` | Go unit tests with the race detector | Docker |
| `45-integration` | Go integration tests on TimescaleDB | Docker |
| `50-hygiene` | No tunable values in program sources (`ci.yaml: hardcode`), no forbidden tracked files | Docker |
| `60-firmware` | Build of both firmware images | Docker |
| `65-host-test` | Firmware host tests under ASan/UBSan | Docker |
| `70-app` | Flutter analysis, tests, APK build | Flutter SDK, Android SDK and `~/.android/debug.keystore` on the host |
| `75-dashboard` | Type check, vitest, build | Docker |
| `80-hil` | BLE hardware-in-the-loop | A flashed board and BlueZ |

Run a selection by name, for example `ci/run.sh lint test`. The Git hooks in
`.githooks/` (enable with `git config core.hooksPath .githooks`) run
`format config hygiene` before a commit and the full CI before a push.

**GitHub Actions** (`.github/workflows/ci.yml`) runs on every push and pull
request on `ubuntu-24.04`:

```
ci/run.sh format proto config sqlc lint test integration hygiene host-test firmware dashboard
```

That is every gate except `70-app` (needs host SDKs) and `80-hil` (needs a
board). Exit code 3 is accepted there because the selection is a subset by
design. Gate logs are uploaded as an artifact.

## 8. Bench results

These were measured once on the bench, with real hardware and the deployed
server. They are not repeated automatically.

| What | Result |
|---|---|
| Module → phone → server | MTU 247; on the phone's first connection the module uploaded 1 063 buffered records; the server had no gaps or duplicates |
| Bus adapter on a J1939 truck emulator | About 198 frames/s at 250 kbit/s, 0 bus errors |
| J1939 decoding | Engine speed, road speed, fuel rate, total fuel used, odometer |
| J1939 requests | Engine hours answered in about 1 ms; VIN over RTS/CTS (3 packets); unsupported requests answered with NACK |
| DM1 | 3 active fault codes and the amber lamp shown in the app and on the dashboard |
| Protocol switch | Over BLE: the adapter saved the protocol, restarted, and the module reconnected by itself |
| LTE | SIM ready, registered on LTE (−51 to −55 dBm). After 60 s without the phone, PPP came up and data reached the server through the modem; when the phone came back, PPP was closed |
| Fleet | 10 vehicles on the dashboard: 1 real module, 9 simulated |

## 9. What is not verified

- **No real vehicle.** The bus data was verified only on a J1939 emulator on
  a bench (about 198 frames/s, 0 bus errors, a request answered in about
  1 ms). The adapter has not been connected to a real truck or car.
- **OBD-II mode** has no bench emulator run; it is covered only by the host
  tests of the OBD-II client.
- **Enclosures** are designed (OpenSCAD, STL) but have not been printed and
  fitted in a vehicle. The bench runs from USB-C; the 12–36 V DC/DC supply
  path has not been tested in a vehicle.
- **LTE** was tested on a SIM7600E-H HAT on the bench, with one SIM. The
  series design uses an A7670E, which has not been tested. There have been no
  long-term in-vehicle trials.
- **Driving events in the field.** The detector thresholds have not been
  validated against real driving. On the dashboard, every vehicle except the
  one bench module is simulated, and their events come from the simulator's
  random processes. The bench module's demo mode drives a synthetic GPS route.
- **Insights** are heuristics; whether they anticipate incidents has not been
  measured.
- **Load.** The server has run with 10 vehicles (1 real, 9 simulated). No
  load test beyond that has been made.
- **iOS** is not supported or tested.
