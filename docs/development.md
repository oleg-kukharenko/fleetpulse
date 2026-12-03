# Development

Notes for anyone who forks the project and changes it. The repository itself is published as is (see [SUPPORT.md](../SUPPORT.md)).

## Rules of the codebase

- **Configuration is data.** Tunables (thresholds, periods, sizes, paths, colours) live in `config/*.yaml`, are validated by `config/schema/` and reach the code through generated files (`tools/generate.sh`). Do not hardcode them; the hygiene gate rejects literals it recognises.
- **Generated code is committed.** It covers the config, protobuf and sqlc output. Regenerate it after changing a source (`tools/generate.sh`, `tools/proto.sh`, sqlc), and commit the result.
- **No secrets** in the repository; see `deploy/.env.example`.
- **Comments and docs in English.** Write short, exact sentences.

## Checks

All checks run in pinned containers. The host needs only Docker, Bash and Python 3 with PyYAML.

```sh
ci/run.sh                 # every gate
ci/run.sh lint test       # selected gates
```

The `app` gate needs a Flutter SDK and an Android SDK on the host; set `FLUTTER_SDK` in `ci/local.env`. The `hil` gate needs the hardware. Skip them with an explicit gate list if you don't have them. GitHub Actions runs the gates that need no host toolchain.

Install the pre-commit hook with `git config core.hooksPath .githooks`.

## Hardware

Wiring sheets are in `hardware/`. 3D-printable enclosures are in `hardware/enclosures/`. Firmware builds with ESP-IDF through `tools/idf.sh`.
