# Bus adapter — wiring (ТЗ §6.14, bench version)

ESP32-C3 development board (USB-C power) + MCP2515 (SPI CAN controller,
**8 MHz crystal**) + **SN65HVD230** transceiver (3.3 V) — the parts of the
bench adapter (confirmed 2026-12-01). Everything runs at 3.3 V. Two ways to reach the bus with the same board:

- **A. MCP2515 (default on this board):** C3 —SPI→ MCP2515 —TXCAN/RXCAN→ transceiver → CAN H/L.
- **B. Built-in TWAI (no MCP2515):** C3 TWAI TX/RX → transceiver → CAN H/L.

The firmware selects the backend in its config (`can_bus: mcp2515 | twai`);
the pins below are its defaults.

## Pin map

| Signal | ESP32-C3 | MCP2515 (DIP-18) | Transceiver (SO-8 / DIP-8) |
|---|---|---|---|
| SPI SCK | GPIO4 | 13 SCK | — |
| SPI MISO | GPIO5 | 15 SO | — |
| SPI MOSI | GPIO6 | 14 SI | — |
| SPI CS | GPIO7 | 16 CS | — |
| Interrupt | GPIO10 | 12 INT (open drain, active low; 10 kΩ to 3V3 or the C3 pull-up) | — |
| CAN TX (A) | — | 1 TXCAN | 1 TXD (D) |
| CAN RX (A) | — | 2 RXCAN | 4 RXD (R) |
| CAN TX (B, TWAI) | GPIO0 | not fitted | 1 TXD (D) |
| CAN RX (B, TWAI) | GPIO1 | not fitted | 4 RXD (R) |
| Reset | 3V3 via 10 kΩ | 17 RESET | — |
| Clock | — | 8 OSC1, 7 OSC2: crystal (8 or 16 MHz) + 2 × 22 pF to GND | — |
| Power | 3V3 | 18 VDD + 100 nF to GND | 3 VCC + 100 nF (see the transceiver note) |
| Ground | GND | 9 VSS | 2 GND |
| Slope / standby | — | — | 8 Rs / S → GND (high speed, normal mode) |
| Bus | — | — | 7 CANH, 6 CANL → the stand; 5 Vref not connected |

The pins used (0, 1, 4–7, 10) are free on every ESP32-C3 board. Avoided:
GPIO2, GPIO8, GPIO9 (strapping; GPIO8 drives the on-board LED on most
boards), GPIO11–17 (SPI flash on modules), GPIO18/19 (USB), GPIO20/21
(UART0 console / USB-UART bridge).
Variant A and B share the transceiver: TXD/RXD go either to MCP2515 pins 1/2
or to C3 GPIO0/1 — never both (jumpers or the MCP2515 socket left empty).

## The transceiver decides the supply

- **SN65HVD230 / TCAN332 (3.3 V):** VCC = 3V3. Everything is 3.3 V. Recommended.
- **TJA1050 / MCP2551 (5 V):** VCC = 5V (the board's 5V pin, from USB). Its
  RXD drives 5 V: into MCP2515 RXCAN (MCP2515 at 3.3 V) or C3 GPIO1 it needs
  a divider (e.g. 1 kΩ series + 2 kΩ to GND). TXD accepts 3.3 V logic.

## Bus side

- CAN H / CAN L to the CANLOG stand, GND common with the stand.
- Termination: the bus needs 120 Ω at each end. The stand normally has both;
  give the adapter a 120 Ω across CANH-CANL on a jumper, fitted only when the
  adapter is an end of the bus (measure ≈ 60 Ω between H and L with power off).
- J1939 is 250 kbit/s (some 500 kbit/s); OBD-II on CAN 500 kbit/s. Set in config.
  With the 8 MHz crystal the MCP2515 does 125/250/500 kbit/s comfortably
  (1 Mbit/s is not used).
- The firmware starts in listen-only mode: it never acknowledges or sends
  frames until requests are enabled.

## Checks before power

1. 3V3 ↔ GND not shorted; MCP2515 pin 18 = 3V3, pin 9 = GND.
2. Crystal on pins 7/8 with both capacitors to GND; note its frequency (8 / 16 MHz) for the config.
3. Transceiver VCC matches its type (3.3 V or 5 V) and pin 8 is grounded.
4. CANH/CANL not swapped (CANH idles ≈ 2.5 V, both ≈ 2.5 V recessive).

## Diagram

[FleetPulse_bus_adapter_wiring.pdf](FleetPulse_bus_adapter_wiring.pdf) — sheet 1 variant A (MCP2515),
sheet 2 variant B (TWAI). Source: `hardware/schematics/bus_adapter.html`, printed by `tools/schematics.sh`.
