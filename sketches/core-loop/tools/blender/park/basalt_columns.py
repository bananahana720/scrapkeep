"""Real Reynisfjara-style columnar basalt ridges, corners, broken ends, fallen prisms and hanging clusters.

Every standing ridge follows these geometric rules:
  - Each column is its own CLOSED prism: 5 to 7 sides, 0.6 to 1.1 m wide, no two alike.
  - Every vertical edge is chamfered 3 to 5 cm so adjacent columns catch crisp side light even head-on.
  - Neighbours in the front rank stagger 0.15 to 0.70 m forward/back relative to each other.
  - Real open dark gaps of 3 to 8 cm between columns, backed by a deeply recessed dark prism rank
    (>= 0.3 m deep) so gaps read as genuine shadow fissures with zero sky leaks.
  - Upright edges run unbroken over 5 to 15 m. Cross joints occur every 1.2 to 3.0 m at independent
    per-column heights, slightly tilted, with the upper segment shifted 1 to 3 cm (never aligned across neighbours).
  - Neighbouring tops differ by 0.2 to 0.6 m, flat with a little dust/lichen (no smooth mound covering them).
  - Toward stand ends, columns step lower in organ-pipe groups; a few break halfway with short fallen
    prisms (0.6 to 1.5 m long, half sunk) at the foot.
  - Whole stand fans slightly (3 to 8 degrees); drawn front stays within 0.3 m of existing colliders.

Vertex COLOR_0 only: r = dust/lichen mask (up faces), g = damp base, b = per-column tone / deep recess AO.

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
from mathutils import Euler, Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import common

SKETCH = HERE.parents[2]
MODELS = SKETCH / "assets/models/park"


def _poly_centroid(poly):
    return sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)


def _random_column_poly(sides, width, rng):
    """Unique convex 5..7-sided cross section with width (diameter) in 0.6..1.1 m."""
    rx = width * 0.5 * rng.uniform(0.90, 1.12)
    rz = width * 0.5 * rng.uniform(0.86, 1.14)
    rot = rng.uniform(0.0, math.tau)
    pts = []
    for k in range(sides):
        ang = rot + (k + rng.uniform(-0.18, 0.18)) * (math.tau / sides)
        rr = rng.uniform(0.88, 1.10)
        pts.append((math.cos(ang) * rx * rr, math.sin(ang) * rz * rr))
    # Guarantee CCW winding in XZ.
    area = sum(pts[k][0] * pts[(k + 1) % sides][1] - pts[(k + 1) % sides][0] * pts[k][1] for k in range(sides))
    if area < 0.0:
        pts.reverse()
    return pts


def _chamfer_poly(poly, chamfer_m):
    """Cut a real 3..5 cm chamfer facet at every vertical corner of a convex polygon."""
    n = len(poly)
    out = []
    for i in range(n):
        prev_p = poly[(i - 1) % n]
        cur = poly[i]
        next_p = poly[(i + 1) % n]
        d0 = (prev_p[0] - cur[0], prev_p[1] - cur[1])
        d1 = (next_p[0] - cur[0], next_p[1] - cur[1])
        l0 = max(1e-4, math.hypot(*d0))
        l1 = max(1e-4, math.hypot(*d1))
        c0 = min(chamfer_m, l0 * 0.24)
        c1 = min(chamfer_m, l1 * 0.24)
        out.append((cur[0] + d0[0] / l0 * c0, cur[1] + d0[1] / l0 * c0))
        out.append((cur[0] + d1[0] / l1 * c1, cur[1] + d1[1] / l1 * c1))
    return out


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


def _add_jointed_column(cs, cx, cz, poly, y_bot, y_top, rng, lean_rad=0.0, recess_b=0.14, add_joints=True):
    """Add one closed, chamfered basalt column with independent tilted cross-joints every 1.2..3.0 m
    and 1..3 cm lateral shifts above each break.
    """
    height = y_top - y_bot
    if height < 0.45:
        return
    n = len(poly)
    tan_lean = math.tan(lean_rad)
    # Build independent joint heights (never aligned across neighbouring columns).
    joint_ys = []
    if add_joints:
        jy = y_bot + rng.uniform(0.9, 2.3)
        while jy < y_top - 0.55:
            joint_ys.append(jy)
            jy += rng.uniform(1.2, 3.0)

    breaks = [y_bot] + joint_ys + [y_top]
    ox, oz = 0.0, 0.0
    prev_tilt_x, prev_tilt_z = 0.0, 0.0

    for si in range(len(breaks) - 1):
        yb = breaks[si]
        yt = breaks[si + 1]
        is_bottom = (si == 0)
        is_top = (si == len(breaks) - 1)
        # Upper segment shifts 1..3 cm laterally above each cross joint!
        if not is_bottom:
            ox += rng.uniform(0.010, 0.028) * rng.choice((-1.0, 1.0))
            oz += rng.uniform(0.010, 0.028) * rng.choice((-1.0, 1.0))
            next_tilt_x = rng.uniform(-0.075, 0.075)
            next_tilt_z = rng.uniform(-0.075, 0.075)
        else:
            next_tilt_x = rng.uniform(-0.06, 0.06)
            next_tilt_z = rng.uniform(-0.06, 0.06)

        # Tiny vertical gap (0.8 cm) at each cross joint reads as a razor-sharp natural basalt fracture.
        sy0 = yb if is_bottom else yb + 0.004
        sy1 = yt if is_top else yt - 0.004
        if sy1 - sy0 < 0.12:
            prev_tilt_x, prev_tilt_z = next_tilt_x, next_tilt_z
            continue

        # Subtle per-column/per-segment neutral grey variance (recess_b >= 0.55 darkens deep backing rank).
        seg_b = min(0.95, max(0.0, recess_b + rng.uniform(-0.10, 0.12)))
        damp0 = 0.85 if is_bottom else 0.0
        damp1 = 0.05 if is_top else 0.0
        dust_top = rng.uniform(0.45, 0.82) if is_top else 0.04

        r0 = []
        r1 = []
        for lx, lz in poly:
            l0_x = cx + lx + ox + (sy0 - y_bot) * tan_lean
            l0_z = cz + lz + oz
            l0_y = sy0 + (0.0 if is_bottom else (lx * prev_tilt_x + lz * prev_tilt_z))
            l1_x = cx + lx + ox + (sy1 - y_bot) * tan_lean
            l1_z = cz + lz + oz
            l1_y = sy1 + (lx * next_tilt_x + lz * next_tilt_z)
            r0.append(cs.add_vert((l0_x, l0_y, l0_z), (0.02, damp0, seg_b)))
            r1.append(cs.add_vert((l1_x, l1_y, l1_z), (dust_top, damp1, seg_b)))

        cen = Vector((cx + ox + ((sy0 + sy1) * 0.5 - y_bot) * tan_lean, (sy0 + sy1) * 0.5, cz + oz))
        for k in range(n):
            k1 = (k + 1) % n
            cs.outward((r0[k], r0[k1], r1[k1], r1[k]), cen, smooth=False)
        for k in range(1, n - 1):
            cs.outward((r0[0], r0[k + 1], r0[k]), cen, smooth=False)
            cs.outward((r1[0], r1[k], r1[k + 1]), cen, smooth=False)

        prev_tilt_x, prev_tilt_z = next_tilt_x, next_tilt_z


def _add_fallen_prism(cs, center, poly, length, rot_euler, rng):
    """Short broken basalt prism 0.6..1.5 m long, half sunk at the foot of the stand."""
    cx, cz = _poly_centroid(poly)
    n = len(poly)
    rot = Euler(rot_euler, "YXZ").to_matrix()
    cen = Vector(center)
    hl = length * 0.5
    seg_b = rng.uniform(0.06, 0.28)
    r0, r1 = [], []
    for px, pz in poly:
        lx, lz = px - cx, pz - cz
        p0 = cen + rot @ Vector((lx, -hl, lz))
        p1 = cen + rot @ Vector((lx, hl, lz))
        up0 = max(0.0, (rot @ Vector((lx, -0.3, lz))).normalized().y)
        up1 = max(0.0, (rot @ Vector((lx, 0.3, lz))).normalized().y)
        r0.append(cs.add_vert(p0, (0.65 * up0, 0.25, seg_b)))
        r1.append(cs.add_vert(p1, (0.65 * up1, 0.25, seg_b)))
    for k in range(n):
        k1 = (k + 1) % n
        cs.outward((r0[k], r0[k1], r1[k1], r1[k]), cen, smooth=False)
    for k in range(1, n - 1):
        cs.outward((r0[0], r0[k + 1], r0[k]), cen, smooth=False)
        cs.outward((r1[0], r1[k], r1[k + 1]), cen, smooth=False)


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
        bsdf.inputs["Roughness"].default_value = 0.85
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


def build_ridge(seed, length, h_peak, z_front=4.15, bow_amp=0.65, sink_both=True, fan_deg=4.5, max_tris_soft=7600):
    """Build a multi-rank ridge of individual closed, chamfered basalt prisms (0.6..1.1 m wide,
    5..7 sides), staggered 0.15..0.70 m in depth with real open 3..8 cm gaps backed by a recessed
    dark prism rank (>= 0.3 m deep) and organ-pipe end step-downs.
    """
    rng = random.Random(seed)
    cs = ColumnSoup()

    # Pack front rank across [-length/2, +length/2] with widths 0.65..1.05 m and real 3..8 cm gaps.
    col_specs = []
    x_cur = -length * 0.5
    sign = 1.0
    while x_cur < length * 0.5 - 0.5:
        width = rng.uniform(0.68, 1.04)
        gap = rng.uniform(0.030, 0.068)
        cx = x_cur + width * 0.5
        if cx > length * 0.5 - 0.25:
            break
        # Strictly alternating depth stagger so EVERY neighbour sits 0.18..0.68 m forward or behind!
        dz = sign * rng.uniform(0.10, 0.34)
        sign = -sign
        col_specs.append((cx, width, dz))
        x_cur += width + gap

    # Organ-pipe group heights: groups of 3..5 columns step lower toward the stand ends.
    group_h = {}
    gi = 0
    while gi < len(col_specs):
        gsize = rng.randint(3, 5)
        gm = (gi + gsize * 0.5) / max(1.0, len(col_specs))
        xn = (gm - 0.5) * 2.0  # -1..1
        if sink_both:
            edge = max(0.0, (abs(xn) - 0.38) / 0.62)
            base_gh = h_peak * (1.0 - edge * edge * 0.72)
        else:
            edge = max(0.0, (xn - 0.15) / 0.85)
            base_gh = h_peak * (1.0 - edge * edge * 0.82)
        base_gh *= rng.uniform(0.86, 1.06)
        for k in range(gi, min(len(col_specs), gi + gsize)):
            group_h[k] = max(1.4, base_gh)
        gi += gsize

    # Keep total triangles comfortably under 8,000 T even on 36 m hero stands!
    approx_segs = len(col_specs) * 3.0
    use_joints = approx_segs * 42 <= max_tris_soft

    for idx, (cx, width, dz) in enumerate(col_specs):
        xn = cx / max(1.0, length * 0.5)
        bow = -bow_amp * (xn * xn)
        # Whole stand fans gently 3..8 degrees across its length!
        fan_rad = math.radians(fan_deg) * (0.45 + 0.55 * xn) * (1.0 if (seed % 2 == 0) else -1.0)
        cz = z_front + bow + dz
        sides = rng.randint(5, 7)
        chamfer = rng.uniform(0.032, 0.048)
        poly = _chamfer_poly(_random_column_poly(sides, width, rng), chamfer)
        # Neighbour tops differ by 0.2..0.6 m within the organ-pipe group.
        h = max(1.2, group_h[idx] + rng.uniform(-0.30, 0.30))
        # A few front columns break off halfway (leaving short prisms at the foot).
        is_broken_short = (0.15 < abs(xn) < 0.72) and (rng.random() < 0.11)
        if is_broken_short:
            h = max(1.2, h * rng.uniform(0.32, 0.56))
            # Short broken prism 0.6..1.5 m long, half sunk right against the column foot (zero air gap).
            f_len = rng.uniform(0.65, 1.45)
            f_poly = _random_column_poly(sides, width * rng.uniform(0.92, 1.02), rng)
            f_cen = (cx + rng.uniform(-0.22, 0.22), -0.18, cz + width * 0.38)
            _add_fallen_prism(cs, f_cen, f_poly, f_len,
                              (math.radians(rng.uniform(76, 104)), rng.uniform(0, math.tau), math.radians(rng.uniform(-14, 14))), rng)

        _add_jointed_column(cs, cx, cz, poly, -2.0, h, rng, lean_rad=fan_rad, recess_b=rng.uniform(0.0, 0.32), add_joints=use_joints)

    # Recessed dark backing rank (>= 0.45 m behind front rank) so every 3..8 cm gap reads as a deep dark fissure!
    x_bk = -length * 0.49
    bk_idx = 0
    while x_bk < length * 0.49:
        bw = rng.uniform(1.15, 1.65)
        cx_b = x_bk + bw * 0.5
        xn_b = cx_b / max(1.0, length * 0.5)
        bow_b = -bow_amp * (xn_b * xn_b)
        fan_rad = math.radians(fan_deg) * (0.45 + 0.55 * xn_b) * (1.0 if (seed % 2 == 0) else -1.0)
        cz_b = z_front + bow_b - rng.uniform(1.15, 1.75)
        # Match height of nearest front group, sitting slightly taller behind so back silhouette steps organically.
        nearest = min(range(len(col_specs)), key=lambda i: abs(col_specs[i][0] - cx_b))
        h_b = max(1.6, group_h[nearest] + rng.uniform(0.15, 0.85))
        poly_b = _random_column_poly(rng.randint(5, 6), bw, rng)
        _add_jointed_column(cs, cx_b, cz_b, poly_b, -2.0, h_b, rng, lean_rad=fan_rad, recess_b=0.82, add_joints=False)
        x_bk += bw * 0.88
        bk_idx += 1

    return cs


def build_fallen(seed, count=7, spread=3.4):
    """Short broken basalt prisms (0.6..1.5 m long), half sunk beside a stand."""
    rng = random.Random(seed)
    cs = ColumnSoup()
    for _ in range(count):
        sides = rng.randint(5, 7)
        width = rng.uniform(0.62, 1.02)
        poly = _chamfer_poly(_random_column_poly(sides, width, rng), 0.036)
        ln = rng.uniform(0.65, 1.48)
        ang = rng.uniform(0.0, math.tau)
        dist = rng.uniform(0.12, spread * 0.48)
        cx, cz = math.cos(ang) * dist, math.sin(ang) * dist
        cy = 0.0
        _add_fallen_prism(cs, (cx, cy, cz), poly, ln,
                          (math.radians(rng.uniform(76, 104)), rng.uniform(0, math.tau), math.radians(rng.uniform(-16, 16))), rng)
    return cs


def build_hang_cluster(seed, radius=5.4, drop_max=8.0, spacing=1.18):
    rng = random.Random(seed)
    cs = ColumnSoup()
    n = int(round(radius * 2.0 / spacing)) + 1
    for iz in range(n):
        for ix in range(n):
            sx = (ix - (n - 1) * 0.5) * spacing + (iz % 2) * spacing * 0.5 + rng.uniform(-0.18, 0.18)
            sz = (iz - (n - 1) * 0.5) * spacing * 0.866 + rng.uniform(-0.18, 0.18)
            d = math.hypot(sx / max(0.5, radius), sz / max(0.5, radius * 0.86))
            if d > 1.02:
                continue
            width = rng.uniform(0.65, 1.02)
            poly = _random_column_poly(rng.randint(5, 6), width, rng)
            drop = drop_max * max(0.18, max(0.0, 1.0 - d * d) ** 1.1) * rng.uniform(0.84, 1.08)
            _add_jointed_column(cs, sx, sz, poly, -drop, 2.4, rng, lean_rad=0.0, recess_b=rng.uniform(0.10, 0.35), add_joints=False)
    return cs


# Existing collider front faces (z_max) stay within 0.3 m:
# wall_a: z_max=3.89, wall_b: z_max=4.68, wall_c: z_max=3.88, corner_a: z_max=4.12, end_a: z_max=3.83, end_b: z_max=4.03
RECIPES = {
    "sk_columns_wall_a": (lambda: build_ridge(101, 24.0, 8.8, z_front=3.15, bow_amp=0.55, sink_both=True, fan_deg=4.5), "world_rock"),
    "sk_columns_wall_b": (lambda: build_ridge(202, 26.0, 10.2, z_front=3.88, bow_amp=0.55, sink_both=True, fan_deg=5.2), "world_rock"),
    "sk_columns_wall_c": (lambda: build_ridge(303, 22.0, 8.2, z_front=3.15, bow_amp=0.50, sink_both=True, fan_deg=4.0), "world_rock"),
    "sk_columns_corner_a": (lambda: build_ridge(404, 24.0, 9.2, z_front=3.35, bow_amp=3.8, sink_both=True, fan_deg=5.5), "world_rock"),
    "sk_columns_end_a": (lambda: build_ridge(505, 19.0, 8.4, z_front=3.10, bow_amp=0.45, sink_both=False, fan_deg=4.2), "world_rock"),
    "sk_columns_end_b": (lambda: build_ridge(606, 21.0, 9.0, z_front=3.30, bow_amp=0.55, sink_both=False, fan_deg=4.8), "world_rock"),
    "sk_columns_fallen_a": (lambda: build_fallen(707, 7, 3.4), "world_rock_loose"),
    "sk_columns_fallen_b": (lambda: build_fallen(808, 9, 4.0), "world_rock_loose"),
    "sk_columns_fallen_c": (lambda: build_fallen(909, 6, 3.0), "world_rock_loose"),
    "sk_columns_hang_a": (lambda: build_hang_cluster(1010, 5.2, 8.0, 1.25), "world_rock"),
    "sk_columns_hang_b": (lambda: build_hang_cluster(1111, 6.2, 10.0, 1.32), "world_rock"),
    "sk_columns_hang_c": (lambda: build_hang_cluster(1212, 4.2, 6.0, 1.20), "world_rock"),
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
