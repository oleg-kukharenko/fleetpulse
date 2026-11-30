# FleetPulse

BLE edge telemetry and driver-behaviour analytics for small fleets:
ESP32-S3 + ICM-20948 + GPS on board, the driver's phone (PWA, Web Bluetooth)
as the bridge, Go + TimescaleDB backend, owner dashboard.

> Work in progress. The full README (architecture, demo, honest limitations)
> comes with v0.1.0.

## Repository

| Path | What |
|---|---|
| `config/` | All tunable values (YAML) with JSON Schemas, invariants and environment overlays — see [ADR 0001](docs/adr/0001-yaml-configuration-and-codegen.md) |
| `pkg/config/` | Go loader: overlay merge, schema + invariant checks, `${VAR}` secrets |
| `tools/cfggen/` | Validates `config/` and generates the firmware header, PWA/dashboard constants and brand SVGs |
| `ci/` | Local CI — see [ADR 0002](docs/adr/0002-local-containerized-ci.md) |
| `firmware/esp32s3/` | ESP-IDF project |
| `proto/` | Protobuf contract shared by firmware, backend and PWA |
| `backend/`, `dashboard/`, `deploy/` | Go API and simulator, SvelteKit PWA + dashboard, Compose + Caddy |
| `assets/brand/` | Logo: templates in `src/`, generated SVGs |
| `hardware/` | Wiring diagram |
| `docs/adr/` | Architecture decisions |

## Develop

Host prerequisites: Docker, git, bash, python3 with PyYAML. Every tool runs in
a pinned container image (`ci/ci.yaml`).

```bash
git config core.hooksPath .githooks   # pre-commit: fast gates, pre-push: full CI
tools/generate.sh                     # after editing config/*.yaml
tools/idf.sh build                    # firmware, in the pinned ESP-IDF image
tools/idf.sh -p /dev/ttyACM0 flash monitor
ci/run.sh                             # full local CI; ci/run.sh config lint — a selection
```

A change is done when `ci/run.sh` is green.
