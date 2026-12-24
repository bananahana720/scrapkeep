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
    # Inner telescoping beam lengthened +0.6 m at rest (rest reach = 5.40 m!) so the handle clears
    # the shut bell waist by ~0.39 m. Slides another +1.60 m along +X to reach 7.0 m on the offer.
    p = Part("ArmExt")
    beam = gbox_rot(p, "hot_steel", (3.65, 0.42, 0.54), (3.52, 0.0, 0.0), (0, 0, 0), pc.C_IRON_WORN)
    pc.paint_faces(p, beam, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f: (
        mix3(pc.C_IRON_WORN, pc.C_OIL, 0.34 if gx < 4.1 else 0.08)
    ))
    # Twin forged clevis tip ears gripping the hanger pivot pin at exact (5.40, 0.0, 0.0)
    for sz in (-0.30, 0.30):
        ear = gbox_rot(p, "hot_steel", (0.50, 0.56, 0.16), (5.36, -0.02, sz), (0, 0, 0), pc.C_PUMP_IRON_DK)
        _paint_arm_iron(p, ear, pc.C_PUMP_IRON_DK)
    # Big bronze hinge pin protruding both sides with hex nut + flat washer on BOTH ends!
    pin = gcyl_rot(p, "hot_steel", 0.14, 0.14, 1.24, (5.40, 0.0, 0.0), (math.pi * 0.5, 0.0, 0.0), pc.C_IRON_WORN, segs=12)
    p.paint(pin, "hot_steel", pc.C_IRON_WORN)
    for side in (-1.0, 1.0):
        washer = gcyl_rot(p, "hot_steel", 0.22, 0.22, 0.05, (5.40, 0.0, side * 0.44), (math.pi * 0.5, 0.0, 0.0), pc.C_BRASS, segs=12)
        p.paint(washer, "hot_steel", pc.C_BRASS)
        nut = gcyl_rot(p, "hot_steel", 0.19, 0.19, 0.12, (5.40, 0.0, side * 0.52), (math.pi * 0.5, 0.0, 0.0), pc.C_IRON_WORN, segs=6)
        p.paint(nut, "hot_steel", pc.C_IRON_WORN)
    # Bright scraped steel/bronze slide wear strips along top/bottom of telescoping beam
    for sy in (-0.22, 0.22):
        st = gbox_rot(p, "hot_steel", (3.00, 0.04, 0.14), (3.55, sy, 0.0), (0, 0, 0), pc.C_BRASS)
        p.paint(st, "hot_steel", mix3(pc.C_BRASS, pc.C_IRON_WORN, 0.45))
    return pc.finish_pump(p, (0.0, 0.0, 0.0), parent=arm_obj)


def _add_hanger(ext_obj):
    # Separate end hanger, exact 2.5 m high, pivot at its TOP (5.40, 0.0, 0.0) in ArmExt frame!
    # Beefed 1.6x thickness (cheek straps 0.20 m thick vs old 0.12 m) wrapping the outer upper rim
    # of the yellow handle ring (centre at world Y = 6.0 -> hanger local Y = -2.50, outer R = 2.36 m).
    # Keeps the Ø3.1 clear opening 100% OPEN and unobstructed.
    p = Part("Hanger")
    # Upper forged clevis knuckle wrapping the pin at (5.40, 0.0, 0.0)
    kn = gpipe_shell(p, "hot_steel", [
        (0.15, -0.26), (0.34, -0.26), (0.34, 0.26), (0.15, 0.26),
    ], segs=16, loc_g=(5.40, 0.0, 0.0), rot_g=(math.pi * 0.5, 0.0, 0.0), color=pc.C_PUMP_IRON_DK)
    _paint_arm_iron(p, kn, pc.C_PUMP_IRON_DK)

    # Twin heavy yoke cheeks (1.6x thickness) stepping straight down to handle saddle
    for sz in (-0.46, 0.46):
        ear = gbox_rot(p, "hot_steel", (0.58, 0.48, 0.20), (5.40, -0.14, sz), (0, 0, 0), pc.C_PUMP_IRON_DK)
        _paint_arm_iron(p, ear, pc.C_PUMP_IRON_DK)
    # Bolted upper saddle bridge resting right across handle crown
    bridge = gbox_rot(p, "hot_steel", (0.82, 0.28, 1.14), (5.40, -0.06, 0.0), (0, 0, 0), pc.C_PUMP_IRON)
    _paint_arm_iron(p, bridge, pc.C_PUMP_IRON)
    for sz in (-0.57, 0.57):
        hex_bolt(p, "hot_steel", (5.40, -0.06, sz), (0, 0, 1 if sz > 0 else -1),
                 r=0.065, h=0.06, color=pc.C_IRON_WORN)

    # Two beefy curved steel crescent strap arms (0.20 m = 1.6x thickness!) hugging outside handle rim
    r_yoke = 2.42
    for side in (-1.0, 1.0):
        steps = 8
        pts_a = []
        for i in range(steps + 1):
            deg = 82.0 * (1.0 - i / steps)
            rad = math.radians(deg)
            hx = 5.40 + side * r_yoke * math.cos(rad)
            hy = -2.50 + r_yoke * math.sin(rad)
            pts_a.append((hx, hy, 0.0))
        for i in range(len(pts_a) - 1):
            p0, p1 = pts_a[i], pts_a[i + 1]
            for sz in (-0.46, 0.46):
                seg = gbeam(p, "hot_steel", (p0[0], p0[1], sz), (p1[0], p1[1], sz), 0.20, pc.C_PUMP_IRON_DK)
                _paint_arm_iron(p, seg, pc.C_PUMP_IRON_DK)
        # End clamp pad hugging snug onto side hook crest (hanger local Y = -2.38, overlaps R=2.36!)
        end_x = 5.40 + side * 2.40
        pad = gbox_rot(p, "hot_steel", (0.34, 0.42, 1.12), (end_x, -2.38, 0.0), (0, 0, 0), pc.C_PUMP_IRON_DK)
        _paint_arm_iron(p, pad, pc.C_PUMP_IRON_DK)
        for sz in (-0.30, 0.30):
            hex_bolt(p, "hot_steel", (end_x + side * 0.17, -2.38, sz), (side, 0, 0),
                     r=0.06, h=0.06, color=pc.C_IRON_WORN)
        tab = gbox_rot(p, "hot_steel", (0.28, 0.24, 0.90), (5.40 + side * 2.34, -2.38, 0.0), (0, 0, 0), pc.C_PUMP_IRON_DK)
        _paint_arm_iron(p, tab, pc.C_PUMP_IRON_DK)

    _add_shield(p)
    return pc.finish_pump(p, (5.40, 0.0, 0.0), parent=ext_obj)


def _add_shield(p):
    # A dark round shield behind the yellow ring. Ring on dark on cream reads as an eye from 40 m,
    # and as a thin edge once the hanger has turned away.
    centre = (5.40, -2.50, -0.62)
    turn = (math.pi * 0.5, 0.0, 0.0)
    disc = gpipe_shell(p, "hot_steel", [
        (0.05, -0.10), (2.62, -0.10), (2.78, 0.02), (2.78, 0.16), (2.62, 0.20), (2.50, 0.08), (0.05, 0.08),
    ], segs=40, loc_g=centre, rot_g=turn, color=pc.C_OIL)
    p.paint(disc, "hot_steel", mix3(pc.C_OIL, pc.C_PUMP_IRON_DK, 0.35))
    hub = gpipe_shell(p, "hot_steel", [
        (0.05, 0.06), (0.62, 0.06), (0.52, 0.34), (0.05, 0.42),
    ], segs=20, loc_g=centre, rot_g=turn, color=pc.C_IRON_WORN)
    p.paint(hub, "hot_steel", pc.C_IRON_WORN)
    for k in range(6):
        a = math.tau * k / 6.0
        x, y = math.cos(a), math.sin(a)
        arm = gbeam(p, "hot_steel", (5.40 + x * 0.55, -2.50 + y * 0.55, -0.56),
                    (5.40 + x * 2.52, -2.50 + y * 2.52, -0.56), 0.13, pc.C_PUMP_IRON_DK)
        _paint_arm_iron(p, arm, pc.C_PUMP_IRON_DK)
    _add_shield_back(p, centre, turn)


def _add_shield_back(p, centre, turn):
    # A player close by sees the back as often as the front. A worn rim, spokes and hub say there too that it is a wheel,
    # in grey as well. No yellow and no cream: nothing on this side can be hooked.
    rim = gpipe_shell(p, "hot_steel", [
        (2.30, -0.10), (2.34, -0.19), (2.58, -0.19), (2.64, -0.09),
    ], segs=40, loc_g=centre, rot_g=turn, color=pc.C_IRON_WORN)
    p.paint(rim, "hot_steel", pc.C_IRON_WORN)
    hub = gpipe_shell(p, "hot_steel", [
        (0.72, -0.10), (0.64, -0.24), (0.40, -0.30), (0.05, -0.30),
    ], segs=20, loc_g=centre, rot_g=turn, color=pc.C_IRON_WORN)
    p.paint(hub, "hot_steel", pc.C_IRON_WORN)
    for k in range(6):
        a = math.tau * k / 6.0
        x, y = math.cos(a), math.sin(a)
        spoke = gbeam(p, "hot_steel", (5.40 + x * 0.60, -2.50 + y * 0.60, -0.76),
                      (5.40 + x * 2.36, -2.50 + y * 2.36, -0.76), 0.16, pc.C_IRON_WORN)
        p.paint(spoke, "hot_steel", pc.C_IRON_WORN)


def build():
    pc.setup_pump_slots()
    root = common.empty("flume_pump_arm")
    arm = _add_arm_base(root)
    ext = _add_arm_ext(arm)
    _add_hanger(ext)
    pc.export_pump(root, "flume_pump_arm", max_tris=12000, max_draws=4)


if __name__ == "__main__":
    build()
