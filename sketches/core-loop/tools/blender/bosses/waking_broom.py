"""The Waking boss — Sweeping Broom & Discharge Chute: waking_broom.glb, waking_chute.glb.

Exact envelope from review-waking/step2/models.md (matching arena_waking_sieve.gd):
  - waking_broom.glb : origin at central rotation hub (0,0,0), spins around +Y.
      - Hub Ø4.9 m (collar ring Ø5.4 m)
      - Two 10 m main cast spars + telescoping steel/brass guide arms reaching r=27 m
      - Knuckle Ø3.6 m at (0, 1.65, 9.1) (`Clutch` child node, spins around +Y)
      - Timber brush head 18 m long (z=9..27 m) x 1.5 m wide x 1.15 m high (World 2 `timber_strut`)
      - 24 spring-steel tines (1.22 m tall on 0.75 m centres, raking forward/down)
  - waking_chute.glb : 11 m wide x 6 m deep discharge chute on +Z (tilted -0.38 rad).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/bosses/waking_broom.py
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

C_MINT = (0.50, 0.72, 0.65)
C_MINT_DK = (0.34, 0.50, 0.45)
C_CAST = (0.48, 0.49, 0.50)
C_OIL = (0.24, 0.22, 0.20)
C_BARE = (0.86, 0.88, 0.90)
C_BRASS = (0.82, 0.62, 0.36)
C_RUST = (0.58, 0.30, 0.18)


def mcyl(p, slot, r1, r2, depth, segs, at, rot=(0.0, 0.0, 0.0), color=None):
    return p.cyl(slot, r1, r2, depth, segs=segs, loc=g(*at), rot=rot, color=color)


def mbox(p, slot, size, at, g_rot=(0.0, 0.0, 0.0), color=None):
    return p.box(slot, (size[0], size[2], size[1]), loc=g(*at), rot=(g_rot[0], -g_rot[2], g_rot[1]), color=color)


def _slots():
    common.reset()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.62, "metal": 0.56}
    common.SLOTS["timber"] = {"vc": True, "rough": 0.86, "metal": 0.06}
    common.SLOTS["lamp"] = {"color": "ff8a34", "emit": 2.2, "rough": 0.20}


def build_broom():
    _slots()
    root = common.empty("WakingBroom")
    steel = Part("BroomSteel")
    wood = Part("BroomTimber")

    # Central hub Ø4.9 m + heavy collar ring Ø5.4 m
    mcyl(steel, "steel", 2.45, 2.38, 1.32, 18, (0.0, 0.66, 0.0), color=C_CAST)
    w2.ring_g(steel, "steel", 2.42, 2.74, 0.38, segs=24, at=(0.0, 1.12, 0.0), color=C_BRASS)
    mcyl(steel, "steel", 1.15, 1.05, 0.44, 6, (0.0, 1.44, 0.0), color=C_BARE)

    # Two 10 m main spars + telescoping outer guide arms (z=0..27 m)
    for sx in (-1.0, 1.0):
        cbox(steel, "steel", (0.74, 0.96, 10.0), (sx * 0.68, 1.18, 4.55), C_MINT if sx < 0 else C_CAST, ch=0.04)
        cbox(steel, "steel", (0.42, 0.54, 17.9), (sx * 0.72, 1.30, 18.0), C_BRASS, ch=0.025)
        # Bolted spar end caps
        cbox(steel, "steel", (0.86, 1.06, 0.44), (sx * 0.68, 1.18, 9.40), C_OIL, ch=0.02)

    # Cross-ties bridging both telescoping arms solidly
    for tz in (4.5, 12.0, 18.0, 24.0):
        cbox(steel, "steel", (1.85, 0.34, 0.52), (0.0, 1.32, tz), C_OIL, ch=0.02)

    # Heavy timber brush beam (18 m long along Z: z=9..27 m, 1.5 m wide x 1.15 m high)
    cbox(wood, "timber", (1.50, 1.15, 18.0), (0.0, 0.68, 18.0), w2.C_TIMBER, ch=0.04)
    # 6 cast-iron clamping straps wrapping timber brush beam
    for i in range(6):
        sz = 10.3 + i * 3.0
        cbox(steel, "steel", (1.82, 1.24, 0.30), (0.0, 0.72, sz), C_RUST if i % 2 else C_OIL, ch=0.02)

    # 24 spring-steel tines (1.22 m tall on 0.75 m centres, pitched forward/sideways -0.41 rad)
    for i in range(24):
        tz = 9.35 + i * 0.75
        mbox(steel, "steel", (0.28, 1.22, 0.40), (0.84, 0.64, tz), (0.0, 0.0, -0.41), color=C_BARE if i % 2 == 0 else C_CAST)

    bmesh.ops.recalc_face_normals(steel.bm, faces=steel.bm.faces[:])
    bmesh.ops.recalc_face_normals(wood.bm, faces=wood.bm.faces[:])
    steel.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    wood.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    # Separate rotating Clutch knuckle Ø3.6 m at (0, 1.65, 9.1), spins around +Y
    ck = Part("Clutch")
    ckl = Part("ClutchLamp")
    mcyl(ck, "steel", 1.80, 1.72, 1.24, 14, (0.0, 1.65, 9.1), color=C_OIL)
    w2.ring_g(ckl, "lamp", 1.12, 1.38, 0.22, segs=20, at=(0.0, 2.30, 9.1))
    mcyl(ck, "steel", 0.78, 0.72, 0.56, 6, (0.0, 2.52, 9.1), color=C_BARE)
    bmesh.ops.recalc_face_normals(ck.bm, faces=ck.bm.faces[:])
    bmesh.ops.recalc_face_normals(ckl.bm, faces=ckl.bm.faces[:])
    ck_obj = ck.to_object(origin=g(0.0, 1.65, 9.1), parent=root)
    ckl.to_object(origin=g(0.0, 1.65, 9.1), parent=ck_obj)

    dst = os.path.join(common.MODELS, "bosses", "waking_broom.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_broom: {common.tri_total(root)} tris")


def build_chute():
    """11 m wide x 6 m deep discharge chute (origin center at base y=0, tilted -0.38 rad)."""
    _slots()
    root = common.empty("WakingChute")
    steel = Part("ChuteSteel")
    for i in range(-3, 4):
        mbox(steel, "steel", (1.47, 0.34, 6.0), (1.5 * i, 1.15, 0.0), (-0.38, 0.0, 0.0), color=C_BARE if i % 2 == 0 else C_CAST)
    for sx in (-1.0, 1.0):
        mbox(steel, "steel", (0.46, 1.22, 6.05), (5.4 * sx, 1.55, 0.0), (-0.38, 0.0, 0.0), color=C_BRASS)
    # Cross-beams tying all 7 chute bars together cleanly underneath
    for bz in (-1.9, 0.0, 1.9):
        by = 0.80 - bz * math.sin(-0.38)
        cbox(steel, "steel", (11.1, 0.32, 0.48), (0.0, by, bz), C_OIL, ch=0.02)
    bmesh.ops.recalc_face_normals(steel.bm, faces=steel.bm.faces[:])
    steel.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    dst = os.path.join(common.MODELS, "bosses", "waking_chute.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_chute: {common.tri_total(root)} tris")


if __name__ == "__main__":
    build_broom()
    build_chute()
