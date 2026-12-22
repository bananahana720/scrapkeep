"""The Waking boss — Gratings hardware, Climb planks, Final Bolt & Falling Slab.

Exact envelopes from review-waking/step2/models.md & step3/models.md:
  - waking_steel_rib.glb     : 0.42 m wide x 0.68 m high x 29.8 m radial length, flange bolts Ø0.32 every 2 m,
                               underside cross-ties every 5 m.
  - waking_leaf_fastener.glb : Ø2.26 m bolted cast anchor cap (leaves 3.8 m cue ring free).
  - waking_climb_plank.glb   : 2.35 m long (+X along run) x 0.8 m thick x 13.0 m wide (+Z across), 1 m edge irons.
  - waking_climb_bolt.glb    : Ø2.4 m heavy pale-steel/brass hex locking bolt over 1.6 m seat.
  - waking_falling_slab.glb  : 6.0 x 0.6 x 5.0 m broken grating/ore slab chunk.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/bosses/waking_climb_and_ribs.py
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
from _camp_w2_common import Part, cbox, g  # noqa: E402
import common  # noqa: E402

C_MINT = (0.50, 0.72, 0.65)
C_CAST = (0.48, 0.49, 0.50)
C_OIL = (0.24, 0.22, 0.20)
C_BARE = (0.88, 0.90, 0.92)
C_GOLD = (0.94, 0.80, 0.46)
C_RUST = (0.58, 0.30, 0.18)


def mcyl(p, slot, r1, r2, depth, segs, at, rot=(0.0, 0.0, 0.0), color=None):
    return p.cyl(slot, r1, r2, depth, segs=segs, loc=g(*at), rot=rot, color=color)


def _slots():
    common.reset()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.62, "metal": 0.54}
    common.SLOTS["timber"] = {"vc": True, "rough": 0.86, "metal": 0.06}
    common.SLOTS["rock"] = {"vc": True, "rough": 0.90, "metal": 0.02}


def build_steel_rib():
    """Radial length 29.8 m (+Z), width 0.42 m, height 0.68 m, bolts Ø0.32 every 2 m, underside ties every 5 m."""
    _slots()
    root = common.empty("WakingSteelRib")
    p = Part("RibSteel")
    cbox(p, "steel", (0.42, 0.68, 29.80), (0.0, -0.24, 15.0), C_CAST, ch=0.04)
    cbox(p, "steel", (0.58, 0.14, 29.80), (0.0, 0.05, 15.0), C_OIL, ch=0.02)
    for n in range(3, 30, 2):
        mcyl(p, "steel", 0.16, 0.16, 0.16, 6, (0.0, 0.16, float(n)), color=C_BARE)
    for n in range(5, 28, 5):
        cbox(p, "steel", (min(12.0, n * 0.45), 0.22, 0.56), (0.0, -0.62, float(n)), C_RUST, ch=0.03)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    dst = os.path.join(common.MODELS, "bosses", "waking_steel_rib.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_steel_rib: {common.tri_total(root)} tris")


def build_leaf_fastener():
    """Ø2.26 m bolted anchor head (origin base center, leaves 3.8 m cue ring clear)."""
    _slots()
    root = common.empty("WakingLeafFastener")
    p = Part("FastenerSteel")
    mcyl(p, "steel", 1.13, 1.05, 0.36, 12, (0.0, 0.18, 0.0), color=C_OIL)
    mcyl(p, "steel", 0.92, 0.86, 0.34, 6, (0.0, 0.44, 0.0), color=C_GOLD)
    mcyl(p, "steel", 0.44, 0.40, 0.18, 6, (0.0, 0.66, 0.0), color=C_BARE)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    dst = os.path.join(common.MODELS, "bosses", "waking_leaf_fastener.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_leaf_fastener: {common.tri_total(root)} tris")


def build_climb_plank():
    """Modular climb board: 2.35 m (+X along run) x 0.80 m thick x 13.0 m wide (+Z across), 1 m edge irons."""
    _slots()
    root = common.empty("WakingClimbPlank")
    wood = Part("PlankTimber")
    steel = Part("PlankIron")
    cbox(wood, "timber", (2.35, 0.80, 11.20), (0.0, -0.40, 0.0), w2.C_TIMBER, ch=0.04)
    for sz in (-6.0, 6.0):
        cbox(steel, "steel", (2.35, 0.84, 1.00), (0.0, -0.40, sz), C_MINT if sz < 0 else C_CAST, ch=0.04)
        for bx in (-0.75, 0.0, 0.75):
            w2.hex_bolt(steel, "steel", (bx, 0.04, sz), (0, 1, 0), r=0.09, h=0.10, color=C_BARE)
    # Recessed underside cross stringer
    cbox(steel, "steel", (0.58, 0.36, 12.60), (0.0, -0.84, 0.0), C_OIL, ch=0.025)
    bmesh.ops.recalc_face_normals(wood.bm, faces=wood.bm.faces[:])
    bmesh.ops.recalc_face_normals(steel.bm, faces=steel.bm.faces[:])
    wood.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    steel.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    dst = os.path.join(common.MODELS, "bosses", "waking_climb_plank.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_climb_plank: {common.tri_total(root)} tris")


def build_climb_bolt():
    """Ø2.4 m final locking bolt (origin bottom center, clear light hex cap)."""
    _slots()
    root = common.empty("WakingClimbBolt")
    p = Part("BoltSteel")
    mcyl(p, "steel", 0.76, 0.76, 0.82, 10, (0.0, 0.41, 0.0), color=C_OIL)
    mcyl(p, "steel", 1.20, 1.12, 0.56, 6, (0.0, 0.96, 0.0), color=C_GOLD)
    mcyl(p, "steel", 0.68, 0.60, 0.24, 6, (0.0, 1.32, 0.0), color=C_BARE)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    dst = os.path.join(common.MODELS, "bosses", "waking_climb_bolt.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_climb_bolt: {common.tri_total(root)} tris")


def build_falling_slab():
    """6.0 x 0.6 x 5.0 m broken grating/ore slab chunk."""
    _slots()
    root = common.empty("WakingFallingSlab")
    p = Part("SlabRock")
    cbox(p, "rock", (6.00, 0.60, 5.00), (0.0, 0.0, 0.0), (0.76, 0.79, 0.84), ch=0.08)
    for sx in (-2.2, 2.2):
        cbox(p, "steel", (0.34, 0.68, 4.85), (sx, 0.0, 0.0), C_OIL, ch=0.025)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    dst = os.path.join(common.MODELS, "bosses", "waking_falling_slab.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_falling_slab: {common.tri_total(root)} tris")


if __name__ == "__main__":
    build_steel_rib()
    build_leaf_fastener()
    build_climb_plank()
    build_climb_bolt()
    build_falling_slab()
