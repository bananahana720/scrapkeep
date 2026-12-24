"""The Waking boss — Maintenance Fitters & Repair Patch: waking_fitter.glb, waking_patch.glb.

Exact envelope from review-waking/step2/models.md:
  - waking_fitter.glb : ~2.4 m wide x 1.5 m high x 2.2 m long rail-riding repair droid
      - Worn mint-green cast body, oiled skid runners, work lamp head
      - Three clear light hex caps (`Cap_0` Ø0.84, `Cap_1` Ø1.24, `Cap_2` Ø1.64) — player hit order!
  - waking_patch.glb  : three 6.2 x 0.22 x 0.41 m bolted straps, 2 m apart, six graduated hex heads Ø0.36..0.64 m.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/bosses/waking_fitter.py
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
C_BARE = (0.88, 0.90, 0.92)
C_GOLD = (0.94, 0.80, 0.46)
C_RUST = (0.58, 0.30, 0.18)


def mcyl(p, slot, r1, r2, depth, segs, at, rot=(0.0, 0.0, 0.0), color=None):
    return p.cyl(slot, r1, r2, depth, segs=segs, loc=g(*at), rot=rot, color=color)


def _slots():
    common.reset()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.60, "metal": 0.54}
    common.SLOTS["lamp"] = {"color": "ffbe4d", "emit": 2.4, "rough": 0.18}


def build_fitter():
    """2.4 x 1.5 x 2.2 m rail-riding repair unit with 3 graduated light hex caps."""
    _slots()
    root = common.empty("WakingFitter")
    body = Part("FitterBody")
    lamp = Part("FitterLamp")

    # Twin oiled steel rail runners seated at y=0
    for sx in (-1.0, 1.0):
        cbox(body, "steel", (0.38, 0.36, 2.16), (sx * 0.92, 0.18, 0.0), C_OIL, ch=0.025)
        cbox(body, "steel", (0.28, 0.28, 1.80), (sx * 0.92, 0.42, 0.0), C_CAST, ch=0.02)
    # Cast mint-green housing sitting atop runners
    cbox(body, "steel", (2.28, 0.66, 1.84), (0.0, 0.68, 0.0), C_MINT, ch=0.05)
    cbox(body, "steel", (2.36, 0.16, 1.92), (0.0, 0.42, 0.0), C_RUST, ch=0.02)
    # Rear tool bracket & recessed caged dirty-amber bulkhead headlamp (matches leg lamps)
    cbox(body, "steel", (0.94, 0.52, 0.30), (0.0, 0.80, 0.96), C_OIL, ch=0.02)
    cbox(body, "steel", (0.76, 0.38, 0.14), (0.0, 0.80, 1.11), C_CAST, ch=0.015)
    cbox(lamp, "lamp", (0.58, 0.24, 0.10), (0.0, 0.80, 1.15), (0.72, 0.46, 0.18), ch=0.01)
    # Cast protective bulkhead cage bars seated into bezel frame
    for bx in (-0.24, -0.08, 0.08, 0.24):
        cbox(body, "steel", (0.045, 0.36, 0.07), (bx, 0.80, 1.21), C_OIL, ch=0.008)
    cbox(body, "steel", (0.72, 0.05, 0.07), (0.0, 0.80, 1.21), C_RUST, ch=0.008)
    # Rivet pins along flanks
    for sx in (-1.0, 1.0):
        for sz in (-0.65, 0.0, 0.65):
            w2.hex_bolt(body, "steel", (sx * 1.16, 0.72, sz), (sx, 0, 0), r=0.06, h=0.08, color=C_BARE)

    bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
    bmesh.ops.recalc_face_normals(lamp.bm, faces=lamp.bm.faces[:])
    body.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    lamp.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    # Three graduated clear light hex caps (Ø0.84, 1.24, 1.64 m) as separate Cap_0..Cap_2 nodes!
    for i, (diam, y_off) in enumerate(((0.84, 1.38), (1.24, 1.24), (1.64, 1.12))):
        cp = Part(f"Cap_{i}")
        r = diam * 0.5
        mcyl(cp, "steel", r * 0.78, r * 0.78, 0.22, 10, (0.0, 1.02, 0.0), color=C_OIL)
        mcyl(cp, "steel", r, r * 0.94, 0.28, 6, (0.0, y_off, 0.0), color=C_GOLD if i == 1 else C_BARE)
        # Keep only one active cap visible at a time in game via node visibility!
        bmesh.ops.recalc_face_normals(cp.bm, faces=cp.bm.faces[:])
        cp.to_object(origin=g(0.0, 1.02, 0.0), parent=root)

    dst = os.path.join(common.MODELS, "bosses", "waking_fitter.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_fitter: {common.tri_total(root)} tris")


def build_patch():
    """Three 6.2 x 0.22 x 0.41 m straps, 2 m apart, six graduated hex heads Ø0.36..0.64 m."""
    _slots()
    root = common.empty("WakingPatch")
    p = Part("PatchBody")
    for idx, sz in enumerate((-2.0, 0.0, 2.0)):
        cbox(p, "steel", (6.20, 0.22, 0.41), (0.0, 0.11, sz), C_MINT_DK if idx == 1 else C_CAST, ch=0.025)
        for side_i, sx in enumerate((-2.15, 2.15)):
            head_i = idx * 2 + side_i
            r = (0.36 + (0.64 - 0.36) * (head_i / 5.0)) * 0.5
            mcyl(p, "steel", r, r * 0.94, 0.24, 6, (sx, 0.26, sz), color=C_BARE if head_i % 2 == 0 else C_GOLD)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    dst = os.path.join(common.MODELS, "bosses", "waking_patch.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_patch: {common.tri_total(root)} tris")


if __name__ == "__main__":
    build_fitter()
    build_patch()
