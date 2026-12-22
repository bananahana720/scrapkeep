"""Packed columnar basalt walls, corners, stepped ends, fallen prisms and hanging ceiling clusters
for the Sinkhole (stage 4), modelled after Reynisfjara and Giant's Causeway.

Uses Voronoi cells over a jittered triangular lattice to produce tightly packed 5- to 7-sided columns
(0.6 to 1.4 m thick) with thin staggered cross-joints every 0.6 to 2.0 m that never line up between
neighbours, stepped tops, slight face chamfering and a grounded skirt extending below y = 0.

Materials:
  - Standing walls, corners, ends, hanging clusters: slot "world_rock"
  - Fallen prisms: slot "world_rock_loose"
  - Single vertex color attribute COLOR_0 only: r = dust on upward faces, g = wet near foot, b = dark joint/seam varnish.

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
    """Clip 2D convex polygon to half-plane (p - p0) . n <= 0."""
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


def _dedupe_poly(poly, min_edge=0.06):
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
    cx = sum(p[0] for p in poly) / len(poly)
    cz = sum(p[1] for p in poly) / len(poly)
    return cx, cz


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


def voronoi_columns(seed_pts, gap=0.022, clip_r=2.2):
    """Compute clipped 2D Voronoi cells for every seed point, naturally yielding 5..7 sided packed columns."""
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
        poly = _dedupe_poly(_shrink_poly(poly, gap), min_edge=0.05)
        if len(poly) >= 4:
            # Ensure CCW winding in (x, z)
            area = 0.0
            for k in range(len(poly)):
                x0, z0 = poly[k]
                x1, z1 = poly[(k + 1) % len(poly)]
                area += x0 * z1 - x1 * z0
            if area < 0.0:
                poly.reverse()
            # Keep strictly 5..8 sided crisp polygons by collapsing extra tiny corners if needed
            while len(poly) > 7:
                lens = [math.hypot(poly[(k + 1) % len(poly)][0] - poly[k][0],
                                   poly[(k + 1) % len(poly)][1] - poly[k][1]) for k in range(len(poly))]
                mi = lens.index(min(lens))
                ni = (mi + 1) % len(poly)
                mid = ((poly[mi][0] + poly[ni][0]) * 0.5, (poly[mi][1] + poly[ni][1]) * 0.5)
                poly[mi] = mid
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
    """Godot-space mesh accumulator with single COLOR_0 vertex color mask."""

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


def _add_jointed_column(cs, poly, y_bot, y_top, rng, hanging=False, max_joints=5, wet_foot=0.14):
    """Add one 5..7 sided basalt column with thin staggered cross-joints and a fractured bevelled cap."""
    cx, cz = _poly_centroid(poly)
    n = len(poly)
    height = y_top - y_bot
    if height < 0.45:
        return

    # Cross-joints every 0.7..2.0 m (staggered phase per column, capped to stay within triangle budget).
    joint_ys = []
    step_min = max(0.85, height / (max_joints + 1.0))
    y = y_bot + rng.uniform(0.55, 1.85)
    while y < y_top - 0.50 and len(joint_ys) < max_joints:
        if y > y_bot + 0.35:
            joint_ys.append(y)
        y += rng.uniform(step_min, step_min + 1.25)

    # Slight tilted fracture plane on the free end (top for standing, bottom for hanging)
    tilt_x = rng.uniform(-0.18, 0.18)
    tilt_z = rng.uniform(-0.18, 0.18)
    # Build vertical stations: base, each joint (pinched thin groove!), tip.
    # Keep shaft mask values uniform along flat faces so world_rock.gdshader never draws gradient bands;
    # dark blue varnish sits strictly inside the thin cross-joint groove.
    shaft_varnish = rng.uniform(0.06, 0.18)
    shaft_dust = 0.08 if not hanging else 0.03
    shaft_wet = (wet_foot * 0.55) if not hanging else 0.04
    stations = [(y_bot, 1.0, 0.0, 0.0, shaft_dust, shaft_wet, shaft_varnish, False)]
    ox, oz = 0.0, 0.0
    for jy in joint_ys:
        ox2 = ox + rng.uniform(-0.015, 0.015)
        oz2 = oz + rng.uniform(-0.015, 0.015)
        jy_frac = (jy - y_bot) / max(0.1, height)
        wet = (0.0 if hanging else wet_foot * max(0.0, 1.0 - jy_frac * 2.4))
        stations.append((jy - 0.030, 0.996, ox, oz, shaft_dust, wet, shaft_varnish, False))
        stations.append((jy, 0.942, (ox + ox2) * 0.5, (oz + oz2) * 0.5, 0.02, wet, 0.64, False))
        stations.append((jy + 0.030, 0.996, ox2, oz2, shaft_dust, wet, shaft_varnish, False))
        ox, oz = ox2, oz2

    if hanging:
        # Taper root slightly up into ceiling so edges tuck organically into the vault rock.
        stations.append((y_top, 1.04, ox, oz, 0.02, 0.06, 0.48, False))
        stations_bot = [(y_bot, 0.90, 0.0, 0.0, 0.03, 0.05, 0.42, True),
                        (y_bot + 0.08, 1.0, 0.0, 0.0, shaft_dust, 0.04, shaft_varnish, True)]
        stations = stations_bot + [s for s in stations[1:]]
    else:
        stations.append((y_top - 0.09, 1.0, ox, oz, shaft_dust, 0.0, shaft_varnish, True))
        stations.append((y_top, 0.90, ox, oz, 0.72, 0.0, 0.16, True))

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
        cen = Vector((cx + ox * 0.5, (y0 + y1) * 0.5, cz + oz * 0.5))
        for k in range(n):
            k1 = (k + 1) % n
            cs.outward((r0[k], r0[k1], r1[k1], r1[k]), cen, smooth=False)

    # Cap free end (and bury end to close volume cleanly).
    cap_bot_cen = Vector((cx, mid_y, cz))
    for k in range(1, n - 1):
        cs.outward((rings[0][0][0], rings[0][0][k + 1], rings[0][0][k]), cap_bot_cen, smooth=False)
        cs.outward((rings[-1][0][0], rings[-1][0][k], rings[-1][0][k + 1]), cap_bot_cen, smooth=False)


def _add_fallen_prism(cs, center, poly, length, rot_euler, rng):
    """Single broken basalt column prism lying fallen on its side (world_rock_loose)."""
    cx, cz = _poly_centroid(poly)
    n = len(poly)
    rot = Euler(rot_euler, "YXZ").to_matrix()
    cen = Vector(center)
    tilt0 = (rng.uniform(-0.14, 0.14), rng.uniform(-0.14, 0.14))
    tilt1 = (rng.uniform(-0.14, 0.14), rng.uniform(-0.14, 0.14))

    def mk_ring(y_off, sc, tilt, dust_mul):
        out = []
        for px, pz in poly:
            lx, lz = (px - cx) * sc, (pz - cz) * sc
            local = Vector((lx, y_off + lx * tilt[0] + lz * tilt[1], lz))
            wp = cen + rot @ local
            up_n = max(0.0, (rot @ Vector((lx, 0.0, lz))).normalized().y)
            r = (0.14 + 0.52 * up_n) * dust_mul
            out.append(cs.add_vert(wp, (r, 0.05, 0.34 if dust_mul > 0.8 else 0.72)))
        return out

    hl = length * 0.5
    r0 = mk_ring(-hl, 0.90, tilt0, 0.85)
    r1 = mk_ring(-hl + 0.06, 1.0, tilt0, 1.0)
    r2 = mk_ring(hl - 0.06, 1.0, tilt1, 1.0)
    r3 = mk_ring(hl, 0.90, tilt1, 0.85)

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


def build_wall(seed, length, depth, h_min, h_max, spacing=1.08):
    rng = random.Random(seed)
    nx = max(6, int(round(length / spacing)))
    nz = max(3, int(round(depth / (spacing * 0.86))))
    pts = _jittered_grid_points(nx, nz, spacing, spacing * 0.24, rng)
    cells = voronoi_columns(pts, gap=0.022, clip_r=spacing * 1.15)
    cs = ColumnSoup()
    for (sx, sz), poly in cells:
        if abs(sx) > length * 0.52 or abs(sz) > depth * 0.55:
            continue
        # Step heights up from front (+Z) toward back (-Z) and arch softly toward center, like Reynisfjara!
        x_norm = abs(sx) / max(1.0, length * 0.5)
        z_back = max(0.0, min(1.0, (depth * 0.5 - sz) / max(1.0, depth)))  # 0 at front, 1 at back
        arch = 1.0 - 0.48 * (x_norm ** 1.65)
        stair = 0.10 + 0.90 * (z_back ** 1.28)
        # Discretize slightly into natural stepped ledges
        h = (h_min * 0.55 + (h_max - h_min * 0.55) * arch * stair) * rng.uniform(0.72, 1.14)
        h = max(0.85, h)
        max_j = 4 if h > 9.5 else (3 if h > 5.0 else 2)
        _add_jointed_column(cs, poly, -1.6, h, rng, hanging=False, max_joints=max_j)
    return cs


def build_corner(seed, arm_len=11.0, thickness=3.8, h_max=15.5, spacing=1.10):
    rng = random.Random(seed)
    n_arm = int(round(arm_len / spacing)) + 3

    def in_L(x, z):
        return (x >= -thickness * 0.5 and x <= arm_len and abs(z) <= thickness * 0.65) or \
               (z >= -thickness * 0.5 and z <= arm_len and abs(x) <= thickness * 0.65)

    pts = _jittered_grid_points(n_arm * 2, n_arm * 2, spacing, spacing * 0.23, rng, pred=in_L)
    cells = voronoi_columns(pts, gap=0.022, clip_r=spacing * 1.15)
    cs = ColumnSoup()
    for (sx, sz), poly in cells:
        d_corner = math.hypot(max(0.0, sx), max(0.0, sz)) / max(1.0, arm_len)
        outer_back = max(0.0, min(1.0, 1.0 - (sx + sz) / (arm_len * 0.9)))
        h = h_max * (1.0 - 0.52 * (d_corner ** 1.3)) * (0.62 + 0.38 * outer_back) * rng.uniform(0.80, 1.10)
        h = max(1.6, h)
        _add_jointed_column(cs, poly, -1.6, h, rng, hanging=False, max_joints=3 if h > 8.0 else 2)
    return cs


def build_end_stair(seed, length=11.5, depth=3.6, h_max=12.5, spacing=1.08):
    rng = random.Random(seed)
    nx = max(6, int(round(length / spacing)))
    nz = max(3, int(round(depth / (spacing * 0.86))))
    pts = _jittered_grid_points(nx, nz, spacing, spacing * 0.24, rng)
    cells = voronoi_columns(pts, gap=0.022, clip_r=spacing * 1.15)
    cs = ColumnSoup()
    for (sx, sz), poly in cells:
        if abs(sx) > length * 0.52 or abs(sz) > depth * 0.55:
            continue
        t = max(0.0, min(1.0, (sx + length * 0.5) / max(1.0, length)))  # 0 tall left -> 1 low right stair
        z_back = max(0.0, min(1.0, (depth * 0.5 - sz) / max(1.0, depth)))
        h = h_max * ((1.0 - t) ** 1.35) * (0.55 + 0.45 * z_back) * rng.uniform(0.76, 1.15)
        h = max(0.65, h)
        _add_jointed_column(cs, poly, -1.6, h, rng, hanging=False, max_joints=2 if h > 5.0 else 1)
    return cs


def build_fallen(seed, count=7, spread=3.2):
    rng = random.Random(seed)
    cs = ColumnSoup()
    for i in range(count):
        sides = rng.randint(5, 7)
        rad = rng.uniform(0.32, 0.58)
        poly = [(math.cos(a) * rad * rng.uniform(0.85, 1.15), math.sin(a) * rad * rng.uniform(0.85, 1.15))
                for a in (k * math.tau / sides for k in range(sides))]
        ln = rng.uniform(0.85, 2.45)
        ang = rng.uniform(0.0, math.tau)
        dist = rng.uniform(0.1, spread * 0.55)
        cx, cz = math.cos(ang) * dist, math.sin(ang) * dist
        cy = rad * rng.uniform(0.18, 0.34)
        # Lying on its side (pitch ~90 deg +/- slope)
        pitch = math.radians(rng.uniform(72.0, 108.0))
        yaw = rng.uniform(0.0, math.tau)
        roll = math.radians(rng.uniform(-22.0, 22.0))
        _add_fallen_prism(cs, (cx, cy, cz), poly, ln, (pitch, yaw, roll), rng)
    return cs


def build_hang_cluster(seed, radius=5.2, drop_max=9.5, spacing=1.05):
    rng = random.Random(seed)
    n = int(round(radius * 2.1 / spacing)) + 1

    def in_blob(x, z):
        ex = x / max(0.5, radius)
        ez = z / max(0.5, radius * rng.uniform(0.75, 1.0)) if False else z / max(0.5, radius * 0.86)
        return ex * ex + ez * ez <= 1.05

    pts = _jittered_grid_points(n, n, spacing, spacing * 0.24, rng, pred=in_blob)
    cells = voronoi_columns(pts, gap=0.022, clip_r=spacing * 1.15)
    cs = ColumnSoup()
    for (sx, sz), poly in cells:
        d = math.hypot(sx / max(0.5, radius), sz / max(0.5, radius * 0.86))
        if d > 1.05:
            continue
        drop = drop_max * max(0.18, max(0.0, 1.0 - d * d) ** 0.72) * rng.uniform(0.68, 1.18)
        _add_jointed_column(cs, poly, -drop, 2.2, rng, hanging=True, max_joints=2 if drop > 5.0 else 1)
    return cs


RECIPES = {
    "sk_columns_wall_a": (lambda: build_wall(101, 14.0, 3.6, 4.5, 11.8, 1.18), "world_rock"),
    "sk_columns_wall_b": (lambda: build_wall(202, 18.0, 4.0, 5.2, 15.2, 1.24), "world_rock"),
    "sk_columns_wall_c": (lambda: build_wall(303, 12.5, 3.8, 4.0, 10.6, 1.12), "world_rock"),
    "sk_columns_corner_a": (lambda: build_corner(404, 9.6, 3.6, 14.2, 1.24), "world_rock"),
    "sk_columns_end_a": (lambda: build_end_stair(505, 11.0, 3.6, 11.5, 1.12), "world_rock"),
    "sk_columns_end_b": (lambda: build_end_stair(606, 13.0, 3.8, 13.0, 1.18), "world_rock"),
    "sk_columns_fallen_a": (lambda: build_fallen(707, 8, 3.4), "world_rock_loose"),
    "sk_columns_fallen_b": (lambda: build_fallen(808, 11, 4.4), "world_rock_loose"),
    "sk_columns_fallen_c": (lambda: build_fallen(909, 6, 2.8), "world_rock_loose"),
    "sk_columns_hang_a": (lambda: build_hang_cluster(1010, 4.8, 8.5, 1.16), "world_rock"),
    "sk_columns_hang_b": (lambda: build_hang_cluster(1111, 6.2, 11.5, 1.24), "world_rock"),
    "sk_columns_hang_c": (lambda: build_hang_cluster(1212, 3.8, 6.2, 1.08), "world_rock"),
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
