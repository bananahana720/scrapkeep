"""Shared geometry & UV-rope helpers for the World 1 Flume barge yard kit.

Extends _flume_common.py with:
  - `mooring_rope` slot (UV-mapped 3-strand helical pale dry manila/hemp rope)
  - `lamp` slot (warm cabin / radio dial emissive glow)
  - `rope_cyl_uv` & `rope_tube_uv` producing clean closed-manifold tubes with
    length-aligned cylindrical UVs (U wraps circumference, V tiles along length).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import _flume_common as fl  # noqa: E402
from _flume_common import Part, cbox, gbox, gcyl, gbeam, g, hex_bolt, hn, mix3, mul3  # noqa: E402
import common  # noqa: E402

C_ROPE = (0.86, 0.79, 0.64)
C_ROPE_LT = (0.94, 0.89, 0.76)
C_ROPE_DK = (0.62, 0.54, 0.41)
C_ROPE_WET = (0.38, 0.34, 0.27)
C_HULL_TEAL = (0.18, 0.40, 0.42)
C_HULL_RUST = (0.48, 0.26, 0.16)
C_HULL_RIM = (0.76, 0.52, 0.20)
C_LAMP = (1.00, 0.76, 0.36)
C_LAMP_CORE = (1.00, 0.88, 0.58)
C_WEED = (0.20, 0.28, 0.16)


def setup_yard_slots():
    fl.setup_flume_slots()
    common.SLOTS["mooring_rope"] = {"vc": True, "rough": 0.88, "metal": 0.0}
    common.SLOTS["lamp"] = {"vc": True, "rough": 0.18, "metal": 0.0, "emit": 2.4}


def _uv_layer(bm):
    layer = bm.loops.layers.uv.get("UVMap")
    if layer is None:
        layer = bm.loops.layers.uv.new("UVMap")
    return layer


def rope_tube_uv(part, slot, pts_g, radii, segs=10, color=C_ROPE, v_tile_m=1.2, u_wrap=1.0, closed=False, cap_ends=True):
    """Closed manifold tube swept along Godot points `pts_g` with per-point radius and seamless helical UVs."""
    if len(pts_g) < 2:
        return []
    if isinstance(radii, (int, float)):
        r_list = [float(radii)] * len(pts_g)
    else:
        r_list = list(radii)
    pts_b = [Vector(g(*p)) for p in pts_g]
    n = len(pts_b)
    arc = [0.0]
    for i in range(1, n):
        arc.append(arc[-1] + (pts_b[i] - pts_b[i - 1]).length)

    # Parallel-transport frame along the curve so rope UV seam never snaps/twists abruptly
    def tangent_at(i):
        if closed:
            t = pts_b[(i + 1) % n] - pts_b[(i - 1) % n]
        elif i == 0:
            t = pts_b[1] - pts_b[0]
        elif i == n - 1:
            t = pts_b[-1] - pts_b[-2]
        else:
            t = pts_b[i + 1] - pts_b[i - 1]
        return t.normalized() if t.length > 1e-6 else Vector((0, 1, 0))

    t0 = tangent_at(0)
    ref = Vector((0, 0, 1)) if abs(t0.z) < 0.85 else Vector((1, 0, 0))
    n0 = t0.cross(ref).normalized()
    frames = [(t0, n0, t0.cross(n0).normalized())]
    for i in range(1, n):
        ti = tangent_at(i)
        tp, np_, bp = frames[-1]
        axis = tp.cross(ti)
        if axis.length > 1e-5:
            ang = math.atan2(axis.length, max(-1.0, min(1.0, tp.dot(ti))))
            rot_m = Matrix.Rotation(ang, 3, axis.normalized())
            ni = (rot_m @ np_).normalized()
        else:
            ni = np_
        bi = ti.cross(ni).normalized()
        frames.append((ti, ni, bi))

    # For closed loops, slightly distribute twist error around seam? Keep segs exact integer wrap
    uv_l = _uv_layer(part.bm)
    rings = []
    for i in range(n):
        c = pts_b[i]
        rr = max(0.005, r_list[i])
        _, ni, bi = frames[i]
        ring = []
        for s in range(segs):
            a = math.tau * s / segs
            v = part.bm.verts.new(c + (ni * math.cos(a) + bi * math.sin(a)) * rr)
            ring.append(v)
        rings.append(ring)

    faces = []
    seg_count = n if closed else (n - 1)
    total_len = arc[-1] + ((pts_b[0] - pts_b[-1]).length if closed else 0.0)
    # Snap V repeat count on closed loops so seam UV matches identically
    v_scale = (round(max(1.0, total_len / v_tile_m)) / max(total_len, 1e-4)) if closed else (1.0 / v_tile_m)

    for i in range(seg_count):
        i2 = (i + 1) % n
        r0 = rings[i]
        r1 = rings[i2]
        v0 = arc[i] * v_scale
        v1 = (total_len if (closed and i == n - 1) else arc[i2]) * v_scale
        for s in range(segs):
            s2 = (s + 1) % segs
            u0 = (s / segs) * u_wrap
            u1 = ((s + 1) / segs) * u_wrap
            f = part.bm.faces.new((r0[s], r0[s2], r1[s2], r1[s]))
            uvs = ((u0, v0), (u1, v0), (u1, v1), (u0, v1))
            for loop, uv in zip(f.loops, uvs):
                loop[uv_l].uv = uv
            faces.append(f)

    if not closed and cap_ends:
        # Flat manifold end caps (keep UVs tidy at cap center)
        f_start = part.bm.faces.new(list(reversed(rings[0])))
        for s, loop in enumerate(f_start.loops):
            a = math.tau * s / segs
            loop[uv_l].uv = (0.5 + 0.35 * math.cos(a), 0.5 + 0.35 * math.sin(a))
        f_end = part.bm.faces.new(list(rings[-1]))
        for s, loop in enumerate(f_end.loops):
            a = math.tau * s / segs
            loop[uv_l].uv = (0.5 + 0.35 * math.cos(a), 0.5 + 0.35 * math.sin(a))
        faces.extend([f_start, f_end])

    part.paint(faces, slot, color)
    return faces


def rope_helix_uv(part, slot, center_g, radius, y_start, y_end, turns, rope_r, segs_loop=16, segs_tube=7, color=C_ROPE):
    """Helical mooring rope wrapping tightly around a vertical bollard post."""
    steps = int(turns * segs_loop)
    pts = []
    cx, _, cz = center_g
    for i in range(steps + 1):
        t = i / float(steps)
        a = t * turns * math.tau
        px = cx + math.cos(a) * radius
        pz = cz + math.sin(a) * radius
        py = y_start + (y_end - y_start) * t
        pts.append((px, py, pz))
    return rope_tube_uv(part, slot, pts, rope_r, segs=segs_tube, color=color, v_tile_m=1.1, cap_ends=True)


def seat_on_ground(part, target_min_y=0.0):
    """Shift a Part's vertices vertically so its lowest point sits flush on target_min_y."""
    if not part.bm.verts:
        return
    min_z = min(v.co.z for v in part.bm.verts)
    dz = target_min_y - min_z
    if abs(dz) > 1e-5:
        for v in part.bm.verts:
            v.co.z += dz


def finish_yard(p, origin_g=(0, 0, 0), parent=None, weather=True, wet_y=0.85, crust=0.18, route_grain=True):
    if route_grain:
        fl.route_flume_timber_grain(p)
    if weather:
        # Leave mooring_rope and lamp untouched by dark wet timber stains except subtle bottom fade
        fl.paint_flume_weather(p, wet_y=wet_y, crust_strength=crust)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*origin_g), parent=parent)


def export_yard(root, name, max_tris, max_draws):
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
    print(f"YARD_BUDGET {name}: {tris} T / {verts} V / {draws} D / size=({sx:.2f}, {sy:.2f}, {sz:.2f}) "
          f"y=[{min(ys):.2f}, {max(ys):.2f}] mats={mats} (cap {max_tris} T / {max_draws} D)")
    if tris > max_tris:
        raise SystemExit(f"{name} exceeded tri budget: {tris}>{max_tris}")
    if draws > max_draws:
        print(f"WARN_BUDGET {name}: draws={draws} > cap={max_draws}")
    dst = os.path.join(common.MODELS, "world_one", name + ".glb")
    common.export(root, dst)
    return dst
