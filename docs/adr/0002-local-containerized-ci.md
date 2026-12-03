# ADR 0002 — Local CI in pinned containers

- Status: accepted (supersedes the GitHub Actions plan of spec v1.2 §8.12)
- Date: 2026-11-30

## Context

The project rule is that CI runs locally. The toolchain is wide (Go,
golangci-lint, sqlc, buf, Node, ESP-IDF) and must not depend on what happens
to be installed on the developer machine.

## Decision

- Entry point `ci/run.sh`; settings `ci/ci.yaml`; gates `ci/gates/NN-name.sh`
  run in name order. A gate may depend on another (`# after: NAME`) and is
  BLOCKED when that one failed. Logs and the report go to `.cache/ci/`.
  Exit codes: 0 green, 1 failed, 3 green but incomplete (gate selection).
- Every tool runs in a container image pinned in `ci/ci.yaml`
  (`containers.images`), as the current user, with the repository at `/src`
  and a persistent cache at `/cache`. Host prerequisites: docker, git, bash,
  python3 with PyYAML.
- Git hooks (`.githooks`, enabled by `git config core.hooksPath .githooks`):
  pre-commit runs the fast gates, pre-push runs the full CI.
- Work is done only when the full CI is green. No hosted CI.
- Containers run as the current user. Tool directories an image expects to
  write as root are mounted from the CI cache (`containers.images.*.cache_mounts`),
  never fixed by running as root.
- ESP-IDF `sdkconfig` is a derived file (`sdkconfig.defaults` +
  `sdkconfig.gen.defaults` generated from YAML). ESP-IDF applies defaults only
  to options missing from an existing `sdkconfig`, so the CI derives it afresh
  on every run and `tools/idf.sh` re-derives it when a defaults file is newer.
  Settings change in those files, never through `menuconfig`.
- Exception for size: the Flutter SDK, the Android SDK and the Gradle cache
  (several GB, kept on the development machine) are mounted from the host
  into the pinned `app` image (`containers.images.app.host_mounts`; the
  Flutter path from `FLUTTER_SDK`). Gate 70-app fails when
  the mounted Flutter is not the version in `ci/ci.yaml`.

## Consequences

- The same images build and test everything; a toolchain bump is one line in
  `ci/ci.yaml`.
- New components add gates (`proto`, `firmware` in `espressif/idf`,
  `dashboard` in `node`) instead of host installs.
- `ci/run.sh` stays the reference. Since the repository became public,
  GitHub Actions (`.github/workflows/ci.yml`, free for public repositories)
  runs the same script for the gates that need no host SDK or hardware.
