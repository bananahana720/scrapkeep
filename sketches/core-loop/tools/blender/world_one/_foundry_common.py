"""Shared geometry, palette, and export helpers for Brindle's Slag Bowl foundry kit.

Uses ONLY existing World 1 PBR material slots from src/presentation/spillway_scenery.gd:
  - sluice_iron    (dark riveted iron, worn bright brass, soot, rust via vertex colors)
  - penstock_iron  (heavier riveted boiler plate, copper coils, heat-blued iron)
  - teal_paint     (painted riveted steel, clean teal lifting eye, porcelain enamel)
  - brick_infill   (refractory brick furnace throat)
  - timber         (vertical grain wood: front door stiles, upright battens)
  - timber_beam    (horizontal grain wood: walkways, bench slats, ship rails)
  - signal_orange  (street signs, painted hazard plates, megaphone horn, rocket tanks)
  - lamp           (unbaked warm amber glass housings that the fight lights)

Coordinate convention: Godot Y-up (X right, Y up, -Z forward/facing player).
Helpers convert Godot coordinates to Blender Z-up via g(x, y, z) = (x, -z, y).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
for _d in (HERE, BLENDER_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)

import _flume_common as fl  # noqa: E402
from _flume_common import Part, cbox, gbox, gcyl, gbeam, g, hn, mix3, mul3, hex_bolt  # noqa: E402
import common  # noqa: E402

# Foundry palette (sRGB triples painted into vertex colors under W1 PBR textures).
C_IRON = (0.30, 0.31, 0.32)          # dark riveted structural iron
C_IRON_DK = (0.17, 0.18, 0.19)       # deep soot-blackened iron / cast flanges
C_IRON_MID = (0.44, 0.44, 0.43)      # weathered mid-grey iron
C_IRON_BRIGHT = (0.76, 0.75, 0.72)   # rubbed rail tops, wheel rims, worn bolts
C_SOOT = (0.11, 0.10, 0.10)          # furnace soot & exhaust grime
C_RUST = (0.48, 0.23, 0.14)          # oxidized rust streaks below bolts
C_HEAT_BLUE = (0.28, 0.30, 0.38)     # heat-tempered iron near furnace mouth
C_HEAT_ORANGE = (0.64, 0.29, 0.14)   # baked heat-scale near opening

C_BRASS = (0.86, 0.68, 0.28)         # worn bright brass (hands, cables, binnacle)
C_BRASS_DK = (0.56, 0.42, 0.18)      # tarnished aged brass
C_COPPER = (0.74, 0.42, 0.24)        # copper coil / piping

C_TEAL = (0.22, 0.48, 0.46)          # weathered riveted teal steel
C_TEAL_EYE = (0.44, 0.98, 0.92)      # clean standout teal for hookable lifting eye
C_TEAL_DK = (0.14, 0.30, 0.30)       # deep shaded teal

C_WOOD = (0.56, 0.44, 0.32)          # weathered plank walkway / ship rail
C_WOOD_DK = (0.34, 0.26, 0.19)       # damp/sooty timber
C_BENCH_GREEN = (0.26, 0.42, 0.32)   # stolen park bench slat paint
C_DOOR_RUST = (0.56, 0.36, 0.24)     # stolen front door, its paint gone to rust: red is kept for what hurts
C_DOOR_TRIM = (0.82, 0.78, 0.70)     # peeled cream door panel trim
C_PORCELAIN = (0.84, 0.82, 0.76)     # stolen clawfoot bathtub enamel
C_PORCELAIN_CHIP = (0.24, 0.23, 0.22)  # chipped iron edges on tub
C_LEATHER = (0.42, 0.15, 0.13)       # tufted oxblood barber/dentist chair leather
C_LEATHER_DK = (0.24, 0.08, 0.08)    # deep tuft creases
C_SIGN_RUST = (0.56, 0.36, 0.24)     # stolen stop/yield sign, weathered
C_SIGN_YELLOW = (0.86, 0.68, 0.18)   # stolen road sign
C_SIGN_WHITE = (0.90, 0.88, 0.82)    # sign border / painted numerals
C_SIGN_GREEN = (0.18, 0.44, 0.28)    # stolen street-name sign
C_BRICK = (0.64, 0.34, 0.23)         # refractory firebrick
C_BRICK_SCORCH = (0.28, 0.16, 0.13)  # scorched brick mouth edge
C_LAMP = (1.00, 0.74, 0.30)          # warm amber bulkhead lamp glass
C_LAMP_CORE = (1.00, 0.88, 0.56)     # lamp filament core
C_ARMOUR_CREAM = (0.88, 0.84, 0.74)  # stolen player ball hull cream
C_ARMOUR_ORANGE = (0.88, 0.44, 0.18) # stolen player ball accent orange
C_HAZARD = (0.86, 0.34, 0.16)        # warning stripes / rocket bottle
C_PENNANT = (0.62, 0.82, 0.62)       # admiral pennant: on the ochre paint set this comes out sand


def setup_foundry_slots():
    common.reset()
    common.SLOTS["sluice_iron"] = {"vc": True, "rough": 0.78, "metal": 0.42}
    common.SLOTS["penstock_iron"] = {"vc": True, "rough": 0.74, "metal": 0.48}
    common.SLOTS["teal_paint"] = {"vc": True, "rough": 0.58, "metal": 0.28}
    common.SLOTS["brick_infill"] = {"vc": True, "rough": 0.90, "metal": 0.0}
    common.SLOTS["timber"] = {"vc": True, "rough": 0.86, "metal": 0.0}
    common.SLOTS["timber_beam"] = {"vc": True, "rough": 0.86, "metal": 0.0}
    common.SLOTS["signal_orange"] = {"vc": True, "rough": 0.52, "metal": 0.10}
    common.SLOTS["lamp"] = {"vc": True, "rough": 0.18, "metal": 0.0, "emit": 1.6}


def grot_mat(loc_g=(0, 0, 0), rot_g=(0, 0, 0), scale_g=(1, 1, 1)):
    """Godot TRS -> Blender matrix. rot_g is XYZ Euler in Godot space."""
    # Convert Godot Euler XYZ to basis, conjugate by axis swap B = [1,0,0; 0,0,-1; 0,1,0]
    swap = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
    rg = Euler(rot_g, "XYZ").to_matrix()
    rb = swap @ rg @ swap.transposed()
    m = rb.to_4x4()
    s = Matrix.Diagonal((scale_g[0], scale_g[2], scale_g[1], 1.0))
    m = m @ s
    m.translation = Vector(g(*loc_g))
    return m


def gbox_rot(p, slot, size_g, loc_g=(0, 0, 0), rot_g=(0, 0, 0), color=C_IRON, bevel=0.0):
    """Box placed/rotated in Godot Y-up space, optionally chamfered."""
    m = grot_mat(loc_g, rot_g, size_g)
    r = bmesh.ops.create_cube(p.bm, size=1.0, matrix=m)
    verts = r["verts"]
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(p.bm, geom=edges, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
        # Gather newly created verts via faces touching original verts? Use full face scan safely
        p.bm.faces.ensure_lookup_table()
    return p.paint(p._faces(verts), slot, color)


def gprism_y(p, slot, pts_xz, y0, y1, color=C_IRON):
    """Closed manifold extruded polygon in Godot XZ from y0 to y1."""
    if y1 < y0:
        y0, y1 = y1, y0
    lo = [p.bm.verts.new(Vector(g(x, y0, z))) for x, z in pts_xz]
    hi = [p.bm.verts.new(Vector(g(x, y1, z))) for x, z in pts_xz]
    n = len(pts_xz)
    faces = [p.bm.faces.new(list(reversed(lo))), p.bm.faces.new(hi)]
    for i in range(n):
        j = (i + 1) % n
        faces.append(p.bm.faces.new((lo[i], hi[i], hi[j], lo[j])))
    return p.paint(faces, slot, color)


def gprism_z(p, slot, pts_xy, z0, z1, color=C_IRON):
    """Closed manifold extruded polygon in Godot XY from z0 to z1."""
    if z1 < z0:
        z0, z1 = z1, z0
    lo = [p.bm.verts.new(Vector(g(x, y, z0))) for x, y in pts_xy]
    hi = [p.bm.verts.new(Vector(g(x, y, z1))) for x, y in pts_xy]
    n = len(pts_xy)
    faces = [p.bm.faces.new(list(reversed(lo))), p.bm.faces.new(hi)]
    for i in range(n):
        j = (i + 1) % n
        faces.append(p.bm.faces.new((lo[i], lo[j], hi[j], hi[i])))
    return p.paint(faces, slot, color)


def gtorus(p, slot, major_r, minor_r, segs_major=28, segs_minor=10,
           loc_g=(0, 0, 0), rot_g=(0, 0, 0), color=C_IRON, arc=math.tau):
    """Closed torus (or capped torus arc) lying in Godot XZ plane around local Y axis."""
    m = grot_mat(loc_g, rot_g)
    closed = abs(arc - math.tau) < 1e-4
    n_maj = segs_major if closed else segs_major + 1
    rings = []
    for i in range(n_maj):
        a = arc * i / segs_major
        ca, sa = math.cos(a), math.sin(a)
        ring = []
        for j in range(segs_minor):
            b = math.tau * j / segs_minor
            rr = major_r + minor_r * math.cos(b)
            yy = minor_r * math.sin(b)
            ring.append(p.bm.verts.new(m @ Vector(g(rr * ca, yy, rr * sa))))
        rings.append(ring)
    faces = []
    limit = segs_major
    for i in range(limit):
        r0 = rings[i]
        r1 = rings[(i + 1) % len(rings)] if closed else rings[i + 1]
        for j in range(segs_minor):
            j2 = (j + 1) % segs_minor
            faces.append(p.bm.faces.new((r0[j], r1[j], r1[j2], r0[j2])))
    if not closed:
        faces.append(p.bm.faces.new(list(reversed(rings[0]))))
        faces.append(p.bm.faces.new(list(rings[-1])))
    return p.paint(faces, slot, color)


def gtube(p, slot, pts_g, radii, segs=8, color=C_IRON, closed=False, cap_ends=True):
    """Closed manifold tube swept along Godot points `pts_g` with per-point radius."""
    if len(pts_g) < 2:
        return []
    r_list = [float(radii)] * len(pts_g) if isinstance(radii, (int, float)) else list(radii)
    pts_b = [Vector(g(*pt)) for pt in pts_g]
    n = len(pts_b)

    def tangent_at(i):
        if closed:
            t = pts_b[(i + 1) % n] - pts_b[(i - 1) % n]
        elif i == 0:
            t = pts_b[1] - pts_b[0]
        elif i == n - 1:
            t = pts_b[-1] - pts_b[-2]
        else:
            t = pts_b[i + 1] - pts_b[i - 1]
        return t.normalized() if t.length > 1e-6 else Vector((0, 0, 1))

    t0 = tangent_at(0)
    ref = Vector((0, 0, 1)) if abs(t0.z) < 0.85 else Vector((1, 0, 0))
    n0 = t0.cross(ref).normalized()
    frames = [(t0, n0, t0.cross(n0).normalized())]
    for i in range(1, n):
        ti = tangent_at(i)
        tp, np_, _ = frames[-1]
        axis = tp.cross(ti)
        if axis.length > 1e-5:
            ang = math.atan2(axis.length, max(-1.0, min(1.0, tp.dot(ti))))
            ni = (Matrix.Rotation(ang, 3, axis.normalized()) @ np_).normalized()
        else:
            ni = np_
        frames.append((ti, ni, ti.cross(ni).normalized()))

    rings = []
    for i in range(n):
        c = pts_b[i]
        rr = max(0.004, r_list[i])
        _, ni, bi = frames[i]
        rings.append([p.bm.verts.new(c + (ni * math.cos(math.tau * s / segs) + bi * math.sin(math.tau * s / segs)) * rr)
                      for s in range(segs)])
    faces = []
    seg_count = n if closed else n - 1
    for i in range(seg_count):
        r0 = rings[i]
        r1 = rings[(i + 1) % n]
        for s in range(segs):
            s2 = (s + 1) % segs
            faces.append(p.bm.faces.new((r0[s], r0[s2], r1[s2], r1[s])))
    if not closed and cap_ends:
        faces.append(p.bm.faces.new(list(reversed(rings[0]))))
        faces.append(p.bm.faces.new(list(rings[-1])))
    return p.paint(faces, slot, color)


def gpipe_shell(p, slot, profile_r_y, segs=24, a0=0.0, a1=math.tau,
                loc_g=(0, 0, 0), rot_g=(0, 0, 0), color=C_IRON):
    """Closed manifold revolved solid from closed 2D loop [(r, y), ...] around local Y.
    If partial arc (a1 - a0 < tau), end caps close both radial cuts cleanly."""
    m = grot_mat(loc_g, rot_g)
    closed_arc = abs((a1 - a0) - math.tau) < 1e-4
    n_a = segs if closed_arc else segs + 1
    n_p = len(profile_r_y)
    rings = []
    for i in range(n_a):
        a = a0 + (a1 - a0) * (i / segs)
        ca, sa = math.cos(a), math.sin(a)
        rings.append([p.bm.verts.new(m @ Vector(g(r * ca, y, r * sa))) for r, y in profile_r_y])
    faces = []
    for i in range(segs):
        r0 = rings[i]
        r1 = rings[(i + 1) % len(rings)] if closed_arc else rings[i + 1]
        for j in range(n_p):
            j2 = (j + 1) % n_p
            faces.append(p.bm.faces.new((r0[j], r1[j], r1[j2], r0[j2])))
    if not closed_arc:
        faces.append(p.bm.faces.new(list(reversed(rings[0]))))
        faces.append(p.bm.faces.new(list(rings[-1])))
    return p.paint(faces, slot, color)


def gcyl_rot(p, slot, r1, r2, depth, loc_g=(0, 0, 0), rot_g=(0, 0, 0), color=C_IRON, segs=12):
    """Cylinder rotated in Godot space (default cylinder axis is Godot +Y)."""
    m = grot_mat(loc_g, rot_g)
    res = bmesh.ops.create_cone(
        p.bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r1, radius2=r2, depth=depth, matrix=m,
    )
    return p.paint(p._faces(res["verts"]), slot, color)


def chain_link(p, slot, center_g, rot_g=(0, 0, 0), length=0.38, width=0.22, wire_r=0.042,
               segs_bend=5, segs_tube=6, color=C_IRON_DK):
    """One closed oval forged chain link centered at center_g (major axis local X)."""
    m = grot_mat(center_g, rot_g)
    straight = max(0.02, (length - width) * 0.5)
    rb = max(0.03, width * 0.5 - wire_r)
    pts_local = []
    for i in range(segs_bend + 1):
        a = -math.pi * 0.5 + math.pi * i / segs_bend
        pts_local.append((straight + rb * math.cos(a), 0.0, rb * math.sin(a)))
    for i in range(segs_bend + 1):
        a = math.pi * 0.5 + math.pi * i / segs_bend
        pts_local.append((-straight + rb * math.cos(a), 0.0, rb * math.sin(a)))
    pts_b = [m @ Vector(g(*pt)) for pt in pts_local]
    n = len(pts_b)
    # Build closed ring frames in local plane (normal = local Y -> rotated)
    nrm_b = (m.to_3x3() @ Vector(g(0, 1, 0))).normalized()
    rings = []
    for i in range(n):
        prev_p = pts_b[(i - 1) % n]
        next_p = pts_b[(i + 1) % n]
        tang = (next_p - prev_p).normalized()
        out_v = tang.cross(nrm_b).normalized()
        rings.append([
            p.bm.verts.new(pts_b[i] + (out_v * math.cos(math.tau * s / segs_tube) + nrm_b * math.sin(math.tau * s / segs_tube)) * wire_r)
            for s in range(segs_tube)
        ])
    faces = []
    for i in range(n):
        r0, r1 = rings[i], rings[(i + 1) % n]
        for s in range(segs_tube):
            s2 = (s + 1) % segs_tube
            faces.append(p.bm.faces.new((r0[s], r0[s2], r1[s2], r1[s])))
    return p.paint(faces, slot, color)


def paint_foundry_weather(p, soot_top_y=None, rust_amt=0.14, noise_amt=0.06):
    """Subtle vertex-color weathering: face noise, soot darkening on top/inside, rust drips on underside."""
    p.bm.faces.ensure_lookup_table()
    col_layer = p.col
    for f in p.bm.faces:
        slot = p.slots[f.material_index]
        if slot == "lamp":
            continue
        cb = f.calc_center_median()
        gx, gy, gz = cb.x, cb.z, -cb.y
        ny = f.normal.z
        lin = f.loops[0][col_layer]
        srgb = [max(0.0, min(1.0, lin[i] ** (1.0 / 2.2))) for i in range(3)]
        n = (hn(gx * 2.1, gy * 2.7, gz * 2.3) - 0.5) * noise_amt
        srgb = [max(0.02, min(0.98, c + n)) for c in srgb]
        if slot in ("sluice_iron", "penstock_iron", "teal_paint"):
            if ny < -0.25 and rust_amt > 0.0:
                t = rust_amt * min(1.0, (-ny - 0.2) * 1.4)
                srgb = list(mix3(tuple(srgb), C_RUST, t))
            if soot_top_y is not None and gy > soot_top_y:
                t = min(0.45, (gy - soot_top_y) * 0.22)
                srgb = list(mix3(tuple(srgb), C_SOOT, t))
        c_lin = common.rgba(tuple(srgb))
        for loop in f.loops:
            loop[col_layer] = c_lin


def finish_foundry(p, origin_g=(0, 0, 0), parent=None, weather=True, soot_top_y=None, rust_amt=0.14, route_grain=False):
    if route_grain:
        fl.route_flume_timber_grain(p)
    if weather:
        paint_foundry_weather(p, soot_top_y=soot_top_y, rust_amt=rust_amt)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*origin_g), parent=parent)


def export_foundry(root, name, max_tris, max_draws):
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
    mats = sorted({m.name for o in common.tree(root) if o.type == "MESH" for m in o.data.materials if m})
    nodes = [o.name for o in common.tree(root) if o.type == "MESH"]
    print(f"FOUNDRY_BUDGET {name}: {tris} T / {verts} V / {draws} D / "
          f"size=({sx:.2f}, {sy:.2f}, {sz:.2f}) "
          f"x=[{min(xs):.2f},{max(xs):.2f}] y=[{min(ys):.2f},{max(ys):.2f}] z=[{min(zs):.2f},{max(zs):.2f}] "
          f"nodes={nodes} mats={mats} (cap {max_tris} T / {max_draws} D)")
    if tris > max_tris:
        raise SystemExit(f"{name} exceeded tri budget: {tris}>{max_tris}")
    if max_draws is not None and draws > max_draws:
        raise SystemExit(f"{name} exceeded draw budget: {draws}>{max_draws}")
    dst = os.path.join(common.MODELS, "world_one", name + ".glb")
    common.export(root, dst)
    return dst
