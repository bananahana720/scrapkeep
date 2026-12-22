"""Basalt cliff-face wall pieces for the Sinkhole (stage 4): packed zero-gap volcanic cliff walls.

Piece (a): sk_basalt_wall_a.glb — 24 m wide straight cliff face, 16..22 m column height + 3..5 m
rubbly bent rock overburden on top (disappearing into cave roof).
  - Prisms 0.9 to 1.6 m across, 5 to 7 sides, PACKED WITH ZERO GAP (shared Voronoi edges).
  - Real 3.5 cm flat-shaded vertical chamfers on front corners so light catches every single prism.
  - Front steps in and out by half a prism (~0.35..0.75 m) between neighbours for bold 60 m shadow relief.
  - Tops break off at staircase heights (16..22 m) beneath the bent rubbly rock crown.
  - Axis leans slowly across the wall (<= 6 deg).
  - Independent tilted cross-joints at different heights per column with 1.5..3 cm drum shift + shadow undercut.
  - Back side open (nobody sees it -> more front-face detail inside budget) + sealed recessed cliff backing so zero peepholes exist.
  - One smooth leaning collision slab aligned to the front cliff plane (ball rides smoothly, never catches).

Run:
  nice -n 10 ~/.local/bin/cpuq --cores 2 --name basalt-wall-a -- \
    /home/andrew/.local/bin/blender --background --threads 2 --python-exit-code 1 \
    --python sketches/core-loop/tools/blender/park/basalt_wall_pieces.py -- --out DIR --only a
"""
import argparse
import json
import math
from pathlib import Path
import random
import struct
import sys

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
for cand in (HERE.parent, Path("sketches/core-loop/tools/blender").resolve()):
    if (cand / "common.py").exists():
        sys.path.insert(0, str(cand))
        break
import common


def _poly_centroid(poly):
    return sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)


def _clip_half(poly, px, pz, nx, nz):
    if not poly:
        return []
    out = []
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        da = (a[0] - px) * nx + (a[1] - pz) * nz
        db = (b[0] - px) * nx + (b[1] - pz) * nz
        if da <= 0.0:
            out.append(a)
        if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
            t = da / (da - db)
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


def _dedupe(poly, min_e=0.06):
    if len(poly) < 3:
        return []
    out = [poly[0]]
    for p in poly[1:]:
        if math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) >= min_e:
            out.append(p)
    while len(out) >= 3 and math.hypot(out[0][0] - out[-1][0], out[0][1] - out[-1][1]) < min_e:
        out.pop()
    return out if len(out) >= 3 else []


def _ensure_ccw_xz(poly):
    # Positive shoelace in (x, z) gives outward edge normal (ez, -ex).
    area = sum(
        poly[k][0] * poly[(k + 1) % len(poly)][1] - poly[(k + 1) % len(poly)][0] * poly[k][1]
        for k in range(len(poly))
    )
    if area < 0.0:
        poly.reverse()
    return poly


def _chamfer_poly(poly, chamfer=0.036):
    """Bevel each convex polygon corner by `chamfer` metres (clamped to 28% of adjacent edges).
    Returns a list of (point, is_chamfer_next) pairs describing flat faces + narrow corner bevel strips.
    """
    n = len(poly)
    out = []
    for i in range(n):
        p_prev = poly[(i - 1) % n]
        p_cur = poly[i]
        p_next = poly[(i + 1) % n]
        v0x, v0z = p_prev[0] - p_cur[0], p_prev[1] - p_cur[1]
        v1x, v1z = p_next[0] - p_cur[0], p_next[1] - p_cur[1]
        l0 = math.hypot(v0x, v0z)
        l1 = math.hypot(v1x, v1z)
        c = min(chamfer, l0 * 0.24, l1 * 0.24)
        if c < 0.008 or l0 < 1e-4 or l1 < 1e-4:
            out.append(p_cur)
        else:
            out.append((p_cur[0] + v0x / l0 * c, p_cur[1] + v0z / l0 * c))
            out.append((p_cur[0] + v1x / l1 * c, p_cur[1] + v1z / l1 * c))
    return out


def _voronoi_packed(pts, clip_r=2.1):
    """True zero-gap Voronoi cells: adjacent prisms touch tightly on every shared side."""
    cells = []
    for i, (sx, sz) in enumerate(pts):
        poly = [
            (sx - clip_r, sz - clip_r),
            (sx + clip_r, sz - clip_r),
            (sx + clip_r, sz + clip_r),
            (sx - clip_r, sz + clip_r),
        ]
        for j, (ox, oz) in enumerate(pts):
            if i == j:
                continue
            dx, dz = ox - sx, oz - sz
            d2 = dx * dx + dz * dz
            if d2 > (clip_r * 2.1) ** 2 or d2 < 1e-6:
                continue
            mx, mz = (sx + ox) * 0.5, (sz + oz) * 0.5
            poly = _clip_half(poly, mx, mz, dx, dz)
            if len(poly) < 3:
                break
        poly = _dedupe(poly, 0.06)
        if len(poly) >= 4:
            _ensure_ccw_xz(poly)
            while len(poly) > 7:
                lens = [
                    math.hypot(poly[(k + 1) % len(poly)][0] - poly[k][0], poly[(k + 1) % len(poly)][1] - poly[k][1])
                    for k in range(len(poly))
                ]
                mi = lens.index(min(lens))
                ni = (mi + 1) % len(poly)
                poly[mi] = ((poly[mi][0] + poly[ni][0]) * 0.5, (poly[mi][1] + poly[ni][1]) * 0.5)
                poly.pop(ni)
            if len(poly) >= 5:
                cells.append(((sx, sz), poly))
    return cells


class WallSoup:
    def __init__(self):
        self.verts = []
        self.colors = []
        self.faces = []
        self.smooth = []

    def add_vert(self, p, col):
        self.verts.append((float(p[0]), float(p[1]), float(p[2])))
        self.colors.append((
            max(0.0, min(0.99, col[0])),
            max(0.0, min(0.99, col[1])),
            max(0.0, min(0.99, col[2])),
        ))
        return len(self.verts) - 1

    def quad_out(self, p0, p1, p2, p3, c0, c1, c2, c3, ref_dir, smooth=False):
        a, b, c = Vector(p0), Vector(p1), Vector(p2)
        n = (b - a).cross(c - a)
        if n.dot(Vector(ref_dir)) < 0.0:
            p1, p3 = p3, p1
            c1, c3 = c3, c1
        i0 = self.add_vert(p0, c0)
        i1 = self.add_vert(p1, c1)
        i2 = self.add_vert(p2, c2)
        i3 = self.add_vert(p3, c3)
        self.faces.append((i0, i1, i2))
        self.faces.append((i0, i2, i3))
        self.smooth.extend([smooth, smooth])

    def poly_cap(self, pts, col_tuple, up_hint, smooth=False):
        if len(pts) < 3:
            return
        a, b, c = Vector(pts[0]), Vector(pts[1]), Vector(pts[2])
        if (b - a).cross(c - a).dot(Vector(up_hint)) < 0.0:
            pts = list(reversed(pts))
        idxs = [self.add_vert(p, col_tuple) for p in pts]
        for k in range(1, len(idxs) - 1):
            self.faces.append((idxs[0], idxs[k], idxs[k + 1]))
            self.smooth.append(smooth)


def _lean_offset(x, y, width=24.0):
    """Slow smooth lean across the cliff wall (<= 6 degrees everywhere)."""
    xn = max(-1.0, min(1.0, x / max(1.0, width * 0.5)))
    # Slow sideways fan (-1.2 .. +4.6 deg) plus gentle lean back into cliff (~-2.8 deg).
    ang_x = math.radians(1.6 + 2.8 * xn)
    ang_z = math.radians(-2.6 - 1.1 * math.sin(xn * 1.15))
    return y * math.tan(ang_x), y * math.tan(ang_z)


def _poly_span(poly):
    xs = [p[0] for p in poly]
    zs = [p[1] for p in poly]
    return max(xs) - min(xs), max(zs) - min(zs)


def build_wall_piece_a(seed=901, width=24.0, h_min=16.0, h_max=22.0, col_d=1.20):
    """Straight 24 m packed basalt cliff face, 16..22 m column height + 3..5 m bent rubbly overburden.
    Back side open. Zero peephole gaps between prisms. Front steps in/out by half a prism.
    Real 3.5 cm vertical corner chamfers catch light crisply across every single column.
    """
    rng = random.Random(seed)
    cs = WallSoup()
    rb = WallSoup()

    # Tight hex-packed Voronoi grid: pitch 1.20 m gives prisms ~0.95..1.55 m wide touching on all sides.
    pts = []
    dx = col_d
    dz = col_d * 0.866
    nx = int(round(width / dx)) + 3
    for iz in range(3):
        row_off = (iz % 2) * dx * 0.5
        for ix in range(nx):
            x = (ix - (nx - 1) * 0.5) * dx + row_off
            z = (iz - 1.0) * dz
            x += rng.uniform(-0.15, 0.15)
            z += rng.uniform(-0.12, 0.12)
            pts.append((x, z))

    cells = _voronoi_packed(pts, clip_r=dx * 1.6)

    # Staircase column heights across the wall so tops break off in bold terraced clusters.
    step_groups = []
    gx = -width * 0.65
    while gx < width * 0.65:
        gw = rng.uniform(2.0, 4.4)
        # Alternate slightly lower and higher groups for strong staircase silhouette.
        base = h_min + (h_max - h_min) * (0.12 + 0.76 * rng.random())
        step_groups.append((gx, gx + gw, base))
        gx += gw

    def height_at(x):
        for x0, x1, gh in step_groups:
            if x0 <= x < x1:
                return gh
        return (h_min + h_max) * 0.5

    y_bot = -2.0
    # Track actual max front Z per X bin so the overburden cap overhangs the frontmost columns cleanly!
    front_zs = []
    cap_z_by_x = {}
    kept_front = 0
    kept_back = 0

    for (sx, sz), raw_poly in cells:
        if abs(sx) > width * 0.53 or sz < -1.15:
            continue
        cx, cz = _poly_centroid(raw_poly)
        is_front_rank = sz > -0.15
        # Shift entire wall slightly back so the front cliff face sits near z = 0..1.4 m (not +3.6 m!).
        z_shift = -1.05

        # Front rank steps in and out sharply by half a prism (~0.35..0.75 m) so every column catches its own light!
        if is_front_rank:
            # Bias alternating X bands slightly forward/back so adjacent columns rarely share the same front plane.
            parity = 1.0 if (int(round((cx + width) / col_d)) % 2 == 0) else -1.0
            step_z = parity * rng.uniform(0.18, 0.42) + rng.uniform(-0.16, 0.24)
            poly = _chamfer_poly(raw_poly, chamfer=0.036)
            kept_front += 1
        else:
            # Recessed back rank tucked tightly behind front columns — kills every oblique peephole!
            step_z = rng.uniform(-0.48, -0.18)
            poly = raw_poly
            kept_back += 1

        # Staircase top height + per-column variation so adjacent columns step cleanly like a quarry face.
        y_top = max(h_min - 1.2, min(h_max + 0.6, height_at(cx) + rng.uniform(-1.3, 1.3)))
        if is_front_rank:
            # Front columns step slightly lower on average than the cliff core behind them, exposing crisp top ledges.
            y_top -= rng.uniform(0.0, 1.1)
            fz = max(p[1] for p in raw_poly) + step_z + z_shift
            front_zs.append(fz)
            xb = int(round(cx * 0.5))
            cap_z_by_x[xb] = max(cap_z_by_x.get(xb, fz), fz)

        # Rust-oxide mineral streak weight (r), damp base (g), crevice/per-column tone (b).
        rust = rng.uniform(0.08, 0.85) * (0.58 + 0.42 * math.sin(cx * 0.37 + 0.9))
        # Darken recessed back-rank slightly for natural inter-column occlusion.
        base_recess = 0.0 if is_front_rank else 0.42
        col_var = max(0.0, min(0.92, base_recess + rng.uniform(0.0, 0.28)))
        tilt_x = rng.uniform(-0.075, 0.075)
        tilt_z = rng.uniform(-0.075, 0.075)

        # Independent cross-joints per column (2.2..4.4 m apart). Back rank uses fewer segments for budget.
        jys = [y_bot]
        if is_front_rank:
            jy = y_bot + rng.uniform(2.0, 4.3)
            while jy < y_top - 1.15:
                jys.append(jy)
                jy += rng.uniform(2.3, 4.4)
        else:
            jy = y_bot + rng.uniform(5.5, 9.0)
            while jy < y_top - 2.5:
                jys.append(jy)
                jy += rng.uniform(6.0, 9.5)
        jys.append(y_top)

        n = len(poly)
        ox, oz = 0.0, 0.0
        for si in range(len(jys) - 1):
            ya, yb = jys[si], jys[si + 1]
            # Slight drum offset at cross-joints (1.5..3.0 cm) so joints catch light/shadow naturally.
            if si > 0 and is_front_rank:
                ox += rng.uniform(-0.022, 0.022)
                oz += rng.uniform(-0.028, 0.028)
            seg_rust = max(0.0, min(0.96, rust + rng.uniform(-0.12, 0.14)))
            seg_var = max(0.0, min(0.96, col_var + rng.uniform(-0.07, 0.08)))
            damp_a = 0.72 if si == 0 else 0.10
            damp_b = 0.06

            dxa, dza = _lean_offset(cx, ya, width)
            dxb, dzb = _lean_offset(cx, yb, width)
            # Subtle 1.8 cm inset at very bottom of upper drum creates a crisp horizontal shadow seam.
            inset = 0.0 if (si == 0 or not is_front_rank) else 0.014
            for k in range(n):
                k1 = (k + 1) % n
                a0, a1 = poly[k], poly[k1]
                ex, ez = a1[0] - a0[0], a1[1] - a0[1]
                nx_f, nz_f = ez, -ex
                nl = max(1e-4, math.hypot(nx_f, nz_f))
                nx_f, nz_f = nx_f / nl, nz_f / nl
                # Open back side: omit strictly rear-facing faces.
                if nz_f < -0.36:
                    continue
                # Pull drum endpoints slightly toward centroid at cross-joint base for shadow undercut.
                ix0, iz0 = (cx - a0[0]) * inset, (cz - a0[1]) * inset
                ix1, iz1 = (cx - a1[0]) * inset, (cz - a1[1]) * inset
                ya0 = ya + ((a0[0] - cx) * tilt_x + (a0[1] - cz) * tilt_z if si > 0 else 0.0)
                ya1 = ya + ((a1[0] - cx) * tilt_x + (a1[1] - cz) * tilt_z if si > 0 else 0.0)
                yb0 = yb + (a0[0] - cx) * tilt_x + (a0[1] - cz) * tilt_z
                yb1 = yb + (a1[0] - cx) * tilt_x + (a1[1] - cz) * tilt_z

                p0 = (a0[0] + dxa + ox + ix0, ya0, a0[1] + step_z + z_shift + dza + oz + iz0)
                p1 = (a1[0] + dxa + ox + ix1, ya1, a1[1] + step_z + z_shift + dza + oz + iz1)
                p2 = (a1[0] + dxb + ox, yb1, a1[1] + step_z + z_shift + dzb + oz)
                p3 = (a0[0] + dxb + ox, yb0, a0[1] + step_z + z_shift + dzb + oz)
                # Slight darkening right along the joint base mimics ambient occlusion inside the break.
                c_a = (seg_rust, damp_a, min(0.95, seg_var + (0.20 if si > 0 else 0.0)))
                c_b = (seg_rust, damp_b, seg_var)
                cs.quad_out(p0, p1, p2, p3, c_a, c_a, c_b, c_b, (nx_f, 0.0, nz_f), smooth=False)

        # Flat tilted staircase top cap (dust/mineral mask in r, normal facing up).
        dxt, dzt = _lean_offset(cx, y_top, width)
        top_pts = [
            (px + dxt + ox, y_top + (px - cx) * tilt_x + (pz - cz) * tilt_z, pz + step_z + z_shift + dzt + oz)
            for px, pz in raw_poly
        ]
        cs.poly_cap(top_pts, (0.72, 0.0, col_var), (0.0, 1.0, 0.0), smooth=False)

    # Solid dark recessed cliff backing sheet sealed directly behind the deepest front prisms.
    # Guarantees ZERO peepholes from any camera angle in ~48 triangles!
    nb_x, nb_y = 8, 3
    for j in range(nb_y):
        v0, v1 = j / nb_y, (j + 1) / nb_y
        for i in range(nb_x):
            u0, u1 = i / nb_x, (i + 1) / nb_x
            x0 = -width * 0.52 + width * 1.04 * u0
            x1 = -width * 0.52 + width * 1.04 * u1
            h0 = max(h_min - 0.8, height_at(x0) + 0.5)
            h1 = max(h_min - 0.8, height_at(x1) + 0.5)
            ya0, yb0 = y_bot + (h0 - y_bot) * v0, y_bot + (h0 - y_bot) * v1
            ya1, yb1 = y_bot + (h1 - y_bot) * v0, y_bot + (h1 - y_bot) * v1
            dx0a, dz0a = _lean_offset(x0, ya0, width)
            dx1a, dz1a = _lean_offset(x1, ya1, width)
            dx1b, dz1b = _lean_offset(x1, yb1, width)
            dx0b, dz0b = _lean_offset(x0, yb0, width)
            zb = -1.67
            p0 = (x0 + dx0a, ya0, zb + dz0a)
            p1 = (x1 + dx1a, ya1, zb + dz1a)
            p2 = (x1 + dx1b, yb1, zb + dz1b)
            p3 = (x0 + dx0b, yb0, zb + dz0b)
            cd = (0.18, 0.35, 0.90)
            cs.quad_out(p0, p1, p2, p3, cd, cd, cd, cd, (0.0, 0.0, 1.0), smooth=False)

    # 3 to 5 m of bent rubbly rock overburden sitting directly on top of the staircase column crowns,
    # overhanging slightly like real volcanic entablature and curving into the cave roof. Back open!
    nx_r, ny_r = 24, 6
    xs = [-width * 0.54 + (width * 1.08) * i / nx_r for i in range(nx_r + 1)]
    grid = []
    for j in range(ny_r + 1):
        vf = j / ny_r
        row = []
        for i, x in enumerate(xs):
            base_y = max(h_min - 1.3, height_at(x) - 1.15)
            # Bent undulating flow strata across the upper rubbly band.
            bend = (
                0.78 * math.sin(x * 0.27 + vf * 1.55)
                + 0.34 * math.cos(x * 0.68 - vf * 2.3)
                + 0.22 * math.sin(x * 1.35 + vf * 3.1)
            )
            rise = vf * (4.1 + 0.65 * math.sin(x * 0.19 + 0.8))
            y = base_y + rise + bend * 0.42
            dx_l, dz_l = _lean_offset(x, y, width)
            # Compute local column front Z so overburden overhangs EVERY column crest tightly.
            xb = int(round(x * 0.5))
            local_front_z = max(cap_z_by_x.get(xb - 1, 0.8), cap_z_by_x.get(xb, 0.8), cap_z_by_x.get(xb + 1, 0.8))
            brow = 0.55 * math.sin(vf * math.pi * 0.82) - 0.55 * (vf ** 2)
            rubble = rng.uniform(-0.28, 0.42)
            z_out = local_front_z + 0.15 + brow + rubble + dz_l
            row.append((x + dx_l, y, z_out))
        grid.append(row)

    for j in range(ny_r):
        for i in range(nx_r):
            p0, p1 = grid[j][i], grid[j][i + 1]
            p2, p3 = grid[j + 1][i + 1], grid[j + 1][i]
            rust_r = rng.uniform(0.22, 0.76)
            c0 = (rust_r, 0.12 if j == 0 else 0.0, rng.uniform(0.08, 0.38))
            rb.quad_out(p0, p1, p2, p3, c0, c0, c0, c0, (0.0, 0.0, 1.0), smooth=False)

    # Close underside lip of the overhanging overburden so looking straight up at 3 m shows solid rock.
    for i in range(nx_r):
        p0, p1 = grid[0][i], grid[0][i + 1]
        b0 = (p0[0], p0[1] - 0.35, -2.65)
        b1 = (p1[0], p1[1] - 0.35, -2.65)
        rb.quad_out(b0, b1, p1, p0, (0.28, 0.0, 0.58), (0.28, 0.0, 0.58), (0.28, 0.0, 0.58), (0.28, 0.0, 0.58), (0.0, -1.0, 0.0), smooth=False)

    # Also shift the recessed backing plane by z_shift to sit tightly behind the front columns.
    # Compute smooth collision plane flush with the 75th-percentile front column face.
    front_zs.sort()
    col_z = front_zs[int(len(front_zs) * 0.75)] if front_zs else 0.95
    print(f"BASALT_WALL_A_STATS front_cols={kept_front} back_cols={kept_back} col_z={col_z:.2f}")
    return cs, rb, col_z


def export_wall_piece(name, cs, rb, out_dir, width=24.0, h_avg=19.0, col_z=0.85):
    common.reset()
    root = common.empty(name)

    def add_mesh(mname, soup, mat_name):
        mesh = bpy.data.meshes.new(mname)
        mesh.from_pydata([(v[0], -v[2], v[1]) for v in soup.verts], [], soup.faces)
        mesh.update()
        ca = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
        for poly, sm in zip(mesh.polygons, soup.smooth):
            poly.use_smooth = sm
            for li, vi in zip(poly.loop_indices, poly.vertices):
                c = soup.colors[vi]
                ca.data[li].color = (c[0], c[1], c[2], 1.0)
        mesh.color_attributes.active_color = ca
        mat = bpy.data.materials.get(mat_name) or bpy.data.materials.new(mat_name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf is not None:
            bsdf.inputs["Roughness"].default_value = 0.88
        mesh.materials.append(mat)
        obj = bpy.data.objects.new(mname, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = root
        return obj

    add_mesh(name + "_columns", cs, "basalt_wall_columns")
    if rb.faces:
        add_mesh(name + "_cap", rb, "world_rock")

    # One smooth leaning collision slab matching the cliff face so a ball rides up cleanly.
    col_mesh = bpy.data.meshes.new(name + "-col")
    hw = width * 0.5
    dx_top, dz_top = _lean_offset(0.0, h_avg + 4.0, width)
    z_top_c = col_z + dz_top
    z_back = -2.0
    cv = [
        (-hw, -2.0, col_z), (hw, -2.0, col_z),
        (hw + dx_top, h_avg + 4.0, z_top_c), (-hw + dx_top, h_avg + 4.0, z_top_c),
        (-hw, -2.0, z_back), (hw, -2.0, z_back),
        (hw + dx_top, h_avg + 4.0, z_back), (-hw + dx_top, h_avg + 4.0, z_back),
    ]
    cf = [(0, 1, 2, 3), (5, 4, 7, 6), (4, 0, 3, 7), (1, 5, 6, 2), (3, 2, 6, 7), (4, 5, 1, 0)]
    col_mesh.from_pydata([(v[0], -v[2], v[1]) for v in cv], [], cf)
    col_mesh.update()
    col_obj = bpy.data.objects.new(name + "-col", col_mesh)
    bpy.context.scene.collection.objects.link(col_obj)
    col_obj.parent = root

    path = Path(out_dir) / (name + ".glb")
    common.export(root, str(path))
    data = path.read_bytes()
    doc = json.loads(data[20:20 + struct.unpack_from("<I", data, 12)[0]])
    total_t = 0
    for m in doc["meshes"]:
        if m["name"].endswith("-col"):
            continue
        for p in m["primitives"]:
            total_t += doc["accessors"][p["indices"]]["count"] // 3
    print("BASALT_WALL_EXPORT", json.dumps({"file": path.name, "visual_tris": total_t, "bytes": len(data)}))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(Path("sketches/core-loop/assets/models/park")))
    ap.add_argument("--only", default="a")
    args = ap.parse_args(argv)
    Path(args.out).mkdir(parents=True, exist_ok=True)
    if "a" in args.only.split(","):
        cs, rb, col_z = build_wall_piece_a()
        export_wall_piece("sk_basalt_wall_a", cs, rb, args.out, col_z=col_z)


if __name__ == "__main__":
    main()
