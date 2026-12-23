"""Builds liner_wasteway_chute_detail1.glb (v2): poured-concrete roll-over coping with
varied chamfered bays, thin bolted steel expansion-joint plates, right-rim gap where the
sand bank rises above the chute (with broken ends on both sides), and distinct broken-out
bays with thin dark rusty-brown bent rebar.

Rules honored:
- Nothing inside the rolling surface (toe starts flush at dx = -0.35 m outside liner edge).
- Smooth roll-over inner bevel (no vertical lip that trips or stops a ball).
- No timber bumper rails (concrete + sluice_iron only).
- Dark rusty-brown rebar 3.6-4.8 cm thick (never bright orange-red danger hue).
- Thin 2.2 cm steel joint plates (~0.58 m wide) with 4 proud bolt heads each.
- Right rim omits coping across lz = -45..+45 m (bays 6..14) where the outer bank is
  higher/lower than the chute rim, terminating bay 5 and bay 15 with broken ends.
- Conformed to assets/park/park_flume/ground.bin via flume_works.Row.
- Existing World 1 PBR slots only: dam_concrete and sluice_iron (no -col).
- Detail budget: <= 4,000 triangles, <= 8,000 vertices, <= 2 draws.
"""
import hashlib
import json
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import flume_works
from grind import MODELS, gltf_info, tone

CONC_LT = "d2cab6"
CONC_MID = "b4aa92"
CONC_DK = "867e6e"
CONC_CHIP = "e0d8c4"

# Cool dark weathered steel plates + dark rusty-brown rebar (zero danger orange-red).
IRON_PLATE = "4f524c"
IRON_PLATE_DK = "3a3c37"
IRON_BOLT = "8c9088"
REBAR_DK = "3a2920"
REBAR_RUST = "4d3528"

BAY_LEN = 10.0
N_BAYS = 21  # lz = -105 .. +105
Z_START = -105.0
SEAM_HALF = 0.09

# Bays omitted on right rim (+1) where outer sand bank covers/undercuts the chute (lz = -45..+45 m)
OMIT_RIGHT_BAYS = set(range(6, 15))

# Distinct damage patterns across surviving bays (never repeated consecutively on either rim).
BREAKS = {
    (-1, 3): "corner_spall",
    (-1, 9): "cracked_slump",
    (-1, 14): "wide_collapse",
    (-1, 18): "double_notch",
    (1, 2): "mid_bite",
    (1, 5): "broken_end_pos",   # terminates right rim cleanly at lz = -45 m
    (1, 15): "broken_end_neg",  # starts right rim cleanly at lz = +45 m
    (1, 18): "edge_chip_long",
}


def _hash(a, b=0, c=0):
    v = (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
    v = ((v >> 16) ^ v) * 0x45D9F3B
    return ((v >> 16) ^ v) & 0xFFFF


def _bay_bounds(side, bi):
    """Slightly jittered seam positions (bay lengths vary ~9.3..10.7 m) keeping ends clean."""
    def seam(k):
        if k <= 0 or k >= N_BAYS:
            return Z_START + k * BAY_LEN
        jit = ((_hash(side + 3, k, 17) % 100) / 100.0 - 0.5) * 0.68
        return Z_START + k * BAY_LEN + jit
    return seam(bi) + SEAM_HALF, seam(bi + 1) - SEAM_HALF, seam(bi), seam(bi + 1)


def _bay_profile(side, bi, low=False):
    """6-point chamfered concrete coping kept low (0.018..0.030 m) so even dipped bays stay < 0.10 m over ball_bot."""
    h_var = ((_hash(side + 7, bi, 3) % 100) / 100.0 - 0.5) * 0.012
    w_var = ((_hash(side + 7, bi, 9) % 100) / 100.0 - 0.5) * 0.18
    if low:
        return [
            (-0.35, 0.004),
            (0.95, 0.012 + h_var * 0.35),
            (2.15 + w_var * 0.5, 0.014 + h_var * 0.35),
            (2.58, -1.02),
            (-0.35, -0.78),
        ]
    top_y = 0.024 + h_var
    out_x = 2.18 + w_var
    return [
        (-0.35, 0.004),        # inner toe flush with liner slope (zero trip lip)
        (0.96, top_y - 0.008), # smooth bevelled roll-over crest
        (1.24, top_y),         # chamfered inner top edge
        (out_x, top_y),        # slightly varied flat cap width
        (out_x + 0.36, -1.05), # battered outer apron buried deep in soil (no gap/hole)
        (-0.35, -0.78),        # buried inner footing
    ]


def _hull(s, ra, rb, color):
    n = len(ra)
    faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))] + [
        (i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)
    ]
    s.add([tuple(p) for p in ra] + [tuple(p) for p in rb], faces, color)


def _ring_at(row, side, z, prof, dy_bias=0.0, dx_bias=0.0, chip_outer=0.0):
    pts = []
    for j, (dx, dy) in enumerate(prof):
        cx = dx + dx_bias
        cy = dy + dy_bias
        if chip_outer > 0.0 and len(prof) == 6 and j in (2, 3):
            cy -= chip_outer
            if j == 3:
                cx -= chip_outer * 0.6
        lx = side * (row.hw + cx)
        g = row.sample(lx, z)[0] - row.g0
        pts.append((lx, g + cy, z))
    return pts


def _bar(s, pts, half, color):
    """Thin broken dark-rusty rebar (3.6-4.8 cm thick, half=0.018-0.024 m)."""
    for i in range(len(pts) - 1):
        p0, p1 = pts[i], pts[i + 1]
        dx, dy, dz = p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]
        ln = math.sqrt(dx * dx + dy * dy + dz * dz)
        if ln < 1e-4:
            continue
        d = (dx / ln, dy / ln, dz / ln)
        ref = (0.0, 1.0, 0.0) if abs(d[1]) < 0.85 else (1.0, 0.0, 0.0)
        ux = d[1] * ref[2] - d[2] * ref[1]
        uy = d[2] * ref[0] - d[0] * ref[2]
        uz = d[0] * ref[1] - d[1] * ref[0]
        ul = math.sqrt(ux * ux + uy * uy + uz * uz)
        u = (ux / ul * half, uy / ul * half, uz / ul * half)
        vx = d[1] * u[2] - d[2] * u[1]
        vy = d[2] * u[0] - d[0] * u[2]
        vz = d[0] * u[1] - d[1] * u[0]
        vl = math.sqrt(vx * vx + vy * vy + vz * vz)
        v = (vx / vl * half, vy / vl * half, vz / vl * half)

        def sq(pt, sc=1.0):
            return [
                tuple(pt[k] + (sx * u[k] + sy * v[k]) * sc for k in range(3))
                for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))
            ]

        # Slightly tapered snapped tip on the final segment
        end_sc = 0.65 if i == len(pts) - 2 else 1.0
        _hull(s, sq(p0, 1.0), sq(p1, end_sc), color)


def _add_segment(s, row, side, za, zb, prof, color, dy_bias=0.0, dx_bias=0.0, chip_a=0.0, chip_b=0.0):
    _hull(s, _ring_at(row, side, za, prof, dy_bias, dx_bias, chip_a),
          _ring_at(row, side, zb, prof, dy_bias, dx_bias, chip_b), color)


def _add_chunk(s, row, side, z0, z1, dx0, dx1, h, tilt_dx=0.0, color=CONC_CHIP):
    """Broken concrete chunk deeply seated in the ground beside a damaged bay (no gap or hole)."""
    h_low = h * 0.18
    lx0 = side * (row.hw + dx0)
    lx1 = side * (row.hw + dx1)
    g0a = row.sample(lx0, z0)[0] - row.g0
    g1a = row.sample(lx1, z0)[0] - row.g0
    g0b = row.sample(lx0, z1)[0] - row.g0
    g1b = row.sample(lx1, z1)[0] - row.g0
    ra = [(lx0, g0a - 1.35, z0), (lx1, g1a - 1.35, z0), (lx1 + side * tilt_dx, g1a + h_low * 0.45, z0), (lx0, g0a + h_low * 0.85, z0)]
    rb = [(lx0, g0b - 1.35, z1), (lx1, g1b - 1.35, z1), (lx1 + side * tilt_dx, g1b + h_low * 0.35, z1), (lx0, g0b + h_low * 0.72, z1)]
    _hull(s, ra, rb, color)


def _pt_on_ground(row, side, dx, z, dy):
    lx = side * (row.hw + dx)
    return (lx, row.sample(lx, z)[0] - row.g0 + dy, z)


def build_concrete(row):
    def fn(s):
        for side in (-1, 1):
            for bi in range(N_BAYS):
                if side == 1 and bi in OMIT_RIGHT_BAYS:
                    continue
                za, zb, _, _ = _bay_bounds(side, bi)
                prof = _bay_profile(side, bi, low=False)
                prof_low = _bay_profile(side, bi, low=True)
                col = tone(CONC_LT, CONC_MID, bi * 5 + (2 if side > 0 else 0), 0.48)
                pat = BREAKS.get((side, bi))
                # Subtle corner chipping on ~40% of intact bays so blocks are never cookie-cutter boxes
                chip_a = 0.015 if (_hash(side + 11, bi, 2) % 5 == 0) else 0.0
                chip_b = 0.017 if (_hash(side + 11, bi, 5) % 5 == 1) else 0.0
                if pat is None:
                    _add_segment(s, row, side, za, zb, prof, col, chip_a=chip_a, chip_b=chip_b)
                elif pat == "corner_spall":
                    _add_segment(s, row, side, za, za + 6.5, prof, col, chip_a=chip_a, chip_b=0.020)
                    _add_segment(s, row, side, za + 6.5, zb, prof_low, CONC_CHIP)
                    _add_chunk(s, row, side, za + 6.9, za + 8.9, 1.95, 3.05, 0.24, tilt_dx=0.14, color=CONC_MID)
                elif pat == "mid_bite":
                    _add_segment(s, row, side, za, za + 2.9, prof, col, chip_b=0.016)
                    _add_segment(s, row, side, za + 2.9, za + 6.3, prof_low, CONC_CHIP)
                    _add_segment(s, row, side, za + 6.3, zb, prof, col, chip_a=0.015)
                    _add_chunk(s, row, side, za + 3.4, za + 5.6, 2.05, 3.15, 0.25, tilt_dx=0.18, color=CONC_LT)
                elif pat == "cracked_slump":
                    _add_segment(s, row, side, za, za + 5.4, prof, col, chip_b=0.017)
                    _add_segment(s, row, side, za + 5.58, zb, prof, CONC_DK, dy_bias=-0.018, dx_bias=0.12)
                    _add_chunk(s, row, side, za + 5.0, za + 6.0, 1.85, 2.75, 0.18, color=CONC_CHIP)
                elif pat == "wide_collapse":
                    _add_segment(s, row, side, za, za + 2.5, prof, col, chip_b=0.022)
                    _add_segment(s, row, side, za + 2.5, za + 7.1, prof_low, CONC_CHIP)
                    _add_segment(s, row, side, za + 7.1, zb, prof, col, chip_a=0.020)
                    _add_chunk(s, row, side, za + 2.9, za + 5.3, 1.85, 3.25, 0.26, tilt_dx=0.18, color=CONC_LT)
                    _add_chunk(s, row, side, za + 5.2, za + 6.8, 1.75, 2.85, 0.20, tilt_dx=0.12, color=CONC_DK)
                elif pat == "double_notch":
                    _add_segment(s, row, side, za, za + 1.8, prof, col)
                    _add_segment(s, row, side, za + 1.8, za + 3.4, prof_low, CONC_CHIP)
                    _add_segment(s, row, side, za + 3.4, za + 6.2, prof, col, chip_a=0.014, chip_b=0.015)
                    _add_segment(s, row, side, za + 6.2, za + 8.1, prof_low, CONC_CHIP)
                    _add_segment(s, row, side, za + 8.1, zb, prof, col)
                    _add_chunk(s, row, side, za + 6.4, za + 7.9, 1.95, 2.95, 0.22, tilt_dx=0.14, color=CONC_CHIP)
                elif pat == "edge_chip_long":
                    _add_segment(s, row, side, za, za + 2.2, prof, col, chip_b=0.017)
                    _add_segment(s, row, side, za + 2.2, za + 4.8, prof_low, CONC_CHIP)
                    _add_segment(s, row, side, za + 4.8, zb, prof, col, chip_a=0.016)
                    _add_chunk(s, row, side, za + 2.4, za + 4.3, 1.95, 2.95, 0.21, color=CONC_MID)
                elif pat == "broken_end_pos":
                    # Ends right rim cleanly at lz = -45 m before the sand bank rises
                    _add_segment(s, row, side, za, zb - 2.3, prof, col, chip_b=0.024)
                    _add_segment(s, row, side, zb - 2.3, zb, prof_low, CONC_CHIP)
                    _add_chunk(s, row, side, zb - 1.9, zb + 0.5, 1.55, 2.75, 0.22, tilt_dx=0.16, color=CONC_CHIP)
                elif pat == "broken_end_neg":
                    # Restarts right rim cleanly at lz = +45 m after the sand bank drops back flat
                    _add_segment(s, row, side, za, za + 2.5, prof_low, CONC_CHIP)
                    _add_segment(s, row, side, za + 2.5, zb, prof, col, chip_a=0.024)
                    _add_chunk(s, row, side, za - 0.5, za + 2.0, 1.65, 2.85, 0.24, tilt_dx=0.16, color=CONC_MID)
    return fn


def _add_bolt(s, center, side, half=0.032, h=0.005):
    """4-sided pyramid bolt head (4 tris) kept flush (< 0.10 m total above ball_bot at all bays)."""
    x, y, z = center
    base = [
        (x - half, y - 0.003, z - half),
        (x + half, y - 0.003, z - half),
        (x + half, y - 0.003, z + half),
        (x - half, y - 0.003, z + half),
    ]
    tip = (x, y + h, z)
    s.add(base + [tip], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], IRON_BOLT)


def _seam_top_y(side, k):
    """Match plate height cleanly to the adjacent surviving bay tops (no air gap or burial)."""
    ys = []
    for bi in (k - 1, k):
        if 0 <= bi < N_BAYS and not (side == 1 and bi in OMIT_RIGHT_BAYS):
            ys.append(_bay_profile(side, bi, low=False)[2][1])
    return max(ys) if ys else 0.024


def _add_joint_plate(s, row, side, k, zc):
    """Thin (0.8 cm proud), narrow (0.58 m) weathered dark-steel expansion plate with 4 visible bolt heads."""
    hw_p = 0.29  # 0.58 m total width along chute
    lift = 0.008 # 0.8 cm proud steel plate seated into the low cap (total <= 0.043 m above ground.bin)
    top_y = _seam_top_y(side, k)
    col = tone(IRON_PLATE, IRON_PLATE_DK, int(round(zc)), 0.35)
    z0, z1 = zc - hw_p, zc + hw_p
    pts_a = [(0.16, 0.008), (0.96, top_y - 0.008), (1.24, top_y), (2.14, top_y)]
    ra = [_pt_on_ground(row, side, dx, z0, dy - 0.012) for dx, dy in pts_a]
    ra += [_pt_on_ground(row, side, dx, z0, dy + lift) for dx, dy in reversed(pts_a)]
    rb = [_pt_on_ground(row, side, dx, z1, dy - 0.012) for dx, dy in pts_a]
    rb += [_pt_on_ground(row, side, dx, z1, dy + lift) for dx, dy in reversed(pts_a)]
    _hull(s, ra, rb, col)
    # 4 proud bolt heads: 2 near inner bevel crest, 2 near outer cap edge
    for dx, dy in ((1.38, top_y + lift), (1.98, top_y + lift)):
        for dz in (-0.16, 0.16):
            _add_bolt(s, _pt_on_ground(row, side, dx, zc + dz, dy), side)


def _ry(y_old):
    """Map legacy rebar heights (0.22..0.76 m) onto low flush coping heights (0.012..0.040 m)."""
    return 0.012 + (y_old - 0.22) * (0.028 / 0.54)


def _rb_pt(row, side, dx, z, y_old):
    return _pt_on_ground(row, side, dx, z, _ry(y_old))


def build_iron(row):
    def fn(s):
        # 1. Evenly spaced thin bolted iron joint plates on surviving seams
        for side in (-1, 1):
            for k in range(N_BAYS + 1):
                if side == 1 and 6 <= k <= 15:
                    continue  # no joint plates inside the omitted sand-bank gap
                # Compute seam Z matching _bay_bounds
                if k <= 0 or k >= N_BAYS:
                    zc = Z_START + k * BAY_LEN
                else:
                    zc = Z_START + k * BAY_LEN + ((_hash(side + 3, k, 17) % 100) / 100.0 - 0.5) * 0.68
                _add_joint_plate(s, row, side, k, zc)

        # 2. Thin dark rusty-brown bent rebar rods (3.6-4.8 cm thick), uneven with broken ends, kept low (< 0.10 m)
        for (side, bi), pat in BREAKS.items():
            za, zb, _, _ = _bay_bounds(side, bi)
            if pat == "corner_spall":
                for k, (dx, bend, drop, th) in enumerate(((0.98, 0.18, 0.34, 0.019), (1.42, -0.22, 0.22, 0.018), (1.88, 0.31, 0.42, 0.020))):
                    _bar(s, [
                        _rb_pt(row, side, dx, za + 6.35, 0.56 - k * 0.05),
                        _rb_pt(row, side, dx + bend * 0.6, za + 7.25, 0.64 - k * 0.08),
                        _rb_pt(row, side, dx + bend, za + 8.05 + k * 0.25, drop),
                    ], th, REBAR_RUST if k % 2 == 0 else REBAR_DK)
            elif pat == "mid_bite":
                for k, (dx, mid_y, bend, th) in enumerate(((1.02, 0.72, 0.14, 0.019), (1.48, 0.42, -0.18, 0.020), (1.86, 0.76, 0.24, 0.018))):
                    _bar(s, [
                        _rb_pt(row, side, dx, za + 2.75, 0.55),
                        _rb_pt(row, side, dx + bend, za + 4.45 + (k - 1) * 0.22, mid_y),
                        _rb_pt(row, side, dx - bend * 0.3, za + 6.45, 0.54),
                    ], th, REBAR_DK if k == 1 else REBAR_RUST)
            elif pat == "cracked_slump":
                for k, (dx, th) in enumerate(((1.08, 0.018), (1.58, 0.019), (1.96, 0.018))):
                    _bar(s, [
                        _rb_pt(row, side, dx, za + 5.15, 0.60),
                        _rb_pt(row, side, dx + 0.09 * (k - 1), za + 5.62, 0.51),
                        _rb_pt(row, side, dx + 0.16, za + 6.02, 0.36),
                    ], th, REBAR_RUST)
            elif pat == "wide_collapse":
                for k, (dx, y_mid, bend, len_z, th) in enumerate((
                    (0.95, 0.76, -0.12, 2.0, 0.019),
                    (1.32, 0.48, 0.24, 2.7, 0.019),
                    (1.66, 0.66, -0.20, 1.5, 0.018),
                    (1.98, 0.42, 0.32, 2.3, 0.020),
                )):
                    _bar(s, [
                        _rb_pt(row, side, dx, za + 2.35, 0.56),
                        _rb_pt(row, side, dx + bend * 0.5, za + 2.35 + len_z * 0.55, y_mid),
                        _rb_pt(row, side, dx + bend, za + 2.35 + len_z, 0.26 + (k % 2) * 0.14),
                    ], th, REBAR_RUST if k % 2 == 0 else REBAR_DK)
                for k, (dx, th) in enumerate(((1.18, 0.019), (1.76, 0.018))):
                    _bar(s, [
                        _rb_pt(row, side, dx, za + 7.25, 0.56),
                        _rb_pt(row, side, dx + 0.22, za + 6.45, 0.62 - k * 0.14),
                        _rb_pt(row, side, dx + 0.40, za + 5.85, 0.34),
                    ], th, REBAR_DK)
            elif pat == "double_notch":
                for k, (zs, ze) in enumerate(((za + 1.65, za + 3.55), (za + 6.05, za + 8.25))):
                    for j, (dx, th) in enumerate(((1.12, 0.019), (1.72, 0.018))):
                        _bar(s, [
                            _rb_pt(row, side, dx, zs, 0.56),
                            _rb_pt(row, side, dx + 0.18 * (j + 1), 0.5 * (zs + ze), 0.68 - j * 0.14),
                            _rb_pt(row, side, dx + 0.06, ze, 0.54),
                        ], th, REBAR_RUST if (k + j) % 2 == 0 else REBAR_DK)
            elif pat == "edge_chip_long":
                for j, (dx, th) in enumerate(((1.05, 0.018), (1.58, 0.019), (1.96, 0.018))):
                    _bar(s, [
                        _rb_pt(row, side, dx, za + 2.05, 0.56),
                        _rb_pt(row, side, dx + 0.16 * (j - 1), za + 3.45, 0.68 - j * 0.09),
                        _rb_pt(row, side, dx, za + 4.95, 0.54),
                    ], th, REBAR_DK if j == 1 else REBAR_RUST)
            elif pat == "broken_end_pos":
                for k, (dx, off_z, th) in enumerate(((1.02, 1.45, 0.019), (1.48, 2.05, 0.018), (1.92, 1.15, 0.020))):
                    _bar(s, [
                        _rb_pt(row, side, dx, zb - 2.45, 0.56 - k * 0.05),
                        _rb_pt(row, side, dx + 0.14 * (k - 1), zb - 2.45 + off_z * 0.55, 0.62 - k * 0.10),
                        _rb_pt(row, side, dx + 0.28 * (k - 0.5), zb - 2.45 + off_z, 0.30 + k * 0.06),
                    ], th, REBAR_RUST if k != 1 else REBAR_DK)
            elif pat == "broken_end_neg":
                for k, (dx, off_z, th) in enumerate(((1.05, 1.65, 0.019), (1.52, 1.10, 0.020), (1.96, 1.95, 0.018))):
                    _bar(s, [
                        _rb_pt(row, side, dx, za + 2.65, 0.56 - k * 0.04),
                        _rb_pt(row, side, dx + 0.18 * (k - 1), za + 2.65 - off_z * 0.55, 0.60 - k * 0.10),
                        _rb_pt(row, side, dx - 0.22 * (k - 0.5), za + 2.65 - off_z, 0.28 + k * 0.08),
                    ], th, REBAR_DK if k == 0 else REBAR_RUST)
    return fn


def main():
    out_dir = Path(MODELS)
    row = flume_works.Row("liner_wasteway_chute")
    name = "liner_wasteway_chute_detail1"
    builders = [
        (name + "_concrete", "dam_concrete", build_concrete(row)),
        (name + "_iron", "sluice_iron", build_iron(row)),
    ]
    path = flume_works.export_slotted(name, builders, [], out_dir)
    info = gltf_info(path)
    m = info["metrics"]
    print("WASTEWAY_COPING_EXPORT", json.dumps({
        "file": path.name,
        "triangles": m["triangles"],
        "vertices": m["vertices"],
        "draws": m["draws"],
        "materials": m["materials"],
        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
    }, sort_keys=True))
    assert m["triangles"] <= 4000, f"triangles {m['triangles']} > 4000"
    assert m["vertices"] <= 8000, f"vertices {m['vertices']} > 8000"
    assert m["draws"] <= 2, f"draws {m['draws']} > 2"
    assert not any("-col" in n for n in info["nodes"]), info["nodes"]


if __name__ == "__main__":
    main()
