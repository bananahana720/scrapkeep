"""World 2 Sinkhole Warden piece #5: bc_warning_beam.glb.

Existing sink_roof_slab.glb spans 14.96 x 3.47 x 10.65 m (~2.5x wider and ~2x taller than
the RoofSlab list entry: 6 x 1.8 x 6 m falling 23 m to center Y +0.9 m). This fitted piece
matches the list size (~6.3 x 1.95 x 6.1 m, base-pivoted at Y = 0.0, footprint inside r = 8).

Shape: a jagged cluster of snapped vertical hexagonal basalt roof columns bound to a heavy
fallen square mine-timber shoring beam with bolted iron straps, a worn safety-yellow collar
band, and bent roof-anchor bolts protruding from the top.

Origin: bottom center (0, 0, 0) so dropping to ground Y = 0 seats flush (center ~0.95 m).
Budgets: park_large (<= 2,500 tris, <= 3 draws: basalt_columns + timber_beam + steel).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/bc_warning_beam.py
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, hn, mix3, g  # noqa: E402
import common  # noqa: E402

# Warmer/lighter rock tint counteracts DigScenery's cool blue w2_basalt_columns texture
C_ROCK_LT = (0.98, 0.94, 0.88)
C_ROCK_MID = (0.92, 0.87, 0.80)
C_ROCK_SHADE = (0.84, 0.80, 0.74)
C_BEAM = (0.86, 0.92, 0.86)   # lighter, less red w2_timber_beam
C_STEEL = (0.68, 0.67, 0.65)
C_STEEL_LT = (0.88, 0.86, 0.82)
C_YELLOW = (0.94, 0.74, 0.22)


def _setup_slots():
    w2.setup_w2_slots()
    common.SLOTS["basalt_columns"] = {"vc": True, "rough": 0.90, "metal": 0.02}
    common.SLOTS["timber_beam"] = {"vc": True, "rough": 0.84, "metal": 0.04}
    common.SLOTS["steel"] = {"vc": True, "rough": 0.72, "metal": 0.44}


def _hex_col(part, cx, cz, rad, y0, y1, yaw=0.0, col_side=C_ROCK_MID, col_cap=C_ROCK_LT, tilt=(0.0, 0.0)):
    bot, top = [], []
    for k in range(6):
        a = yaw + k * (math.pi / 3.0)
        dx, dz = math.cos(a) * rad, math.sin(a) * rad
        by = y0 + dx * tilt[0] * 0.4 + dz * tilt[1] * 0.4
        ty = y1 + dx * tilt[0] + dz * tilt[1]
        bot.append(part.bm.verts.new(Vector(g(cx + dx, by, cz + dz))))
        top.append(part.bm.verts.new(Vector(g(cx + dx, ty, cz + dz))))
    f_b = part.bm.faces.new(tuple(reversed(bot)))
    f_t = part.bm.faces.new(tuple(top))
    sides = [part.bm.faces.new((bot[k], bot[(k + 1) % 6], top[(k + 1) % 6], top[k])) for k in range(6)]
    part.paint([f_b, f_t], "basalt_columns", col_cap)
    part.paint(sides, "basalt_columns", col_side)


def build_warning_beam():
    _setup_slots()
    root = common.empty("BCWarningBeam")
    part = Part("WarningBeam")

    # Clustered snapped hexagonal basalt roof block (~5.9 x 1.78 x 5.6 m)
    cols = [
        (0.0, 0.0, 1.15, 0.0, 1.74),
        (1.65, 0.35, 0.96, 0.05, 1.62),
        (-1.60, -0.45, 0.98, 0.04, 1.56),
        (0.55, 1.55, 0.92, 0.08, 1.48),
        (-0.85, 1.40, 0.88, 0.10, 1.42),
        (0.92, -1.48, 0.90, 0.06, 1.52),
        (-1.05, -1.52, 0.84, 0.12, 1.38),
        (2.12, -0.95, 0.72, 0.16, 1.24),
        (-2.08, 0.82, 0.74, 0.14, 1.28),
    ]
    for i, (cx, cz, rad, y0, y1) in enumerate(cols):
        cs = C_ROCK_SHADE if i % 3 == 0 else C_ROCK_MID
        _hex_col(part, cx, cz, rad, y0, y1, yaw=0.14 + i * 0.21, col_side=cs, col_cap=C_ROCK_LT,
                 tilt=((hn(i, 1, 13) - 0.5) * 0.12, (hn(i, 2, 17) - 0.5) * 0.12))

    # Heavy snapped square timber shoring beam strapped across the bottom/front (horizontal grain!)
    cbox(part, "timber_beam", (6.20, 0.62, 0.64), (0.0, 0.34, 0.28), C_BEAM, ch=0.03)
    # Cross-bracing stub timber running perpendicular across the top face
    cbox(part, "timber_beam", (0.52, 0.44, 5.40), (-0.42, 1.54, 0.0), C_BEAM, ch=0.025)

    # Bolted iron tie straps & yellow warning collar wrapping the timber beam
    for sx in (-2.05, 0.0, 2.05):
        col = C_YELLOW if sx == 0.0 else C_STEEL_LT
        cbox(part, "steel", (0.48 if sx == 0.0 else 0.30, 0.74, 0.78), (sx, 0.36, 0.28), col, ch=0.015)
    # Top iron tie plate with bent hanging roof-anchor bolts protruding upward
    cbox(part, "steel", (3.80, 0.16, 0.52), (0.0, 1.72, 0.05), C_STEEL_LT, ch=0.015)
    for bx in (-1.45, -0.45, 0.65, 1.55):
        part.rod("steel", g(bx, 1.62, 0.05), g(bx + (hn(bx, 1) - 0.5) * 0.25, 2.02, 0.05 + (hn(bx, 2) - 0.5) * 0.22),
                 0.055, segs=6, color=C_STEEL_LT)

    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    tris = common.tri_total(root)
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    print(f"BC_WARNING_BEAM: {tris} tris / {draws} draws (cap 2500 T / 3 D)")
    if tris > 2500 or draws > 3:
        raise SystemExit(f"bc_warning_beam exceeded budget: {tris} T / {draws} D")

    dst = os.path.join(common.MODELS, "world_two", "bc_warning_beam.glb")
    common.export(root, dst, recalc_closed=True)


if __name__ == "__main__":
    build_warning_beam()
