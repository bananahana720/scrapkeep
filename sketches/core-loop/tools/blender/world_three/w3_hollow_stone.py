"""Secret housing #5c (World 3): w3_hollow_stone.glb + _mid + _far + _solid.

A pale wind-worn Highdraft rock arch with a hollow window right through its foot:
  - Opening (Godot -Z mouth): 5.8 m wide x 5.8 m high, dead-level floor at y = 0.0.
  - Inner chamber:            9.0 m wide x 6.5 m high x 7.0 m deep (+Z into rock).
  - Fits secret front `iron_hatch` (5.6 x 5.6 x 0.5 m).
  - Fused from CC0 Poly Haven scans (`namaqualand_cliff_01`, `mountainside`, `namaqualand_boulder_03/04`,
    `boulder_01`) via zero-boolean `clamp_scan_region` + single OpenVDB voxel remesh.
  - Foot reaches -2.5 m below floor with wind-scoured rubble shoulders left & right.
  - Physical hint (visible from 40 m): clean arched stone lintel frame & iron mooring
    cleat + ash timber sill framing the dark foot hollow.
  - Story inside (tucked left, middle 6 m clear): ash crate & unlit cast-bronze lantern.

Materials: `world_rock` (no texture; cover mask R=dust, G=wet, B=varnish),
           `ash_beam`, `cast_bronze` (strictly 3 draws!).
"""
import os
import sys

import bmesh
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
W1_DIR = os.path.join(BLENDER_DIR, "world_one")
for _d in (HERE, BLENDER_DIR, W1_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)

import _scan_rock as sr  # noqa: E402
from _ph_common import Part, cbox  # noqa: E402
import common  # noqa: E402

C_ASH = (0.88, 0.85, 0.79)
C_BRONZE = (0.76, 0.62, 0.38)
C_BRONZE_DK = (0.48, 0.38, 0.24)


def _setup_slots():
    common.reset()
    common.SLOTS["world_rock"] = {"vc": True, "rough": 0.90, "metal": 0.0}
    common.SLOTS["ash_beam"] = {"vc": True, "rough": 0.84, "metal": 0.02}
    common.SLOTS["cast_bronze"] = {"vc": True, "rough": 0.48, "metal": 0.72}


def _build_master_rock():
    left_grp, right_grp, top_grp, back_grp = [], [], [], []

    c1l = sr.load_closed_scan("namaqualand_cliff_01", 14000, thicken=2.8)
    sr.place_blender(c1l, (-7.2, -1.2, -2.0), rot_deg=(0, -4, 146), scale=(1.15, 1.50, 2.35))
    left_grp.append(c1l)
    b4l = sr.load_closed_scan("namaqualand_boulder_04", 10000, thicken=0.0)
    sr.place_blender(b4l, (-6.8, 1.8, -2.2), rot_deg=(0, 6, -24), scale=(2.5, 2.4, 2.4))
    left_grp.append(b4l)
    b1l = sr.load_closed_scan("boulder_01", 10000, thicken=0.0)
    sr.place_blender(b1l, (-7.4, -4.8, 2.2), rot_deg=(-6, 4, -20), scale=(4.8, 5.2, 5.4))
    left_grp.append(b1l)

    c1r = sr.load_closed_scan("namaqualand_cliff_01", 14000, thicken=2.8)
    sr.place_blender(c1r, (7.4, -1.4, -1.8), rot_deg=(0, 4, -34), scale=(1.18, 1.48, 2.45))
    right_grp.append(c1r)
    b3r = sr.load_closed_scan("namaqualand_boulder_03", 10000, thicken=0.0)
    sr.place_blender(b3r, (7.0, 2.0, -2.0), rot_deg=(0, -6, 32), scale=(2.4, 2.3, 2.3))
    right_grp.append(b3r)
    b1r = sr.load_closed_scan("boulder_01", 10000, thicken=0.0)
    sr.place_blender(b1r, (7.6, -4.8, 2.4), rot_deg=(6, -6, 26), scale=(4.8, 5.2, 5.4))
    right_grp.append(b1r)

    # Rounded wind-scoured hoodoo cap bridging above y = 5.9 m
    b4t = sr.load_closed_scan("namaqualand_boulder_04", 12000, thicken=0.0)
    sr.place_blender(b4t, (-1.2, -3.2, 7.6), rot_deg=(-6, 8, -14), scale=(6.2, 5.2, 3.0))
    top_grp.append(b4t)
    b3t = sr.load_closed_scan("namaqualand_boulder_03", 12000, thicken=0.0)
    sr.place_blender(b3t, (2.2, -3.6, 8.2), rot_deg=(4, -6, 22), scale=(5.8, 4.8, 2.8))
    top_grp.append(b3t)

    # Thick sealed rear rock wall strictly behind gz = +7.2 m (overlapping both flanks + top)
    ms = sr.load_closed_scan("mountainside", 18000, thicken=4.2)
    sr.place_blender(ms, (0.0, -9.8, -2.0), rot_deg=(0, 0, 182), scale=(2.10, 1.45, 1.70))
    back_grp.append(ms)
    b_back_l = sr.load_closed_scan("boulder_01", 10000, thicken=0.0)
    sr.place_blender(b_back_l, (-3.6, -10.2, 3.0), rot_deg=(6, 4, 18), scale=(7.2, 4.8, 6.8))
    back_grp.append(b_back_l)
    b_back_r = sr.load_closed_scan("boulder_01", 10000, thicken=0.0)
    sr.place_blender(b_back_r, (3.6, -10.2, 3.2), rot_deg=(-4, -6, -16), scale=(7.2, 4.8, 6.8))
    back_grp.append(b_back_r)

    for o in left_grp:
        sr.clamp_scan_region(o, max_x=-3.10, room_expand=(1.0, 4.60), floor_y=-2.5)
    for o in right_grp:
        sr.clamp_scan_region(o, min_x=+3.10, room_expand=(1.0, 4.60), floor_y=-2.5)
    for o in top_grp:
        sr.clamp_scan_region(o, min_y=6.05, floor_y=-2.5)
    for o in back_grp:
        sr.clamp_scan_region(o, min_z=7.25, floor_y=-2.5)

    return sr.voxel_unify_and_carve(left_grp + right_grp + top_grp + back_grp, "hollow_master", None, trim_bottom_y=-2.5, voxel_size=0.28)


def _export_lod(rock_src, tag, rock_tris, max_tris, detail=True, far_mode=False):
    root = common.empty(tag)
    rock = sr.decimate_and_clean(rock_src, rock_tris, "Rock", keep_largest=True)
    rock.parent = root

    flr = Part("Floor")
    cbox(flr, "world_rock", (8.8, 0.36, 9.8), (0.0, -0.18, 2.4), (0.90, 0.08, 0.05), ch=0.0)
    bmesh.ops.recalc_face_normals(flr.bm, faces=flr.bm.faces[:])
    flr_obj = flr.to_object(origin=(0.0, 0.0, 0.0), parent=None)
    bpy.ops.object.select_all(action="DESELECT")
    rock.select_set(True)
    flr_obj.select_set(True)
    bpy.context.view_layer.objects.active = rock
    bpy.ops.object.join()
    rock.name = "Rock"
    # Paint strictly ONE COLOR_0 cover mask AFTER joining floor!
    sr.paint_world_rock_cover(rock, wet_below_y=0.35, cave_z_min=-0.2, slot_name="world_rock")

    # Separate loose CC0 foot boulders on `world_rock_loose` (tilted beds in shader!)
    loose_tris = 280 if detail else (140 if not far_mode else 56)
    loose = sr.build_loose_boulders([
        ("namaqualand_boulder_03", loose_tris, (-6.6, -0.35, -2.0), (4, -8, -32), (2.2, 2.0, 1.8)),
        ("namaqualand_boulder_04", loose_tris, (6.8, -0.30, -1.8), (-6, 6, 40), (2.3, 2.0, 1.7)),
    ], name="LooseRock", wet_below_y=0.35, cave_z_min=-0.2)
    loose.parent = root

    fix = Part("Fixtures")
    ch = 0.0 if far_mode else 0.02
    # Pale ash frame sill + grounded cast-bronze mooring stanchion holding tie ring on front right cheek
    cbox(fix, "ash_beam", (7.8, 0.42, 0.48), (0.0, 5.72, -0.25), C_ASH, ch=ch)
    cbox(fix, "cast_bronze", (0.24, 2.65, 0.24), (3.25, 1.15, -0.45), C_BRONZE_DK, ch=ch)
    cbox(fix, "cast_bronze", (0.38, 0.34, 0.38), (3.25, 2.2, -0.45), C_BRONZE, ch=ch)
    if detail:
        cbox(fix, "ash_beam", (0.92, 0.80, 0.92), (-3.50, 0.40, 4.6), C_ASH, ch=0.02)
        cbox(fix, "cast_bronze", (0.22, 2.95, 0.22), (-3.65, 1.35, 2.8), C_BRONZE_DK, ch=0.02)
        cbox(fix, "cast_bronze", (0.34, 0.38, 0.34), (-3.65, 2.6, 2.8), C_BRONZE, ch=0.02)
    bmesh.ops.recalc_face_normals(fix.bm, faces=fix.bm.faces[:])
    fobj = fix.to_object(origin=(0.0, 0.0, 0.0), parent=root)
    fobj.name = "Fixtures"
    sr.keep_single_color_attr(fobj, "Color")

    if tag == "w3_hollow_stone":
        sr.raycast_opening_godot(rock, xs=(-2.2, -1.0, 0.0, 1.0, 2.2), ys=(0.8, 2.8, 4.8), gz_from=-12.0, gz_clear_to=6.8)
        sr.raycast_backwall_godot(rock, xs=(-2.2, -1.0, 0.0, 1.0, 2.2), ys=(0.8, 2.8, 4.8), gz_from=-12.0, gz_min=6.8, gz_max=10.5)

    sr.print_stats(root, tag, max_tris=max_tris)
    common.export(root, os.path.join(common.MODELS, "world_three", f"{tag}.glb"))


def _export_solid():
    root = common.empty("w3_hollow_stone_solid")
    p = Part("Solid")
    cbox(p, "world_rock", (14.5, 2.5, 11.5), (0.0, -1.25, 3.2), (0.5, 0.0, 0.0), ch=0.0)
    cbox(p, "world_rock", (4.5, 10.0, 10.2), (-5.2, 5.0, 3.2), (0.5, 0.0, 0.0), ch=0.0)
    cbox(p, "world_rock", (4.5, 10.0, 10.2), (5.2, 5.0, 3.2), (0.5, 0.0, 0.0), ch=0.0)
    cbox(p, "world_rock", (10.5, 4.2, 9.6), (0.0, 7.9, 3.2), (0.5, 0.0, 0.0), ch=0.0)
    cbox(p, "world_rock", (14.0, 10.0, 2.8), (0.0, 5.0, 8.6), (0.5, 0.0, 0.0), ch=0.0)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=root)
    sr.print_stats(root, "w3_hollow_stone_solid", max_tris=600)
    common.export(root, os.path.join(common.MODELS, "world_three", "w3_hollow_stone_solid.glb"))


def build_all():
    _setup_slots()
    rock_master = _build_master_rock()
    _export_lod(rock_master, "w3_hollow_stone", rock_tris=9600, max_tris=14000, detail=True, far_mode=False)
    _export_lod(rock_master, "w3_hollow_stone_mid", rock_tris=2800, max_tris=4000, detail=False, far_mode=False)
    _export_lod(rock_master, "w3_hollow_stone_far", rock_tris=650, max_tris=1000, detail=False, far_mode=True)
    _export_solid()
    bpy.data.objects.remove(rock_master, do_unlink=True)


if __name__ == "__main__":
    build_all()
