"""Brindle's foundry: fd_scooter.glb (getaway scooter, core ~3.0 x 2.0 x 4.2 m).

A stolen child's kick-scooter grown huge for Admiral Brindle's phase-4 escape:
  - `Body`   : stamped running board, tubular gooseneck steering column & wide handlebars,
               rear heel-brake fender, two welded rocket bottles (one on each side) with
               brass valves & flared nozzles, sprung arm mounting seat, deck cross-frame
  - `Seat`   : tractor pan seat on sprung steel arm at EXACT (-2.75, 3.03, 1.2)
  - `Wheel_F`: fat front treaded wheel (rotates around local Z)
  - `Wheel_R`: fat rear treaded wheel (rotates around local Z)
  - `Pennant`: 5.6 m brass mast with forked amber admiral pennants at EXACT (1.55, 1.65, 1.2)
  - `Case_1` : round brass-bound salvage case (1.5 across, 2.2 long) at EXACT (-1.55, 0.45, 0.48)
  - `Case_2` : round brass-bound salvage case (1.5 across, 2.2 long) at EXACT (+1.55, 0.45, 0.48)

All node coordinates match src/boss/brindle_works.gd `fit_scooter()`!
Budget: <= 9,000 tris, per-node draws.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/fd_scooter.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _foundry_common as fc  # noqa: E402
from _foundry_common import Part, cbox, gbox_rot, gcyl, gcyl_rot, gbeam, g, gpipe_shell, gtorus, gtube, hex_bolt  # noqa: E402
import common  # noqa: E402

WHEEL_R = 0.68
WHEEL_W = 0.56
AXLE_Y = WHEEL_R


def _add_wheel(root, name, wz):
    p = Part(name)
    # Fat treaded child's scooter tire blown up huge (scooter rides along -Z; wheel axis along local X!)
    gpipe_shell(p, "sluice_iron", [
        (0.18, -WHEEL_W * 0.50), (WHEEL_R * 0.88, -WHEEL_W * 0.50),
        (WHEEL_R, -WHEEL_W * 0.36), (WHEEL_R, WHEEL_W * 0.36),
        (WHEEL_R * 0.88, WHEEL_W * 0.50), (0.18, WHEEL_W * 0.50),
    ], segs=18, loc_g=(0.0, AXLE_Y, wz), rot_g=(0.0, 0.0, math.pi * 0.5), color=fc.C_IRON_DK)
    # Chunky tread lugs around tire outer perimeter
    for k in range(12):
        a = math.tau * k / 12.0
        ty = AXLE_Y + math.cos(a) * (WHEEL_R + 0.02)
        tz = wz + math.sin(a) * (WHEEL_R + 0.02)
        gbox_rot(p, "sluice_iron", (WHEEL_W * 0.72, 0.08, 0.14), (0.0, ty, tz), (a, 0.0, 0.0), fc.C_SOOT)
    # Stamped painted brass dish rim + axle cap nut
    gcyl_rot(p, "sluice_iron", 0.38, 0.38, WHEEL_W + 0.06, (0.0, AXLE_Y, wz), (0.0, 0.0, math.pi * 0.5), fc.C_BRASS, segs=12)
    gcyl_rot(p, "sluice_iron", 0.16, 0.16, WHEEL_W + 0.18, (0.0, AXLE_Y, wz), (0.0, 0.0, math.pi * 0.5), fc.C_IRON_BRIGHT, segs=8)
    for sx in (-1.0, 1.0):
        for k in range(5):
            a = math.tau * k / 5.0
            hex_bolt(p, "sluice_iron", (sx * (WHEEL_W * 0.5 + 0.04), AXLE_Y + math.cos(a) * 0.27, wz + math.sin(a) * 0.27),
                     (sx, 0, 0), r=0.036, h=0.04, color=fc.C_IRON_DK)
    fc.finish_foundry(p, (0.0, AXLE_Y, wz), parent=root, rust_amt=0.10)


def _add_body(root):
    p = Part("Body")
    # Heavy stamped steel running board deck aligned along -Z forward (1.56 wide X, 3.85 long Z)
    # Leaves Case_1 (-1.55, 0.45, 0.48) and Case_2 (+1.55, 0.45, 0.48) completely CLEAR as outboard saddlebags!
    cbox(p, "teal_paint", (1.58, 0.28, 3.72), (0.0, 0.58, 0.0), fc.C_TEAL, ch=0.05)
    # Rolled steel kick-deck grip strips across top surface
    for gz in (-1.20, -0.60, 0.0, 0.60, 1.20):
        cbox(p, "sluice_iron", (1.36, 0.06, 0.14), (0.0, 0.74, gz), fc.C_IRON_DK, ch=0.01)
    # Painted yellow-orange child-scooter racing stripe down center
    cbox(p, "signal_orange", (0.42, 0.05, 3.20), (0.0, 0.73, 0.0), fc.C_SIGN_YELLOW)

    # Rear fork arms cradling Wheel_R at (0.0, AXLE_Y, +1.76) + curved heel-brake fender!
    for sx in (-1.0, 1.0):
        gbeam(p, "sluice_iron", (sx * 0.44, 0.56, 1.12), (sx * 0.42, AXLE_Y, 1.76), 0.14, fc.C_IRON_DK)
    gpipe_shell(p, "teal_paint", [
        (WHEEL_R + 0.09, -0.34), (WHEEL_R + 0.18, -0.34),
        (WHEEL_R + 0.18, 0.34), (WHEEL_R + 0.09, 0.34),
    ], segs=10, a0=math.radians(30), a1=math.radians(155),
        loc_g=(0.0, AXLE_Y, 1.76), rot_g=(0.0, 0.0, math.pi * 0.5), color=fc.C_DOOR_RUST)

    # Front gooseneck curve + tall steering column + wide handlebars (facing -Z)!
    gtube(p, "sluice_iron", [
        (0.0, 0.60, -1.24), (0.0, 0.76, -1.68), (0.0, 1.24, -1.84), (0.0, 1.98, -1.58), (0.0, 2.52, -1.36),
    ], 0.14, segs=8, color=fc.C_IRON)
    # Front fork legs gripping Wheel_F at (0.0, AXLE_Y, -1.76)
    for sx in (-1.0, 1.0):
        gbeam(p, "sluice_iron", (sx * 0.34, 1.38, -1.64), (sx * 0.42, AXLE_Y, -1.76), 0.13, fc.C_IRON_DK)
    # Wide bent steel handlebars with red grips & stolen bicycle bell!
    gtube(p, "sluice_iron", [
        (-1.04, 2.58, -1.18), (-0.62, 2.52, -1.34), (0.0, 2.52, -1.36),
        (0.62, 2.52, -1.34), (1.04, 2.58, -1.18),
    ], 0.075, segs=8, color=fc.C_IRON_BRIGHT)
    for sx in (-1.0, 1.0):
        gcyl_rot(p, "signal_orange", 0.095, 0.095, 0.34, (sx * 1.06, 2.58, -1.16), (0.0, sx * 0.18, math.pi * 0.5), fc.C_SIGN_RUST, segs=8)
    # Stolen brass handlebar bell
    gcyl(p, "sluice_iron", 0.11, 0.06, 0.10, (-0.44, 2.66, -1.34), fc.C_BRASS, segs=10)

    # TWO ROCKET BOTTLES bolted cleanly outboard on front flanks (x = ±1.06, z = -0.92, forward of Case_1/Case_2!)
    for sx in (-1.0, 1.0):
        rx = sx * 1.06
        for rz in (-1.34, -0.82):
            cbox(p, "sluice_iron", (0.56, 0.24, 0.14), (sx * 0.78, 0.62, rz), fc.C_IRON_DK, ch=0.015)
            gtorus(p, "sluice_iron", 0.29, 0.036, segs_major=12, segs_minor=5,
                   loc_g=(rx, 0.76, rz), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_IRON_DK)
        # Welded oxygen/propane rocket cylinder aiming exhaust aft (+Z)
        gpipe_shell(p, "signal_orange", [
            (0.04, -0.68), (0.26, -0.54), (0.26, 0.52),
            (0.21, 0.70), (0.10, 0.80), (0.04, 0.80),
        ], segs=12, loc_g=(rx, 0.76, -1.08), rot_g=(-math.pi * 0.5, 0.0, 0.0), color=fc.C_DOOR_RUST)
        # Flared soot-blackened rocket nozzle aiming aft (+Z)!
        gpipe_shell(p, "sluice_iron", [
            (0.11, -0.66), (0.24, -1.02), (0.20, -1.02), (0.09, -0.66),
        ], segs=12, loc_g=(rx, 0.76, -0.78), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_SOOT)
        # Cream warning stripe band + brass valve stem & wheel on front nose (-Z)
        gcyl_rot(p, "signal_orange", 0.272, 0.272, 0.14, (rx, 0.76, -1.26), (math.pi * 0.5, 0.0, 0.0), fc.C_SIGN_WHITE, segs=12)
        gcyl_rot(p, "sluice_iron", 0.045, 0.045, 0.24, (rx, 0.76, -1.86), (math.pi * 0.5, 0.0, 0.0), fc.C_IRON_DK, segs=8)
        gcyl_rot(p, "sluice_iron", 0.10, 0.10, 0.08, (rx, 0.76, -1.96), (math.pi * 0.5, 0.0, 0.0), fc.C_BRASS, segs=8)

    # Heavy chassis tie crossbeam reaching x=±1.55 at z=+0.48 supporting Case_1/Case_2, Seat arm, & Pennant mast!
    cbox(p, "sluice_iron", (3.68, 0.24, 0.56), (0.0, 0.45, 0.48), fc.C_IRON_DK, ch=0.025)
    # Side longitudinal spar linking Seat base & Pennant collar at z=+1.20
    cbox(p, "sluice_iron", (3.55, 0.20, 0.34), (0.0, 0.46, 1.20), fc.C_IRON_DK, ch=0.02)
    gbeam(p, "sluice_iron", (-1.10, 0.45, 0.48), (-1.10, 0.45, 1.20), 0.18, fc.C_IRON_DK)
    gbeam(p, "sluice_iron", (1.10, 0.45, 0.48), (1.10, 0.45, 1.20), 0.18, fc.C_IRON_DK)
    # Sprung steel seat arm rising from deck (-0.38, 0.48, 1.2) straight up to Seat pivot (-2.75, 3.03, 1.2)!
    gbeam(p, "sluice_iron", (-0.38, 0.48, 1.20), (-2.75, 2.95, 1.20), 0.24, fc.C_IRON_DK)
    # Coil spring wraps along mid-span of the sprung arm
    for k in range(5):
        t = 0.36 + k * 0.08
        sx = -0.38 + (-2.75 + 0.38) * t
        sy = 0.48 + (2.95 - 0.48) * t
        gtorus(p, "sluice_iron", 0.21, 0.042, segs_major=10, segs_minor=5,
               loc_g=(sx, sy, 1.20), rot_g=(0.0, 0.0, 0.74), color=fc.C_BRASS_DK)

    # Pennant mast base socket collar seated cleanly on Body at (1.55, 0.52..0.92, 1.20)
    gcyl(p, "sluice_iron", 0.26, 0.22, 0.56, (1.55, 0.72, 1.20), fc.C_IRON_DK, segs=10)

    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, rust_amt=0.14)


def _add_seat(root):
    """Stolen tractor pan seat + oxblood pad at EXACT (-2.75, 3.03, 1.2)."""
    sx, sy, sz = -2.75, 3.03, 1.20
    p = Part("Seat")
    # Under-seat bracket boss connecting cleanly onto the sprung arm tip
    cbox(p, "sluice_iron", (0.86, 0.22, 0.76), (sx, sy - 0.16, sz), fc.C_IRON_DK, ch=0.02)
    # Dish-curved tractor pan seat (3.26 x 0.46 x 2.0 matching brindle_works.gd footprint scaled to scooter)
    cbox(p, "sluice_iron", (2.68, 0.18, 1.72), (sx, sy, sz), fc.C_BRASS_DK, ch=0.06)
    # Raised backrest lip & side bolsters
    cbox(p, "sluice_iron", (0.24, 0.48, 1.66), (sx - 1.22, sy + 0.20, sz), fc.C_BRASS, ch=0.04)
    # Worn oxblood seat cushion pad
    cbox(p, "teal_paint", (2.18, 0.16, 1.38), (sx + 0.08, sy + 0.14, sz), fc.C_LEATHER, ch=0.05)
    fc.finish_foundry(p, (sx, sy, sz), parent=root, rust_amt=0.10)


def _add_pennant(root):
    """5.6 m brass mast with forked amber admiral pennants at EXACT (1.55, 1.65, 1.2)."""
    mx, my, mz = 1.55, 1.65, 1.20
    p = Part("Pennant")
    # Tapered 5.6 m pole starting at y = 0.75 (inside Body collar!) rising up to y = 6.35 m (5.6 m tall!)
    gcyl(p, "sluice_iron", 0.115, 0.048, 5.60, (mx, 3.55, mz), fc.C_BRASS, segs=10)
    # Brass finial knob on top
    p.uv("sluice_iron", 0.14, u=8, v=6, loc=g(mx, 6.40, mz), color=fc.C_BRASS)
    # Twin brass mounting collar rings
    for ry in (5.00, 5.95):
        gcyl(p, "sluice_iron", 0.12, 0.12, 0.09, (mx, ry, mz), fc.C_IRON_DK, segs=8)
    # Twin forked swallowtail amber Admiral pennant flags fluttering aft (+Z)
    for k, (fy, flen, tilt_y) in enumerate(((5.82, 2.35, -0.05), (5.16, 1.95, 0.06))):
        pts = [
            (mx, fy + 0.24),
            (mx, fy - 0.24),
            (mx - flen, fy - 0.28 + tilt_y),
            (mx - flen * 0.74, fy + tilt_y),
            (mx - flen, fy + 0.28 + tilt_y),
        ]
        fc.gprism_z(p, "signal_orange", pts, mz - 0.04, mz + 0.04, color=fc.C_PENNANT)
        # Painted crimson stripe across hoist end
        gbox_rot(p, "signal_orange", (0.28, 0.44, 0.10), (mx - 0.26, fy, mz), (0.0, 0.0, 0.0), fc.C_SIGN_RUST)
    fc.finish_foundry(p, (mx, my, mz), parent=root, weather=False)


def _add_case(root, name, cx):
    """Round brass-bound salvage case (1.5 m across, 2.2 m long) at EXACT (cx, 0.45, 0.48)."""
    cy, cz = 0.45, 0.48
    p = Part(name)
    # Riveted cylindrical salvage drum running along Z (length 2.20 m, diameter 1.50 m = radius 0.75 m)
    gpipe_shell(p, "sluice_iron", [
        (0.05, -1.10), (0.64, -1.10), (0.75, -0.96),
        (0.75, 0.96), (0.64, 1.10), (0.05, 1.10),
    ], segs=16, loc_g=(cx, cy, cz), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_BRASS_DK)
    # 3 heavy forged iron hoop straps + brass padlock hasp
    for hz in (-0.72, 0.0, 0.72):
        gcyl_rot(p, "sluice_iron", 0.79, 0.79, 0.14, (cx, cy, cz + hz), (math.pi * 0.5, 0.0, 0.0), fc.C_IRON_DK, segs=16)
    cbox(p, "sluice_iron", (0.24, 0.42, 0.24), (cx, cy + 0.12, cz + 1.12), fc.C_BRASS, ch=0.02)
    # End carry bar
    gtube(p, "sluice_iron", [
        (cx - 0.30, cy - 0.05, cz - 1.12), (cx - 0.30, cy - 0.05, cz - 1.24),
        (cx + 0.30, cy - 0.05, cz - 1.24), (cx + 0.30, cy - 0.05, cz - 1.12),
    ], 0.04, segs=6, color=fc.C_IRON_BRIGHT)
    fc.finish_foundry(p, (cx, cy, cz), parent=root, rust_amt=0.14)


def build():
    fc.setup_foundry_slots()
    root = common.empty("fd_scooter")
    _add_body(root)
    _add_wheel(root, "Wheel_F", -1.76)
    _add_wheel(root, "Wheel_R", 1.76)
    _add_seat(root)
    _add_pennant(root)
    _add_case(root, "Case_1", -1.55)
    _add_case(root, "Case_2", 1.55)
    fc.export_foundry(root, "fd_scooter", max_tris=9000, max_draws=20)


if __name__ == "__main__":
    build()
