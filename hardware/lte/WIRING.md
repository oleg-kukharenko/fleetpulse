# LTE channel — ESP32-S3 module ↔ SIM7600E HAT (ТЗ R16)

The LTE channel is optional. With it, the module still sends its data when
the driver's phone is gone:

1. Once a second, the module checks that the phone gateway is linked over BLE
   and is taking the summary stream.
2. If the phone has been gone longer than `lte.fallback_after_ms`, the module
   brings up PPP through the modem, takes the time from NTP, and sends its
   outbox to the server itself (`TelemetryBatch`, `gateway: lte`).
3. The server's `IngestAck` acknowledges the records, just as the phone's ACK
   does, so nothing is lost or sent twice.
4. When the phone comes back, PPP is closed and the data goes through the
   phone again.

Modem: SIM7600E-H 4G HAT for Raspberry Pi, wired with jumper leads to the
HAT's 40-pin header. Code: `firmware/esp32s3/components/fp_lte`. Settings:
`config/device.yaml`, sections `gpio.lte_*` and `lte`.

## Pin map

| Signal | ESP32-S3 | HAT (RPi header pin) |
|---|---|---|
| UART2 TX → modem RX | GPIO11 | 8 (BCM14) |
| UART2 RX ← modem TX | GPIO12 | 10 (BCM15) |
| Control line A (PWR or FLIGHT) | GPIO13 | 12 (BCM18) |
| Control line B (the other one) | GPIO14 | 18 (BCM24) |
| 5 V | 5V of the module | 2 / 4 |
| Ground | GND | 6 |

- The UART runs at 115200 8N1: AT commands in command mode, PPP in data mode
  (`esp_modem`).
- The HAT has 3.3 V logic, the same as a Raspberry Pi, so it connects to the
  S3 directly.
- The firmware works out which control line is PWRKEY. If the modem is off,
  it pulses line A, and line B if A does not wake the modem. Both lines idle
  low. The bench HAT powers up on its own when 5 V is applied.
- GPIO11–14 are free on the module. They are not used by the IMU, GPS, DIP
  switches, button or LED, and they are not strapping, USB or flash pins.

## Power

The modem's 2 A transmit peaks need a supply that can deliver 3 A.

- **Bench:** a USB-C charger (5 V, 60 W) powers the module. The HAT takes
  5 V from the module's 5V pin over short, thick wires (0.5 mm² or more).
  Put a 1000–2200 µF low-ESR capacitor at the HAT, between 5V and GND.
- **Vehicle:** a DC/DC converter, 12–36 V in, 5 V / 3 A out.
- While the module is being flashed from a laptop, do not connect the
  charger to it at the same time.

## Antennas and SIM

- The main LTE antenna is required; the diversity antenna is recommended.
- Use a nano-SIM with the PIN request turned off.
- Most operators accept any APN; set `lte.apn` if yours needs a specific one.

## Bench check (2026-12-02)

- Modem: SIM7600E-H.
- SIM: READY.
- Network: registered on LTE.
- Signal: −55 dBm.
