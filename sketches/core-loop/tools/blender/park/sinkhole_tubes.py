"""The sinkhole's wash-fit tube pieces: lava_wash, lava_wash_short, gallery_wash and drift_wash (stage 4).
Each id builds <id>.glb (glass bank skin + shingled levee crust + buried -col anchors) plus <id>_detail1.glb and
<id>_detail2.glb shells that park_recipes.gd fades by range.

Conventions (unchanged):
  - Ride surface stays the baked terrain. Drawn wall band follows park_stamps.gd's wash profile analytically, LIFT m
    above it (feathered down under the baked ground at the inner apron so no edge floats).
  - The -col mesh is two small blocks BURY m under the floor centre at the two authored ends, so the seat fit
    (park_recipes.gd PARK-SEAT) has authored ends and the ball never meets them.
  - Nothing solid and nothing drawn inside the lane above the surface. Levee plates and clinker stay strictly beyond
    |x| >= W/2 + 0.5.
  - +Y up, ride along +Z, origin on the entry lip at the floor centre (registry origin "entry_lip"), z = 0 to LENGTH.
  - size is [length, wash depth, wash width].

Materials:
  - "enamel": continuous smooth bank skin dressed by assets/park/basalt_rides.gdshader (takes rock from world_rock(),
    adds obsidian glass skin above the carve line, transverse ropes near the top, flow streaks lower down, broken
    mineral edge line). COLOR_0: r = mineral dust/shelf sediment, g = glass weight, b = dark varnish. UV = (metres from
    band_start, metres along +Z).
  - "world_rock_loose": shingled fractured crust plates (1..4 m wide, 0.2..0.6 m thick) and clinker heaped along the
    levee crest, dressed by WorldSurface.dress() so the stone matches the mountain and ground seamlessly. COLOR_0:
    r = dust on upper faces, g = wet, b = dark varnish.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/park/sinkhole_tubes.py -- \
    [--out DIR] [--only ID[,ID]] [--count-only] [--single-variant]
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
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent))
import common
import tunnels
from tunnels import C, Soup, hash01, smooth as smoothstep

SKETCH = HERE.parents[2]
MODELS = SKETCH / "assets/models/park"

PARK_LARGE = {"tris": 8000, "draws": 3}  # landfrom class cap in assets/asset_budgets.json
DETAIL = {"tris": 4000, "draws": 2}
LIFT = 0.2
BURY = 6.0
FLOOR_NORMAL_Y = 0.9

RECIPES = {
    "lava_wash": {"length": 54.0, "depth": 4.0, "width": 26.0, "kind": "lava"},
    "lava_wash_short": {"length": 24.0, "depth": 4.0, "width": 26.0, "kind": "lava"},
    "gallery_wash": {"length": 54.0, "depth": 4.0, "width": 26.0, "kind": "gallery"},
    "drift_wash": {"length": 54.0, "depth": 4.0, "width": 24.0, "kind": "drift"},
}


def wash_depth(x, width, depth):
    """park_stamps.gd wash, across the row: the cut below the plain at lateral x (0 at the crest and beyond)."""
    t = abs(2.0 * x / width)
    if t >= 1.0:
        return 0.0
    if t <= 0.4:
        return depth
    w = (t - 0.4) / 0.6
    return depth * (1.0 - w * w)


def wall_slope(x, width, depth):
    """|d depth / dx| of the wash at lateral x."""
    t = abs(2.0 * x / width)
    if t <= 0.4 or t >= 1.0:
        return 0.0
    w = (t - 0.4) / 0.6
    return depth * 2.0 * w / (0.3 * width)


def band_start(width, depth):
    """Lateral distance where the wash wall gets steeper than the floor rule (normal y below FLOOR_NORMAL_Y)."""
    k = math.sqrt(1.0 / (FLOOR_NORMAL_Y * FLOOR_NORMAL_Y) - 1.0)
    w = k * 0.3 * width / (2.0 * depth)
    return min(1.0, 0.4 + 0.6 * w) * width / 2.0


def wash_y(x, width, depth):
    return depth - wash_depth(x, width, depth)


def wash_normal(x, width, depth):
    s = wall_slope(x, width, depth) * (1.0 if x >= 0.0 else -1.0)
    return Vector((-s, 1.0, 0.0)).normalized()


def end_envelope(z, length, margin=8.0):
    """Smooth 0 -> 1 -> 0 envelope at the two ends of a piece so adjacent rows meet with zero seam."""
    return smoothstep(0.0, margin, z) * smoothstep(length, length - margin, z)


def _noise1(x, seed):
    i = math.floor(x)
    f = x - i
    u = f * f * (3.0 - 2.0 * f)
    a = hash01(i, seed, 17)
    b = hash01(i + 1, seed, 17)
    return a + (b - a) * u


def _fbm1(x, seed):
    return (_noise1(x, seed) * 0.62
            + _noise1(x * 2.13 + 4.7, seed + 11) * 0.26
            + _noise1(x * 4.37 + 9.2, seed + 23) * 0.12)


class GeoSoup:
    """Godot-space mesh builder with per-vertex COLOR_0 (mask) and UV, smooth/flat face flag."""

    def __init__(self):
        self.verts = []
        self.faces = []
        self.colors = []
        self.uvs = []
        self.smooth = []

    def add_vert(self, p, col=(0.0, 0.0, 0.0), uv=(0.0, 0.0)):
        self.verts.append((float(p[0]), float(p[1]), float(p[2])))
        self.colors.append((float(col[0]), float(col[1]), float(col[2])))
        self.uvs.append((float(uv[0]), float(uv[1])))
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


def _get_material(name, roughness=0.82):
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Roughness"].default_value = roughness
    return mat


def _make_geo_object(name, gs, root, mat_name, roughness=0.82, painted=True):
    tris = gs.tris()
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tunnels.bpy_xyz(v) for v in gs.verts], [], [t for t, _ in tris])
    mesh.update()
    if painted:
        uv_layer = mesh.uv_layers.new(name="UVMap")
        col_attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
        for poly, (tri, sm) in zip(mesh.polygons, tris):
            poly.use_smooth = sm
            for li, vi in zip(poly.loop_indices, tri):
                c = gs.colors[vi]
                col_attr.data[li].color = (
                    max(0.0, min(0.99, c[0])),
                    max(0.0, min(0.99, c[1])),
                    max(0.0, min(0.99, c[2])),
                    1.0,
                )
                u, v = gs.uvs[vi]
                uv_layer.data[li].uv = (u, 1.0 - v)
        mesh.color_attributes.active_color = col_attr
        mesh.materials.append(_get_material(mat_name, roughness))
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = root
    return obj, len(tris)


def build_bank_skin(gs, spec, side, seed=0):
    """Continuous smooth lava-glass bank with 3 real 3D tide-line ledges (3..8 cm) and vertical drip curtains.
    Inner apron feathers down smoothly beneath the baked terrain so there is never a hard step or saw-tooth line.
    """
    width = spec["width"]
    depth = spec["depth"]
    length = spec["length"]
    kind = spec["kind"]
    half = width * 0.5
    x0 = band_start(width, depth)
    x_in = max(0.6, x0 - 0.85)
    x_out = half + 0.55

    # Cross-section sample fractions dense around the 3 tide lines at u ~ 0.28, 0.58, 0.83
    u_samples = [
        0.00, 0.06, 0.11, 0.16, 0.21,
        0.25, 0.28, 0.30, 0.33, 0.39, 0.47,
        0.54, 0.57, 0.59, 0.62, 0.69, 0.76,
        0.80, 0.83, 0.85, 0.89, 0.94, 1.00,
    ]
    z_step = 1.5
    nz = max(4, int(round(length / z_step)))
    zs = [length * k / nz for k in range(nz + 1)]
    env_margin = min(4.0, length * 0.16)

    tide_levels = [
        (0.28, 0.045, 0.032, 0.025, 1.0),
        (0.58, 0.068, 0.028, 0.040, 2.3),
        (0.83, 0.080, 0.026, 0.055, 3.7),
    ]

    grid = []
    for z in zs:
        env = 0.25 + 0.75 * end_envelope(z, length, env_margin)
        row = []
        # Low-frequency wave along flow for the tide heights
        w_tide = (_fbm1(z * 0.085, seed + side * 7 + 3) - 0.5) * 0.13
        w_drip_zone = max(0.0, _fbm1(z * 0.34, seed + side * 19 + 41) - 0.30) * 1.55
        for u in u_samples:
            x_mag = x_in + (x_out - x_in) * u
            base_y = wash_y(x_mag, width, depth)
            n = wash_normal(side * x_mag, width, depth)

            # Base lift: tuck inner apron gently under terrain (-0.06 m), lift smoothly across the carve line to LIFT
            if x_mag < x0 + 0.1:
                t_in = smoothstep(x_in, x0 + 0.1, x_mag)
                lift = -0.05 + (LIFT + 0.05) * t_in
            elif x_mag > half - 0.15:
                # Gently tuck outer edge beneath the levee foot so rock never leaks underneath
                t_out = smoothstep(half - 0.15, x_out, x_mag)
                lift = LIFT * (1.0 - 0.65 * t_out)
            else:
                lift = LIFT

            # Real 3D tide-line ledges (3 to 8 cm deep) + rounded overhang + vertical drip curtains below ledges
            ledge_off = 0.0
            shelf_dust = 0.0
            drip_varnish = 0.0
            if kind != "drift":
                for t_u, t_amp, t_half, t_wob, t_ph in tide_levels:
                    center_u = t_u + w_tide + math.sin(z * 0.17 + t_ph + side) * t_wob * 0.6
                    du = u - center_u
                    # Steep little step sitting above center_u, tapering gently above & curving below
                    step = 0.5 * (1.0 + math.tanh(du / max(0.008, t_half * 0.45)))
                    lip_bulge = math.exp(-((du - 0.006) / t_half) ** 2) * t_amp * 0.55
                    # Vertical drip curtain running below the upper two ledges
                    drip = 0.0
                    if t_u > 0.4 and du < 0.0 and du > -0.18:
                        curtain = math.exp(-((du + 0.05) / 0.065) ** 2)
                        ribbons = 0.5 + 0.5 * math.sin(z * 1.45 + side * 2.1 + t_ph * 3.0 + _noise1(z * 0.7, seed + 53) * 2.5)
                        drip = curtain * ribbons * w_drip_zone * t_amp * 0.92
                        drip_varnish = max(drip_varnish, curtain * ribbons * w_drip_zone)
                    ledge_off += ((step - 0.5) * t_amp * 0.55 + lip_bulge + drip) * env
                    # Dust gathers unevenly on the flat upper shelf of each tide line
                    dust_break = smoothstep(0.28, 0.72, _fbm1(z * 0.22 + t_ph * 5.0, seed + 71 + side * 13))
                    shelf_dust = max(shelf_dust, math.exp(-((du - 0.025) / 0.028) ** 2) * dust_break)

                # Broad gentle undulation along the wall so it never reads like a ruler extrusion
                undul = (_fbm1(z * 0.07 + u * 1.8, seed + side * 13 + 91) - 0.5) * 0.14 * env
                undul *= smoothstep(0.08, 0.25, u) * (1.0 - smoothstep(0.86, 1.0, u))
                ledge_off += undul

            p = Vector((side * x_mag, base_y, z)) + n * (lift + ledge_off)

            # COLOR_0 mask: r = mineral dust/shelf sediment, g = glass weight, b = dark varnish/drip sheen
            if kind == "drift":
                # Miners' drift: no obsidian glass skin, plain pick-marked basalt
                dust = 0.28 + 0.18 * _noise1(z * 0.22 + u * 3.0, seed + 101)
                glass = 0.0
                varnish = 0.22 + 0.25 * u
            else:
                fade_in = smoothstep(0.0, 0.18, u)
                fade_out = 1.0 - smoothstep(0.88, 1.0, u)
                glass = (0.95 if kind == "lava" else 0.78) * fade_in * fade_out
                if kind == "gallery":
                    dust = clamp01(shelf_dust * 0.75 + 0.14 + 0.18 * (1.0 - fade_in))
                    varnish = clamp01(0.45 + 0.35 * drip_varnish + 0.20 * u)
                else:
                    dust = clamp01(shelf_dust * 0.55 + 0.08 + 0.16 * (1.0 - fade_in))
                    varnish = clamp01(0.65 + 0.30 * drip_varnish + 0.12 * (1.0 - u))

            uv = (x_mag - x0, z)
            row.append(gs.add_vert(p, (dust, glass, varnish), uv))
        grid.append(row)

    nu = len(u_samples)
    for r in range(nz):
        for i in range(nu - 1):
            a = grid[r][i]
            b = grid[r][i + 1]
            c = grid[r + 1][i + 1]
            d = grid[r + 1][i]
            # Orient outward/upward into the channel toward (0, y+10, z)
            va, vb, vc, vd = (Vector(gs.verts[k]) for k in (a, b, c, d))
            n = (vb - va).cross(vd - va)
            cen = (va + vb + vc + vd) * 0.25
            want_dir = Vector((-side * 0.65, 1.0, 0.0))
            if n.dot(want_dir) >= 0.0:
                gs.face((a, b, c, d), smooth=True)
            else:
                gs.face((a, d, c, b), smooth=True)


def clamp01(v):
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


def _add_crust_plate(gs, center, w, thick, ln, rot_euler, min_x_abs, side, rng, top_dust=0.35, varnish=0.65):
    """Irregular fractured basalt crust plate (6..9 sides, rough chipped edges, slight dome/warp).
    Strictly pushes every vertex out beyond |x| >= min_x_abs so nothing ever enters the ride lane.
    """
    n_sides = rng.randint(6, 9)
    angles = sorted(rng.uniform(0.0, math.tau) for _ in range(n_sides))
    # Prevent sliver triangles by ensuring reasonable spacing
    ring_2d = []
    for k in range(n_sides):
        a = (k / n_sides) * math.tau + rng.uniform(-0.24, 0.24)
        rx = w * 0.5 * rng.uniform(0.72, 1.18)
        rz = ln * 0.5 * rng.uniform(0.72, 1.18)
        ring_2d.append((math.cos(a) * rx, math.sin(a) * rz))

    rot = Euler(rot_euler, "YXZ").to_matrix()
    cen = Vector(center)
    dome = rng.uniform(-0.08, 0.14) * thick
    taper = rng.uniform(0.84, 0.96)

    def place(pt):
        wp = cen + rot @ pt
        # Clamp strictly outside |x| >= min_x_abs
        if side * wp.x < min_x_abs:
            wp.x = side * min_x_abs
        return wp

    bot_idx = []
    mid_idx = []
    top_idx = []
    for x, z in ring_2d:
        r_frac = math.hypot(x / max(0.1, w * 0.5), z / max(0.1, ln * 0.5))
        warp = dome * (1.0 - r_frac * r_frac) + rng.uniform(-0.04, 0.04) * thick
        chip_x = rng.uniform(0.92, 1.04)
        chip_z = rng.uniform(0.92, 1.04)
        pb = place(Vector((x * chip_x, -thick * 0.5, z * chip_z)))
        pm = place(Vector((x * rng.uniform(0.98, 1.05), warp * 0.4, z * rng.uniform(0.98, 1.05))))
        pt = place(Vector((x * taper, thick * 0.5 + warp, z * taper)))
        side_col = (top_dust * 0.35, rng.uniform(0.0, 0.12), min(0.95, varnish + 0.18))
        top_col = (min(0.90, top_dust + rng.uniform(-0.1, 0.16)), 0.0, max(0.25, varnish - 0.10))
        bot_col = (0.04, 0.08, 0.90)
        bot_idx.append(gs.add_vert(pb, bot_col))
        mid_idx.append(gs.add_vert(pm, side_col))
        top_idx.append(gs.add_vert(pt, top_col))

    # Top and bottom caps
    for k in range(1, n_sides - 1):
        gs.outward((top_idx[0], top_idx[k], top_idx[k + 1]), cen, smooth=False)
        gs.outward((bot_idx[0], bot_idx[k + 1], bot_idx[k]), cen, smooth=False)
    # Bevelled fractured rim (2 bands for crisp silhouette without smooth ballooning)
    for k in range(n_sides):
        k1 = (k + 1) % n_sides
        gs.outward((bot_idx[k], bot_idx[k1], mid_idx[k1], mid_idx[k]), cen, smooth=False)
        gs.outward((mid_idx[k], mid_idx[k1], top_idx[k1], top_idx[k]), cen, smooth=False)


def _add_clinker(gs, center, rad, min_x_abs, side, rng, dust=0.22, varnish=0.80):
    """Low-poly angular aa/clinker chunk tucked under and between levee crust plates."""
    cen = Vector(center)
    sx = rad * rng.uniform(0.75, 1.35)
    sy = rad * rng.uniform(0.45, 0.85)
    sz = rad * rng.uniform(0.75, 1.40)
    rot = Euler((rng.uniform(0, 6.28), rng.uniform(0, 6.28), rng.uniform(0, 6.28)), "YXZ").to_matrix()
    base_pts = [
        Vector((1, 0, 0)), Vector((-1, 0, 0)),
        Vector((0, 1, 0)), Vector((0, -1, 0)),
        Vector((0, 0, 1)), Vector((0, 0, -1)),
    ]
    idx = []
    for bp in base_pts:
        j = Vector((bp.x * sx * rng.uniform(0.75, 1.25),
                    bp.y * sy * rng.uniform(0.70, 1.25),
                    bp.z * sz * rng.uniform(0.75, 1.25)))
        wp = cen + rot @ j
        if side * wp.x < min_x_abs:
            wp.x = side * min_x_abs
        up_w = 1.0 if (rot @ bp).y > 0.25 else 0.2
        col = (dust * up_w, 0.05, varnish)
        idx.append(gs.add_vert(wp, col))
    px, nx, py, ny, pz, nz = idx
    for tri in (
        (px, py, pz), (pz, py, nx), (nx, py, nz), (nz, py, px),
        (pz, ny, px), (nx, ny, pz), (nz, ny, nx), (px, ny, nz),
    ):
        gs.outward(tri, cen, smooth=False)


def _build_levee_berm(gs, spec, side, seed=0):
    """Continuous undulating clinker/crust berm spine buried into the crest so no levee plate ever floats.
    Closed volume extending -0.65 m below plain level on both edges; strictly beyond |x| >= W/2 + 0.52.
    """
    width = spec["width"]
    depth = spec["depth"]
    length = spec["length"]
    kind = spec["kind"]
    min_x = width * 0.5 + 0.52
    berm_w = 4.2 if kind == "lava" else 3.4
    peak_h = 1.25 if kind == "lava" else 0.78
    end_margin = min(7.5, length * 0.28)
    nz = max(6, int(round(length / 3.0)))
    zs = [length * k / nz for k in range(nz + 1)]
    # Cross-section profile from inner toe (0) across crest ridge to outer toe (1), closing beneath ground.
    fracs = [0.0, 0.12, 0.30, 0.56, 0.80, 1.0]
    heights = [-0.65, 0.16, 0.72, 1.00, 0.42, -0.75]
    rings = []
    for z in zs:
        env = end_envelope(z, length, end_margin)
        w_h = 0.48 + 0.88 * _fbm1(z * 0.18, seed + side * 29 + 11)
        w_x = (_fbm1(z * 0.15, seed + side * 17 + 7) - 0.5) * 1.35 * env
        w_spread = 0.78 + 0.52 * _fbm1(z * 0.21, seed + side * 37 + 19)
        ring = []
        for f, hf in zip(fracs, heights):
            lx = min_x + f * berm_w * w_spread + (w_x if f > 0.08 and f < 0.95 else 0.0)
            lx = max(min_x, lx)
            h_jit = (_noise1(z * 0.55 + f * 4.5, seed + side * 41) - 0.5) * 0.42 if 0.1 < f < 0.9 else 0.0
            ly = depth + (max(0.0, hf) * peak_h * w_h * env + h_jit * env) if hf > 0.0 else depth + hf
            dust = 0.20 + 0.30 * max(0.0, hf)
            varnish = 0.66 - 0.22 * max(0.0, hf)
            ring.append(gs.add_vert((side * lx, ly, z), (dust, 0.04, varnish)))
        rings.append(ring)

    n_p = len(fracs)
    for r in range(nz):
        cen = Vector((side * (min_x + berm_w * 0.5), depth - 0.1, (zs[r] + zs[r + 1]) * 0.5))
        for i in range(n_p):
            i1 = (i + 1) % n_p
            gs.outward((rings[r][i], rings[r][i1], rings[r + 1][i1], rings[r + 1][i]), cen, smooth=False)
    # Close both ends so recalc_closed keeps every normal facing outward.
    c0 = Vector((side * (min_x + berm_w * 0.5), depth - 0.1, zs[0] + 0.5))
    c1 = Vector((side * (min_x + berm_w * 0.5), depth - 0.1, zs[-1] - 0.5))
    for k in range(1, n_p - 1):
        gs.outward((rings[0][0], rings[0][k + 1], rings[0][k]), c0, smooth=False)
        gs.outward((rings[-1][0], rings[-1][k], rings[-1][k + 1]), c1, smooth=False)


def build_levee(gs, spec, side, seed=0):
    """Grounded shingled basalt crust levees along the outer lip (|x| >= W/2 + 0.52).
    Continuous buried berm spine + overlapping plates (1..4 m wide, 0.2..0.6 m thick) sunk firmly into it,
    with rare tilted floes and clinker packed in the gaps. Thins smoothly to both ends so pieces join cleanly.
    """
    width = spec["width"]
    depth = spec["depth"]
    length = spec["length"]
    kind = spec["kind"]
    half = width * 0.5
    min_x = half + 0.52
    rng = random.Random(1337 + seed * 97 + (17 if side > 0 else 53))
    _build_levee_berm(gs, spec, side, seed=seed)

    end_margin = min(7.5, length * 0.28)
    z = 1.6
    while z < length - 1.6:
        env = end_envelope(z, length, end_margin)
        if env < 0.12:
            z += 2.0
            continue
        pw = rng.uniform(1.4, 3.6 if kind == "lava" else 2.8)
        pl = rng.uniform(2.2, 4.4)
        pt = rng.uniform(0.24, 0.58)
        berm_h = (1.10 if kind == "lava" else 0.68) * env
        px_off = min(2.4, pw * 0.35 + rng.uniform(0.18, 1.15))
        cx = side * (min_x + px_off)
        # Seat every plate deeply into the berm spine so zero plate ever floats (passes L35 hanging-in-air).
        cy = depth + berm_h * rng.uniform(0.18, 0.48) - pt * 0.35

        on_edge = rng.random() < (0.14 if kind == "lava" else 0.08) and env > 0.45
        if on_edge:
            roll = side * math.radians(rng.uniform(34.0, 56.0))
            pitch = math.radians(rng.uniform(-12.0, 12.0))
        else:
            # Flat overlapping shingle pitch (like ice floes pushed up along a lava river bank)
            pitch = math.radians(rng.uniform(6.0, 20.0)) * (-1.0 if rng.random() < 0.18 else 1.0)
            roll = side * math.radians(rng.uniform(-12.0, 22.0))
        yaw = math.radians(rng.uniform(-18.0, 18.0))

        top_dust = rng.uniform(0.22, 0.52) if kind == "gallery" else rng.uniform(0.14, 0.38)
        varnish = rng.uniform(0.55, 0.85) if kind == "lava" else rng.uniform(0.35, 0.65)
        _add_crust_plate(gs, (cx, cy, z), pw, pt, pl, (pitch, yaw, roll), min_x, side, rng, top_dust, varnish)

        # Occasional second upper floe shingled behind the front plate, sunk deep into berm
        if env > 0.50 and rng.random() < 0.45:
            pw2 = rng.uniform(1.1, 2.5)
            pl2 = rng.uniform(1.7, 3.2)
            pt2 = rng.uniform(0.20, 0.46)
            cx2 = side * (min_x + min(2.6, pw2 * 0.38 + rng.uniform(0.95, 1.95)))
            cy2 = depth + berm_h * rng.uniform(0.24, 0.55) - pt2 * 0.32
            pitch2 = math.radians(rng.uniform(8.0, 22.0))
            roll2 = side * math.radians(rng.uniform(4.0, 28.0))
            yaw2 = math.radians(rng.uniform(-28.0, 28.0))
            _add_crust_plate(gs, (cx2, cy2, z + rng.uniform(-0.8, 0.8)), pw2, pt2, pl2, (pitch2, yaw2, roll2), min_x, side, rng, top_dust + 0.08, varnish)

        # Pack 1-2 angular clinker chunks firmly into the berm ridge (never hanging off outer slope)
        for _ in range(rng.randint(1, 2)):
            cr = rng.uniform(0.26, 0.58)
            ccx = side * (min_x + rng.uniform(0.65, 2.25))
            ccy = depth + berm_h * rng.uniform(0.10, 0.40) - cr * 0.25
            ccz = z + rng.uniform(-1.2, 1.2)
            _add_clinker(gs, (ccx, ccy, ccz), cr, min_x, side, rng, dust=top_dust * 0.6, varnish=0.82)

        z += pl * rng.uniform(0.68, 0.96)


def build_detail1(gs, spec, side, seed=0):
    """Detail 1: timber shoring sets (drift) or outer levee crust floes & fallen blocks (lava/gallery)."""
    width = spec["width"]
    depth = spec["depth"]
    length = spec["length"]
    kind = spec["kind"]
    half = width * 0.5
    min_x = half + 0.55
    rng = random.Random(4242 + seed * 73 + (11 if side > 0 else 29))

    if kind == "drift":
        # Timber shoring sets (kept per brief) built with GeoSoup -> world_rock_loose? No, timber uses enamel slot in shell1.
        return None

    end_margin = min(6.5, length * 0.25)
    z = 3.0 + rng.uniform(0.0, 2.0)
    while z < length - 3.0:
        env = end_envelope(z, length, end_margin)
        if env > 0.2:
            pw = rng.uniform(1.1, 2.6)
            pl = rng.uniform(1.8, 3.6)
            pt = rng.uniform(0.24, 0.52)
            cx = side * (min_x + pw * 0.5 + rng.uniform(2.2, 4.4))
            cy = depth + rng.uniform(0.15, 1.25) * env
            pitch = math.radians(rng.uniform(-16.0, 26.0))
            roll = side * math.radians(rng.uniform(-12.0, 42.0))
            yaw = math.radians(rng.uniform(-35.0, 35.0))
            _add_crust_plate(gs, (cx, cy, z), pw, pt, pl, (pitch, yaw, roll), min_x, side, rng, top_dust=0.38, varnish=0.58)
        z += rng.uniform(4.2, 7.2)
    return gs


def build_detail2(gs, spec, side, seed=0):
    """Detail 2: close-up clinker & broken lava rubble scattered along the outer foot of the levee."""
    width = spec["width"]
    depth = spec["depth"]
    length = spec["length"]
    kind = spec["kind"]
    half = width * 0.5
    min_x = half + 0.55
    rng = random.Random(9001 + seed * 61 + (7 if side > 0 else 31))
    if kind == "drift":
        return None

    count = max(10, int(length * 0.7))
    end_margin = min(5.0, length * 0.22)
    for _ in range(count):
        z = rng.uniform(1.0, length - 1.0)
        env = end_envelope(z, length, end_margin)
        if env < 0.15:
            continue
        cr = rng.uniform(0.16, 0.48)
        cx = side * (min_x + cr + rng.uniform(0.05, 3.8))
        cy = depth + cr * 0.25 - 0.05 + rng.uniform(0.0, 0.4) * env
        _add_clinker(gs, (cx, cy, z), cr, min_x, side, rng, dust=0.25, varnish=0.78)
    return gs


def drift_timber_sets(spec):
    """Legacy Soup timber sets for drift_wash_detail1 so miners' shoring stays intact."""
    soup = Soup()
    half = spec["width"] / 2.0
    d = spec["depth"]
    col_t = C["timber"]
    col_tp = C["timber_pale"]
    col_i = tunnels.common.mix("charcoal", "4b5663", .28)
    col_ir = tunnels.common.mix("oxide", "charcoal", .42)
    col_ih = tunnels.common.mix("4b5663", "bone", .38)
    for side in (-1, 1):
        z = 3.0
        k = 0
        while z < spec["length"] - 1.0:
            px = side * (half + 0.95)
            soup.box(Vector((px, d + 1.65, z)), (0.52, 3.3, 0.52), tunnels.tint(col_t, .08, k + side))
            soup.box(Vector((px, d + 3.42, z)), (1.25, 0.32, 0.72), tunnels.tint(col_tp, .08, k))
            soup.box(Vector((px + side * 0.52, d + 1.35, z)), (0.34, 2.85, 0.36), tunnels.tint(col_t, .10, k + 7), roll=-side * 22.0)
            soup.box(Vector((side * (half + 0.68), d + 1.45, z)), (0.14, 2.75, 1.35), col_ir if k % 2 else col_i)
            for by in (d + 0.75, d + 2.55):
                soup.box(Vector((px, by, z)), (0.60, 0.14, 0.60), col_ih)
            if k % 3 == 1:
                soup.box(Vector((side * (half + 0.60), d + 2.6, z + 0.35)), (0.14, 0.44, 0.24), C["copper"])
            z += 6.0
            k += 1
    return soup


def drift_fixtures(spec):
    soup = Soup()
    half = spec["width"] / 2.0
    d = spec["depth"]
    col_ih = tunnels.common.mix("4b5663", "bone", .38)
    for k in range(int(spec["length"] / 3)):
        if k % 2 == 0:
            # On a timber set's plate, so the fittings hang on something.
            side = -1 if (k // 2) % 2 else 1
            z = 3.0 + 6.0 * (k // 2)
            soup.box(Vector((side * (half + 0.60), d + 2.1, z)), (0.10, 0.52, 0.10), C["copper"])
            soup.box(Vector((side * (half + 0.70), d + 1.4, z)), (0.20, 0.20, 0.26), col_ih)
    return soup


def col_mesh(spec):
    """Two small blocks BURY m down at each authored end: gives seat fit its ends, ball never touches them."""
    soup = Soup()
    for z in (0.1, spec["length"] - 0.1):
        soup.box(Vector((0, -BURY, z)), (0.2, 0.2, 0.2), C["sand"])
    return soup


def check_sinkhole_glb(path, budget, expected_nodes, exit_pos=None):
    data = path.read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + length])
    tris = verts = prims = 0
    lo, hi = [1e18] * 3, [-1e18] * 3
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            acc = doc["accessors"][prim["attributes"]["POSITION"]]
            n = doc["accessors"][prim["indices"]]["count"] // 3
            tris += n
            verts += acc["count"]
            prims += 1
            for k in range(3):
                lo[k] = min(lo[k], acc["min"][k])
                hi[k] = max(hi[k], acc["max"][k])
    node_names = [n.get("name", "") for n in doc["nodes"]]
    assert tris <= budget["tris"], (path.name, tris, budget)
    assert prims <= budget["draws"], (path.name, "draws", prims, budget)
    for nm in expected_nodes:
        assert nm in node_names, (path.name, "missing node", nm, node_names)
    allowed = {"enamel", "world_rock", "world_rock_loose"}
    mats = {m["name"] for m in doc.get("materials", [])}
    assert mats <= allowed, (path.name, "unexpected materials", mats)
    if exit_pos is not None:
        sock = doc["nodes"][node_names.index("socket_exit")]
        t = sock.get("translation", [0, 0, 0])
        assert all(abs(a - b) < 1e-3 for a, b in zip(t, exit_pos)), (path.name, "socket", t, tuple(exit_pos))
    row = {
        "file": path.name,
        "triangles": tris,
        "vertices": verts,
        "draws": prims,
        "materials": sorted(mats),
        "size": [round(hi[k] - lo[k], 3) for k in range(3)],
        "sha256": hashlib.sha256(data).hexdigest()[:12],
    }
    print("SINKHOLE_TUBES_EXPORT", json.dumps(row, sort_keys=True))
    return row


def build_glb(rid, out_dir, count_only, seed=0, suffix=""):
    spec = dict(RECIPES[rid])
    bank_gs = GeoSoup()
    levee_gs = GeoSoup()
    for side in (-1, 1):
        build_bank_skin(bank_gs, spec, side, seed=seed)
        if spec["kind"] != "drift":
            build_levee(levee_gs, spec, side, seed=seed)
        else:
            # Subtle low rock shoulder along drift edges
            build_levee(levee_gs, dict(spec, kind="gallery"), side, seed=seed)

    col = col_mesh(spec)
    out_id = rid + suffix
    counts = {
        "bank": len(bank_gs.tris()),
        "levee": len(levee_gs.tris()),
        "col": len(col.tris()),
    }
    if count_only:
        print("SINKHOLE_TUBES_COUNT", out_id, json.dumps(counts, sort_keys=True))
        return counts

    common.reset()
    root = common.empty(out_id + "_root")
    _make_geo_object(rid, bank_gs, root, "enamel", roughness=0.28, painted=True)
    _make_geo_object(rid + "_levee", levee_gs, root, "world_rock_loose", roughness=0.88, painted=True)
    tunnels.make_object(rid + "-col", col, root, False)
    exit_pos = Vector((0.0, 0.0, spec["length"]))
    common.empty("socket_exit", tunnels.bpy_xyz(exit_pos), root)
    path = Path(out_dir) / (out_id + ".glb")
    common.export(root, str(path))
    check_sinkhole_glb(path, PARK_LARGE, [rid, rid + "_levee", rid + "-col", "socket_exit"], exit_pos)

    if suffix == "":
        # Detail shells 1 & 2
        if spec["kind"] == "drift":
            s1 = drift_timber_sets(spec)
            s2 = drift_fixtures(spec)
            for k, soup in ((1, s1), (2, s2)):
                name = "%s_detail%d" % (rid, k)
                common.reset()
                sroot = common.empty(name + "_root")
                tunnels.make_object(name, soup, sroot, True)
                spath = Path(out_dir) / (name + ".glb")
                common.export(sroot, str(spath))
                check_sinkhole_glb(spath, DETAIL, [name])
        else:
            d1_gs = GeoSoup()
            d2_gs = GeoSoup()
            for side in (-1, 1):
                build_detail1(d1_gs, spec, side, seed=seed)
                build_detail2(d2_gs, spec, side, seed=seed)
            for k, gs in ((1, d1_gs), (2, d2_gs)):
                name = "%s_detail%d" % (rid, k)
                common.reset()
                sroot = common.empty(name + "_root")
                _make_geo_object(name, gs, sroot, "world_rock_loose", roughness=0.88, painted=True)
                spath = Path(out_dir) / (name + ".glb")
                common.export(sroot, str(spath))
                check_sinkhole_glb(spath, DETAIL, [name])


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(MODELS))
    parser.add_argument("--only", default="")
    parser.add_argument("--count-only", action="store_true")
    parser.add_argument("--variants", action="store_true", help="Also write _v1.._v3 variants for long pieces")
    args = parser.parse_args(argv)
    ids = [i for i in args.only.split(",") if i] or list(RECIPES)
    Path(args.out).mkdir(parents=True, exist_ok=True)
    for rid in ids:
        build_glb(rid, args.out, args.count_only, seed=0, suffix="")
        if args.variants and RECIPES[rid]["length"] >= 50.0:
            for v in range(1, 4):
                build_glb(rid, args.out, args.count_only, seed=v, suffix="_v%d" % v)


if __name__ == "__main__":
    main()
