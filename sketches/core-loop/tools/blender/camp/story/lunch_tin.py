"""Story prop #1: lunch_tin (4 states + _lod1, _lod2)

Real size: 24 x 16 x 10 cm (0.24 x 0.16 x 0.10 m). Origin strictly at BOTTOM CENTER (0, 0, 0)
so it hops cleanly on the ground beat.
Four states:
  - `lunch_tin_closed.glb`     (+ _lod1, _lod2): dented enamel/tin box, wire catches, arched handle + wood grip, tiny stamped crew dot mark on lid
  - `lunch_tin_string.glb`     (+ _lod1, _lod2): wrapped in folded butcher paper + crossed twine string + top bow
  - `lunch_tin_open_empty.glb` (+ _lod1, _lod2): hinged lid open 115 deg back, clean brushed-tin interior, dangling wire catches
  - `lunch_tin_open_full.glb`  (+ _lod1, _lod2): lid open, crusty scored loaf half-wrapped in cloth + golden dandelions & green leaves inside

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/story/lunch_tin.py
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

W, D, BASE_H, LID_H = 0.24, 0.10, 0.088, 0.044


def _add_body(b, open_lid=False):
    # Base pan shell: 4 thin riveted walls + bottom plate (hollow inside when open!).
    t = 0.005
    b.box("tin_enamel", (W, t, D), (0.0, t * 0.5, 0.0), ch=0.001)  # floor
    # Front/back walls
    b.box("tin_enamel", (W, BASE_H, t), (0.0, BASE_H * 0.5, D * 0.5 - t * 0.5), ch=0.001)
    b.box("tin_enamel", (W, BASE_H, t), (0.0, BASE_H * 0.5, -D * 0.5 + t * 0.5), ch=0.001)
    # Left/right end walls
    b.box("tin_enamel", (t, BASE_H, D - t * 2), (-W * 0.5 + t * 0.5, BASE_H * 0.5, 0.0), ch=0.001)
    b.box("tin_enamel", (t, BASE_H, D - t * 2), (W * 0.5 - t * 0.5, BASE_H * 0.5, 0.0), ch=0.001)
    # Clean brushed-tin inner liner floor & lip rim!
    b.box("tin_inner", (W - 0.012, 0.003, D - 0.012), (0.0, 0.007, 0.0))
    for sz in (-1.0, 1.0):
        b.box("tin_bare", (W + 0.006, 0.007, 0.007), (0.0, BASE_H, sz * (D * 0.5)), ch=0.001)
    for sx in (-1.0, 1.0):
        b.box("tin_bare", (0.007, 0.007, D + 0.006), (sx * (W * 0.5), BASE_H, 0.0), ch=0.001)
    # Rear hinge barrels (two brass pins along -Z lip!)
    for hx in (-0.068, 0.068):
        b.cyl("tin_bare", (hx - 0.016, BASE_H + 0.002, -D * 0.5 - 0.003), (hx + 0.016, BASE_H + 0.002, -D * 0.5 - 0.003), 0.0045, 0.0045, segs=8)
    # Twin front wire catches! (removed glued-on brown corner postage-stamp patch!)
    for cx in (-0.072, 0.072):
        b.box("tin_bare", (0.014, 0.012, 0.006), (cx, BASE_H - 0.012, D * 0.5 + 0.003))
        if open_lid:
            # Unlatched wire loop hanging loosely downward
            b.swept_tube("tin_bare", [
                (cx - 0.007, BASE_H - 0.014, D * 0.5 + 0.006),
                (cx - 0.008, BASE_H - 0.036, D * 0.5 + 0.012),
                (cx + 0.008, BASE_H - 0.036, D * 0.5 + 0.012),
                (cx + 0.007, BASE_H - 0.014, D * 0.5 + 0.006),
            ], radius=0.0022, segs=6)
        else:
            # Latched wire catch clasping upward onto lid lip
            b.swept_tube("tin_bare", [
                (cx - 0.007, BASE_H - 0.012, D * 0.5 + 0.006),
                (cx - 0.008, BASE_H + 0.014, D * 0.5 + 0.008),
                (cx + 0.008, BASE_H + 0.014, D * 0.5 + 0.008),
                (cx + 0.007, BASE_H - 0.012, D * 0.5 + 0.006),
            ], radius=0.0022, segs=6)


def _add_lid(b, open_deg=0.0):
    """Build domed tin lid pivoted around rear hinge (0, BASE_H, -D/2)."""
    pivot = Vector((0.0, BASE_H + 0.002, -D * 0.5))
    ang = -math.radians(open_deg)
    ca, sa = math.cos(ang), math.sin(ang)

    def xform(x, y, z):
        dy = y - pivot.y
        dz = z - pivot.z
        return (x, pivot.y + dy * ca - dz * sa, pivot.z + dy * sa + dz * ca)

    # Multi-segment rounded dome arched across Z depth (height reaches BASE_H + LID_H ~ 0.132 m)
    n_arc = 6
    lid_w = W + 0.004
    for i in range(n_arc):
        t0 = i / float(n_arc)
        t1 = (i + 1) / float(n_arc)
        a0 = t0 * math.pi
        a1 = t1 * math.pi
        z0 = -math.cos(a0) * (D * 0.5 + 0.002)
        y0 = BASE_H + 0.004 + math.sin(a0) * LID_H
        z1 = -math.cos(a1) * (D * 0.5 + 0.002)
        y1 = BASE_H + 0.004 + math.sin(a1) * LID_H
        p0, p1 = xform(0.0, y0, z0), xform(0.0, y1, z1)
        mid = ((p0[0] + p1[0]) * 0.5, (p0[1] + p1[1]) * 0.5, (p0[2] + p1[2]) * 0.5)
        seg_len = math.hypot(p1[1] - p0[1], p1[2] - p0[2])
        tilt = math.atan2(p1[1] - p0[1], p1[2] - p0[2])
        b.box("tin_enamel", (lid_w, 0.0055, seg_len + 0.004), mid, rot_g=(-tilt, 0.0, 0.0))

    # Left/right domed lid end caps (solid fill matching dome arch — no gap when lid opens!)
    for sx in (-1.0, 1.0):
        b.box("tin_enamel", (0.005, LID_H * 0.92, D * 0.94), xform(sx * (W * 0.5), BASE_H + LID_H * 0.44, 0.0), rot_g=(ang, 0.0, 0.0), ch=0.001)

    # Small recessed scratch mark near front-left lid top (bare metal dot mark, zero words!)
    b.cyl("tin_bare", xform(-0.072, BASE_H + LID_H + 0.001, 0.012), xform(-0.072, BASE_H + LID_H + 0.0035, 0.012), 0.0055, 0.0055, segs=10)

    # Arched wire bail handle with turned wooden grip on lid crown (total height ~ 0.16 m!)
    h_pts = [
        xform(-0.048, BASE_H + LID_H + 0.002, 0.0),
        xform(-0.048, BASE_H + LID_H + 0.026, 0.0),
        xform(-0.028, BASE_H + LID_H + 0.030, 0.0),
        xform(0.028, BASE_H + LID_H + 0.030, 0.0),
        xform(0.048, BASE_H + LID_H + 0.026, 0.0),
        xform(0.048, BASE_H + LID_H + 0.002, 0.0),
    ]
    b.swept_tube("tin_bare", h_pts, radius=0.0028, segs=6)
    b.cyl("oak_dark", xform(-0.028, BASE_H + LID_H + 0.030, 0.0), xform(0.028, BASE_H + LID_H + 0.030, 0.0), 0.0072, 0.0072, segs=10, smooth=True)


def _add_paper_and_string(b):
    # Folded brown butcher-paper belly band wrapped ONLY around middle so domed lid & latches stay readable!
    band_w = 0.130
    band_h = BASE_H + LID_H * 0.90
    band_d = D + 0.018
    b.box("butcher_paper", (band_w, band_h, band_d), (0.0, band_h * 0.5 + 0.001, 0.0), ch=0.003)
    # Crossed twine string routed STRICTLY OUTSIDE the paper band & tin body (zero clipping/dark wedge!)
    hw = W * 0.5 + 0.010
    hd = band_d * 0.5 + 0.0035
    y_bot = 0.004
    y_top_band = band_h + 0.0045
    y_ridge = BASE_H + LID_H + 0.0085
    # Horizontal X-direction loop wrapping around ends & over the lid ridge
    b.swept_tube("twine_string", [
        (-hw, y_bot, -0.002), (-hw, BASE_H + 0.010, -0.002), (-hw * 0.72, y_ridge, -0.002),
        (hw * 0.72, y_ridge, -0.002), (hw, BASE_H + 0.010, -0.002), (hw, y_bot, -0.002), (-hw, y_bot, -0.002)
    ], radius=0.0024, segs=6)
    # Vertical Z-direction loop hugging OUTSIDE the paper band's front, top, back, and bottom faces!
    b.swept_tube("twine_string", [
        (0.0, y_bot, -hd), (0.0, y_top_band, -hd), (0.0, y_ridge, -hd * 0.52),
        (0.0, y_ridge, hd * 0.52), (0.0, y_top_band, hd), (0.0, y_bot, hd), (0.0, y_bot, -hd)
    ], radius=0.0026, segs=6)
    # Proper tight square knot perched right on top of the crossed twine!
    b.cyl("twine_string", (-0.008, y_ridge + 0.002, 0.0), (0.008, y_ridge + 0.002, 0.0), 0.0052, 0.0052, segs=8)
    for sx in (-1.0, 1.0):
        b.swept_tube("twine_string", [
            (0.0, y_ridge + 0.003, 0.0), (sx * 0.022, y_ridge + 0.013, 0.011),
            (sx * 0.032, y_ridge + 0.007, -0.005), (0.0, y_ridge + 0.003, 0.0)
        ], radius=0.0022, segs=6)
        # Short dangling tail ends lying neatly on the ridge
        b.swept_tube("twine_string", [
            (0.0, y_ridge + 0.002, 0.0), (sx * 0.014, y_ridge + 0.003, 0.018),
            (sx * 0.024, y_ridge + 0.002, 0.026)
        ], radius=0.0018, segs=5)


def _add_loaf_and_dandelions(b, root):
    # Crusty rounded bread loaf sitting proud left-center so it reads clearly over the rim!
    b.box("bread_crust", (0.118, 0.068, 0.072), (-0.044, 0.052, 0.002), rot_g=(0.0, 0.05, 0.0), ch=0.016)
    # 3 diagonal scoring crust slashes across top of loaf!
    for si in (-0.028, 0.0, 0.028):
        b.box("bread_crumb", (0.010, 0.008, 0.046), (-0.046 + si, 0.085, 0.002), rot_g=(0.0, 0.55, 0.0))
    # Pale sliced crumb end facing right
    b.box("bread_crumb", (0.008, 0.056, 0.060), (0.015, 0.050, 0.002), rot_g=(0.0, 0.05, 0.0))
    # Wax paper fold tucked under loaf & peeking slightly over front edge
    b.box("butcher_paper", (0.112, 0.024, 0.076), (-0.048, 0.024, 0.002), rot_g=(0.0, 0.04, 0.0))

    # Fresh green serrated leaves + lush real cushion dandelion heads on thin limp stems!
    for li, (lx, lz, yaw, pitch) in enumerate((
        (0.048, -0.012, 0.3, 0.38), (0.066, 0.020, -0.5, 0.30),
        (0.084, -0.004, 0.1, 0.44), (0.056, 0.024, 0.8, 0.34),
    )):
        b.box("leaf_green", (0.052, 0.005, 0.017), (lx, 0.052 + li * 0.008, lz), rot_g=(pitch, yaw, 0.22))
    dbm = bmesh.new()
    duv = dbm.loops.layers.uv.new("UVMap")
    dcol = dbm.loops.layers.float_color.new("Color")
    for fx, fy, fz, yaw in ((0.058, 0.098, 0.010, 0.3), (0.088, 0.090, -0.014, 1.4), (0.044, 0.086, -0.018, 2.5)):
        gm.add_dandelion_head(dbm, duv, dcol, 0, (fx, fy, fz), radius=0.019, stem_b=b, yaw=yaw)
    bmesh.ops.recalc_face_normals(dbm, faces=dbm.faces[:])
    dm = bpy.data.meshes.new("tin_dandelions")
    dbm.to_mesh(dm)
    dbm.free()
    dm.materials.append(sc.get_mat("dandelion_disc", gm.TEX_DANDELION, alpha=0.98))
    dobj = bpy.data.objects.new("tin_dandelions", dm)
    bpy.context.scene.collection.objects.link(dobj)
    dobj.parent = root


def build_state(name, wrapped=False, open_lid=False, filled=False):
    sc.reset()
    root = sc.make_root(name)
    b = sc.Builder(f"{name}_body", (0.0, 0.0, 0.0))
    _add_body(b, open_lid=open_lid)
    _add_lid(b, open_deg=112.0 if open_lid else 0.0)
    if wrapped:
        _add_paper_and_string(b)
    if filled:
        _add_loaf_and_dandelions(b, root)
    b.to_object(parent=root, image_map={"tin_enamel": os.path.join(sc.TEX_DIR, "tin_enamel.png")}, uv_scale=3.8)
    print(f"BUDGET {name} near={sc.tri_count(root)} (400..1500)")
    sc.export_with_lods(name, root, lod1_ratio=0.45, lod2_ratio=0.22)


if __name__ == "__main__":
    if "--full-only" in sys.argv:
        build_state("lunch_tin_open_full", open_lid=True, filled=True)
    else:
        build_state("lunch_tin_closed")
        build_state("lunch_tin_string", wrapped=True)
        build_state("lunch_tin_open_empty", open_lid=True)
        build_state("lunch_tin_open_full", open_lid=True, filled=True)
