"""Build the Flume's first two real-size storytelling scenes (boom_crane_wreck, skiff_on_blocks).

Matches Dam Round 2/3 standards:
  - Joint-free, grain-aligned PBR material slots (reuse park_scenes.gd PBR_SLOTS).
  - Real proportions (1 unit = 1 m, Blender -Y front -> Godot +Z front, Z up).
  - <= 12,000 tris near, 3 LODs (lod0/lod1/lod2), <= 4 material slots.
  - Hit_<what> pivot object with origin on real hinge/axle, rotating cleanly on local X axis.
  - No signal red/orange (dusty faded red-lead crane primer, weathered teal skiff wash, pale sawn wood).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/scenes/build_flume_scenes.py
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

# Reuse Dam's joint-free helpers & exporter cleanly.
sys.path.insert(0, HERE)
import build_dam_scenes as ds  # noqa: E402


def export_flume_lods(scene_id, static_obj, hit_obj):
    os.makedirs(OUT_DIR, exist_ok=True)
    # Redirect Dam's export directory cleanly for this call.
    old_dir = ds.OUT_DIR
    ds.OUT_DIR = OUT_DIR
    try:
        ds.export_scene_lods(scene_id, static_obj, hit_obj)
    finally:
        ds.OUT_DIR = old_dir


def tube_between(name, p0, p1, r=0.04, sides=8, slot="scene_steel_pipe"):
    a = Vector(p0)
    b = Vector(p1)
    d = b - a
    length = d.length
    if length < 0.001:
        return None
    mid = (a + b) * 0.5
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=r, depth=length, location=mid)
    o = bpy.context.active_object
    o.name = name
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = q
    o.rotation_mode = "XYZ"
    ds._grain_uv(o)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.data.materials.clear()
    o.data.materials.append(ds.mat(slot))
    return o


# ---------- Scene 1: boom_crane_wreck (Hit_hook, axis X) ----------
# Biggest of Flume's four (~11.5 m long lattice boom sloping upward over timber cribbing blocks,
# winch cab with exhaust stack & brake lever locked on, coiled spare drum, open toolbox, hanging hook).

def build_boom_crane_wreck():
    ds.reset_scene()
    s = []

    # Heavy crawler undercarriage tracks + cross frame (winch cab centered at x = -2.2, y = 0.0)
    cx = -2.4
    for ty in (-1.28, 1.28):
        s.append(ds.chamfer_box("track", (4.10, 0.56, 0.88), (cx, ty, 0.44), (0, 0, 0), 0.03, "scene_steel_pipe"))
        for wx in (-1.68, 1.68):
            s.append(ds.cyl("sprocket", 0.44, 0.62, 16, (cx + wx, ty, 0.44), (math.pi * 0.5, 0, 0), "scene_steel_pipe", bevel=0.01))
        for rx in (-1.05, -0.35, 0.35, 1.05):
            s.append(ds.cyl("roller", 0.16, 0.60, 10, (cx + rx, ty, 0.22), (math.pi * 0.5, 0, 0), "scene_steel_pipe", bevel=0.004))
    s.append(ds.chamfer_box("chassis", (3.60, 2.35, 0.28), (cx, 0.0, 0.94), (0, 0, 0), 0.012, "scene_steel_pipe"))
    s.append(ds.cyl("turntable", 1.18, 0.24, 20, (cx, 0.0, 1.18), slot="scene_steel_pipe", bevel=0.008))

    # Winch house cab (faded chalky red-lead primer, slanted engine deck, counterweight, open side door)
    s.append(ds.chamfer_box("cab_deck", (4.30, 2.48, 0.16), (cx - 0.15, 0.0, 1.38), (0, 0, 0), 0.01, "scene_steel_pipe"))
    # Rear counterweight slab
    s.append(ds.chamfer_box("cweight", (0.95, 2.46, 1.42), (cx - 1.92, 0.0, 2.12), (0, 0, 0), 0.02, "scene_steel_pipe"))
    # Main engine housing (back half)
    s.append(ds.chamfer_box("cab_body", (2.68, 2.34, 1.88), (cx - 0.55, 0.0, 2.40), (0, 0, 0), 0.015, "scene_red_lead"))
    # Sloped overhanging roof
    s.append(ds.chamfer_box("cab_roof", (3.85, 2.52, 0.12), (cx + 0.05, 0.0, 3.40), (0, 0.04, 0), 0.01, "scene_steel_pipe"))
    # Operator front bay (open-framed corner posts so you see the locked brake lever & winch drum inside!)
    for px in (cx + 0.78, cx + 1.82):
        for py in (-1.08, 1.08):
            s.append(ds.chamfer_box("c_post", (0.10, 0.10, 1.96), (px, py, 2.40), (0, 0, 0), 0.006, "scene_red_lead"))
    s.append(ds.chamfer_box("cab_nose", (1.12, 2.28, 0.84), (cx + 1.28, 0.0, 1.84), (0, 0, 0), 0.012, "scene_red_lead"))
    # Ajar operator door hanging out on the front (-Y) side
    s.append(ds.chamfer_box("cab_door", (0.78, 0.07, 1.72), (cx + 1.15, -1.36, 2.34), (0, 0, -0.58), 0.006, "scene_red_lead"))
    # Tall exhaust stack + muffler + rain cap (strong sky silhouette!)
    s.append(ds.cyl("muffler", 0.13, 0.62, 12, (cx - 1.18, 0.78, 3.72), slot="scene_steel_pipe", bevel=0.005))
    s.append(ds.cyl("exhaust", 0.068, 1.10, 10, (cx - 1.18, 0.78, 4.46), slot="scene_steel_pipe", bevel=0.003))
    s.append(ds.chamfer_box("rain_cap", (0.18, 0.18, 0.025), (cx - 1.16, 0.78, 5.04), (0.0, -0.35, 0.0), 0.002, "scene_steel_pipe"))
    # Internal winch drum + wound cable + locked brake lever
    s.append(ds.cyl("winch_d", 0.44, 1.24, 16, (cx + 0.92, 0.0, 2.04), (math.pi * 0.5, 0, 0), "scene_steel_pipe", bevel=0.008))
    s.append(ds.cyl("winch_fl1", 0.60, 0.06, 16, (cx + 0.92, -0.62, 2.04), (math.pi * 0.5, 0, 0), "scene_steel_pipe", bevel=0.004))
    s.append(ds.cyl("winch_fl2", 0.60, 0.06, 16, (cx + 0.92, 0.62, 2.04), (math.pi * 0.5, 0, 0), "scene_steel_pipe", bevel=0.004))
    s.append(ds.cyl("brake_lever", 0.028, 0.92, 8, (cx + 1.48, -0.78, 2.38), (0.0, -0.32, 0.0), "scene_steel_pipe", bevel=0.002))
    s.append(ds.chamfer_box("brake_grip", (0.12, 0.055, 0.055), (cx + 1.34, -0.78, 2.80), (0, -0.32, 0), 0.004, "scene_wood_sawn"))

    # A-frame gantry mast rising off the cab roof supporting the boom pendant cables
    g_top = (cx - 0.15, 0.0, 5.85)
    for py in (-0.82, 0.82):
        s.append(tube_between("gm_f", (cx + 0.55, py, 3.38), (g_top[0], py * 0.35, g_top[2]), 0.075, 8, "scene_steel_pipe"))
        s.append(tube_between("gm_b", (cx - 1.35, py, 3.38), (g_top[0], py * 0.35, g_top[2]), 0.075, 8, "scene_steel_pipe"))
    s.append(ds.cyl("gm_axle", 0.08, 1.0, 12, g_top, (math.pi * 0.5, 0, 0), "scene_steel_pipe", bevel=0.004))

    # Stacked timber cribbing blocks supporting the lowered lattice boom ("Boom 3 on its blocks" — dead flush under lower chord!).
    # Boom runs from (-0.6, 1.80) to (8.65, 4.82), slope = 0.3265, hh tapers 0.58 -> 0.371.
    for bx in (2.60, 5.35):
        t_b = (bx - (cx + 1.80)) / (8.65 - (cx + 1.80))
        z_center = 1.80 + t_b * (4.82 - 1.80)
        hh_b = 0.58 * (1.0 - 0.36 * t_b)
        z_bot = z_center - hh_b - 0.04
        bh = 0.24
        bz_layers = max(3, int(round(z_bot / bh)))
        bh_exact = z_bot / bz_layers
        for k in range(bz_layers):
            z = bh_exact * (k + 0.5)
            if k % 2 == 0:
                for oy in (-0.62, 0.62):
                    s.append(ds.chamfer_box("crib", (1.65, 0.28, bh_exact), (bx, oy, z), (0, 0, 0.025 * (k - 2)), 0.006, "scene_timber_long"))
                    s.append(ds.chamfer_box("crib_e", (0.06, 0.27, bh_exact - 0.01), (bx + 0.82, oy, z), (0, 0, 0.025 * (k - 2)), 0.003, "scene_wood_sawn"))
            else:
                for ox in (-0.52, 0.52):
                    s.append(ds.chamfer_box("crib2", (0.28, 1.72, bh_exact), (bx + ox, 0.0, z), (0, 0, 0.02 * (k - 1)), 0.006, "scene_timber_long"))
                    s.append(ds.chamfer_box("crib2_e", (0.27, 0.06, bh_exact - 0.01), (bx + ox, -0.86, z), (0, 0, 0.02 * (k - 1)), 0.003, "scene_wood_sawn"))

    # MASSIVE 9.6 m tapering steel lattice boom angled up from cab hinge (-0.6, 0, 1.78) across cribbing to tip (8.85, 0, 4.95)
    b_start = Vector((cx + 1.80, 0.0, 1.80))
    b_end = Vector((8.65, 0.0, 4.82))
    b_dir = (b_end - b_start).normalized()
    b_up = Vector((-b_dir.z, 0.0, b_dir.x)).normalized()
    n_bays = 9

    def boom_corner(t, sy, sz):
        hw = 0.62 * (1.0 - 0.42 * t)
        hh = 0.58 * (1.0 - 0.36 * t)
        p = b_start.lerp(b_end, t) + Vector((0, sy * hw, 0)) + b_up * (sz * hh)
        return p

    # 4 main chord rails
    for sy in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            s.append(tube_between("chord", boom_corner(0.0, sy, sz), boom_corner(1.0, sy, sz), 0.052, 8, "scene_red_lead"))
    # Truss bay frames + X/diagonal lacing
    for i in range(n_bays + 1):
        t0 = i / n_bays
        for sz in (-1.0, 1.0):
            s.append(tube_between("b_hor", boom_corner(t0, -1, sz), boom_corner(t0, 1, sz), 0.032, 6, "scene_red_lead"))
        for sy in (-1.0, 1.0):
            s.append(tube_between("b_ver", boom_corner(t0, sy, -1), boom_corner(t0, sy, 1), 0.032, 6, "scene_red_lead"))
        if i < n_bays:
            t1 = (i + 1) / n_bays
            flip = -1.0 if i % 2 == 0 else 1.0
            for sy in (-1.0, 1.0):
                s.append(tube_between("diag_s", boom_corner(t0, sy, -flip), boom_corner(t1, sy, flip), 0.026, 6, "scene_red_lead"))
            for sz in (-1.0, 1.0):
                s.append(tube_between("diag_t", boom_corner(t0, -flip, sz), boom_corner(t1, flip, sz), 0.026, 6, "scene_red_lead"))

    # Head sheave wheels + pendant cables back to gantry top
    s.append(ds.cyl("tip_ax", 0.07, 1.04, 12, b_end, (math.pi * 0.5, 0, 0), "scene_steel_pipe", bevel=0.004))
    for sy in (-0.28, 0.28):
        s.append(ds.cyl("sheave", 0.34, 0.09, 16, b_end + Vector((0, sy, 0)), (math.pi * 0.5, 0, 0), "scene_steel_pipe", bevel=0.006))
        s.append(tube_between("pendant", (g_top[0], sy * 1.1, g_top[2]), b_end + Vector((0, sy, 0.14)), 0.020, 6, "scene_steel_pipe"))
    # Boom hoist cable from tip back to cab winch drum
    s.append(tube_between("hoist_c", (cx + 0.92, -0.18, 2.40), b_end + Vector((-0.08, -0.18, -0.05)), 0.018, 6, "scene_steel_pipe"))

    # Painted "3" tally plate on boom side (pale sawn stencil panel — zero danger orange!)
    p_mid = b_start.lerp(b_end, 0.24) + Vector((0, -0.58, 0.0))
    s.append(ds.chamfer_box("plate3", (0.72, 0.04, 0.52), p_mid, (0, -0.32, 0), 0.004, "scene_wood_sawn"))
    s.append(ds.chamfer_box("p3_a", (0.34, 0.055, 0.06), p_mid + Vector((0, -0.01, 0.12)), (0, -0.32, 0), 0.002, "scene_steel_pipe"))
    s.append(ds.chamfer_box("p3_b", (0.28, 0.055, 0.06), p_mid + Vector((0.03, -0.01, 0.0)), (0, -0.32, 0), 0.002, "scene_steel_pipe"))
    s.append(ds.chamfer_box("p3_c", (0.34, 0.055, 0.06), p_mid + Vector((0, -0.01, -0.12)), (0, -0.32, 0), 0.002, "scene_steel_pipe"))

    # Lived-in micro-details: spare cable drum, open steel toolbox, oil can, leaning crowbar
    s.append(ds.cyl("drum_l", 0.52, 0.07, 16, (0.35, -2.05, 0.52), (math.pi * 0.5, 0, 0.35), "scene_timber_long", bevel=0.006))
    s.append(ds.cyl("drum_c", 0.32, 0.62, 14, (0.35, -1.74, 0.52), (math.pi * 0.5, 0, 0.35), "scene_steel_pipe", bevel=0.004))
    s.append(ds.cyl("drum_r", 0.52, 0.07, 16, (0.22, -1.43, 0.52), (math.pi * 0.5, 0, 0.35), "scene_timber_long", bevel=0.006))
    # Open toolbox beside footing + wrench
    s.append(ds.chamfer_box("tbox", (0.58, 0.28, 0.24), (2.25, -1.85, 0.12), (0, 0, 0.28), 0.005, "scene_red_lead"))
    s.append(ds.chamfer_box("tbox_l", (0.58, 0.28, 0.05), (2.22, -1.72, 0.28), (-1.15, 0, 0.28), 0.004, "scene_red_lead"))
    s.append(ds.chamfer_box("wrench", (0.36, 0.045, 0.025), (2.42, -2.14, 0.02), (0, 0, -0.45), 0.002, "scene_steel_pipe"))
    # Crowbar leaning against front crib block
    s.append(ds.cyl("crowbar", 0.022, 1.38, 6, (2.05, -0.96, 0.64), (0.34, 0.18, 0.0), "scene_steel_pipe", bevel=0.002))

    static_obj = ds.join_parts(s, "Static_boom_crane_wreck")

    # Hit_hook: swinging twin-cable crane hook block hanging straight down from boom tip axle (axis X).
    pivot = (b_end.x, b_end.y, b_end.z)
    hh = [
        ds.cyl("hk_c1", 0.022, 2.05, 6, (b_end.x, -0.14, b_end.z - 1.05), slot="scene_steel_pipe", bevel=0.001),
        ds.cyl("hk_c2", 0.022, 2.05, 6, (b_end.x, 0.14, b_end.z - 1.05), slot="scene_steel_pipe", bevel=0.001),
        ds.chamfer_box("hk_blk", (0.46, 0.34, 0.62), (b_end.x, 0.0, b_end.z - 2.18), (0, 0, 0), 0.014, "scene_red_lead"),
        ds.chamfer_box("hk_band", (0.48, 0.36, 0.14), (b_end.x, 0.0, b_end.z - 2.18), (0, 0, 0), 0.005, "scene_wood_sawn"),
        ds.cyl("hk_stem", 0.055, 0.24, 10, (b_end.x, 0.0, b_end.z - 2.58), slot="scene_steel_pipe", bevel=0.004),
        ds.chamfer_box("hk_bot", (0.28, 0.09, 0.11), (b_end.x + 0.08, 0.0, b_end.z - 2.74), (0, 0, 0), 0.01, "scene_steel_pipe"),
        ds.chamfer_box("hk_tip", (0.09, 0.09, 0.28), (b_end.x + 0.20, 0.0, b_end.z - 2.60), (0, 0.25, 0), 0.01, "scene_steel_pipe"),
    ]
    hit_obj = ds.join_parts(hh, "Hit_hook", origin=pivot)
    export_flume_lods("boom_crane_wreck", static_obj, hit_obj)


# ---------- Scene 2: skiff_on_blocks (Hit_net, axis X) ----------
# Real 5.2 m flat-bottom wooden inspection skiff resting on stacked timber keel blocks,
# ribs, thwarts, weathered teal sheer strake, oar across seats, bucket, coiled rope,
# plus a tall wooden drying rack beside it with draped folded drying net (Hit_net).

def build_skiff_on_blocks():
    ds.reset_scene()
    s = []

    # Stacked timber keel blocks holding the skiff 0.48 m off the dry yard dirt
    for bx in (-1.28, 1.28):
        s.append(ds.chamfer_box("blk_lo", (0.36, 1.62, 0.24), (bx, 0.0, 0.12), (0, 0, 0), 0.008, "scene_timber_long"))
        s.append(ds.chamfer_box("blk_hi", (0.34, 1.32, 0.22), (bx, 0.0, 0.35), (0, 0, 0), 0.008, "scene_wood_sawn"))
        # Side chock wedges keeping hull steady
        for sy in (-0.62, 0.62):
            s.append(ds.chamfer_box("chock", (0.28, 0.18, 0.22), (bx, sy, 0.56), (sy * 0.22, 0, 0), 0.006, "scene_timber_long"))

    # Flat-bottom clinker/plank skiff hull (length 5.2 m along X, max beam 1.72 m, built with real thickness!)
    bm = bmesh.new()
    xs = [-2.60, -2.10, -1.35, -0.50, 0.35, 1.20, 1.95, 2.55]
    bot_hw = [0.06, 0.32, 0.58, 0.68, 0.66, 0.56, 0.44, 0.34]
    top_hw = [0.08, 0.44, 0.78, 0.88, 0.86, 0.76, 0.64, 0.52]
    keel_z = [0.78, 0.54, 0.47, 0.46, 0.46, 0.48, 0.54, 0.64]
    gun_z = [1.28, 1.16, 1.08, 1.04, 1.04, 1.08, 1.14, 1.20]
    th = 0.055
    rings_o, rings_i = [], []
    for i, x in enumerate(xs):
        bh, tp, kz, gz = bot_hw[i], top_hw[i], keel_z[i], gun_z[i]
        # U-profile cross section (4 points per side outer + inner)
        outer = [
            bm.verts.new((x, -tp, gz)),
            bm.verts.new((x, -bh, kz)),
            bm.verts.new((x, bh, kz)),
            bm.verts.new((x, tp, gz)),
        ]
        inner = [
            bm.verts.new((x, -(tp - th), gz)),
            bm.verts.new((x, -(bh - th), kz + th)),
            bm.verts.new((x, (bh - th), kz + th)),
            bm.verts.new((x, (tp - th), gz)),
        ]
        rings_o.append(outer)
        rings_i.append(inner)
    for i in range(len(xs) - 1):
        for j in range(3):
            bm.faces.new((rings_o[i][j], rings_o[i][j + 1], rings_o[i + 1][j + 1], rings_o[i + 1][j]))
            bm.faces.new((rings_i[i][j + 1], rings_i[i][j], rings_i[i + 1][j], rings_i[i + 1][j + 1]))
        # Gunwale top rail cap (left & right)
        bm.faces.new((rings_o[i][0], rings_o[i + 1][0], rings_i[i + 1][0], rings_i[i][0]))
        bm.faces.new((rings_i[i][3], rings_i[i + 1][3], rings_o[i + 1][3], rings_o[i][3]))
    # Bow stem & stern transom closing both ends
    bm.faces.new((rings_o[0][0], rings_i[0][0], rings_i[0][3], rings_o[0][3]))
    bm.faces.new((rings_o[-1][0], rings_o[-1][1], rings_o[-1][2], rings_o[-1][3]))
    bm.faces.new((rings_i[-1][3], rings_i[-1][2], rings_i[-1][1], rings_i[-1][0]))
    bm.faces.new((rings_o[-1][0], rings_o[-1][3], rings_i[-1][3], rings_i[-1][0]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("skiff_hull")
    bm.to_mesh(me); bm.free()
    hull = bpy.data.objects.new("skiff_hull", me)
    bpy.context.collection.objects.link(hull)
    ds._grain_uv(hull, 0.55)
    hull.data.materials.append(ds.mat("scene_paint_teal"))
    s.append(hull)

    # Inner timber floor ribs & 3 thwart benches + outer pale sawn gunwale rub-rail
    for rx in (-1.60, -0.80, 0.0, 0.80, 1.60):
        s.append(ds.chamfer_box("rib", (0.06, 1.24, 0.05), (rx, 0.0, 0.54), (0, 0, 0), 0.004, "scene_timber_long"))
    for tx, w in ((-1.32, 1.48), (-0.12, 1.64), (1.18, 1.46)):
        s.append(ds.chamfer_box("thwart", (0.30, w, 0.045), (tx, 0.0, 0.90), (0, 0, 0), 0.005, "scene_wood_sawn"))
    for sy in (-1.0, 1.0):
        s.append(tube_between("rub_a", (-2.55, sy * 0.12, 1.28), (-0.50, sy * 0.90, 1.05), 0.036, 6, "scene_wood_sawn"))
        s.append(tube_between("rub_b", (-0.50, sy * 0.90, 1.05), (2.52, sy * 0.54, 1.20), 0.036, 6, "scene_wood_sawn"))

    # Wooden oar resting solidly across the thwarts (blade + shaft)
    s.append(ds.cyl("oar_s", 0.032, 2.55, 10, (-0.30, -0.18, 0.935), (0.04, math.pi * 0.5, 0.24), "scene_wood_sawn", bevel=0.002))
    s.append(ds.chamfer_box("oar_b", (0.68, 0.16, 0.036), (1.10, 0.16, 0.92), (0.0, 0.0, 0.24), 0.004, "scene_wood_sawn"))
    # Coiled mooring rope on bow bench + enamel bucket on ground + propped second oar against stern
    for r in (0.14, 0.20, 0.26):
        s.append(ds.hollow_cyl("coil", r + 0.022, r - 0.018, 0.036, 14, (-1.92, 0.08, 0.88), slot="scene_timber_long"))
    s.append(ds.hollow_cyl("bailer", 0.16, 0.14, 0.30, 14, (0.45, -1.28, 0.15), (0.0, 0.0, 0.0), "scene_paint_teal"))
    s.append(ds.cyl("bailer_b", 0.15, 0.02, 12, (0.45, -1.28, 0.02), slot="scene_paint_teal", bevel=0.002))
    # Paint/pitch tin & wide brush on timber block beside bow
    s.append(ds.cyl("pitch_can", 0.10, 0.22, 12, (-1.30, -1.22, 0.11), slot="scene_timber_long", bevel=0.003))
    s.append(ds.chamfer_box("brush", (0.24, 0.09, 0.025), (-1.22, -1.16, 0.235), (0.0, 0.0, 0.55), 0.003, "scene_wood_sawn"))

    # Tall weathered timber drying rack right behind the skiff (3.6 m wide x 3.15 m tall — 25 m silhouette!)
    ry = 1.65
    for px in (-1.75, 1.75):
        s.append(ds.chamfer_box("rp_foot", (0.24, 0.95, 0.10), (px, ry, 0.05), (0, 0, 0), 0.006, "scene_timber_long"))
        s.append(ds.chamfer_box("r_post", (0.13, 0.13, 3.12), (px, ry, 1.56), (0, 0, 0), 0.006, "scene_timber_long"))
        s.append(ds.chamfer_box("r_brace", (0.08, 0.65, 0.08), (px, ry + 0.25, 0.48), (0.72, 0, 0), 0.004, "scene_timber_long"))
    s.append(ds.cyl("r_bar", 0.048, 3.92, 10, (0.0, ry, 2.98), (0, math.pi * 0.5, 0), "scene_wood_sawn", bevel=0.003))

    static_obj = ds.join_parts(s, "Static_skiff_on_blocks")

    # Hit_net: draped folded drying canvas net & sailcloth strip hanging from the rack bar (axis X!).
    pivot = (0.0, ry, 2.98)
    def top_z(_x):
        return 2.98
    hn = [
        ds.draped_cloth("net_main", -0.58, ry - 0.02, top_z, 1.92, 1.88, pegs=3, fold_amp=0.095, sway_y=0.10, slot="scene_canvas_cream", nx=16, nz=10, seed=3),
        ds.draped_cloth("net_side", 0.95, ry + 0.02, top_z, 1.05, 1.48, pegs=2, fold_amp=0.070, sway_y=0.07, slot="scene_canvas_cream", nx=11, nz=8, seed=7),
        ds.draped_cloth("tarp_strip", -1.42, ry + 0.02, top_z, 0.48, 1.24, pegs=1, fold_amp=0.048, sway_y=0.08, slot="scene_paint_teal", nx=7, nz=7, seed=9),
    ]
    hit_obj = ds.join_parts(hn, "Hit_net", origin=pivot)
    export_flume_lods("skiff_on_blocks", static_obj, hit_obj)


# ---------- Scene 3: flume_walker_post (Hit_sign, axis X) ----------
# Ditch-walker's post at the mouth of the big trough: tall timber shelter frame, chalk tally board
# whose vertical cream water-level bars shrink steadily left-to-right (telling of stolen water with zero words!),
# desk, stool, banded sounding pole, and hanging tin tally sign (Hit_sign, swings on axis X).

def build_flume_walker_post():
    ds.reset_scene()
    s = []
    # Four sturdy corner posts + rear angled braces + corrugated sloped sun-shade roof (3.15 m tall).
    for px in (-1.28, 1.28):
        s.append(ds.chamfer_box("pad_f", (0.30, 0.30, 0.12), (px, -0.62, 0.06), (0, 0, 0), 0.006, "scene_steel_pipe"))
        s.append(ds.chamfer_box("pad_b", (0.30, 0.30, 0.12), (px, 0.62, 0.06), (0, 0, 0), 0.006, "scene_steel_pipe"))
        s.append(ds.chamfer_box("post_f", (0.13, 0.13, 2.98), (px, -0.62, 1.55), (0, 0, 0), 0.006, "scene_timber_long"))
        s.append(ds.chamfer_box("post_b", (0.13, 0.13, 2.58), (px, 0.62, 1.35), (0, 0, 0), 0.006, "scene_timber_long"))
        s.append(ds.chamfer_box("rafter", (0.10, 1.78, 0.11), (px, -0.04, 2.86), (-0.28, 0, 0), 0.005, "scene_timber_long"))
    # Sloped pale cream canopy/roof sheet (pops bright against shadow/canyon from 35 m!)
    s.append(ds.chamfer_box("roof", (3.08, 1.98, 0.07), (0.0, -0.04, 2.96), (-0.28, 0, 0), 0.005, "scene_canvas_cream"))
    s.append(ds.chamfer_box("fascia", (3.10, 0.09, 0.16), (0.0, -0.96, 3.16), (0, 0, 0), 0.005, "scene_wood_sawn"))

    # Large dark steel/chalk tally board across the back posts showing SHRINKING water marks left -> right!
    s.append(ds.chamfer_box("board_bg", (2.42, 0.09, 1.48), (0.0, 0.44, 1.58), (0, 0, 0), 0.006, "scene_steel_pipe"))
    s.append(ds.chamfer_box("board_fr_t", (2.56, 0.14, 0.09), (0.0, 0.44, 2.34), (0, 0, 0), 0.004, "scene_wood_sawn"))
    s.append(ds.chamfer_box("board_fr_b", (2.56, 0.14, 0.09), (0.0, 0.44, 0.82), (0, 0, 0), 0.004, "scene_wood_sawn"))
    # Baseline zero line + 7 shrinking chalked column bars (full -> three-quarter -> half -> stub -> tiny dot!)
    s.append(ds.chamfer_box("base_ln", (2.16, 0.03, 0.04), (0.0, 0.38, 1.00), (0, 0, 0), 0.002, "scene_canvas_cream"))
    heights = [1.08, 0.96, 0.80, 0.62, 0.40, 0.20, 0.09]
    for i, bh in enumerate(heights):
        bx = -0.90 + i * 0.30
        s.append(ds.chamfer_box("bar", (0.17, 0.035, bh), (bx, 0.38, 1.02 + bh * 0.5), (0, 0, 0), 0.003, "scene_canvas_cream"))
        # Crossed-out upper notch ticks showing what was expected!
        if i >= 2:
            s.append(ds.chamfer_box("ghost_tick", (0.19, 0.02, 0.025), (bx, 0.385, 2.06), (0, 0, 0), 0.002, "scene_wood_sawn"))

    # Writing shelf/desk, open logbook, lantern stub, and wooden stool
    s.append(ds.chamfer_box("desk", (2.38, 0.52, 0.06), (0.0, 0.10, 0.82), (0, 0, 0), 0.005, "scene_wood_sawn"))
    for dx in (-1.05, 1.05):
        s.append(ds.chamfer_box("d_leg", (0.08, 0.44, 0.80), (dx, 0.10, 0.40), (0, 0, 0), 0.004, "scene_timber_long"))
    s.append(ds.chamfer_box("logbook", (0.36, 0.24, 0.035), (-0.42, 0.04, 0.868), (0, 0, 0.14), 0.003, "scene_canvas_cream"))
    s.append(ds.cyl("ink_tin", 0.06, 0.11, 10, (-0.12, 0.10, 0.905), slot="scene_steel_pipe", bevel=0.002))
    s.append(ds.cyl("cup", 0.048, 0.095, 12, (0.58, 0.02, 0.898), slot="scene_canvas_cream", bevel=0.002))
    # Stool pulled slightly back on the front edge
    s.append(ds.chamfer_box("stool_t", (0.44, 0.32, 0.045), (-0.34, -0.58, 0.45), (0, 0, 0.22), 0.005, "scene_wood_sawn"))
    for lx in (-0.15, 0.15):
        s.append(ds.chamfer_box("st_l", (0.055, 0.26, 0.43), (-0.34 + lx, -0.58, 0.215), (0, 0, 0.22), 0.004, "scene_timber_long"))

    # Leaning depth-sounding pole (2.4 m tall with alternating cream depth bands!) against right front post
    s.append(ds.cyl("pole", 0.026, 2.38, 10, (1.52, -0.56, 1.15), (0.14, -0.22, 0.0), "scene_timber_long", bevel=0.002))
    for k in range(5):
        z = 0.45 + k * 0.38
        s.append(ds.cyl("band", 0.030, 0.10, 10, (1.52 + (z - 1.15) * -0.22, -0.56 - (z - 1.15) * 0.14, z), (0.14, -0.22, 0.0), "scene_canvas_cream", bevel=0.002))

    # Front rail holding hanging chalk-tally shutter/sign (Hit_sign, axis X), bracketed into front posts.
    for px in (-1.28, 1.28):
        s.append(ds.chamfer_box("sg_br", (0.06, 0.30, 0.06), (px, -0.73, 2.86), (0, 0, 0), 0.003, "scene_steel_pipe"))
    s.append(ds.cyl("sign_rod", 0.026, 2.66, 8, (0.0, -0.84, 2.86), (0, math.pi * 0.5, 0), "scene_steel_pipe", bevel=0.002))

    static_obj = ds.join_parts(s, "Static_flume_walker_post")

    pivot = (0.0, -0.84, 2.86)
    hs = [
        ds.cyl("sg_h1", 0.022, 0.34, 6, (-0.36, -0.84, 2.74), slot="scene_steel_pipe", bevel=0.001),
        ds.cyl("sg_h2", 0.022, 0.34, 6, (0.36, -0.84, 2.74), slot="scene_steel_pipe", bevel=0.001),
        ds.chamfer_box("sg_pl", (1.16, 0.055, 0.44), (0.0, -0.84, 2.42), (0, 0, 0), 0.006, "scene_wood_sawn"),
        ds.chamfer_box("sg_bar1", (0.20, 0.072, 0.28), (-0.30, -0.84, 2.38), (0, 0, 0), 0.003, "scene_steel_pipe"),
        ds.chamfer_box("sg_bar2", (0.20, 0.072, 0.17), (0.0, -0.84, 2.33), (0, 0, 0), 0.003, "scene_steel_pipe"),
        ds.chamfer_box("sg_bar3", (0.20, 0.072, 0.08), (0.30, -0.84, 2.29), (0, 0, 0), 0.003, "scene_steel_pipe"),
    ]
    hit_obj = ds.join_parts(hs, "Hit_sign", origin=pivot)
    export_flume_lods("flume_walker_post", static_obj, hit_obj)


# ---------- Scene 4: tea_place (Hit_kettle, axis X) ----------
# Headhouse shift's quiet spot overlooking the tower: bright cream canvas sun-awning, pulled-out camp cot
# with rumpled washed-out blue blanket, stone-ringed cold hearth with iron tripod & swinging kettle (Hit_kettle),
# low crate tea table with teapot, upright + tipped tin cups, biscuit tin, and stool.

def build_tea_place():
    ds.reset_scene()
    s = []

    # Bright cream canvas wind-awning (3.15 m peak, pops sharply against ground/tower from 25 m!)
    for px, py, h in ((-1.72, 0.88, 2.86), (1.72, 0.88, 2.86), (-1.72, -0.78, 2.18), (1.72, -0.78, 2.18)):
        s.append(ds.chamfer_box("ap_foot", (0.24, 0.24, 0.08), (px, py, 0.04), (0, 0, 0), 0.005, "scene_steel_pipe"))
        s.append(ds.cyl("a_post", 0.048, h, 10, (px, py, h * 0.5), slot="scene_timber_long", bevel=0.003))
    s.append(ds.cyl("a_ridge", 0.028, 3.68, 8, (0.0, 0.88, 2.82), (0, math.pi * 0.5, 0), "scene_steel_pipe", bevel=0.002))
    s.append(ds.cyl("a_eave", 0.028, 3.68, 8, (0.0, -0.78, 2.16), (0, math.pi * 0.5, 0), "scene_steel_pipe", bevel=0.002))
    # Sagging cream canvas tarp + washed-out blue corner patch
    bm = bmesh.new()
    nx, ny = 15, 10
    top_v, bot_v = [], []
    for iy in range(ny):
        tv = iy / (ny - 1)
        rt, rb = [], []
        for ix in range(nx):
            tu = ix / (nx - 1)
            x = -1.84 + tu * 3.68
            y = 0.96 - tv * 1.84
            sag = -0.15 * math.sin(tv * math.pi) * (0.75 + 0.25 * math.sin(tu * math.pi * 3.0))
            z = 2.88 - tv * 0.68 + sag
            rt.append(bm.verts.new((x, y, z + 0.015)))
            rb.append(bm.verts.new((x, y, z - 0.015)))
        top_v.append(rt)
        bot_v.append(rb)
    for iy in range(ny - 1):
        for ix in range(nx - 1):
            bm.faces.new((top_v[iy][ix], top_v[iy][ix + 1], top_v[iy + 1][ix + 1], top_v[iy + 1][ix]))
            bm.faces.new((bot_v[iy][ix + 1], bot_v[iy][ix], bot_v[iy + 1][ix], bot_v[iy + 1][ix + 1]))
    me = bpy.data.meshes.new("tea_awning")
    bm.to_mesh(me); bm.free()
    aw = bpy.data.objects.new("tea_awning", me)
    bpy.context.collection.objects.link(aw)
    ds._grain_uv(aw, 0.6)
    aw.data.materials.append(ds.mat("scene_canvas_cream"))
    s.append(aw)
    s.append(ds.chamfer_box("aw_bl_patch", (0.68, 0.50, 0.024), (-0.98, -0.02, 2.38), (-0.35, 0.0, 0.12), 0.004, "scene_canvas_blue"))

    # Pulled-out folding camp cot (facing the tower, rumpled blue blanket + cream pillow)
    cx, cy = -0.78, 0.18
    for dx in (-0.86, 0.0, 0.86):
        s.append(ds.chamfer_box("cot_x1", (0.045, 0.045, 0.64), (cx + dx, cy, 0.24), (0.68, 0, 0), 0.003, "scene_timber_long"))
        s.append(ds.chamfer_box("cot_x2", (0.045, 0.045, 0.64), (cx + dx, cy, 0.24), (-0.68, 0, 0), 0.003, "scene_timber_long"))
    for dy in (-0.36, 0.36):
        s.append(ds.chamfer_box("cot_rail", (1.96, 0.055, 0.055), (cx, cy + dy, 0.45), (0, 0, 0), 0.004, "scene_timber_long"))
    s.append(ds.chamfer_box("cot_bed", (1.88, 0.72, 0.04), (cx, cy, 0.46), (0, 0, 0), 0.005, "scene_canvas_cream"))
    s.append(ds.chamfer_box("pillow", (0.34, 0.54, 0.11), (cx - 0.68, cy, 0.525), (0, 0, 0.14), 0.02, "scene_canvas_cream"))
    # Rumpled folded blue blanket resting horizontally on top of the cot mattress (never dropping below ground!).
    s.append(ds.chamfer_box("blanket_a", (0.98, 0.76, 0.055), (cx + 0.36, cy, 0.50), (0, 0, 0.06), 0.016, "scene_canvas_blue"))
    s.append(ds.chamfer_box("blanket_b", (0.56, 0.70, 0.048), (cx + 0.52, cy + 0.02, 0.545), (0, 0, -0.08), 0.014, "scene_canvas_blue"))

    # Low crate tea table + enamel teapot + upright & tipped tin cups + biscuit tin
    tx, ty = 0.56, -0.32
    s.append(ds.chamfer_box("tea_cr", (0.68, 0.46, 0.42), (tx, ty, 0.21), (0, 0, -0.14), 0.006, "scene_timber_long"))
    s.append(ds.cyl("t_pot", 0.088, 0.17, 14, (tx - 0.10, ty + 0.04, 0.505), slot="scene_canvas_blue", bevel=0.004))
    s.append(ds.cyl("t_pot_l", 0.068, 0.026, 12, (tx - 0.10, ty + 0.04, 0.60), slot="scene_steel_pipe", bevel=0.003))
    s.append(ds.hollow_cyl("t_cup1", 0.046, 0.039, 0.088, 12, (tx + 0.16, ty - 0.06, 0.464), slot="scene_canvas_cream"))
    s.append(ds.hollow_cyl("t_cup2", 0.046, 0.039, 0.088, 12, (tx + 0.10, ty + 0.14, 0.464), (math.pi * 0.5, 0.1, 0.65), "scene_canvas_cream"))
    s.append(ds.chamfer_box("bisc_tin", (0.22, 0.14, 0.08), (tx - 0.18, ty - 0.12, 0.46), (0, 0, 0.35), 0.004, "scene_steel_pipe"))
    # Crate stool beside tea table
    s.append(ds.chamfer_box("t_stool", (0.38, 0.34, 0.36), (0.68, 0.36, 0.18), (0, 0, 0.35), 0.005, "scene_timber_long"))

    # Stone-ringed cold hearth + ash mound + iron tripod (right side, open to the sky)
    hx, hy = 1.68, -0.58
    for k in range(9):
        a = k * math.tau / 9.0
        r = 0.46
        s.append(ds.chamfer_box("stone", (0.22, 0.18, 0.16), (hx + math.cos(a) * r, hy + math.sin(a) * r, 0.08), (0.08, -0.05, a), 0.025, "scene_steel_pipe"))
    s.append(ds.cyl("ash_bed", 0.38, 0.06, 14, (hx, hy, 0.03), slot="scene_steel_pipe", bevel=0.01))
    apex = (hx, hy, 1.38)
    for k in range(3):
        a = k * math.tau / 3.0 + 0.25
        foot = (hx + math.cos(a) * 0.66, hy + math.sin(a) * 0.66, 0.02)
        s.append(tube_between("tripod", foot, apex, 0.024, 6, "scene_steel_pipe"))

    static_obj = ds.join_parts(s, "Static_tea_place")

    # Hit_kettle: blackened kettle suspended from the iron tripod apex (swings cleanly on axis X!).
    hk = [
        ds.cyl("k_chain", 0.016, 0.72, 6, (hx, hy, 1.02), slot="scene_steel_pipe", bevel=0.001),
        ds.cyl("k_body", 0.165, 0.22, 16, (hx, hy, 0.56), slot="scene_steel_pipe", bevel=0.012),
        ds.cyl("k_lid", 0.125, 0.035, 14, (hx, hy, 0.68), slot="scene_canvas_blue", bevel=0.005),
        ds.cyl("k_spout", 0.028, 0.16, 8, (hx + 0.19, hy, 0.60), (0.0, 0.92, 0.0), "scene_steel_pipe", bevel=0.003),
        ds.chamfer_box("k_bail", (0.28, 0.022, 0.12), (hx, hy, 0.72), (0, 0, 0), 0.003, "scene_steel_pipe"),
    ]
    hit_obj = ds.join_parts(hk, "Hit_kettle", origin=apex)
    export_flume_lods("tea_place", static_obj, hit_obj)


def main():
    build_boom_crane_wreck()
    build_skiff_on_blocks()
    build_flume_walker_post()
    build_tea_place()
    print("FLUME_SCENES_ALL_DONE")


if __name__ == "__main__":
    main()
