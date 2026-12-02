# Bus adapter — wiring (ТЗ §6.14, bench version)

Controller: **ESP32-C3 CORE** board (32-pin, USB-C; board pins 01–32 as on its
"Pin Definition" picture). Two ready-made CAN modules, either reaches the bus:

- **A. MCP2515 module** (V2139 board: MCP2515 + **TJA1050**, 8 MHz crystal;
  header J4 `VCC GND CS SO SI SCK INT`, terminal H/L, J1 = 120 Ω jumper).
  SPI controller + transceiver on one board — **5 V only** (TJA1050).
- **B. SN65HVD230 module** (header `GND RX TX VCC`, pins CANH/CANL,
  R3 = 120 Ω soldered). 3.3 V transceiver for the C3's built-in TWAI.

The firmware selects the backend in its config (`can_bus: mcp2515 | twai`);
the pins below are its defaults.

## Pin map

| Module | C3 | Board pin | Signal | To |
|---|---|---|---|---|
| A | 3.3V | 26 | supply | level shifter LV |
| A | 5V | 31 | supply | level shifter HV + module VCC |
| A | GND | 25, 32 | ground | level shifter GND, module GND |
| A | GPIO7 | 23 | CS | LV2 → HV2 → CS |
| A | GPIO6 | 22 | MOSI | LV1 → HV1 → SI |
| A | GPIO5 | 27 | MISO | LV3 ← HV3 ← SO |
| A | GPIO4 | 28 | SCK | LV4 → HV4 → SCK |
| A | GPIO10 | 21 | INT | INT → 10 kΩ → GPIO10, 20 kΩ to GND |
| B | GPIO0 | 02 | TWAI TX | → module TX (transceiver D) |
| B | GPIO1 | 03 | TWAI RX | ← module RX (transceiver R) |
| B | 3.3V | 13 | supply | module VCC |
| B | GND | 14 | ground | module GND |

Why the level shifter: the module runs at 5 V (TJA1050 does not work at 3.3 V).
At 5 V the MCP2515 inputs need ≈ 4 V (0.8 VDD) and SO drives 5 V, while C3 pins
are 3.3 V and not 5 V tolerant. A 4-channel BSS138 shifter (LV = 3.3 V,
HV = 5 V) takes CS/MOSI/MISO/SCK; INT (push-pull) goes through a 10 k/20 k
divider. SPI clock ≤ 1–2 MHz through BSS138 — plenty for 250/500 kbit/s CAN.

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
2. Module A VCC = 5 V; module B VCC = 3.3 V; shifter LV = 3.3 V, HV = 5 V.
3. H/L not swapped (both ≈ 2.5 V recessive).

## Diagram

[FleetPulse_bus_adapter_wiring.pdf](FleetPulse_bus_adapter_wiring.pdf) — sheet 1 the board pinout with
both modules, sheet 2 the connection table. Source `hardware/schematics/bus_adapter.html`,
printed by `tools/schematics.sh`.
