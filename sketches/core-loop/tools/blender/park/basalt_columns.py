"""Packed columnar basalt ridges, curved corners, broken ends, fallen prisms and hanging clusters
for the Sinkhole (stage 4), rebuilt after Reynisfjara (Part A).

Geometry rules:
  - Columns 1.2 to 1.8 m wide, 5 to 7 sides (Voronoi over jittered triangular lattice), 3+ rows deep.
  - Long uninterrupted vertical shafts win: at most 1 column in 5 carries a single real break (2..4 cm offset).
  - Neighbouring tops sit tight (0.2..0.6 m delta); only the broken end steps down to ground over 3..4 columns.
  - Sculpted 0.5..1.5 m earthy soil & clinker cap sits over the upper crown.
  - Every standing ridge is >= 3x as long as it is high, curves gently in one arc, and sinks deep into ground (-2.0 m).

Materials:
  - Standing ridges, corners, ends, hanging clusters: slot "world_rock" (dressed with neutral basalt_columns.gdshader).
  - Fallen prisms: slot "world_rock_loose" (neutral basalt_columns.gdshader).
  - Single vertex color attribute COLOR_0 only: r = soil/clinker cap mask, g = damp base, b = crevice AO.

Run:
  nice -n 10 /home/andrew/.local/bin/blender --background --threads 2 --python-exit-code 1 \
    --python sketches/core-loop/tools/blender/park/basalt_columns.py -- [--out DIR] [--only ID[,ID]]
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import random
import struct
import sys

import bpy
from mathutils import Euler, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import common

SKETCH = HERE.parents[2]
MODELS = SKETCH / "assets/models/park"


def _clip_poly_halfplane(poly, px, pz, nx, nz):
    if not poly:
        return []
    out = []
    n = len(poly)
    for i in range(n):
        a = poly[i]
        b = poly[(i + 1) % n]
        da = (a[0] - px) * nx + (a[1] - pz) * nz
        db = (b[0] - px) * nx + (b[1] - pz) * nz
        if da <= 0.0:
            out.append(a)
        if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
            t = da / (da - db)
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


def _dedupe_poly(poly, min_edge=0.07):
    if len(poly) < 3:
        return []
    out = [poly[0]]
    for p in poly[1:]:
        if math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) >= min_edge:
            out.append(p)
    while len(out) >= 3 and math.hypot(out[0][0] - out[-1][0], out[0][1] - out[-1][1]) < min_edge:
        out.pop()
    return out if len(out) >= 3 else []


def _poly_centroid(poly):
    return sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)


def _shrink_poly(poly, gap):
    cx, cz = _poly_centroid(poly)
    out = []
    for x, z in poly:
        dx, dz = x - cx, z - cz
        d = math.hypot(dx, dz)
        if d > gap + 0.05:
            s = (d - gap) / d
            out.append((cx + dx * s, cz + dz * s))
        else:
            out.append((cx + dx * 0.5, cz + dz * 0.5))
    return out


def voronoi_columns(seed_pts, gap=0.028, clip_r=2.8):
    cells = []
    for i, (sx, sz) in enumerate(seed_pts):
        poly = [
            (sx - clip_r, sz - clip_r),
            (sx + clip_r, sz - clip_r),
            (sx + clip_r, sz + clip_r),
            (sx - clip_r, sz + clip_r),
        ]
        for j, (ox, oz) in enumerate(seed_pts):
            if i == j:
                continue
            dx, dz = ox - sx, oz - sz
            d2 = dx * dx + dz * dz
            if d2 > (clip_r * 2.1) ** 2 or d2 < 1e-6:
                continue
            mx, mz = (sx + ox) * 0.5, (sz + oz) * 0.5
            poly = _clip_poly_halfplane(poly, mx, mz, dx, dz)
            if len(poly) < 3:
                break
        poly = _dedupe_poly(_shrink_poly(poly, gap), min_edge=0.06)
        if len(poly) >= 4:
            area = sum(poly[k][0] * poly[(k + 1) % len(poly)][1] - poly[(k + 1) % len(poly)][0] * poly[k][1]
                       for k in range(len(poly)))
            if area < 0.0:
                poly.reverse()
            while len(poly) > 7:
                lens = [math.hypot(poly[(k + 1) % len(poly)][0] - poly[k][0],
                                   poly[(k + 1) % len(poly)][1] - poly[k][1]) for k in range(len(poly))]
                mi = lens.index(min(lens))
                ni = (mi + 1) % len(poly)
                poly[mi] = ((poly[mi][0] + poly[ni][0]) * 0.5, (poly[mi][1] + poly[ni][1]) * 0.5)
                poly.pop(ni)
            if len(poly) >= 4:
                cells.append(((sx, sz), poly))
    return cells


def _jittered_grid_points(nx, nz, spacing, jitter, rng, pred=None):
    pts = []
    dx = spacing
    dz = spacing * 0.8660254
    for iz in range(nz):
        row_off = (iz % 2) * dx * 0.5
        for ix in range(nx):
            x = (ix - (nx - 1) * 0.5) * dx + row_off - 0.25 * dx
            z = (iz - (nz - 1) * 0.5) * dz
            x += rng.uniform(-jitter, jitter)
            z += rng.uniform(-jitter, jitter)
            if pred is None or pred(x, z):
                pts.append((x, z))
    return pts


class ColumnSoup:
    def __init__(self):
        self.verts = []
        self.colors = []
        self.faces = []
        self.smooth = []

    def add_vert(self, p, col):
        self.verts.append((float(p[0]), float(p[1]), float(p[2])))
        self.colors.append((max(0.0, min(0.99, col[0])), max(0.0, min(0.99, col[1])), max(0.0, min(0.99, col[2]))))
        return len(self.verts) - 1

    def face(self, idx, smooth=False):
        self.faces.append(tuple(idx))
        self.smooth.append(smooth)

    def outward(self, idx, inside, smooth=False):
        a, b, c = (Vector(self.verts[k]) for k in idx[:3])
        n = (b - a).cross(c - a)
        cen = sum((Vector(self.verts[k]) for k in idx), Vector()) / len(idx)
        self.face(idx if n.dot(cen - Vector(inside)) >= 0.0 else tuple(reversed(idx)), smooth)

    def tris(self):
        out = []
        for f, sm in zip(self.faces, self.smooth):
            for k in range(1, len(f) - 1):
                out.append(((f[0], f[k], f[k + 1]), sm))
        return out


def _add_column(cs, poly, y_bot, y_top, rng, hanging=False, bow_z=0.0):
    """One 5..7 sided basalt column. Long vertical edges dominate: at most 1 in 5 has a single real break (2..4 cm)."""
    cx, cz = _poly_centroid(poly)
    n = len(poly)
    height = y_top - y_bot
    if height < 0.45:
        return

    # Slight crevice darkening per shaft so adjacent faces separate cleanly without any drawn horizontal grid.
    shaft_ao = rng.uniform(0.04, 0.20)
    shaft_wet = rng.uniform(0.05, 0.16) if not hanging else 0.04
    shaft_dust = 0.02 if hanging else 0.05
    tilt_x = rng.uniform(-0.08, 0.08)
    tilt_z = rng.uniform(-0.08, 0.08)

    has_break = (height > 3.2) and (rng.random() < 0.18)
    stations = [(y_bot, 1.0, 0.0, bow_z, shaft_dust, shaft_wet, shaft_ao, False)]
    if has_break:
        by = y_bot + height * rng.uniform(0.32, 0.68)
        ox = rng.uniform(0.020, 0.038) * rng.choice((-1.0, 1.0))
        oz = rng.uniform(0.020, 0.038) * rng.choice((-1.0, 1.0))
        # Single real geometric break: sharp 2..4 cm offset with slight neutral crevice AO right in the crack.
        stations.append((by - 0.02, 0.99, 0.0, bow_z, shaft_dust, shaft_wet * 0.4, shaft_ao, False))
        stations.append((by, 0.96, ox * 0.5, bow_z + oz * 0.5, shaft_dust, 0.02, min(0.65, shaft_ao + 0.38), False))
        stations.append((by + 0.02, 0.99, ox, bow_z + oz, shaft_dust, 0.02, shaft_ao, False))
        ox_end, oz_end = ox, oz
    else:
        ox_end, oz_end = 0.0, 0.0

    if hanging:
        stations.append((y_top, 1.05, ox_end, bow_z + oz_end, 0.0, 0.04, 0.25, False))
        stations_bot = [
            (y_bot, 0.92, 0.0, bow_z, 0.0, 0.04, 0.22, True),
            (y_bot + 0.10, 1.0, 0.0, bow_z, 0.0, 0.04, shaft_ao, True),
        ]
        stations = stations_bot + [s for s in stations[1:]]
    else:
        stations.append((y_top - 0.10, 1.0, ox_end, bow_z + oz_end, shaft_dust, 0.0, shaft_ao, True))
        stations.append((y_top, 0.94, ox_end, bow_z + oz_end, 0.55, 0.0, shaft_ao * 0.5, True))

    rings = []
    for sy, sc, dx, dz, r, g, b, is_tilt in stations:
        ring = []
        for px, pz in poly:
            lx, lz = px - cx, pz - cz
            wx = cx + lx * sc + dx
            wz = cz + lz * sc + dz
            wy = sy + ((lx * tilt_x + lz * tilt_z) if is_tilt else 0.0)
            ring.append(cs.add_vert((wx, wy, wz), (r, g, b)))
        rings.append((ring, sy))

    mid_y = (y_bot + y_top) * 0.5
    for ri in range(len(rings) - 1):
        r0, y0 = rings[ri]
        r1, y1 = rings[ri + 1]
        cen = Vector((cx + ox_end * 0.5, (y0 + y1) * 0.5, cz + bow_z + oz_end * 0.5))
        for k in range(n):
            k1 = (k + 1) % n
            cs.outward((r0[k], r0[k1], r1[k1], r1[k]), cen, smooth=False)

    cap_cen = Vector((cx, mid_y, cz + bow_z))
    for k in range(1, n - 1):
        cs.outward((rings[0][0][0], rings[0][0][k + 1], rings[0][0][k]), cap_cen, smooth=False)
        cs.outward((rings[-1][0][0], rings[-1][0][k], rings[-1][0][k + 1]), cap_cen, smooth=False)


def _add_soil_cap(cs, length, depth, h_fn, bow_fn, cap_thick_lo=0.55, cap_thick_hi=1.35, seed=0):
    """Sculpted 0.5..1.5 m earthy soil and clinker overburden cap resting across the top of a column ridge."""
    rng = random.Random(seed + 771)
    nx = max(10, int(round(length / 2.6)))
    nz = 5
    xs = [-length * 0.46 + (length * 0.92) * i / nx for i in range(nx + 1)]
    zs = [-depth * 0.52 + (depth * 0.96) * j / nz for j in range(nz + 1)]
    top_grid = []
    bot_grid = []
    for i, x in enumerate(xs):
        t_row = []
        b_row = []
        edge_x = 1.0 - max(0.0, (abs(x) / max(1.0, length * 0.46) - 0.72) / 0.28)
        edge_x = max(0.0, min(1.0, edge_x))
        base_h = h_fn(x)
        bow = bow_fn(x)
        if base_h < 2.2:
            edge_x *= max(0.0, (base_h - 0.8) / 1.4)
        for j, z in enumerate(zs):
            zf = j / nz  # 0 back (-Z) .. 1 front (+Z)
            dome = math.sin(zf * math.pi) ** 0.35
            thick = (cap_thick_lo + (cap_thick_hi - cap_thick_lo) * dome) * edge_x
            # Slopes gently thicker toward the back (-Z) with an uneven cliff-top mantle (no balloon dome).
            thick *= (1.10 - 0.22 * zf)
            jit = rng.uniform(-0.18, 0.20) * edge_x
            y_b = base_h - 0.38
            y_t = base_h + thick + jit
            if edge_x <= 0.05:
                y_t = y_b + 0.05
            w_z = z + bow
            t_row.append(cs.add_vert((x, y_t, w_z), (0.92, 0.04, 0.10)))
            b_row.append(cs.add_vert((x, y_b, w_z), (0.55, 0.06, 0.35)))
        top_grid.append(t_row)
        bot_grid.append(b_row)

    cen_y = -20.0
    for i in range(nx):
        for j in range(nz):
            c_top = Vector((xs[i], cen_y, zs[j] + bow_fn(xs[i])))
            c_bot = Vector((xs[i], 200.0, zs[j] + bow_fn(xs[i])))
            cs.outward((top_grid[i][j], top_grid[i + 1][j], top_grid[i + 1][j + 1], top_grid[i][j + 1]), c_top, smooth=True)
            cs.outward((bot_grid[i][j], bot_grid[i][j + 1], bot_grid[i + 1][j + 1], bot_grid[i + 1][j]), c_bot, smooth=False)
    # Close perimeter skirt cleanly.
    mid = Vector((0.0, 2.0, 0.0))
    for i in range(nx):
        cs.outward((bot_grid[i][0], bot_grid[i + 1][0], top_grid[i + 1][0], top_grid[i][0]), mid, smooth=False)
        cs.outward((bot_grid[i + 1][nz], bot_grid[i][nz], top_grid[i][nz], top_grid[i + 1][nz]), mid, smooth=False)
    for j in range(nz):
        cs.outward((bot_grid[0][j + 1], bot_grid[0][j], top_grid[0][j], top_grid[0][j + 1]), mid, smooth=False)
        cs.outward((bot_grid[nx][j], bot_grid[nx][j + 1], top_grid[nx][j + 1], top_grid[nx][j]), mid, smooth=False)


def _add_fallen_prism(cs, center, poly, length, rot_euler, rng):
    cx, cz = _poly_centroid(poly)
    n = len(poly)
    rot = Euler(rot_euler, "YXZ").to_matrix()
    cen = Vector(center)
    tilt0 = (rng.uniform(-0.10, 0.10), rng.uniform(-0.10, 0.10))
    tilt1 = (rng.uniform(-0.10, 0.10), rng.uniform(-0.10, 0.10))

    def mk_ring(y_off, sc, tilt, dust_mul):
        out = []
        for px, pz in poly:
            lx, lz = (px - cx) * sc, (pz - cz) * sc
            wp = cen + rot @ Vector((lx, y_off + lx * tilt[0] + lz * tilt[1], lz))
            up_n = max(0.0, (rot @ Vector((lx, 0.0, lz))).normalized().y)
            r = (0.14 + 0.56 * up_n) * dust_mul
            out.append(cs.add_vert(wp, (r, 0.05, 0.14)))
        return out

    hl = length * 0.5
    r0 = mk_ring(-hl, 0.92, tilt0, 0.85)
    r1 = mk_ring(-hl + 0.08, 1.0, tilt0, 1.0)
    r2 = mk_ring(hl - 0.08, 1.0, tilt1, 1.0)
    r3 = mk_ring(hl, 0.92, tilt1, 0.85)
    for ra, rb in ((r0, r1), (r1, r2), (r2, r3)):
        for k in range(n):
            k1 = (k + 1) % n
            cs.outward((ra[k], ra[k1], rb[k1], rb[k]), cen, smooth=False)
    for k in range(1, n - 1):
        cs.outward((r0[0], r0[k + 1], r0[k]), cen, smooth=False)
        cs.outward((r3[0], r3[k], r3[k + 1]), cen, smooth=False)


def _export_column_glb(name, cs, out_dir, mat_name="world_rock"):
    tris = cs.tris()
    common.reset()
    root = common.empty(name + "_root")
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(v[0], -v[2], v[1]) for v in cs.verts], [], [t for t, _ in tris])
    mesh.update()
    col_attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
    for poly, (tri, sm) in zip(mesh.polygons, tris):
        poly.use_smooth = sm
        for li, vi in zip(poly.loop_indices, tri):
            c = cs.colors[vi]
            col_attr.data[li].color = (c[0], c[1], c[2], 1.0)
    mesh.color_attributes.active_color = col_attr
    mat = bpy.data.materials.get(mat_name) or bpy.data.materials.new(mat_name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Roughness"].default_value = 0.86
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = root
    path = Path(out_dir) / (name + ".glb")
    common.export(root, str(path))

    data = path.read_bytes()
    doc = json.loads(data[20:20 + struct.unpack_from("<I", data, 12)[0]])
    acc = doc["accessors"][doc["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]
    n_tris = doc["accessors"][doc["meshes"][0]["primitives"][0]["indices"]]["count"] // 3
    lo, hi = acc["min"], acc["max"]
    row = {
        "file": path.name,
        "triangles": n_tris,
        "vertices": acc["count"],
        "draws": 1,
        "material": mat_name,
        "min": [round(v, 2) for v in lo],
        "max": [round(v, 2) for v in hi],
        "size": [round(hi[k] - lo[k], 2) for k in range(3)],
        "sha256": hashlib.sha256(data).hexdigest()[:12],
    }
    print("BASALT_COLUMNS_EXPORT", json.dumps(row, sort_keys=True))
    return row


def build_ridge(seed, length, depth, h_peak, spacing=1.54, bow_amp=2.4, sink_both=True):
    """Long curved columnar basalt ridge >= 3x longer than high, tight tops (0.2..0.6 m delta),
    3+ rows deep, soil/clinker cap across crown, and ends sinking down cleanly into the ground.
    """
    rng = random.Random(seed)
    nx = max(14, int(round(length / spacing)))
    nz = max(4, int(round(depth / (spacing * 0.86))))
    pts = _jittered_grid_points(nx, nz, spacing, spacing * 0.22, rng)
    cells = voronoi_columns(pts, gap=0.005, clip_r=spacing * 1.15)
    cs = ColumnSoup()

    def bow_fn(x):
        xn = x / max(1.0, length * 0.5)
        return -bow_amp * (xn * xn)

    def h_fn(x):
        xn = x / max(1.0, length * 0.5)
        if sink_both:
            # Smooth plateau across middle 68%, sinking softly into ground at both ends.
            edge = max(0.0, (abs(xn) - 0.66) / 0.34)
            return h_peak * (1.0 - edge * edge * 0.86)
        # Broken-end variant: flat across left 70%, steps down over final 3-4 columns on +X end.
        if xn < 0.42:
            return h_peak * (0.94 + 0.06 * (1.0 - abs(xn + 0.2)))
        t = max(0.0, min(1.0, (xn - 0.42) / 0.58))
        return h_peak * (1.0 - t ** 1.35 * 0.88)

    for (sx, sz), poly in cells:
        if abs(sx) > length * 0.52 or abs(sz) > depth * 0.55:
            continue
        base_h = h_fn(sx)
        # Tight neighbour top variation: +/- 0.24 m (0.2..0.6 m steps across the whole main ridge).
        if sink_both and abs(sx) > length * 0.40:
            jitter = rng.uniform(-0.32, 0.20)
        elif not sink_both and sx > length * 0.26:
            jitter = rng.uniform(-0.45, 0.25)
        else:
            jitter = rng.uniform(-0.24, 0.24)
        h = max(0.75, base_h + jitter)
        _add_column(cs, poly, -2.0, h, rng, hanging=False, bow_z=bow_fn(sx))

    _add_soil_cap(cs, length, depth, h_fn, bow_fn, cap_thick_lo=0.45, cap_thick_hi=0.88, seed=seed)
    return cs


def build_corner(seed, span=20.0, depth=5.8, h_peak=8.8, spacing=1.56):
    """Curved corner buttress >= 3:1 arc-length to height, tight tops with soil cap."""
    return build_ridge(seed, span * 1.45, depth, h_peak, spacing=spacing, bow_amp=5.2, sink_both=True)


def build_fallen(seed, count=8, spread=3.8):
    rng = random.Random(seed)
    cs = ColumnSoup()
    for i in range(count):
        sides = rng.randint(5, 7)
        rad = rng.uniform(0.45, 0.72)
        poly = [(math.cos(a) * rad * rng.uniform(0.86, 1.14), math.sin(a) * rad * rng.uniform(0.86, 1.14))
                for a in (k * math.tau / sides for k in range(sides))]
        ln = rng.uniform(1.0, 2.1)
        ang = rng.uniform(0.0, math.tau)
        dist = rng.uniform(0.10, spread * 0.42)
        cx, cz = math.cos(ang) * dist, math.sin(ang) * dist
        cy = rad * rng.uniform(0.08, 0.22)
        pitch = math.radians(rng.uniform(76.0, 104.0))
        yaw = rng.uniform(0.0, math.tau)
        roll = math.radians(rng.uniform(-16.0, 16.0))
        _add_fallen_prism(cs, (cx, cy, cz), poly, ln, (pitch, yaw, roll), rng)
    return cs


def build_hang_cluster(seed, radius=5.6, drop_max=8.5, spacing=1.42):
    rng = random.Random(seed)
    n = int(round(radius * 2.1 / spacing)) + 1

    def in_blob(x, z):
        ex = x / max(0.5, radius)
        ez = z / max(0.5, radius * 0.86)
        return ex * ex + ez * ez <= 1.05

    pts = _jittered_grid_points(n, n, spacing, spacing * 0.22, rng, pred=in_blob)
    cells = voronoi_columns(pts, gap=0.026, clip_r=spacing * 1.15)
    cs = ColumnSoup()
    for (sx, sz), poly in cells:
        d = math.hypot(sx / max(0.5, radius), sz / max(0.5, radius * 0.86))
        if d > 1.05:
            continue
        drop = drop_max * max(0.16, max(0.0, 1.0 - d * d) ** 1.15) * rng.uniform(0.84, 1.08)
        _add_column(cs, poly, -drop, 2.6, rng, hanging=True)
    return cs


RECIPES = {
    "sk_columns_wall_a": (lambda: build_ridge(101, 30.0, 5.8, 8.4, 1.54, bow_amp=2.0, sink_both=True), "world_rock"),
    "sk_columns_wall_b": (lambda: build_ridge(202, 36.0, 6.2, 9.6, 1.58, bow_amp=2.8, sink_both=True), "world_rock"),
    "sk_columns_wall_c": (lambda: build_ridge(303, 28.0, 5.6, 7.8, 1.50, bow_amp=1.8, sink_both=True), "world_rock"),
    "sk_columns_corner_a": (lambda: build_corner(404, 21.0, 5.8, 8.8, 1.56), "world_rock"),
    "sk_columns_end_a": (lambda: build_ridge(505, 22.0, 5.6, 8.2, 1.52, bow_amp=1.5, sink_both=False), "world_rock"),
    "sk_columns_end_b": (lambda: build_ridge(606, 26.0, 6.0, 8.8, 1.56, bow_amp=2.1, sink_both=False), "world_rock"),
    "sk_columns_fallen_a": (lambda: build_fallen(707, 8, 3.8), "world_rock_loose"),
    "sk_columns_fallen_b": (lambda: build_fallen(808, 10, 4.6), "world_rock_loose"),
    "sk_columns_fallen_c": (lambda: build_fallen(909, 6, 3.2), "world_rock_loose"),
    "sk_columns_hang_a": (lambda: build_hang_cluster(1010, 5.4, 8.0, 1.38), "world_rock"),
    "sk_columns_hang_b": (lambda: build_hang_cluster(1111, 6.8, 10.5, 1.44), "world_rock"),
    "sk_columns_hang_c": (lambda: build_hang_cluster(1212, 4.4, 6.0, 1.30), "world_rock"),
}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(MODELS))
    parser.add_argument("--only", default="")
    args = parser.parse_args(argv)
    ids = [i for i in args.only.split(",") if i] or list(RECIPES)
    Path(args.out).mkdir(parents=True, exist_ok=True)
    for rid in ids:
        builder, mat_name = RECIPES[rid]
        cs = builder()
        _export_column_glb(rid, cs, args.out, mat_name=mat_name)


if __name__ == "__main__":
    main()
