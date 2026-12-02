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
| A | GPIO7 | 23 | CS | CS |
| A | GPIO6 | 22 | MOSI | SI |
| A | GPIO5 | 27 | MISO | SO |
| A | GPIO4 | 28 | SCK | SCK |
| A | GPIO10 | 21 | INT (active low) | INT |
| B | GPIO0 | 02 | TWAI TX | TX (transceiver D) |
| B | GPIO1 | 03 | TWAI RX | RX (transceiver R) |
| B | 3.3V | 13 | supply | VCC |
| B | GND | 14 | ground | GND |

SPI is on GPIO 4/5/6/7 rather than the silkscreen's 2/3/10/7: GPIO2 is a
strapping pin and GPIO10 is INT; the C3 routes SPI to any pin. Avoided:
GPIO2, GPIO8, GPIO9 (strapping, BOOT), GPIO18/19 (USB), GPIO12/13 (QIO flash on
some boards), UART0 (pins 08/09, console). GPIO0/1 are XTAL_32K, free here.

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
