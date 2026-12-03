# FleetPulse enclosures for 3D printing (v3)

This folder has 3D-printable enclosures for the logger module and the OBD-II / J1939 bus adapter. The adapter comes in two mounting variants. The sources are parametric OpenSCAD (2021+). Ready-to-print STL files are attached to the [GitHub release](https://github.com/oleg-kukharenko/fleetpulse/releases) (`fleetpulse-enclosures-stl.zip`), or can be rebuilt from the sources.

![FleetPulse in-vehicle hardware](../../docs/description/img/hardware_annotated.jpg)

| File | Contents |
|---|---|
| `fp_logger_enclosure.scad` | Logger module: base, lid, DIP window cover |
| `fp_obd_adapter_enclosure.scad` | Bus adapter: variant A (plug underneath) and variant B (on a cable: module + plug housing) |
| `fp_common.scad` | Shared helpers: rounded boxes, fillets, bosses, cable glands |
| `fp_parts.scad` | Detailed models of the bought-in parts, used only for the renders. See the list below. |
| `logger_*.stl` (release) | Logger, 132 × 62 × 31 mm (132 × 88 with the mounting tabs) |
| `obd_direct_*.stl` (release) | Adapter A, 102 × 51 × 26 mm; the plug sticks out 18 mm below |
| `obd_cable_module_*.stl`, `obd_plug_shell_*.stl` (release) | Adapter B: module 85 × 50 × 26 mm + plug housing 32 × 51 × 27 mm |
| `previews/` | OpenSCAD sketch views |
| `renders/` | Blender Cycles scene (`scene.py`), label overlay (`annotate.py`) and logo (`logo.py`) for the renders in [docs/description/img](../../docs/description/img) |

`fp_parts.scad` models these parts:
- SMA bulkhead (5/16" nut, toothed washer, 1/4-36 thread, PTFE, pin);
- hinged LTE antenna;
- SMA cable;
- GX12-2 connector;
- PBS-110 button;
- 5 mm LED in a chrome holder;
- J1962 plug;
- USB-C.

Rebuild one part:

```sh
openscad -D 'part="direct_base"' -o base.stl fp_obd_adapter_enclosure.scad
```

The renders need the parts exported one by one from the `.scad` files. Put the STLs and `anchors_mm.json` into `$FP_RENDER_WORK`, which defaults to `build/render`. Then run:

```sh
blender -b -P renders/scene.py -- out.png 256 1920 1200
```

## Power and service port

- **Logger.** It takes the 12–36 V vehicle supply through a locking **GX12-2** connector on the right wall (⌀12.2 mm). A DC/DC converter inside (a 14 × 42 mm strip in front of the LTE board) makes 5 V.
- **Adapter.** It takes 12 V from pin 16 of the OBD-II connector. A mini buck converter makes 5 V for the DevKit.
- **USB-C** on both modules is for service only: flashing, debugging and bench power.

## 1. Logger module

- **Layout.** A 70 × 50 perfboard sits on the left on 5 mm standoffs. It carries the DevKit in sockets, the GPS, the ICM-20948 and a DIP-2 switch. The LTE module (~42 × 42 mm) sits on the right in a cradle, held down by pins on the lid.
- **Walls.** USB-C (service) is on the left. On the right are 2 × SMA with a flat (LTE, GPS) and the GX12 power connector.
- **Lid.** It has an LED in a chrome holder (⌀8), a PBS-110 button for PWR/CAL (⌀7.2) and a DIP window with a cover that sits flush with the lid.
- **Mounting.** There are 4 M4 tabs. The ICM-20948 is screwed through the perfboard to bosses on the floor. Fix the enclosure rigidly to the body through all the tabs, because the IMU measures the vehicle's accelerations through it.

The enclosure is sized for a compact A7670E Cat-1 board (BK-A7670E). The bench prototype uses a SIM7600E HAT instead (see [hardware/lte](../lte/WIRING.md)). The firmware drives both with the same AT/PPP commands.

## 2. Bus adapter

**Variant A (main): plug underneath.** The body lies flat along the panel, with the J1962 plug coming out of its floor.
- It sticks out about 44 mm from the connector face, against 113 mm in v2.
- The plug flange rests on the inside of the 2.4 mm floor, which takes the pull-out force.
- Two pins on the lid press the contact block down, which takes the insertion force.
- The lid has the plug outline engraved, so you can see where the plug is when fitting it.

**Variant B: on a cable.**
- A small plug housing holds the flange in a slot, and a tongue on the lid presses it in.
- The cable has 4 cores, ⌀5 mm (CAN-H, CAN-L, GND, +12 V). Cut it to length, typically 20–50 cm.
- Both ends have printed strain-relief cones, with a saddle inside for a cable tie.
- The module mounts with M4 tabs, or with VHB tape on its flat floor, wherever there is room.

Inside both variants:
- a 30 × 70 perfboard with the DevKit in sockets;
- the SN65HVD230 and the mini buck under the DevKit;
- USB-C at the back (service);
- a light pipe in the lid above the DevKit's RGB LED;
- finger grips along the sides.

## Assumptions: measure with calipers before printing

| Parameter | Default | Source |
|---|---|---|
| `devkit` | 69 × 25.4 mm | ESP32-S3-DevKitC-1 v1.1 (no mounting holes, sits in sockets) |
| `lte` | 42 × 42 mm | **estimated from a photo** of the BK-A7670E |
| `imu_holes` | [44,6], [62,6] from the perfboard corner | depends on the ICM-20948 breakout |
| `plug_wt/wb/h` | 38.5 / 32 / 16.5 mm | approximate J1962 profile |
| `flange_w/h/t`, `body_w/h/d` | 44 × 21 × 3; 36 × 15 × 10 | **depends on the plug vendor**: measure it |
| `pwr_d` | 12.2 mm | GX12 (M12 thread) |
| `cable_d` | 5.0 mm | variant B cable |

## Printing

- **Material.** Use PETG or ASA: a cabin reaches 70–80 °C in summer, and PLA warps.
- **Settings.** 0.4 mm nozzle, 0.2 mm layers, 3 perimeters, 25 % infill.
- **Orientation.** Print the bases floor down and the lids face down; the STLs are already flipped that way.
- **Supports.** The plug window in the floor of variant A prints without supports. The strain-relief cones of variant B need supports underneath, or print them rotated.
- **Screws:**
  - M3 × 8 for the logger lid;
  - M2.5 × 6 for the adapter lids;
  - M2.5 × 6 for the boards.
- **Heat-set inserts.** Set `lid_pilot = 4.0` and `pilot_d = 3.6`.
