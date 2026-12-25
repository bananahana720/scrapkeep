"""Shared geometry & material helpers for the World 1 Flume timber kit.

Matches src/world/trough.gd profile EXACTLY (Godot Y-up, ride direction -Z):
  - flat bottom width: 2.0 m (x in [-1.0, +1.0], y = 0.0 inside, y = -0.35 outside)
  - arc radius: 7.0 m inside, 7.35 m outside (shell thickness 0.35 m)
  - sweep: 0..115 deg up each side
      inner (s=+1 right / -1 left): (s * (1.0 + 7.0 * sin(a)),  7.0 * (1.0 - cos(a)))
      outer (s=+1 right / -1 left): (s * (1.0 + 7.35 * sin(a)), 7.0 - 7.35 * cos(a))

Material slots match W1_PBR_SETS in src/presentation/spillway_scenery.gd:
  - timber        -> w1_pbr_material("timber")
  - trough_staves -> w1_pbr_material("trough_staves")
  - sluice_iron   -> w1_pbr_material("sluice_iron")
  - dam_concrete  -> w1_pbr_material("dam_concrete")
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

import _ph_common as ph  # noqa: E402
from _ph_common import Part, cbox, gbox, gcyl, gbeam, hn, mix3, mul3, g  # noqa: E402
import common  # noqa: E402

# Exact trough.gd profile constants
FLAT = 2.0
HALF_FLAT = FLAT * 0.5
R_IN = 7.0
SHELL = 0.35
R_OUT = R_IN + SHELL  # 7.35 m
ARC_DEG = 115.0
ARC_RAD = math.radians(ARC_DEG)

# Palette tuned for World 1 redwood timber, iron, concrete, mineral crust & leak darkening
C_TIMBER_DRY = (0.76, 0.72, 0.66)     # sun-bleached upper redwood
C_TIMBER_MID = (0.62, 0.52, 0.43)     # seasoned heartwood
C_TIMBER_WET = (0.34, 0.28, 0.24)     # dark wet wood below leak line
C_CRUST = (0.86, 0.84, 0.78)          # white lime mineral streaks
C_IRON = (0.58, 0.56, 0.53)
C_IRON_DK = (0.34, 0.33, 0.31)
C_IRON_BRIGHT = (0.82, 0.80, 0.76)    # rubbed metal where a band slipped
C_RUST = (0.54, 0.28, 0.17)
C_OLD_PAINT = (0.48, 0.32, 0.22)       # worn paint: red is kept for what hurts
C_CONC = (0.78, 0.76, 0.71)
C_CONC_DK = (0.56, 0.54, 0.50)
C_CONC_WET = (0.44, 0.42, 0.38)
C_HAZARD = (0.82, 0.28, 0.18)         # warning flag / painted number backing
C_NUM_PAINT = (0.94, 0.90, 0.80)      # painted stencil numbers 1..9


def setup_flume_slots():
    common.reset()
    common.SLOTS["timber"] = {"vc": True, "rough": 0.86, "metal": 0.0}
    common.SLOTS["timber_beam"] = {"vc": True, "rough": 0.86, "metal": 0.0}
    common.SLOTS["trough_staves"] = {"vc": True, "rough": 0.84, "metal": 0.0}
    common.SLOTS["sluice_iron"] = {"vc": True, "rough": 0.80, "metal": 0.38}
    common.SLOTS["dam_concrete"] = {"vc": True, "rough": 0.92, "metal": 0.0}
    common.SLOTS["concrete"] = {"vc": True, "rough": 0.90, "metal": 0.0}
    common.SLOTS["signal_orange"] = {"vc": True, "rough": 0.54, "metal": 0.08}
    common.SLOTS["warning_paint"] = {"vc": True, "rough": 0.70, "metal": 0.0}


def arc_pt(deg, side=1.0, r=R_OUT):
    """Return Godot (x, y) on the trough profile arc at angle `deg` up from horizontal floor."""
    a = math.radians(deg)
    return (side * (HALF_FLAT + r * math.sin(a)), R_IN - r * math.cos(a))


def arc_normal(deg, side=1.0):
    """Outward unit normal in Godot (x, y) on the circular side arc."""
    a = math.radians(deg)
    return (side * math.sin(a), -math.cos(a))


def profile_points(r=R_OUT, steps_side=12, max_deg=ARC_DEG):
    """Ordered Godot (x, y) points along the trough profile from left top -> floor -> right top."""
    pts = []
    for i in range(steps_side, -1, -1):
        deg = max_deg * i / float(steps_side)
        pts.append(arc_pt(deg, side=-1.0, r=r))
    # Ensure distinct flat floor mid point
    for i in range(steps_side + 1):
        deg = max_deg * i / float(steps_side)
        pts.append(arc_pt(deg, side=1.0, r=r))
    return pts


def add_arc_band(part, slot, r_in, r_out, depth_z, z_center=0.0, steps_side=10, max_deg=ARC_DEG, color=C_IRON, color_fn=None):
    """Closed manifold thick curved band following exact trough.gd profile (flat middle + left/right arcs)."""
    # Build ordered 2D spine from left top down across flat floor up to right top
    n_tot = steps_side * 2 + 2
    inner_pts = []
    outer_pts = []
    for i in range(steps_side, 0, -1):
        deg = max_deg * i / float(steps_side)
        inner_pts.append(arc_pt(deg, -1.0, r_in))
        outer_pts.append(arc_pt(deg, -1.0, r_out))
    inner_pts.append((-HALF_FLAT, R_IN - r_in))
    outer_pts.append((-HALF_FLAT, R_IN - r_out))
    inner_pts.append((HALF_FLAT, R_IN - r_in))
    outer_pts.append((HALF_FLAT, R_IN - r_out))
    for i in range(1, steps_side + 1):
        deg = max_deg * i / float(steps_side)
        inner_pts.append(arc_pt(deg, 1.0, r_in))
        outer_pts.append(arc_pt(deg, 1.0, r_out))

    hz = depth_z * 0.5
    front_in = [part.bm.verts.new(Vector(g(x, y, z_center + hz))) for (x, y) in inner_pts]
    front_out = [part.bm.verts.new(Vector(g(x, y, z_center + hz))) for (x, y) in outer_pts]
    back_in = [part.bm.verts.new(Vector(g(x, y, z_center - hz))) for (x, y) in inner_pts]
    back_out = [part.bm.verts.new(Vector(g(x, y, z_center - hz))) for (x, y) in outer_pts]

    faces = []
    for i in range(len(inner_pts) - 1):
        col = color_fn(i, len(inner_pts) - 1) if color_fn else color
        f_f = part.bm.faces.new((front_in[i], front_out[i], front_out[i + 1], front_in[i + 1]))
        f_b = part.bm.faces.new((back_in[i + 1], back_out[i + 1], back_out[i], back_in[i]))
        f_o = part.bm.faces.new((front_out[i], back_out[i], back_out[i + 1], front_out[i + 1]))
        f_i = part.bm.faces.new((back_in[i], front_in[i], front_in[i + 1], back_in[i + 1]))
        part.paint([f_f, f_b, f_o, f_i], slot, col)
        faces.extend([f_f, f_b, f_o, f_i])
    # End caps sealing both top tips
    f_l = part.bm.faces.new((back_in[0], back_out[0], front_out[0], front_in[0]))
    f_r = part.bm.faces.new((front_in[-1], front_out[-1], back_out[-1], back_in[-1]))
    part.paint([f_l, f_r], slot, color)
    faces.extend([f_l, f_r])
    return faces


def hex_bolt(p, slot, at_g, normal_g, r=0.055, h=0.08, color=C_IRON_DK):
    """Flat-topped 6-sided bolt deeply embedded into its backing plate (zero floating gap)."""
    nx, ny, nz = normal_g
    nb = Vector((nx, -nz, ny)).normalized()
    a = Vector(g(*at_g))
    return p.rod(slot, a - nb * (h * 0.55), a + nb * (h * 0.45), r, segs=6, color=color)


def paint_flume_weather(p, wet_y=2.8, crust_strength=0.25):
    """Per-face vertex color weathering: dark wet underside, silver-dry top, white mineral crust drips."""
    p.bm.faces.ensure_lookup_table()
    col_layer = p.col
    for f in p.bm.faces:
        slot = p.slots[f.material_index]
        if slot == "warning_paint":
            continue
        cb = f.calc_center_median()
        gx, gy, gz = cb.x, cb.z, -cb.y
        ny = f.normal.z
        lin = f.loops[0][col_layer]
        srgb = tuple(max(0.0, min(1.0, lin[i] ** (1.0 / 2.2))) for i in range(3))
        if slot in ("timber", "timber_beam", "trough_staves"):
            if gy < wet_y:
                t = max(0.0, min(1.0, (wet_y - gy) / max(0.5, wet_y + 1.5)))
                srgb = mix3(srgb, C_TIMBER_WET, 0.52 * t)
            elif ny > 0.45:
                srgb = mix3(srgb, C_TIMBER_DRY, 0.30)
            n = hn(round(gx * 1.4), round(gy * 0.8), round(gz * 1.4))
            if crust_strength > 0.0 and n > 0.78 and gy < wet_y + 1.0:
                srgb = mix3(srgb, C_CRUST, (n - 0.78) * 2.2 * crust_strength)
        elif slot == "sluice_iron":
            n = hn(round(gx * 2.0), round(gy * 2.0), round(gz * 2.0))
            if n > 0.74:
                srgb = mix3(srgb, C_RUST, (n - 0.74) * 1.2)
        elif slot in ("dam_concrete", "concrete"):
            n = hn(round(gx * 0.6), round(gy * 0.4), round(gz * 0.6))
            srgb = mul3(srgb, 0.90 + 0.16 * n)
        srgb = tuple(max(0.18, min(1.0, c)) for c in srgb)
        out = common.rgba(srgb)
        for loop in f.loops:
            loop[col_layer] = out


def route_flume_timber_grain(p):
    """Switch elongated horizontal `timber` / `trough_staves` islands (>= 2.5x next) to `timber_beam`."""
    for src_slot in ("timber", "trough_staves"):
        if src_slot not in p.slots:
            continue
        src_idx = p.slots.index(src_slot)
        p.bm.faces.ensure_lookup_table()
        visited = set()
        for start in p.bm.faces:
            if start in visited or start.material_index != src_idx:
                continue
            stack = [start]
            island = []
            visited.add(start)
            while stack:
                f = stack.pop()
                island.append(f)
                for e in f.edges:
                    for nf in e.link_faces:
                        if nf not in visited and nf.material_index == src_idx:
                            visited.add(nf)
                            stack.append(nf)
            mn_x = mn_y = mn_z = 1e9
            mx_x = mx_y = mx_z = -1e9
            for f in island:
                for v in f.verts:
                    gx, gy, gz = v.co.x, v.co.z, -v.co.y
                    if gx < mn_x: mn_x = gx
                    if gx > mx_x: mx_x = gx
                    if gy < mn_y: mn_y = gy
                    if gy > mx_y: mx_y = gy
                    if gz < mn_z: mn_z = gz
                    if gz > mx_z: mx_z = gz
            dims = [mx_x - mn_x, mx_y - mn_y, mx_z - mn_z]
            s = sorted(dims, reverse=True)
            if s[0] < 2.5 * max(s[1], 1e-4):
                continue
            if not (dims[1] >= dims[0] and dims[1] >= dims[2]):
                ti = p._slot("timber_beam")
                for f in island:
                    f.material_index = ti


def finish_flume(p, origin_g=(0, 0, 0), parent=None, weather=True, wet_y=2.8, crust=0.25):
    route_flume_timber_grain(p)
    if weather:
        paint_flume_weather(p, wet_y=wet_y, crust_strength=crust)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*origin_g), parent=parent)


def export_flume(root, name, max_tris, max_draws):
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
    print(f"FLUME_BUDGET {name}: {tris} T / {verts} V / {draws} D / size=({sx:.2f}, {sy:.2f}, {sz:.2f}) y=[{min(ys):.2f}, {max(ys):.2f}] (cap {max_tris} T / {max_draws} D)")
    if tris > max_tris:
        raise SystemExit(f"{name} exceeded tri budget: {tris}>{max_tris}")
    if draws > max_draws:
        print(f"WARN_BUDGET {name}: draws={draws} > cap={max_draws} (timber_beam grain split)")
    dst = os.path.join(common.MODELS, "world_one", name + ".glb")
    common.export(root, dst)
    return dst
