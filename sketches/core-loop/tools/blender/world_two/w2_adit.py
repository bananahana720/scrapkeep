"""Secret housing #1 (World 2): w2_adit.glb + _mid + _far + _solid.

Old mine mouth carved into a unified bluff of CC0 rock scans (Poly Haven):
  - `namaqualand_cliff_02` (stratified overhanging brow)
  - `namaqualand_cliff_01` (flank buttress walls)
  - `mountainside`         (steep rear ridge closing the chamber)
  - `namaqualand_boulder_03`, `namaqualand_boulder_04`, `boulder_01` (skirts, spoil & roof)

Fits secret fronts `crust_wall` (10.01 x 7.97 x 2.61) and `plank_dam` (12.66 x 4.18 x 2.79):
  - Opening (Godot -Z mouth): 10.3 m wide x 8.1 m high, dead-level floor at y = 0.0.
  - Inner chamber:            13.0 m wide x 8.3 m high x 10.5 m deep (+Z into rock).
  - Foot reaches -2.5 m below floor level so it seats cleanly into sloped 34-deg Pit walls.
  - Physical hint (visible from 40 m): two rusted rails at exact `pit_ore_cart.glb` gauge
    (±1.094 m = 2.19 m centre-to-centre) emerge straight out of the mouth to z = -10.5 m
    and stop at a dirt lip / wheel chock, with a rocky spoil heap piled to the right.
  - Story inside (tucked left, middle 6 m clear): miner's bench, stacked tool crates,
    and an unlit hanging iron oil lamp on the inner timber set.

Materials: `world_rock` (no texture; cover mask R=dust, G=wet, B=varnish),
           `w2_timber_beam`, `sluice_iron`.
Budgets:   near <= 14,000 T, mid <= 4,000 T, far <= 1,000 T, solid closed proxy.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/w2_adit.py
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
W1_DIR = os.path.join(BLENDER_DIR, "world_one")
for _d in (HERE, BLENDER_DIR, W1_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)

import _scan_rock as sr  # noqa: E402
from _scan_rock import g  # noqa: E402
from _ph_common import Part, cbox, gbeam, hn, mix3  # noqa: E402
import common  # noqa: E402

# Exact rail gauge measured from pit_ore_cart.glb wheel treads
RAIL_HALF_GAUGE = 1.094

# Colours for timber & iron vertex-shade multipliers
C_TIMBER_DK = (0.48, 0.36, 0.26)
C_TIMBER_MD = (0.64, 0.49, 0.36)
C_TIMBER_LT = (0.76, 0.62, 0.46)
C_IRON_RAIL = (0.42, 0.40, 0.38)
C_IRON_RUST = (0.50, 0.28, 0.18)
C_IRON_DK = (0.20, 0.20, 0.21)
C_LAMP_BRASS = (0.68, 0.54, 0.28)


def _setup_slots():
    common.reset()
    common.SLOTS["world_rock"] = {"vc": True, "rough": 0.92, "metal": 0.0}
    common.SLOTS["w2_timber_beam"] = {"vc": True, "rough": 0.88, "metal": 0.0}
    common.SLOTS["sluice_iron"] = {"vc": True, "rough": 0.66, "metal": 0.58}


def _build_master_rock():
    """Assemble CC0 scans strictly outside the mouth (10.3 x 8.1) and room (13.0 x 8.3 x 10.2),
    then fuse via ONE OpenVDB voxel remesh -> zero booleans, zero crossing faces, zero leaks!"""
    left_grp, right_grp, top_grp, back_grp = [], [], [], []

    # 1. Left rock flank wall (clamped strictly x <= -5.25 at mouth, <= -6.55 inside room)
    c1l = sr.load_closed_scan("namaqualand_cliff_01", 16000, thicken=3.2)
    sr.place_blender(c1l, (-9.8, -1.8, -2.0), rot_deg=(0, -4, 140), scale=(1.55, 1.85, 2.35))
    left_grp.append(c1l)
    b4l = sr.load_closed_scan("namaqualand_boulder_04", 12000, thicken=0.0)
    sr.place_blender(b4l, (-9.2, 1.6, -2.2), rot_deg=(0, 8, -32), scale=(3.5, 3.0, 3.3))
    left_grp.append(b4l)
    b1l = sr.load_closed_scan("boulder_01", 12000, thicken=0.0)
    sr.place_blender(b1l, (-10.0, -6.2, 2.8), rot_deg=(-10, 6, -24), scale=(6.8, 7.2, 6.8))
    left_grp.append(b1l)
    tal_l = sr.load_closed_scan("namaqualand_boulder_04", 10000, thicken=0.0)
    sr.place_blender(tal_l, (-8.8, 4.6, -2.1), rot_deg=(6, -8, 125), scale=(2.1, 2.0, 1.15))
    left_grp.append(tal_l)

    # 2. Right rock flank wall + spoil heap (clamped strictly x >= +5.25 at mouth, >= +6.55 inside room)
    c1r = sr.load_closed_scan("namaqualand_cliff_01", 16000, thicken=3.2)
    sr.place_blender(c1r, (9.8, -2.2, -1.8), rot_deg=(0, 4, -40), scale=(1.55, 1.80, 2.45))
    right_grp.append(c1r)
    b3r = sr.load_closed_scan("namaqualand_boulder_03", 12000, thicken=0.0)
    sr.place_blender(b3r, (9.2, 2.0, -2.0), rot_deg=(0, -8, 42), scale=(3.3, 2.8, 3.3))
    right_grp.append(b3r)
    b1r = sr.load_closed_scan("boulder_01", 12000, thicken=0.0)
    sr.place_blender(b1r, (10.0, -6.4, 3.0), rot_deg=(8, -6, 32), scale=(6.8, 7.2, 6.8))
    right_grp.append(b1r)
    spoil1 = sr.load_closed_scan("namaqualand_boulder_03", 10000, thicken=0.0)
    sr.place_blender(spoil1, (8.6, 5.2, -1.8), rot_deg=(4, 10, 68), scale=(2.8, 3.0, 1.55))
    right_grp.append(spoil1)
    spoil2 = sr.load_closed_scan("namaqualand_boulder_04", 10000, thicken=0.0)
    sr.place_blender(spoil2, (11.2, 3.6, -2.0), rot_deg=(-6, 4, -18), scale=(2.4, 2.6, 1.35))
    right_grp.append(spoil2)

    # 3. Overhanging stratified cliff brow & cave roof (clamped strictly y >= 8.20 m!)
    c2 = sr.load_closed_scan("namaqualand_cliff_02", 26000, thicken=4.2)
    sr.place_blender(c2, (-0.3, -2.2, 8.6), rot_deg=(-8, 2, 0), scale=(1.22, 1.75, 1.15))
    top_grp.append(c2)
    b4t = sr.load_closed_scan("namaqualand_boulder_04", 12000, thicken=0.0)
    sr.place_blender(b4t, (-1.6, -5.8, 9.6), rot_deg=(-6, 4, -12), scale=(6.8, 6.4, 3.0))
    top_grp.append(b4t)
    b3t = sr.load_closed_scan("namaqualand_boulder_03", 12000, thicken=0.0)
    sr.place_blender(b3t, (4.0, -6.2, 9.8), rot_deg=(4, -6, 18), scale=(6.4, 6.2, 2.9))
    top_grp.append(b3t)

    # 4. Steep sealed rear cliff wall (clamped strictly gz >= +10.20 m!)
    ms = sr.load_closed_scan("mountainside", 24000, thicken=4.8)
    sr.place_blender(ms, (-0.8, -13.6, -2.4), rot_deg=(0, 0, 185), scale=(2.85, 1.75, 1.75))
    back_grp.append(ms)
    b_back_l = sr.load_closed_scan("boulder_01", 12000, thicken=0.0)
    sr.place_blender(b_back_l, (-4.2, -13.4, 3.4), rot_deg=(8, 6, 18), scale=(8.0, 5.2, 7.6))
    back_grp.append(b_back_l)
    b_back_r = sr.load_closed_scan("boulder_01", 12000, thicken=0.0)
    sr.place_blender(b_back_r, (4.6, -13.6, 3.8), rot_deg=(-6, -8, -22), scale=(8.0, 5.2, 7.6))
    back_grp.append(b_back_r)

    # Pre-clamp every group strictly outside the opening & room BEFORE voxel remesh!
    for o in left_grp:
        sr.clamp_scan_region(o, max_x=-5.60, room_expand=(1.6, 6.65), floor_y=-2.5)
    for o in right_grp:
        sr.clamp_scan_region(o, min_x=+5.60, room_expand=(1.6, 6.65), floor_y=-2.5)
    for o in top_grp:
        sr.clamp_scan_region(o, min_y=8.25, floor_y=-2.5)
    for o in back_grp:
        sr.clamp_scan_region(o, min_z=10.20, floor_y=-2.5)

    parts = left_grp + right_grp + top_grp + back_grp
    rock = sr.voxel_unify_and_carve(parts, "adit_master", None, trim_bottom_y=-2.5, voxel_size=0.30)
    return rock


def _add_timber_sets_and_lagging(part, detail=True):
    """Three battered timber mine sets framing the portal + sagging cracked lintel + roof lagging."""
    # Portal set slightly proud at mouth (z = -0.35), inner sets at z = +2.8 and z = +6.0
    sets = [
        (-0.35, 5.35, 7.75, 0.28),   # front portal set: sagged down 0.28 m at mid-span!
        ( 2.85, 5.45, 7.82, 0.14),   # middle set
        ( 6.05, 5.55, 7.88, 0.08),   # rear room set
    ]
    for si, (gz, hw, h_top, sag) in enumerate(sets):
        # Battered square timber posts leaning slightly inward toward top
        for sx in (-1.0, 1.0):
            foot = (sx * (hw + 0.28), -0.35, gz)
            head = (sx * (hw - 0.18), h_top, gz)
            gbeam(part, "w2_timber_beam", foot, head, 0.56, C_TIMBER_MD if si == 0 else C_TIMBER_DK, h=0.56)
            # Foot mud-sill block embedded firmly into floor level
            cbox(part, "w2_timber_beam", (0.95, 0.42, 0.90), (sx * (hw + 0.22), 0.12, gz), C_TIMBER_DK, ch=0.03)
            # Diagonal knee brace (tucked high in upper corner so opening stays clear!)
            if detail:
                gbeam(
                    part, "w2_timber_beam",
                    (sx * (hw - 0.10), h_top - 1.65, gz),
                    (sx * (hw - 1.55), h_top - sag * 0.45, gz),
                    0.34, C_TIMBER_LT if si == 0 else C_TIMBER_MD, h=0.34,
                )
            # Rusted iron bolt gusset plate at post-lintel corner
            if detail:
                cbox(part, "sluice_iron", (0.58, 0.62, 0.64), (sx * (hw - 0.18), h_top - 0.08, gz), C_IRON_RUST, ch=0.02)

        # Heavy sagging lintel split into two slightly angled halves meeting at sagging center!
        mid_y = h_top - sag
        gbeam(part, "w2_timber_beam", (-(hw + 0.35), h_top, gz), (0.04, mid_y, gz), 0.58, C_TIMBER_LT if si == 0 else C_TIMBER_MD, h=0.62)
        gbeam(part, "w2_timber_beam", (-0.04, mid_y, gz), (+(hw + 0.35), h_top, gz), 0.58, C_TIMBER_MD, h=0.62)
        # Iron scabbing plate holding the sagging cracked lintel together!
        if detail and si == 0:
            cbox(part, "sluice_iron", (1.28, 0.48, 0.68), (0.0, mid_y, gz), C_IRON_RUST, ch=0.02)

    # Overhead plank lagging spanning between portal sets
    if detail:
        for k in range(6):
            lx = -4.2 + k * 1.68
            cbox(part, "w2_timber_beam", (1.15, 0.22, 6.8), (lx, 8.02, 2.85), C_TIMBER_DK if k % 2 else C_TIMBER_MD, ch=0.02)
        # Portal brow guard planks catching light from 40 m
        for k in range(5):
            lx = -4.0 + k * 2.0
            cbox(part, "w2_timber_beam", (1.82, 0.55, 0.22), (lx, 8.15, -0.58), C_TIMBER_LT if k % 2 else C_TIMBER_MD, ch=0.02)


def _add_rails_and_sleepers(part, detail=True):
    """Two rusted steel rails at exact pit_ore_cart.glb gauge (±1.094 m), running out and stopping."""
    z_start = -10.5
    z_end = 9.0
    length = z_end - z_start
    z_mid = 0.5 * (z_start + z_end)
    # Flush low rail profile (0.14 m tall, sits cleanly on embedded sleepers so ball rolls over effortlessly)
    for sx in (-1.0, 1.0):
        rx = sx * RAIL_HALF_GAUGE
        cbox(part, "sluice_iron", (0.16, 0.14, length), (rx, 0.08, z_mid), C_IRON_RAIL, ch=0.015)
        # Bent steel end stop-chock where the track terminates outside at z = -10.5
        if detail:
            cbox(part, "sluice_iron", (0.34, 0.34, 0.36), (rx, 0.17, z_start + 0.18), C_IRON_RUST, ch=0.02, rot=(0.25, 0.0, sx * 0.18))
    # Cross-sleepers embedded flush with floor level (top sits at y = 0.02 m -> no bump!)
    step = 1.15 if detail else 2.3
    z = z_start + 0.5
    i = 0
    while z <= z_end - 0.5:
        yaw = (hn(17, i) - 0.5) * 0.08
        cbox(part, "w2_timber_beam", (3.10, 0.16, 0.32), (0.0, -0.05, z), C_TIMBER_DK if i % 2 else C_TIMBER_MD, ch=0.02, rot=(0.0, yaw, 0.0))
        z += step
        i += 1


def _add_interior_story_props(part):
    """Telling story props tucked strictly along the LEFT inner wall (middle 6 m completely clear!):
    miner's bench, small stack of tool crates, and an unlit hanging oil lamp on set #2."""
    # Miner's bench (x = -4.95, z = 4.6)
    cbox(part, "w2_timber_beam", (0.72, 0.12, 2.20), (-4.95, 0.62, 4.6), C_TIMBER_MD, ch=0.015)
    for dz in (-0.85, 0.85):
        cbox(part, "w2_timber_beam", (0.62, 0.62, 0.16), (-4.95, 0.30, 4.6 + dz), C_TIMBER_DK, ch=0.015)
    # Two small stacked timber tool crates tucked behind bench (x = -5.1, z = 7.2)
    cbox(part, "w2_timber_beam", (1.10, 0.88, 1.10), (-5.10, 0.44, 7.2), C_TIMBER_MD, ch=0.02, rot=(0.0, 0.12, 0.0))
    cbox(part, "w2_timber_beam", (0.86, 0.72, 0.86), (-5.05, 1.24, 7.3), C_TIMBER_LT, ch=0.02, rot=(0.0, -0.22, 0.0))
    cbox(part, "sluice_iron", (1.14, 0.10, 1.14), (-5.10, 0.44, 7.2), C_IRON_DK, ch=0.01, rot=(0.0, 0.12, 0.0))
    # Unlit hanging oil lamp on the inner timber post at (-4.82, 3.8, 2.85)
    gbeam(part, "sluice_iron", (-5.18, 4.25, 2.85), (-4.72, 4.18, 2.85), 0.07, C_IRON_DK)
    gbeam(part, "sluice_iron", (-4.72, 4.18, 2.85), (-4.72, 3.82, 2.85), 0.04, C_IRON_DK)
    cbox(part, "sluice_iron", (0.34, 0.44, 0.34), (-4.72, 3.60, 2.85), C_LAMP_BRASS, ch=0.04)
    cbox(part, "sluice_iron", (0.44, 0.10, 0.44), (-4.72, 3.86, 2.85), C_IRON_DK, ch=0.01)


def _add_flat_threshold_floor(part):
    """Thin flat stone/dirt floor apron flush at y = 0.0 across mouth & chamber for smooth 30 m/s rolling."""
    # Top face strictly at y = 0.00 (no lip, no step!), thickness 0.35 m buried downward
    cbox(part, "world_rock", (12.6, 0.36, 13.5), (0.0, -0.18, 3.8), (0.85, 0.28, 0.08), ch=0.01)


def _add_far_portal(part):
    """Lightweight portal frame + two rail strips for w2_adit_far (<= 1,000 T total)."""
    # Simple un-beveled front portal set (ch=0 -> 12 tris each!)
    for sx in (-1.0, 1.0):
        cbox(part, "w2_timber_beam", (0.62, 8.3, 0.62), (sx * 5.42, 3.85, -0.35), C_TIMBER_MD, ch=0.0)
        # Embed rails firmly below y=0 (no sleepers in far LOD) so L35 sees solid ground contact!
        cbox(part, "sluice_iron", (0.20, 0.24, 19.5), (sx * RAIL_HALF_GAUGE, 0.03, -0.75), C_IRON_RAIL, ch=0.0)
    cbox(part, "w2_timber_beam", (11.6, 0.68, 0.64), (0.0, 7.75, -0.35), C_TIMBER_LT, ch=0.0)


def _export_lod(rock_src, tag, rock_tris, max_tris, detail=True, with_props=True, far_mode=False):
    root = common.empty(tag)
    rock = sr.decimate_and_clean(rock_src, rock_tris, "Rock", keep_largest=True)
    rock.parent = root

    acc = Part("TimberAndIron")
    if far_mode:
        _add_far_portal(acc)
    else:
        _add_timber_sets_and_lagging(acc, detail=detail)
        _add_rails_and_sleepers(acc, detail=detail)
        if with_props:
            _add_interior_story_props(acc)
    bmesh.ops.recalc_face_normals(acc.bm, faces=acc.bm.faces[:])
    acc_obj = acc.to_object(origin=(0.0, 0.0, 0.0), parent=root)
    acc_obj.name = "Fixtures"
    sr.keep_single_color_attr(acc_obj, "Color")

    # Merge flush y=0 floor slab directly into Rock, then paint strictly ONE COLOR_0 cover mask!
    flr = Part("Floor")
    _add_flat_threshold_floor(flr)
    bmesh.ops.recalc_face_normals(flr.bm, faces=flr.bm.faces[:])
    flr_obj = flr.to_object(origin=(0.0, 0.0, 0.0), parent=None)
    bpy.ops.object.select_all(action="DESELECT")
    rock.select_set(True)
    flr_obj.select_set(True)
    bpy.context.view_layer.objects.active = rock
    bpy.ops.object.join()
    rock.name = "Rock"
    sr.paint_world_rock_cover(rock, wet_below_y=0.65, cave_z_min=-0.2, slot_name="world_rock")

    # Loose spoil/talus boulders at foot on `world_rock_loose` (tilted beds in shader!)
    loose_tris = 280 if detail else (140 if not far_mode else 56)
    loose = sr.build_loose_boulders([
        ("namaqualand_boulder_04", loose_tris, (-8.4, -0.45, -4.6), (6, -8, 125), (2.2, 2.0, 1.35)),
        ("namaqualand_boulder_03", loose_tris, (8.6, -0.30, -5.2), (4, 10, 68), (2.6, 2.8, 1.55)),
        ("namaqualand_boulder_04", max(48, loose_tris // 2), (10.8, -0.50, -3.4), (-6, 4, -18), (2.2, 2.4, 1.30)),
    ], name="LooseRock", wet_below_y=0.65, cave_z_min=-0.2)
    loose.parent = root

    if tag == "w2_adit":
        sr.raycast_opening_godot(rock, xs=(-4.2, -2.0, 0.0, 2.0, 4.2), ys=(0.8, 2.8, 5.2, 7.0), gz_from=-18.0, gz_clear_to=9.5)
        sr.raycast_backwall_godot(rock, xs=(-4.2, -2.0, 0.0, 2.0, 4.2), ys=(0.8, 2.8, 5.2, 7.0), gz_from=-18.0, gz_min=9.5, gz_max=13.5)

    sr.print_stats(root, tag, max_tris=max_tris)
    dst = os.path.join(common.MODELS, "world_two", f"{tag}.glb")
    common.export(root, dst)


def _export_solid_proxy(rock_src):
    """Simple closed collision proxy matching the opening (10.3 x 8.1), room (13 x 8.3 x 10.5)
    and flat floor y = 0.0 within 0.3 m."""
    root = common.empty("w2_adit_solid")
    p = Part("Solid")
    # Flat floor slab (top = 0.0)
    cbox(p, "world_rock", (26.0, 2.5, 16.0), (0.0, -1.25, 4.5), (0.5, 0.0, 0.0), ch=0.0)
    # Left solid flank wall (inner face at x = -5.15 at mouth, widens slightly past z=1.5)
    cbox(p, "world_rock", (7.8, 13.0, 14.5), (-9.05, 6.5, 4.5), (0.5, 0.0, 0.0), ch=0.0)
    # Right solid flank wall (inner face at x = +5.15)
    cbox(p, "world_rock", (7.8, 13.0, 14.5), (9.05, 6.5, 4.5), (0.5, 0.0, 0.0), ch=0.0)
    # Overhanging roof block (bottom face at y = 8.10!)
    cbox(p, "world_rock", (14.0, 5.2, 13.5), (0.0, 10.7, 4.2), (0.5, 0.0, 0.0), ch=0.0)
    # Thick back rock wall (inner face at z = +10.5!)
    cbox(p, "world_rock", (24.0, 13.0, 4.0), (0.0, 6.5, 12.5), (0.5, 0.0, 0.0), ch=0.0)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=root)
    sr.print_stats(root, "w2_adit_solid", max_tris=600)
    dst = os.path.join(common.MODELS, "world_two", "w2_adit_solid.glb")
    common.export(root, dst)


def build_all():
    _setup_slots()
    rock_master = _build_master_rock()
    _export_lod(rock_master, "w2_adit", rock_tris=8800, max_tris=14000, detail=True, with_props=True)
    _export_lod(rock_master, "w2_adit_mid", rock_tris=2400, max_tris=4000, detail=False, with_props=False)
    _export_lod(rock_master, "w2_adit_far", rock_tris=600, max_tris=1000, detail=False, with_props=False, far_mode=True)
    _export_solid_proxy(rock_master)
    bpy.data.objects.remove(rock_master, do_unlink=True)


if __name__ == "__main__":
    build_all()
