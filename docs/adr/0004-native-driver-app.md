# ADR 0004 — The driver's gateway is a native Android app (Flutter), not a PWA

- Status: accepted (replaces the driver PWA of spec v1.2 §7)
- Date: 2026-12-01

## Context

The phone is the only uplink of the module (BLE, no GSM). The specification
planned a SvelteKit PWA using Web Bluetooth in Android Chrome. That bridge
works only while the tab is in the foreground and the screen is on: Chrome
drops the GATT link otherwise, so a driver's phone in a pocket stops
delivering data — the first "honest limitation" of the MVP. Web Bluetooth
also needs a user gesture and a device chooser for every connection, gives no
control over reconnection, and cannot run as a service.

## Decision

- The driver gateway is a **Flutter Android app** (`app/`): BLE central
  (`flutter_reactive_ble`, BSD-3), an Android **foreground service** with a partial wake
  lock for background operation, automatic reconnection to the paired module,
  an offline queue in **SQLite**, the uploader to `POST /api/v1/ingest`,
  driver selection and the developer panel (spec §7 functions, same contract).
- The **owner dashboard stays a web app** (SvelteKit, `dashboard/`): it needs a
  public URL; it no longer contains a `/driver` page.
- Protocol and settings reach the app the same way as every other consumer:
  Dart code generated from `proto/` (protoc-gen-dart in the proto toolchain)
  and from `config/gateway.yaml` + `config/protocol.yaml` (cfggen emitter).
- The app is built and tested by the local CI in the pinned `app` image with
  the Flutter and Android SDKs mounted from the host (ADR 0002). Releases are
  published to the API by `tools/app.sh publish`; the app updates itself.
- Android only; iOS (CoreBluetooth background modes) stays out of the MVP.
- BLE plugin: `flutter_reactive_ble`. `flutter_blue_plus` 2.x requires a paid
  licence for any for-profit use, which does not fit an Apache-2.0 project
  meant for commercial work.
- Clock (ADR 0003): `DeviceInfo.uptime_ms` is read on every connection; the
  app's `clock_offset_ms` is the midpoint of that read minus the uptime, and
  the first measurement of a boot is kept.

## Consequences

- The bridge keeps working with the screen off or the app in the background;
  the first honest limitation of spec §11 is replaced by "Android only".
- No secure-context constraint on the bridge: HTTPS is still required for the
  dashboard, not for BLE.
- One more toolchain (Flutter/Dart).
