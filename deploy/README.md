# Deployment files

- `docker-compose.yml`: the server stack (db, api; `demo` profile: simulator; `guard` profile: the guest human check). Run it through `tools/stack.sh`, which passes the image pins of `ci/ci.yaml`.
- `.env.example`: the settings and secrets of `deploy/.env` (never committed).
- `nginx/fleetpulse.conf.example`: nginx for a public demo: TLS, password, guest token link behind a human check, rate limits, no indexing.
- `anubis/policy.yaml`: the human-check policy.

Step-by-step instructions: [docs/deployment.md](../docs/deployment.md).
