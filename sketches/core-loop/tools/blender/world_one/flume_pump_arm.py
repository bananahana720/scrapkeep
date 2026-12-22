"""Flume Warden Pump — Piece 2a: flume_pump_arm.glb.

Exact measurements (Godot Y-up, root pin at (0, 0, 0) -> placed at (0, 8.5, 0) in world):
  - Arm: 4.8 x 0.65 x 0.8, projects along +X, yaw on the column.
  - ArmExt: telescoping inner section that retracts inside the arm collar at rest and reaches
    7.0 m on the offer (translate local +X by up to +2.2 m).
  - Hanger: separate end hanger 2.5 m high, pivot at its top (placed at (4.80, 0, 0) at rest
    so the yellow handle's centre sits at world Y = 8.5 - 2.5 = 6.0 m!).
  - NO yellow anywhere on Arm, ArmExt, or Hanger — yellow belongs solely to the handle ring.

Three draw calls sharing one material (`hot_steel`).
Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_pump_arm.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_pump_common as pc  # noqa: E402
from _flume_pump_common import (  # noqa: E402
    Part, gbox_rot, gcyl_rot, gpipe_shell, gbeam, hex_bolt, hn, mix3,
)
import common  # noqa: E402


def _paint_arm_iron(p, faces, base=pc.C_PUMP_IRON):
    pc.paint_faces(p, faces, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f: (
        mix3(mix3(base, pc.C_RUST, 0.22 if ny < -0.25 else 0.04),
             pc.C_OIL, 0.20 if (gy < -0.15 and gx > 2.2) else 0.0)
        if ny < 0.65 else mix3(base, pc.C_PUMP_IRON_LT, 0.16)
    ))


def _add_arm_base(root):
    p = Part("Arm")

    # Heavy split-ring slewing collar wrapping the Ø2.4 column at (0, 0, 0)
    col = gpipe_shell(p, "hot_steel", [
        (1.16, -0.52),
        (1.50, -0.52),
        (1.50, -0.36),
        (1.42, -0.30),
        (1.42, 0.30),
        (1.50, 0.36),
        (1.50, 0.52),
        (1.16, 0.52),
    ], segs=24, color=pc.C_PUMP_IRON_DK)
    _paint_arm_iron(p, col, pc.C_PUMP_IRON_DK)
    for k in range(12):
        a = math.tau * k / 12.0
        for sy in (-0.42, 0.42):
            hex_bolt(p, "hot_steel", (math.cos(a) * 1.50, sy, math.sin(a) * 1.50),
                     (math.cos(a), 0.0, math.sin(a)), r=0.05, h=0.06, color=pc.C_IRON_WORN)

    # Outer flanged hollow box-boom housing projecting +X from x=1.22 to x=4.68 (0.65 high x 0.80 deep)
    # Build top, bottom, and twin side cheeks so interior stays open for telescoping ArmExt!
    top = gbox_rot(p, "hot_steel", (3.46, 0.10, 0.80), (2.95, 0.275, 0.0), (0, 0, 0), pc.C_PUMP_IRON_LT)
    bot = gbox_rot(p, "hot_steel", (3.46, 0.10, 0.80), (2.95, -0.275, 0.0), (0, 0, 0), pc.C_PUMP_IRON_DK)
    side_n = gbox_rot(p, "hot_steel", (3.46, 0.48, 0.10), (2.95, 0.0, -0.35), (0, 0, 0), pc.C_PUMP_IRON)
    side_s = gbox_rot(p, "hot_steel", (3.46, 0.48, 0.10), (2.95, 0.0, 0.35), (0, 0, 0), pc.C_PUMP_IRON)
    for slab in (top, bot, side_n, side_s):
        _paint_arm_iron(p, slab, pc.C_PUMP_IRON_LT if slab is top else pc.C_PUMP_IRON)

    # Diagonal stiffening gussets bracing boom root to slewing collar
    for sz in (-0.34, 0.34):
        g_top = gbeam(p, "hot_steel", (1.28, 0.50, sz), (2.15, 0.30, sz), 0.14, pc.C_PUMP_IRON_DK)
        g_bot = gbeam(p, "hot_steel", (1.28, -0.50, sz), (2.15, -0.30, sz), 0.14, pc.C_PUMP_IRON_DK)
        _paint_arm_iron(p, g_top + g_bot, pc.C_PUMP_IRON_DK)
        # Side vertical stiffening ribs along outer sleeve
        for rx in (1.75, 2.55, 3.35, 4.10):
            rib = gbox_rot(p, "hot_steel", (0.12, 0.62, 0.08), (rx, 0.0, sz * 1.15), (0, 0, 0), pc.C_PUMP_IRON_LT)
            _paint_arm_iron(p, rib, pc.C_PUMP_IRON_LT)
            hex_bolt(p, "hot_steel", (rx, 0.20, sz * 1.26), (0, 0, 1 if sz > 0 else -1),
                     r=0.04, h=0.05, color=pc.C_IRON_WORN)
            hex_bolt(p, "hot_steel", (rx, -0.20, sz * 1.26), (0, 0, 1 if sz > 0 else -1),
                     r=0.04, h=0.05, color=pc.C_IRON_WORN)

    # Bronze wiper seal collar at outer mouth (x=4.56..4.74)
    for slab_cfg in (
        ((0.20, 0.11, 0.84), (4.62, 0.28, 0.0)),
        ((0.20, 0.11, 0.84), (4.62, -0.28, 0.0)),
        ((0.20, 0.56, 0.11), (4.62, 0.0, -0.37)),
        ((0.20, 0.56, 0.11), (4.62, 0.0, 0.37)),
    ):
        wp = gbox_rot(p, "hot_steel", slab_cfg[0], slab_cfg[1], (0, 0, 0), pc.C_BRASS_DK)
        p.paint(wp, "hot_steel", mix3(pc.C_BRASS_DK, pc.C_OIL, 0.22))

    # Underslung cast oil/grease reservoir cylinder tucked near collar root
    cyl = gcyl_rot(p, "hot_steel", 0.16, 0.16, 1.55, (2.25, -0.44, 0.0), (0, 0, math.pi * 0.5), pc.C_PUMP_IRON_DK, segs=10)
    _paint_arm_iron(p, cyl, pc.C_PUMP_IRON_DK)
    return pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)


def _add_arm_ext(arm_obj):
    # Inner telescoping beam sliding along +X up to +2.2 m (total reach 4.8 + 2.2 = 7.0 m!)
    p = Part("ArmExt")
    beam = gbox_rot(p, "hot_steel", (3.20, 0.42, 0.54), (3.15, 0.0, 0.0), (0, 0, 0), pc.C_IRON_WORN)
    pc.paint_faces(p, beam, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f: (
        mix3(pc.C_IRON_WORN, pc.C_OIL, 0.30 if gx < 3.6 else 0.08)
    ))
    # Twin forged clevis tip ears gripping the hanger pivot pin at exact (4.80, 0.0, 0.0)
    for sz in (-0.28, 0.28):
        ear = gbox_rot(p, "hot_steel", (0.46, 0.52, 0.14), (4.76, -0.02, sz), (0, 0, 0), pc.C_PUMP_IRON_DK)
        _paint_arm_iron(p, ear, pc.C_PUMP_IRON_DK)
    # Big bronze hinge pin at (4.80, 0.0, 0.0)
    pin = gcyl_rot(p, "hot_steel", 0.15, 0.15, 0.86, (4.80, 0.0, 0.0), (math.pi * 0.5, 0.0, 0.0), pc.C_BRASS_HOT, segs=12)
    p.paint(pin, "hot_steel", pc.C_BRASS_HOT)
    # Bright brass slide wear strips along top/sides of telescoping beam
    for sy in (-0.22, 0.22):
        st = gbox_rot(p, "hot_steel", (2.60, 0.04, 0.14), (3.15, sy, 0.0), (0, 0, 0), pc.C_BRASS)
        p.paint(st, "hot_steel", mix3(pc.C_BRASS, pc.C_IRON_WORN, 0.35))
    return pc.finish_pump(p, (0.0, 0.0, 0.0), parent=arm_obj)


def _add_hanger(ext_obj):
    # Separate end hanger, exact 2.5 m high, pivot at its TOP (4.80, 0.0, 0.0) in ArmExt frame!
    # Built as a forged twin-arm curved crescent yoke hugging the TOP outer rim of the yellow
    # handle ring (centre at world Y = 6.0 -> hanger local Y = -2.50, outer R = 2.36 m).
    # Keeps the Ø3.1 clear opening 100% OPEN and unobstructed — NO ugly plug in the hole!
    p = Part("Hanger")
    # Upper forged clevis knuckle wrapping the bronze pin at (4.80, 0.0, 0.0)
    kn = gpipe_shell(p, "hot_steel", [
        (0.16, -0.22), (0.32, -0.22), (0.32, 0.22), (0.16, 0.22),
    ], segs=16, loc_g=(4.80, 0.0, 0.0), rot_g=(math.pi * 0.5, 0.0, 0.0), color=pc.C_PUMP_IRON_DK)
    _paint_arm_iron(p, kn, pc.C_PUMP_IRON_DK)

    # Twin vertical yoke cheeks stepping straight down to the top saddle of the handle ring
    for sz in (-0.44, 0.44):
        ear = gbox_rot(p, "hot_steel", (0.48, 0.44, 0.12), (4.80, -0.14, sz), (0, 0, 0), pc.C_PUMP_IRON_DK)
        _paint_arm_iron(p, ear, pc.C_PUMP_IRON_DK)
    # Bolted upper saddle bridge resting right across the handle crown (hanger local Y = -0.10)
    bridge = gbox_rot(p, "hot_steel", (0.72, 0.22, 1.02), (4.80, -0.06, 0.0), (0, 0, 0), pc.C_PUMP_IRON)
    _paint_arm_iron(p, bridge, pc.C_PUMP_IRON)
    for sz in (-0.51, 0.51):
        hex_bolt(p, "hot_steel", (4.80, -0.06, sz), (0, 0, 1 if sz > 0 else -1),
                 r=0.055, h=0.05, color=pc.C_IRON_WORN)

    # Two curved steel crescent strap arms hugging the UPPER outer shoulder of the handle ring
    # down to local Y = -2.50 (exact 2.5 m hanger height!). Inside of ring stays completely open!
    r_yoke = 2.40
    for side in (-1.0, 1.0):
        steps = 8
        pts_a = []
        for i in range(steps + 1):
            deg = 82.0 * (1.0 - i / steps)
            rad = math.radians(deg)
            hx = 4.80 + side * r_yoke * math.cos(rad)
            hy = -2.50 + r_yoke * math.sin(rad)
            pts_a.append((hx, hy, 0.0))
        for i in range(len(pts_a) - 1):
            p0, p1 = pts_a[i], pts_a[i + 1]
            # Heavy front/back twin iron strap cheeks hugging cleanly outside handle Z (±0.405)
            for sz in (-0.43, 0.43):
                seg = gbeam(p, "hot_steel", (p0[0], p0[1], sz), (p1[0], p1[1], sz), 0.12, pc.C_PUMP_IRON_DK)
                _paint_arm_iron(p, seg, pc.C_PUMP_IRON_DK)
        # End clamp pad hugging snug onto the side hook crest (hanger local Y = -2.38, overlaps R=2.36!)
        end_x = 4.80 + side * 2.38
        pad = gbox_rot(p, "hot_steel", (0.28, 0.36, 0.98), (end_x, -2.38, 0.0), (0, 0, 0), pc.C_PUMP_IRON_DK)
        _paint_arm_iron(p, pad, pc.C_PUMP_IRON_DK)
        for sz in (-0.49, 0.49):
            hex_bolt(p, "hot_steel", (end_x + side * 0.14, -2.38, sz * 0.6), (side, 0, 0),
                     r=0.05, h=0.05, color=pc.C_IRON_WORN)
        # Small inner radial gusset tab tying yoke strap directly onto handle rim (no floating gap!)
        tab = gbox_rot(p, "hot_steel", (0.24, 0.20, 0.84), (4.80 + side * 2.33, -2.38, 0.0), (0, 0, 0), pc.C_PUMP_IRON_DK)
        _paint_arm_iron(p, tab, pc.C_PUMP_IRON_DK)

    return pc.finish_pump(p, (4.80, 0.0, 0.0), parent=ext_obj)


def build():
    pc.setup_pump_slots()
    root = common.empty("flume_pump_arm")
    arm = _add_arm_base(root)
    ext = _add_arm_ext(arm)
    _add_hanger(ext)
    pc.export_pump(root, "flume_pump_arm", max_tris=12000, max_draws=4)


if __name__ == "__main__":
    build()
