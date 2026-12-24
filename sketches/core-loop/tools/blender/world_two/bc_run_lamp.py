"""World 2 Sinkhole Warden piece #3: bc_run_lamp_low.glb and bc_run_lamp_tall.glb.

Run lamps standing in rows of twelve pairs into the tube mouths.
Matches sinkhole-warden-parts-list.md:
  - Ø <= 0.65 m, height 0.85 m (low) and 2.20 m (tall), centre pivot (origin at mid-height).
  - Driven iron stake bent by hand, compact hood & wire guard, separate `Lamp` glass node so
    game code lights them sequentially at 0.065 s per pair.
  - Tall variant has a faded warning rag knotted around the stake below the lamp collar.
  - Budget: strictly under 300 triangles per file, 2 draws (`steel` + `lamp`).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/bc_run_lamp.py
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, g  # noqa: E402
import common  # noqa: E402

C_STAKE = (0.62, 0.59, 0.56)
C_STAKE_LT = (0.82, 0.80, 0.76)
C_RUST = (0.70, 0.41, 0.27)
C_RAG = (0.88, 0.52, 0.28)  # faded miner's orange-rust cloth rag
C_LAMP = (0.98, 0.76, 0.30)


def _setup_slots():
    w2.setup_w2_slots()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.78, "metal": 0.36}
    common.SLOTS["lamp"] = {"color": "f5b83d", "emit": 2.6, "rough": 0.22}


def _add_bent_stake(part, h, is_tall):
    """Hand-bent driven iron rod running from y = -h/2 to near top (origin = 0,0,0 center)."""
    y0 = -h * 0.5
    if is_tall:
        pts = [
            (0.0, y0, 0.0),
            (0.04, y0 + 0.65, -0.02),
            (0.09, y0 + 1.38, 0.03),
            (0.02, y0 + 1.98, 0.08),
        ]
    else:
        pts = [
            (0.0, y0, 0.0),
            (0.03, y0 + 0.34, 0.02),
            (-0.02, y0 + 0.66, 0.06),
        ]
    for i in range(len(pts) - 1):
        r1 = 0.038 if i == 0 else 0.042
        r2 = 0.042 if i < len(pts) - 2 else 0.036
        part.rod("steel", g(*pts[i]), g(*pts[i + 1]), r1, r2=r2, segs=6, color=C_STAKE if i % 2 == 0 else C_RUST)
    # Driven collar flange at lower mid stake
    part.cyl("steel", 0.09, 0.09, 0.06, segs=6, loc=g(pts[1][0], pts[1][1] - 0.12, pts[1][2]), color=C_STAKE_LT)
    return pts[-1]


def _add_rag(part, anchor_g):
    """Thick closed knotted rag wrapped around tall stake with a fluttering tail (all closed manifold!)."""
    ax, ay, az = anchor_g
    # Tight knot collar around stake
    part.cyl("steel", 0.082, 0.074, 0.11, segs=6, loc=g(ax, ay, az), color=C_RAG)
    # Bent sagging cloth tail hanging & waving slightly to +X/+Z (strictly within r <= 0.32 m!)
    p0 = (ax + 0.05, ay + 0.02, az + 0.02)
    p1 = (ax + 0.16, ay - 0.10, az + 0.08)
    p2 = (ax + 0.25, ay - 0.29, az + 0.11)
    part.beam("steel", g(*p0), g(*p1), 0.09, h=0.026, color=C_RAG)
    part.beam("steel", g(*p1), g(*p2), 0.075, h=0.022, color=(0.80, 0.44, 0.24))


def _add_cage_and_hood(part, lamp_part, top_g, h_total):
    tx, ty, tz = top_g
    # Cap at exact y = +h_total/2 so overall height matches list (0.85 or 2.20)
    y_hood_top = h_total * 0.5
    lamp_y = y_hood_top - 0.18
    # Curved arm stub from bent stake top to lamp housing center
    part.rod("steel", g(tx, ty - 0.05, tz), g(tx, y_hood_top - 0.03, tz + 0.08), 0.030, segs=5, color=C_STAKE_LT)
    # Conical reflector hood (wide lip Ø0.56 <= 0.65!)
    part.cyl("steel", 0.28, 0.11, 0.10, segs=8, loc=g(tx, y_hood_top - 0.05, tz + 0.08), color=C_STAKE_LT)
    # Lower guard cup
    part.cyl("steel", 0.16, 0.17, 0.06, segs=8, loc=g(tx, lamp_y - 0.12, tz + 0.08), color=C_STAKE)
    # Three slim cage bars tying hood down to lower cup
    for k in range(3):
        ang = k * (math.tau / 3.0)
        ox, oz = math.cos(ang) * 0.16, math.sin(ang) * 0.16
        part.rod("steel",
                 g(tx + ox, y_hood_top - 0.08, tz + 0.08 + oz),
                 g(tx + ox, lamp_y - 0.10, tz + 0.08 + oz),
                 0.016, segs=4, color=C_STAKE_LT)

    # Separate emissive `Lamp` glass node (6-sided cylinder core -> 24 tris!)
    lamp_part.cyl("lamp", 0.12, 0.11, 0.21, segs=6, loc=g(tx, lamp_y, tz + 0.08), color=C_LAMP)
    return (tx, lamp_y, tz + 0.08)


def build_lamp(tall=False):
    _setup_slots()
    h = 2.20 if tall else 0.85
    name = "bc_run_lamp_tall" if tall else "bc_run_lamp_low"
    root = common.empty("BCRunLampTall" if tall else "BCRunLampLow")
    base = Part("Base")
    lamp = Part("Lamp")

    top_g = _add_bent_stake(base, h, tall)
    if tall:
        _add_rag(base, (0.06, h * 0.5 - 0.72, 0.03))
    lamp_pos = _add_cage_and_hood(base, lamp, top_g, h)

    bmesh.ops.recalc_face_normals(base.bm, faces=base.bm.faces[:])
    bmesh.ops.recalc_face_normals(lamp.bm, faces=lamp.bm.faces[:])
    base.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    lamp.to_object(origin=g(*lamp_pos), parent=root)

    tris = common.tri_total(root)
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    print(f"BC_RUN_LAMP {name}: {tris} tris / {draws} draws (cap 300 T / 2 D)")
    if tris >= 300 or draws > 2:
        raise SystemExit(f"{name} exceeded budget: {tris} T / {draws} D")

    dst = os.path.join(common.MODELS, "world_two", name + ".glb")
    common.export(root, dst, recalc_closed=True)


if __name__ == "__main__":
    build_lamp(tall=False)
    build_lamp(tall=True)
