// =====================================================================
// FleetPulse — OBD-II / J1939 bus adapter enclosures v3
// Parametric OpenSCAD source.  Units: mm.  Tested with OpenSCAD 2021.01.
//
// Two mounting variants, both for the space under the dashboard:
//
//  A) "direct"  (main): low-profile body; the J1962 male plug comes out of
//     the UNDERSIDE (floor) of the box, so the body lies flat along the
//     dashboard panel. Stick-out from the port face ~44 mm instead of ~113 mm.
//     The plug's rear flange sits on the floor inside; lid posts press on
//     the pin block, so pulling and pushing loads go into the floor and lid.
//
//  B) "cable": a small J1962 plug shell + short 4-core cable (CAN-H, CAN-L,
//     GND, +12 V) + strain reliefs at both ends; the module is a separate
//     flat box with M4 tabs or a VHB pad, mounted wherever it fits.
//
// Board stack in both modules: carrier perfboard 30 x 70; ESP32-S3-DevKitC-1
// in female headers on top; SN65HVD230 + mini buck 12 V -> 5 V under the DevKit.
//
// IMPORTANT: J1962 male connectors from different vendors differ in flange
// size. Measure yours and set the [J1962 plug] parameters before printing.
//
// part = "direct_base" | "direct_lid" | "cable_module_base" | "cable_module_lid"
//      | "plug_shell_base" | "plug_shell_lid" | "assembly_direct" | "assembly_cable"
//      | "r_<variant>_<name>" (render parts, see bottom)
// =====================================================================
include <fp_common.scad>
include <fp_parts.scad>

part = "assembly_direct";

/* [Shell] */
wall     = 2.4;
floor_t  = 2.4;     // thicker floor: it carries the plug pull-out load in variant A
lid_t    = 2.4;
corner_r = 4.0;
fillet_b = 1.6;
fillet_t = 1.2;
cl       = 1.0;
fit      = 0.25;
lip_h    = 2.5;
grip_ribs = true;

/* [J1962 plug — MEASURE YOUR PART] */
plug_wt   = 38.5;   // mating shroud width, wide side
plug_wb   = 32.0;   // mating shroud width, narrow side
plug_h    = 16.5;   // mating shroud height
plug_out  = 18.0;   // shroud length outside the housing
win_cl    = 0.4;
flange_w  = 44.0;
flange_h  = 21.0;
flange_t  = 3.0;
body_w    = 36.0;   // pin block behind the flange
body_h    = 15.0;
body_d    = 10.0;
latch_recess = [12, 2.5];

/* [Cable variant] */
cable_d   = 5.0;    // 4-core cable OD (e.g. 4 x 0.25 mm² shielded)
relief_l  = 12;     // strain relief cone length outside the wall

/* [Carrier perfboard] */
car        = [70, 30];
car_t      = 1.6;
car_hole_inset = 2.0;
standoff_h = 3.0;
boss_d     = 5.5;
pilot_d    = 1.8;

/* [DevKit] */
devkit    = [69.0, 25.4];
fheader_h = 8.5;
mheader_h = 2.5;
module_top = 3.3;
usb_slot  = [24, 8.5];
led_pipe_d = 3.2;
led_from_usb_end = 9;

/* [Mounting, cable module] */
tab_len = 13; tab_w = 14; tab_t = 3.0; tab_hole = 4.5;

/* [Lid screws] */
lid_boss_d = 6.5;
lid_screw_d = 2.9;
lid_pilot  = 2.1;
label = "FleetPulse CAN";

$fn = 64;

// ----------------------------- common derived ------------------------
car_top  = standoff_h + car_t;
devkit_z = car_top + fheader_h + mheader_h;
stack_h  = devkit_z + 1.6 + module_top + 1.0;
ir = max(corner_r - wall, 0.6);
usb_z = devkit_z + 1.6 + 1.6;

// ----------------------------- generic shells ------------------------
module shell_base(IXv, IYv, IZv) difference() {
    fbox([IXv + 2*wall, IYv + 2*wall, floor_t + IZv], corner_r, fillet_b, 0);
    translate([wall, wall, floor_t]) fbox([IXv, IYv, IZv + 1], ir, 1.0, 0);
}
// lid plate + alignment lip; lip removed for x < lip_cut_x (interior coords)
module shell_lid(IXv, IYv, bosses, lip_cut_x=-10, cs=5.4) difference() {
    union() {
        fbox([IXv + 2*wall, IYv + 2*wall, lid_t], corner_r, 0, fillet_t);
        translate([wall + fit, wall + fit, -lip_h]) difference() {
            fbox([IXv - 2*fit, IYv - 2*fit, lip_h + eps], max(ir - fit, 0.5));
            translate([1.6, 1.6, -1]) fbox([IXv - 2*fit - 3.2, IYv - 2*fit - 3.2, lip_h + 2], 0.5);
            translate([-1, -1, -1]) cube([lip_cut_x + 1, IYv + 2, lip_h + 2]);
        }
    }
    translate([wall, wall, 0]) for (p = bosses) translate([p[0], p[1], -lip_h - 1]) {
        cylinder(d=lid_boss_d + 1, h=lip_h + 1);
        cylinder(d=lid_screw_d, h=lid_t + lip_h + 2);
        translate([0, 0, lip_h + 1 + lid_t - 1.4]) cylinder(d1=lid_screw_d, d2=cs, h=1.41);
    }
}
module lid_screws(bosses, OZv) for (p = bosses) translate([wall + p[0], wall + p[1], OZv + lid_t - 1.4]) difference() {
    cylinder(d1=lid_screw_d, d2=5.0, h=1.35);
    translate([0, 0, 0.5]) cylinder(d=2.0, h=2, $fn=6);
}
module carrier_bosses(o) for (x = [car_hole_inset, car[0] - car_hole_inset], y = [car_hole_inset, car[1] - car_hole_inset])
    translate([o[0] + x, o[1] + y, -eps]) boss(boss_d, standoff_h, pilot_d, standoff_h - 0.8, 1.0);
module wall_bosses(bosses, IZv) for (p = bosses) translate([p[0], p[1], -eps]) boss(lid_boss_d, IZv + eps, lid_pilot, 10, 1.2);
module grip(OXv, OYv, IZv) if (grip_ribs) for (k = [0 : 4], sy = [0, 1])
    translate([OXv - 10 - k * 4, sy ? OYv : 0, floor_t + 4]) hull() for (z = [0, IZv - 9]) translate([0, 0, z])
        rotate([90, 0, 0]) cylinder(d=1.6, h=1.6, center=true, $fn=16);
// trapezoid outline (2D), wide side towards +Y
module trap2(wt, wb, h) polygon([[-wb/2, -h/2], [wb/2, -h/2], [wt/2, h/2], [-wt/2, h/2]]);
// strain relief cone on an outer wall: axis +X from x=0 (outer face)
module relief_cone() rotate([0, 90, 0]) {
    cylinder(d1=cable_d + 7, d2=cable_d + 3.2, h=relief_l - 1.5);
    translate([0, 0, relief_l - 1.5]) cylinder(d1=cable_d + 3.2, d2=cable_d + 2.0, h=1.5);
}
module relief_bore() rotate([0, 90, 0]) translate([0, 0, -wall - 2]) {
    cylinder(d=cable_d + 0.3, h=relief_l + wall + 4);
    translate([0, 0, relief_l + wall + 2 - 0.8]) cylinder(d1=cable_d + 0.3, d2=cable_d + 1.5, h=0.81);
}
// cable-tie saddle on the floor: cable runs along X over it, tie goes through the Y tunnel
module tie_saddle(z_cable) difference() {
    translate([-2.5, -7, 0]) cube([5, 14, z_cable - cable_d/2]);
    translate([-1.9, -8, 0.8]) cube([3.8, 16, 1.8]);
    translate([0, 0, z_cable]) rotate([0, 90, 0]) cylinder(d=cable_d + 0.3, h=8, center=true);
}

// =====================================================================
// A) DIRECT: plug on the underside
// =====================================================================
dA_px = 1 + flange_h/2;
dA_car_o_x = flange_h + 2 + 3;
dA_IX = dA_car_o_x + car[0] + cl;
dA_IY = max(flange_w, car[1] + 2*lid_boss_d) + 2*cl;
dA_IZ = max(stack_h, flange_t + body_d + 4);
dA_OX = dA_IX + 2*wall; dA_OY = dA_IY + 2*wall; dA_OZ = floor_t + dA_IZ;
dA_py = dA_IY/2;
dA_car_o = [dA_car_o_x, (dA_IY - car[1])/2];
dA_devkit_y = dA_IY/2 - devkit[1]/2;
dA_bosses = [for (x = [dA_car_o[0] + 12, dA_car_o[0] + car[0] - 12], y = [1.5, dA_IY - 1.5]) [x, y]];
dA_led = [dA_car_o[0] + 0.5 + devkit[0] - led_from_usb_end, dA_devkit_y + devkit[1]/2 + 4];
dA_post_len = dA_IZ - (flange_t + body_d + 0.3);

module direct_base() {
    difference() {
        shell_base(dA_IX, dA_IY, dA_IZ);
        // trapezoid window in the floor (+ outside chamfer); wide side towards -X (latch side)
        translate([wall + dA_px, wall + dA_py, -1]) rotate([0, 0, 90]) {
            linear_extrude(floor_t + 2) offset(delta=win_cl) trap2(plug_wt, plug_wb, plug_h);
            hull() {
                translate([0, 0, 1 - eps]) linear_extrude(eps) offset(delta=win_cl + 0.8) trap2(plug_wt, plug_wb, plug_h);
                translate([0, 0, 1.8]) linear_extrude(eps) offset(delta=win_cl) trap2(plug_wt, plug_wb, plug_h);
            }
        }
        translate([dA_OX - wall - 1, wall + dA_devkit_y + devkit[1]/2, floor_t + usb_z]) translate([wall + 1, 0, 0])
            mirror([1, 0, 0]) rslot_ch(usb_slot[0], usb_slot[1], wall + 1, 0.7);
        grip(dA_OX, dA_OY, dA_IZ);
    }
    translate([wall, wall, floor_t]) {
        // flange stop rib (walls locate the other 3 sides)
        translate([1 + flange_h + 0.4, dA_py - flange_w/2 + 2, 0]) cube([1.6, flange_w - 4, flange_t + 2]);
        carrier_bosses(dA_car_o);
        wall_bosses(dA_bosses, dA_IZ);
    }
}
module direct_lid() difference() {
    union() {
        shell_lid(dA_IX, dA_IY, dA_bosses);
        translate([wall, wall, 0]) {
            // posts pressing on the pin block
            for (dy = [-10, 10]) translate([dA_px, dA_py + dy, -dA_post_len]) cylinder(d=6, h=dA_post_len + eps);
            translate([dA_led[0], dA_led[1], -(dA_IZ - devkit_z - 1.6 - 1.5)]) cylinder(d=led_pipe_d + 2.4, h=dA_IZ - devkit_z - 1.6 - 1.5 + eps);
        }
    }
    translate([wall, wall, 0]) {
        translate([dA_led[0], dA_led[1], -dA_IZ]) cylinder(d=led_pipe_d, h=dA_IZ + lid_t + 1);
        translate([dA_led[0], dA_led[1], lid_t + eps]) mirror([0, 0, 1]) hole_ch(led_pipe_d, 1, 0.5);
        translate([dA_car_o[0] + car[0]/2 - 6, dA_IY/2, lid_t - 0.5]) linear_extrude(1)
            text(label, size=5, halign="center", valign="center", font="Liberation Sans:style=Bold");
        translate([dA_led[0], dA_led[1] - led_pipe_d/2 - 2.5, lid_t - 0.5]) linear_extrude(1)
            text("BUS", size=2.4, halign="center", valign="top", font="Liberation Sans:style=Bold");
        // plug position mark on the lid
        translate([dA_px, dA_py, lid_t - 0.4]) linear_extrude(1) difference() {
            offset(delta=0.6) rotate(90) trap2(plug_wt * 0.5, plug_wb * 0.5, plug_h * 0.5);
            rotate(90) trap2(plug_wt * 0.5, plug_wb * 0.5, plug_h * 0.5);
        }
    }
}
// plug in world coords: shroud along -Z from the floor
module dA_plug(p="body") translate([wall + dA_px, wall + dA_py, floor_t]) rotate([180, 0, 0]) rotate([0, 0, 90])
    j1962_plug(plug_wt, plug_wb, plug_h, plug_out + floor_t, p);

// =====================================================================
// B) CABLE: separate module + plug shell
// =====================================================================
cB_car_o_x = 9;
cB_IX = cB_car_o_x + car[0] + cl;
cB_IY = car[1] + 2*lid_boss_d + 2*cl;
cB_IZ = stack_h;
cB_OX = cB_IX + 2*wall; cB_OY = cB_IY + 2*wall; cB_OZ = floor_t + cB_IZ;
cB_car_o = [cB_car_o_x, (cB_IY - car[1])/2];
cB_devkit_y = cB_IY/2 - devkit[1]/2;
cB_bosses = [for (x = [cB_car_o[0] + 12, cB_car_o[0] + car[0] - 12], y = [1.5, cB_IY - 1.5]) [x, y]];
cB_led = [cB_car_o[0] + 0.5 + devkit[0] - led_from_usb_end, cB_devkit_y + devkit[1]/2 + 4];
cB_cable_z = 6.5;     // cable axis above the inner floor

module cable_module_base() {
    difference() {
        union() {
            shell_base(cB_IX, cB_IY, cB_IZ);
            translate([0, wall + cB_IY/2, floor_t + cB_cable_z]) mirror([1, 0, 0]) relief_cone();
            for (x = [cB_OX/2 - tab_w/2]) { translate([x, 0, 0]) tabB(); translate([x, cB_OY, 0]) mirror([0, 1, 0]) tabB(); }
        }
        translate([0, wall + cB_IY/2, floor_t + cB_cable_z]) mirror([1, 0, 0]) relief_bore();
        translate([cB_OX - wall - 1, wall + cB_devkit_y + devkit[1]/2, floor_t + usb_z]) translate([wall + 1, 0, 0])
            mirror([1, 0, 0]) rslot_ch(usb_slot[0], usb_slot[1], wall + 1, 0.7);
        for (y = [-tab_len/2, cB_OY + tab_len/2]) translate([cB_OX/2, y, -1]) {
            cylinder(d=tab_hole, h=tab_t + 2);
            cylinder(d1=tab_hole + 1.2, d2=tab_hole, h=1.6);
        }
        grip(cB_OX, cB_OY, cB_IZ);
    }
    translate([wall, wall, floor_t]) {
        translate([4.5, cB_IY/2, 0]) tie_saddle(cB_cable_z);
        carrier_bosses(cB_car_o);
        wall_bosses(cB_bosses, cB_IZ);
    }
}
module tabB() {
    hull() {
        translate([tab_w/2, -tab_len/2, 0]) _corner(tab_w/2, tab_t, 0, 0.8);
        translate([0, 0.5, 0]) cube([tab_w, eps, tab_t]);
    }
    hull() {
        translate([1, 0, 0]) cube([tab_w - 2, 0.5, tab_t + 4]);
        translate([1, -1.5, 0]) cube([tab_w - 2, 2, tab_t]);
    }
}
module cable_module_lid() difference() {
    union() {
        shell_lid(cB_IX, cB_IY, cB_bosses);
        translate([wall + cB_led[0], wall + cB_led[1], -(cB_IZ - devkit_z - 1.6 - 1.5)])
            cylinder(d=led_pipe_d + 2.4, h=cB_IZ - devkit_z - 1.6 - 1.5 + eps);
        // cable hold-down over the tie saddle
        translate([wall + 4.5 - 2.5, wall + cB_IY/2 - 5, -(cB_IZ - cB_cable_z - cable_d/2 - 0.2)])
            cube([5, 10, cB_IZ - cB_cable_z - cable_d/2 - 0.2 + eps]);
    }
    translate([wall, wall, 0]) {
        translate([cB_led[0], cB_led[1], -cB_IZ]) cylinder(d=led_pipe_d, h=cB_IZ + lid_t + 1);
        translate([cB_led[0], cB_led[1], lid_t + eps]) mirror([0, 0, 1]) hole_ch(led_pipe_d, 1, 0.5);
        translate([cB_car_o[0] + car[0]/2 - 6, cB_IY/2, lid_t - 0.5]) linear_extrude(1)
            text(label, size=4.6, halign="center", valign="center", font="Liberation Sans:style=Bold");
        translate([cB_led[0], cB_led[1] - led_pipe_d/2 - 2.5, lid_t - 0.5]) linear_extrude(1)
            text("BUS", size=2.4, halign="center", valign="top", font="Liberation Sans:style=Bold");
    }
}

// ---- plug shell: front wall holds the J1962 plug, cable leaves at the rear
rib_t = 2.0;
sS_PZ = flange_t + fit + rib_t + body_d + 3;
sS_IX = sS_PZ + 9;
sS_IY = flange_w + 2*cl;
sS_IZ = flange_h + 1.5;
sS_OX = sS_IX + 2*wall; sS_OY = sS_IY + 2*wall; sS_OZ = floor_t + sS_IZ;
sS_pc = [sS_IY/2, 0.5 + flange_h/2];             // plug centre (y, z), interior
sS_bosses = [[sS_IX - 3.2, 3.2], [sS_IX - 3.2, sS_IY - 3.2]];
sS_cable_z = 6.5;

module plug_shell_base() {
    difference() {
        union() {
            shell_base(sS_IX, sS_IY, sS_IZ);
            translate([sS_OX, wall + sS_IY/2, floor_t + sS_cable_z]) relief_cone();
        }
        translate([0, wall, floor_t]) translate([-1, sS_pc[0], sS_pc[1]]) rotate([90, 0, 90]) {
            linear_extrude(wall + 2) offset(delta=win_cl) trap2(plug_wt, plug_wb, plug_h);
            translate([-(plug_wt + 2*win_cl)/2, 0, 0]) cube([plug_wt + 2*win_cl, sS_IZ, wall + 2]);
            hull() {
                translate([0, 0, 1 - eps]) linear_extrude(eps) offset(delta=win_cl + 0.6) trap2(plug_wt, plug_wb, plug_h);
                translate([0, 0, 1.6]) linear_extrude(eps) offset(delta=win_cl) trap2(plug_wt, plug_wb, plug_h);
            }
        }
        translate([sS_OX, wall + sS_IY/2, floor_t + sS_cable_z]) relief_bore();
    }
    translate([wall, wall, floor_t]) {
        translate([flange_t + fit, 0, 0]) difference() {
            cube([rib_t, sS_IY, sS_pc[1] + flange_h/2]);
            translate([-1, sS_pc[0] - (body_w + 0.6)/2, sS_pc[1] - (body_h + 0.6)/2]) cube([rib_t + 2, body_w + 0.6, sS_IZ]);
        }
        translate([0, sS_pc[0] - flange_w/2, 0]) cube([flange_t + fit, flange_w, sS_pc[1] - flange_h/2]);
        translate([sS_IX - 6.5, sS_IY/2, 0]) tie_saddle(sS_cable_z);
        wall_bosses(sS_bosses, sS_IZ);
    }
}
module plug_shell_lid() {
    tongue_w = plug_wt + 2*win_cl - 2*fit;
    tongue_h = sS_IZ - (sS_pc[1] + plug_h/2 + win_cl);
    difference() {
        union() {
            shell_lid(sS_IX, sS_IY, sS_bosses, flange_t + rib_t + 1.5);
            translate([0, wall + sS_pc[0] - tongue_w/2, -tongue_h]) cube([wall + eps, tongue_w, tongue_h + eps]);
            translate([wall, wall + sS_pc[0] - flange_w/2 + 2, -(sS_IZ - (sS_pc[1] + flange_h/2)) + 0.2])
                cube([flange_t + fit + rib_t, flange_w - 4, sS_IZ - (sS_pc[1] + flange_h/2) - 0.2 + eps]);
            translate([wall + sS_IX - 6.5 - 2.5, wall + sS_IY/2 - 5, -(sS_IZ - sS_cable_z - cable_d/2 - 0.2)])
                cube([5, 10, sS_IZ - sS_cable_z - cable_d/2 - 0.2 + eps]);
        }
        if (latch_recess[0] > 0)
            translate([-1, wall + sS_pc[0] - latch_recess[0]/2, -tongue_h - 1]) cube([wall + 2, latch_recess[0], latch_recess[1] + 1]);
        translate([wall + sS_IX/2 + 3, wall + sS_IY/2, lid_t - 0.5]) linear_extrude(1)
            text("OBD-II", size=4.5, halign="center", valign="center", font="Liberation Sans:style=Bold");
    }
}
module sS_plug(p="body") translate([0, wall + sS_pc[0], floor_t + sS_pc[1]]) rotate([0, -90, 0]) rotate([0, 0, -90])
    translate([0, 0, -wall]) j1962_plug(plug_wt, plug_wb, plug_h, plug_out + wall, p);

// cable between plug shell (placed at shell_at) and module (at origin), for renders
shell_at = [-95, -55, 0];
module cable_tube() {
    a = shell_at + [sS_OX + relief_l - 1, wall + sS_IY/2, floor_t + sS_cable_z];
    b = [-relief_l + 1, wall + cB_IY/2, floor_t + cB_cable_z];
    tube(concat([a], bez(a + [12, 0, 0], [a[0] + 70, a[1] + 10, cable_d/2], [b[0] - 40, b[1] - 5, cable_d/2], 16),
                bez([b[0] - 40, b[1] - 5, cable_d/2], [b[0] - 14, b[1], cable_d/2], b - [6, 0, 0], 8), [b]), cable_d);
}

// ----------------------------- anchors -------------------------------
echo(str("Direct: ", dA_OX, " x ", dA_OY, " x ", dA_OZ + lid_t, " mm + plug ", plug_out, " mm below"));
echo(str("Cable module: ", cB_OX, " x ", cB_OY, " x ", cB_OZ + lid_t, " mm; plug shell: ", sS_OX, " x ", sS_OY, " x ", sS_OZ + lid_t));
echo(str("ANCHOR|dA_plug|", [wall + dA_px, wall + dA_py, -plug_out + 4]));
echo(str("ANCHOR|dA_led|", [wall + dA_led[0], wall + dA_led[1], dA_OZ + lid_t]));
echo(str("ANCHOR|dA_grip|", [dA_OX - 14, 0, dA_OZ / 2]));
echo(str("ANCHOR|dA_usb|", [dA_OX, wall + dA_devkit_y + devkit[1]/2, floor_t + usb_z]));
echo(str("ANCHOR|dA_box|", [dA_OX / 2, dA_OY / 2, dA_OZ + lid_t]));

echo(str("ANCHOR|cB_led|", [wall + cB_led[0], wall + cB_led[1], cB_OZ + lid_t]));
echo(str("ANCHOR|cB_usb|", [cB_OX, wall + cB_devkit_y + devkit[1]/2, floor_t + usb_z]));
echo(str("ANCHOR|cB_tab|", [cB_OX/2, -tab_len/2, tab_t]));
echo(str("ANCHOR|cB_relief|", [-relief_l/2, wall + cB_IY/2, floor_t + cB_cable_z]));
echo(str("ANCHOR|cB_box|", [cB_OX/2 + 10, cB_OY/2, cB_OZ + lid_t]));
echo(str("ANCHOR|sS_plug|", shell_at + [-plug_out + 4, wall + sS_pc[0], floor_t + sS_pc[1] + 4]));
echo(str("ANCHOR|sS_box|", shell_at + [sS_OX/2 + 4, sS_OY/2, sS_OZ + lid_t]));
echo(str("ANCHOR|sS_cable|", (shell_at + [sS_OX + relief_l + 70, wall + sS_IY/2 + 10, 3] + [-relief_l - 40, wall + cB_IY/2 - 5, 3]) / 2));

// ----------------------------- output --------------------------------
module up(OZv) translate([0, 0, OZv]) children();
if (part == "direct_base") direct_base();
else if (part == "direct_lid") translate([0, 0, lid_t]) mirror([0, 0, 1]) direct_lid();
else if (part == "cable_module_base") cable_module_base();
else if (part == "cable_module_lid") translate([0, 0, lid_t]) mirror([0, 0, 1]) cable_module_lid();
else if (part == "plug_shell_base") plug_shell_base();
else if (part == "plug_shell_lid") translate([0, 0, lid_t]) mirror([0, 0, 1]) plug_shell_lid();
else if (part == "assembly_direct") {
    translate([0, 0, plug_out]) {
        color("#8a8f96") direct_base(); color("#9aa0a8") up(dA_OZ) direct_lid();
        color("#222") dA_plug("body"); color("gold") dA_plug("pins");
        color("silver") lid_screws(dA_bosses, dA_OZ);
    }
}
else if (part == "assembly_cable") {
    color("#8a8f96") cable_module_base(); color("#9aa0a8") up(cB_OZ) cable_module_lid();
    color("silver") lid_screws(cB_bosses, cB_OZ);
    translate(shell_at) {
        color("#8a8f96") plug_shell_base(); color("#9aa0a8") up(sS_OZ) plug_shell_lid();
        color("#222") sS_plug("body"); color("gold") sS_plug("pins");
        color("silver") lid_screws(sS_bosses, sS_OZ);
    }
    color("#222") cable_tube();
}
// render parts, variant A (direct) — world = base frame
else if (part == "r_d_base") direct_base();
else if (part == "r_d_lid") up(dA_OZ) direct_lid();
else if (part == "r_d_plug") dA_plug("body");
else if (part == "r_d_pins") dA_plug("pins");
else if (part == "r_d_chrome") lid_screws(dA_bosses, dA_OZ);
else if (part == "r_d_led") translate([wall + dA_led[0], wall + dA_led[1], dA_OZ + lid_t - 1.5]) {
    cylinder(d=led_pipe_d - 0.1, h=1.5, $fn=32); translate([0, 0, 1.5]) scale([1, 1, 0.35]) sphere(d=led_pipe_d - 0.1, $fn=32); }
// render parts, variant B (cable) — module at origin, shell at shell_at
else if (part == "r_c_base") { cable_module_base(); translate(shell_at) plug_shell_base(); }
else if (part == "r_c_lid") { up(cB_OZ) cable_module_lid(); translate(shell_at) up(sS_OZ) plug_shell_lid(); }
else if (part == "r_c_plug") translate(shell_at) sS_plug("body");
else if (part == "r_c_pins") translate(shell_at) sS_plug("pins");
else if (part == "r_c_chrome") { lid_screws(cB_bosses, cB_OZ); translate(shell_at) lid_screws(sS_bosses, sS_OZ); }
else if (part == "r_c_cable") cable_tube();
else if (part == "r_c_led") translate([wall + cB_led[0], wall + cB_led[1], cB_OZ + lid_t - 1.5]) {
    cylinder(d=led_pipe_d - 0.1, h=1.5, $fn=32); translate([0, 0, 1.5]) scale([1, 1, 0.35]) sphere(d=led_pipe_d - 0.1, $fn=32); }
