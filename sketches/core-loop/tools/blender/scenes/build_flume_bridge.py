"""Build the Flume bridge warning bell (flume_bridge_bell) and crew hut (whole + 17-piece broken set).

Matches exact geometry contract from fpa-w8-flume-ride-opus (Godot frame: Y up, +X rider right, +Z oncoming):
  Blender (x, y, z) -> Godot (x, z, -y)

1. flume_bridge_bell:
   - Origin = top of right-hand trough rim (7.3 m right of trough middle, 10 m above floor).
   - Post & bracket stay outside (X >= +0.6) or over rim (Godot Y >= +0.4 / Blender Z >= +0.4).
   - NO timber lower than Godot Y=+0.4 at X<+0.6 — only steel hanger + bronze bell.
   - Yoke axle (Hit_bell pivot, axis X) at Godot (-1.1, -0.5, 0.0) -> Blender (-1.1, 0.0, -0.5).
   - Bell mouth ~1.20 m dia near Godot Y=-1.7. Swings cleanly along -Z up to 100 deg.
   - Hit_clapper pivot inside crown (axis X). Worn pull rope <= 0.8 m below mouth.

2. flume_bridge_hut (+ flume_bridge_hut_broken):
   - Origin = middle of floor. 3.4 m (X) x 6.0 m (Z) x ~3.6 m high (+ tall stove pipe silhouette).
   - Door on +Z end (Blender -Y), hinged on its own node (Hut_door, Godot Y axis / Blender Z axis).
   - Windows: +Z end (with SceneLamp) and -X side facing the trough.
   - Whole set: bunk, stove + tall crooked pipe, hanging washing beside door, tin roof.
   - Broken set: 17 large double-sided pieces (Piece_*), each with origin at its own middle, same frame.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/scenes/build_flume_bridge.py
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(SKETCH_ROOT, "assets", "models", "park", "scenes", "flume")

sys.path.insert(0, HERE)
import build_dam_scenes as ds  # noqa: E402
import build_flume_scenes as bf  # noqa: E402

ds.MAT_DEFS.setdefault("scene_bronze_patina", (0.28, 0.42, 0.35, 1.0, 0.72, 0.58))
ds.MAT_DEFS.setdefault("scene_timber_grey", (0.68, 0.69, 0.71, 1.0, 0.94, 0.0))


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
        if o.type == "MESH":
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


def _lathe_bell_band(name, profile, segs, slot, center_xy=(0.0, 0.0), z_offset=0.0):
    bm = bmesh.new()
    th = 0.082
    cx, cy = center_xy
    rings_o, rings_i = [], []
    for r, z in profile:
        ro, ri = [], []
        r_in = max(0.06, r - th)
        for i in range(segs):
            a = i * math.tau / segs
            ca, sa = math.cos(a), math.sin(a)
            ro.append(bm.verts.new((cx + ca * r, cy + sa * r, z + z_offset)))
            ri.append(bm.verts.new((cx + ca * r_in, cy + sa * r_in, z + z_offset + 0.02)))
        rings_o.append(ro)
        rings_i.append(ri)
    for k in range(len(profile) - 1):
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new((rings_o[k][i], rings_o[k + 1][i], rings_o[k + 1][ni], rings_o[k][ni]))
            bm.faces.new((rings_i[k][ni], rings_i[k + 1][ni], rings_i[k + 1][i], rings_i[k][i]))
    for i in range(segs):
        ni = (i + 1) % segs
        bm.faces.new((rings_o[0][i], rings_o[0][ni], rings_i[0][ni], rings_i[0][i]))
        bm.faces.new((rings_i[-1][i], rings_i[-1][ni], rings_o[-1][ni], rings_o[-1][i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    ds._grain_uv(o, 0.9)
    o.data.materials.append(ds.mat(slot))
    return o


# ---------- Bridge Piece 1: flume_bridge_bell (Hit_bell + Hit_clapper, exact rim-top origin!) ----------

def build_flume_bridge_bell():
    ds.reset_scene()
    s = []
    # Post stands cleanly OUTSIDE the rim at X >= +0.6 (centered at X = +1.05).
    px = 1.05
    post_top_z = 3.25
    # Heavy bolted steel base saddle anchored down onto the rim deck (X >= +0.6).
    s.append(ds.chamfer_box("b_foot", (0.86, 2.20, 0.30), (px, 0.0, 0.15), (0, 0, 0), 0.012, "scene_steel_pipe"))
    # Twin tall raked pale silver-grey timber gantry posts (strong 60 m silhouette!)
    s.append(bf.tube_between("post_f", (px, -0.78, 0.25), (px, -0.22, post_top_z), 0.18, 6, "scene_timber_grey"))
    s.append(bf.tube_between("post_b", (px, 0.78, 0.25), (px, 0.22, post_top_z), 0.18, 6, "scene_timber_grey"))
    s.append(ds.chamfer_box("post_tie", (0.34, 1.18, 0.22), (px, 0.0, 1.75), (0, 0, 0), 0.008, "scene_timber_grey"))
    s.append(ds.chamfer_box("post_cap", (0.58, 0.96, 0.30), (px, 0.0, post_top_z + 0.05), (0, 0, 0), 0.01, "scene_steel_pipe"))

    # Overhead cantilever arm stays strictly at Blender Z >= +0.55 (Godot Y >= +0.55, > +0.4 clearance!)
    # reaching from X = +1.05 cleanly over the rim out to X = -1.10!
    arm_z = 1.08
    s.append(ds.chamfer_box("arm_top", (2.78, 0.30, 0.32), (0.05, 0.0, arm_z), (0, 0, 0), 0.012, "scene_timber_grey"))
    s.append(ds.chamfer_box("arm_cap", (2.92, 0.44, 0.10), (0.05, 0.0, arm_z + 0.20), (0, 0, 0), 0.008, "scene_steel_pipe"))
    # Upper diagonal tension strut (stays ABOVE arm_z, zero timber in swing arc!)
    s.append(bf.tube_between("strut_up", (px - 0.06, 0.0, post_top_z - 0.15), (-0.98, 0.0, arm_z + 0.12), 0.11, 6, "scene_steel_pipe"))
    # Lower knee brace strictly at X >= +0.62!
    s.append(bf.tube_between("brace_in", (px - 0.06, 0.0, 0.44), (0.64, 0.0, arm_z - 0.10), 0.11, 6, "scene_timber_grey"))

    # Steel hanger bracket dropping cleanly from cantilever beam at X=-1.10 down to EXACT yoke axle (-1.1, 0, -0.5).
    ax_x = -1.10
    ax_z = -0.50
    for dx in (-0.56, 0.56):
        s.append(ds.chamfer_box("hanger", (0.14, 0.22, (arm_z - ax_z) + 0.14), (ax_x + dx, 0.0, (arm_z + ax_z) * 0.5), (0, 0, 0), 0.008, "scene_steel_pipe"))
        s.append(ds.cyl("bearing", 0.14, 0.20, 12, (ax_x + dx, 0.0, ax_z), (0, math.pi * 0.5, 0), "scene_steel_pipe", bevel=0.006))

    static_obj = ds.join_parts(s, "Static_flume_bridge_bell")

    # Hit_bell: pivot EXACTLY at Godot (-1.1, -0.5, 0.0) -> Blender (-1.1, 0.0, -0.5).
    # Bell mouth ~1.20 m dia near Godot Y=-1.70 (Blender Z=-1.70). Free 100-deg swing along -Z (+Y Blender).
    bell_pivot = (ax_x, 0.0, ax_z)
    hb = [
        ds.cyl("axle", 0.075, 1.48, 12, (ax_x, 0.0, ax_z), (0, math.pi * 0.5, 0), "scene_steel_pipe", bevel=0.005),
        ds.chamfer_box("yoke", (0.98, 0.28, 0.26), (ax_x, 0.0, ax_z + 0.05), (0, 0, 0), 0.012, "scene_timber_grey"),
        ds.cyl("crown", 0.28, 0.22, 18, (ax_x, 0.0, ax_z - 0.18), slot="scene_bronze_patina", bevel=0.01),
    ]
    for bx in (-0.28, 0.28):
        hb.append(ds.chamfer_box("strap", (0.08, 0.34, 0.42), (ax_x + bx, 0.0, ax_z - 0.02), (0, 0, 0), 0.005, "scene_steel_pipe"))
    # Upper verdigris-patina folds
    upper_prof = [
        (0.28, -0.26),
        (0.36, -0.36),
        (0.39, -0.54),
        (0.43, -0.74),
        (0.48, -0.92),
    ]
    hb.append(_lathe_bell_band("bell_patina", upper_prof, 26, "scene_bronze_patina", center_xy=(ax_x, 0.0), z_offset=ax_z))
    # Lower bare warm bronze sound-bow rim (mouth at ax_z - 1.20 = -1.70, outer dia ~1.22 m!)
    lower_prof = [
        (0.48, -0.92),
        (0.54, -1.06),
        (0.60, -1.16),
        (0.61, -1.21),
    ]
    hb.append(_lathe_bell_band("bell_rim", lower_prof, 26, "scene_brass", center_xy=(ax_x, 0.0), z_offset=ax_z))
    for rz, rr in ((-0.38, 0.38), (-0.92, 0.495)):
        hb.append(ds.hollow_cyl("ring", rr + 0.022, rr - 0.025, 0.048, 22, (ax_x, 0.0, ax_z + rz), slot="scene_brass"))
    # Worn hanging pull rope (<= 0.8 m under mouth -> ends at ax_z - 1.88 = -2.38, 0.68 m below mouth!).
    hb.append(ds.chamfer_box("crank", (0.10, 0.64, 0.10), (ax_x - 0.52, -0.32, ax_z), (0, 0, 0), 0.005, "scene_steel_pipe"))
    rope_pts = [(ax_x - 0.52, -0.58, ax_z - 0.04), (ax_x - 0.54, -0.60, ax_z - 0.72), (ax_x - 0.51, -0.58, ax_z - 1.38), (ax_x - 0.53, -0.59, ax_z - 1.82)]
    hb.append(ds.rope_tube("pull_rope", rope_pts, radius=0.030, sides=8, slot="scene_timber_grey"))
    hb.append(ds.cyl("rope_knot", 0.062, 0.12, 10, (ax_x - 0.53, -0.59, ax_z - 1.86), slot="scene_brass", bevel=0.01))

    hit_bell = ds.join_parts(hb, "Hit_bell", origin=bell_pivot)

    # Hit_clapper: separate pivot inside bell crown (axis X).
    clap_pivot = (ax_x, 0.0, ax_z - 0.30)
    hc = [
        ds.cyl("cl_rod", 0.034, 0.76, 10, (ax_x, 0.0, clap_pivot[2] - 0.38), slot="scene_steel_pipe", bevel=0.003),
        ds.cyl("cl_ball", 0.130, 0.21, 14, (ax_x, 0.0, clap_pivot[2] - 0.80), slot="scene_brass", bevel=0.022),
        ds.cyl("cl_tail", 0.042, 0.12, 8, (ax_x, 0.0, clap_pivot[2] - 0.94), slot="scene_steel_pipe", bevel=0.004),
    ]
    hit_clap = ds.join_parts(hc, "Hit_clapper", origin=clap_pivot)

    _export_objs_lods("flume_bridge_bell", [static_obj, hit_bell, hit_clap])


# ---------- Bridge Piece 2: flume_bridge_hut (whole + 17-piece broken set!) ----------
# Origin = middle of floor. Exact footprint: 3.4 m (X) x 6.0 m (Z / Blender Y) x ~3.6 m (+ tall crooked stovepipe).
# Door on +Z end (Blender -Y) as Hut_door (hinged on Godot Y axis / Blender Z axis).
# Windows on +Z end (SceneLamp position) and -X side facing the trough.

def _make_hut_pieces():
    """Returns (whole_static_parts, door_parts, piece_groups) where piece_groups is [(name, [objs]), ...]."""
    hw, hl = 1.70, 3.00  # 3.4 m (X) x 6.0 m (Blender Y = Godot Z)
    wt = 0.14  # substantial double-sided wall board thickness!
    wall_h = 2.55
    ridge_h = 3.58  # ~3.6 m total roof peak height!

    # Floor slab + 4 corner posts (17 named large pieces in broken set!)
    floor_o = ds.chamfer_box("floor", (3.42, 6.02, 0.16), (0.0, 0.0, 0.08), (0, 0, 0), 0.01, "scene_timber_grey")
    posts = {
        "Piece_post_nw": ds.chamfer_box("post_nw", (0.20, 0.20, wall_h), (-hw + 0.10, -hl + 0.10, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"),
        "Piece_post_ne": ds.chamfer_box("post_ne", (0.20, 0.20, wall_h), (hw - 0.10, -hl + 0.10, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"),
        "Piece_post_sw": ds.chamfer_box("post_sw", (0.20, 0.20, wall_h), (-hw + 0.10, hl - 0.10, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"),
        "Piece_post_se": ds.chamfer_box("post_se", (0.20, 0.20, wall_h), (hw - 0.10, hl - 0.10, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"),
    }

    # +Z end (Blender -Y = -hl) facing oncoming rider: doorway left (x=-0.55..+0.35), lamp window right (x=+0.65..+1.35)!
    wall_n_l = [
        ds.chamfer_box("wnl", (1.15, wt, wall_h), (-1.12, -hl + 0.07, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"),
        ds.chamfer_box("wn_hdr", (0.98, wt, 0.45), (-0.08, -hl + 0.07, 2.32), (0, 0, 0), 0.008, "scene_timber_grey"),
    ]
    # Right side with glowing lamp window cutout (z = 1.15..1.92)
    wall_n_r = [
        ds.chamfer_box("wnr_lo", (1.30, wt, 1.15), (1.05, -hl + 0.07, 0.575), (0, 0, 0), 0.008, "scene_timber_grey"),
        ds.chamfer_box("wnr_hi", (1.30, wt, 0.63), (1.05, -hl + 0.07, 2.235), (0, 0, 0), 0.008, "scene_timber_grey"),
        ds.chamfer_box("wnr_r", (0.34, wt, 0.78), (1.53, -hl + 0.07, 1.54), (0, 0, 0), 0.008, "scene_timber_grey"),
        ds.chamfer_box("wnr_sill", (0.82, 0.24, 0.08), (0.98, -hl + 0.05, 1.14), (0, 0, 0), 0.005, "scene_canvas_cream"),
        # Window mullion cross
        ds.chamfer_box("wnr_m1", (0.06, 0.08, 0.76), (0.98, -hl + 0.07, 1.53), (0, 0, 0), 0.003, "scene_steel_pipe"),
        ds.chamfer_box("wnr_m2", (0.76, 0.08, 0.06), (0.98, -hl + 0.07, 1.53), (0, 0, 0), 0.003, "scene_steel_pipe"),
    ]
    # Gable triangles (front -Y and back +Y) — slight crooked rustic pitch!
    def gable(name, y_pos, slot):
        bm = bmesh.new()
        for sy in (-wt * 0.5, wt * 0.5):
            bm.verts.new((-hw, y_pos + sy, wall_h))
            bm.verts.new((hw, y_pos + sy, wall_h))
            bm.verts.new((-0.12, y_pos + sy, ridge_h))  # slightly crooked peak!
        bm.verts.ensure_lookup_table()
        bm.faces.new((bm.verts[0], bm.verts[1], bm.verts[2]))
        bm.faces.new((bm.verts[5], bm.verts[4], bm.verts[3]))
        for a, b in ((0, 1), (1, 2), (2, 0)):
            bm.faces.new((bm.verts[a], bm.verts[b], bm.verts[b + 3], bm.verts[a + 3]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me); bm.free()
        o = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(o)
        ds._grain_uv(o, 0.65)
        o.data.materials.append(ds.mat(slot))
        return o

    wall_n_r.append(gable("gable_n", -hl + 0.07, "scene_timber_grey"))
    # -Z rear wall split in two large slabs
    wall_s_l = [ds.chamfer_box("wsl", (1.72, wt, wall_h), (-0.86, hl - 0.07, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey")]
    wall_s_r = [ds.chamfer_box("wsr", (1.72, wt, wall_h), (0.86, hl - 0.07, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"),
                gable("gable_s", hl - 0.07, "scene_timber_grey")]

    # -X side wall facing the trough with SECOND window cutout (Blender y = -0.9..+0.3, z = 1.15..1.92)
    wall_w_l = [ds.chamfer_box("wwl", (wt, 2.08, wall_h), (-hw + 0.07, -1.96, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey")]
    wall_w_r = [
        ds.chamfer_box("wwr_lo", (wt, 1.32, 1.15), (-hw + 0.07, -0.30, 0.575), (0, 0, 0), 0.008, "scene_timber_grey"),
        ds.chamfer_box("wwr_hi", (wt, 1.32, 0.63), (-hw + 0.07, -0.30, 2.235), (0, 0, 0), 0.008, "scene_timber_grey"),
        ds.chamfer_box("wwr_b", (wt, 2.66, wall_h), (-hw + 0.07, 1.67, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey"),
        ds.chamfer_box("ww_sill", (0.24, 1.32, 0.08), (-hw + 0.05, -0.30, 1.14), (0, 0, 0), 0.005, "scene_canvas_cream"),
        ds.chamfer_box("ww_m1", (0.08, 0.06, 0.76), (-hw + 0.07, -0.30, 1.53), (0, 0, 0), 0.003, "scene_steel_pipe"),
    ]
    # +X outer wall split in two large slabs
    wall_e_l = [ds.chamfer_box("wel", (wt, 3.00, wall_h), (hw - 0.07, -1.50, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey")]
    wall_e_r = [ds.chamfer_box("wer", (wt, 3.00, wall_h), (hw - 0.07, 1.50, wall_h * 0.5), (0, 0, 0), 0.008, "scene_timber_grey")]

    # Crooked pitched tin roof (two oversized overhanging sheets — HUGE 100 m silhouette!)
    roof_w = [ds.chamfer_box("roof_w", (2.15, 6.56, 0.11), (-0.98, 0.0, 3.06), (0.0, -0.52, 0.015), 0.008, "scene_steel_pipe")]
    roof_e = [ds.chamfer_box("roof_e", (2.30, 6.62, 0.11), (0.86, 0.0, 3.02), (0.0, 0.49, -0.012), 0.008, "scene_steel_pipe")]
    roof_ridge = ds.chamfer_box("ridge_cap", (0.28, 6.66, 0.12), (-0.12, 0.0, ridge_h + 0.04), (0, 0, 0), 0.008, "scene_steel_pipe")

    # Interior bunk (against +X / rear corner) + cast stove & tall crooked stovepipe (100 m skyline silhouette!)
    bunk = [
        ds.chamfer_box("bunk_fr", (0.98, 2.02, 0.12), (1.02, 1.72, 0.56), (0, 0, 0), 0.008, "scene_timber_grey"),
        ds.chamfer_box("bunk_mat", (0.90, 1.92, 0.14), (1.02, 1.72, 0.68), (0, 0, 0), 0.016, "scene_canvas_cream"),
        ds.chamfer_box("bunk_leg1", (0.10, 0.10, 0.52), (0.58, 0.78, 0.26), (0, 0, 0), 0.005, "scene_timber_grey"),
        ds.chamfer_box("bunk_leg2", (0.10, 0.10, 0.52), (0.58, 2.66, 0.26), (0, 0, 0), 0.005, "scene_timber_grey"),
    ]
    pipe = [
        ds.cyl("stove", 0.30, 0.64, 14, (-0.98, 2.05, 0.48), slot="scene_steel_pipe", bevel=0.012),
        ds.cyl("pipe_lo", 0.11, 3.10, 10, (-0.98, 2.05, 2.30), slot="scene_steel_pipe", bevel=0.004),
        ds.cyl("pipe_hi", 0.11, 1.65, 10, (-0.88, 2.05, 4.52), (0.0, 0.10, 0.0), "scene_steel_pipe", bevel=0.004),
        ds.cyl("pipe_cap", 0.24, 0.06, 12, (-0.79, 2.05, 5.36), slot="scene_steel_pipe", bevel=0.004),
    ]
    # Small washing line + cream towel draped on +X rear corner outside wall (adds life without blocking door)
    wash = [
        ds.chamfer_box("w_arm1", (0.56, 0.06, 0.06), (1.98, -0.55, 2.05), (0, 0, 0), 0.004, "scene_timber_grey"),
        ds.chamfer_box("w_arm2", (0.56, 0.06, 0.06), (1.98, 0.85, 2.05), (0, 0, 0), 0.004, "scene_timber_grey"),
        ds.rope_tube("w_rope", [(2.18, -0.55, 2.05), (2.18, 0.15, 1.94), (2.18, 0.85, 2.05)], radius=0.016, sides=6, slot="scene_timber_grey"),
        ds.draped_cloth("w_towel", 2.18, 0.15, lambda _x: 1.96, 0.72, 0.76, pegs=2, fold_amp=0.04, sway_y=0.05, slot="scene_canvas_cream", nx=9, nz=6, seed=2),
    ]

    # Hinged front door on +Z end (Blender -Y), origin on vertical hinge jamb (x=-0.54, y=-hl+0.07) -> Godot Y axis!
    door_parts = [
        ds.chamfer_box("d_slab", (0.88, 0.085, 2.06), (-0.10, -hl + 0.07, 1.12), (0, 0, 0), 0.008, "scene_paint_teal"),
        ds.chamfer_box("d_brace", (0.72, 0.11, 0.14), (-0.10, -hl + 0.06, 0.65), (0, 0.55, 0), 0.004, "scene_timber_grey"),
        ds.chamfer_box("d_handle", (0.06, 0.14, 0.18), (0.24, -hl + 0.01, 1.06), (0, 0, 0), 0.004, "scene_steel_pipe"),
    ]
    door_pivot = (-0.54, -hl + 0.07, 1.12)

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
        ("Piece_floor", [floor_o] + wash),
    ]
    return pieces, door_parts, door_pivot


def build_flume_bridge_hut():
    # 1. WHOLE hut: static shell + hinged Hut_door (axis Y in Godot / Z in Blender) + SceneLamp empty!
    ds.reset_scene()
    pieces, door_parts, door_pivot = _make_hut_pieces()
    all_static = [o for (_n, lst) in pieces for o in lst]
    static_obj = ds.join_parts(all_static, "Static_flume_bridge_hut")
    door_obj = ds.join_parts(door_parts, "Hut_door", origin=door_pivot)
    lamp_empty = bpy.data.objects.new("SceneLamp", None)
    lamp_empty.empty_display_type = "SPHERE"
    lamp_empty.empty_display_size = 0.25
    # Inside +Z end window (Blender x=0.98, y=-2.82, z=1.54 -> Godot (0.98, 1.54, 2.82))
    lamp_empty.location = (0.98, -2.82, 1.54)
    bpy.context.collection.objects.link(lamp_empty)
    _export_objs_lods("flume_bridge_hut", [static_obj, door_obj, lamp_empty])

    # 2. BROKEN hut: 17 named large double-sided pieces, each with origin at its own center!
    ds.reset_scene()
    pieces_b, door_b, _dp = _make_hut_pieces()
    out_pieces = []
    for name, lst in pieces_b:
        # Compute combined bounding-box center so each piece pivots cleanly from its own middle.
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
