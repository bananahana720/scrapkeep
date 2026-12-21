"""Shared helpers for the World 1 powerhouse building kit (Blender recipes).

Coordinate convention: author in Godot axes (+X right, +Y up, +Z toward viewer/outward),
convert to Blender Z-up via g(x, y, z) = (x, -z, y) so glTF export (export_yup=True)
lands every piece upright in Godot with +Z outward and floor at y = 0.

Standard powerhouse flood tide line:
  peak band at y = 3.65..3.92 m (dark brown silt line), wet darkening tapering down to y = 0.0 m.
Every weathered interior/exterior piece shares this exact height so lines match across bays.
"""
import math
import os
import sys
import zlib

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
if BLENDER_DIR not in sys.path:
    sys.path.insert(0, BLENDER_DIR)

import common  # noqa: E402
from common import Part  # noqa: E402

TIDE_Y = 3.85
TIDE_BAND_LO = 3.55
TIDE_BAND_HI = 3.98

# Palette tuned to harmonize with nb3_w1_dam_concrete, nb3_w1_sluice_iron, w1_brick, w1_teal_paint.
C_CONCRETE = (0.86, 0.84, 0.80)
C_CONCRETE_LT = (0.94, 0.92, 0.88)
C_CONCRETE_DK = (0.62, 0.60, 0.56)
C_CONCRETE_STAIN = (0.44, 0.39, 0.34)
C_TIDE_BROWN = (0.34, 0.25, 0.17)
C_TIDE_WET = (0.52, 0.45, 0.37)

C_STEEL = (0.84, 0.82, 0.78)
C_STEEL_DK = (0.44, 0.43, 0.41)
C_RUST = (0.56, 0.30, 0.20)
C_RUST_DK = (0.38, 0.20, 0.13)

C_TEAL = (0.88, 0.92, 0.90)
C_TEAL_LT = (0.96, 0.98, 0.95)
C_TEAL_DK = (0.56, 0.64, 0.62)
C_PUTTY = (0.58, 0.54, 0.44)
C_STENCIL = (0.90, 0.86, 0.74)
C_HAZARD = (0.78, 0.34, 0.24)

C_BRICK_A = (0.94, 0.84, 0.78)
C_BRICK_B = (0.84, 0.70, 0.62)
C_BRICK_CLINK = (0.56, 0.48, 0.44)
C_BRICK_FRESH = (1.00, 0.88, 0.78)
C_MORTAR = (0.76, 0.73, 0.67)
C_MORTAR_FRESH = (0.90, 0.88, 0.82)

C_GLASS = (0.88, 0.95, 0.96)
C_GLASS_EDGE = (0.96, 0.98, 0.98)
C_GLASS_DIRT = (0.64, 0.60, 0.50)


def setup_slots():
    common.reset()
    common.SLOTS["concrete"] = {"vc": True, "rough": 0.90, "metal": 0.0}
    common.SLOTS["steel"] = {"vc": True, "rough": 0.74, "metal": 0.46}
    common.SLOTS["teal_paint"] = {"vc": True, "rough": 0.62, "metal": 0.28}
    common.SLOTS["brick"] = {"vc": True, "rough": 0.92, "metal": 0.0}
    common.SLOTS["window_glass"] = {"vc": True, "rough": 0.14, "metal": 0.12, "alpha": 0.52}


def g(x, y, z):
    """Godot (X right, Y up, Z outward) -> Blender (X right, Y inward, Z up)."""
    return (x, -z, y)


def hn(*args):
    """Deterministic float in [0, 1)."""
    return (zlib.crc32("|".join(str(a) for a in args).encode()) & 0xFFFFFF) / float(0x1000000)


def mix3(a, b, t):
    t = max(0.0, min(1.0, t))
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def mul3(a, k):
    return (max(0.0, min(1.0, a[0] * k)), max(0.0, min(1.0, a[1] * k)), max(0.0, min(1.0, a[2] * k)))


def tide_tint(base_rgb, godot_y, strength=1.0, wobble=0.0):
    """Apply the powerhouse's shared brown flood tide line (y ~ 3.85 m) and wet darkening below it."""
    if strength <= 0.0:
        return base_rgb
    y = godot_y + wobble
    if y > TIDE_BAND_HI:
        return base_rgb
    if y >= TIDE_BAND_LO:
        # Sharp upper crust peaking around TIDE_Y
        dist = abs(y - TIDE_Y) / 0.22
        band = max(0.0, 1.0 - dist * dist)
        c = mix3(base_rgb, C_TIDE_WET, 0.45 * strength)
        return mix3(c, C_TIDE_BROWN, min(1.0, band * 0.85 * strength))
    # Damp submerged zone below flood mark, slightly heavier near floor silt line
    floor_silt = max(0.0, 1.0 - y / 0.85) * 0.35
    c = mix3(base_rgb, C_TIDE_WET, 0.52 * strength)
    c = mix3(c, mul3(C_TIDE_BROWN, 0.85), floor_silt * strength)
    return mul3(c, 1.0 - 0.14 * strength)


def gbox(p, slot, size, at, color, rot=(0, 0, 0)):
    """Axis-aligned box in Godot (w, h, d) centered at Godot (x, y, z)."""
    return p.box(slot, (size[0], size[2], size[1]), loc=g(*at), rot=rot, color=color)


def cbox(p, slot, size, at, color, ch=0.04, rot=(0, 0, 0)):
    """Real chamfered box (all 12 edges beveled by ch metres) in Godot axes, watertight."""
    wx, hy, dz = size
    cx = min(ch, wx * 0.30, hy * 0.30, dz * 0.30)
    if cx <= 1e-4:
        return gbox(p, slot, size, at, color, rot)
    # Build in local Godot coords, then map to Blender via g() + rot + translate.
    sub = bmesh.new()
    bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((wx, dz, hy, 1.0)))
    bmesh.ops.bevel(
        sub,
        geom=list(sub.edges),
        offset=cx,
        segments=1,
        affect="EDGES",
        clamp_overlap=True,
    )
    m = common.mtx(g(*at), rot)
    vmap = {v: p.bm.verts.new(m @ v.co) for v in sub.verts}
    faces = []
    for f in sub.faces:
        faces.append(p.bm.faces.new([vmap[v] for v in f.verts]))
    sub.free()
    return p.paint(faces, slot, color)


def gbeam(p, slot, a, b, w, color, h=None):
    return p.beam(slot, g(*a), g(*b), w, h if h is not None else w, color=color)


def gcyl(p, slot, r1, r2, depth, at, color, segs=10, rot=(0, 0, 0)):
    return p.cyl(slot, r1, r2, depth, segs=segs, loc=g(*at), rot=rot, color=color)


def gbolt(p, slot, at, normal_g, r=0.04, h=0.04, segs=6):
    """Bolt head placed in Godot axes with outward normal in Godot axes."""
    nx, ny, nz = normal_g
    nb = Vector((nx, -nz, ny)).normalized()
    a = Vector(g(*at))
    return p.rod(slot, a - nb * h * 0.25, a + nb * h, r, segs, color=C_STEEL_DK)


def paint_height_weather(p, faces_or_all=None, tide=1.0, stain_fn=None):
    """Per-face vertex color pass using face center in Godot coords (x, y, z) and normal."""
    p.bm.faces.ensure_lookup_table()
    col_layer = p.col
    targets = faces_or_all if faces_or_all is not None else p.bm.faces
    for f in targets:
        c_b = f.calc_center_median()
        gx, gy, gz = c_b.x, c_b.z, -c_b.y
        nb = f.normal
        nx, ny, nz = nb.x, nb.z, -nb.y
        # Read existing linear vertex color -> convert approx sRGB for math
        lin = f.loops[0][col_layer]
        srgb = tuple(max(0.0, min(1.0, lin[i] ** (1.0 / 2.2))) for i in range(3))
        if stain_fn is not None:
            srgb = stain_fn(srgb, gx, gy, gz, nx, ny, nz)
        if tide > 0.0:
            wob = (hn(round(gx * 2), round(gz * 2)) - 0.5) * 0.14
            srgb = tide_tint(srgb, gy, strength=tide, wobble=wob)
        # Subtle grounded contact darkening at very bottom 0.35 m and slight top sun fade
        if gy < 0.35:
            srgb = mul3(srgb, 0.80 + 0.20 * (gy / 0.35))
        if ny > 0.6:
            srgb = mix3(srgb, (0.96, 0.94, 0.90), 0.14)
        out = common.rgba(srgb)
        for loop in f.loops:
            loop[col_layer] = out


def finish_part(p, origin_g=(0, 0, 0), parent=None):
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*origin_g), parent=parent)


def check_and_export(root, name, max_tris, max_draws, out_path=None):
    bpy.context.view_layer.update()
    tris = common.tri_total(root)
    verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    print(f"BUDGET {name}: {tris} T / {verts} V / {draws} D (cap {max_tris} T / {max_draws} D)")
    if tris > max_tris or draws > max_draws:
        raise SystemExit(f"{name} exceeded budget: {tris}>{max_tris} or {draws}>{max_draws}")
    dst = out_path or os.path.join(common.MODELS, "world_one", name + ".glb")
    common.export(root, dst)
    return dst
