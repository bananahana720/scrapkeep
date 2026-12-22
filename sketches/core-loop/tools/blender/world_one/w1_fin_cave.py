"""Secret housing #2 (World 1): w1_fin_cave.glb + _mid + _far + _solid.

A sandstone fin with a hand-worked cave in its foot, fused from CC0 Poly Haven scans:
  - `namaqualand_cliff_01` (tall jointed vertical fin flanks)
  - `namaqualand_cliff_02` (stratified overhanging brow cap)
  - `mountainside`         (steep rear ridge closing the chamber)
  - `namaqualand_boulder_03`, `namaqualand_boulder_04`, `boulder_01` (wide foot talus)

Fits secret front `brick_infill` (8.0 x 8.0 x 0.62 m):
  - Opening (Godot -Z mouth): 8.2 m wide x 8.1 m high, dead-level floor at y = 0.0.
  - Inner chamber:            11.6 m wide x 7.6 m high x 8.2 m deep (+Z into rock).
  - Foot reaches -2.5 m below floor with rubble flanks left & right.
  - Physical hint (visible from 40 m, zero glow/arrow): a dark wet seep channel painted
    into the `world_rock` G channel at the mouth lip, a low dressed stone threshold kerb,
    and two iron ring-bolts with a timber mooring peg driven into the right cheek.
  - Story inside (tucked left, middle 6 m completely clear): mason's plank worktable,
    stacked timber hod, and an unlit iron lantern on the wall.

Materials: `world_rock` (no texture; cover mask R=dust, G=wet, B=varnish),
           `canal_timber`, `sluice_iron`.
Budgets:   near <= 14,000 T / 3 D, mid <= 4,000 T / 3 D, far <= 1,000 T / 3 D, solid <= 600 T / 1 D.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/w1_fin_cave.py
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
for _d in (HERE, BLENDER_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)

import _scan_rock as sr  # noqa: E402
from _ph_common import Part, cbox, gbeam  # noqa: E402
import common  # noqa: E402

C_TIMBER_MD = (0.78, 0.72, 0.62)
C_TIMBER_DK = (0.58, 0.52, 0.44)
C_IRON_DK = (0.24, 0.24, 0.25)
C_IRON_RUST = (0.48, 0.27, 0.17)


def _setup_slots():
    common.reset()
    common.SLOTS["world_rock"] = {"vc": True, "rough": 0.92, "metal": 0.0}
    common.SLOTS["canal_timber"] = {"vc": True, "rough": 0.86, "metal": 0.0}
    common.SLOTS["sluice_iron"] = {"vc": True, "rough": 0.68, "metal": 0.56}


def _build_master_rock():
    """Tall narrow sandstone FIN (~35 m tall, ~1/3 narrower at top, sheer left cliff face,
    top edge broken in two clear steps) with a cave in its foot (zero booleans!)."""
    left_grp, right_grp, top_grp, back_grp = [], [], [], []

    # Sheer vertical LEFT wall rising straight past y = 30 m (knife-edge fin flank!)
    c1l = sr.load_closed_scan("namaqualand_cliff_01", 16000, thicken=2.8)
    sr.place_blender(c1l, (-7.8, -1.6, -2.0), rot_deg=(0, 1, 148), scale=(0.95, 1.55, 4.45))
    left_grp.append(c1l)
    c1l_top = sr.load_closed_scan("namaqualand_cliff_01", 12000, thicken=2.6)
    sr.place_blender(c1l_top, (-7.2, -3.4, 15.5), rot_deg=(0, 2, 152), scale=(0.72, 1.25, 2.35))
    left_grp.append(c1l_top)
    b1l = sr.load_closed_scan("boulder_01", 10000, thicken=0.0)
    sr.place_blender(b1l, (-8.0, -5.2, 2.6), rot_deg=(-6, 2, -18), scale=(4.6, 5.8, 6.2))
    left_grp.append(b1l)

    # RIGHT flank stepped lower in TWO weathered sandstone shoulders (lower fin step ~19-21 m!)
    c1r = sr.load_closed_scan("namaqualand_cliff_01", 16000, thicken=2.8)
    sr.place_blender(c1r, (8.0, -1.8, -1.8), rot_deg=(0, 4, -38), scale=(1.05, 1.50, 2.55))
    right_grp.append(c1r)
    b1r = sr.load_closed_scan("boulder_01", 10000, thicken=0.0)
    sr.place_blender(b1r, (8.2, -5.4, 2.8), rot_deg=(6, -5, 26), scale=(5.0, 5.6, 5.8))
    right_grp.append(b1r)

    # Two-step broken fin crest: HIGH left knife peak (~33 m) + LOWER right shoulder (~21 m)
    c2_high = sr.load_closed_scan("namaqualand_cliff_02", 20000, thicken=3.6)
    sr.place_blender(c2_high, (-3.6, -2.6, 17.5), rot_deg=(-4, 2, 2), scale=(0.64, 1.35, 2.25))
    top_grp.append(c2_high)
    c2_low = sr.load_closed_scan("namaqualand_cliff_02", 16000, thicken=3.4)
    sr.place_blender(c2_low, (3.2, -2.8, 10.6), rot_deg=(-6, -3, -4), scale=(0.68, 1.30, 1.35))
    top_grp.append(c2_low)
    b4t = sr.load_closed_scan("namaqualand_boulder_04", 10000, thicken=0.0)
    sr.place_blender(b4t, (-1.0, -4.6, 12.2), rot_deg=(-4, 4, -10), scale=(5.0, 4.8, 3.8))
    top_grp.append(b4t)

    # Thick sealed back slab strictly behind gz = +8.5 m (also tapering upward with fin)
    ms = sr.load_closed_scan("mountainside", 22000, thicken=4.4)
    sr.place_blender(ms, (-0.4, -11.6, -2.4), rot_deg=(0, 0, 184), scale=(2.15, 1.50, 2.35))
    back_grp.append(ms)
    b_back = sr.load_closed_scan("boulder_01", 12000, thicken=0.0)
    sr.place_blender(b_back, (0.0, -11.8, 3.6), rot_deg=(4, -4, 14), scale=(8.2, 4.8, 7.6))
    back_grp.append(b_back)

    for o in left_grp:
        sr.clamp_scan_region(o, max_x=-4.25, room_expand=(1.2, 5.85), floor_y=-2.5)
    for o in right_grp:
        sr.clamp_scan_region(o, min_x=+4.25, room_expand=(1.2, 5.85), floor_y=-2.5)
    for o in top_grp:
        sr.clamp_scan_region(o, min_y=8.22, floor_y=-2.5)
    for o in back_grp:
        sr.clamp_scan_region(o, min_z=8.55, floor_y=-2.5)

    return sr.voxel_unify_and_carve(left_grp + right_grp + top_grp + back_grp, "fin_master", None, trim_bottom_y=-2.5, voxel_size=0.34)


def _add_handwork_fixtures(part, detail=True, far_mode=False):
    """Hand-placed stone threshold lintel prop, iron mooring rings on right cheek,
    and interior mason's worktable & lantern (middle 6 m completely clear)."""
    # Heavy hand-fitted weathered timber lintel tucked inside the mouth brow at z=-0.25
    cbox(part, "canal_timber", (9.2, 0.56, 0.62), (0.0, 7.82, -0.25), C_TIMBER_MD, ch=0.0 if far_mode else 0.03)
    # Iron ring-bolt & timber tie-post driven into the right cheek (physical clue from 40 m!)
    cbox(part, "canal_timber", (0.36, 1.35, 0.36), (4.35, 0.58, -1.65), C_TIMBER_DK, ch=0.0 if far_mode else 0.02)
    cbox(part, "sluice_iron", (0.42, 0.14, 0.42), (4.35, 1.12, -1.65), C_IRON_RUST, ch=0.0 if far_mode else 0.015)
    if detail:
        # Timber mooring/ladder post seated into floor holding both iron cheek rings
        cbox(part, "canal_timber", (0.30, 5.2, 0.30), (4.32, 2.40, -0.65), C_TIMBER_DK, ch=0.015)
        for ry in (2.2, 4.4):
            cbox(part, "sluice_iron", (0.34, 0.28, 0.34), (4.24, ry, -0.65), C_IRON_DK, ch=0.02)
            cbox(part, "sluice_iron", (0.14, 0.42, 0.42), (4.10, ry - 0.14, -0.65), C_IRON_RUST, ch=0.015)
        # Interior mason's plank worktable (x = -4.6, z = 4.5, clear of middle 6 m!)
        cbox(part, "canal_timber", (0.95, 0.12, 2.30), (-4.60, 0.88, 4.5), C_TIMBER_MD, ch=0.015)
        for dz in (-0.9, 0.9):
            cbox(part, "canal_timber", (0.85, 0.86, 0.14), (-4.60, 0.42, 4.5 + dz), C_TIMBER_DK, ch=0.015)
        # Stacked timber hod / crate & timber prop post carrying unlit iron lantern on left inner wall
        cbox(part, "canal_timber", (0.92, 0.68, 0.92), (-4.70, 0.34, 6.8), C_TIMBER_DK, ch=0.02, rot=(0.0, 0.18, 0.0))
        cbox(part, "canal_timber", (0.34, 4.2, 0.34), (-5.02, 1.90, 3.2), C_TIMBER_DK, ch=0.015)
        gbeam(part, "sluice_iron", (-4.96, 3.60, 3.2), (-4.42, 3.56, 3.2), 0.08, C_IRON_DK)
        gbeam(part, "sluice_iron", (-4.45, 3.58, 3.2), (-4.45, 3.38, 3.2), 0.05, C_IRON_DK)
        cbox(part, "sluice_iron", (0.30, 0.42, 0.30), (-4.45, 3.25, 3.2), C_IRON_RUST, ch=0.03)


def _add_floor(part):
    # Flush flat floor at y = 0.0 across mouth & chamber (no step/lip for 30 m/s ball)
    cbox(part, "world_rock", (11.2, 0.36, 11.4), (0.0, -0.18, 3.0), (0.85, 0.25, 0.08), ch=0.01)


def _export_lod(rock_src, tag, rock_tris, max_tris, detail=True, far_mode=False):
    root = common.empty(tag)
    rock = sr.decimate_and_clean(rock_src, rock_tris, "Rock", keep_largest=True)
    rock.parent = root

    flr = Part("Floor")
    _add_floor(flr)
    bmesh.ops.recalc_face_normals(flr.bm, faces=flr.bm.faces[:])
    flr_obj = flr.to_object(origin=(0.0, 0.0, 0.0), parent=None)
    bpy.ops.object.select_all(action="DESELECT")
    rock.select_set(True)
    flr_obj.select_set(True)
    bpy.context.view_layer.objects.active = rock
    bpy.ops.object.join()
    rock.name = "Rock"
    # Paint strictly ONE COLOR_0 cover mask AFTER joining floor so zero COLOR_1 leaks!
    sr.paint_world_rock_cover(rock, wet_below_y=0.95, cave_z_min=-0.2, slot_name="world_rock")

    # Separate loose CC0 foot boulders on `world_rock_loose` (tilted beds in shader!)
    loose_tris = 320 if detail else (160 if not far_mode else 64)
    loose = sr.build_loose_boulders([
        ("namaqualand_boulder_04", loose_tris, (-7.6, -0.35, -2.4), (8, -6, -28), (2.4, 2.2, 1.9)),
        ("namaqualand_boulder_03", loose_tris, (7.8, -0.30, -2.2), (-6, 8, 36), (2.5, 2.1, 1.8)),
        ("namaqualand_boulder_04", max(48, loose_tris // 2), (9.8, -0.55, -0.4), (10, 4, 88), (1.7, 1.8, 1.2)),
    ], name="LooseRock", wet_below_y=0.95, cave_z_min=-0.2)
    loose.parent = root

    fix = Part("Fixtures")
    _add_handwork_fixtures(fix, detail=detail, far_mode=far_mode)
    bmesh.ops.recalc_face_normals(fix.bm, faces=fix.bm.faces[:])
    fobj = fix.to_object(origin=(0.0, 0.0, 0.0), parent=root)
    fobj.name = "Fixtures"
    sr.keep_single_color_attr(fobj, "Color")

    if tag == "w1_fin_cave":
        sr.raycast_opening_godot(rock, xs=(-3.4, -1.6, 0.0, 1.6, 3.4), ys=(0.8, 2.8, 5.2, 7.0), gz_from=-14.0, gz_clear_to=8.0)
        sr.raycast_backwall_godot(rock, xs=(-3.4, -1.6, 0.0, 1.6, 3.4), ys=(0.8, 2.8, 5.2, 7.0), gz_from=-14.0, gz_min=7.8, gz_max=11.8)

    sr.print_stats(root, tag, max_tris=max_tris)
    common.export(root, os.path.join(common.MODELS, "world_one", f"{tag}.glb"))


def _export_solid():
    root = common.empty("w1_fin_cave_solid")
    p = Part("Solid")
    cbox(p, "world_rock", (20.0, 2.5, 14.0), (0.0, -1.25, 3.8), (0.5, 0.0, 0.0), ch=0.0)
    cbox(p, "world_rock", (6.2, 13.5, 12.2), (-7.2, 6.75, 3.8), (0.5, 0.0, 0.0), ch=0.0)
    cbox(p, "world_rock", (6.2, 13.5, 12.2), (7.2, 6.75, 3.8), (0.5, 0.0, 0.0), ch=0.0)
    cbox(p, "world_rock", (11.6, 5.5, 11.4), (0.0, 10.85, 3.6), (0.5, 0.0, 0.0), ch=0.0)
    cbox(p, "world_rock", (19.0, 13.5, 3.6), (0.0, 6.75, 10.3), (0.5, 0.0, 0.0), ch=0.0)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=root)
    sr.print_stats(root, "w1_fin_cave_solid", max_tris=600)
    common.export(root, os.path.join(common.MODELS, "world_one", "w1_fin_cave_solid.glb"))


def build_all():
    _setup_slots()
    rock_master = _build_master_rock()
    _export_lod(rock_master, "w1_fin_cave", rock_tris=9600, max_tris=14000, detail=True, far_mode=False)
    _export_lod(rock_master, "w1_fin_cave_mid", rock_tris=2800, max_tris=4000, detail=False, far_mode=False)
    _export_lod(rock_master, "w1_fin_cave_far", rock_tris=640, max_tris=1000, detail=False, far_mode=True)
    _export_solid()
    bpy.data.objects.remove(rock_master, do_unlink=True)


if __name__ == "__main__":
    build_all()
