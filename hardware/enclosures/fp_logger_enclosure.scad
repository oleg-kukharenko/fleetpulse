// =====================================================================
// FleetPulse — Logger module enclosure v2 (base + lid + DIP cover)
// Parametric OpenSCAD source.  Units: mm.  Tested with OpenSCAD 2021.01.
//
// v2: filleted outer edges (R4 vertical corners, R1.6 bottom, R1.2 lid top),
//     chamfered openings, D-flat SMA holes, filleted bosses and mounting tabs,
//     render parts for the photo-realistic scene.
//
// Contents (see README.md for all assumptions):
//   * Carrier perfboard 70 x 50 (FR4 1.6) on 4 standoffs, holding
//       - ESP32-S3-DevKitC-1 N16R8 (69 x 25.4) in 2x22 female headers
//       - ICM-20948 breakout, THROUGH-BOLTED to 2 floor bosses (rigid)
//       - u-blox GPS module (u.FL -> SMA pigtail), DIP-2, wiring
//   * BK-A7670E LTE board (~42 x 42) in a corner cradle + lid hold-down pins
//   * Mini DC/DC 12-36 V -> 5 V (MP1584 / mini-360) in the front strip
//   * 2x SMA bulkhead (LTE, GPS) on the right wall
//   * USB-C slot for the DevKit on the left wall
//   * Lid: status LED, momentary button (power / calibration), DIP window
//
//   openscad -D 'part="base"' -o base.stl fp_logger_enclosure.scad
//   part = "base" | "lid" | "dip_cover" | "assembly" | "assembly_closed"
//        | "print_plate" | "r_<name>" (render parts, see bottom)
// =====================================================================
include <fp_common.scad>
include <fp_parts.scad>

part = "assembly";

/* [Shell] */
wall      = 2.2;
floor_t   = 2.0;
lid_t     = 2.4;
corner_r  = 4.0;    // vertical corner radius
fillet_b  = 1.6;    // bottom edge fillet
fillet_t  = 1.2;    // lid top edge fillet
cl        = 1.0;    // clearance board edge -> wall
fit       = 0.25;   // lid lip fit gap per side
lip_h     = 3.0;

/* [Carrier perfboard] */
car       = [70, 50];
car_t     = 1.6;
car_hole_inset = 2.0;
standoff_h = 5.0;
boss_d     = 6.0;
pilot_d    = 2.2;            // M2.5 self-tapping (3.6 for M2.5 heat-set insert)

/* [DevKit on female headers] */
devkit     = [69.0, 25.4];
fheader_h  = 8.5;
mheader_h  = 2.5;
module_top = 3.3;
usb_slot   = [24, 8.5];

/* [IMU through-bolt] */
imu_holes  = [[44, 6], [62, 6]];   // relative to carrier lower-left corner

/* [LTE board] */
lte        = [42, 42];
lte_t      = 1.6;
lte_floor  = 4.0;
lte_pins   = true;
gap        = 10;

/* [Openings] */
sma_d      = 6.6;            // 1/4-36 UNS thread
sma_flat   = 5.9;            // D-flat across (anti-rotation); = sma_d to disable
sma_pitch  = 20;
sma_z      = 18;
pwr_d      = 12.2;           // 12-36 V input: GX12-2 locking panel socket (M12)
pwr_pos    = [9, 10];        // [y, z] on the right wall, interior coords
led_d      = 8.0;            // 5 mm LED in chrome panel bezel (5.2 = bare LED press-fit)
btn_d      = 7.2;
dip_win    = [13, 9];
inner_h    = 27;

/* [Mounting] */
tabs       = true;
tab_len    = 13;           // hole centre at tab_len/2 from the wall
tab_w      = 14;
tab_t      = 3.0;
tab_hole   = 4.5;
lid_screw_d = 3.4;
lid_boss_d  = 7.0;
lid_pilot   = 2.6;
label      = "FleetPulse";

$fn = 64;

// ----------------------------- derived -------------------------------
IX = cl + car[0] + gap + lte[0] + cl;
IY = max(car[1], lte[1] + 14) + 2*cl;
IZ = inner_h;
OX = IX + 2*wall;  OY = IY + 2*wall;  OZ = floor_t + IZ;
ir = max(corner_r - wall, 0.6);

car_o   = [cl, (IY - car[1]) / 2];
lte_o   = [cl + car[0] + gap, IY - cl - lte[1]];
car_top = standoff_h + car_t;
devkit_y = car_o[1] + (car[1] - devkit[1]) / 2;
devkit_z = car_top + fheader_h + mheader_h;
usb_z    = devkit_z + 1.6 + 1.6;
lid_boss_pos = [[cl + car[0] + gap/2, 1.5], [cl + car[0] + gap/2, IY - 1.5]];
sma_y    = [for (dy = [-sma_pitch/2, sma_pitch/2]) lte_o[1] + lte[1]/2 + dy];   // [GPS, LTE]

led_pos = [lte_o[0] + 8, 16];
btn_pos = [lte_o[0] + 22, 16];
dip_pos = [car_o[0] + 22, car_o[1] + car[1] - 6];

echo(str("Logger enclosure outer: ", OX, " x ", OY, " x ", OZ + lid_t, " mm (without tabs)"));
// world-space anchors for annotated renders (closed assembly)
function W(p) = [p[0] + wall, p[1] + wall, p[2] + floor_t];
echo(str("ANCHOR|lte_ant|", W([IX + wall + 21, sma_y[1], sma_z + 70])));
echo(str("ANCHOR|sma|", W([IX + wall + 4, sma_y[0], sma_z])));
echo(str("ANCHOR|led|", W([led_pos[0], led_pos[1], IZ + lid_t])));
echo(str("ANCHOR|btn|", W([btn_pos[0], btn_pos[1], IZ + lid_t + 3])));
echo(str("ANCHOR|dip|", W([dip_pos[0], dip_pos[1], IZ + lid_t])));
echo(str("ANCHOR|pwr|", W([IX + wall + 20, pwr_pos[0], pwr_pos[1]])));
echo(str("ANCHOR|usb|", W([-wall - 14, devkit_y + devkit[1]/2, usb_z])));
echo(str("ANCHOR|tab|", [12 + tab_w/2, -tab_len/2, tab_t]));
echo(str("ANCHOR|gps|", [OX + 74, OY + 26, 11]));
echo(str("ANCHOR|label|", W([car_o[0] + car[0]/2 - 18, car_o[1] + car[1]/2 - 4, IZ + lid_t])));

module I() translate([wall, wall, floor_t]) children();

// ----------------------------- base ----------------------------------
module base() {
    difference() {
        union() {
            fbox([OX, OY, OZ], corner_r, fillet_b, 0);
            if (tabs) for (x = [12, OX - 12 - tab_w]) {
                translate([x, 0, 0]) tab();
                translate([x, OY, 0]) mirror([0, 1, 0]) tab();
            }
        }
        // cavity with filleted floor edges
        translate([wall, wall, floor_t]) fbox([IX, IY, IZ + 1], ir, 1.0, 0);
        // USB-C slot, left wall (chamfered outside)
        I() translate([-wall, devkit_y + devkit[1]/2, usb_z]) rslot_ch(usb_slot[0], usb_slot[1], wall + 1, 0.7);
        // 12-36 V power input socket, right wall
        I() translate([IX - 1, pwr_pos[0], pwr_pos[1]]) rotate([0, 90, 0]) {
            cylinder(d=pwr_d, h=wall + 2);
            translate([0, 0, 1 + wall - 0.5]) cylinder(d1=pwr_d, d2=pwr_d + 1.2, h=0.6);
        }
        // 2x SMA with D-flat, right wall
        I() for (y = sma_y) translate([IX - 1, y, sma_z]) rotate([0, 90, 0]) {
            intersection() {
                cylinder(d=sma_d, h=wall + 2);
                translate([-sma_d/2, -sma_flat/2, 0]) cube([sma_d, sma_flat, wall + 2]);   // flat on top/bottom
            }
            translate([0, 0, 1 + wall - 0.5]) cylinder(d1=sma_d, d2=sma_d + 1.2, h=0.6);
        }
        // tab holes (chamfered)
        if (tabs) for (x = [12, OX - 12 - tab_w]) for (y = [-tab_len/2, OY + tab_len/2])
            translate([x + tab_w/2, y, -1]) {
                cylinder(d=tab_hole, h=tab_t + 2);
                translate([0, 0, 1 + tab_t - 0.6]) cylinder(d1=tab_hole, d2=tab_hole + 1.4, h=0.61);
                cylinder(d1=tab_hole + 1.2, d2=tab_hole, h=1.6);
            }
    }
    I() for (p = car_holes()) translate([p[0], p[1], -eps]) boss(boss_d, standoff_h, pilot_d, standoff_h - 1);
    I() for (h = imu_holes) translate([car_o[0] + h[0], car_o[1] + h[1], -eps]) boss(boss_d + 1, standoff_h, pilot_d, standoff_h - 1);
    I() lte_cradle();
    I() for (p = lid_boss_pos) translate([p[0], p[1], -eps]) boss(lid_boss_d, IZ + eps, lid_pilot, 12, 1.5);
}

// mounting tab with rounded end, filleted top edge and a gusset to the wall
module tab() {
    hull() {
        translate([tab_w/2, -tab_len/2, 0]) _corner(tab_w/2, tab_t, 0, 0.8);
        translate([0, 0.5, 0]) cube([tab_w, eps, tab_t]);
    }
    // gusset (fillet) between tab and wall
    hull() {
        translate([1, 0, 0]) cube([tab_w - 2, 0.5, tab_t + 4]);
        translate([1, -1.5, 0]) cube([tab_w - 2, 2, tab_t]);
    }
}

function car_holes() = [for (x = [car_hole_inset, car[0] - car_hole_inset], y = [car_hole_inset, car[1] - car_hole_inset])
                        [car_o[0] + x, car_o[1] + y]];

module lte_cradle() {
    L = 7; t = 1.6; c = 0.4;
    for (cx = [0, 1], cy = [0, 1]) {
        x0 = lte_o[0] + cx*lte[0];  y0 = lte_o[1] + cy*lte[1];
        translate([x0, y0, 0]) {
            translate([cx ? -L : 0, cy ? -L : 0, 0]) cube([L, L, lte_floor]);
            translate([cx ? c : -c - t, cy ? -L : 0, 0]) cube([t, L, lte_floor + lte_t + 4]);
            translate([cx ? -L : 0, cy ? c : -c - t, 0]) cube([L, t, lte_floor + lte_t + 4]);
        }
    }
}

// ----------------------------- lid -----------------------------------
module lid() {
    difference() {
        union() {
            fbox([OX, OY, lid_t], corner_r, 0, fillet_t);
            translate([wall + fit, wall + fit, -lip_h]) difference() {
                fbox([IX - 2*fit, IY - 2*fit, lip_h + eps], max(ir - fit, 0.5));
                translate([1.6, 1.6, -1]) fbox([IX - 2*fit - 3.2, IY - 2*fit - 3.2, lip_h + 2], 0.5);
            }
            translate([wall, wall, 0]) {
                translate([led_pos[0], led_pos[1], -4]) cylinder(d=led_d + 3, h=4 + eps);
                translate([btn_pos[0], btn_pos[1], -1.5]) cylinder(d=btn_d + 5, h=1.5 + eps);   // stiffening ring
                if (lte_pins) for (p = [[lte_o[0] + 12, lte_o[1] + 8], [lte_o[0] + 12, lte_o[1] + lte[1] - 8]])
                    translate([p[0], p[1], -(IZ - lte_floor - lte_t - 0.3)]) cylinder(d=4, h=IZ - lte_floor - lte_t - 0.3 + eps);
            }
        }
        translate([wall, wall, 0]) {
            for (p = lid_boss_pos) translate([p[0], p[1], -lip_h - 1]) {
                cylinder(d=lid_boss_d + 1, h=lip_h + 1);
                cylinder(d=lid_screw_d, h=lid_t + lip_h + 2);
                translate([0, 0, lip_h + 1 + lid_t - 1.7]) cylinder(d1=lid_screw_d, d2=6.4, h=1.71);
            }
            translate([led_pos[0], led_pos[1], lid_t + eps]) mirror([0, 0, 1]) hole_ch(led_d, lid_t + 6, 0.5);
            translate([btn_pos[0], btn_pos[1], lid_t + eps]) mirror([0, 0, 1]) hole_ch(btn_d, lid_t + 3, 0.5);
            translate([dip_pos[0], dip_pos[1], 0]) {
                translate([-dip_win[0]/2, -dip_win[1]/2, -1]) cube([dip_win[0], dip_win[1], lid_t + 2]);
                // shallow recess for the cover flange
                translate([-dip_win[0]/2 - 2.2, -dip_win[1]/2 - 2.2, lid_t - 0.8]) fbox([dip_win[0] + 4.4, dip_win[1] + 4.4, 1], 1.2);
            }
            translate([car_o[0] + car[0]/2, car_o[1] + car[1]/2 - 4, lid_t - 0.5])
                linear_extrude(1) text(label, size=7, halign="center", valign="center", font="Liberation Sans:style=Bold");
            translate([dip_pos[0] + dip_win[0]/2 + 3.5, dip_pos[1], lid_t - 0.5])
                linear_extrude(1) text("IGN DEMO", size=4.0, valign="center", font="Liberation Sans:style=Bold");
            translate([btn_pos[0] - 2, btn_pos[1] - 6, lid_t - 0.5])
                linear_extrude(1) text("PWR/CAL", size=3.2, halign="left", valign="top", font="Liberation Sans:style=Bold");
            translate([led_pos[0] + 2, led_pos[1] - 6, lid_t - 0.5])
                linear_extrude(1) text("STATUS", size=3.2, halign="right", valign="top", font="Liberation Sans:style=Bold");
        }
    }
}

// friction-fit cover for the DIP window (sits in the lid recess, flush)
module dip_cover() {
    f = 0.15;
    difference() {
        fbox([dip_win[0] + 4, dip_win[1] + 4, 0.8], 1.0, 0, 0.3);
        translate([(dip_win[0] + 4)/2 - 3, -1, 0.5]) cube([6, 2.2, 1]);   // pry notch
    }
    translate([2 + f, 2 + f, -lid_t + 0.8 + eps]) cube([dip_win[0] - 2*f, dip_win[1] - 2*f, lid_t - 0.8]);
}

// ----------------------------- dummy boards (open assembly) ----------
module dummies() I() {
    color("darkgreen", 0.9) translate([car_o[0], car_o[1], standoff_h]) cube([car[0], car[1], car_t]);
    color("black") for (dy = [1.3, devkit[1] - 3.8]) translate([car_o[0] + 6, devkit_y + dy, car_top]) cube([56, 2.5, fheader_h]);
    color("steelblue") translate([car_o[0] + 0.5, devkit_y, devkit_z]) cube([devkit[0], devkit[1], 1.6]);
    color("silver") translate([car_o[0] + devkit[0] - 18, devkit_y + 3.7, devkit_z + 1.6]) cube([18, 18, module_top]);
    color("silver") for (dy = [3, devkit[1] - 12]) translate([car_o[0] - 0.5, devkit_y + dy, devkit_z + 1.6]) cube([7.5, 9, 3.2]);
    color("purple") translate([car_o[0] + imu_holes[0][0] - 3, car_o[1] + imu_holes[0][1] - 4, car_top]) cube([24, 16, 1.6]);
    color("navy") translate([car_o[0] + 8, car_o[1] + 2, car_top]) cube([25, 10, 3]);
    color("red") translate([dip_pos[0] - 3.5, dip_pos[1] - 3.5, car_top]) cube([7, 7, 4]);
    color("green", 0.9) translate([lte_o[0], lte_o[1], lte_floor]) cube([lte[0], lte[1], lte_t]);
    color("white") translate([lte_o[0] + 8, lte_o[1] + 8, lte_floor + lte_t]) cube([24, 24, 2.6]);
    color("orange") translate([lte_o[0] + 2, 2, 0]) cube([22, 11, 5]);
    color("gold") for (y = sma_y) translate([IX - 9, y, sma_z]) rotate([0, 90, 0]) cylinder(d=6.3, h=9 + wall + 9);
}

// ----------------------------- render parts (closed, world coords) ---
// Each r_* part is one material in the photo-realistic scene (fp_parts.scad).
SX = OX;                                   // outer face of the right wall
module at_wall_x(y, z) translate([SX, wall + y, floor_t + z]) rotate([0, 90, 0]) children();
module at_lid(p, dz=0) translate([wall + p[0], wall + p[1], OZ + lid_t + dz]) children();
usb_y = wall + devkit_y + devkit[1]/2;  usb_wz = floor_t + usb_z;
gps_q0 = [SX + 3.4 + 22, wall + sma_y[0], floor_t + sma_z];
puck_c = [OX + 74, OY + 26, 0];

module r_gold() {
    for (y = sma_y) at_wall_x(y, sma_z) sma_bulkhead("metal");
    at_wall_x(sma_y[1], sma_z) translate([0, 0, 3.4]) lte_antenna("metal");
    at_wall_x(sma_y[0], sma_z) translate([0, 0, 3.4]) sma_cable_plug("metal");
}
module r_ptfe() for (y = sma_y) at_wall_x(y, sma_z) sma_bulkhead("ptfe");
module r_pwr(p) at_wall_x(pwr_pos[0], pwr_pos[1]) gx12_pair(p);
module r_rubber() {
    r_pwr("rubber");
    // 12 V lead from the GX12 plug down to the table and away
    pq = [SX + 30, wall + pwr_pos[0], floor_t + pwr_pos[1]];
    tube(concat(bez(pq, [SX + 60, pq[1], 1.6], [SX + 75, -40, 1.6], 20), bez([SX + 75, -40, 1.6], [SX + 85, -90, 1.6], [SX + 150, -300, 1.6], 16), [[SX + 300, -700, 1.6]]), 3.2);
    at_wall_x(sma_y[1], sma_z) translate([0, 0, 3.4]) rotate([0, 0, 90]) lte_antenna("rubber");
    at_wall_x(sma_y[0], sma_z) translate([0, 0, 3.4]) sma_cable_plug("rubber");
    // RG174 lead from the plug boot down to the table, to an active GPS patch
    tube(concat(bez(gps_q0, [SX + 50, gps_q0[1] - 4, 1.4], [puck_c[0] - 24, puck_c[1] - 3, 1.4], 20),
                [[puck_c[0] - 17, puck_c[1], 1.4]]), 2.8);
    translate(puck_c) {
        translate([-17, -17, 0]) fbox([34, 34, 11], 7, 0.6, 4);
        translate([-19.5, -4, 0]) cube([3, 8, 3]);       // cable boot
    }
    // USB-C overmold + cable
    translate([0, usb_y, usb_wz]) rotate([0, -90, 0]) usbc_plug("overmold");
    tube(concat(bez([-27.5, usb_y, usb_wz], [-75, usb_y, 1.8], [-85, usb_y + 50, 1.8], 20), bez([-85, usb_y + 50, 1.8], [-95, usb_y + 100, 1.8], [-150, usb_y + 320, 1.8], 16), [[-260, usb_y + 700, 1.8]]), 3.6);
}
module r_chrome() {
    r_pwr("metal");
    translate([0, usb_y, usb_wz]) rotate([0, -90, 0]) usbc_plug("shell");
    for (p = lid_boss_pos) translate([wall + p[0], wall + p[1], OZ + lid_t - 1.7]) difference() {
        cylinder(d1=lid_screw_d, d2=6.0, h=1.65);
        translate([0, 0, 0.6]) cylinder(d=2.5, h=2, $fn=6);
    }
    at_lid(btn_pos) push_button("metal");
    at_lid(led_pos) led_bezel("chrome");
}
module r_button() at_lid(btn_pos, 1.0) push_button("cap");
module r_led()    at_lid(led_pos) led_bezel("lens");
module r_dip() translate([wall + dip_pos[0] - dip_win[0]/2 - 2, wall + dip_pos[1] - dip_win[1]/2 - 2, OZ + lid_t - 0.8]) dip_cover();

// ----------------------------- output --------------------------------
if (part == "base") base();
else if (part == "lid") translate([0, 0, lid_t]) mirror([0, 0, 1]) lid();
else if (part == "dip_cover") translate([0, 0, 0.8]) mirror([0, 0, 1]) dip_cover();
else if (part == "print_plate") {
    base();
    translate([0, OY + 2*tab_len + 8, lid_t]) mirror([0, 0, 1]) translate([0, -OY, 0]) mirror([0, 1, 0]) lid();
    translate([OX + 8, 0, 0.8]) mirror([0, 0, 1]) dip_cover();
}
else if (part == "assembly") {
    color("#8a8f96") base();
    dummies();
    color("#9aa0a8", 0.55) translate([0, 0, OZ + 12]) lid();
}
else if (part == "assembly_closed") {
    color("#8a8f96") base();
    color("#9aa0a8") translate([0, 0, OZ]) lid();
    color("#9aa0a8") r_dip();
    color("gold") r_gold(); color("white") r_ptfe(); color("#222") r_rubber();
    color("silver") r_chrome(); color("red") r_button(); color("lime") r_led();
}
else if (part == "r_base") base();
else if (part == "r_lid") translate([0, 0, OZ]) lid();
else if (part == "r_dip") r_dip();
else if (part == "r_gold") r_gold();
else if (part == "r_ptfe") r_ptfe();
else if (part == "r_rubber") r_rubber();
else if (part == "r_chrome") r_chrome();
else if (part == "r_button") r_button();
else if (part == "r_led") r_led();
