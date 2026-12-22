"""Secret housing #5a (World 1): w1_pier.glb + _mid + _far + _solid.

Foot of a collapsed concrete bridge pier with torn rebar on top and a service doorway:
  - Opening (Godot -Z mouth): 5.8 m wide x 6.1 m high, dead-level floor at y = 0.0.
  - Inner chamber:            8.0 m wide x 6.5 m high x 7.0 m deep (+Z into pier).
  - Fits secret front `vault_shutter` (5.6 x 6.0 x 0.5 m).
  - Foot reaches -2.5 m below floor with concrete spall & rubble left/right.
  - Physical hint (visible from 40 m): shattered top bearing cap sprouting bent rebar cages,
    flood tide mark, and a heavy rusted tie-down cleat on the front face.
  - Story inside (tucked left, middle 6 m clear): timber cable reel & unlit bulkhead lamp.

Materials: `dam_concrete`, `canal_timber`, `sluice_iron` (strictly 3 draws!).
Budgets:   near <= 14,000 T / 3 D, mid <= 4,000 T / 3 D, far <= 1,000 T / 3 D, solid <= 600 T / 1 D.
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
for _d in (HERE, BLENDER_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)

import _scan_rock as sr  # noqa: E402
from _ph_common import Part, cbox, gbeam, hn, mix3  # noqa: E402
import common  # noqa: E402

C_CONC_DRY = (0.86, 0.83, 0.76)
C_CONC_MID = (0.75, 0.72, 0.66)
C_CONC_WET = (0.44, 0.42, 0.39)
C_RUST = (0.50, 0.27, 0.16)
C_IRON_DK = (0.20, 0.21, 0.22)
C_TIMBER = (0.72, 0.66, 0.56)


def _setup_slots():
    common.reset()
    common.SLOTS["dam_concrete"] = {"vc": True, "rough": 0.90, "metal": 0.0}
    common.SLOTS["canal_timber"] = {"vc": True, "rough": 0.86, "metal": 0.0}
    common.SLOTS["sluice_iron"] = {"vc": True, "rough": 0.66, "metal": 0.56}


def _paint_pier(part):
    col_layer = part.col
    for f in part.bm.faces:
        if part.slots[f.material_index] != "dam_concrete":
            continue
        cb = f.calc_center_median()
        gx, gy, gz = cb.x, cb.z, -cb.y
        lift = 0.94 + 0.07 * ((int(math.floor(gy / 1.5)) % 2) * 2 - 1)
        if gy < 1.8:
            col = mix3(C_CONC_WET, C_CONC_MID, max(0.0, gy) / 1.8)
        elif gy > 9.5:
            col = mix3(C_CONC_DRY, C_RUST, 0.14)
        else:
            col = C_CONC_DRY if f.normal.z > 0.35 else C_CONC_MID
        n = hn(round(gx * 1.4), round(gy * 1.4), round(gz * 1.4))
        col = tuple(max(0.18, min(0.98, c * lift * (0.94 + 0.12 * n))) for c in col)
        out = common.rgba(col)
        for lp in f.loops:
            lp[col_layer] = out


def _export_lod(tag, max_tris, detail=True, far_mode=False):
    ch = 0.0 if far_mode else 0.05
    root = common.empty(tag)
    p = Part("Pier")

    # Level floor + buried foundation reaching y = -2.5 m
    cbox(p, "dam_concrete", (11.2, 2.50, 9.6), (0.0, -1.25, 3.6), C_CONC_MID, ch=ch)
    # Left & right thick pier walls (inner room width = 8.0 -> x in [-4.0, +4.0])
    cbox(p, "dam_concrete", (1.25, 11.2, 8.6), (-4.62, 5.6, 3.8), C_CONC_MID, ch=ch)
    cbox(p, "dam_concrete", (1.25, 10.6, 8.6), (4.62, 5.3, 3.8), C_CONC_MID, ch=ch)
    # Back wall (inner face z = +7.0)
    cbox(p, "dam_concrete", (10.5, 10.8, 1.35), (0.0, 5.4, 7.68), C_CONC_MID, ch=ch)
    # Front cheeks framing 5.8 m opening (x in [-2.9, +2.9])
    cbox(p, "dam_concrete", (2.35, 11.0, 1.05), (-4.08, 5.5, 0.02), C_CONC_DRY, ch=ch)
    cbox(p, "dam_concrete", (2.35, 10.4, 1.05), (4.08, 5.2, 0.02), C_CONC_DRY, ch=ch)
    # Lintel + thick bridge cap above 6.1 m opening (room height >= 6.5 m inside!)
    cbox(p, "dam_concrete", (6.2, 3.4, 1.05), (0.0, 7.82, 0.02), C_CONC_DRY, ch=ch)
    cbox(p, "dam_concrete", (10.8, 2.6, 9.0), (0.0, 8.15, 3.8), C_CONC_DRY, ch=ch, rot=(0.0, 0.0, -0.06))
    # Jagged stepped broken concrete crown on top
    cbox(p, "dam_concrete", (4.8, 1.8, 5.8), (-2.2, 10.2, 3.6), C_CONC_DRY, ch=ch, rot=(0.04, 0.08, 0.05))
    cbox(p, "dam_concrete", (3.6, 1.2, 4.4), (2.6, 9.8, 4.4), C_CONC_MID, ch=ch, rot=(-0.05, -0.06, -0.08))

    # Torn rusted rebar rods bursting skyward from the sheared pier cap (40 m silhouette!)
    rebar_n = 12 if detail else 5
    for i in range(rebar_n):
        rx = -4.2 + (8.4 * i / max(1, rebar_n - 1))
        rz = 1.6 + 4.4 * hn(19, i)
        top_h = 10.8 + 2.4 * hn(23, i)
        bend_x = rx + (hn(29, i) - 0.5) * 1.4
        bend_z = rz + (hn(31, i) - 0.5) * 1.1
        gbeam(p, "sluice_iron", (rx, 8.9, rz), (bend_x, top_h, bend_z), 0.11, C_RUST if i % 2 else C_IRON_DK)

    # Heavy fallen concrete spall blocks flanking left & right foot (hiding ground seam)
    for sx, bx, bz, rot_y in ((-1.0, -6.2, -0.8, 0.28), (1.0, 6.4, 0.6, -0.35)):
        cbox(p, "dam_concrete", (2.4, 1.5, 2.2), (bx, 0.25, bz), C_CONC_MID, ch=ch, rot=(0.12, rot_y, -sx * 0.18))

    # Flush service-door cleat & interior cable bench (tucked left, middle 6 m clear!)
    cbox(p, "sluice_iron", (0.52, 0.52, 0.24), (3.45, 2.1, -0.58), C_RUST, ch=0.0 if far_mode else 0.02)
    cbox(p, "canal_timber", (0.78, 0.12, 2.10), (-3.52, 0.85, 4.2), C_TIMBER, ch=0.0 if far_mode else 0.015)
    for dz in (-0.8, 0.8):
        cbox(p, "canal_timber", (0.68, 0.88, 0.14), (-3.52, 0.42, 4.2 + dz), C_TIMBER, ch=0.0 if far_mode else 0.01)
    if detail:
        # Bracketed bulkhead lamp seated directly against left inner wall (x = -4.0)
        cbox(p, "sluice_iron", (0.36, 0.38, 0.28), (-3.86, 3.2, 2.8), C_RUST, ch=0.02)

    _paint_pier(p)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=root)
    sr.print_stats(root, tag, max_tris=max_tris)
    common.export(root, os.path.join(common.MODELS, "world_one", f"{tag}.glb"))


def _export_solid():
    root = common.empty("w1_pier_solid")
    p = Part("Solid")
    cbox(p, "dam_concrete", (11.2, 2.5, 9.6), (0.0, -1.25, 3.6), C_CONC_MID, ch=0.0)
    cbox(p, "dam_concrete", (1.25, 11.0, 8.6), (-4.62, 5.5, 3.8), C_CONC_MID, ch=0.0)
    cbox(p, "dam_concrete", (1.25, 10.6, 8.6), (4.62, 5.3, 3.8), C_CONC_MID, ch=0.0)
    cbox(p, "dam_concrete", (10.5, 10.8, 1.35), (0.0, 5.4, 7.68), C_CONC_MID, ch=0.0)
    cbox(p, "dam_concrete", (2.35, 10.8, 1.05), (-4.08, 5.4, 0.02), C_CONC_MID, ch=0.0)
    cbox(p, "dam_concrete", (2.35, 10.4, 1.05), (4.08, 5.2, 0.02), C_CONC_MID, ch=0.0)
    cbox(p, "dam_concrete", (10.8, 3.2, 9.0), (0.0, 8.0, 3.8), C_CONC_MID, ch=0.0)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=root)
    sr.print_stats(root, "w1_pier_solid", max_tris=600)
    common.export(root, os.path.join(common.MODELS, "world_one", "w1_pier_solid.glb"))


def build_all():
    _setup_slots()
    _export_lod("w1_pier", max_tris=14000, detail=True, far_mode=False)
    _export_lod("w1_pier_mid", max_tris=4000, detail=False, far_mode=False)
    _export_lod("w1_pier_far", max_tris=1000, detail=False, far_mode=True)
    _export_solid()


if __name__ == "__main__":
    build_all()
