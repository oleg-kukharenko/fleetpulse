# LTE channel — ESP32-S3 ↔ SIM7600E HAT (ТЗ R16)

LTE is a working uplink of its own, not a fallback for tests: when the
driver's phone is off or absent, the module sends the same `TelemetryBatch`
straight to the VPS over LTE (same outbox and ACK, so nothing is lost or
duplicated when the phone comes and goes). With the phone in range, BLE →
app → VPS stays the primary path.

Modem: SIM7600E(-H) 4G HAT for Raspberry Pi (Waveshare-type, 40-pin header,
3.3 V logic). Wired with jumper leads to the HAT's 40-pin header.

## Pin map

| Signal | ESP32-S3 | HAT (RPi header) |
|---|---|---|
| UART2 TX → modem RX | GPIO11 | pin 8 (BCM14, "RPi TXD") |
| UART2 RX ← modem TX | GPIO12 | pin 10 (BCM15, "RPi RXD") |
| PWRKEY (HIGH pulse ≈ 1 s toggles power) | GPIO13 | pin 31 (BCM6, PWR) |
| Flight mode (optional) | GPIO14 | pin 7 (BCM4, FLIGHTMODE) |
| Ground | GND | pin 6 (and/or 9, 14…) |
| 5 V | — (not from the S3) | pins 2, 4 ← separate 5 V ≥ 3 A supply |

- UART 115200 8N1; AT commands, then PPPoS via `esp_modem`.
- S3 GPIO11–14 are free: not strapping, USB, flash/PSRAM, and not used by
  IMU/GPS/DIP/LED (used: 1, 4–10, 17, 18, 48). They go into
  `config/device.yaml` with the LTE firmware.
- Power: the modem draws up to 2 A peaks while transmitting — the HAT gets its
  own 5 V ≥ 3 A supply. GND of the S3, the HAT and the supply are common.
- HAT UART jumpers: to the RPi header (usually position B on Waveshare); a
  logic-level (VCCIO) jumper, if present, at 3.3 V.
- PWR (BCM6) and FLIGHT (BCM4) follow the Waveshare documentation — check the
  silkscreen / wiki of the actual HAT revision.
- Antennas: LTE MAIN required, AUX recommended, GNSS optional (the module has
  its own GPS). SIM PIN removed beforehand.

## Diagram

[FleetPulse_lte_sim7600_wiring.pdf](FleetPulse_lte_sim7600_wiring.pdf). Source:
`hardware/schematics/lte_sim7600.html`, printed by `tools/schematics.sh`.
