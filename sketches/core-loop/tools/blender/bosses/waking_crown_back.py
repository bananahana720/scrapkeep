"""The Waking boss — Crown & Moving Back: waking_crown_back.glb.

Exact envelope from review-waking/step2/models.md (matching arena_waking_sieve.gd):
  - Shell    : armoured drum Ø15 m below floor line (y=-3.6..0.15), 3 hot rings at r=4.4, 5.6, 6.9,
               16 overlapping cast-iron scales (1.54 x 0.65 x 5.6) pitched 0.26 rad with hot rivet studs.
  - Crown    : Ø8 m cast collar hub + stepped cap boss (Ø4.6 at y=+1.43) + hot ring (r=1.4) + hex nut (Ø1.52).
  - Tooth_0..Tooth_11 : 1.17 x 2.24 x 1.10 m sorting hammer teeth at radius 3.25 m (free to rattle!).
  - Pin_0..Pin_11     : Ø0.78 m crisp pale bare-steel hex bolt caps at radius 4.35 m (free to rattle!).

World 2 surfaces ONLY: `steel` (nb3_w2_quarry_iron with vertex-colored worn mint-green, rust, oil,
bare polished steel) and `lamp` (bright glowing rings & hot studs).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/bosses/waking_crown_back.py
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
W2_DIR = os.path.normpath(os.path.join(HERE, "..", "world_two"))
for _d in (W2_DIR, os.path.dirname(HERE)):
    if _d not in sys.path:
        sys.path.insert(0, _d)
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam, g  # noqa: E402
import common  # noqa: E402


def mcyl(p, slot, r1, r2, depth, segs, at, rot=(0.0, 0.0, 0.0), color=None):
    return p.cyl(slot, r1, r2, depth, segs=segs, loc=g(*at), rot=rot, color=color)


def mbox(p, slot, size, at, g_rot=(0.0, 0.0, 0.0), color=None):
    b_rot = (g_rot[0], -g_rot[2], g_rot[1])
    return p.box(slot, (size[0], size[2], size[1]), loc=g(*at), rot=b_rot, color=color)

C_MINT = (0.50, 0.72, 0.65)
C_MINT_DK = (0.34, 0.50, 0.45)
C_CAST = (0.48, 0.49, 0.50)
C_OIL = (0.24, 0.22, 0.20)
C_BARE = (0.88, 0.90, 0.92)        # clear light steel on caps & hit targets!
C_GOLD_CAP = (0.94, 0.80, 0.46)    # crisp warm brass-steel hex cap readability
C_RUST = (0.58, 0.30, 0.18)


def setup_waking_slots():
    common.reset()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.62, "metal": 0.56}
    common.SLOTS["lamp"] = {"color": "ff8a34", "emit": 2.4, "rough": 0.20}


def _build_shell(root):
    """Armoured drum Ø15 m, 3 hot rings (r=4.4, 5.6, 6.9), 16 overlapping scales."""
    p = Part("Shell")
    lamp = Part("ShellLamp")

    # Armoured cast-iron flywheel drum Ø15 m (recessed slightly so all 16 full overlapping scales read clearly!)
    mcyl(p, "steel", 7.35, 7.50, 3.10, 24, (0.0, -1.78, 0.0), color=C_CAST)
    mcyl(p, "steel", 7.50, 7.15, 0.56, 24, (0.0, -0.14, 0.0), color=C_OIL)
    w2.ring_g(p, "steel", 6.80, 7.62, 0.36, segs=24, at=(0.0, -0.16, 0.0), color=C_MINT_DK)

    # Three hot glowing sorting rings at radii 4.4, 5.6, 6.9 seated solidly into drum!
    for r in (4.4, 5.6, 6.9):
        w2.ring_g(lamp, "lamp", r - 0.14, r + 0.14, 0.32, segs=32, at=(0.0, 0.18, 0.0))

    # 16 overlapping beveled cast-iron scales (1.54 x 0.65 x 5.6 m) pitched 0.26 rad
    for i in range(16):
        a = math.tau * i / 16.0
        sx, sz = math.sin(a), math.cos(a)
        col = C_MINT if i % 4 == 0 else (C_RUST if i % 4 == 2 else C_CAST)
        mbox(p, "steel", (1.54, 0.56, 5.60), (sx * 5.4, 0.04, sz * 5.4), (0.26, a, 0.0), color=col)
        mbox(p, "steel", (0.48, 0.18, 5.30), (sx * 5.4, 0.34, sz * 5.4), (0.26, a, 0.0), color=C_BARE)
        mcyl(lamp, "lamp", 0.30, 0.24, 0.28, 8, (sx * 5.3, 0.44, sz * 5.3))
        tx, tz = math.cos(a), -math.sin(a)
        for s in (-0.54, 0.54):
            w2.hex_bolt(p, "steel", (sx * 6.45 + tx * s, 0.16, sz * 6.45 + tz * s), (0, 1, 0), r=0.10, h=0.28, color=C_BARE)

    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    shell_obj = p.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    bmesh.ops.recalc_face_normals(lamp.bm, faces=lamp.bm.faces[:])
    lamp.to_object(origin=g(0.0, 0.0, 0.0), parent=shell_obj)


def _build_crown(root):
    """Crown Ø8 m hub + stepped cap boss (Ø4.6 at y=+1.43) + hot ring (r=1.4) + clear light hex nut (Ø1.52)."""
    p = Part("Crown")
    lamp = Part("CrownLamp")

    # Outer Ø8 m cast collar hub housing the 12 captive teeth + radial webs linking central boss
    w2.ring_g(p, "steel", 2.75, 4.02, 0.88, segs=24, at=(0.0, 0.52, 0.0), color=C_CAST)
    w2.ring_g(p, "steel", 3.65, 4.18, 0.34, segs=24, at=(0.0, 0.90, 0.0), color=C_MINT)
    # Central stepped cap boss (Ø4.6 m at y=1.43 m) seated down solidly into Shell at y=0.0!
    mcyl(p, "steel", 2.95, 2.35, 1.38, 18, (0.0, 0.72, 0.0), color=C_OIL)
    mcyl(p, "steel", 2.28, 2.02, 0.68, 6, (0.0, 1.62, 0.0), color=C_CAST)
    # Hot brass/amber ring at r=1.4 m seated firmly on cap boss top
    w2.ring_g(lamp, "lamp", 1.28, 1.54, 0.24, segs=24, at=(0.0, 1.98, 0.0))
    # Clear light bare-steel hex cap nut (Ø1.52 m!) seated deeply into cap boss
    mcyl(p, "steel", 0.76, 0.72, 0.72, 6, (0.0, 2.18, 0.0), color=C_BARE)

    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    crown_obj = p.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    bmesh.ops.recalc_face_normals(lamp.bm, faces=lamp.bm.faces[:])
    lamp.to_object(origin=g(0.0, 0.0, 0.0), parent=crown_obj)

    # 12 separate moving teeth (`Tooth_0..Tooth_11`) on radius 3.25 m (1.17 x 2.24 x 1.10 m)
    for i in range(12):
        a = math.tau * i / 12.0
        sx, sz = math.sin(a), math.cos(a)
        tx, ty, tz = sx * 3.25, 1.20, sz * 3.25
        tp = Part(f"Tooth_{i}")
        mbox(tp, "steel", (1.17, 1.98, 1.10), (tx, ty - 0.12, tz), (0.0, a, 0.0), color=C_CAST if i % 2 else C_MINT_DK)
        mbox(tp, "steel", (1.06, 0.34, 0.96), (tx, ty + 0.96, tz), (0.0, a, 0.0), color=C_BARE)
        mbox(tp, "steel", (1.28, 0.28, 1.22), (tx, ty - 0.96, tz), (0.0, a, 0.0), color=C_OIL)
        bmesh.ops.recalc_face_normals(tp.bm, faces=tp.bm.faces[:])
        tp.to_object(origin=g(tx, ty, tz), parent=crown_obj)

    # 12 separate captive hex pins (`Pin_0..Pin_11`, Ø0.78 m) at radius 4.35 m — clear light hit targets!
    for i in range(12):
        a = math.tau * i / 12.0
        sx, sz = math.sin(a), math.cos(a)
        px, py, pz = sx * 4.35, 2.00, sz * 4.35
        pp = Part(f"Pin_{i}")
        mcyl(pp, "steel", 0.26, 0.26, 1.50, 8, (px, py - 0.72, pz), color=C_OIL)
        mcyl(pp, "steel", 0.39, 0.37, 0.42, 6, (px, py + 0.04, pz), color=C_GOLD_CAP)
        mcyl(pp, "steel", 0.30, 0.26, 0.14, 6, (px, py + 0.28, pz), color=C_BARE)
        bmesh.ops.recalc_face_normals(pp.bm, faces=pp.bm.faces[:])
        pp.to_object(origin=g(px, py, pz), parent=root)


def main():
    setup_waking_slots()
    root = common.empty("WakingCrownBack")
    _build_shell(root)
    _build_crown(root)

    dst = os.path.join(common.MODELS, "bosses", "waking_crown_back.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_crown_back: {common.tri_total(root)} tris")


if __name__ == "__main__":
    main()
