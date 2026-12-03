# Security

FleetPulse is a prototype. It was built to show the whole chain from the vehicle bus to the dashboard, not to be deployed unchanged in production. This file lists what the code protects and what it does not.

## Reporting

Report a vulnerability privately through GitHub's "Report a vulnerability" (Security tab), not in a public issue. Expect an answer within a week.

## What is protected

- **Writes to the API.** Ingest, driver sign-in and photo upload need a gateway token. Acknowledging alerts needs the admin password (stored as a bcrypt hash) or a gateway token.
- **Input validation.** Request bodies have size limits. Batches are validated: the device id has a fixed character set, and event sequences must be consistent. Photos must be JPEG or PNG.
- **Secrets.** None are in the repository. They come from `deploy/.env` at run time, and the API refuses to start without a token.
- **Public demo.** The dashboard is behind a password, with two exceptions: the owner's network, and a guest cookie. Guests get the cookie through a token link after a browser proof-of-work check. Requests are rate-limited per IP, and indexing is disabled. See `deploy/README.md`.

## Known limitations

- **One shared gateway token.** The token is built into the driver app and into the module firmware. Anyone who extracts it from an APK or a flash dump can send telemetry and register drivers. A production system needs a credential per device, issued at pairing.
- **Driver sign-in has no verification.** The phone number is not confirmed, for example by SMS. Signing in with a known number takes over that driver's name and photo.
- **Read endpoints are public.** The vehicle list, alerts, insights, drivers (including phone numbers) and photos need no authentication. Put them behind authentication before storing real personal data.
- **BLE.** The module's BLE link and the bus adapter's set-up access point are not encrypted or authenticated.
- **The bus adapter can transmit on the CAN bus** (OBD-II requests; J1939 requests when enabled). On a bus with a different bit rate it can disturb other nodes, and it does not recover from bus-off. Use it on a bench or with care.
- **App signing.** Release builds are signed with a development key.
