"""Elevated roadside traces (closes the set!):
  1. `trace_glove_post.glb` (+ _lod1, _lod2): `trace_glove_big` (1.6x) pulled over the top of
     a slightly leaning weathered timber stave (~1.50 m high), fingers pointing up, index finger
     bent distinctly forward so it reads at 15 m against sky and 8 m against gravel.
  2. `trace_lunch_crate.glb` (+ _lod1, _lod2): upturned weathered wooden crate (~0.80 m high)
     topped with pale butcher paper draping slightly over the front edge, crumbs and lush
     cushion dandelions, and the 4-hole brass coat button on its soft thread beside it, lit side up.

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/story/trace_elevated.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _glove_mesh as gm  # noqa: E402
import _story_common as sc  # noqa: E402
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

sc.MAT_DEF.setdefault("thread_dark", ((0.14, 0.13, 0.12), 0.94, 0.00))


def build_trace_glove_post():
    """Leaning weathered timber stave (~1.50 m high) with 1.6x leather glove pulled over the top."""
    sc.reset()
    root = sc.make_root("trace_glove_post")

    # Leaning timber post (~1.42 m stave, glove tips ~1.61 m), buried solidly into y=0!
    lean_x_rad = math.radians(6.5)   # subtle roadside lean to +X
    lean_z_rad = math.radians(-3.0)  # tiny tilt slightly toward viewer
    post_h = 1.38

    pb = sc.Builder("stave_post", (0.0, 0.0, 0.0))
    # Main rough-hewn tapered stave (buried 0.02 m into ground, top ends deep inside glove palm below knuckles!)
    pb.cyl("oak_dark", (0.0, -0.02, 0.0), (0.0, post_h + 0.03, 0.0), 0.044, 0.036, segs=8, smooth=False)
    # Small ground-collar iron wire band + wooden knot nub lower down for real timber character
    pb.cyl("cast_iron", (0.0, 0.09, 0.0), (0.0, 0.115, 0.0), 0.047, 0.047, segs=10, smooth=True)
    pb.cyl("oak_dark", (0.0, 0.62, 0.0), (0.032, 0.66, 0.015), 0.018, 0.012, segs=6, smooth=False)
    post_obj = pb.to_object(parent=root)
    post_obj.rotation_euler = (lean_z_rad, 0.0, -lean_x_rad)

    # 1.6x worn leather glove pulled OVER the stave top, fingers UP, index bent forward!
    gb = sc.Builder("glove_top", (0.0, 0.0, 0.0))
    gm.add_sculpted_glove(gb, cx=0.0, cy=0.0, cz=0.0, scale=1.6, hand=1.0, yaw=0.0, seed=7, post_pose=True)
    glove_obj = gb.to_object(parent=post_obj, image_map={"glove_back": gm.TEX_GLOVE, "glove_palm": gm.TEX_PALM})
    # Darken cuff piping on the post glove only so dusk sky light doesn't make the rim glow pale.
    for slot in glove_obj.material_slots:
        if slot.material and slot.material.name.startswith("glove_seam") and slot.material.use_nodes:
            bsdf = slot.material.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                bsdf.inputs["Base Color"].default_value = (0.20, 0.12, 0.06, 1.0)
                bsdf.inputs["Roughness"].default_value = 0.92
    # Rotate glove +90 deg X in Blender so fingers (+Y bl / -Z g) point UP (+Z bl / +Y g),
    # cuff (-Y bl / +Z g) faces DOWN over stave, back of hand (+Z bl / +Y g) faces camera (-Y bl / +Z g)!
    # Because +90 deg X maps palm thickness (+Z bl 0..0.077) to Y bl (0..-0.077), y=+0.042 centers
    # the palm right on the y=0 stave! And z=post_h+0.045 keeps knuckles (z=+0.035) above stave top (post_h+0.03).
    glove_obj.rotation_euler = (math.radians(+90.0), 0.0, math.radians(14.0))
    glove_obj.location = Vector((0.0, +0.042, post_h + 0.045))

    # Apply transforms cleanly into root-space so LOD decimation & bounds stay exact!
    for o in (post_obj, glove_obj):
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.select_all(action="DESELECT")

    print(f"BUDGET trace_glove_post near={sc.tri_count(root)}")
    sc.export_with_lods("trace_glove_post", root, lod1_ratio=0.58, lod2_ratio=0.28)


def _add_draped_paper(b, cx, top_y, z_back, z_front, width, drape_drop):
    """Build pale butcher paper resting on crate top and draping smoothly over the +Z front edge!"""
    hw = width * 0.5
    thick = 0.0045
    # Profile points (z, y) from back edge flat across top, curving cleanly over rim, hanging down front!
    pts = [
        (z_back, top_y + thick * 0.5),
        (z_back + (z_front - z_back) * 0.45, top_y + thick * 0.5 + 0.0015),
        (z_front - 0.025, top_y + thick * 0.5),
        (z_front + 0.002, top_y + thick * 0.25),
        (z_front + 0.012, top_y - 0.010),
        (z_front + 0.016, top_y - 0.036),
        (z_front + 0.014, top_y - drape_drop),
    ]
    nx = 6
    si = b._slot("butcher_paper")
    top_grid, bot_grid = [], []
    for zi, (pz, py) in enumerate(pts):
        tr, br = [], []
        for xi in range(nx + 1):
            t = xi / float(nx)
            px = cx - hw + t * width
            # Subtle organic curl wave along the hanging front edge
            wave = (0.003 * math.sin(t * math.pi * 2.5)) if zi >= 4 else (0.001 * math.sin(t * math.pi * 2.0))
            tr.append(b.bm.verts.new(sc.g(px, py + wave, pz + (wave if zi >= 4 else 0.0))))
            br.append(b.bm.verts.new(sc.g(px, py - thick + wave, pz - (0.002 if zi >= 4 else 0.0) + (wave if zi >= 4 else 0.0))))
        top_grid.append(tr)
        bot_grid.append(br)

    faces = []
    for j in range(len(pts) - 1):
        for i in range(nx):
            f1 = b.bm.faces.new((top_grid[j][i], top_grid[j][i + 1], top_grid[j + 1][i + 1], top_grid[j + 1][i]))
            f2 = b.bm.faces.new((bot_grid[j + 1][i], bot_grid[j + 1][i + 1], bot_grid[j][i + 1], bot_grid[j][i]))
            f1.smooth = True
            f2.smooth = True
            faces.extend((f1, f2))
    # Close all 4 paper edges cleanly so watertight (zero L33/L34!)
    for i in range(nx):
        faces.append(b.bm.faces.new((top_grid[0][i + 1], top_grid[0][i], bot_grid[0][i], bot_grid[0][i + 1])))
        faces.append(b.bm.faces.new((top_grid[-1][i], top_grid[-1][i + 1], bot_grid[-1][i + 1], bot_grid[-1][i])))
    for j in range(len(pts) - 1):
        faces.append(b.bm.faces.new((top_grid[j][0], top_grid[j + 1][0], bot_grid[j + 1][0], bot_grid[j][0])))
        faces.append(b.bm.faces.new((top_grid[j + 1][-1], top_grid[j][-1], bot_grid[j][-1], bot_grid[j + 1][-1])))
    bmesh.ops.recalc_face_normals(b.bm, faces=faces)
    for f in faces:
        f.material_index = si
        for lp in f.loops:
            lp[b.col] = (0.08, 0.0, 0.08, 1.0)


def _add_brass_button(root, center_g):
    """Exact 4-hole bored brass button (3.8 cm dia) on its thin soft thread, lit side up!"""
    cx, cy, cz = center_g
    r_out = 0.019
    r_well = 0.0125
    thick = 0.0046
    hole_r = 0.0019
    off = 0.0046

    wb = sc.Builder("crate_button_well", (0.0, 0.0, 0.0))
    for qx in (-1.0, 1.0):
        for qz in (-1.0, 1.0):
            hx, hz = qx * off, qz * off
            qcx, qcz = qx * (r_well * 0.50), qz * (r_well * 0.50)
            wb.plate_with_round_hole("brass_aged", r_well * 1.02, r_well * 1.02, thick,
                                     hole_r=hole_r, hole_xy=(hx - qcx, hz - qcz),
                                     segs=14, center_g=(qcx, qcz, thick * 0.5), rings=1)
    wo = wb.to_object(parent=root)
    wo.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    wo.location = sc.g(cx, cy, cz)
    bpy.context.view_layer.objects.active = wo
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    rb = sc.Builder("crate_button_rim", (cx, cy, cz))
    rb.lathe("brass_aged", [
        (r_well * 0.88, 0.000),
        (r_out * 0.90, 0.000),
        (r_out, 0.0032),
        (r_out, 0.0074),
        (r_out * 0.80, 0.0084),
        (r_well * 0.90, 0.0056),
        (r_well * 0.88, 0.000),
    ], center_g=(cx, cy, cz), segs=24, smooth=True, close_caps=False)
    bmesh.ops.remove_doubles(rb.bm, verts=rb.bm.verts[:], dist=1e-5)
    bmesh.ops.recalc_face_normals(rb.bm, faces=rb.bm.faces[:])
    # Short soft dark cotton thread arching cleanly over brass rim onto crate top
    rb.swept_tube("thread_dark", [
        (cx - off, cy + 0.0018, cz - off), (cx - off, cy + 0.0056, cz - off), (cx, cy + 0.0068, cz),
        (cx + off, cy + 0.0058, cz + off), (cx + 0.008, cy + 0.0084, cz + 0.008), (cx + 0.011, cy + 0.0094, cz + 0.011),
        (cx + 0.0145, cy + 0.0080, cz + 0.0145), (cx + 0.0175, cy + 0.0030, cz + 0.0165),
        (cx + 0.0215, cy + 0.0009, cz + 0.0155), (cx + 0.0265, cy + 0.0008, cz + 0.0115),
    ], radius=0.00060, segs=6)
    rb.to_object(parent=root)


def build_trace_lunch_crate():
    """Upturned wooden crate (~0.80 m high) with draped pale paper, crumbs, dandelions, and brass button."""
    sc.reset()
    root = sc.make_root("trace_lunch_crate")
    b = sc.Builder("lunch_crate_body", (0.0, 0.0, 0.0))

    W, D, H = 0.62, 0.44, 0.80
    # Four sturdy vertical corner posts (straight vertical grain + end-grain growth rings!)
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            b.box("oak_dark", (0.052, H - 0.028, 0.052), (sx * (W * 0.5 - 0.030), (H - 0.028) * 0.5, sz * (D * 0.5 - 0.030)), ch=0.005)
    # Side horizontal weathered slats (4 tiers with crisp narrow shadow gaps on all 4 sides!)
    for tier in range(4):
        sy = 0.11 + tier * 0.19
        slat_h = 0.155
        slot = "oak_dark" if tier % 2 == 0 else "oak_wood"
        for sz in (-1.0, 1.0):
            b.box(slot, (W, slat_h, 0.022), (0.0, sy, sz * (D * 0.5 - 0.011)), ch=0.003)
        for sx in (-1.0, 1.0):
            b.box(slot, (0.022, slat_h, D - 0.044), (sx * (W * 0.5 - 0.011), sy, 0.0), ch=0.003)
    # Subtle forged iron strap bands near bottom and upper lip
    for sy in (0.06, 0.72):
        for sz in (-1.0, 1.0):
            b.box("cast_iron", (W + 0.008, 0.024, 0.006), (0.0, sy, sz * (D * 0.5 + 0.001)))
        for sx in (-1.0, 1.0):
            b.box("cast_iron", (0.006, 0.024, D + 0.008), (sx * (W * 0.5 + 0.001), sy, 0.0))
    # Solid slatted top deck (upturned crate bottom!) upper face EXACTLY at y = 0.800 m!
    for i in range(4):
        pz = -0.158 + i * 0.105
        b.box("oak_dark" if i % 2 == 1 else "oak_wood", (W + 0.004, 0.028, 0.098), (0.0, H - 0.014, pz), ch=0.003)

    # Pale butcher paper resting on dark wood top and draping ~0.09 m over the front (+Z) rim!
    _add_draped_paper(b, cx=-0.065, top_y=H, z_back=-0.10, z_front=D * 0.5, width=0.36, drape_drop=0.095)

    # Scatter of bread crumbs & small crust pieces across the paper
    crumbs = [
        (-0.08, 0.05, 0.018, "bread_crust"), (-0.04, 0.02, 0.014, "bread_crumb"),
        (-0.12, 0.08, 0.012, "bread_crumb"), (-0.01, -0.02, 0.016, "bread_crust"),
        (-0.16, -0.02, 0.011, "bread_crumb"), (-0.09, 0.12, 0.010, "bread_crumb"),
        (0.01, 0.09, 0.012, "bread_crumb"), (-0.14, 0.14, 0.014, "bread_crust"),
        (-0.03, 0.15, 0.009, "bread_crumb"), (-0.10, -0.04, 0.011, "bread_crumb"),
    ]
    for i, (cx, cz, sz, sl) in enumerate(crumbs):
        b.box(sl, (sz * 1.2, sz * 0.65, sz * 0.9), (cx, H + 0.004 + sz * 0.32, cz),
              rot_g=(0.15 * sc.hn(11, i), sc.hn(19, i) * math.tau, 0.1 * sc.hn(23, i)), ch=sz * 0.16)

    # Lush real cushion dandelion heads resting on the paper with thin limp stems!
    dbm = bmesh.new()
    duv = dbm.loops.layers.uv.new("UVMap")
    dcol = dbm.loops.layers.float_color.new("Color")
    for fx, fz, rad, yaw in ((-0.14, 0.04, 0.020, 0.35), (-0.01, 0.08, 0.019, 1.55),
                             (-0.07, -0.03, 0.018, -0.60), (-0.11, 0.13, 0.019, 2.35)):
        gm.add_dandelion_head(dbm, duv, dcol, 0, (fx, H + 0.013, fz), radius=rad, stem_b=b, yaw=yaw)

    b.to_object(parent=root)
    bmesh.ops.recalc_face_normals(dbm, faces=dbm.faces[:])
    dm = bpy.data.meshes.new("crate_dandelions")
    dbm.to_mesh(dm)
    dbm.free()
    dm.materials.append(sc.get_mat("dandelion_disc", gm.TEX_DANDELION, alpha=0.98))
    dobj = bpy.data.objects.new("crate_dandelions", dm)
    bpy.context.scene.collection.objects.link(dobj)
    dobj.parent = root

    # Brass 4-hole button on soft thread sitting right beside the pale paper, lit side up!
    _add_brass_button(root, (+0.205, H, +0.075))

    print(f"BUDGET trace_lunch_crate near={sc.tri_count(root)}")
    sc.export_with_lods("trace_lunch_crate", root, lod1_ratio=0.52, lod2_ratio=0.28)


if __name__ == "__main__":
    build_trace_glove_post()
    build_trace_lunch_crate()
