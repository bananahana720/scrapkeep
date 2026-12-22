"""Story Traces #6: Seven small ground-level objects beside a wheel track.

Real size, zero collision, origin strictly on the ground (y = 0.0), readable from 3 m:
  1. `trace_glove.glb`   — single small LEFT leather work glove
  2. `trace_crumbs.glb`  — dandelion heads & bread crumbs on a square of butcher paper
  3. `trace_button.glb`  — brass coat button with 4 thread holes & dark thread stub
  4. `trace_board.glb`   — weathered oak board (0.60 x 0.40 m) with one clean 6 cm round hole
  5. `trace_washer.glb`  — aged brass flat washer
  6. `trace_pencil.glb`  — stub of a flat red carpenter's pencil
  7. `trace_planks.glb`  — eight separate 2.5 m oak planks across a path, chalk-numbered 53..60

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/story/trace_ground.py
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

TEX_OAK = os.path.join(sc.TEX_DIR, "oak_wood.png")
TEX_NUM = os.path.join(sc.TEX_DIR, "plank_numbers_atlas.png")

sc.MAT_DEF.setdefault("leather_glove", ((0.58, 0.34, 0.16), 0.78, 0.00))
sc.MAT_DEF.setdefault("leather_cuff",  ((0.44, 0.24, 0.11), 0.84, 0.00))
sc.MAT_DEF.setdefault("pencil_red",    ((0.68, 0.16, 0.12), 0.62, 0.00))
sc.MAT_DEF.setdefault("graphite",      ((0.14, 0.14, 0.16), 0.42, 0.35))
sc.MAT_DEF.setdefault("thread_dark",   ((0.14, 0.13, 0.12), 0.94, 0.00))
sc.MAT_DEF.setdefault("chalk_nums",    ((0.92, 0.90, 0.84), 0.96, 0.00))


def _make_dandelion_obj(root, bm_disc, name="dandelion_heads"):
    bmesh.ops.recalc_face_normals(bm_disc, faces=bm_disc.faces[:])
    m = bpy.data.meshes.new(name)
    bm_disc.to_mesh(m)
    bm_disc.free()
    mat = sc.get_mat("dandelion_disc", gm.TEX_DANDELION, alpha=0.98)
    m.materials.append(mat)
    o = bpy.data.objects.new(name, m)
    bpy.context.scene.collection.objects.link(o)
    o.parent = root
    return o


def build_trace_glove(name="trace_glove", scale=1.0):
    """Single soft collapsed worn LEFT leather work glove resting flat on ground (y = 0)."""
    sc.reset()
    root = sc.make_root(name)
    b = sc.Builder(f"{name}_body", (0.0, 0.0, 0.0))
    gm.add_sculpted_glove(b, cx=0.0, cy=0.0, cz=0.0, scale=scale, hand=1.0, yaw=0.0, seed=1)
    b.to_object(parent=root, image_map={"glove_back": gm.TEX_GLOVE, "glove_palm": gm.TEX_PALM})
    print(f"BUDGET {name} near={sc.tri_count(root)}")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, f"{name}.glb"))


def build_trace_crumbs():
    """Scatter of lush dandelion cushion heads on limp stems & bread crumbs on butcher paper."""
    sc.reset()
    root = sc.make_root("trace_crumbs")
    b = sc.Builder("trace_crumbs_body", (0.0, 0.0, 0.0))

    # Slightly curled butcher-paper square (~0.28 x 0.24 m, resting flat on ground y=0.002)
    b.box("butcher_paper", (0.28, 0.004, 0.24), (0.0, 0.002, 0.0), ch=0.001)
    b.box("butcher_paper", (0.06, 0.003, 0.22), (-0.125, 0.007, 0.0), rot_g=(0.0, 0.0, -0.18))
    b.box("butcher_paper", (0.05, 0.003, 0.20), (+0.128, 0.006, 0.01), rot_g=(0.0, 0.0, +0.16))

    # Four lush real-looking dandelion cushions (~3.6 cm across) on thin limp curved stems!
    dbm = bmesh.new()
    duv = dbm.loops.layers.uv.new("UVMap")
    dcol = dbm.loops.layers.float_color.new("Color")
    for fx, fz, rad, yaw in ((-0.065, -0.032, 0.019, 0.3), (+0.054, +0.026, 0.018, 1.45),
                             (+0.018, -0.062, 0.017, -0.55), (-0.032, +0.060, 0.018, 2.25)):
        gm.add_dandelion_head(dbm, duv, dcol, 0, (fx, 0.012, fz), radius=rad, stem_b=b, yaw=yaw)

    # Scatter of bread crumbs & small crust pieces across the paper
    crumbs = [
        (-0.01, 0.01, 0.018, "bread_crust"), (0.025, -0.01, 0.014, "bread_crumb"),
        (-0.04, 0.025, 0.012, "bread_crumb"), (0.075, -0.04, 0.016, "bread_crust"),
        (-0.09, -0.06, 0.011, "bread_crumb"), (0.00, 0.042, 0.010, "bread_crumb"),
        (0.088, 0.055, 0.012, "bread_crumb"), (-0.072, 0.072, 0.014, "bread_crust"),
        (0.04, -0.082, 0.009, "bread_crumb"), (-0.015, -0.04, 0.010, "bread_crumb"),
        (0.055, 0.072, 0.008, "bread_crumb"), (-0.095, 0.012, 0.011, "bread_crumb"),
    ]
    for i, (cx, cz, sz, sl) in enumerate(crumbs):
        b.box(sl, (sz * 1.2, sz * 0.65, sz * 0.9), (cx, 0.004 + sz * 0.32, cz),
              rot_g=(0.15 * sc.hn(11, i), sc.hn(19, i) * math.tau, 0.1 * sc.hn(23, i)), ch=sz * 0.18)

    b.to_object(parent=root)
    _make_dandelion_obj(root, dbm)
    print(f"BUDGET trace_crumbs near={sc.tri_count(root)}")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "trace_crumbs.glb"))


def build_trace_button():
    """Brass coat button (~3.8 cm dia) with 4 TRUE bored-through holes & thin soft dark thread."""
    sc.reset()
    root = sc.make_root("trace_button")
    b = sc.Builder("trace_button_body", (0.0, 0.0, 0.0))

    r_out = 0.019
    r_well = 0.0125
    thick = 0.0046
    # Build 4 real-hole quadrants seamlessly covering the inner recessed well (zero grey pegs!).
    hole_r = 0.0019
    off = 0.0046
    for qx in (-1.0, 1.0):
        for qz in (-1.0, 1.0):
            # Each quadrant is a clean watertight plate_with_round_hole covering [0..r_well]
            qb = sc.Builder("_tmp", (0.0, 0.0, 0.0))
            hx, hz = qx * off, qz * off
            cx, cz = qx * (r_well * 0.50), qz * (r_well * 0.50)
            b.plate_with_round_hole("brass_aged", r_well * 1.02, r_well * 1.02, thick,
                                    hole_r=hole_r, hole_xy=(hx - cx, hz - cz),
                                    segs=16, center_g=(cx, cz, thick * 0.5), rings=1)
    # Rotate flat onto XZ plane so holes pierce straight vertically!
    obj_well = b.to_object(parent=root)
    obj_well.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    obj_well.location = (0.0, 0.0, 0.0)
    bpy.context.view_layer.objects.active = obj_well
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Outer domed brass rim torus cradling the 4-hole well cleanly (zero overlap over holes!)
    rb = sc.Builder("trace_button_rim", (0.0, 0.0, 0.0))
    rb.lathe("brass_aged", [
        (r_well * 0.88, 0.000),
        (r_out * 0.90, 0.000),
        (r_out, 0.0032),
        (r_out, 0.0074),
        (r_out * 0.80, 0.0084),
        (r_well * 0.90, 0.0056),
        (r_well * 0.88, 0.000),
    ], segs=28, smooth=True, close_caps=False)
    bmesh.ops.remove_doubles(rb.bm, verts=rb.bm.verts[:], dist=1e-5)
    bmesh.ops.recalc_face_normals(rb.bm, faces=rb.bm.faces[:])
    # Short, thin, soft curved dark cotton thread looping cleanly through two holes and draping OVER the brass rim!
    rb.swept_tube("thread_dark", [
        (-off, 0.0018, -off), (-off, 0.0056, -off), (0.0, 0.0068, 0.0),
        (+off, 0.0058, +off), (+0.008, 0.0084, +0.008), (+0.011, 0.0094, +0.011),
        (+0.0145, 0.0080, +0.0145), (+0.0175, 0.0030, +0.0165), (+0.0215, 0.0009, +0.0155),
        (+0.0265, 0.0008, +0.0115),
    ], radius=0.00060, segs=6)
    rb.to_object(parent=root)
    print(f"BUDGET trace_button near={sc.tri_count(root)}")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "trace_button.glb"))


def build_trace_board():
    """Weathered oak board (0.60 x 0.40 x 0.032 m) lying flat on ground with ONE clean 6 cm round hole."""
    sc.reset()
    root = sc.make_root("trace_board")
    b = sc.Builder("trace_board_body", (0.0, 0.0, 0.0))

    b.plate_with_round_hole("oak_wood", 0.60, 0.40, 0.032, hole_r=0.030, hole_xy=(0.08, 0.03),
                            segs=36, rim_slot="oak_end", rings=2, uv_scale=1.2)
    obj = b.to_object(parent=root)
    # Rotate flat onto ground XZ plane with bottom strictly at y = 0.0!
    obj.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    obj.location = (0.0, 0.0, 0.016)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    print(f"BUDGET trace_board near={sc.tri_count(root)}")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "trace_board.glb"))


def build_trace_washer():
    """Aged brass flat washer (~4.4 cm OD, 2.0 cm ID, 0.6 cm thick) resting flat on ground."""
    sc.reset()
    root = sc.make_root("trace_washer")
    b = sc.Builder("trace_washer_body", (0.0, 0.0, 0.0))

    r_in, r_out, h = 0.010, 0.022, 0.006
    b.lathe("brass_aged", [
        (r_in, 0.000),
        (r_out - 0.001, 0.000),
        (r_out, 0.0012),
        (r_out, h - 0.0012),
        (r_out - 0.001, h),
        (r_in + 0.0008, h),
        (r_in, h - 0.001),
        (r_in, 0.000),
    ], segs=28, smooth=True, close_caps=False)
    bmesh.ops.remove_doubles(b.bm, verts=b.bm.verts[:], dist=1e-5)
    bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
    b.to_object(parent=root)
    print(f"BUDGET trace_washer near={sc.tri_count(root)}")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "trace_washer.glb"))


def build_trace_pencil():
    """Stub of a flat red carpenter's pencil (~9.5 cm long) with whittled pine tip & flat lead."""
    sc.reset()
    root = sc.make_root("trace_pencil")
    b = sc.Builder("trace_pencil_body", (0.0, 0.0, 0.0))

    # Flat octagonal red barrel lying flat along X (y = 0..0.009 m)
    b.box("pencil_red", (0.072, 0.009, 0.015), (-0.010, 0.0045, 0.0), ch=0.002)
    # Tapered whittled wood tip pointing +X
    b.cyl("oak_wood", (+0.026, 0.0045, 0.0), (+0.044, 0.0045, 0.0), 0.0052, 0.0022, segs=8)
    # Flat dark graphite lead core protruding slightly from tip
    b.box("graphite", (0.010, 0.0022, 0.0042), (+0.046, 0.0045, 0.0))
    # Slightly chewed flat butt end showing pine wood end-grain
    b.box("oak_wood", (0.003, 0.0085, 0.014), (-0.046, 0.0045, 0.0))

    b.to_object(parent=root)
    print(f"BUDGET trace_pencil near={sc.tri_count(root)}")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "trace_pencil.glb"))


def _add_atlas_quad(bm, uv_layer, col_layer, slot_idx, center_g, w, h, cell_idx, yaw=0.0):
    """Flat +Y-facing chalk number quad on top of a plank referencing cell (0..7) of 4x2 atlas."""
    cx, cy, cz = center_g
    col, row = cell_idx % 4, cell_idx // 4
    u0, u1 = col * 0.25, (col + 1) * 0.25
    # PIL row 0 is top -> V = 0.5..1.0 in Blender UV space!
    v1 = 1.0 - row * 0.5
    v0 = v1 - 0.5
    cs, sn = math.cos(yaw), math.sin(yaw)
    hw, hh = w * 0.5, h * 0.5
    pts = [(-hw, -hh), (+hw, -hh), (+hw, +hh), (-hw, +hh)]
    uvs = [(u0, v1), (u1, v1), (u1, v0), (u0, v0)]
    vs = [bm.verts.new(sc.g(cx + lx * cs - lz * sn, cy, cz + lx * sn + lz * cs)) for lx, lz in pts]
    fc = bm.faces.new(vs)
    fc.material_index = slot_idx
    for lp, uv in zip(fc.loops, uvs):
        lp[uv_layer].uv = uv
        lp[col_layer] = (0.0, 0.0, 0.0, 1.0)


def build_trace_planks():
    """Eight separate 2.5 m weathered oak planks across a path, chalk-numbered 53 to 60 in order."""
    sc.reset()
    root = sc.make_root("trace_planks")
    b = sc.Builder("trace_planks_body", (0.0, 0.0, 0.0))

    # Build chalk-number overlay mesh with BLENDED alpha using plank_numbers_atlas.png
    nbm = bmesh.new()
    nuv = nbm.loops.layers.uv.new("UVMap")
    ncol = nbm.loops.layers.float_color.new("Color")

    n_planks = 8
    pitch = 0.34
    for i in range(n_planks):
        cz = (i - (n_planks - 1) * 0.5) * pitch
        cx = (sc.hn(41, i) - 0.5) * 0.14
        yaw = (sc.hn(59, i) - 0.5) * 0.07
        plen = 2.46 + sc.hn(71, i) * 0.12
        slot = "oak_wood" if i % 3 != 1 else "oak_dark"
        # Individual 2.5 m oak plank (straight grain along length X, end-grain rings on both ends!)
        b.box(slot, (plen, 0.042, 0.24), (cx, 0.021, cz), rot_g=(0.0, yaw, 0.0), ch=0.005)
        # Chalk number (53..60) near the left-center top face so it reads clearly from a rolling ball!
        nx = cx - 0.65 * math.cos(yaw)
        nz = cz - 0.65 * math.sin(yaw)
        _add_atlas_quad(nbm, nuv, ncol, 0, (nx, 0.0445, nz), 0.36, 0.18, i, yaw=yaw)

    b.to_object(parent=root)
    bmesh.ops.recalc_face_normals(nbm, faces=nbm.faces[:])
    nm = bpy.data.meshes.new("plank_chalk_numbers")
    nbm.to_mesh(nm)
    nbm.free()
    nm.materials.append(sc.get_mat("chalk_nums", TEX_NUM, alpha=0.98))
    nobj = bpy.data.objects.new("plank_chalk_numbers", nm)
    bpy.context.scene.collection.objects.link(nobj)
    nobj.parent = root

    print(f"BUDGET trace_planks near={sc.tri_count(root)}")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "trace_planks.glb"))


if __name__ == "__main__":
    only = sys.argv[sys.argv.index("--only") + 1:] if "--only" in sys.argv else None
    if not only or "glove" in only:
        build_trace_glove("trace_glove", scale=1.0)
        build_trace_glove("trace_glove_big", scale=1.6)
    if not only or "crumbs" in only:
        build_trace_crumbs()
    if not only or "button" in only:
        build_trace_button()
    if not only:
        build_trace_board()
        build_trace_washer()
        build_trace_pencil()
        build_trace_planks()
