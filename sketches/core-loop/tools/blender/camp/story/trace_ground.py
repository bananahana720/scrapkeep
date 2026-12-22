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


def build_trace_glove():
    """Single small LEFT leather work glove resting flat on ground (y = 0)."""
    sc.reset()
    root = sc.make_root("trace_glove")
    b = sc.Builder("trace_glove_body", (0.0, 0.0, 0.0))

    s = 0.88  # small glove (~0.21 m long total!)
    # Cuff (+Z), palm (0), thumb splayed RIGHT (+X for a LEFT glove palm-down fingers pointing -Z!)
    b.box("leather_cuff", (0.088 * s, 0.022 * s, 0.086 * s), (0.0, 0.011 * s, +0.068 * s), ch=0.004 * s)
    b.box("leather_glove", (0.082 * s, 0.024 * s, 0.078 * s), (0.0, 0.012 * s, -0.004 * s), ch=0.005 * s)
    # Separated thumb splayed +X (left hand palm down!)
    b.cyl("leather_glove", (+0.036 * s, 0.011 * s, +0.010 * s), (+0.068 * s, 0.009 * s, -0.028 * s),
          0.013 * s, 0.009 * s, segs=8)
    # Four gently splayed tapered fingers pointing -Z
    for fx, flen, dx in ((-0.029, 0.052, -0.008), (-0.010, 0.064, -0.002),
                         (+0.010, 0.060, +0.003), (+0.029, 0.048, +0.009)):
        b.cyl("leather_glove", (fx * s, 0.011 * s, -0.040 * s),
              ((fx + dx) * s, 0.008 * s, (-0.040 - flen) * s), 0.0095 * s, 0.007 * s, segs=8)
    b.to_object(parent=root)
    print(f"BUDGET trace_glove near={sc.tri_count(root)}")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "trace_glove.glb"))


def build_trace_crumbs():
    """Scatter of dandelion heads and bread crumbs on a square of butcher paper."""
    sc.reset()
    root = sc.make_root("trace_crumbs")
    b = sc.Builder("trace_crumbs_body", (0.0, 0.0, 0.0))

    # Slightly curled butcher-paper square (~0.28 x 0.24 m, resting flat on ground y=0.002)
    b.box("butcher_paper", (0.28, 0.004, 0.24), (0.0, 0.002, 0.0), ch=0.001)
    # Two slight folded edge flaps
    b.box("butcher_paper", (0.06, 0.003, 0.22), (-0.125, 0.007, 0.0), rot_g=(0.0, 0.0, -0.18))
    b.box("butcher_paper", (0.05, 0.003, 0.20), (+0.128, 0.006, 0.01), rot_g=(0.0, 0.0, +0.16))

    # Four golden spiky dandelion heads scattered with short cut green stems
    for fx, fz, yaw in ((-0.065, -0.035, 0.3), (+0.052, +0.028, 1.4),
                        (+0.018, -0.064, -0.5), (-0.032, +0.062, 2.2)):
        b.cyl("leaf_green", (fx, 0.007, fz),
              (fx - math.cos(yaw) * 0.042, 0.006, fz - math.sin(yaw) * 0.042), 0.0035, 0.0028, segs=6)
        b.cyl("flower_gold", (fx, 0.004, fz), (fx, 0.016, fz), 0.007, 0.009, segs=8)
        for pk in range(10):
            pa = pk * math.tau / 10.0 + yaw
            b.box("flower_gold", (0.020, 0.003, 0.0055),
                  (fx + math.cos(pa) * 0.011, 0.013 + (0.004 if pk % 2 else 0.0), fz + math.sin(pa) * 0.011),
                  rot_g=(0.0, -pa, 0.22 if pk % 2 else 0.44))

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
    print(f"BUDGET trace_crumbs near={sc.tri_count(root)}")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "trace_crumbs.glb"))


def build_trace_button():
    """Brass coat button (real size ~3.8 cm dia) with rim, 4 thread holes, and dark thread stub."""
    sc.reset()
    root = sc.make_root("trace_button")
    b = sc.Builder("trace_button_body", (0.0, 0.0, 0.0))

    r_out = 0.019
    b.lathe("brass_aged", [
        (0.001, 0.000),
        (r_out * 0.90, 0.000),
        (r_out, 0.003),
        (r_out, 0.0075),
        (r_out * 0.80, 0.0082),
        (r_out * 0.68, 0.0052),
        (0.001, 0.0050),
    ], segs=24, smooth=True, close_caps=False)
    # Four dark thread holes recessed into center well
    for hx, hz in ((-0.0045, -0.0045), (+0.0045, -0.0045), (-0.0045, +0.0045), (+0.0045, +0.0045)):
        b.cyl("thread_dark", (hx, 0.0048, hz), (hx, 0.0062, hz), 0.0022, 0.0022, segs=8)
    # Broken dark cotton thread crossed through two holes with a short curled tail!
    b.swept_tube("thread_dark", [
        (-0.0045, 0.0056, -0.0045), (0.0, 0.0084, 0.0), (+0.0045, 0.0056, +0.0045),
        (+0.014, 0.0088, +0.012), (+0.025, 0.0032, +0.020), (+0.032, 0.0022, +0.014),
    ], radius=0.0011, segs=6)

    b.to_object(parent=root)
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
    build_trace_glove()
    build_trace_crumbs()
    build_trace_button()
    build_trace_board()
    build_trace_washer()
    build_trace_pencil()
    build_trace_planks()
