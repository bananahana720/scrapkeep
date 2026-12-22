"""Secret housing #3 (World 1): w1_pump_hut.glb + _mid + _far + _solid.

A poured-concrete pump house that a flood shoved 6 degrees off plumb and silted to the knees:
  - Opening (Godot -Z mouth): 6.2 m wide x 6.1 m high, dead-level floor at y = 0.0.
  - Inner chamber:            9.0 m wide x 6.5 m high x 8.0 m deep (+Z into hut).
  - Tilted 6 deg around Z while the floor apron stays strictly level at y = 0.0 (zero lip!).
  - Buried foundation skirt reaching -2.5 m below floor + concrete silt drift left & right.
  - Fits secret fronts `barred_window` (6 x 6 x 0.4 m) and `gate_boards` (5.96 x 4.96 x 0.34 m).
  - Physical hint (visible from 40 m, zero glow/arrow): the 6-degree flood tilt, a heavy
    rust-streaked iron overflow pipe jutting out the right wall with wet silt staining below,
    and a sharp horizontal flood tide line wrapping all four concrete walls.
  - Story inside (tucked left, middle 6 m clear): half-buried cast-iron pump manifold,
    weathered timber log shelf, and unlit bulkhead lantern.

Materials: `dam_concrete`, `canal_timber`, `sluice_iron` (strictly 3 draws!).
Budgets:   near <= 14,000 T / 3 D, mid <= 4,000 T / 3 D, far <= 1,000 T / 3 D, solid <= 600 T / 1 D.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/w1_pump_hut.py
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
for _d in (HERE, BLENDER_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)

import _scan_rock as sr  # noqa: E402
from _ph_common import Part, cbox, gbeam, gcyl, hn, mix3  # noqa: E402
import common  # noqa: E402

TILT_RAD = math.radians(6.0)
C_CONC_DRY = (0.86, 0.83, 0.76)
C_CONC_MID = (0.76, 0.73, 0.67)
C_CONC_WET = (0.44, 0.42, 0.39)
C_SILT = (0.58, 0.50, 0.40)
C_RUST = (0.50, 0.27, 0.16)
C_IRON = (0.30, 0.31, 0.32)
C_IRON_DK = (0.18, 0.19, 0.20)
C_TIMBER = (0.76, 0.70, 0.60)
C_TIMBER_DK = (0.54, 0.48, 0.40)


def _setup_slots():
    common.reset()
    common.SLOTS["dam_concrete"] = {"vc": True, "rough": 0.90, "metal": 0.0}
    common.SLOTS["canal_timber"] = {"vc": True, "rough": 0.86, "metal": 0.0}
    common.SLOTS["sluice_iron"] = {"vc": True, "rough": 0.66, "metal": 0.56}


def _tilt_hut_part(part):
    """Apply the 6-degree flood lean about Godot Z (Blender Y) around the floor origin (0, 0, 0)."""
    m = Matrix.Rotation(TILT_RAD, 4, "Y")
    for v in part.bm.verts:
        v.co = m @ v.co


def _paint_concrete_weather(part, tide_y=2.35):
    col_layer = part.col
    for f in part.bm.faces:
        if part.slots[f.material_index] != "dam_concrete":
            continue
        cb = f.calc_center_median()
        gx, gy, gz = cb.x, cb.z, -cb.y
        ny = f.normal.z
        # Lift lines every ~1.5 m + flood tide line at y = 2.35 m + silt bank near foot
        lift = 0.94 + 0.08 * ((int(math.floor(gy / 1.5)) % 2) * 2 - 1)
        n = hn(round(gx * 1.4), round(gy * 1.4), round(gz * 1.4))
        if gy < 0.85:
            col = mix3(C_SILT, C_CONC_WET, 0.45)
        elif gy < tide_y:
            col = mix3(C_CONC_WET, C_CONC_MID, (gy - 0.85) / max(0.1, tide_y - 0.85))
        else:
            col = C_CONC_DRY if ny > 0.4 else C_CONC_MID
        # Slight damp stain running straight down below right-side overflow pipe (x=+5.0, z=4.2)
        if gx > 4.2 and abs(gz - 4.2) < 1.1 and gy < 4.4:
            col = mix3(col, C_RUST, 0.35 * (1.0 - abs(gz - 4.2) / 1.1))
        col = tuple(max(0.16, min(0.98, c * lift * (0.94 + 0.12 * n))) for c in col)
        out = common.rgba(col)
        for lp in f.loops:
            lp[col_layer] = out


def _build_hut_shell(part, detail=True, far_mode=False):
    ch = 0.0 if far_mode else 0.06
    # Outer concrete shell (~10.4 wide x 8.1 high x 9.6 deep) leaving opening 6.2 x 6.1, room 9.0 x 6.5 x 8.0!
    # Left wall (inner face at x = -4.5, outer at -5.2)
    cbox(part, "dam_concrete", (0.75, 10.6, 9.4), (-4.88, 2.8, 4.3), C_CONC_MID, ch=ch)
    # Right wall (inner face at x = +4.5, outer at +5.2)
    cbox(part, "dam_concrete", (0.75, 10.6, 9.4), (4.88, 2.8, 4.3), C_CONC_MID, ch=ch)
    # Back wall (inner face at z = +8.0, outer at +9.0)
    cbox(part, "dam_concrete", (10.6, 10.6, 1.05), (0.0, 2.8, 8.52), C_CONC_MID, ch=ch)
    # Front wall cheeks left & right of 6.2 m opening (inner faces at ±3.1 m!)
    cbox(part, "dam_concrete", (2.10, 10.6, 0.90), (-4.15, 2.8, 0.05), C_CONC_DRY, ch=ch)
    cbox(part, "dam_concrete", (2.10, 10.6, 0.90), (4.15, 2.8, 0.05), C_CONC_DRY, ch=ch)
    # Front lintel wall above 6.1 m opening (bottom at y = 6.15 m!)
    cbox(part, "dam_concrete", (6.50, 1.95, 0.90), (0.0, 7.12, 0.05), C_CONC_DRY, ch=ch)
    # Poured concrete slab roof (slightly overhanging eaves) with interior height >= 6.5 m!
    cbox(part, "dam_concrete", (11.4, 0.85, 10.6), (0.0, 7.65, 4.35), C_CONC_DRY, ch=ch)

    if detail:
        # Horizontal poured-concrete cornice band & front eyebrow drip ledge
        cbox(part, "dam_concrete", (11.7, 0.36, 0.50), (0.0, 8.02, -0.82), C_CONC_DRY, ch=0.04)
        cbox(part, "dam_concrete", (11.8, 0.34, 11.0), (0.0, 8.12, 4.35), C_CONC_DRY, ch=0.04)
        # Concrete pilasters framing the front door corners
        for sx in (-1.0, 1.0):
            cbox(part, "dam_concrete", (0.55, 10.4, 0.42), (sx * 3.38, 2.75, -0.45), C_CONC_DRY, ch=0.04)
            # Corner buttresses extending deep underground
            cbox(part, "dam_concrete", (0.72, 10.5, 0.72), (sx * 5.25, 2.75, 0.15), C_CONC_MID, ch=0.04)
            cbox(part, "dam_concrete", (0.72, 10.5, 0.72), (sx * 5.25, 2.75, 8.65), C_CONC_MID, ch=0.04)
        # Roof parapet low rim
        cbox(part, "dam_concrete", (11.4, 0.48, 0.45), (0.0, 8.45, -0.72), C_CONC_DRY, ch=0.03)
        cbox(part, "dam_concrete", (11.4, 0.48, 0.45), (0.0, 8.45, 9.42), C_CONC_DRY, ch=0.03)
        # Timber interior ceiling rafters seated flush into side walls & roof slab bottom (y=7.225)
        cbox(part, "canal_timber", (6.50, 0.34, 0.48), (0.0, 6.08, -0.10), C_TIMBER, ch=0.02)
        for rz in (2.2, 4.4, 6.6):
            cbox(part, "canal_timber", (9.25, 0.34, 0.34), (0.0, 7.12, rz), C_TIMBER_DK, ch=0.02)
    else:
        cbox(part, "canal_timber", (6.50, 0.34, 0.48), (0.0, 6.08, -0.10), C_TIMBER, ch=0.0)

    # Physical 40 m hint: heavy rusted iron overflow pipe sticking out the right wall + roof vent stack!
    gcyl(part, "sluice_iron", 0.36, 0.36, 1.8, (5.6, 4.1, 4.2), C_RUST, segs=12 if detail else 8, rot=(0.0, math.pi * 0.5, 0.0))
    gcyl(part, "sluice_iron", 0.24, 0.24, 2.4, (-2.8, 9.1, 5.2), C_IRON_DK, segs=10 if detail else 6)
    if detail:
        cbox(part, "sluice_iron", (0.72, 0.16, 0.72), (-2.8, 10.25, 5.2), C_IRON, ch=0.02)
        # Flange ring on overflow pipe
        gcyl(part, "sluice_iron", 0.50, 0.50, 0.16, (5.28, 4.1, 4.2), C_IRON_DK, segs=12, rot=(0.0, math.pi * 0.5, 0.0))


def _add_level_floor_and_props(part, detail=True):
    """Strictly level floor slab at y = 0.0 (NOT tilted!) + buried foundation + silt drifts + interior pump."""
    # Level concrete floor & buried skirt extending to y = -2.5 m
    cbox(part, "dam_concrete", (11.6, 2.50, 10.8), (0.0, -1.25, 4.1), C_SILT, ch=0.02)
    # Silt & rubble shoulders hugging the left & right bases so tilted walls meet ground seamlessly
    for sx in (-1.0, 1.0):
        cbox(part, "dam_concrete", (2.6, 1.65, 8.8), (sx * 5.8, -0.10, 4.1), C_SILT, ch=0.22, rot=(0.0, 0.0, -sx * 0.18))
    if detail:
        # Interior story prop (tucked left wall, middle 6 m clear): half-buried cast-iron pump manifold
        cbox(part, "sluice_iron", (1.20, 1.40, 2.20), (-3.55, 0.68, 5.4), C_IRON_DK, ch=0.05)
        gcyl(part, "sluice_iron", 0.42, 0.42, 1.80, (-3.55, 1.62, 5.4), C_IRON, segs=12, rot=(math.pi * 0.5, 0.0, 0.0))
        gcyl(part, "sluice_iron", 0.22, 0.22, 3.60, (-3.55, 2.40, 6.4), C_RUST, segs=8)
        # Weathered plank shelf on two grounded legs & unlit iron lantern sitting on top
        cbox(part, "canal_timber", (0.76, 0.12, 2.00), (-3.85, 1.15, 2.5), C_TIMBER_DK, ch=0.015)
        for dz in (-0.82, 0.82):
            cbox(part, "canal_timber", (0.64, 1.20, 0.14), (-3.85, 0.56, 2.5 + dz), C_TIMBER_DK, ch=0.01)
        cbox(part, "sluice_iron", (0.28, 0.38, 0.28), (-3.80, 1.38, 2.1), C_RUST, ch=0.02)


def _export_lod(tag, max_tris, detail=True, far_mode=False):
    root = common.empty(tag)
    tilted = Part("Hut")
    _build_hut_shell(tilted, detail=detail, far_mode=far_mode)
    _tilt_hut_part(tilted)
    _paint_concrete_weather(tilted)

    # Merge level floor, silt banks, & interior props into a single multi-material object?
    # Keep tilted + level inside one Part so there is strictly 1 mesh (3 draws total: dam_concrete, canal_timber, sluice_iron!)
    lvl = Part("Base")
    _add_level_floor_and_props(lvl, detail=detail)
    _paint_concrete_weather(lvl)

    bmesh.ops.recalc_face_normals(tilted.bm, faces=tilted.bm.faces[:])
    bmesh.ops.recalc_face_normals(lvl.bm, faces=lvl.bm.faces[:])
    o1 = tilted.to_object(origin=(0.0, 0.0, 0.0), parent=root)
    o2 = lvl.to_object(origin=(0.0, 0.0, 0.0), parent=None)
    bpy.ops.object.select_all(action="DESELECT")
    o1.select_set(True)
    o2.select_set(True)
    bpy.context.view_layer.objects.active = o1
    bpy.ops.object.join()
    o1.name = "PumpHut"

    sr.print_stats(root, tag, max_tris=max_tris)
    common.export(root, os.path.join(common.MODELS, "world_one", f"{tag}.glb"))


def _export_solid():
    root = common.empty("w1_pump_hut_solid")
    p = Part("Solid")
    cbox(p, "dam_concrete", (11.6, 2.5, 10.8), (0.0, -1.25, 4.1), C_CONC_MID, ch=0.0)
    cbox(p, "dam_concrete", (0.75, 10.4, 9.4), (-4.88, 2.8, 4.3), C_CONC_MID, ch=0.0)
    cbox(p, "dam_concrete", (0.75, 10.4, 9.4), (4.88, 2.8, 4.3), C_CONC_MID, ch=0.0)
    cbox(p, "dam_concrete", (10.6, 10.4, 1.05), (0.0, 2.8, 8.52), C_CONC_MID, ch=0.0)
    cbox(p, "dam_concrete", (2.10, 10.4, 0.90), (-4.15, 2.8, 0.05), C_CONC_MID, ch=0.0)
    cbox(p, "dam_concrete", (2.10, 10.4, 0.90), (4.15, 2.8, 0.05), C_CONC_MID, ch=0.0)
    cbox(p, "dam_concrete", (11.4, 2.2, 10.2), (0.0, 7.2, 4.2), C_CONC_MID, ch=0.0)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=root)
    sr.print_stats(root, "w1_pump_hut_solid", max_tris=600)
    common.export(root, os.path.join(common.MODELS, "world_one", "w1_pump_hut_solid.glb"))


def build_all():
    _setup_slots()
    _export_lod("w1_pump_hut", max_tris=14000, detail=True, far_mode=False)
    _export_lod("w1_pump_hut_mid", max_tris=4000, detail=False, far_mode=False)
    _export_lod("w1_pump_hut_far", max_tris=1000, detail=False, far_mode=True)
    _export_solid()


if __name__ == "__main__":
    build_all()
