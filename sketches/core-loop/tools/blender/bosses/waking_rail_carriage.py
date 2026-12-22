"""The Waking boss — Gantry Rail Carriage: waking_rail_carriage.glb.

Replaces the boxy WakingHatchBody stand-ins on the outer gantry rail (6 carriages at R34).
Same mine-sorter machine family as waking_eye_head (cast iron, worn mint-green plates,
rust edges, oiled joints, bare steel wheel flanges):
  - Origin at carriage rail midpoint (matches face=(0, 6.1, 0) in arena_waking_machine.gd)
  - +Z faces inward toward the arena center (matching rotated yoke local frame!)
  - Two flanged wheel bogies clamping upper (y=+2.6) and lower (y=-2.7) gantry rails
  - Folded articulated maintenance arm tucked across the lower chassis
  - Narrow horizontal shuttered work-lamp slit (`CarriageLamp`, dark when resting — NO round eye, NO pupil!)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/bosses/waking_rail_carriage.py
"""
import math
import os
import sys

import bmesh

HERE = os.path.dirname(os.path.abspath(__file__))
W2_DIR = os.path.normpath(os.path.join(HERE, "..", "world_two"))
for _d in (W2_DIR, os.path.dirname(HERE)):
    if _d not in sys.path:
        sys.path.insert(0, _d)
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam, g  # noqa: E402
import common  # noqa: E402

C_MINT = (0.48, 0.68, 0.61)
C_MINT_DK = (0.31, 0.44, 0.40)
C_CAST = (0.44, 0.45, 0.47)
C_OIL = (0.21, 0.20, 0.19)
C_BARE = (0.82, 0.84, 0.86)
C_RUST = (0.52, 0.28, 0.18)


def mcyl(p, slot, r1, r2, depth, segs, at, rot=(0.0, 0.0, 0.0), color=None):
    return p.cyl(slot, r1, r2, depth, segs=segs, loc=g(*at), rot=rot, color=color)


def mbox(p, slot, size, at, g_rot=(0.0, 0.0, 0.0), color=None):
    b_rot = (g_rot[0], -g_rot[2], g_rot[1])
    return p.box(slot, (size[0], size[2], size[1]), loc=g(*at), rot=b_rot, color=color)


def main():
    common.reset()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.64, "metal": 0.54}
    common.SLOTS["lamp"] = {"color": "c97a28", "emit": 0.8, "rough": 0.24}

    root = common.empty("WakingRailCarriage")
    body = Part("CarriageBody")
    lamp = Part("CarriageLamp")

    # 1. Main riveted steel gantry saddle spanning upper (+2.6) & lower (-2.7) rails
    cbox(body, "steel", (5.80, 4.90, 2.50), (0.0, -0.05, 0.10), C_CAST, ch=0.07)
    # Worn mint-green side shrouds & rusted edge straps
    for sx in (-1.0, 1.0):
        cbox(body, "steel", (1.20, 3.85, 2.75), (sx * 2.55, 0.0, 0.22), C_MINT_DK, ch=0.05)
        mbox(body, "steel", (0.45, 5.15, 2.20), (sx * 3.12, -0.05, 0.10), (0.0, 0.0, sx * 0.09), color=C_RUST)
        for ry in (-1.6, 0.0, 1.6):
            bx = sx * (3.12 - ry * 0.085)
            w2.hex_bolt(body, "steel", (bx, ry, 0.72), (sx, 0, 0), r=0.11, h=0.34, color=C_BARE)
    # Front sloped plate (+Z inward face toward arena)
    mbox(body, "steel", (4.70, 3.35, 1.05), (0.0, 0.10, 1.55), (-0.10, 0.0, 0.0), color=C_MINT)
    # Upper overhanging brow lip protecting the shuttered lamp slit
    mbox(body, "steel", (5.10, 0.55, 1.45), (0.0, 1.45, 1.85), (0.14, 0.0, 0.0), color=C_OIL)
    # Bolt rows flanking front panel
    for bx in (-1.85, -0.92, 0.92, 1.85):
        for by in (-1.15, 1.15):
            w2.hex_bolt(body, "steel", (bx, by, 2.04), (0, 0, 1), r=0.10, h=0.12, color=C_BARE)

    # 2. Twin flanged steel wheel bogies clamping upper (y=+2.6) & lower (y=-2.7) gantry rails
    for ry in (-2.70, 2.60):
        # Cross axle beam tying wheels into main saddle
        cbox(body, "steel", (6.50, 0.85, 2.10), (0.0, ry, -0.35), C_OIL, ch=0.05)
        for sx in (-1.0, 1.0):
            # Support bracket down/up from saddle into axle housing
            gbeam(body, "steel", (sx * 2.25, ry * 0.55, 0.0), (sx * 2.25, ry, -0.35), 0.78, C_CAST)
            # Flanged steel rail wheel + inner hub
            mcyl(body, "steel", 0.92, 0.92, 0.65, 16, (sx * 2.45, ry, -0.60), rot=(math.pi / 2, 0, 0), color=C_BARE)
            mcyl(body, "steel", 1.10, 1.10, 0.16, 16, (sx * 2.45, ry, -0.24), rot=(math.pi / 2, 0, 0), color=C_OIL)
            mcyl(body, "steel", 1.10, 1.10, 0.16, 16, (sx * 2.45, ry, -0.96), rot=(math.pi / 2, 0, 0), color=C_OIL)
            w2.hex_bolt(body, "steel", (sx * 2.45, ry, 0.06), (0, 0, 1), r=0.22, h=0.14, color=C_CAST)

    # 3. Folded articulated maintenance arm tucked across lower front chassis
    # Hinge knuckle left -> upper link diagonally across -> elbow knuckle right -> folded claw under sill
    gbeam(body, "steel", (-2.15, -1.65, 1.50), (1.35, -1.95, 2.05), 0.62, C_CAST)
    mcyl(body, "steel", 0.52, 0.52, 0.88, 12, (-2.15, -1.65, 1.50), rot=(math.pi / 2, 0, 0), color=C_OIL)
    mcyl(body, "steel", 0.46, 0.46, 0.82, 12, (1.35, -1.95, 2.05), rot=(math.pi / 2, 0, 0), color=C_RUST)
    gbeam(body, "steel", (1.35, -1.95, 2.05), (-0.85, -2.55, 2.25), 0.48, C_BARE)
    cbox(body, "steel", (1.10, 0.52, 0.72), (-1.15, -2.60, 2.25), C_OIL, ch=0.04)
    # Curved slack hydraulic hose looping side flank -> arm knuckle
    w2.cable_tube(body, "steel", [
        (-2.65, 0.55, 1.15),
        (-3.25, -0.25, 1.45),
        (-2.95, -1.15, 1.65),
        (-2.20, -1.60, 1.55),
    ], r=0.12, segs=6, color=C_OIL)

    # 4. Narrow shuttered horizontal lamp slit (NO round eye, NO pupil, dark shutter bars!)
    cbox(body, "steel", (3.65, 0.88, 0.38), (0.0, 0.62, 2.05), C_OIL, ch=0.03)
    cbox(lamp, "lamp", (3.20, 0.24, 0.14), (0.0, 0.62, 2.20), (0.68, 0.40, 0.14), ch=0.01)
    # Louvred shutter slats partially veiling the slit so it reads as a shut industrial beacon
    for sy in (0.48, 0.76):
        cbox(body, "steel", (3.55, 0.16, 0.18), (0.0, sy, 2.26), C_CAST, ch=0.015)
    for ox in (-1.10, 0.0, 1.10):
        cbox(body, "steel", (0.14, 0.76, 0.20), (ox, 0.62, 2.25), C_OIL, ch=0.01)

    bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
    bmesh.ops.recalc_face_normals(lamp.bm, faces=lamp.bm.faces[:])
    body.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    lamp.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    dst = os.path.join(common.MODELS, "bosses", "waking_rail_carriage.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_rail_carriage: {common.tri_total(root)} tris")


if __name__ == "__main__":
    main()
