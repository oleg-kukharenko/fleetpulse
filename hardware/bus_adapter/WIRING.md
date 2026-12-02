# Bus adapter — wiring (ТЗ §6.14)

The adapter reads the vehicle bus and gives the values to the module (the
ESP32-S3 block) over BLE.

- **Controller:** ESP32-S3-DevKitC-1 (N16R8) in a 2×22 socket. Header pins
  are numbered top to bottom, with the USB ports at the bottom.
- **CAN:** the S3's built-in controller (TWAI) with an SN65HVD230 transceiver
  module (3.3 V). The module header is `GND RX TX VCC`, with `CANH CANL` on
  the bus side. Its R3 = 120 Ω terminator is soldered on.

The pins are in `config/bus_adapter.yaml`.

## Pin map

| S3 socket | Signal | SN65HVD230 module |
|---|---|---|
| left 1 | 3V3 | VCC |
| left 22 (or right 1) | GND | GND |
| left 4 | GPIO4 — TWAI TX | TX (driver input D) |
| left 5 | GPIO5 — TWAI RX | RX (receiver output R) |

- Everything runs at 3.3 V. Do not connect 5V0 (left 21) to the module.
- GPIO4 and GPIO5 are safe choices. They are not strapping pins, not used by
  flash or the octal PSRAM (pins 35–37 on N16R8), and not used by USB
  (pins 19/20) or the console (pins 43/44).

## Bus side

| Connector | CAN-H | CAN-L | GND | Power for later (12–24 V) |
|---|---|---|---|---|
| Car or van, OBD-II (SAE J1962, 16 pins) | 6 | 14 | 4 / 5 | 16 |
| Truck, J1939 (Deutsch 9-pin) | C | D | A | — |
| CANLOG stand, bus B (generator) | H | L | GND | — |

- **Termination.** A bus needs 120 Ω at each end; with power off, H–L should
  measure about 60 Ω. The stand and vehicles already have both terminators.
  For permanent installation in a vehicle, desolder R3 from the module.
- **Bit rate.** OBD-II runs at 500 kbit/s with 11-bit IDs. J1939 runs at
  250 kbit/s, and some vehicles use 500 kbit/s. The bit rate follows the
  protocol selected in the app.
- **Power.** On the bench the board takes USB-C 5 V. In a vehicle it takes a
  DC/DC converter, 12–36 V in, 5 V out (planned).

## Checks before power

1. There is no short between 3V3 and GND.
2. The module VCC reads 3.3 V.
3. CANH and CANL are not swapped. With the bus idle, both sit at about 2.5 V.
   With traffic, H–L should be positive (+0.1 V or more on average).

## Bring-up

1. Flash: `tools/idf.sh --adapter -p /dev/ttyACMx flash`.
2. Read the console: `tools/console.sh /dev/ttyACMx 15`. It shows the
   protocol, frames per second, errors, decoded values, and requests with
   their answers.
3. Check over BLE from the laptop: `tools/adapterprobe.sh`.
4. Switch the protocol from the laptop:
   `tools/adapterprobe.sh -set-bus j1939|obd2`.

## History

On 2026-12-02 the first adapter (an ESP32-C3 CORE board with an MCP2515 or
SN65HVD230 module) was replaced by the ESP32-S3 above after the C3 board
failed. The MCP2515 path was dropped; the built-in TWAI controller is enough.
