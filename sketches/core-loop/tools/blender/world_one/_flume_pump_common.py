"""Shared geometry, palette, weathering, and export helpers for the Flume Warden Pump.

Coordinate convention: Godot Y-up (+Y up, +X to the river, +Z south).
Helpers convert Godot coordinates to Blender Z-up via g(x, y, z) = (x, -z, y).

Material slots match W1_PBR_SETS in src/presentation/spillway_scenery.gd:
  - hot_steel : tint (1.38, 1.35, 1.33), albedo mean ~ (0.725, 0.698, 0.695), NO inked seam grid.
                Used for cast blue-green pressure iron, bare brass rub marks, soot, rust,
                the heat-bright bell interior, and the chipped yellow enamel handle.
  - glass     : unbaked translucent placeholder for the hot core drum (fight drives heat glow).

NOTE: Because hot_steel multiplies vertex_color * tex_alb * tint_color (~1.0 effective factor!),
vertex colors in sRGB map nearly 1:1 to final in-game albedo before directional lighting.
Keep iron lifted slightly lighter than raw cast iron so it reads cleanly in the shadowed drum.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
for _d in (HERE, BLENDER_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)

import _foundry_common as fc  # noqa: E402
from _foundry_common import Part, g, grot_mat, gbox_rot, gcyl_rot, gbeam, gpipe_shell, gtube, hex_bolt, hn, mix3, mul3  # noqa: E402
import common  # noqa: E402

# Darker, grittier worn blue-grey-teal pressure iron (one step darker and less green than pass 1).
C_PUMP_IRON = (0.19, 0.27, 0.28)       # primary weathered dark blue-iron
C_PUMP_IRON_LT = (0.28, 0.36, 0.37)    # lifted cast ribs, flanges & crown edges
C_PUMP_IRON_DK = (0.12, 0.17, 0.18)    # recessed pockets, deep shoulders, foot body
# Cream enamel: the pump is the palest thing in the drum, against orange rock and blue machines.
C_ENAMEL = (0.96, 0.91, 0.78)
C_ENAMEL_SHADE = (0.80, 0.72, 0.58)
C_PUMP_PATCH = (0.27, 0.30, 0.33)      # mismatched repair plate / steel staple iron
C_IRON_WORN = (0.68, 0.70, 0.70)       # scraped bare metal (teeth, lower lip, rack guides)
C_OIL = (0.07, 0.08, 0.08)             # heavy dark oil streaks & grease drips
C_SOOT = (0.09, 0.08, 0.08)            # deep soot darkening, crack groove, vault opening
C_RUST = (0.46, 0.21, 0.12)            # oxidized rust streaks below bolts
C_VERDIGRIS = (0.26, 0.42, 0.35)       # subtle patina around dark bronze foundry plate

# Brass & bronze (working teeth, rub marks, foundry plate, bleed cocks).
# Distinctly antique copper-bronze so the Handle's safety yellow owns yellow alone!
C_BRASS = (0.58, 0.39, 0.20)           # antique worked copper-bronze
C_BRASS_HOT = (0.74, 0.52, 0.28)       # rubbed bronze tooth tips / bearing edges
C_BRASS_DK = (0.38, 0.25, 0.14)        # dark tarnished bronze plate & tooth roots

# Heat-bright bell interior (unbaked vertex colors; glows warm under drum bounce light).
C_HEAT_CROWN = (0.98, 0.72, 0.34)      # hottest upper vault throat
C_HEAT_MID = (0.90, 0.44, 0.18)        # glowing amber-copper mid interior
C_HEAT_LOW = (0.58, 0.26, 0.14)        # scorched heat-scale near inner lip
C_HEAT_EDGE = (0.80, 0.54, 0.24)       # rubbed warm bronze bottom rim edge

# Handle ONLY — no yellow anywhere else on the machine.
C_HANDLE_YELLOW = (1.00, 0.84, 0.10)   # thick safety-yellow enamel
C_HANDLE_YELLOW_DK = (0.82, 0.62, 0.08) # shaded enamel bevel / grime near saddle
C_HANDLE_PRIMER = (0.30, 0.20, 0.14)   # dark oxide primer halo around chips
C_HANDLE_STEEL = (0.80, 0.79, 0.76)    # bare metal worn through by hands & hooks


def setup_pump_slots():
    common.reset()
    common.SLOTS["hot_steel"] = {"vc": True, "rough": 0.68, "metal": 0.28}
    common.SLOTS["glass"] = {"color": "ffbe6e", "alpha": 0.34, "rough": 0.08}
    common.SLOTS["lamp"] = {"color": "ff4a18", "emit": 2.4, "rough": 0.22}


def smoothstep(edge0, edge1, x):
    if edge1 == edge0:
        return 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def wrap_deg_dist(a_deg, b_deg):
    d = (a_deg - b_deg + 180.0) % 360.0 - 180.0
    return abs(d)


def paint_faces(p, faces, slot, fn):
    """Per-face callback painting fn(gx, gy, gz, nx, ny, nz, f) -> srgb tuple."""
    idx = p._slot(slot)
    for f in faces:
        f.material_index = idx
        c = f.calc_center_median()
        gx, gy, gz = c.x, c.z, -c.y
        nx, ny, nz = f.normal.x, f.normal.z, -f.normal.y
        col = common.rgba(fn(gx, gy, gz, nx, ny, nz, f))
        for loop in f.loops:
            loop[p.col] = col
    return faces


def paint_verts(p, faces, slot, fn, smooth=True):
    """Smooth per-loop vertex color painting fn(gx, gy, gz, nx, ny, nz) -> srgb tuple."""
    idx = p._slot(slot)
    for f in faces:
        f.material_index = idx
        if smooth:
            f.smooth = True
        for loop in f.loops:
            v = loop.vert
            gx, gy, gz = v.co.x, v.co.z, -v.co.y
            n = v.normal if v.normal.length > 1e-5 else f.normal
            col = common.rgba(fn(gx, gy, gz, n.x, n.z, -n.y))
            loop[p.col] = col
    return faces


def add_beveled_tooth(p, slot, center_g, yaw_rad, w_rad, h_y, w_tan,
                      taper_bot=0.80, bevel_bot=0.14, color_fn=None):
    """Sculpted cast-brass dog tooth: chamfered tapered wedge along local radial X."""
    cx, cy, cz = center_g
    ca, sa = math.cos(yaw_rad), math.sin(yaw_rad)
    tx, tz = -sa, ca
    hr, ht = w_rad * 0.5, w_tan * 0.5
    y_top, y_mid, y_bot = cy + h_y * 0.5, cy - h_y * 0.5 + bevel_bot, cy - h_y * 0.5
    stations = [
        (y_top, 1.00, 1.00),
        (y_mid, 0.94, 0.96),
        (y_bot, taper_bot * 0.80, taper_bot * 0.92),
    ]
    rings = []
    for yy, sr, st in stations:
        r0, r1 = hr * sr, ht * st
        c_r, c_t = r0 * 0.22, r1 * 0.16
        # Chamfered octagonal footprint in radial/tangential plane
        pts = [
            (-r0 + c_r, -r1), (r0 - c_r, -r1), (r0, -r1 + c_t), (r0, r1 - c_t),
            (r0 - c_r, r1), (-r0 + c_r, r1), (-r0, r1 - c_t), (-r0, -r1 + c_t),
        ]
        ring = []
        for dr, dt in pts:
            wx = cx + dr * ca + dt * tx
            wz = cz + dr * sa + dt * tz
            ring.append(p.bm.verts.new(Vector(g(wx, yy, wz))))
        rings.append(ring)
    faces = []
    ns = len(rings[0])
    for i in range(len(rings) - 1):
        a0, a1 = rings[i], rings[i + 1]
        for s in range(ns):
            s2 = (s + 1) % ns
            faces.append(p.bm.faces.new((a0[s], a0[s2], a1[s2], a1[s])))
    faces.append(p.bm.faces.new(list(reversed(rings[0]))))
    faces.append(p.bm.faces.new(rings[-1]))
    if color_fn:
        return paint_verts(p, faces, slot, color_fn, smooth=False)
    return p.paint(faces, slot, C_BRASS)


def add_curved_patch(p, slot, r_fn, ang_start_deg, ang_end_deg, y0, y1, thick=0.08,
                     cols=8, rows=5, color_fn=None, color=C_PUMP_PATCH):
    """Watertight curved plate hugging any axisymmetric surface defined by r_fn(deg, y)."""
    grid_in = []
    grid_out = []
    for iy in range(rows + 1):
        y = y0 + (y1 - y0) * (iy / rows)
        row_in = []
        row_out = []
        for ix in range(cols + 1):
            deg = ang_start_deg + (ang_end_deg - ang_start_deg) * (ix / cols)
            rad = math.radians(deg)
            ca, sa = math.cos(rad), math.sin(rad)
            r0 = r_fn(deg, y) - 0.025  # embed slightly so zero gap
            r1 = r_fn(deg, y) + thick
            row_in.append(p.bm.verts.new(Vector(g(r0 * ca, y, r0 * sa))))
            row_out.append(p.bm.verts.new(Vector(g(r1 * ca, y, r1 * sa))))
        grid_in.append(row_in)
        grid_out.append(row_out)

    faces = []
    for iy in range(rows):
        for ix in range(cols):
            faces.append(p.bm.faces.new((grid_out[iy][ix], grid_out[iy][ix + 1],
                                         grid_out[iy + 1][ix + 1], grid_out[iy + 1][ix])))
            faces.append(p.bm.faces.new((grid_in[iy][ix + 1], grid_in[iy][ix],
                                         grid_in[iy + 1][ix], grid_in[iy + 1][ix + 1])))
    # Perimeter walls
    for ix in range(cols):
        faces.append(p.bm.faces.new((grid_in[0][ix], grid_in[0][ix + 1],
                                     grid_out[0][ix + 1], grid_out[0][ix])))
        faces.append(p.bm.faces.new((grid_out[rows][ix], grid_out[rows][ix + 1],
                                     grid_in[rows][ix + 1], grid_in[rows][ix])))
    for iy in range(rows):
        faces.append(p.bm.faces.new((grid_out[iy][0], grid_in[iy][0],
                                     grid_in[iy + 1][0], grid_out[iy + 1][0])))
        faces.append(p.bm.faces.new((grid_in[iy][cols], grid_out[iy][cols],
                                     grid_out[iy + 1][cols], grid_in[iy + 1][cols])))
    if color_fn:
        return paint_faces(p, faces, slot, color_fn)
    return p.paint(faces, slot, color)


def finish_pump(p, origin_g=(0, 0, 0), parent=None):
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*origin_g), parent=parent)


def export_pump(root, name, max_tris, max_draws):
    bpy.context.view_layer.update()
    tris = common.tri_total(root)
    verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    xs, ys, zs = [], [], []
    for o in common.tree(root):
        if o.type != "MESH":
            continue
        for corner in o.bound_box:
            wc = o.matrix_world @ Vector(corner)
            xs.append(wc.x)
            ys.append(wc.z)
            zs.append(-wc.y)
    sx = max(xs) - min(xs) if xs else 0.0
    sy = max(ys) - min(ys) if ys else 0.0
    sz = max(zs) - min(zs) if zs else 0.0
    print(f"PUMP_BUDGET {name}: {tris} T / {verts} V / {draws} D / "
          f"size=({sx:.2f}, {sy:.2f}, {sz:.2f}) x=[{min(xs):.2f},{max(xs):.2f}] "
          f"y=[{min(ys):.2f},{max(ys):.2f}] z=[{min(zs):.2f},{max(zs):.2f}] "
          f"(cap {max_tris} T / {max_draws} D)")
    if tris > max_tris:
        raise SystemExit(f"{name} exceeded tri budget: {tris}>{max_tris}")
    if draws > max_draws:
        raise SystemExit(f"{name} exceeded draw budget: {draws}>{max_draws}")
    dst = os.path.join(common.MODELS, "world_one", name + ".glb")
    common.export(root, dst)
    return dst
