# FleetPulse driver app

Android app (Flutter) that links the FleetPulse module in the vehicle with the server. It also gives the driver a view of their vehicle and the fleet.

- **Gateway.** Receives summaries and events from the module over BLE. Keeps them in an SQLite outbox and uploads them as protobuf batches. The module deletes a record only after the server acknowledges it. A foreground service keeps the link alive with the screen off.
- **Sign-in.** Phone number, full name and photo. The driver id goes into every batch.
- **Pages.**
  - Monitor: module status, trip, acceleration, vehicle bus data, warnings, events.
  - Map: the fleet.
  - Analytics: predictions and open alerts.
  - Service: self-update, module health check, server settings.

Protocol and settings code is generated from `proto/` and `config/` (`lib/gen/`); do not edit it by hand.

```sh
tools/app.sh run       # build, install on the phone that adb sees, start
tools/app.sh publish   # release APK to the server's update channel
ci/run.sh app          # analyze, format check, tests, build
```
