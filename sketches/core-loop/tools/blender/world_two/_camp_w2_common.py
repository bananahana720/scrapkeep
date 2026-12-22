"""Shared helpers for World 2 (the Dig) enemy camp machine recipes (Blender).

Coordinate convention: author in Godot Y-up axes (+X right, +Y up, +Z front/outward),
mapped via g(x, y, z) = (x, -z, y) so glTF exports upright in Godot with ground at y = 0.

Contract for every camp_<enemy>.glb in assets/models/world_two/:
  - Base (1..2 draws from steel/timber/rock/scorch) — never moves
  - Part_1 .. Part_5 (1 draw each, origin at own center of mass)
  - Door (1 draw, origin exactly on hinge pin/axle, opens toward +Z)
  - Spin (1 draw, origin exactly on rotation axle)
  - Lamp (1 draw, emissive `lamp` material)
  - Empties: Mouth (y = 0.2, clear of body), Smoke (stack/mast/vent top)
  - Total budget: <= 16,000 tris, <= 10 draws

Contract for every camp_<enemy>_remains.glb:
  - <= 2,000 tris, <= 2 draws
  - Burrower remains include empties RampLow and RampHigh.

World 2 material language:
  Square timber, wedges, chain, and steel. Copper-green bolt stains and rust on iron.
  Cap-lamp yellow marks what is alive (lamps, a handrail, one painted number).
  No concrete, no teal, no brick.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
W1_DIR = os.path.join(BLENDER_DIR, "world_one")
for _d in (BLENDER_DIR, W1_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)

import _ph_common as ph  # noqa: E402
from _ph_common import Part, cbox, gbox, gcyl, gbeam, hn, mix3, mul3  # noqa: E402
import common  # noqa: E402

# World 2 palette (no concrete, no teal, no brick)
C_IRON = (0.64, 0.62, 0.59)
C_IRON_LT = (0.78, 0.75, 0.70)
C_IRON_DK = (0.36, 0.35, 0.34)
C_RUST = (0.58, 0.31, 0.18)
C_RUST_DK = (0.40, 0.21, 0.13)
C_VERDIGRIS = (0.34, 0.52, 0.44)  # copper-green bolt staining
C_CHAIN = (0.30, 0.29, 0.27)

C_TIMBER = (0.68, 0.52, 0.35)
C_TIMBER_LT = (0.80, 0.64, 0.44)
C_TIMBER_DK = (0.44, 0.32, 0.21)
C_TIMBER_END = (0.84, 0.70, 0.50)

C_ROCK = (0.56, 0.52, 0.48)
C_ROCK_DK = (0.38, 0.35, 0.33)
C_ROCK_ORE = (0.46, 0.49, 0.43)  # faint oxidized copper hue in Pit rock

C_SAFETY_YELLOW = (0.86, 0.66, 0.14)  # cap-lamp yellow for rails / painted marks
C_YELLOW_DK = (0.66, 0.48, 0.10)
C_SCORCH = (0.20, 0.18, 0.17)  # never pure zero black so Sinkhole shows form
C_LAMP_HEX = "d98816"  # deep warm cap-lamp amber-yellow; keeps hue in Pit sun


def setup_w2_slots():
    common.reset()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.78, "metal": 0.42}
    common.SLOTS["timber"] = {"vc": True, "rough": 0.86, "metal": 0.06}
    common.SLOTS["timber_post"] = {"vc": True, "rough": 0.84, "metal": 0.04}
    common.SLOTS["timber_beam"] = {"vc": True, "rough": 0.84, "metal": 0.04}
    common.SLOTS["rock"] = {"vc": True, "rough": 0.92, "metal": 0.02}
    common.SLOTS["basalt_columns"] = {"vc": True, "rough": 0.88, "metal": 0.02}
    common.SLOTS["basalt_hex"] = {"vc": True, "rough": 0.86, "metal": 0.02}
    common.SLOTS["scorch"] = {"vc": True, "rough": 0.96, "metal": 0.0}
    common.SLOTS["lamp"] = {"color": C_LAMP_HEX, "emit": 0.85, "rough": 0.22}


def g(x, y, z):
    """Godot (X right, Y up, Z front) -> Blender (X right, Y back, Z up)."""
    return (x, -z, y)


def vec_g(v):
    """Blender vector -> Godot tuple."""
    return (v.x, v.z, -v.y)


def empty_g(name, at_g, parent=None):
    return common.empty(name, loc=g(*at_g), parent=parent)


def ring_g(p, slot, r_in, r_out, depth, segs=16, at=(0, 0, 0), rot=(0, 0, 0), color=None, arc=(0.0, 2 * math.pi)):
    return p.ring(slot, r_in, r_out, depth, segs=segs, loc=g(*at), rot=rot, color=color, arc=arc)


def rod_g(p, slot, a_g, b_g, r, segs=8, color=None, r2=None):
    return p.rod(slot, g(*a_g), g(*b_g), r, segs=segs, color=color, r2=r2)


def hex_bolt(p, slot, at_g, normal_g, r=0.045, h=0.032, color=None):
    """Low flat-topped 6-sided bolt head close in colour to the steel it holds."""
    nx, ny, nz = normal_g
    nb = Vector((nx, -nz, ny)).normalized()
    a = Vector(g(*at_g))
    col = color if color is not None else C_IRON_DK
    return p.rod(slot, a - nb * h * 0.20, a + nb * h * 0.72, r, segs=6, color=col)


def bolt_row(p, slot, a_g, b_g, normal_g, count, r=0.042, h=0.030, color=None):
    ax, ay, az = a_g
    bx, by, bz = b_g
    for i in range(count):
        t = i / float(max(1, count - 1)) if count > 1 else 0.5
        hex_bolt(p, slot, (ax + (bx - ax) * t, ay + (by - ay) * t, az + (bz - az) * t), normal_g, r=r, h=h, color=color)


def wedge(p, slot, size, at_g, rot=(0, 0, 0), color=C_TIMBER_DK):
    """Closed manifold tapered timber/iron wedge seated against a joint."""
    wx, hy, dz = size
    outline = [(-wx * 0.5, -hy * 0.5), (wx * 0.5, -hy * 0.5), (wx * 0.5, hy * 0.08), (-wx * 0.5, hy * 0.5)]
    m = common.mtx(g(*at_g), rot) @ Matrix.Rotation(math.pi / 2, 4, "X")
    return p.prism(slot, outline, dz, matrix=m, color=color)


def slab_quad(p, slot, p00, p10, p11, p01, thickness, color=None):
    """Solid closed 6-face thick plate from 4 Godot-space corners extruded symmetrically along its normal."""
    v = [Vector(g(*pt)) for pt in (p00, p10, p11, p01)]
    n = (v[1] - v[0]).cross(v[3] - v[0])
    if n.length < 1e-6:
        return []
    n.normalize()
    ht = thickness * 0.5
    lo = [p.bm.verts.new(pt - n * ht) for pt in v]
    hi = [p.bm.verts.new(pt + n * ht) for pt in v]
    faces = [p.bm.faces.new((lo[3], lo[2], lo[1], lo[0])), p.bm.faces.new((hi[0], hi[1], hi[2], hi[3]))]
    for i in range(4):
        j = (i + 1) % 4
        faces.append(p.bm.faces.new((lo[i], lo[j], hi[j], hi[i])))
    return p.paint(faces, slot, color)


def corrugated_panel(p, slot, origin_g, u_dir_g, v_dir_g, width, height, waves=6, amp=0.055, thick=0.065, color=None, color_alt=None):
    """Manifold corrugated iron sheet with real visible wall thickness at every edge.

    u_dir_g runs across the corrugations (width), v_dir_g runs along the ribs (height).
    """
    u = Vector(g(*u_dir_g)).normalized()
    v = Vector(g(*v_dir_g)).normalized()
    n = u.cross(v).normalized()
    orig = Vector(g(*origin_g))
    steps = max(4, waves * 4)
    front_b, front_t, back_b, back_t = [], [], [], []
    ht = thick * 0.5
    for i in range(steps + 1):
        frac = i / float(steps)
        s = (frac - 0.5) * width
        wave = math.sin(frac * waves * math.tau) * amp
        base = orig + u * s - v * (height * 0.5) + n * wave
        top = orig + u * s + v * (height * 0.5) + n * wave
        front_b.append(p.bm.verts.new(base + n * ht))
        front_t.append(p.bm.verts.new(top + n * ht))
        back_b.append(p.bm.verts.new(base - n * ht))
        back_t.append(p.bm.verts.new(top - n * ht))
    faces = []
    for i in range(steps):
        col = color_alt if (color_alt is not None and (i // 2) % 2 == 1) else color
        f_front = p.bm.faces.new((front_b[i], front_b[i + 1], front_t[i + 1], front_t[i]))
        f_back = p.bm.faces.new((back_b[i + 1], back_b[i], back_t[i], back_t[i + 1]))
        f_bot = p.bm.faces.new((back_b[i], back_b[i + 1], front_b[i + 1], front_b[i]))
        f_top = p.bm.faces.new((front_t[i], front_t[i + 1], back_t[i + 1], back_t[i]))
        p.paint([f_front, f_back, f_bot, f_top], slot, col)
        faces.extend([f_front, f_back, f_bot, f_top])
    # End caps close both left and right sheet edges
    f_l = p.bm.faces.new((back_b[0], front_b[0], front_t[0], back_t[0]))
    f_r = p.bm.faces.new((front_b[-1], back_b[-1], back_t[-1], front_t[-1]))
    p.paint([f_l, f_r], slot, color_alt or color)
    faces.extend([f_l, f_r])
    return faces


def cable_tube(p, slot, pts_g, r=0.055, segs=6, color=C_CHAIN):
    """Closed manifold thick cable running through a polyline of Godot-space points."""
    pts = [Vector(g(*pt)) for pt in pts_g]
    rings = []
    for i, pt in enumerate(pts):
        if i == 0:
            tan = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            tan = (pts[-1] - pts[-2]).normalized()
        else:
            tan = (pts[i + 1] - pts[i - 1]).normalized()
        up = Vector((0, 0, 1)) if abs(tan.z) < 0.9 else Vector((1, 0, 0))
        side = tan.cross(up).normalized()
        ortho = side.cross(tan).normalized()
        ring = []
        for k in range(segs):
            a = k * math.tau / segs
            ring.append(p.bm.verts.new(pt + (side * math.cos(a) + ortho * math.sin(a)) * r))
        rings.append(ring)
    faces = [p.bm.faces.new(list(reversed(rings[0]))), p.bm.faces.new(rings[-1])]
    for i in range(len(rings) - 1):
        ra, rb = rings[i], rings[i + 1]
        for k in range(segs):
            kn = (k + 1) % segs
            faces.append(p.bm.faces.new((ra[k], ra[kn], rb[kn], rb[k])))
    return p.paint(faces, slot, color)


def chain_sag(p, slot, a_g, b_g, sag=0.25, links=7, r=0.048, color=C_CHAIN):
    """Readable forged chain of alternating oriented closed links between two Godot points."""
    ax, ay, az = a_g
    bx, by, bz = b_g
    pts = []
    for i in range(links + 1):
        t = i / float(links)
        drop = 4.0 * sag * t * (1.0 - t)
        pts.append((ax + (bx - ax) * t, ay + (by - ay) * t - drop, az + (bz - az) * t))
    for i in range(links):
        p0, p1 = Vector(g(*pts[i])), Vector(g(*pts[i + 1]))
        mid = (p0 + p1) * 0.5
        d = p1 - p0
        length = d.length
        if length < 1e-4:
            continue
        q = Vector((0, 0, 1)).rotation_difference(d.normalized())
        twist = Quaternion(d.normalized(), (i % 2) * math.pi * 0.5)
        m = Matrix.LocRotScale(mid, twist @ q, Vector((r * 1.45, r * 0.72, length * 1.12)))
        res = bmesh.ops.create_cube(p.bm, size=1.0, matrix=m)
        p.paint(p._faces(res["verts"]), slot, color)


def rock_chunk(p, slot, at_g, rx, ry, rz, seed=1, color=C_ROCK):
    """Faceted angular quarry rock boulder (closed manifold icosphere)."""
    bm_tmp = bmesh.new()
    bmesh.ops.create_icosphere(bm_tmp, subdivisions=1, radius=1.0)
    for v in bm_tmp.verts:
        jitter = 0.78 + 0.44 * hn(seed, round(v.co.x * 100), round(v.co.y * 100), round(v.co.z * 100))
        v.co = Vector((v.co.x * rx * jitter, v.co.z * rz * jitter, v.co.y * ry * jitter))
        if v.co.z < -ry * 0.35:
            v.co.z = -ry * 0.35
    m = Matrix.Translation(Vector(g(*at_g)))
    vmap = {v: p.bm.verts.new(m @ v.co) for v in bm_tmp.verts}
    faces = [p.bm.faces.new([vmap[v] for v in f.verts]) for f in bm_tmp.faces]
    bm_tmp.free()
    return p.paint(faces, slot, color)


def route_timber_grain(p):
    """Route every connected `timber` island with longest side >= 2.5 * next side to:
    - `timber_post` when upright (longest axis is Y) — ALWAYS, across every Dig asset.
    - `timber_beam` on structural horizontal beams (excluding Plank_* / Chock nodes,
      which keep `timber` / `timber_strut` plank grain, also horizontal!).
    Also skips routing inside `export_w2_camp` if the node already carries explicit timber_post/beam.
    """
    if "timber" not in p.slots:
        return
    is_plank_node = p.name.startswith(("Plank_", "Chock"))
    timber_idx = p.slots.index("timber")
    p.bm.faces.ensure_lookup_table()
    visited = set()
    for start in p.bm.faces:
        if start in visited or start.material_index != timber_idx:
            continue
        stack = [start]
        island = []
        visited.add(start)
        while stack:
            f = stack.pop()
            island.append(f)
            for e in f.edges:
                for nf in e.link_faces:
                    if nf not in visited and nf.material_index == timber_idx:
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
        if dims[1] >= dims[0] and dims[1] >= dims[2]:
            ti = p._slot("timber_post")
            for f in island:
                f.material_index = ti
        elif not is_plank_node and p.name in ("Base", "Timber", "TimberFrame", "LegsTimber", "GateTimber"):
            ti = p._slot("timber_beam")
            for f in island:
                f.material_index = ti


def paint_w2_weather(p, verdigris_y=None):
    """Per-face World 2 weathering: grounded base dirt, subtle copper-green stain near bolts, slight top fade."""
    p.bm.faces.ensure_lookup_table()
    col_layer = p.col
    for f in p.bm.faces:
        slot = p.slots[f.material_index]
        if slot == "lamp":
            continue
        cb = f.calc_center_median()
        gx, gy, gz = cb.x, cb.z, -cb.y
        nb = f.normal
        ny = nb.z
        lin = f.loops[0][col_layer]
        srgb = tuple(max(0.0, min(1.0, lin[i] ** (1.0 / 2.2))) for i in range(3))
        # Subtle dust/dirt grounding near y = 0..0.45 m
        if gy < 0.45:
            t = 1.0 - max(0.0, gy) / 0.45
            srgb = mix3(srgb, C_ROCK_DK, 0.28 * t)
        # Subtle rust & verdigris mottling on steel surfaces
        if slot == "steel":
            n = hn(round(gx * 2.5), round(gy * 2.5), round(gz * 2.5))
            if n > 0.72:
                srgb = mix3(srgb, C_RUST, (n - 0.72) * 0.75)
            elif n < 0.14 and verdigris_y is not None and abs(gy - verdigris_y) < 1.2:
                srgb = mix3(srgb, C_VERDIGRIS, (0.14 - n) * 2.0)
        elif slot in ("timber", "timber_post", "timber_beam"):
            n = hn(round(gx * 2.0), round(gy * 3.0), round(gz * 2.0))
            srgb = mul3(srgb, 0.88 + 0.20 * n)
        elif slot == "rock":
            n = hn(round(gx * 1.8), round(gy * 1.8), round(gz * 1.8))
            srgb = mix3(srgb, C_ROCK_ORE, 0.22 * n)
        # Never crush faces to pure black; lift sky-facing normals gently
        if ny > 0.55:
            srgb = mix3(srgb, (0.94, 0.90, 0.84), 0.12)
        srgb = tuple(max(0.16, min(1.0, c)) for c in srgb)
        out = common.rgba(srgb)
        for loop in f.loops:
            loop[col_layer] = out


def add_caged_lamp_box(base, at_g, w, h, d):
    """Recessed iron bulkhead frame + protective cross-bars on Base around a crowned box lamp."""
    cx, cy, cz = at_g
    cbox(base, "steel", (w + 0.16, 0.09, d + 0.16), (cx, cy + h * 0.5 + 0.042, cz + 0.052), C_IRON_DK, ch=0.012)
    cbox(base, "steel", (w + 0.14, 0.08, d + 0.11), (cx, cy - h * 0.5 - 0.032, cz + 0.034), C_IRON_DK, ch=0.010)
    for sx in (-1.0, 1.0):
        cbox(base, "steel", (0.08, h + 0.12, d + 0.095), (cx + sx * (w * 0.5 + 0.044), cy, cz + 0.028), C_IRON_DK, ch=0.010)
    zf = cz + d * 0.5 + 0.05
    gbeam(base, "steel", (cx, cy - h * 0.5, zf), (cx, cy + h * 0.5, zf), 0.036, C_RUST_DK)
    gbeam(base, "steel", (cx - w * 0.5, cy, zf + 0.014), (cx + w * 0.5, cy, zf + 0.014), 0.036, C_RUST_DK)


def add_caged_lamp_round(base, at_g, r, depth, facing_z=True):
    """Iron bezel collar + wire guard around a thick round miner headlamp."""
    cx, cy, cz = at_g
    if facing_z:
        ring_g(base, "steel", r * 0.90, r * 1.18, depth + 0.08, segs=12, at=(cx, cy, cz + 0.03), rot=(math.pi / 2, 0, 0), color=C_IRON_DK)
        zf = cz + depth * 0.5 + 0.055
        gbeam(base, "steel", (cx - r, cy, zf), (cx + r, cy, zf), 0.034, C_RUST_DK)
        gbeam(base, "steel", (cx, cy - r, zf + 0.014), (cx, cy + r, zf + 0.014), 0.034, C_RUST_DK)
    else:
        ring_g(base, "steel", r * 0.88, r * 1.18, 0.08, segs=12, at=(cx, cy - depth * 0.45, cz), color=C_IRON_DK)
        ring_g(base, "steel", r * 0.88, r * 1.14, 0.08, segs=12, at=(cx, cy + depth * 0.45, cz), color=C_IRON_DK)
        for k in range(4):
            a = k * math.pi * 0.5 + math.pi * 0.25
            ox, oz = math.cos(a) * r * 1.02, math.sin(a) * r * 1.02
            gbeam(base, "steel", (cx + ox, cy - depth * 0.45, cz + oz), (cx + ox, cy + depth * 0.45, cz + oz), 0.032, C_RUST_DK)


def add_crowned_lamp(part, at_g, shape="cyl", r=0.20, depth=0.14, rot=(math.pi / 2, 0, 0), w=0.4, h=0.25):
    """Append a thick crowned 3D lamp lens (never a flat paper card) into a shared Lamp Part."""
    cx, cy, cz = at_g
    if shape == "cyl":
        part.cyl("lamp", r, r * 0.94, depth * 0.65, segs=12, loc=g(cx, cy, cz), rot=rot)
        if abs(rot[0] - math.pi / 2) < 0.25:
            part.cyl("lamp", r * 0.82, r * 0.52, depth * 0.45, segs=10, loc=g(cx, cy, cz + depth * 0.30), rot=rot)
        else:
            part.cyl("lamp", r * 0.82, r * 0.52, depth * 0.45, segs=10, loc=g(cx, cy + depth * 0.30, cz), rot=rot)
    elif shape == "box":
        part.box("lamp", (w, depth * 0.72, h), loc=g(cx, cy, cz), rot=rot)
        part.box("lamp", (w * 0.80, depth * 0.50, h * 0.76), loc=g(cx, cy, cz + depth * 0.36), rot=rot)


def center_of_mass_g(p):
    if not p.bm.verts:
        return (0.0, 0.0, 0.0)
    acc = Vector((0.0, 0.0, 0.0))
    for v in p.bm.verts:
        acc += v.co
    acc /= float(len(p.bm.verts))
    return vec_g(acc)


def finish_part_com(p, parent=None, weather=True, verdigris_y=None):
    route_timber_grain(p)
    if weather:
        paint_w2_weather(p, verdigris_y=verdigris_y)
    com = center_of_mass_g(p)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*com), parent=parent)


def finish_pivot(p, pivot_g, parent=None, weather=True, verdigris_y=None):
    route_timber_grain(p)
    if weather:
        paint_w2_weather(p, verdigris_y=verdigris_y)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*pivot_g), parent=parent)


def export_w2_camp(root, name, is_remains=False, max_tris=None, max_draws=None):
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
            gx, gy, gz = wc.x, wc.z, -wc.y
            xs.append(gx)
            ys.append(gy)
            zs.append(gz)
    sx = max(xs) - min(xs) if xs else 0.0
    sy = max(ys) - min(ys) if ys else 0.0
    sz = max(zs) - min(zs) if zs else 0.0
    lo_y = min(ys) if ys else 0.0
    hi_y = max(ys) if ys else 0.0
    cap_t = max_tris if max_tris is not None else (2000 if is_remains else 16000)
    cap_d = max_draws if max_draws is not None else (2 if is_remains else 10)
    print(f"W2_CAMP_BUDGET {name}: {tris} T / {verts} V / {draws} D / size=({sx:.2f}, {sy:.2f}, {sz:.2f}) y=[{lo_y:.2f}, {hi_y:.2f}] (cap {cap_t} T / {cap_d} D)")
    if tris > cap_t or draws > cap_d:
        print(f"WARN_BUDGET {name}: {tris}>{cap_t} or {draws}>{cap_d}")
        if tris > cap_t:
            raise SystemExit(f"{name} exceeded tri budget: {tris}>{cap_t}")
    dst = os.path.join(common.MODELS, "world_two", name + ".glb")
    common.export(root, dst)
    return dst
