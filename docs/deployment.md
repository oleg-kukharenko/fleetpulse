# Deployment guide

This guide installs the whole system: the server stack, the dashboard behind nginx, the driver app, and the firmware of the logger module and the bus adapter. It ends with a verification checklist and maintenance notes.

Sections 1–6 are enough for a demo without hardware: the simulated fleet feeds the dashboard. Sections 7–9 add a real vehicle.

## Contents

1. [Components](#1-components)
2. [Requirements](#2-requirements)
3. [Secrets](#3-secrets)
4. [Server stack](#4-server-stack)
5. [Dashboard and nginx](#5-dashboard-and-nginx)
6. [Fleet data](#6-fleet-data)
7. [Driver app](#7-driver-app)
8. [Logger module](#8-logger-module)
9. [Bus adapter](#9-bus-adapter)
10. [Verification](#10-verification)
11. [Maintenance](#11-maintenance)
12. [Troubleshooting](#12-troubleshooting)

## 1. Components

| Component | Runs on | Source |
|---|---|---|
| TimescaleDB 2 (PostgreSQL 16) | server, Docker | `deploy/docker-compose.yml` (`db`) |
| API: ingest, fleet, alerts, insights, drivers, app releases | server, Docker | `backend/cmd/api` (`api`) |
| Simulated fleet (optional) | server, Docker | `backend/cmd/simulator` (`simulator`, profile `demo`) |
| Human check for guests (optional) | server, Docker | Anubis (`guard`, profile `guard`) |
| Dashboard | static files behind nginx | `dashboard/` |
| Driver app | Android phone | `app/` |
| Logger module | ESP32-S3 in the vehicle | `firmware/esp32s3/` |
| Bus adapter | ESP32-S3 on the OBD-II / J1939 port | `firmware/bus_adapter/` |

Data path: bus adapter → BLE → logger module → BLE → driver's phone → HTTPS → API. Without the phone, the module uploads over its LTE modem.

## 2. Requirements

**Server.**
- **System:** Linux x86-64; 2 vCPU, 2 GB RAM and 10 GB disk are enough for a fleet of about 20 vehicles.
- **Software:** Docker Engine with the Compose plugin, nginx, certbot.
- **Domain:** a domain name pointing at the server. HTTPS is required: the app and the module upload only over TLS.

**Workstation** (builds and tools):
- Docker, Git, Bash, Python 3 with PyYAML. All build tools run in containers pinned in `ci/ci.yaml`.
- **Driver app only:**
  - Flutter SDK 3.50.1 and the Android SDK on the host. Set `FLUTTER_SDK` in `ci/local.env` if the SDK is not in `~/flutter`; the Android SDK is expected in `~/android-sdk`.
  - The signing key `~/.android/debug.keystore`; Android Studio or `keytool` creates it.
  - `adb` from the SDK.
- **Firmware only:** USB access to the boards (`/dev/ttyACM*`; add the user to the `dialout` group).

**Hardware** (sections 8–9): see the wiring sheets in `hardware/` and the enclosures in `hardware/enclosures/`.
- Logger module: ESP32-S3-DevKitC-1 N16R8, ICM-20948, u-blox GPS; optionally a SIM7600E or A7670E LTE modem with a data SIM.
- Bus adapter: ESP32-S3-DevKitC-1, SN65HVD230 CAN transceiver, J1962 plug.

## 3. Secrets

Secrets live only in `deploy/.env` on the server; the file is never committed. Create it from the example:

```sh
cp deploy/.env.example deploy/.env
chmod 600 deploy/.env
```

| Variable | Value |
|---|---|
| `FLEETPULSE_ENV` | `dev`: normal pace, debug log, devices register on first upload. `demo`: short trips and frequent events, for videos. |
| `POSTGRES_PASSWORD` | random, e.g. `openssl rand -base64 24` |
| `INGEST_TOKENS` | comma-separated gateway tokens: one for the driver app and the module, one for the simulator. Generate each with `openssl rand -hex 24`. |
| `SIMULATOR_INGEST_TOKEN` | the simulator's token from `INGEST_TOKENS` |
| `ADMIN_PASSWORD_HASH` | bcrypt hash of the admin password: `printf %s "$PASSWORD" \| go run ./tools/hashpw` (or run it in the `go` image: `source ci/lib.sh; in_container go sh -c 'printf %s "$0" \| go run ./tools/hashpw' "$PASSWORD"`) |
| `PUBLIC_BASE_URL` | `https://<domain>` |
| `API_PORT`, `API_BIND` | the API port on the server; keep `127.0.0.1` so that only nginx reaches it |
| `*_MEM_LIMIT` | memory limits of the containers |

The admin password is needed to acknowledge alerts on the dashboard. The gateway token goes into the driver app and the module firmware at build time (sections 7–8).

## 4. Server stack

Copy the repository to the server (`git clone`, or `git archive HEAD | ssh <server> 'tar -x -C ~/fleetpulse'`), create `deploy/.env` (section 3), then start the stack from the repository root:

```sh
tools/stack.sh up -d --build                          # db + api
tools/stack.sh --profile demo up -d                   # + the simulated fleet (optional)
tools/stack.sh --profile demo --profile guard up -d   # + the guest human check (public demo)
tools/stack.sh ps
curl -s http://127.0.0.1:${API_PORT:-8080}/health     # {"status":"ok",...}
```

`tools/stack.sh` passes the image versions pinned in `ci/ci.yaml` to Docker Compose.

At start, the API does the following:
- applies the database migrations (`migrate_on_start`);
- loads the fleet registry `data/vehicles/fleet.yaml`;
- loads the drivers `data/drivers/drivers.yaml` and copies their avatars into its photo volume.

Data is kept in the Docker volumes `db`, `app_releases` and `driver_photos`.

## 5. Dashboard and nginx

**Build the dashboard** on the workstation and copy it to the web root:

```sh
tools/dashboard.sh build                               # -> dashboard/build/
rsync -a --delete dashboard/build/ <server>:/var/www/fleetpulse/
```

**TLS certificate:**

```sh
sudo certbot certonly --webroot -w /var/www/certbot -d <domain>
```

**Dashboard password** (guests use the token link instead, see below):

```sh
sudo htpasswd -c /etc/nginx/.htpasswd-fleetpulse <user>
```

**nginx.** Start from [deploy/nginx/fleetpulse.conf.example](../deploy/nginx/fleetpulse.conf.example) and replace the placeholders:
- `<DOMAIN>`;
- `<API_PORT>`;
- `<HOME_IP>`: a network that may open the dashboard without a password; remove the `geo` line if there is none;
- `<GUEST_TOKEN>`: `head -c 18 /dev/urandom | base64 | tr '+/' '-_'`.

Put the `map`, `geo` and `limit_req_zone` lines in the `http` context (e.g. `/etc/nginx/conf.d/fleetpulse.conf`, mode 600, because it holds the token). Put the `server` blocks in the site file. Then check and reload:

```sh
sudo nginx -t && sudo systemctl reload nginx
```

**What the configuration does:**
- The dashboard asks for the password. There are two exceptions: requests from `<HOME_IP>`, and requests with the guest cookie.
- Guests open `https://<domain>/guest?t=<GUEST_TOKEN>`. Anubis (the `guard` service) first runs a proof-of-work check in the browser, which stops scripts and crawlers. nginx then checks the token and sets the cookie for 30 days. To revoke all guest access, change the token.
- The API is proxied with per-IP rate limits. Reads are open. Writes need the gateway token or the admin password.
- `robots.txt` disallows all, and responses carry `X-Robots-Tag: noindex`.

## 6. Fleet data

Edit the demo data before the first start, or restart the API after a change:

- **`data/vehicles/fleet.yaml`** maps each module's `device_id` to its vehicle: make, model, registration plate and VIN.
  - A real module's id is `fp-<mac>`; it is shown on the module's console and in the app (Service → Module).
  - A VIN read from the vehicle bus is used only when the registry has none.
- **`data/drivers/drivers.yaml`** holds the company's drivers: name, phone (the sign-in key), licence year, hire date, mileage and incidents before FleetPulse, photo.
  - Simulated drivers have a behaviour profile.
  - Real drivers sign in from the app with their phone number.
- **`data/drivers/avatars.yaml`** describes the illustrated avatars of the drivers. Regenerate them with `python3 tools/avatars/avatars.py data/drivers/avatars.yaml data/drivers/photos`. A photo uploaded from the app replaces the avatar.

Scoring, alert rules and predictions are configured in `config/backend.yaml`. The simulated fleet is configured in `config/simulator.yaml`.

## 7. Driver app

**Build** the release APK with the server and the gateway token as defaults:

```sh
export APP_API_URL=https://<domain>
export APP_INGEST_TOKEN=<the app's token from INGEST_TOKENS>
tools/app.sh build          # -> app/build/app/outputs/flutter-apk/app-release.apk
```

**Publish** it to the server's update channel. Installed apps then offer the update on the Service page, and the dashboard shows a "⬇ App" download link:

```sh
APP_PUBLISH_SSH=<ssh host of the server> tools/app.sh publish
```

**Install** it on a phone, either:
- by `adb install -r` (`tools/app.sh install` does it for the phone `adb` sees); or
- by downloading the APK from the dashboard and allowing installation from that source.

Every build is signed with the same key, so a new build installs over the previous one and keeps its data.

**First start:**
1. Grant Bluetooth, location and notification permissions.
2. Sign in with the phone number, full name and an optional photo.
3. Tap **Find module** and choose the module (`FleetPulse-XXXX`).
4. Keep the app running. It works with the screen off, through a foreground service.

The server address and the token can be changed later in Service → Server.

## 8. Logger module

1. **Wire** the board as in `hardware/FleetPulse_wiring_v1.2.pdf`. The LTE modem is optional; its wiring is in `hardware/lte/`.
2. **Set the LTE uplink** in `config/device.yaml` under `lte:`:
   - `api_base_url: https://<domain>`;
   - `apn` of the SIM operator;
   - `enabled: false` without a modem.

   Then regenerate the config: `tools/generate.sh`.
3. **Build and flash** with the gateway token, which the LTE uplink needs:

   ```sh
   FP_INGEST_TOKEN=<the app's token> tools/idf.sh -p /dev/ttyACM0 flash
   tools/console.sh /dev/ttyACM0 20          # the console: device id, IMU, GPS, BLE
   ```

4. **DIP switches:**
   - DIP-1 is the ignition input (ON = ignition on, on the bench);
   - DIP-2 turns on demo mode: a simulated GPS route in London, for bench demonstrations.
5. **Mounting.** Fix the module rigidly to the body, through all four tabs of the enclosure. After mounting, calibrate:
   - hold the PWR/CAL button for 2–7 s with the vehicle standing level;
   - the module then learns the forward axis from the first confident acceleration.

   Until it is calibrated, only impacts are detected.

## 9. Bus adapter

1. **Wire** it as in `hardware/bus_adapter/WIRING.md`: CAN-H and CAN-L to J1962 pins 6 and 14, 12 V from pin 16 through a DC/DC converter to 5 V.
2. **Flash:**

   ```sh
   tools/idf.sh --adapter -p /dev/ttyACM0 flash
   ```

3. **Set up Wi-Fi (optional).** On first start the adapter opens the access point `FP-Bus-XXXX`; its page sets the depot Wi-Fi. After that the page is at `http://fp-bus-xxxx.local`. The page shows the bus, the frame rate, the decoded values and the last frames.
4. **Choose the bus.** The module finds the adapter over BLE by itself. Choose the bus in the app (Monitor → CAN → OBD-II or J1939):
   - OBD-II, 500 kbit/s: cars and vans;
   - J1939, 250 kbit/s: trucks.

   On the bench, test the adapter on a CAN generator first. On a bus with a different bit rate, a transmitting node can disturb other nodes (see `SECURITY.md`).

## 10. Verification

| Check | Expected |
|---|---|
| `curl https://<domain>/health` | `{"status":"ok"}` |
| Dashboard → Fleet | the vehicles of the registry with plates; simulated vans moving (profile `demo`) |
| A browser without the cookie or `<HOME_IP>` | a password prompt |
| `https://<domain>/guest?t=<token>` in a browser | a short check, then the dashboard |
| `curl "https://<domain>/guest?t=<token>"` | the "not a bot" page, no cookie |
| App → Monitor with the module connected | live summaries, the acceleration chart, "online" |
| Dashboard → the real vehicle | its chart, bus data (with the adapter), the driver, the phone-link badge |
| Phone switched off for more than 60 s (module with LTE) | the badge turns to "LTE", data keeps arriving |
| App → Service → Check | "Up to date" with the published build |

## 11. Maintenance

**Update the server:**
1. Copy the new revision to the server.
2. Run `tools/stack.sh --profile demo --profile guard up -d --build`. Migrations run at start.
3. Rebuild the dashboard and copy it as in section 5.
4. Publish a new app build with `tools/app.sh publish`.

**Logs:** `tools/stack.sh logs -f api`, `tools/stack.sh logs -f simulator`.

**Back up** the database:

```sh
docker exec fleetpulse-db-1 pg_dump -U fleetpulse -Fc fleetpulse > fleetpulse-$(date +%F).dump
```

Restore with `pg_restore -c -d fleetpulse` inside the same container. Driver photos are in the volume `fleetpulse_driver_photos`.

**Retention.** Summaries and events are kept for 90 days (`retain_days` in `config/backend.yaml`), compressed after 7 days (`compress_after_days`).

**Rotate a token:**
1. Add the new token to `INGEST_TOKENS` and restart the API.
2. Publish an app build with the new default, or set it in Service → Server on each phone.
3. Reflash the modules.
4. Remove the old token.

**Revoke guest access:** change `<GUEST_TOKEN>` in the nginx configuration and reload nginx.

## 12. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| The API exits at start: "ingest_tokens resolves to no token" | `INGEST_TOKENS` is empty in `deploy/.env`. |
| The app shows "unreachable" | Wrong server URL, no network, or a TLS problem. Open `https://<domain>/health` on the phone. |
| Uploads fail with 401 | The app or the module has a token that is not in `INGEST_TOKENS`. |
| Uploads fail with 404 "unknown device" | `ingest.auto_register` is false and the device is not in the registry. |
| `adb install` reports a signature mismatch | The installed app was signed with another key. Uninstall it once; the app data is lost. |
| The module does not appear in the app | Bluetooth or location permission is missing, or another phone is connected to the module. |
| The LTE uplink never connects ("data mode refused") | No SIM, no data plan, or a wrong APN. |
| Every alert re-appears after Ack | The server runs an old build. Update it (section 11). |
| HTTP 429 | The per-IP rate limit of nginx; check for a client polling too often. |
