"""World 2 Sinkhole Warden piece #4: bc_gallery.glb.

Dark flooded mine gallery ring glimpsed underneath the Ø80 m caisson floor (through the pool
and the bulged cracks). Silhouettes first:
  - 16 curved timber bents spaced every 22.5 deg around r = 10.5..38.0 m
  - Circular wooden walkway deck (r = 14.5..22.5 m) with iron-strapped guard posts & rails
  - Tools left where the crew fled (asymmetric): fallen pickaxes, shovel, mine ore tub /
    wheelbarrow, timber crate, coiled rope, overturned iron bucket

Origin: (0, 0, 0) at bottom center; spans Y = 0.0 .. 7.8 m so the builder sets it directly
beneath the sealed floor at Y = floor_y - 8.0 m.
Budgets: park_large (<= 16,000 tris, <= 3 draws: timber, timber_post, steel).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/bc_gallery.py
"""
import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, hn, mix3, mul3, g  # noqa: E402
import common  # noqa: E402

C_TIMBER = (0.72, 0.78, 0.74)      # cooled lighter timber so silhouette reads under dark water
C_TIMBER_DK = (0.56, 0.62, 0.60)
C_POST = (0.78, 0.84, 0.78)
C_STEEL = (0.64, 0.66, 0.68)
C_STEEL_LT = (0.82, 0.82, 0.80)
C_RUST = (0.68, 0.42, 0.28)
C_ROPE = (0.80, 0.72, 0.56)


def _setup_slots():
    w2.setup_w2_slots()
    common.SLOTS["timber"] = {"vc": True, "rough": 0.88, "metal": 0.04}
    common.SLOTS["timber_post"] = {"vc": True, "rough": 0.86, "metal": 0.04}
    common.SLOTS["steel"] = {"vc": True, "rough": 0.78, "metal": 0.40}


def _pt(r, ang, y):
    return Vector(g(math.sin(ang) * r, y, math.cos(ang) * r))


def _arc_band(part, slot, r0, r1, a_start, a_end, y0, y1, segs, col):
    in_b, out_b, in_t, out_t = [], [], [], []
    for s in range(segs + 1):
        ang = a_start + (a_end - a_start) * s / float(segs)
        in_b.append(part.bm.verts.new(_pt(r0, ang, y0)))
        out_b.append(part.bm.verts.new(_pt(r1, ang, y0)))
        in_t.append(part.bm.verts.new(_pt(r0, ang, y1)))
        out_t.append(part.bm.verts.new(_pt(r1, ang, y1)))
    faces = []
    for s in range(segs):
        faces.append(part.bm.faces.new((in_b[s + 1], in_b[s], out_b[s], out_b[s + 1])))
        faces.append(part.bm.faces.new((in_t[s], out_t[s], out_t[s + 1], in_t[s + 1])))
        faces.append(part.bm.faces.new((in_b[s], in_b[s + 1], in_t[s + 1], in_t[s])))
        faces.append(part.bm.faces.new((out_b[s + 1], out_b[s], out_t[s], out_t[s + 1])))
    if abs((a_end - a_start) - math.tau) > 1e-4:
        faces.append(part.bm.faces.new((in_b[0], in_t[0], out_t[0], out_b[0])))
        faces.append(part.bm.faces.new((out_b[-1], out_t[-1], in_t[-1], in_b[-1])))
    part.paint(faces, slot, col)


def _oriented_box(part, slot, r, ang, y_bot, y_top, w_tan, d_rad, yaw_add=0.0, col=C_TIMBER):
    y_mid = 0.5 * (y_bot + y_top)
    h = y_top - y_bot
    rot_m = Matrix.Rotation(ang + yaw_add, 4, "Z")
    sub = bmesh.new()
    bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((w_tan, d_rad, h, 1.0)))
    xf = Matrix.Translation(_pt(r, ang, y_mid)) @ rot_m
    vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
    faces = [part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces]
    sub.free()
    part.paint(faces, slot, col)


def _add_tool_pickaxe(part, r, ang, y_deck, yaw):
    cx, cy, cz = math.sin(ang) * r, y_deck + 0.08, math.cos(ang) * r
    dx, dz = math.cos(yaw), -math.sin(yaw)
    part.rod("timber", g(cx - dx * 0.75, cy, cz - dz * 0.75), g(cx + dx * 0.75, cy, cz + dz * 0.75),
             0.055, segs=5, color=C_TIMBER)
    px, pz = cx + dx * 0.62, cz + dz * 0.62
    nx, nz = -dz, dx
    part.rod("steel", g(px - nx * 0.48, cy, pz - nz * 0.48), g(px + nx * 0.48, cy, pz + nz * 0.48),
             0.075, r2=0.032, segs=5, color=C_STEEL_LT)


def _add_tool_ore_tub(part, r, ang, y_deck, yaw):
    cx, cz = math.sin(ang) * r, math.cos(ang) * r
    rot_m = Matrix.Rotation(yaw, 4, "Z")
    # Heavy wheeled iron ore tub (clear silhouette from above!)
    sub = bmesh.new()
    bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((1.45, 2.10, 1.05, 1.0)))
    xf = Matrix.Translation(g(cx, y_deck + 0.72, cz)) @ rot_m
    vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
    part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces], "steel", C_RUST)
    sub.free()
    # Base rail undercarriage
    _oriented_box(part, "steel", r, ang, y_deck - 0.02, y_deck + 0.28, 1.28, 1.85, yaw_add=yaw, col=C_STEEL)
    # 4 corner rim flanges
    _oriented_box(part, "steel", r, ang, y_deck + 1.18, y_deck + 1.32, 1.62, 2.26, yaw_add=yaw, col=C_STEEL_LT)


def _add_tool_crate(part, r, ang, y_deck, yaw, w=1.4, d=1.1, h=0.95):
    _oriented_box(part, "timber", r, ang, y_deck - 0.02, y_deck + h, w, d, yaw_add=yaw, col=C_TIMBER)
    _oriented_box(part, "steel", r, ang, y_deck + h * 0.45, y_deck + h * 0.56, w + 0.06, d + 0.06,
                  yaw_add=yaw, col=C_STEEL_LT)


def _add_tool_rope_coil(part, r, ang, y_deck):
    part.ring("timber", 0.34, 0.72, 0.22, segs=12, loc=_pt(r, ang, y_deck + 0.11), color=C_ROPE)


def _add_tool_bucket(part, r, ang, y_deck):
    cx, cz = math.sin(ang) * r, math.cos(ang) * r
    part.cyl("steel", 0.34, 0.28, 0.62, segs=8, loc=g(cx, y_deck + 0.26, cz),
             rot=(math.radians(82.0), 0.2, ang), color=C_STEEL_LT)


def build_gallery():
    _setup_slots()
    root = common.empty("BCGallery")
    part = Part("GalleryRing")

    # Ground base ring skirt so bents sit solidly on rock bed at Y = 0.0..0.45
    _arc_band(part, "steel", 13.8, 22.8, 0.0, math.tau - 0.001, 0.0, 0.45, 32, C_STEEL)
    # Circular wooden walkway deck (Y = 2.65 .. 3.05, r = 14.2 .. 22.4)
    _arc_band(part, "timber", 14.2, 22.4, 0.0, math.tau - 0.001, 2.65, 3.05, 32, C_TIMBER)
    # Twin concentric steel handrail bands around walkway edges (silhouettes read sharply through pool!)
    _arc_band(part, "steel", 14.25, 14.48, 0.0, math.tau - 0.001, 4.10, 4.26, 32, C_STEEL_LT)
    _arc_band(part, "steel", 22.12, 22.35, 0.0, math.tau - 0.001, 4.10, 4.26, 32, C_STEEL_LT)
    # Outer dark gallery sill ring at r = 35.5 .. 38.2 (visible near floor perimeter)
    _arc_band(part, "timber", 35.5, 38.2, 0.0, math.tau - 0.001, 0.0, 0.72, 32, C_TIMBER_DK)

    # 16 curved/stepped timber bents every 22.5 deg (spanning inner pit edge r=11.0 out to r=37.4)
    for k in range(16):
        ang = k * (math.tau / 16.0)
        # Inner tall leg (r = 14.6, Y = 0.0 .. 7.4)
        _oriented_box(part, "timber_post", 14.6, ang, 0.0, 7.4, 0.62, 0.62, col=C_POST)
        # Mid tall leg (r = 22.0, Y = 0.0 .. 7.6)
        _oriented_box(part, "timber_post", 22.0, ang, 0.0, 7.6, 0.62, 0.62, col=C_POST)
        # Outer drift post (r = 36.6, Y = 0.0 .. 7.6)
        _oriented_box(part, "timber_post", 36.6, ang, 0.0, 7.6, 0.68, 0.68, col=C_POST)
        # Heavy radial bent cap beam spanning r = 11.2 .. 37.2 right under the sealed floor!
        _oriented_box(part, "timber", 24.2, ang, 7.12, 7.76, 0.56, 26.0, col=C_TIMBER)
        # Under-walkway cross girder
        _oriented_box(part, "timber", 18.3, ang, 2.25, 2.75, 0.52, 8.6, col=C_TIMBER_DK)
        # Knee braces tying cap beam down into inner & outer posts
        part.beam("timber", _pt(14.6, ang, 4.9), _pt(17.5, ang, 7.25), 0.36, color=C_TIMBER_DK)
        part.beam("timber", _pt(22.0, ang, 4.9), _pt(25.0, ang, 7.25), 0.36, color=C_TIMBER_DK)
        part.beam("timber", _pt(36.6, ang, 4.9), _pt(33.4, ang, 7.25), 0.36, color=C_TIMBER_DK)
        # Iron collar gusset straps at bent corners
        _oriented_box(part, "steel", 14.6, ang, 7.05, 7.82, 0.72, 0.78, col=C_STEEL_LT)
        _oriented_box(part, "steel", 22.0, ang, 7.05, 7.82, 0.72, 0.78, col=C_STEEL_LT)

    # Tools left where the crew fled (asymmetric around the walkway deck y = 3.05!)
    _add_tool_ore_tub(part, 18.4, math.radians(28.0), 3.05, 0.48)
    _add_tool_ore_tub(part, 18.2, math.radians(212.0), 3.05, -0.35)
    _add_tool_crate(part, 19.6, math.radians(66.0), 3.05, 0.22, w=1.6, d=1.2, h=1.05)
    _add_tool_crate(part, 16.8, math.radians(118.0), 3.05, -0.50, w=1.2, d=1.0, h=0.82)
    _add_tool_crate(part, 19.4, math.radians(282.0), 3.05, 0.70, w=1.5, d=1.1, h=0.95)
    _add_tool_pickaxe(part, 17.6, math.radians(44.0), 3.05, 0.90)
    _add_tool_pickaxe(part, 18.8, math.radians(146.0), 3.05, 2.25)
    _add_tool_pickaxe(part, 17.4, math.radians(330.0), 3.05, -0.80)
    _add_tool_rope_coil(part, 16.5, math.radians(176.0), 3.05)
    _add_tool_rope_coil(part, 20.1, math.radians(308.0), 3.05)
    _add_tool_bucket(part, 19.0, math.radians(98.0), 3.05)
    _add_tool_bucket(part, 17.2, math.radians(252.0), 3.05)

    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    tris = common.tri_total(root)
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    print(f"BC_GALLERY: {tris} tris / {draws} draws (cap 16000 T / 3 D)")
    if tris > 16000 or draws > 3:
        raise SystemExit(f"bc_gallery exceeded budget: {tris} T / {draws} D")

    dst = os.path.join(common.MODELS, "world_two", "bc_gallery.glb")
    common.export(root, dst, recalc_closed=True)


if __name__ == "__main__":
    build_gallery()
