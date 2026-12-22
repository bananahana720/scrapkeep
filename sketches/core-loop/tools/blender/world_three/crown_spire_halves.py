"""Crown Warden pieces: crown_spire_left.glb & crown_spire_right.glb (8 x 40 x 15 m each).

The spire splits in two halves and falls forward so the -Z face becomes the road to the
last boss:
  - Outside faces (+X on right, -X on left, +Z back, +-Y caps): banded orange sandstone
    matching today's Highdraft spire so the split is a surprise.
  - Split inner face (+X on left half, -X on right half): fractured torn dark stone laced
    with branching veins of black glass (`strike_glass`, separate material the game lights).
  - Road face (-Z): strictly FLAT across the full 40 m length and 8 m width, NO lip over
    5 cm! An iron ladder and cable clamps are let into it flush (relief <= 4 cm).

Pivot: centre of the box (0, 0, 0), x in [-4, 4], y in [-20, 20], z in [-7.5, 7.5].
Budget: <= 8,000 tris, <= 3 draws per half.

Also writes crown_spire_left_detail1.glb & crown_spire_right_detail1.glb (cable clamp bolts).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_three/crown_spire_halves.py
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, g, hn, mix3, mul3  # noqa: E402
import common  # noqa: E402

W = 8.0
H = 40.0
D = 15.0
HW = W * 0.5
HH = H * 0.5
HD = D * 0.5

# Terracotta-orange horizontal strata matching highdraft_finishes.gd's spire look
C_BAND_A = (0.86, 0.44, 0.22)
C_BAND_B = (0.72, 0.34, 0.18)
C_BAND_C = (0.90, 0.58, 0.32)
C_BAND_DK = (0.48, 0.24, 0.15)
C_TORN_STONE = (0.28, 0.22, 0.20)
C_TORN_SCORCH = (0.14, 0.12, 0.13)
C_LADDER_IRON = (0.36, 0.35, 0.34)
C_STRIKE_HEX = "1a1624"  # black fulgurite glass core (emissive hint so game lights it cleanly)


def _setup_spire_slots():
    w3.setup_w3_slots()
    common.SLOTS["stone"] = {"vc": True, "rough": 0.90, "metal": 0.0}
    common.SLOTS["strike_glass"] = {"color": C_STRIKE_HEX, "emit": 0.65, "rough": 0.12, "metal": 0.15}
    common.SLOTS["cast_bronze"] = {"vc": True, "rough": 0.52, "metal": 0.72}


def _strata_color(y, seed):
    """Horizontal banded orange stone strata across the 40 m spire height."""
    wave = math.sin(y * 0.52 + seed * 0.7) * 0.5 + 0.5
    fine = math.sin(y * 1.90 + seed * 1.3) * 0.5 + 0.5
    if fine > 0.78:
        return C_BAND_C
    if wave > 0.66:
        return C_BAND_A
    if wave < 0.24:
        return C_BAND_DK
    return mix3(C_BAND_B, C_BAND_A, wave)


def _build_half_mesh(part, inner_sign_x, seed):
    """Closed manifold 8 x 40 x 15 m spire half.
    - `-Z` face (z = -7.50 m) is strictly FLAT (no lip over 5 cm!).
    - Inner face (`x = inner_sign_x * 4.0`) has torn rocky relief (still inside x in [-4, +4]!).
    - Outer strata faces keep gentle vertical weathering offsets.
    """
    ny = 16
    nz = 6
    nx = 4
    ys = [-HH + H * j / float(ny) for j in range(ny + 1)]
    zs = [-HD + D * k / float(nz) for k in range(nz + 1)]
    xs = [-HW + W * i / float(nx) for i in range(nx + 1)]

    def _x_at(i, j, k):
        x = xs[i]
        # Inner split face gets jagged torn stone relief, strictly recessed INWARD (never exceeds +-HW!)
        is_inner = (inner_sign_x > 0 and i == nx) or (inner_sign_x < 0 and i == 0)
        if is_inner and 0 < k < nz and 0 < j < ny:
            n = hn(seed, i, j, k)
            # Keep edge at z = -HD (k=0, the road edge!) razor clean with 0 relief!
            edge_taper = min(1.0, k / 1.5)
            x -= inner_sign_x * (0.18 + 0.85 * n) * edge_taper
        elif not is_inner and (i == 0 or i == nx) and 0 < k < nz:
            # Subtle natural stepped sandstone ledge on outside vertical wall
            step = (hn(seed + 7, j, 0) - 0.5) * 0.22
            x += (-inner_sign_x) * min(0.0, step)
        return x

    def _z_at(i, j, k):
        z = zs[k]
        # -Z face (k == 0) is strictly FLAT road surface at z = -7.50 m!
        if k == nz and 0 < j < ny:
            # Back +Z face gets gentle natural banding relief tucked inside +HD
            z -= hn(seed + 13, j, i) * 0.28
        return z

    # Allocate boundary vertices on a 3D surface grid dictionary
    vgrid = {}
    def get_v(i, j, k):
        key = (i, j, k)
        if key not in vgrid:
            vgrid[key] = part.bm.verts.new(Vector(g(_x_at(i, j, k), ys[j], _z_at(i, j, k))))
        return vgrid[key]

    def paint_quad(a, b, c, d, color):
        f = part.bm.faces.new((a, b, c, d))
        part.paint([f], "stone", color)

    # Front (-Z, road!) & Back (+Z)
    for j in range(ny):
        ym = 0.5 * (ys[j] + ys[j + 1])
        col_out = _strata_color(ym, seed)
        for i in range(nx):
            # -Z flat road face (slight weathered ash-orange striping down the road!)
            road_col = mix3(col_out, w3.C_DECK, 0.26)
            paint_quad(get_v(i, j, 0), get_v(i + 1, j, 0), get_v(i + 1, j + 1, 0), get_v(i, j + 1, 0), road_col)
            # +Z back face
            paint_quad(get_v(i + 1, j, nz), get_v(i, j, nz), get_v(i, j + 1, nz), get_v(i + 1, j + 1, nz), col_out)

    # Left (-X) & Right (+X) faces
    for j in range(ny):
        ym = 0.5 * (ys[j] + ys[j + 1])
        col_out = _strata_color(ym, seed)
        for k in range(nz):
            l_col = (mix3(C_TORN_STONE, C_TORN_SCORCH, hn(seed + 29, j, k)) if inner_sign_x < 0 else col_out)
            r_col = (mix3(C_TORN_STONE, C_TORN_SCORCH, hn(seed + 29, j, k)) if inner_sign_x > 0 else col_out)
            paint_quad(get_v(0, j, k + 1), get_v(0, j, k), get_v(0, j + 1, k), get_v(0, j + 1, k + 1), l_col)
            paint_quad(get_v(nx, j, k), get_v(nx, j, k + 1), get_v(nx, j + 1, k + 1), get_v(nx, j + 1, k), r_col)

    # Bottom (-Y) & Top (+Y) caps
    for i in range(nx):
        for k in range(nz):
            paint_quad(get_v(i, 0, k + 1), get_v(i + 1, 0, k + 1), get_v(i + 1, 0, k), get_v(i, 0, k), C_BAND_DK)
            paint_quad(get_v(i, ny, k), get_v(i + 1, ny, k), get_v(i + 1, ny, k + 1), get_v(i, ny, k + 1), C_BAND_C)


def _add_strike_glass_veins(part, inner_sign_x, seed):
    """Branching black-glass fulgurite lightning veins embedded in the split inner face."""
    # Main jagged vertical trunk vein running down the torn face (x ~ inner_sign_x * 3.72..3.94)
    x_base = inner_sign_x * (HW - 0.16)
    segs = 18
    pts = []
    for s in range(segs + 1):
        t = s / float(segs)
        y = -17.5 + t * 35.0
        z = (hn(seed + 51, s) - 0.5) * 6.2 + math.sin(t * 9.0 + seed) * 1.4
        z = max(-5.6, min(5.8, z))
        # Stay slightly proud of torn inner recesses so the fulgurite vein runs continuously top to bottom
        pts.append((x_base - inner_sign_x * 0.14, y, z))

    for i in range(len(pts) - 1):
        w_v = 0.62 if i % 4 == 0 else 0.42
        gbeam(part, "strike_glass", pts[i], pts[i + 1], w_v, (0.14, 0.12, 0.20), h=0.95)
        # Branching fork veins every 3rd segment reaching outward across the split face
        if i % 3 == 1 and 1 <= i <= len(pts) - 3:
            p0 = pts[i]
            dir_z = 1.0 if (i + seed) % 2 == 0 else -1.0
            p_mid = (p0[0], p0[1] + 2.2, max(-6.0, min(6.2, p0[2] + dir_z * 2.8)))
            p_end = (p0[0], p0[1] + 4.0, max(-6.2, min(6.4, p0[2] + dir_z * 4.6)))
            gbeam(part, "strike_glass", p0, p_mid, 0.28, (0.18, 0.14, 0.28), h=0.82)
            gbeam(part, "strike_glass", p_mid, p_end, 0.18, (0.16, 0.12, 0.24), h=0.72)


def _add_flush_road_ladder(part, seed):
    """Iron ladder and cable clamps let into the -Z road face FLUSH (relief <= 4 cm!)."""
    # Embedded from z = -7.42 (inside stone) out to z = -7.50 (strictly flush; <= 5 cm lip!)
    z_mid = -HD + 0.04   # total depth 0.12 -> protrudes only 0.02 m (2 cm!) past z=-7.50!
    z_d = 0.12
    # Two vertical steel ladder rails running down the middle of the road (x = +-0.48 m)
    for sx in (-0.48, 0.48):
        cbox(part, "cast_bronze", (0.12, 38.6, z_d), (sx, 0.0, z_mid), C_LADDER_IRON, ch=0.01)
    # Rungs every 1.6 m (23 rungs — strong leading line down the middle of the fallen road!)
    for k in range(23):
        ry = -17.6 + k * 1.6
        cbox(part, "cast_bronze", (1.06, 0.10, z_d - 0.01), (0.0, ry, z_mid + 0.005),
             C_LADDER_IRON if k % 2 else w3.C_BRONZE_DK, ch=0.008)
    # Cable clamp bars beside the ladder (x = +1.35 and -1.35 m), flush <= 3 cm!
    clamp_x = 1.45 if seed == 1 else -1.45
    cbox(part, "cast_bronze", (0.18, 38.0, z_d - 0.01), (clamp_x, 0.0, z_mid + 0.005), w3.C_BRONZE_DK, ch=0.01)
    for k in range(10):
        cy = -16.2 + k * 3.6
        cbox(part, "cast_bronze", (0.58, 0.28, z_d), (clamp_x, cy, z_mid), w3.C_BRONZE, ch=0.01)


def build_half(name, inner_sign_x, seed):
    _setup_spire_slots()
    root = common.empty(name)
    body = Part("Spire")
    _build_half_mesh(body, inner_sign_x, seed)
    _add_strike_glass_veins(body, inner_sign_x, seed)
    _add_flush_road_ladder(body, seed)

    # Keep flat road face (-Z) clean, weather outer/inner stone mildly
    w3.finish_pivot(body, (0.0, 0.0, 0.0), parent=root, weather=False)
    w3.export_w3(root, name, max_tris=8000, max_draws=3)


def build_detail1(name, inner_sign_x, seed):
    """Close-up cable clamp bolts & scorched anchor lugs embedded flush in the -Z face."""
    _setup_spire_slots()
    root = common.empty(name + "_detail1")
    det = Part("Detail")
    clamp_x = 1.45 if seed == 1 else -1.45
    for k in range(10):
        cy = -16.2 + k * 3.6
        for sx in (-0.18, 0.18):
            cbox(det, "cast_bronze", (0.09, 0.09, 0.08), (clamp_x + sx, cy, -HD + 0.01), w3.C_BRONZE_LT, ch=0.008)
    w3.finish_pivot(det, (0.0, 0.0, 0.0), parent=root, weather=False)
    w3.export_w3(root, name + "_detail1", max_tris=4000, max_draws=1)


if __name__ == "__main__":
    # Left half: split face points +X. Right half: split face points -X.
    build_half("crown_spire_left", +1.0, seed=1)
    build_detail1("crown_spire_left", +1.0, seed=1)
    build_half("crown_spire_right", -1.0, seed=2)
    build_detail1("crown_spire_right", -1.0, seed=2)
