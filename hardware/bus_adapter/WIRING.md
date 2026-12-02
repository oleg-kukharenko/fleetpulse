# Bus adapter — wiring (ТЗ §6.14, bench version)

Controller: **ESP32-C3 CORE** board (32-pin, USB-C; board pins 01–32 as on its
"Pin Definition" picture). Two ready-made CAN modules, either reaches the bus:

- **A. MCP2515 module** (V2139 board, 8 MHz crystal; header J4
  `VCC GND CS SO SI SCK INT`, terminal H/L, J1 = 120 Ω jumper). Its TJA1050
  (5 V only) was **replaced with a pin-compatible 3.3 V transceiver**, so the
  whole module runs at 3.3 V and connects to the C3 directly.
- **B. SN65HVD230 module** (header `GND RX TX VCC`, pins CANH/CANL,
  R3 = 120 Ω soldered). 3.3 V transceiver for the C3's built-in TWAI.

The firmware selects the backend in its config (`can_bus: mcp2515 | twai`);
the pins below are its defaults. Everything is 3.3 V — never feed 5 V to a
module (SO would drive 5 V into the C3).

## Pin map

| Module | C3 | Board pin | Signal | Module pin |
|---|---|---|---|---|
| A | 3.3V | 26 | supply | VCC |
| A | GND | 25 | ground | GND |
| A | GPIO3 | 20 | SCK | SCK |
| A | GPIO10 | 21 | MISO | SO |
| A | GPIO6 | 22 | MOSI | SI |
| A | GPIO7 | 23 | CS | CS |
| A | GPIO5 | 27 | INT (active low) | INT |
| B | GPIO0 | 02 | TWAI TX | TX (transceiver D) |
| B | GPIO1 | 03 | TWAI RX | RX (transceiver R) |
| B | 3.3V | 13 | supply | VCC |
| B | GND | 14 | ground | GND |

As soldered on the adapter; the self-test of the bus adapter firmware passed
on 2026-12-02 (SPI, register read-back, INT, loopback). The pins live in
`config/bus_adapter.yaml`. The C3 routes SPI to any pin through the GPIO matrix;
the silkscreen SPI labels are only the board vendor's defaults. Kept off:
GPIO2 (strapping — INT there would block boot after a reset while the MCP2515
holds INT low), GPIO11 (VDD_SPI, flash supply unless an eFuse is burnt),
GPIO8, GPIO9 (strapping, BOOT), GPIO18/19 (USB), GPIO12/13 (QIO flash on some
boards), UART0 (pins 08/09, console). GPIO0/1 are XTAL_32K, free here.

Bring-up: `tools/idf.sh --adapter -p /dev/ttyACM0 flash`, then
`tools/console.sh /dev/ttyACM0 15 --reset` prints the self-test and the
listen-only bus monitor.

Both modules may sit in their sockets at once (no shared pins); the firmware
drives one and holds the other's TX recessive. Safer: fit one.

## Bus side

- H/L to the CANLOG stand, GND common with the stand.
- Termination: 120 Ω at each end of the bus; ≈ 60 Ω between H and L with power
  off. The stand already has both, so remove J1 on module A; R3 on module B is
  soldered (40 Ω total on the short stand usually works; desolder for a vehicle).
- J1939 250 kbit/s (some 500), OBD-II on CAN 500 kbit/s; the 8 MHz crystal is set
  in config.
- The firmware starts in listen-only mode.

## Checks before power

1. No short 3.3 V–GND or 5 V–GND.
2. Both modules' VCC = 3.3 V; module A's new transceiver pin 8 (Rs/S) to GND.
3. H/L not swapped (both ≈ 2.5 V recessive).

## Diagram

[FleetPulse_bus_adapter_wiring.pdf](FleetPulse_bus_adapter_wiring.pdf) — sheet 1 the board pinout with
both modules, sheet 2 the connection table. Source `hardware/schematics/bus_adapter.html`,
printed by `tools/schematics.sh`.
