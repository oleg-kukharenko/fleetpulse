# ADR 0001 — YAML configuration as the single source, code generated from it

- Status: accepted
- Date: 2026-11-30

## Context

The same numbers live in four places: firmware (GPIO, thresholds, UUIDs,
timings), the PWA (UUIDs, upload and retry policy), the backend (score
weights, alert rules, retention) and the dashboard (brand colours). Written as
literals, they drift apart and every change becomes a hunt. The project rule
is: programs are separate from data, settings live in YAML, no hardcoded
tunables.

## Decision

1. `config/<name>.yaml` is the only place for tunable values. One document per
   consumer domain: `device`, `protocol`, `gateway`, `backend`, `brand`.
2. Every document has a JSON Schema (`config/schema/<name>.schema.yaml`,
   draft 2020-12, `additionalProperties: false`, all keys required) and may
   have cross-field invariants (`<name>.rules.yaml`: `lt`, `le`, `unique`),
   e.g. hysteresis `exit_g < enter_g`, no GPIO used twice. The schema also
   encodes hardware facts such as the forbidden ESP32-S3 pins.
3. Environment overlays (`config/env/<env>/<name>.yaml`) are deep-merged over
   the base. Merge keys (`<<`) are rejected; anchors/aliases are allowed.
4. Secrets are never written to YAML. A string may reference `${VAR}`; it is
   resolved when a service decodes its document, and an unset variable stops
   the start.
5. Consumers:
   - backend and simulator load YAML at start-up (`pkg/config`);
   - firmware, PWA, dashboard and brand assets get generated files from
     `tools/cfggen`, driven by `config/codegen/codegen.yaml` (emitters
     `c_header`, `ts_module`, `template`). A document with `${VAR}` cannot be
     a generator source, so secrets cannot be compiled in.
6. Generated files are committed (firmware builds without Go); CI gate
   `20-config` regenerates in memory and fails on any difference.
7. CI gate `50-hygiene` greps program sources for patterns of values that
   belong in config (`ci/ci.yaml: hardcode`).

## Consequences

- A threshold change is one YAML edit, validated before any build.
- Firmware sees `FP_CFG_<DOC>_<PATH>` macros; runtime-tunable values (NVS)
  take their defaults from them.
- Adding a setting means touching the schema too; that is intended.
- spec v1.2 remains the rationale for the numbers, `config/` is where they live.
