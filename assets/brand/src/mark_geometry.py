#!/usr/bin/env python3
"""Geometry of the FleetPulse mark (provenance of the polygons in *.svg.tmpl).

A long band parallel to the upper arm of a chevron; the chevron has an acute
angle; the whole mark is rotated counter-clockwise and fitted into a 128 box.

    mark_geometry.py [CHEVRON_ANGLE_DEG] [ROTATION_CCW_DEG]

Prints the three polygons (top band, upper arm, lower arm) to paste into
config/brand.yaml (logo.mark_*). Current mark: 60, 30 (lower arm horizontal).
"""
import math
import sys

BAND = 0.30         # band thickness, units of the arm length
GAP = 0.10          # gap between the long band and the upper arm
OVERHANG = 0.55     # how far the long band starts before the chevron tip
ARM = 1.25          # chevron arm length
LONG = 1.75         # long band length
BOX, PAD = 128, 8


def main() -> None:
    angle = float(sys.argv[1]) if len(sys.argv) > 1 else 60.0
    rotation = float(sys.argv[2]) if len(sys.argv) > 2 else 30.0
    h = math.radians(angle / 2)
    u, lo = (math.cos(h), -math.sin(h)), (math.cos(h), math.sin(h))
    nu, nl = (math.sin(h), math.cos(h)), (math.sin(h), -math.cos(h))

    def add(*vs):
        return (sum(v[0] for v in vs), sum(v[1] for v in vs))

    def mul(v, k):
        return (v[0] * k, v[1] * k)

    tip, inner = (0.0, 0.0), (BAND / math.sin(h), 0.0)
    upper = [tip, mul(u, ARM), add(mul(u, ARM), mul(nu, BAND)), inner]
    lower = [tip, inner, add(mul(lo, ARM), mul(nl, BAND)), mul(lo, ARM)]
    p0 = add(mul(nu, -(GAP + BAND)), mul(u, -OVERHANG))
    top = [p0, add(p0, mul(u, LONG)), add(p0, mul(u, LONG), mul(nu, BAND)), add(p0, mul(nu, BAND))]

    th = math.radians(rotation)  # screen coordinates (y down): counter-clockwise

    def rot(p):
        return (p[0] * math.cos(th) + p[1] * math.sin(th), -p[0] * math.sin(th) + p[1] * math.cos(th))

    shapes = [[rot(p) for p in s] for s in (top, upper, lower)]
    xs = [p[0] for s in shapes for p in s]
    ys = [p[1] for s in shapes for p in s]
    k = (BOX - 2 * PAD) / max(max(xs) - min(xs), max(ys) - min(ys))
    ox = (BOX - (max(xs) - min(xs)) * k) / 2 - min(xs) * k
    oy = (BOX - (max(ys) - min(ys)) * k) / 2 - min(ys) * k
    for name, s in zip(("top", "upper", "lower"), shapes):
        print(name, " ".join(f"{p[0] * k + ox:.1f},{p[1] * k + oy:.1f}" for p in s))


if __name__ == "__main__":
    main()
