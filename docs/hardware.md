# Hardware

The in-vehicle kit has two devices: the **logger module**, fixed to the body,
and the **bus adapter**, plugged into the diagnostic connector. Both are built
from off-the-shelf development boards and breakout modules; there is no custom
printed circuit board.

Status: both devices run on a bench, powered from USB-C. The bus adapter was
tested on a CAN test stand with a J1939 truck emulator. The vehicle power
supply and the 3D-printed enclosures are designed but have not been built and
fitted in a vehicle. See [testing.md](testing.md), section 9.

## 1. Logger module

| Part | Details |
|---|---|
| Controller | ESP32-S3-DevKitC-1 **N16R8** (16 MB flash, 8 MB octal PSRAM). PSRAM holds the outbox rings (1 000 events, 7 200 summaries) |
| IMU | ICM-20948 breakout on I²C (400 kHz), 100 Hz, ±8 g, ±500 °/s; address 0x69 or 0x68 is probed |
| GPS | u-blox module on UART1 with automatic baud-rate detection (9 600 or 38 400 baud). NMEA parsing is tested with recordings from NEO-6M, NEO-M8N and NEO-M10 |
| DIP switches | DIP-1: ignition input (on the bench, in place of a real ignition line). DIP-2: demo mode (synthetic GPS route) |
| Button | PWR/CAL: hold 2–7 s to calibrate level; hold 8 s or more to reset calibration |
| Status LED | The DevKit's on-board RGB LED (WS2812): blue advertising/connected, green breathing in a trip, red flash on an event, yellow uncalibrated |
| LTE modem (optional) | **Series design: SIMCom A7670E** (LTE Cat-1 board). **Bench: SIM7600E-H 4G HAT.** UART2 at 115 200 baud, AT commands and PPP through `esp_modem`; the firmware drives both with the same commands |
| Power in a vehicle | 12–36 V → 5 V DC/DC converter (5 V / 3 A because of the modem's transmit peaks), through a locking GX12-2 connector. Designed, not built |
| Service | USB-C for flashing, the console and bench power only |

**Pin map** (from `config/device.yaml`; the wiring sheet is
`hardware/FleetPulse_wiring_v1.2.pdf`):

| Function | GPIO |
|---|---|
| I²C SDA / SCL (IMU) | 8 / 9 |
| IMU interrupt (optional) | 10 |
| GPS UART TX → GPS RX / GPS TX → RX | 17 / 18 |
| GPS PPS (optional) | 7 |
| DIP-1 ignition / DIP-2 demo | 4 / 5 (to GND, internal pull-ups) |
| Calibration button | 6 (to GND) |
| Battery ADC (not fitted on the bench) | 1 |
| Status LED | 48 (DevKit rev 1.0) or 38 (rev 1.1): check the board |
| LTE UART TX / RX | 11 / 12 |
| LTE control lines (PWRKEY / flight mode) | 13 / 14 |

LTE wiring, power and antennas: `hardware/lte/WIRING.md` and
`hardware/lte/FleetPulse_lte_sim7600_wiring.pdf`.

## 2. Bus adapter

| Part | Details |
|---|---|
| Controller | ESP32-S3-DevKitC-1 (N16R8) in a 2×22 socket; the built-in CAN controller (TWAI) |
| CAN transceiver | SN65HVD230 module, 3.3 V. Its on-board 120 Ω terminator should be removed for a permanent installation in a vehicle, which already has both terminators |
| Connector | J1962 (OBD-II) plug: CAN-H pin 6, CAN-L pin 14, ground pins 4/5, +12 V pin 16. A truck's 9-pin Deutsch J1939 connector uses C (CAN-H), D (CAN-L), A (ground) |
| Power in a vehicle | 12 V from OBD-II pin 16 through a mini buck converter to 5 V. Designed, not built; on the bench the board takes USB-C |
| Radio | BLE to the logger module (plus one service connection); Wi-Fi for its own web page on the depot network or on a set-up access point `FP-Bus-XXXX` |
| Service | USB-C for flashing, the console and bench power only |

**Pin map**: TWAI TX on GPIO4 → transceiver TX (driver input D); TWAI RX on
GPIO5 ← transceiver RX (receiver output R); 3V3 and GND. Do not connect 5 V
to the transceiver module. Details and pre-power checks:
`hardware/bus_adapter/WIRING.md` and
`hardware/bus_adapter/FleetPulse_bus_adapter_wiring.pdf`.

**Enclosure variants**:

- **A, plug underneath** (main): the body lies flat along the panel with the
  J1962 plug coming out of its floor; it sticks out about 44 mm from the
  connector face.
- **B, on a short cable**: a small plug housing and a separate module body,
  joined by a 4-core cable (CAN-H, CAN-L, GND, +12 V), typically 20–50 cm,
  for connectors where there is no room for variant A.

The bus adapter can transmit on the bus: OBD-II requests always, and J1939
requests when `requests.enabled` is true. On a bus with a different bit rate
it can disturb other nodes, and it does not recover from bus-off. Read
`SECURITY.md` before connecting it to anything but a bench.

## 3. Signals decoded

Signal definitions follow SAE J1939-71 (parameters), J1939-73 (diagnostics),
J1939-21 (transport protocol) and SAE J1979 / ISO 15765-4 for OBD-II. Only
identifiers, scaling and byte positions needed by the code are used; the text
of the standards is not reproduced here.

### 3.1 OBD-II (default; cars and vans)

500 kbit/s, 11-bit identifiers. Functional requests to 0x7DF, answers from the
engine ECU on 0x7E8 (physical address 0x7E0 for ISO-TP flow control). The
whole PID list is polled once a second (configurable 0.5–2 Hz), one request
at a time, with a 150 ms response timeout.

| Mode / PID | Value |
|---|---|
| 01 / 0x0C | Engine speed |
| 01 / 0x0D | Vehicle speed |
| 01 / 0x05 | Coolant temperature |
| 01 / 0x5E | Engine fuel rate |
| 01 / 0x2F | Fuel tank level |
| 01 / 0xA6 | Odometer |
| 01 / 0x01 | Monitor status: MIL and number of stored fault codes |
| 09 / 0x02 | VIN over ISO-TP, every 60 s |

A vehicle answers only the PIDs it supports; unsupported values stay empty.

### 3.2 J1939 (trucks)

250 kbit/s, 29-bit identifiers (some vehicles use 500 kbit/s; set
`j1939.bitrate_bps`).

**Broadcast parameter groups decoded:**

| PGN | Acronym | Value |
|---|---|---|
| 61444 | EEC1 | Engine speed |
| 65265 | CCVS | Wheel-based vehicle speed |
| 65262 | ET1 | Engine coolant temperature |
| 65266 | LFE | Fuel rate |
| 65257 | LFC | Total fuel used |
| 65217 | VDHR | High-resolution total vehicle distance (preferred when present) |
| 65248 | VD | Total vehicle distance |
| 65253 | HOURS | Total engine hours (also requested, below) |
| 65226 | DM1 | Active fault codes (SPN, FMI, occurrence count) and lamp status; single frame or BAM |
| 60416 / 60160 | TP.CM / TP.DT | Transport protocol (BAM for DM1; RTS/CTS for requested answers) |

**Requests** (PGN 59904, source address 0xF9, destination 0x00 — the engine
ECU), each PGN at most once a minute; the first request goes out 3 s after
start, once the bus has been seen. Only these
PGNs are requested (`requests.pgns` in `config/bus_adapter.yaml`):

| PGN | Acronym | Value |
|---|---|---|
| 65253 | HOURS | Total engine hours |
| 65260 | VI | VIN (multi-packet: BAM or RTS/CTS) |
| 65259 | CI | Component identification |
| 65242 | SOFT | Software identification |
| 65227 | DM2 | Previously active fault codes |

Component ID, software ID and DM2 are shown on the adapter's console and web
page; they are not part of `VehicleData` and do not reach the server.

Fuel level (J1939 PGN 65276) is not decoded.

## 4. Enclosures

3D-printable, parametric OpenSCAD with ready STL files:
`hardware/enclosures/` ([README](../hardware/enclosures/README.md)).

| Enclosure | Outer size |
|---|---|
| Logger | 132 × 62 × 31 mm (132 × 88 mm with the four M4 mounting tabs) |
| Bus adapter, variant A | 102 × 51 × 26 mm; the plug sticks out 18 mm below |
| Bus adapter, variant B | Module 85 × 50 × 26 mm + plug housing 32 × 51 × 27 mm |

- The logger enclosure is sized for the compact A7670E board, not for the
  SIM7600E-H HAT used on the bench.
- Several dimensions (the A7670E board, the IMU breakout holes, the J1962
  plug flange) are estimates; the README lists them. Measure your parts before
  printing.
- Print in PETG or ASA; a cabin reaches 70–80 °C in summer and PLA warps.
- The logger must be fixed rigidly to the body through all four tabs: the IMU
  measures the vehicle's accelerations through the enclosure.
- The images in `docs/description/img/` are renders of the models, not
  photographs.

None of the enclosures has been printed and fitted in a vehicle.

## 5. Bill of materials

Approximate retail prices in US dollars, 2026, for single units from common
online electronics suppliers. They are estimates for orientation, not quotes;
prices vary by supplier, quantity and region. A data SIM and its plan are not
included.

| Device | Part | Qty | Approx. unit price |
|---|---|---|---|
| Logger | ESP32-S3-DevKitC-1 N16R8 | 1 | $7 |
| Logger | ICM-20948 breakout | 1 | $5 |
| Logger | u-blox GPS module with patch antenna (NEO-M8N / NEO-M10 class) | 1 | $6 |
| Logger | SIMCom A7670E LTE Cat-1 board | 1 | $12 |
| Logger | LTE antenna | 1 | $2 |
| Logger | DC/DC converter 12–36 V → 5 V / 3 A | 1 | $2 |
| Logger | Perfboard, headers, DIP switch, button, GX12-2 connector, SMA bulkheads, wire | 1 set | $3 |
| Adapter | ESP32-S3-DevKitC-1 | 1 | $7 |
| Adapter | SN65HVD230 CAN transceiver module | 1 | $2 |
| Adapter | J1962 (OBD-II) male plug | 1 | $2 |
| Adapter | Mini buck converter 12 V → 5 V, perfboard | 1 set | $1 |
| Both | PETG or ASA filament for the enclosures | — | $1 |
| | **Total per vehicle** | | **about $50** |

Without the LTE modem and its antenna the kit costs about $14 less, but the
module then depends entirely on the driver's phone.

Bench-only items not in the table: the SIM7600E-H HAT used for LTE tests, a
5 V / 60 W USB-C supply, and a CAN test stand or J1939 emulator.

## 6. Where the documents are

| Document | Contents |
|---|---|
| `hardware/FleetPulse_wiring_v1.2.pdf` | Logger module wiring |
| `hardware/bus_adapter/WIRING.md`, `FleetPulse_bus_adapter_wiring.pdf` | Bus adapter wiring, bus-side pinouts, termination, checks before power, bring-up |
| `hardware/lte/WIRING.md`, `FleetPulse_lte_sim7600_wiring.pdf` | LTE modem wiring, power, antennas, SIM |
| `hardware/schematics/*.html` | HTML sources of the wiring PDFs (`tools/schematics.sh`) |
| `hardware/enclosures/README.md` | Enclosures, assumptions, printing |
| `config/device.yaml`, `config/bus_adapter.yaml` | Pins, bit rates, PIDs, PGNs and every other hardware setting |
