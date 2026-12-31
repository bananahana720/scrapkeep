"""Build the Flume bridge warning bell (flume_bridge_bell) and crew hut (whole + 18-piece broken set).

Round 2 updates matching exact contract from fpa-w8-flume-ride-opus (Godot frame: Y up, +X rider right, +Z oncoming):
  Blender (x, y, z) -> Godot (x, z, -y)

1. flume_bridge_bell:
   - Origin = top of right-hand trough rim (7.3 m right of trough middle, 10 m above floor).
   - Post & knee brace stay cleanly outside: X >= +0.60 everywhere below Godot Y = +1.0.
   - Beam & brace stay at Godot Y >= +1.0 (Blender Z >= +1.0) wherever X < +0.6.
   - Steep pale-wood pitched roof over bell (eaves at Z >= 2.05, clear of 100-deg swing arc).
   - Hangers ONLY from beam down to axle (nothing below Godot Y = +0.50).
   - Hit_bell axle (axis X) at Godot (-1.3, +0.5, 0.0) -> Blender (-1.3, 0.0, +0.5).
   - Bell mouth 1.96 m outer dia (<= 2.0 m), axle-to-mouth 1.94 m (mouth at Godot Y = -1.44 >= -1.5).
   - Pull rope ends at Godot Y = -1.80 (0.36 m under mouth, <= 0.4 m).
   - 1:1 cylindrical wrap UVs on upper verdigris patina band so rainwater streaks run vertically with zero repeat.
   - Hit_clapper pivot inside crown (axis X). Free 100-deg swing along -Z (+Y Blender).

2. flume_bridge_hut (+ flume_bridge_hut_broken):
   - Origin = middle of floor. 3.4 m (X) x 6.0 m (Z / Blender Y) x ~3.6 m (+ tall crooked stovepipe).
   - Walls & posts lean 3.5 deg for a weathered, mended-for-years shelter look.
   - Roof: 6 overlapping tin sheets (3 per slope, mix of weathered zinc + faded rusty tin_rust), one lifted at the edge.
   - Washing line with 3 draped cloths running from +Z front roof eave to a tilted front post (visible at 25 m).
   - Door on +Z end (Blender -Y) hinged on its own node (Hut_door, Godot Y axis / Blender Z axis).
   - Windows on +Z end (with SceneLamp empty) and -X side facing the trough.
   - SmokeEmit empty at crooked stovepipe rain cap (ride attaches smoke and stops it when hut breaks).
   - Broken set: exact 18 named Piece_* nodes, each centered on its own middle, same frame.
     Walls built from individual vertical boards with 10-40 cm staggered splintered broken ends and
     several boards hanging askew by one nail; roof pieces keep their overlapping bent tin sheets.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/scenes/build_flume_bridge.py
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(SKETCH_ROOT, "assets", "models", "park", "scenes", "flume")

sys.path.insert(0, HERE)
import build_dam_scenes as ds  # noqa: E402
import build_flume_scenes as bf  # noqa: E402

ds.MAT_DEFS.setdefault("scene_bronze_patina", (0.28, 0.42, 0.35, 1.0, 0.78, 0.50))
ds.MAT_DEFS.setdefault("scene_timber_grey", (0.68, 0.69, 0.71, 1.0, 0.94, 0.0))
ds.MAT_DEFS.setdefault("scene_tin_rust", (0.52, 0.39, 0.31, 1.0, 0.80, 0.45))


def _export_objs_lods(scene_id, objs):
    os.makedirs(OUT_DIR, exist_ok=True)

    def write_glb(sel, path):
        bpy.ops.object.select_all(action="DESELECT")
        for o in sel:
            o.select_set(True)
        bpy.context.view_layer.objects.active = sel[0]
        bpy.ops.export_scene.gltf(
            filepath=path,
            export_format="GLB",
            use_selection=True,
            export_apply=False,
            export_texcoords=True,
            export_normals=True,
            export_materials="EXPORT",
            export_yup=True,
        )

    def count_tris(o):
        return sum(max(0, len(p.vertices) - 2) for p in o.data.polygons) if o.type == "MESH" else 0

    def make_decimated(o, ratio):
        cp = o.copy()
        if o.type == "MESH":
            cp.data = o.data.copy()
        bpy.context.collection.objects.link(cp)
        if o.type == "MESH" and not o.name.startswith("Hit_clapper"):
            mod = cp.modifiers.new("Dec", "DECIMATE")
            mod.ratio = ratio
            bpy.ops.object.select_all(action="DESELECT")
            cp.select_set(True)
            bpy.context.view_layer.objects.active = cp
            bpy.ops.object.modifier_apply(modifier=mod.name)
        return cp

    slots = sorted({m.name for o in objs if o.type == "MESH" for m in o.data.materials if m is not None})
    for suf, ratio in (("", 1.0), ("_lod1", 0.50), ("_lod2", 0.24)):
        sel = objs if ratio >= 1.0 else [make_decimated(o, ratio) for o in objs]
        p = os.path.join(OUT_DIR, f"{scene_id}{suf}.glb")
        write_glb(sel, p)
        tot = sum(count_tris(o) for o in sel)
        print(f"BRIDGE_EXPORT {scene_id}{suf}: {tot} tris ({len(sel)} nodes), slots={len(slots)} {slots}, {os.path.getsize(p)} B")
        if ratio < 1.0:
            for o in sel:
                bpy.data.objects.remove(o, do_unlink=True)


def _lathe_bell_band(name, profile, segs, slot, center_xy=(0.0, 0.0), z_offset=0.0, cyl_uv=False, thick=0.105):
    """Lathe a hollow bell ring. With cyl_uv=True, assigns 1:1 cylindrical wrap UVs:
    u = angle/tau (no repeat around bell), v = 1 at crown -> 0 at bottom (so after glTF V-flip
    the top of the PNG sits at the crown and rainwater streaks run straight down).
    """
    bm = bmesh.new()
    cx, cy = center_xy
    rings_o, rings_i = [], []
    for r, z in profile:
        ro, ri = [], []
        r_in = max(0.08, r - thick)
        for i in range(segs):
            a = i * math.tau / segs
            ca, sa = math.cos(a), math.sin(a)
            ro.append(bm.verts.new((cx + ca * r, cy + sa * r, z + z_offset)))
            ri.append(bm.verts.new((cx + ca * r_in, cy + sa * r_in, z + z_offset + 0.025)))
        rings_o.append(ro)
        rings_i.append(ri)

    uv_layer = bm.loops.layers.uv.new("UVMap") if cyl_uv else None
    n_k = len(profile) - 1

    def set_quad_uv(face, u0, u1, v0, v1):
        if uv_layer is None:
            return
        uvs = ((u0, v0), (u0, v1), (u1, v1), (u1, v0))
        for loop, uv in zip(face.loops, uvs):
            loop[uv_layer].uv = uv

    for k in range(n_k):
        v0 = 1.0 - (k / n_k)
        v1 = 1.0 - ((k + 1) / n_k)
        for i in range(segs):
            ni = (i + 1) % segs
            u0 = i / segs
            u1 = (i + 1) / segs
            fo = bm.faces.new((rings_o[k][i], rings_o[k + 1][i], rings_o[k + 1][ni], rings_o[k][ni]))
            set_quad_uv(fo, u0, u1, v0, v1)
            fi = bm.faces.new((rings_i[k][ni], rings_i[k + 1][ni], rings_i[k + 1][i], rings_i[k][i]))
            set_quad_uv(fi, u1, u0, v0, v1)
    for i in range(segs):
        ni = (i + 1) % segs
        u0, u1 = i / segs, (i + 1) / segs
        ft = bm.faces.new((rings_o[0][i], rings_o[0][ni], rings_i[0][ni], rings_i[0][i]))
        set_quad_uv(ft, u0, u1, 0.96, 1.0)
        fb = bm.faces.new((rings_i[-1][i], rings_i[-1][ni], rings_o[-1][ni], rings_o[-1][i]))
        set_quad_uv(fb, u0, u1, 0.0, 0.05)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    if not cyl_uv:
        ds._grain_uv(o, 0.75)
    o.data.materials.append(ds.mat(slot))
    return o


def _box_uv_sheet(obj, scale_u=0.52, scale_v=0.52):
    """Map corrugated tin sheets 1:1 along sheet length (U) and width (V) so ribs run down the slope."""
    me = obj.data
    uv = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = (co.y * scale_u + 0.5, co.x * scale_v + 0.5)


def _check_bell_contract(static_obj, hit_bell, ax_x, ax_z, mouth_z, rope_bot_z):
    """Print exact contract checks for fpa-w8-flume-ride-opus."""
    # Check static parts: X < 0.6 must have Z >= 1.0 (excluding hangers strictly inside X=[-1.95,-0.65] down to ax_z=0.5)
    min_beam_z = 99.0
    min_post_x_below_1 = 99.0
    for v in static_obj.data.vertices:
        w = static_obj.matrix_world @ v.co
        if w.z < 0.99:
            # Allow only steel hangers ending at/above axle Z=0.50 near bell yoke ends
            is_hanger = (-2.05 <= w.x <= -0.55) and (w.z >= ax_z - 0.01)
            if not is_hanger:
                min_post_x_below_1 = min(min_post_x_below_1, w.x)
        if w.x < 0.60 and not ((-2.05 <= w.x <= -0.55) and (w.z >= ax_z - 0.01)):
            min_beam_z = min(min_beam_z, w.z)
    # Check Hit_bell bounding dia & lowest point
    xs = [(hit_bell.matrix_world @ v.co).x for v in hit_bell.data.vertices]
    zs = [(hit_bell.matrix_world @ v.co).z for v in hit_bell.data.vertices]
    # Mouth diameter from vertices near mouth_z
    mouth_xs = [(hit_bell.matrix_world @ v.co).x for v in hit_bell.data.vertices if abs((hit_bell.matrix_world @ v.co).z - mouth_z) < 0.08]
    mouth_dia = (max(mouth_xs) - min(mouth_xs)) if mouth_xs else 0.0
    print(f"BELL_CONTRACT axle_godot=({ax_x:.2f},{ax_z:.2f},0.00) mouth_dia={mouth_dia:.3f}m "
          f"mouth_godot_y={mouth_z:.3f} rope_godot_y={rope_bot_z:.3f} "
          f"min_beam_godot_y_for_x<0.6={min_beam_z:.3f} min_post_x_below_y1={min_post_x_below_1:.3f} "
          f"hit_bell_min_y={min(zs):.3f} hit_bell_x_span=({min(xs):.2f},{max(xs):.2f})")


# ---------- Bridge Piece 1: flume_bridge_bell (1.96 m works bell + steep pale-wood roof) ----------

def build_flume_bridge_bell():
    ds.reset_scene()
    s = []
    # Post stands cleanly OUTSIDE the rim at X >= +0.60 (centered at X = +1.22).
    px = 1.22
    ax_x = -1.30   # Godot X = -1.30
    ax_z = 0.50    # Godot Y = +0.50
    arm_z = 1.26   # Beam bottom = 1.08 >= +1.00 wherever X < +0.60!
    eave_z = 2.08  # Roof eaves well above 100-deg bell swing arc!
    peak_z = 3.72  # Tall crisp steep gable silhouette against sky/rock at 60 m!

    # Heavy bolted steel base saddle anchored down onto the rim deck (inner face X = 0.72 >= +0.60).
    s.append(ds.chamfer_box("b_foot", (0.96, 2.38, 0.30), (px, 0.0, 0.15), (0, 0, 0), 0.012, "scene_steel_pipe"))
    # Twin tall raked pale silver-grey timber gantry posts (stay strictly at X >= +0.76)
    s.append(bf.tube_between("post_f", (px, -0.84, 0.24), (px, -0.54, eave_z + 0.12), 0.20, 6, "scene_timber_grey"))
    s.append(bf.tube_between("post_b", (px, 0.84, 0.24), (px, 0.54, eave_z + 0.12), 0.20, 6, "scene_timber_grey"))
    s.append(ds.chamfer_box("post_tie_lo", (0.36, 1.38, 0.22), (px, 0.0, 1.00), (0, 0, 0), 0.008, "scene_timber_grey"))
    s.append(ds.chamfer_box("post_tie_hi", (0.36, 1.18, 0.24), (px, 0.0, eave_z), (0, 0, 0), 0.008, "scene_timber_grey"))
    # Rear upright carrying ridge rafter
    s.append(ds.chamfer_box("post_cap", (0.48, 1.36, 0.24), (px, 0.0, eave_z + 0.16), (0, 0, 0), 0.01, "scene_steel_pipe"))

    # Strong pale-wood cantilever beam (Z = 1.08..1.44, strictly >= +1.00 for X < +0.60!)
    s.append(ds.chamfer_box("arm_top", (3.88, 0.34, 0.36), (-0.18, 0.0, arm_z), (0, 0, 0), 0.012, "scene_timber_grey"))
    s.append(ds.chamfer_box("arm_cap", (3.94, 0.42, 0.08), (-0.18, 0.0, arm_z + 0.20), (0, 0, 0), 0.006, "scene_steel_pipe"))
    # Lower knee brace strictly at X >= +0.64 (bottom 1.06, 0.44 -> top 0.72, 1.12; radius 0.09 -> min X >= 0.63!)
    s.append(bf.tube_between("brace_in", (1.06, 0.0, 0.44), (0.72, 0.0, arm_z - 0.12), 0.09, 6, "scene_timber_grey"))
    # Upper diagonal tension strut rising from cantilever nose to gantry roof collar (stays well ABOVE arm_z!)
    s.append(bf.tube_between("strut_up", (px - 0.10, 0.0, eave_z + 0.08), (-1.92, 0.0, arm_z + 0.14), 0.11, 6, "scene_steel_pipe"))
    # Outer vertical king-post hanger framing the roof gable directly over the bell
    s.append(ds.chamfer_box("gable_post_l", (0.24, 0.24, eave_z - arm_z + 0.16), (-1.94, 0.0, (eave_z + arm_z) * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"))
    s.append(ds.chamfer_box("gable_post_r", (0.24, 0.24, eave_z - arm_z + 0.16), (-0.66, 0.0, (eave_z + arm_z) * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"))

    # Small steep pale-wood pitched gable roof FACING the oncoming rider (+Z Godot / -Y Blender)!
    # Ridge runs along Y (-0.82..+0.82) so at 60 m straight down the trough the player reads a razor-sharp
    # steep A-frame gable peak against the sky, framing the dark 1.96 m bronze bell right beneath it.
    # Compact Y width (-0.82..+0.82) at Z >= 2.04 keeps the entire 100-deg swing arc at Y=1.94 totally free!
    peak_x = -0.34
    r_depth = 1.82  # along Blender Y (-0.91..+0.91)
    span_half = 2.06  # roof extends from X = -2.40 to +1.72
    eave_l_x = peak_x - span_half
    eave_r_x = peak_x + span_half
    s.append(ds.chamfer_box("roof_eave_l", (0.24, r_depth, 0.20), (eave_l_x + 0.08, 0.0, eave_z + 0.06), (0, 0, 0), 0.008, "scene_timber_grey"))
    s.append(ds.chamfer_box("roof_eave_r", (0.24, r_depth, 0.20), (eave_r_x - 0.08, 0.0, eave_z + 0.06), (0, 0, 0), 0.008, "scene_timber_grey"))
    slope_ang = math.atan2(peak_z - eave_z, span_half)  # crisp ~39 deg pitched alpine belfry gable!
    slope_w = math.hypot(peak_z - eave_z, span_half) + 0.26
    mid_z = (eave_z + peak_z) * 0.5 + 0.06
    # Thick pale-wood roof slopes + dark steel ridge cap
    s.append(ds.chamfer_box("roof_l", (slope_w, r_depth + 0.14, 0.14), (peak_x - span_half * 0.5, 0.0, mid_z), (0.0, -slope_ang, 0.0), 0.010, "scene_timber_grey"))
    s.append(ds.chamfer_box("roof_r", (slope_w, r_depth + 0.14, 0.14), (peak_x + span_half * 0.5, 0.0, mid_z), (0.0, slope_ang, 0.0), 0.010, "scene_timber_grey"))
    s.append(ds.chamfer_box("roof_ridge", (0.30, r_depth + 0.26, 0.20), (peak_x, 0.0, peak_z + 0.10), (0, 0, 0), 0.010, "scene_steel_pipe"))
    # Crisp front & rear gable truss frames facing oncoming rider (+Z)
    for gy in (-0.72, 0.72):
        s.append(bf.tube_between("g_rafter_l", (eave_l_x + 0.06, gy, eave_z + 0.06), (peak_x, gy, peak_z + 0.02), 0.10, 6, "scene_timber_grey"))
        s.append(bf.tube_between("g_rafter_r", (eave_r_x - 0.06, gy, eave_z + 0.06), (peak_x, gy, peak_z + 0.02), 0.10, 6, "scene_timber_grey"))
        s.append(ds.chamfer_box("g_tie", (span_half * 1.92, 0.16, 0.16), (peak_x, gy, eave_z + 0.08), (0, 0, 0), 0.006, "scene_timber_grey"))
        s.append(ds.chamfer_box("g_king", (0.16, 0.14, peak_z - eave_z), (peak_x, gy, (eave_z + peak_z) * 0.5 + 0.02), (0, 0, 0), 0.006, "scene_timber_grey"))

    # Steel hangers dropping strictly from beam (Z=1.26) down to axle (Z=+0.50), NOTHING below Z=+0.50!
    h_bot = ax_z
    h_top = arm_z + 0.04
    h_h = h_top - h_bot
    for dx in (-0.64, 0.64):
        s.append(ds.chamfer_box("hanger", (0.15, 0.24, h_h), (ax_x + dx, 0.0, (h_top + h_bot) * 0.5), (0, 0, 0), 0.005, "scene_steel_pipe"))
        # Upper pillow cap seated flush at Z = ax_z (bottom = 0.500 >= +0.50!)
        s.append(ds.chamfer_box("bearing_top", (0.20, 0.30, 0.16), (ax_x + dx, 0.0, ax_z + 0.08), (0, 0, 0), 0.005, "scene_steel_pipe"))

    static_obj = ds.join_parts(s, "Static_flume_bridge_bell")

    # Hit_bell: pivot EXACTLY at Godot (-1.3, +0.5, 0.0) -> Blender (-1.3, 0.0, +0.5).
    # Mouth 1.96 m outer dia (r=0.98, <= 2.0 m), mouth at Godot Y = -1.44 (1.94 m below axle, >= -1.5!).
    # Rope ends at Godot Y = -1.80 (0.36 m under mouth, <= 0.4 m!).
    bell_pivot = (ax_x, 0.0, ax_z)
    hb = [
        ds.cyl("axle", 0.085, 1.56, 12, (ax_x, 0.0, ax_z), (0, math.pi * 0.5, 0), "scene_steel_pipe", bevel=0.005),
        ds.chamfer_box("yoke", (1.18, 0.34, 0.30), (ax_x, 0.0, ax_z + 0.04), (0, 0, 0), 0.014, "scene_timber_grey"),
        ds.cyl("crown", 0.42, 0.26, 20, (ax_x, 0.0, ax_z - 0.24), slot="scene_bronze_patina", bevel=0.014),
    ]
    for bx in (-0.36, 0.36):
        hb.append(ds.chamfer_box("strap", (0.09, 0.38, 0.44), (ax_x + bx, 0.0, ax_z - 0.04), (0, 0, 0), 0.005, "scene_steel_pipe"))

    # Upper verdigris-patina bell body with 1:1 vertical rainwater streak UVs (no diamond repeat!)
    upper_prof = [
        (0.42, -0.34),
        (0.56, -0.50),
        (0.61, -0.78),
        (0.67, -1.08),
        (0.75, -1.36),
    ]
    hb.append(_lathe_bell_band("bell_patina", upper_prof, 30, "scene_bronze_patina",
                               center_xy=(ax_x, 0.0), z_offset=ax_z, cyl_uv=True, thick=0.105))

    # Lower duller aged bronze sound-bow rim (mouth at ax_z - 1.94 = -1.44, outer dia = 1.96 m EXACT!)
    lower_prof = [
        (0.75, -1.36),
        (0.84, -1.58),
        (0.94, -1.80),
        (0.98, -1.94),
    ]
    hb.append(_lathe_bell_band("bell_rim", lower_prof, 30, "scene_brass",
                               center_xy=(ax_x, 0.0), z_offset=ax_z, cyl_uv=False, thick=0.125))
    # Subtle relief bands
    for rz, rr in ((-0.52, 0.585), (-1.36, 0.768)):
        hb.append(ds.hollow_cyl("ring", rr + 0.025, rr - 0.028, 0.062, 26, (ax_x, 0.0, ax_z + rz), slot="scene_brass"))

    # Short worn pull rope <= 0.4 m under mouth -> ends at ax_z - 2.30 = -1.80 (0.36 m below mouth!)
    hb.append(ds.chamfer_box("crank", (0.11, 0.74, 0.11), (ax_x - 0.62, -0.36, ax_z), (0, 0, 0), 0.005, "scene_steel_pipe"))
    rope_pts = [
        (ax_x - 0.62, -0.68, ax_z - 0.04),
        (ax_x - 0.65, -0.71, ax_z - 0.88),
        (ax_x - 0.61, -0.68, ax_z - 1.62),
        (ax_x - 0.64, -0.70, ax_z - 2.22),
    ]
    hb.append(ds.rope_tube("pull_rope", rope_pts, radius=0.036, sides=8, slot="scene_timber_grey"))
    hb.append(ds.cyl("rope_knot", 0.072, 0.14, 10, (ax_x - 0.64, -0.70, ax_z - 2.23), slot="scene_brass", bevel=0.012))

    hit_bell = ds.join_parts(hb, "Hit_bell", origin=bell_pivot)

    # Hit_clapper: separate pivot inside crown (axis X), sized proportionally for 1.96 m bell!
    clap_pivot = (ax_x, 0.0, ax_z - 0.40)
    hc = [
        ds.cyl("cl_rod", 0.048, 1.38, 10, (ax_x, 0.0, clap_pivot[2] - 0.56), slot="scene_steel_pipe", bevel=0.004),
        ds.cyl("cl_ball", 0.185, 0.28, 16, (ax_x, 0.0, clap_pivot[2] - 1.28), slot="scene_brass", bevel=0.026),
        ds.cyl("cl_tail", 0.055, 0.16, 8, (ax_x, 0.0, clap_pivot[2] - 1.48), slot="scene_steel_pipe", bevel=0.005),
    ]
    hit_clap = ds.join_parts(hc, "Hit_clapper", origin=clap_pivot)

    _check_bell_contract(static_obj, hit_bell, ax_x, ax_z, ax_z - 1.94, ax_z - 2.30)
    _export_objs_lods("flume_bridge_bell", [static_obj, hit_bell, hit_clap])


# ---------- Bridge Piece 2: flume_bridge_hut (mended shelter + 18 splintered pieces) ----------
# Lean 3.5 deg toward +X (away from trough) so whole & broken look like a battered, repaired crew shack!

LEAN_TAN = math.tan(math.radians(3.5))  # ~0.061 m lean per metre of height -> ~0.22 m lean at roof peak!
TWIST_Y = math.radians(1.0)


def _apply_lean(objs):
    """Apply consistent 3.5-deg lean along +X as a function of Z so walls/posts/roof rack naturally together."""
    for o in objs:
        if o.type != "MESH":
            continue
        me = o.data
        for v in me.vertices:
            w = o.matrix_world @ v.co
            w.x += max(0.0, w.z) * LEAN_TAN
            # Subtle old-shed sag near center of Y span
            w.z -= 0.03 * max(0.0, 1.0 - (w.y / 3.0) ** 2) * min(1.0, max(0.0, w.z / 2.5))
            v.co = o.matrix_world.inverted() @ w
        me.update()


def _splinter_board(name, w_len, thick, z0, z1, loc_xy, along_y=False, slot="scene_timber_grey",
                    broken_top=False, broken_bot=False, tip_seed=1, hang_deg=0.0, hang_at_top=True):
    """Create a vertical wooden plank with optional jagged splintered geometry (10-40 cm stagger)
    at the top or bottom break seam, optionally hanging askew by one nail.
    """
    rng = random.Random(tip_seed)
    h = z1 - z0
    cx, cy = loc_xy
    bm = bmesh.new()
    sx = thick if along_y else w_len
    sy = w_len if along_y else thick
    # Cross-section corners around (0,0)
    hw, ht = w_len * 0.5, thick * 0.5

    def pt(u, t, z):
        # u runs along board width (-hw..+hw), t across thickness (-ht..+ht)
        if along_y:
            return (t, u, z)
        return (u, t, z)

    # 3 strips along board width so splinter tips can jag sharply at 10-40 cm stagger!
    us = [-hw, -hw * 0.34, hw * 0.34, hw]
    top_zs = [z1 for _ in us]
    bot_zs = [z0 for _ in us]
    if broken_top:
        # Staggered jagged splinters (10 to 40 cm offset per strip!)
        base_drop = rng.uniform(0.06, 0.24)
        top_zs = [z1 - base_drop - rng.uniform(-0.14, 0.20) for _ in us]
        mid_spike = rng.choice([1, 2])
        top_zs[mid_spike] += rng.uniform(0.10, 0.24)
    if broken_bot:
        base_lift = rng.uniform(0.06, 0.24)
        bot_zs = [z0 + base_lift + rng.uniform(-0.14, 0.20) for _ in us]
        mid_spike = rng.choice([1, 2])
        bot_zs[mid_spike] -= rng.uniform(0.10, 0.24)

    fb = [bm.verts.new(pt(us[i], -ht, bot_zs[i])) for i in range(len(us))]
    ft = [bm.verts.new(pt(us[i], -ht, top_zs[i])) for i in range(len(us))]
    bb = [bm.verts.new(pt(us[i], ht, bot_zs[i])) for i in range(len(us))]
    bt = [bm.verts.new(pt(us[i], ht, top_zs[i])) for i in range(len(us))]
    for i in range(len(us) - 1):
        bm.faces.new((fb[i], fb[i + 1], ft[i + 1], ft[i]))
        bm.faces.new((bb[i + 1], bb[i], bt[i], bt[i + 1]))
        bm.faces.new((ft[i], ft[i + 1], bt[i + 1], bt[i]))
        bm.faces.new((bb[i], bb[i + 1], fb[i + 1], fb[i]))
    bm.faces.new((bb[0], fb[0], ft[0], bt[0]))
    bm.faces.new((fb[-1], bb[-1], bt[-1], ft[-1]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.location = (cx, cy, 0.0)
    # Pivot askew around a single top or bottom nail on broken boards!
    if abs(hang_deg) > 0.01:
        pz = z1 - 0.14 if hang_at_top else z0 + 0.14
        pivot = Vector((cx, cy, pz))
        ang = math.radians(hang_deg)
        rot_axis = Vector((1, 0, 0)) if along_y else Vector((0, 1, 0))
        rot_m = Matrix.Rotation(ang, 4, rot_axis)
        m = Matrix.Translation(pivot) @ rot_m @ Matrix.Translation(-pivot)
        for v in me.vertices:
            v.co = m @ (Vector((cx, cy, 0.0)) + v.co)
        o.location = (0.0, 0.0, 0.0)
        me.update()
    ds._grain_uv(o, 0.85)
    o.data.materials.append(ds.mat(slot))
    return o


def _build_plank_run(prefix, u_start, u_end, fixed_coord, z0, z1, along_y=False, broken=False,
                     brk_top=False, brk_bot=False, seed=10, n_boards=None, askew_idx=()):
    """Tile a wall span with real individual vertical boards (subtle thickness/twist variation)."""
    span = u_end - u_start
    if n_boards is None:
        n_boards = max(2, int(round(span / 0.24)))
    bw = span / n_boards
    rng = random.Random(seed)
    out = []
    for i in range(n_boards):
        uc = u_start + (i + 0.5) * bw
        th = 0.088 + rng.uniform(-0.010, 0.012)
        off = rng.uniform(-0.008, 0.008)
        loc = (fixed_coord + off, uc) if along_y else (uc, fixed_coord + off)
        h_deg = rng.choice((-1.0, 1.0)) * rng.uniform(12.0, 26.0) if (broken and i in askew_idx) else 0.0
        # Broken boards stagger 10-40 cm per plank at cut edges!
        zb = z0 + (rng.uniform(0.0, 0.18) if (broken and brk_bot) else 0.0)
        zt = z1 - (rng.uniform(0.0, 0.22) if (broken and brk_top) else 0.0)
        out.append(_splinter_board(
            f"{prefix}_{i}", bw - 0.010, th, zb, zt, loc,
            along_y=along_y, slot="scene_timber_grey",
            broken_top=(broken and brk_top), broken_bot=(broken and brk_bot),
            tip_seed=seed * 97 + i * 13, hang_deg=h_deg, hang_at_top=True,
        ))
    return out


def _corrugated_roof_sheet(name, width_x, len_y, thick, loc, rot, slot, bend_deg=0.0):
    """Build a thick tin roof sheet with optional mid-sheet bend (for broken set)."""
    bm = bmesh.new()
    nx, ny = 5, 7
    top_v, bot_v = [], []
    hx, hy = width_x * 0.5, len_y * 0.5
    ht = thick * 0.5
    for iy in range(ny):
        fy = -hy + (iy / (ny - 1)) * len_y
        rt, rb = [], []
        for ix in range(nx):
            fx = -hx + (ix / (nx - 1)) * width_x
            # Real gentle corrugation wave + optional crumpled bend on broken roof pieces!
            wave = 0.018 * math.sin((ix / (nx - 1)) * math.tau * 2.0)
            bend = 0.0
            if abs(bend_deg) > 0.1:
                bend = math.tan(math.radians(bend_deg)) * max(0.0, abs(fy) - 0.25) * (1.0 if fy > 0 else -0.65)
                bend += 0.09 * math.sin(fy * 1.4 + fx * 1.8)
            rt.append(bm.verts.new((fx, fy, ht + wave + bend)))
            rb.append(bm.verts.new((fx, fy, -ht + wave + bend)))
        top_v.append(rt)
        bot_v.append(rb)
    for iy in range(ny - 1):
        for ix in range(nx - 1):
            bm.faces.new((top_v[iy][ix], top_v[iy][ix + 1], top_v[iy + 1][ix + 1], top_v[iy + 1][ix]))
            bm.faces.new((bot_v[iy][ix + 1], bot_v[iy][ix], bot_v[iy + 1][ix], bot_v[iy + 1][ix + 1]))
    for ix in range(nx - 1):
        bm.faces.new((bot_v[0][ix], bot_v[0][ix + 1], top_v[0][ix + 1], top_v[0][ix]))
        bm.faces.new((top_v[-1][ix], top_v[-1][ix + 1], bot_v[-1][ix + 1], bot_v[-1][ix]))
    for iy in range(ny - 1):
        bm.faces.new((bot_v[iy][0], top_v[iy][0], top_v[iy + 1][0], bot_v[iy + 1][0]))
        bm.faces.new((top_v[iy][-1], bot_v[iy][-1], bot_v[iy + 1][-1], top_v[iy + 1][-1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = rot
    _box_uv_sheet(o, 0.55, 0.55)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.data.materials.append(ds.mat(slot))
    return o


def _make_hut_pieces(broken=False):
    """Returns (piece_groups, door_parts, door_pivot) for whole or splintered broken hut.
    Exact 4 material slots: scene_timber_grey, scene_steel_pipe, scene_tin_rust, scene_canvas_cream.
    """
    hw, hl = 1.70, 3.00  # 3.4 m (X) x 6.0 m (Blender Y = Godot Z)
    wall_h = 2.55
    ridge_h = 3.58

    floor_o = ds.chamfer_box("floor", (3.44, 6.04, 0.16), (0.0, 0.0, 0.08), (0, 0, 0), 0.01, "scene_timber_grey")
    posts = {
        "Piece_post_nw": ds.chamfer_box("post_nw", (0.20, 0.20, wall_h), (-hw + 0.10, -hl + 0.10, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"),
        "Piece_post_ne": ds.chamfer_box("post_ne", (0.20, 0.20, wall_h), (hw - 0.10, -hl + 0.10, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"),
        "Piece_post_sw": ds.chamfer_box("post_sw", (0.20, 0.20, wall_h), (-hw + 0.10, hl - 0.10, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"),
        "Piece_post_se": ds.chamfer_box("post_se", (0.20, 0.20, wall_h), (hw - 0.10, hl - 0.10, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"),
    }

    # +Z front wall (Blender -Y = -hl): doorway x=-0.56..+0.34, lamp window x=+0.64..+1.34
    yn = -hl + 0.07
    wall_n_l = _build_plank_run("wnl", -1.68, -0.56, yn, 0.08, wall_h, along_y=False, broken=broken, brk_top=True, seed=11, n_boards=5, askew_idx=(2,))
    wall_n_l.append(ds.chamfer_box("wn_hdr", (0.98, 0.11, 0.44), (-0.11, yn, 2.33), (0, 0, 0), 0.006, "scene_timber_grey"))
    wall_n_l.append(ds.chamfer_box("wn_rail", (1.12, 0.05, 0.14), (-1.12, yn - 0.06, 0.86), (0, 0.02, 0), 0.004, "scene_timber_grey"))

    wall_n_r = (
        _build_plank_run("wnr_lo", 0.34, 1.66, yn, 0.08, 1.15, along_y=False, broken=broken, brk_top=True, seed=12, n_boards=6)
        + _build_plank_run("wnr_hi", 0.34, 1.66, yn, 1.92, wall_h, along_y=False, broken=broken, brk_bot=True, seed=13, n_boards=6, askew_idx=(1,))
        + _build_plank_run("wnr_side", 1.34, 1.66, yn, 1.10, 1.96, along_y=False, broken=broken, brk_top=False, seed=14, n_boards=2)
        + [
            ds.chamfer_box("wnr_sill", (0.84, 0.24, 0.08), (0.98, yn - 0.03, 1.14), (0, 0, 0), 0.005, "scene_canvas_cream"),
            ds.chamfer_box("wnr_head", (1.36, 0.14, 0.12), (1.00, yn, 2.51), (0, 0, 0), 0.005, "scene_timber_grey"),
            ds.chamfer_box("wnr_m1", (0.06, 0.08, 0.84), (0.98, yn, 1.53), (0, 0, 0), 0.003, "scene_steel_pipe"),
            ds.chamfer_box("wnr_m2", (0.78, 0.08, 0.06), (0.98, yn, 1.53), (0, 0, 0), 0.003, "scene_steel_pipe"),
        ]
    )

    # Planked gable triangles (crooked peak at X = -0.14)
    def gable_planks(prefix, y_pos, seed):
        out = []
        n = 11
        bw = (hw * 2.0) / n
        rng = random.Random(seed)
        for i in range(n):
            xc = -hw + (i + 0.5) * bw
            t = (xc - (-0.14)) / (hw + 0.14) if xc < -0.14 else (xc - (-0.14)) / (hw - (-0.14))
            top_z = max(wall_h + 0.06, ridge_h - abs(t) * (ridge_h - wall_h))
            out.append(_splinter_board(
                f"{prefix}_{i}", bw - 0.012, 0.085, wall_h - 0.12, top_z, (xc, y_pos),
                along_y=False, slot="scene_timber_grey",
                broken_bot=broken, tip_seed=seed * 53 + i,
                hang_deg=(rng.choice((-1.0, 1.0)) * rng.uniform(8.0, 18.0)) if (broken and i in (3, 7)) else 0.0,
            ))
        return out

    wall_n_r.extend(gable_planks("gbn", yn, 21))

    # -Z rear wall (Blender +Y = +hl) split cleanly in two multi-board slabs
    ys = hl - 0.07
    wall_s_l = _build_plank_run("wsl", -1.66, 0.0, ys, 0.08, wall_h, along_y=False, broken=broken, brk_top=True, seed=31, n_boards=7, askew_idx=(4,))
    wall_s_r = _build_plank_run("wsr", 0.0, 1.66, ys, 0.08, wall_h, along_y=False, broken=broken, brk_top=True, seed=32, n_boards=7)
    wall_s_r.extend(gable_planks("gbs", ys, 33))

    # -X side wall facing the trough with second window cutout (y = -0.96..+0.36, z = 1.15..1.92)
    xw = -hw + 0.07
    wall_w_l = _build_plank_run("wwl", -2.96, -0.96, xw, 0.08, wall_h, along_y=True, broken=broken, brk_top=True, seed=41, n_boards=8, askew_idx=(5,))
    wall_w_l.append(ds.chamfer_box("wwl_batten", (0.05, 1.85, 0.13), (xw - 0.06, -1.96, 1.24), (0.03, 0, 0), 0.004, "scene_tin_rust"))
    wall_w_r = (
        _build_plank_run("wwr_lo", -0.96, 0.36, xw, 0.08, 1.15, along_y=True, broken=broken, brk_top=True, seed=42, n_boards=5)
        + _build_plank_run("wwr_hi", -0.96, 0.36, xw, 1.92, wall_h, along_y=True, broken=broken, brk_bot=True, seed=43, n_boards=5)
        + _build_plank_run("wwr_b", 0.36, 2.96, xw, 0.08, wall_h, along_y=True, broken=broken, brk_top=True, seed=44, n_boards=10, askew_idx=(2, 7))
        + [
            ds.chamfer_box("ww_sill", (0.24, 1.38, 0.08), (xw - 0.03, -0.30, 1.14), (0, 0, 0), 0.005, "scene_canvas_cream"),
            ds.chamfer_box("ww_head", (0.14, 1.56, 0.14), (xw, -0.30, 2.50), (0, 0, 0), 0.005, "scene_timber_grey"),
            ds.chamfer_box("ww_m1", (0.08, 0.06, 0.86), (xw, -0.30, 1.53), (0, 0, 0), 0.003, "scene_steel_pipe"),
        ]
    )

    # +X outer wall split in two multi-board slabs
    xe = hw - 0.07
    wall_e_l = _build_plank_run("wel", -2.96, 0.0, xe, 0.08, wall_h, along_y=True, broken=broken, brk_top=True, seed=51, n_boards=11, askew_idx=(3,))
    wall_e_r = _build_plank_run("wer", 0.0, 2.96, xe, 0.08, wall_h, along_y=True, broken=broken, brk_top=True, seed=52, n_boards=11)

    # Roof: 6 OVERLAPPING TIN SHEETS (3 west, 3 east), different age/pitch/angle!
    # Two rusty sheets (scene_tin_rust), front-west sheet visibly LIFTED at outer eave edge!
    roof_w = [
        _corrugated_roof_sheet("rw_front", 2.26, 2.42, 0.07, (-1.04, -2.08, 3.12), (-0.03, -0.44, 0.025), "scene_tin_rust", bend_deg=(14.0 if broken else 0.0)),  # lifted!
        _corrugated_roof_sheet("rw_mid", 2.20, 2.46, 0.07, (-0.98, 0.02, 3.04), (0.015, -0.52, -0.015), "scene_steel_pipe", bend_deg=(-12.0 if broken else 0.0)),
        _corrugated_roof_sheet("rw_back", 2.24, 2.42, 0.07, (-0.96, 2.08, 3.07), (0.02, -0.55, 0.010), "scene_steel_pipe", bend_deg=(10.0 if broken else 0.0)),
    ]
    roof_e = [
        _corrugated_roof_sheet("re_front", 2.34, 2.48, 0.07, (0.86, -2.06, 3.00), (0.01, 0.48, -0.020), "scene_steel_pipe", bend_deg=(-13.0 if broken else 0.0)),
        _corrugated_roof_sheet("re_mid", 2.36, 2.46, 0.07, (0.88, 0.02, 3.04), (-0.015, 0.51, 0.018), "scene_tin_rust", bend_deg=(16.0 if broken else 0.0)),
        _corrugated_roof_sheet("re_back", 2.30, 2.40, 0.07, (0.84, 2.10, 2.98), (0.02, 0.47, -0.010), "scene_steel_pipe", bend_deg=(-10.0 if broken else 0.0)),
    ]
    roof_ridge = ds.chamfer_box("ridge_cap", (0.30, 6.72, 0.12), (-0.14, 0.0, ridge_h + 0.04), (0, 0.04, 0), 0.008, "scene_steel_pipe")

    # Interior bunk + stove & tall crooked stovepipe (100 m skyline silhouette!)
    bunk = [
        ds.chamfer_box("bunk_fr", (0.98, 2.02, 0.14), (1.02, 1.72, 0.56), (0, 0, 0), 0.008, "scene_timber_grey"),
        ds.chamfer_box("bunk_mat", (0.90, 1.92, 0.16), (1.02, 1.72, 0.66), (0, 0, 0), 0.016, "scene_canvas_cream"),
        ds.chamfer_box("bunk_leg1", (0.10, 0.10, 0.54), (0.58, 0.78, 0.27), (0, 0, 0), 0.005, "scene_timber_grey"),
        ds.chamfer_box("bunk_leg2", (0.10, 0.10, 0.54), (0.58, 2.66, 0.27), (0, 0, 0), 0.005, "scene_timber_grey"),
    ]
    pipe = [
        ds.cyl("stove", 0.30, 0.64, 14, (-0.98, 2.05, 0.48), slot="scene_steel_pipe", bevel=0.012),
        ds.cyl("pipe_lo", 0.12, 3.16, 10, (-0.98, 2.05, 2.34), slot="scene_steel_pipe", bevel=0.004),
        ds.cyl("pipe_hi", 0.12, 1.76, 10, (-0.86, 2.05, 4.60), (0.0, 0.11, 0.0), "scene_steel_pipe", bevel=0.004),
        ds.cyl("pipe_cap", 0.28, 0.06, 12, (-0.75, 2.05, 5.48), slot="scene_steel_pipe", bevel=0.004),
    ]

    # FRONT washing line (+Z ball-approach side, Blender -Y!) from front roof eave out to a tilted post!
    # Visible clearly from 25 m straight down the trough!
    post_bot = (-1.62, -6.10, 0.0)
    post_top = (-1.86, -6.42, 2.52)
    eave_anchor = (-1.78, -3.12, 2.62)
    rope_pts = [
        eave_anchor,
        (-1.80, -3.95, 2.38),
        (-1.82, -4.78, 2.26),
        (-1.84, -5.60, 2.34),
        post_top,
    ]

    def z_line_y(y_val):
        # Exact piecewise linear interpolation along rope_pts (so cloths wrap right onto rope!)
        for a, b in zip(rope_pts[:-1], rope_pts[1:]):
            if a[1] >= y_val >= b[1]:
                t = (y_val - a[1]) / (b[1] - a[1]) if abs(b[1] - a[1]) > 1e-6 else 0.0
                return a[2] + (b[2] - a[2]) * t + 0.035  # loop snugly over top of rope
        return rope_pts[-1][2] + 0.035

    def x_line_y(y_val):
        for a, b in zip(rope_pts[:-1], rope_pts[1:]):
            if a[1] >= y_val >= b[1]:
                t = (y_val - a[1]) / (b[1] - a[1]) if abs(b[1] - a[1]) > 1e-6 else 0.0
                return a[0] + (b[0] - a[0]) * t
        return rope_pts[-1][0]

    wash_front = [
        bf.tube_between("wash_post", post_bot, post_top, 0.085, 6, "scene_timber_grey"),
        bf.tube_between("wash_brace", (-1.62, -5.45, 0.02), (-1.78, -6.28, 1.32), 0.055, 6, "scene_timber_grey"),
        ds.rope_tube("wash_rope", rope_pts, radius=0.024, sides=6, slot="scene_timber_grey"),
    ]
    # 3 distinct draped cloths hanging vertically along the Y line (face broadside to -X trough & +Z approach!)
    for ci, (yc, cw, ch, seed) in enumerate(((-3.95, 0.72, 0.88, 3), (-4.82, 0.86, 1.05, 7), (-5.68, 0.66, 0.74, 11))):
        cl = ds.draped_cloth(
            f"w_cloth_{ci}", 0.0, 0.0, lambda x_loc, _yc=yc: z_line_y(_yc + x_loc),
            cw, ch, pegs=2, fold_amp=0.065, thick=0.022, hem_wave=0.05, sway_y=0.08,
            slot="scene_canvas_cream", nx=9, nz=6, seed=seed,
        )
        cl.rotation_euler = (0.0, 0.0, math.pi * 0.5 + 0.08 * (ci - 1))
        cl.location = (x_line_y(yc), yc, 0.0)
        bpy.ops.object.select_all(action="DESELECT")
        cl.select_set(True)
        bpy.context.view_layer.objects.active = cl
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        wash_front.append(cl)

    # Hinged front door on +Z end (Blender -Y): weathered vertical timber + rusty kick plate patch!
    door_parts = [
        ds.chamfer_box("d_slab", (0.88, 0.085, 2.06), (-0.11, yn, 1.12), (0, 0, 0), 0.008, "scene_timber_grey"),
        ds.chamfer_box("d_patch", (0.84, 0.105, 0.48), (-0.11, yn - 0.01, 0.36), (0, 0.03, 0), 0.004, "scene_tin_rust"),
        ds.chamfer_box("d_brace", (0.76, 0.11, 0.13), (-0.11, yn - 0.01, 1.12), (0, 0.52, 0), 0.004, "scene_timber_grey"),
        ds.chamfer_box("d_hinge_t", (0.42, 0.12, 0.07), (-0.34, yn - 0.01, 1.76), (0, 0, 0), 0.003, "scene_steel_pipe"),
        ds.chamfer_box("d_hinge_b", (0.42, 0.12, 0.07), (-0.34, yn - 0.01, 0.52), (0, 0, 0), 0.003, "scene_steel_pipe"),
        ds.chamfer_box("d_handle", (0.06, 0.14, 0.18), (0.24, yn - 0.06, 1.06), (0, 0, 0), 0.004, "scene_steel_pipe"),
    ]
    door_pivot = (-0.54, yn, 1.12)

    pieces = [
        ("Piece_post_nw", [posts["Piece_post_nw"]]),
        ("Piece_post_ne", [posts["Piece_post_ne"]]),
        ("Piece_post_sw", [posts["Piece_post_sw"]]),
        ("Piece_post_se", [posts["Piece_post_se"]]),
        ("Piece_wall_n_l", wall_n_l),
        ("Piece_wall_n_r", wall_n_r),
        ("Piece_wall_s_l", wall_s_l),
        ("Piece_wall_s_r", wall_s_r),
        ("Piece_wall_w_l", wall_w_l),
        ("Piece_wall_w_r", wall_w_r),
        ("Piece_wall_e_l", wall_e_l),
        ("Piece_wall_e_r", wall_e_r),
        ("Piece_roof_w", roof_w),
        ("Piece_roof_e", roof_e + [roof_ridge]),
        ("Piece_bunk", bunk),
        ("Piece_pipe", pipe),
        ("Piece_floor", [floor_o] + wash_front),
    ]
    all_objs = [o for (_n, lst) in pieces for o in lst] + door_parts
    _apply_lean(all_objs)
    return pieces, door_parts, door_pivot


def _leaned(pt):
    return (pt[0] + max(0.0, pt[2]) * LEAN_TAN, pt[1], pt[2])


def build_flume_bridge_hut():
    # 1. WHOLE hut: static shell + hinged Hut_door (Godot Y axis) + SceneLamp + SmokeEmit empties!
    ds.reset_scene()
    pieces, door_parts, door_pivot = _make_hut_pieces(broken=False)
    all_static = [o for (_n, lst) in pieces for o in lst]
    static_obj = ds.join_parts(all_static, "Static_flume_bridge_hut")
    door_obj = ds.join_parts(door_parts, "Hut_door", origin=_leaned(door_pivot))

    lamp_empty = bpy.data.objects.new("SceneLamp", None)
    lamp_empty.empty_display_type = "SPHERE"
    lamp_empty.empty_display_size = 0.25
    lamp_empty.location = _leaned((0.98, -2.82, 1.54))
    bpy.context.collection.objects.link(lamp_empty)

    smoke_empty = bpy.data.objects.new("SmokeEmit", None)
    smoke_empty.empty_display_type = "PLAIN_AXES"
    smoke_empty.empty_display_size = 0.35
    # Right at top of crooked stovepipe cap (before lean: (-0.75, 2.05, 5.56))
    smoke_empty.location = _leaned((-0.75, 2.05, 5.56))
    bpy.context.collection.objects.link(smoke_empty)

    print(f"HUT_MARKERS Hut_door_b={_leaned(door_pivot)} SceneLamp_b={tuple(lamp_empty.location)} SmokeEmit_b={tuple(smoke_empty.location)}")
    _export_objs_lods("flume_bridge_hut", [static_obj, door_obj, lamp_empty, smoke_empty])

    # 2. BROKEN hut: exact 18 named splintered double-sided pieces, each centered on its own middle!
    ds.reset_scene()
    pieces_b, door_b, _dp = _make_hut_pieces(broken=True)
    out_pieces = []
    for name, lst in pieces_b:
        pts = [o.matrix_world @ Vector(c) for o in lst for c in o.bound_box]
        mid = sum(pts, Vector((0, 0, 0))) / len(pts)
        out_pieces.append(ds.join_parts(lst, name, origin=tuple(mid)))
    dpts = [o.matrix_world @ Vector(c) for o in door_b for c in o.bound_box]
    dmid = sum(dpts, Vector((0, 0, 0))) / len(dpts)
    out_pieces.append(ds.join_parts(door_b, "Piece_door", origin=tuple(dmid)))
    _export_objs_lods("flume_bridge_hut_broken", out_pieces)


def main():
    build_flume_bridge_bell()
    build_flume_bridge_hut()
    print("FLUME_BRIDGE_ALL_DONE")


if __name__ == "__main__":
    main()
