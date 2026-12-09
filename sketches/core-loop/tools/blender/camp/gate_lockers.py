"""Headless recipe for the camp's launch gate and pilot lockers, six GLBs (camp kit, _camp.py header, PR-10 NB3 overhaul).

camp_launch_gate (+ _detail1, _detail2): the hero piece, 70 m dead ahead of the spawn; rolling through it starts a run.
Preserves the upgraded f459845fd launch gate architecture while ensuring strict 1.0000 watertight manifold topology and
24-ray AO + UV2 bake across base, detail1, and detail2. Clear opening 12 m wide x 9.4 m tall (checks insist on 11 x 9 m).
Origin at pad centre on ground; +Z faces the plaza, the ball rolls through toward -Z. Class gate / detail.

camp_lockers (+ _detail1, _detail2): the pilot lockers station. Six open-front bays in a shallow arc (radius 30 m,
concave toward +Z), ~22 m wide, in PILOTS order left to right (-X to +X). Each bay features beveled louvered doors,
riveted brass barrel hinges and pull handles, bold pilot livery headers and 3D emblems, stepped turntable plinths,
bolted interior repair rack frames, coiled copper air hoses with gauges, per-pilot hung gear, A-frame timber benches,
and a ribbed pitched awning with iron trusses and hanging bay lamps.
Origin on the ground at the arc's centre line; +Z faces the plaza. Class gate / detail.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/camp/gate_lockers.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _camp as cp

T = cp.T
pk = cp.pk
OPEN_HALF, OPEN_TOP = 5.5, 9.0
PAD_TOP = 0.08


def bx(s, size, center, color, flat=False):
    """A closed watertight box (flat parameter retained for signature compatibility; all 6 faces always emitted)."""
    hx, hy, hz = (v / 2 for v in size)
    cx, cy, cz = center
    pts = [(cx + a * hx, cy + b * hy, cz + c * hz) for a, b, c in
           [(-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)]]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (3, 7, 6, 2), (0, 4, 7, 3), (1, 2, 6, 5)]
    s.add(pts, faces, color)


def stud(s, p, normal, r, h, color, n=4):
    """A small closed bolt head standing out along normal."""
    nv = pk.Vector(normal).normalized()
    pk.tube(s, pk.Vector(p) - nv * 0.01, pk.Vector(p) + nv * h, r, r * 0.85, n, color, caps=(True, True))


class Xf:
    """Draws into a parent surface through a yaw turn and an offset, so a bay is built once in its own frame."""

    def __init__(self, base, origin=(0.0, 0.0, 0.0), yaw=0.0):
        self.base, self.o, self.c, self.s = base, origin, math.cos(yaw), math.sin(yaw)

    def pt(self, p):
        x, y, z = p
        return (self.o[0] + x * self.c + z * self.s, self.o[1] + y, self.o[2] - x * self.s + z * self.c)

    def add(self, verts, faces, color="petrol", colors=None):
        self.base.add([self.pt(v) for v in verts], faces, color, colors)


PX_IN, PW, PD = 6.0, 2.6, 2.4
PCX = PX_IN + PW / 2
Y_HDR0, HDR_H = 9.4, 3.0
Y_HDR1 = Y_HDR0 + HDR_H
HDR_HW, HDR_HZ = 8.9, 1.3
PAD = 12.0
RAIL_Z0, RAIL_LEN = -6.5, 10.0
EMB = (0.0, 11.0)
Z_FRONT = HDR_HZ
TREE_Y = (13.6, 14.8, 16.0)
MARQUEE_Y = 10.05
MARQUEE_X = [sx * (1.6 + 0.9 * j) for sx in (-1, 1) for j in range(7)]
PYLON_BULB_Y = (3.3, 4.2, 6.2, 7.1)


def marquee_points():
    pts = [(x, MARQUEE_Y, Z_FRONT + 0.15) for x in MARQUEE_X]
    for sx in (-1, 1):
        pts += [(sx * PCX, y, PD / 2 + 0.1) for y in PYLON_BULB_Y]
    return pts


def pad_slab(s, color):
    """The closed watertight launch pad: 12 x 12 top, 13 x 13 foot, 8 cm proud, chamfered on all four sides."""
    h, f = PAD / 2, PAD / 2 + 0.5
    pts = [(-f, 0, -f), (f, 0, -f), (f, 0, f), (-f, 0, f), (-h, PAD_TOP, -h), (h, PAD_TOP, -h), (h, PAD_TOP, h), (-h, PAD_TOP, h)]
    s.add(pts, [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], color)


def gate(s):
    pad_slab(s, T["iron"])
    h = PAD / 2
    for sz in (-1, 1):
        bx(s, (PAD - 0.5, 0.018, 0.3), (0, PAD_TOP + 0.009, sz * (h - 0.25)), T["copper"])
    for sx in (-1, 1):
        bx(s, (0.3, 0.018, PAD - 0.5), (sx * (h - 0.25), PAD_TOP + 0.009, 0), T["copper"])
    for x in (-2.9, 2.9):
        bx(s, (0.06, 0.008, PAD - 1.2), (x, PAD_TOP + 0.004, 0), T["iron_hi"])
    for z in (-3.0, 3.0):
        bx(s, (PAD - 1.2, 0.008, 0.06), (0, PAD_TOP + 0.004, z), T["iron_hi"])
    bx(s, (1.8, 0.014, PAD - 1.0), (0, PAD_TOP + 0.007, 0), T["mint_dk"])
    for apex in (3.8, 1.6, -0.6, -2.8):
        for sx in (-1, 1):
            cp.obox(s, (0.5, 0.018, 2.6), (sx * 0.92, PAD_TOP + 0.01, apex + 0.92), T["mint"], yaw=sx * math.pi / 4)
    for sx in (-1, 1):
        for sz in (-1, 1):
            stud(s, (sx * (h - 0.6), PAD_TOP, sz * (h - 0.6)), (0, 1, 0), 0.14, 0.018, T["copper_dk"], 6)
    for sx in (-1, 1):
        cx = sx * PCX
        bx(s, (3.2, 0.9, 3.2), (sx * 7.4, 0.45, 0), T["iron_hi"])
        # Stepped concrete plinth skirt, bolted foot gussets, and launch pad curb rails.
        bx(s, (3.68, 0.34, 3.68), (sx * 7.4, 0.17, 0), T["concrete"])
        pk.strut(s, (sx * 9.05, 0.32, 0.0), (sx * 8.45, 2.35, 0.0), 0.32, 0.42, T["iron"])
        bx(s, (0.34, 0.24, PAD - 0.2), (sx * 6.08, 0.12, 0.0), T["iron_hi"])
        bx(s, (0.20, 0.07, PAD - 0.34), (sx * 6.08, 0.275, 0.0), T["copper"])
        for sz in (-1, 1):
            pk.frustum(s, 0.22, 0.18, 0.0, 0.58, 8, T["iron"], caps=(True, True), at=(sx * 6.08, sz * (h - 0.35)))
            pk.frustum(s, 0.24, 0.24, 0.54, 0.64, 8, T["copper"], caps=(True, True), at=(sx * 6.08, sz * (h - 0.35)))
        bx(s, (PW, Y_HDR0 - 0.9, PD), (cx, 0.9 + (Y_HDR0 - 0.9) / 2, 0), T["petrol"])
        for ax in (-1, 1):
            for az in (-1, 1):
                bx(s, (0.32, Y_HDR0 - 0.96, 0.32), (cx + ax * (PW / 2 - 0.04), 0.9 + (Y_HDR0 - 0.9) / 2, az * (PD / 2 - 0.04)),
                   T["iron"])
        for k, y in enumerate((2.2, 5.2, 8.2)):
            bx(s, (PW + 0.3, 0.45, PD + 0.3), (cx, y, 0), cp.jitter_tone("copper", k + (sx > 0)))
        bx(s, (3.2, 0.5, 2.8), (sx * 7.4, Y_HDR0 - 0.25, 0), T["iron_hi"])
        bx(s, (1.5, 3.4, 0.05), (cx, 4.65, PD / 2 + 0.025), T["petrol_dk"])
    for x, y, z in marquee_points()[14:]:
        pk.disc_z(s, 0, 0.2, z - 0.1, z + 0.12, 6, T["amber"], at=(x, y))
    bx(s, (2 * HDR_HW, HDR_H, 2 * HDR_HZ), (0, Y_HDR0 + HDR_H / 2, 0), T["petrol"])
    bx(s, (2 * HDR_HW + 0.12, 0.35, 2 * HDR_HZ + 0.2), (0, Y_HDR0 + 0.175, 0), T["iron"])
    bx(s, (2 * HDR_HW + 0.4, 0.3, 2 * HDR_HZ + 0.4), (0, Y_HDR1 + 0.15, 0), T["copper"])
    bx(s, (2 * HDR_HW - 0.4, 0.28, 0.16), (0, MARQUEE_Y - 0.05, Z_FRONT + 0.08), T["copper_dk"])
    for sx in (-1, 1):
        bx(s, (6.0, 1.5, 0.1), (sx * 5.2, 11.15, Z_FRONT + 0.05), T["petrol_dk"])
        for k in range(3):
            cp.obox(s, (0.5, 0.5, 0.05), (sx * (3.6 + 1.6 * k), 11.15, Z_FRONT + 0.12), T["amber"], roll=math.pi / 4)
        bx(s, (6.04, 0.1, 0.14), (sx * 5.2, 11.95, Z_FRONT + 0.1), T["copper"])
        bx(s, (6.04, 0.1, 0.14), (sx * 5.2, 10.35, Z_FRONT + 0.1), T["copper"])
    for x, y, z in marquee_points()[:14]:
        pk.disc_z(s, 0, 0.2, z - 0.1, z + 0.12, 6, T["amber"], at=(x, y))
    ex, ey = EMB
    pk.disc_z(s, 0, 1.1, Z_FRONT, Z_FRONT + 0.16, 12, T["copper"], at=EMB)
    for k in range(10):
        a = math.tau * k / 10
        pk.bar_xy(s, (ex - 1.27 * math.sin(a), ey + 1.27 * math.cos(a)), a, 0.4, 0.38, Z_FRONT + 0.01, Z_FRONT + 0.15, T["copper"])
    pk.disc_z(s, 0, 0.8, Z_FRONT + 0.15, Z_FRONT + 0.22, 12, T["petrol"], at=EMB)
    th = math.radians(40)
    for sx in (-1, 1):
        pk.bar_xy(s, (ex + sx * math.sin(th) * 0.5, ey + 0.3 - math.cos(th) * 0.5), -sx * th, 1.0, 0.3,
                  Z_FRONT + 0.21, Z_FRONT + 0.34, T["mint"])
    bx(s, (2.8, 0.3, 1.8), (0, Y_HDR1 + 0.45, 0), T["iron_hi"])
    bx(s, (1.2, 4.2, 1.0), (0, 14.8, 0), T["petrol_dk"])
    for sx in (-1, 1):
        pk.strut(s, (sx * 2.0, Y_HDR1 + 0.5, 0), (sx * 0.5, 14.0, 0), 0.3, 0.3, T["iron"])
    for k, y in enumerate(TREE_Y):
        pk.disc_z(s, 0, 0.55, 0.48, 0.95, 8, T["copper"], at=(0, y))
        pk.disc_z(s, 0, 0.4, 0.93, 1.15, 8, T["mint"] if k == 2 else T["amber"], at=(0, y))
        bx(s, (1.1, 0.12, 0.6), (0, y + 0.64, 1.0), T["iron"])
    pk.frustum(s, 0.58, 0.10, 16.88, 17.7, 8, T["copper"], caps=(True, True), at=(0, 0))
    for sx in (-1, 1):
        pk.frustum(s, 0.55, 0.55, Y_HDR1 + 0.28, Y_HDR1 + 0.8, 8, T["copper"], caps=(True, True), at=(sx * 8.0, 0))
        pk.frustum(s, 0.42, 0.18, Y_HDR1 + 0.78, Y_HDR1 + 1.35, 8, T["amber"], caps=(True, True), at=(sx * 8.0, 0))
    z0, z1 = RAIL_Z0, RAIL_Z0 - RAIL_LEN
    zc = (z0 + z1) / 2
    for sx in (-1, 1):
        bx(s, (0.26, 0.2, RAIL_LEN), (sx * 1.0, 0.1, zc), T["copper_dk"])
        bx(s, (0.1, 0.05, RAIL_LEN - 0.04), (sx * 1.0, 0.225, zc), T["copper"])
    bx(s, (0.5, 0.06, RAIL_LEN), (0, 0.03, zc), T["iron_hi"])
    for k in range(8):
        bx(s, (3.0, 0.1, 0.4), (0, 0.05, z0 - 0.7 - 1.25 * k), cp.jitter_tone("timber", k))
    bx(s, (1.8, 0.3, 2.2), (0, 0.35, z0 - 2.4), T["iron"])
    bx(s, (1.92, 0.1, 2.32), (0, 0.55, z0 - 2.4), T["copper"])
    pk.disc_z(s, 0, 0.18, z0 - 3.56, z0 - 3.4, 6, T["amber"], at=(0, 0.45))
    bx(s, (3.6, 0.8, 0.5), (0, 0.4, z1 - 0.25), T["iron_hi"])
    bx(s, (3.8, 0.2, 0.6), (0, 0.9, z1 - 0.25), T["copper"])


def gate_col(s):
    pad_slab(s, T["iron"])
    for sx in (-1, 1):
        bx(s, (3.2, 0.9, 3.2), (sx * 7.4, 0.45, 0), T["iron"])
        bx(s, (PW, Y_HDR0 - 0.9, PD), (sx * PCX, 0.9 + (Y_HDR0 - 0.9) / 2, 0), T["iron"])
    bx(s, (2 * HDR_HW, HDR_H, 2 * HDR_HZ), (0, Y_HDR0 + HDR_H / 2, 0), T["iron"])


def gate_sockets():
    out = {"launch_trigger": (0.0, 1.0, 0.0), "sign": (0.0, EMB[1], Z_FRONT + 0.05)}
    for k, y in enumerate(TREE_Y):
        out["light_tree_%d" % k] = (0.0, y, 1.0)
    for k, p in enumerate(marquee_points()):
        out["light_marquee_%02d" % k] = p
    return out


def check_open(s):
    for x, y, z in s.verts:
        if abs(x) < OPEN_HALF and abs(z) < 2.0:
            assert not (0.2 < y < OPEN_TOP), ("geometry in the gate opening", (x, y, z))
        if abs(x) < OPEN_HALF and abs(z) < PAD / 2 + 0.4 and y < 3.0:
            assert y <= 0.1 + 1e-6, ("pad rises over 0.1 m", (x, y, z))


def check_gate(s):
    check_open(s)
    lo, hi = cp.bounds(s)
    assert abs(lo[1]) < 1e-6 and hi[1] < 18.5, ("gate height", lo, hi)
    pad_top = max(y for x, y, z in s.verts if abs(x) < OPEN_HALF and abs(z) < PAD / 2 and y < 3.0)
    assert pad_top <= 0.1 + 1e-6, ("pad top", pad_top)


def check_gate_col(s):
    check_open(s)


def gate_detail1(s):
    for sx in (-1, 1):
        for y in (10.5, 11.8):
            for k in range(11):
                stud(s, (sx * (2.4 + 0.58 * k), y, Z_FRONT + 0.1), (0, 0, 1), 0.07, 0.05, T["copper_dk"])
        for y in (2.2, 5.2, 8.2):
            for k in range(5):
                stud(s, (sx * PCX + (k - 2) * 0.5, y, PD / 2 + 0.15), (0, 0, 1), 0.07, 0.06, T["iron_hi"])
        bx(s, (1.0, 0.85, 0.35), (sx * PCX, 1.45, PD / 2 + 0.17), T["iron_hi"])
        pk.disc_z(s, 0, 0.14, PD / 2 + 0.33, PD / 2 + 0.4, 6, T["amber"], at=(sx * PCX, 1.45))
        bx(s, (1.1, 0.08, 0.45), (sx * PCX, 1.92, PD / 2 + 0.2), T["copper_dk"])
    for sx in (-1, 1):
        pk.strut(s, (sx * PCX, 1.0, -PD / 2 - 0.1), (sx * PCX, Y_HDR1 + 0.5, -PD / 2 - 0.1), 0.14, 0.14, T["iron"])
        pk.strut(s, (sx * PCX, Y_HDR1 + 0.55, -PD / 2 - 0.1), (sx * 2.0, Y_HDR1 + 0.55, -0.2), 0.14, 0.14, T["iron"])
        pk.strut(s, (sx * 2.0, Y_HDR1 + 0.55, -0.2), (sx * 0.4, Y_HDR1 + 0.55, -0.2), 0.13, 0.13, T["iron"])
        for k in range(4):
            bx(s, (0.24, 0.24, 0.3), (sx * PCX, 1.8 + 2.0 * k, -PD / 2 - 0.1), T["iron_hi"])
    for k in range(5):
        stud(s, (-0.8 + 0.4 * k, 12.9, 0.95), (0, 0, 1), 0.07, 0.05, T["copper_dk"])
    for k in range(4):
        stud(s, (-1.4 + 0.93 * k, 0.65, RAIL_Z0 - RAIL_LEN - 0.5), (0, 0, 1), 0.08, 0.06, T["copper_dk"])
    for sx in (-1, 1):
        pk.strut(s, (sx * 0.6, 0.12, RAIL_Z0 - 0.2), (sx * 0.6, 0.12, RAIL_Z0 - 1.6), 0.1, 0.06, T["iron"])
        # External pylon steam conduit risers with wall-clamps and upper corner knee-braces.
        px_front = sx * (PCX + 0.95)
        pk.tube(s, (px_front, 0.95, PD / 2 + 0.16), (px_front, 8.95, PD / 2 + 0.16), 0.09, 0.09, 6, T["copper"], caps=(True, True))
        for cy in (2.2, 5.2, 8.2):
            bx(s, (0.32, 0.16, 0.24), (px_front, cy, PD / 2 + 0.14), T["iron_hi"])
        pk.disc_z(s, 0.12, 0.28, PD / 2 + 0.24, PD / 2 + 0.30, 8, T["copper"], at=(px_front, 3.6))
        pk.strut(s, (sx * 8.68, 7.65, 0.0), (sx * 8.85, 9.45, 0.0), 0.22, 0.26, T["iron"])


def gate_detail2(s):
    for sx in (-1, 1):
        for dz in (-0.5, 0.5):
            pk.tube(s, (sx * (PX_IN + PW + 0.15), 1.0, dz), (sx * (PX_IN + PW + 0.15), 8.9, dz), 0.1, 0.1, 6, T["copper_dk"], caps=(True, True))
        for y in (2.2, 5.2, 8.2):
            bx(s, (0.18, 0.2, 1.4), (sx * (PX_IN + PW + 0.15), y, 0), T["copper"])
    pk.tube(s, (-8.4, 9.9, -HDR_HZ - 0.15), (8.4, 9.9, -HDR_HZ - 0.15), 0.1, 0.1, 6, T["copper_dk"], caps=(True, True))
    pk.tube(s, (-8.4, 11.9, -HDR_HZ - 0.15), (8.4, 11.9, -HDR_HZ - 0.15), 0.07, 0.07, 6, T["iron_hi"], caps=(True, True))
    for sx in (-1, 1):
        for k in range(5):
            bx(s, (0.04, 1.5, 0.03), (sx * (2.6 + 1.2 * k), 11.15, Z_FRONT + 0.115), T["iron"])
        for y in (3.7, 6.7):
            bx(s, (PW, 0.05, 0.04), (sx * PCX, y, PD / 2 + 0.05), T["iron"])
        bx(s, (0.05, 8.0, 0.04), (sx * PCX, 5.0, PD / 2 + 0.05), T["iron"])
    for x, y, z in marquee_points()[:14]:
        bx(s, (0.5, 0.05, 0.08), (x, y + 0.24, z + 0.12), T["copper"])
        bx(s, (0.5, 0.05, 0.08), (x, y - 0.24, z + 0.12), T["copper"])
    for y in TREE_Y:
        for sx in (-1, 1):
            bx(s, (0.06, 0.5, 0.5), (sx * 0.57, y, 1.0), T["iron"])
        for dz in (0.72, 1.18):
            bx(s, (1.16, 0.06, 0.06), (0.0, y - 0.42, dz), T["copper_dk"])
    for sx in (-1, 1):
        for k in range(3):
            dx = sx * (3.6 + 1.6 * k)
            cp.obox(s, (0.66, 0.06, 0.09), (dx, 11.49, Z_FRONT + 0.13), T["copper_dk"])
            cp.obox(s, (0.66, 0.06, 0.09), (dx, 10.81, Z_FRONT + 0.13), T["copper_dk"])
    for sx in (-1, 1):
        bx(s, (0.04, 0.012, 11.0), (sx * 4.6, PAD_TOP + 0.006, 0), T["iron_hi"])


ARC_R, SPACING = 30.0, 3.4
BAY_BACK, BAY_FRONT = -1.3, 1.1
DOOR_W, DOOR_ANG = 1.2, math.radians(125)
HINGE = (-1.5, 1.15)
BENCH_Z = 2.45
ROOF_PITCH = 0.16
DOOR_YAW = math.atan2(-math.sin(DOOR_ANG), math.cos(DOOR_ANG))


def bay_frame(s, k):
    th = (k - 2.5) * SPACING / ARC_R
    return Xf(s, (ARC_R * math.sin(th), 0.0, ARC_R * (1 - math.cos(th))), -th)


def door_frame(bay):
    return Xf(bay, (HINGE[0], 0.0, HINGE[1]), DOOR_YAW)


def emblem(d, shape, color, u=0.6, v=2.12):
    """The pilot class shape, raised on the door's visible face (door-frame -Z), framed over a recessed dark badge."""
    bx(d, (0.96, 0.96, 0.028), (u, v, -0.062), T["iron"])
    z0, z1 = -0.125, -0.068
    bar = lambda c, ang, ln, w: pk.bar_xy(d, c, ang, ln, w, z0, z1, color)
    if shape == "ring":
        pk.disc_z(d, 0.25, 0.42, z0, z1, 10, color, at=(u, v))
    elif shape == "chevron":
        th = math.radians(45)
        for sx in (-1, 1):
            bar((u + sx * math.sin(th) * 0.28, v - 0.08 - math.cos(th) * 0.28), -sx * th, 0.66, 0.19)
    elif shape == "burst":
        for ang in (0, 45, 90, 135):
            bar((u, v), math.radians(ang), 0.84, 0.14)
    elif shape == "cross":
        bar((u, v), 0, 0.80, 0.21)
        bar((u, v), math.pi / 2, 0.80, 0.21)
    elif shape == "square":
        for sx in (-1, 1):
            bar((u + sx * 0.31, v), 0, 0.76, 0.13)
            bar((u, v + sx * 0.31), math.pi / 2, 0.48, 0.13)
    elif shape == "lane":
        for sx in (-1, 1):
            bar((u + sx * 0.21, v), 0, 0.84, 0.15)
    else:
        raise ValueError(shape)


def bay_shell(b, k, pid, cname, shape):
    petrol = cp.jitter_tone("petrol", k, 0.04)
    # Stepped concrete-and-iron plinth skirt & heavy side divider walls with copper pilasters.
    bx(b, (3.56, 0.16, 2.52), (0.0, 0.08, -0.10), T["stone_dk"])
    for sx in (-1, 1):
        bx(b, (0.20, 3.84, BAY_FRONT - BAY_BACK), (sx * 1.50, 2.08, (BAY_FRONT + BAY_BACK) / 2), petrol)
        bx(b, (0.26, 3.44, 0.14), (sx * 1.50, 1.88, BAY_FRONT + 0.03), T["copper"])
        bx(b, (0.30, 0.26, 0.30), (sx * 1.50, 0.26, BAY_FRONT + 0.03), T["iron_hi"])
        # Bolted interior steel repair-rack upright rail on each side divider (cross-rails in detail1).
        bx(b, (0.08, 3.10, 0.08), (sx * 1.37, 1.95, 0.15), T["iron"])
    # Back cabinet wall with recessed timber wainscoting & dark workshop panel.
    bx(b, (3.44, 3.88, 0.22), (0.0, 2.06, BAY_BACK + 0.11), petrol)
    bx(b, (2.78, 1.30, 0.06), (0.0, 0.82, BAY_BACK + 0.24), T["timber_dk"])
    bx(b, (2.78, 2.10, 0.06), (0.0, 2.56, BAY_BACK + 0.24), T["concrete_dk"])
    bx(b, (2.82, 0.09, 0.09), (0.0, 1.49, BAY_BACK + 0.26), T["copper_dk"])
    # Upper header bulkhead & bold pilot livery fascia framed in copper.
    bx(b, (3.62, 0.22, 2.84), (0.0, 4.11, -0.10), T["iron_hi"])
    bx(b, (3.22, 0.58, 0.32), (0.0, 3.71, 0.94), T["petrol_dk"])
    bx(b, (3.18, 0.08, 0.08), (0.0, 3.98, 1.12), T["copper"])
    bx(b, (3.18, 0.08, 0.08), (0.0, 3.44, 1.12), T["copper"])
    bx(b, (2.94, 0.32, 0.07), (0.0, 3.71, 1.12), T[cname])

    # Stepped octagonal pilot turntable plinth (watertight closed caps, top surface y = 0.32 exact for locker_<pilot>).
    pk.frustum(b, 0.94, 0.86, 0.0, 0.22, 10, T["iron_hi"], caps=(True, True), at=(0.0, -0.10))
    pk.frustum(b, 0.78, 0.75, 0.21, 0.28, 10, T[cname], caps=(True, True), at=(0.0, -0.10))
    pk.frustum(b, 0.68, 0.68, 0.27, 0.32, 10, T["copper"], caps=(True, True), at=(0.0, -0.10))

    # Heavy timber gear shelf on bolted copper knee-brackets + forged coat hook.
    bx(b, (2.64, 0.11, 0.56), (0.0, 2.72, BAY_BACK + 0.52), T["timber_lt"])
    bx(b, (2.66, 0.09, 0.06), (0.0, 2.72, BAY_BACK + 0.82), T["copper_dk"])
    for sx in (-1, 1):
        pk.strut(b, (sx * 1.02, 2.02, BAY_BACK + 0.22), (sx * 1.02, 2.66, BAY_BACK + 0.74), 0.09, 0.09, T["copper_dk"])
    pk.tube(b, (1.00, 3.12, BAY_BACK + 0.26), (1.00, 3.12, BAY_BACK + 0.56), 0.04, 0.04, 6, T["copper"], caps=(True, True))
    pk.tube(b, (1.00, 3.10, BAY_BACK + 0.56), (1.00, 3.34, BAY_BACK + 0.56), 0.036, 0.036, 6, T["brass"], caps=(True, True))

    # Swung-open beveled louvered locker door with copper frame rails, brass pull handle, and 3D pilot emblem.
    d = door_frame(b)
    bx(d, (DOOR_W, 3.26, 0.10), (DOOR_W / 2, 1.78, 0.0), petrol)
    bx(d, (DOOR_W - 0.22, 2.94, 0.03), (DOOR_W / 2, 1.78, -0.055), T["petrol_dk"])
    for u in (0.055, DOOR_W - 0.055):
        bx(d, (0.09, 3.20, 0.045), (u, 1.78, -0.068), T["copper"])
    for y in (0.22, 3.32):
        bx(d, (DOOR_W - 0.20, 0.09, 0.045), (DOOR_W / 2, y, -0.068), T["copper"])
    # Three slanted ventilation louver slats near the top of the door + lower kickplate louver band.
    for j in range(3):
        cp.obox(d, (DOOR_W - 0.34, 0.085, 0.065), (DOOR_W / 2, 2.86 + j * 0.14, -0.078), T["iron_hi"], pitch=0.38)
    for j in range(2):
        cp.obox(d, (DOOR_W - 0.34, 0.085, 0.065), (DOOR_W / 2, 0.52 + j * 0.14, -0.078), T["iron_hi"], pitch=0.38)
    # Brass D-pull door handle (post top/bottom + grip bar).
    bx(d, (0.07, 0.38, 0.055), (DOOR_W - 0.19, 1.38, -0.13), T["brass"])
    for dy in (-0.15, 0.15):
        bx(d, (0.07, 0.06, 0.08), (DOOR_W - 0.19, 1.38 + dy, -0.08), T["brass_dk"])
    emblem(d, shape, T[cname])

    # Upgraded front crew bench with splayed A-frame iron trestles & twin chamfered timber seat planks.
    for dz in (-0.13, 0.13):
        bx(b, (2.10, 0.11, 0.22), (0.0, 0.56, BENCH_Z + dz), cp.jitter_tone("timber_lt", k + (dz > 0), 0.08))
    for sx in (-1, 1):
        bx(b, (0.14, 0.06, 0.52), (sx * 0.86, 0.03, BENCH_Z), T["iron"])
        for sz in (-1, 1):
            pk.strut(b, (sx * 0.86, 0.05, BENCH_Z + sz * 0.22), (sx * 0.86, 0.50, BENCH_Z + sz * 0.12), 0.08, 0.08, T["iron_hi"])
        bx(b, (0.10, 0.07, 0.44), (sx * 0.86, 0.49, BENCH_Z), T["copper_dk"])
    bx(b, (1.68, 0.06, 0.06), (0.0, 0.24, BENCH_Z), T["iron"])

    # Ribbed pitched awning roof with steel trusses, copper drip bar, and scalloped canvas valance.
    roof_y = lambda z: 4.78 - (z - 0.55) * math.sin(ROOF_PITCH)
    cp.obox(b, (3.62, 0.09, 3.92), (0.0, 4.78, 0.55), cp.jitter_tone("canvas", k, 0.07), pitch=ROOF_PITCH)
    for rx in (-1.35, -0.45, 0.45, 1.35):
        cp.obox(b, (0.12, 0.07, 3.94), (rx, 4.84, 0.55), T["copper_dk"] if abs(rx) > 1.0 else T["canvas_dk"], pitch=ROOF_PITCH)
    zf = 0.55 + 1.95 * math.cos(ROOF_PITCH)
    bx(b, (3.62, 0.36, 0.07), (0.0, roof_y(zf) - 0.24, zf), T["canvas_dk"])
    bx(b, (3.64, 0.08, 0.11), (0.0, roof_y(zf) - 0.04, zf + 0.03), T["copper"])
    for j in range(3):
        cp.obox(b, (0.40, 0.40, 0.055), (-1.18 + 1.18 * j, roof_y(zf) - 0.50, zf), T["canvas_dk"], roll=math.pi / 4)
    for sx in (-1, 1):
        pk.strut(b, (sx * 1.54, 4.18, 0.96), (sx * 1.54, roof_y(2.32) - 0.08, 2.32), 0.11, 0.11, T["iron"])
        pk.strut(b, (sx * 1.54, 3.68, 1.02), (sx * 1.54, roof_y(1.80) - 0.08, 1.80), 0.08, 0.08, T["iron_hi"])


def lockers(s):
    for k, (pid, cname, shape) in enumerate(cp.PILOTS):
        bay_shell(bay_frame(s, k), k, pid, cname, shape)


def lockers_col(s):
    """Seven boxes: the back wall as two three-bay runs, the two end walls, and the benches as two three-bay runs."""
    def sag(half):
        return ARC_R * (1 - math.cos(half / ARC_R))
    for k in (1, 4):
        b = bay_frame(s, k)
        d = 0.2 + sag(5.15) / 2
        bx(b, (10.3, 4.0, d), (0, 2.0, BAY_BACK + d / 2), T["iron"])
        d = 0.5 + sag(4.4)
        bx(b, (8.8, 0.61, d), (0, 0.305, BENCH_Z - 0.25 + d / 2), T["iron"])
    for k, sx in ((0, -1), (5, 1)):
        bx(bay_frame(s, k), (0.2, 4.0, BAY_FRONT - BAY_BACK), (sx * 1.5, 2.0, (BAY_FRONT + BAY_BACK) / 2), T["iron"])


def lockers_sockets():
    out = {}
    for k, (pid, cname, shape) in enumerate(cp.PILOTS):
        out["locker_" + pid] = bay_frame(None, k).pt((0.0, 0.32, -0.1))
    out["interact"] = (0.0, 1.0, 3.4)
    return out


def check_lockers(s):
    lo, hi = cp.bounds(s)
    assert hi[0] - lo[0] <= 24.0 and hi[2] - lo[2] <= 6.0 and hi[1] <= 6.0 and lo[1] > -1e-6, ("lockers footprint", lo, hi)


def lockers_detail1(s):
    """Riveted brass barrel hinges, brass hasps & padlocks, back louver vents, header rivet rows, and hanging bay lamps."""
    for k, (pid, cname, shape) in enumerate(cp.PILOTS):
        b = bay_frame(s, k)
        # Back wall ventilation louvers + mounting frame + interior side repair-rack horizontal rails.
        bx(b, (1.56, 0.64, 0.04), (0.0, 3.30, BAY_BACK + 0.27), T["iron_hi"])
        for j in range(4):
            cp.obox(b, (1.42, 0.075, 0.06), (0.0, 3.09 + 0.14 * j, BAY_BACK + 0.31), T["iron"], pitch=0.35)
        for sx in (-1, 1):
            for ry in (1.15, 2.15, 3.15):
                bx(b, (0.07, 0.08, 1.75), (sx * 1.37, ry, -0.15), T["iron_hi"])
        # Heavy riveted brass barrel hinges (3 per door) + padlock & hasp.
        d = door_frame(b)
        for y in (0.62, 1.78, 2.94):
            pk.frustum(d, 0.065, 0.065, y - 0.16, y + 0.16, 8, T["brass"], caps=(True, True), at=(0.01, -0.04))
            bx(d, (0.24, 0.20, 0.03), (0.14, y, -0.065), T["brass_dk"])
        # Brass latch plate & padlock body.
        bx(d, (0.20, 0.22, 0.045), (DOOR_W - 0.18, 1.06, -0.085), T["brass_dk"])
        bx(d, (0.18, 0.20, 0.095), (DOOR_W - 0.18, 0.94, -0.12), T["brass"])
        bx(d, (0.09, 0.12, 0.055), (DOOR_W - 0.18, 1.09, -0.12), T["iron_hi"])
        # Header fascia copper rivets + side pilaster bolts.
        for j in range(6):
            stud(b, (-1.25 + 0.50 * j, 3.71, 1.15), (0, 0, 1), 0.055, 0.045, T["brass"])
        for ry in (0.95, 1.85, 2.75):
            stud(b, (1.50, ry, BAY_FRONT + 0.10), (0, 0, 1), 0.05, 0.04, T["copper_dk"])
        # Compact hooded hanging bay workshop lamp under the awning front overhang.
        pk.tube(b, (0.0, 4.46, 1.78), (0.0, 4.18, 1.78), 0.028, 0.028, 6, T["iron"], caps=(True, True))
        pk.frustum(b, 0.24, 0.08, 4.04, 4.20, 8, T["copper"], caps=(True, True), at=(0.0, 1.78))
        cp.lamp(b, 0.0, 3.96, 1.78, 0.11, "glass_warm")


def lockers_detail2(s):
    """Coiled copper air hoses + pressure gauges on bay repair racks, per-pilot personal gear, toolboxes, and livery tags."""
    for k, (pid, cname, shape) in enumerate(cp.PILOTS):
        b = bay_frame(s, k)
        z = BAY_BACK + 0.62
        # Coiled copper air hose + wall-mounted brass pressure gauge on each bay's left repair rack.
        pk.disc_z(b, 0.16, 0.26, BAY_BACK + 0.32, BAY_BACK + 0.44, 10, T["copper"], at=(-0.92, 1.92))
        pk.disc_z(b, 0.12, 0.22, BAY_BACK + 0.42, BAY_BACK + 0.50, 10, T["copper_hi"], at=(-0.92, 1.92))
        pk.tube(b, (-1.12, 1.92, BAY_BACK + 0.36), (-1.28, 1.48, BAY_BACK + 0.42), 0.036, 0.036, 6, T["copper_dk"], caps=(True, True))
        pk.tube(b, (-1.28, 1.48, BAY_BACK + 0.42), (-1.24, 1.24, BAY_BACK + 0.46), 0.048, 0.030, 6, T["brass"], caps=(True, True))
        # Wall pressure gauge dial above hose coil.
        pk.disc_z(b, 0.0, 0.14, BAY_BACK + 0.28, BAY_BACK + 0.35, 8, T["brass_dk"], at=(-0.92, 2.34))
        pk.disc_z(b, 0.0, 0.10, BAY_BACK + 0.34, BAY_BACK + 0.38, 8, T["parchment"], at=(-0.92, 2.34))

        # Distinct per-pilot gear hung on right coat hook.
        if k == 0:  # Sable: mint pilot helmet + dark visor.
            pk.frustum(b, 0.24, 0.16, 2.66, 3.00, 8, T[cname], caps=(True, True), at=(1.00, z + 0.08))
            bx(b, (0.30, 0.12, 0.10), (1.00, 2.78, z + 0.24), T["iron"])
            bx(b, (0.04, 0.36, 0.04), (1.00, 3.10, z - 0.02), T["iron_hi"])
        elif k == 1:  # Rivet: forged copper-and-iron wrench + leather rivet pouch.
            bx(b, (0.10, 0.82, 0.05), (1.00, 2.68, z - 0.08), T["iron_hi"])
            bx(b, (0.32, 0.15, 0.06), (1.00, 3.12, z - 0.08), T["copper"])
            bx(b, (0.28, 0.24, 0.12), (0.66, 2.86, z - 0.06), T["timber"])
        elif k == 2:  # Kest: layered amber flight scarf + brass buckle.
            bx(b, (0.18, 0.86, 0.06), (1.00, 2.78, z - 0.08), T["amber"])
            bx(b, (0.24, 0.12, 0.07), (1.00, 2.34, z - 0.08), T["canvas_dk"])
            bx(b, (0.16, 0.10, 0.08), (1.00, 2.98, z - 0.06), T["brass"])
        elif k == 3:  # Tarn: twin-lens copper-rimmed welder goggles + work strap.
            for dx in (-0.16, 0.16):
                pk.disc_z(b, 0.0, 0.14, z - 0.14, z - 0.06, 8, T["copper"], at=(1.00 + dx, 2.92))
                pk.disc_z(b, 0.0, 0.09, z - 0.07, z - 0.03, 8, T["glass_warm"], at=(1.00 + dx, 2.92))
            bx(b, (0.08, 0.05, 0.05), (1.00, 2.92, z - 0.10), T["copper_dk"])
            bx(b, (0.54, 0.05, 0.05), (1.00, 2.92, z - 0.17), T["timber_lt"])
        elif k == 4:  # Tally: brass-clipped requisition ledger board + spare ink tin.
            bx(b, (0.50, 0.66, 0.045), (1.00, 2.80, z - 0.08), T["ledger"])
            bx(b, (0.24, 0.09, 0.07), (1.00, 3.12, z - 0.07), T["brass"])
            bx(b, (0.36, 0.05, 0.025), (1.00, 2.86, z - 0.05), T["petrol_dk"])
        else:  # Remembered Cannon: forged antique mallet + ancient-bronze sight ring.
            bx(b, (0.09, 0.72, 0.055), (1.00, 2.74, z - 0.08), T["timber"])
            bx(b, (0.42, 0.24, 0.10), (1.00, 3.12, z - 0.08), T["iron_hi"])
            pk.disc_z(b, 0.10, 0.18, z - 0.12, z - 0.05, 8, T["ancient"], at=(0.56, 2.96))

        # Shelf salvage toolbox & spare oil canister on left side of shelf.
        bx(b, (0.54, 0.26, 0.34), (-0.72, 2.91, BAY_BACK + 0.54), T["oxide"] if k % 2 == 0 else T["petrol_lt"])
        bx(b, (0.22, 0.06, 0.06), (-0.72, 3.07, BAY_BACK + 0.54), T["copper"])
        pk.frustum(b, 0.11, 0.09, 2.78, 3.08, 8, T["copper_hi"], caps=(True, True), at=(-0.18, BAY_BACK + 0.56))

        # Header corner livery badges & bay number seal.
        cp.obox(b, (0.28, 0.28, 0.035), (-1.02, 3.71, 1.18), T["bone"], roll=math.pi / 4)
        cp.obox(b, (0.28, 0.28, 0.035), (1.02, 3.71, 1.18), T["bone"], roll=math.pi / 4 * (1 + (k % 2)))
        pk.disc_z(b, 0.0, 0.14, 1.14, 1.19, 8, T["brass"], at=(0.0, 3.71))


def main():
    args = cp.options()
    base_g = cp.surface("camp_launch_gate", gate)
    base_l = cp.surface("camp_lockers", lockers)
    for nm, fn in (("camp_launch_gate_detail1", gate_detail1), ("camp_launch_gate_detail2", gate_detail2)):
        sh = cp.surface(nm, fn)
        check_open(sh)
        cp.inside(sh, base_g)
    for nm, fn in (("camp_lockers_detail1", lockers_detail1), ("camp_lockers_detail2", lockers_detail2)):
        cp.inside(cp.surface(nm, fn), base_l)
    cp.export("camp_launch_gate", gate, "gate", args, col=gate_col, sockets=gate_sockets(), check=check_gate)
    cp.export("camp_launch_gate_detail1", gate_detail1, "detail", args, check=check_open)
    cp.export("camp_launch_gate_detail2", gate_detail2, "detail", args, check=check_open)
    cp.export("camp_lockers", lockers, "gate", args, col=lockers_col, sockets=lockers_sockets(), check=check_lockers)
    cp.export("camp_lockers_detail1", lockers_detail1, "detail", args)
    cp.export("camp_lockers_detail2", lockers_detail2, "detail", args)


if __name__ == "__main__":
    main()
