"""Builds liner_wasteway_chute_detail1.glb: poured-concrete roll-over coping with
evenly spaced riveted iron joint plates and seven distinct broken-out bays with
bent rusted rebar along both outer rims of wasteway_chute (park_flume).

Rules honored:
- Nothing inside the rolling surface (all coping starts at |lx| >= hw = 15.0 m).
- Gentle bevelled inner slope (1:3.6 ramp over 1.15 m, no vertical trip lip).
- No timber bumper rails (pure concrete + sluice_iron).
- Conformed directly to assets/park/park_flume/ground.bin via flume_works.Row.
- Existing World 1 PBR slots only: dam_concrete and sluice_iron (2 draws, no -col).
- Detail class budget: <= 4,000 triangles, <= 8,000 vertices, <= 2 draws.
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

CONC_LT = "d6ceba"
CONC_MID = "bab098"
CONC_DK = "888070"
CONC_CHIP = "e4dcc8"
IRON_GG = "849688"
IRON_RUST = "9e5238"
IRON_DK = "5a4c42"

BAY_LEN = 10.0
N_BAYS = 21  # 210 m inside the 214 m chute (lz = -105 .. +105)
Z_START = -105.0
SEAM_HALF = 0.11

# 5-point cross-section offsets from outer rim hw = 15.0 m (outward positive).
# Smooth 1:3.6 inner bevel so a rolling ball climbs straight over with zero trip lip.
PROF_INTACT = [
    (-0.35, 0.05),   # inner toe flush with concrete liner slope (no trip lip)
    (1.05, 0.68),    # smooth roll-over bevel crest clearly proud of liner (0.25 m)
    (2.35, 0.72),    # broad thick poured concrete coping cap
    (2.50, -0.82),   # deep outer apron buried in soil
    (-0.35, -0.72),  # inner buried footing
]

PROF_LOW = [
    (-0.35, 0.04),
    (0.95, 0.22),
    (2.22, 0.24),
    (2.38, -0.82),
    (-0.35, -0.72),
]

# Seven distinct damage patterns, never repeated consecutively on either rim.
# (side, bay_idx): pattern_name
BREAKS = {
    (-1, 3): "corner_spall",
    (1, 5): "mid_bite",
    (-1, 9): "cracked_slump",
    (1, 11): "sheared_joint",
    (-1, 14): "wide_collapse",
    (1, 16): "edge_chip_long",
    (-1, 18): "double_notch",
}


def _hull(s, ra, rb, color):
    n = len(ra)
    faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))] + [
        (i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)
    ]
    s.add([tuple(p) for p in ra] + [tuple(p) for p in rb], faces, color)


def _ring_at(row, side, z, prof, dy_bias=0.0, dx_bias=0.0):
    pts = []
    for dx, dy in prof:
        lx = side * (row.hw + dx + dx_bias)
        g = row.sample(lx, z)[0] - row.g0
        pts.append((lx, g + dy + dy_bias, z))
    return pts


def _bar(s, pts, half, color):
    """Square twisted rebar following a 3D polyline (lean 4-sided prisms)."""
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

        def sq(pt):
            return [
                tuple(pt[k] - u[k] - v[k] for k in range(3)),
                tuple(pt[k] + u[k] - v[k] for k in range(3)),
                tuple(pt[k] + u[k] + v[k] for k in range(3)),
                tuple(pt[k] - u[k] + v[k] for k in range(3)),
            ]

        _hull(s, sq(p0), sq(p1), color)


def _add_segment(s, row, side, za, zb, prof, color, dy_bias=0.0, dx_bias=0.0):
    _hull(s, _ring_at(row, side, za, prof, dy_bias, dx_bias), _ring_at(row, side, zb, prof, dy_bias, dx_bias), color)


def _add_chunk(s, row, side, z0, z1, dx0, dx1, h, tilt_dx=0.0, color=CONC_CHIP):
    """Broken concrete slab/chunk seated solidly in dirt beside a damaged coping bay."""
    lx0 = side * (row.hw + dx0)
    lx1 = side * (row.hw + dx1)
    g0a = row.sample(lx0, z0)[0] - row.g0
    g1a = row.sample(lx1, z0)[0] - row.g0
    g0b = row.sample(lx0, z1)[0] - row.g0
    g1b = row.sample(lx1, z1)[0] - row.g0
    ra = [(lx0, g0a - 0.12, z0), (lx1, g1a - 0.12, z0), (lx1 + side * tilt_dx, g1a + h * 0.72, z0), (lx0, g0a + h, z0)]
    rb = [(lx0, g0b - 0.12, z1), (lx1, g1b - 0.12, z1), (lx1 + side * tilt_dx, g1b + h * 0.55, z1), (lx0, g0b + h * 0.85, z1)]
    _hull(s, ra, rb, color)


def _pt_on_ground(row, side, dx, z, dy):
    lx = side * (row.hw + dx)
    return (lx, row.sample(lx, z)[0] - row.g0 + dy, z)


def build_concrete(row):
    def fn(s):
        for side in (-1, 1):
            for bi in range(N_BAYS):
                za = Z_START + bi * BAY_LEN + SEAM_HALF
                zb = Z_START + (bi + 1) * BAY_LEN - SEAM_HALF
                col = tone(CONC_LT, CONC_MID, bi * 3 + (1 if side > 0 else 0), 0.42)
                pat = BREAKS.get((side, bi))
                if pat is None:
                    _add_segment(s, row, side, za, zb, PROF_INTACT, col)
                elif pat == "corner_spall":
                    _add_segment(s, row, side, za, za + 6.9, PROF_INTACT, col)
                    _add_segment(s, row, side, za + 6.9, zb, PROF_LOW, CONC_CHIP)
                    _add_chunk(s, row, side, za + 7.2, za + 9.2, 2.0, 3.05, 0.24, tilt_dx=0.14, color=CONC_MID)
                elif pat == "mid_bite":
                    _add_segment(s, row, side, za, za + 3.1, PROF_INTACT, col)
                    _add_segment(s, row, side, za + 3.1, za + 6.5, PROF_LOW, CONC_CHIP)
                    _add_segment(s, row, side, za + 6.5, zb, PROF_INTACT, col)
                    _add_chunk(s, row, side, za + 3.6, za + 5.7, 2.1, 3.25, 0.26, tilt_dx=0.18, color=CONC_LT)
                    _add_chunk(s, row, side, za + 4.4, za + 6.1, 1.35, 2.15, 0.20, tilt_dx=0.08, color=CONC_CHIP)
                elif pat == "cracked_slump":
                    _add_segment(s, row, side, za, za + 5.6, PROF_INTACT, col)
                    _add_segment(s, row, side, za + 5.75, zb, PROF_INTACT, CONC_DK, dy_bias=-0.16, dx_bias=0.14)
                    _add_chunk(s, row, side, za + 5.2, za + 6.2, 1.65, 2.65, 0.18, color=CONC_CHIP)
                elif pat == "sheared_joint":
                    _add_segment(s, row, side, za, za + 2.4, PROF_LOW, CONC_CHIP)
                    _add_segment(s, row, side, za + 2.4, zb, PROF_INTACT, col)
                    _add_chunk(s, row, side, za + 0.5, za + 2.2, 2.15, 3.15, 0.23, tilt_dx=0.16, color=CONC_MID)
                elif pat == "wide_collapse":
                    _add_segment(s, row, side, za, za + 2.6, PROF_INTACT, col)
                    _add_segment(s, row, side, za + 2.6, za + 7.2, PROF_LOW, CONC_CHIP)
                    _add_segment(s, row, side, za + 7.2, zb, PROF_INTACT, col)
                    _add_chunk(s, row, side, za + 3.0, za + 5.4, 2.2, 3.55, 0.28, tilt_dx=0.22, color=CONC_LT)
                    _add_chunk(s, row, side, za + 5.2, za + 6.9, 2.05, 3.05, 0.22, tilt_dx=0.12, color=CONC_DK)
                elif pat == "edge_chip_long":
                    _add_segment(s, row, side, za, za + 2.1, PROF_INTACT, col)
                    _add_segment(s, row, side, za + 2.1, za + 4.3, PROF_LOW, CONC_CHIP)
                    _add_segment(s, row, side, za + 4.3, za + 6.4, PROF_INTACT, col)
                    _add_segment(s, row, side, za + 6.4, za + 8.0, PROF_LOW, CONC_CHIP)
                    _add_segment(s, row, side, za + 8.0, zb, PROF_INTACT, col)
                    _add_chunk(s, row, side, za + 2.3, za + 3.9, 2.05, 2.85, 0.20, color=CONC_MID)
                elif pat == "double_notch":
                    _add_segment(s, row, side, za, za + 1.8, PROF_INTACT, col)
                    _add_segment(s, row, side, za + 1.8, za + 3.5, PROF_LOW, CONC_CHIP)
                    _add_segment(s, row, side, za + 3.5, za + 6.2, PROF_INTACT, col)
                    _add_segment(s, row, side, za + 6.2, za + 8.2, PROF_LOW, CONC_CHIP)
                    _add_segment(s, row, side, za + 8.2, zb, PROF_INTACT, col)
                    _add_chunk(s, row, side, za + 6.4, za + 8.0, 2.15, 3.05, 0.22, tilt_dx=0.14, color=CONC_CHIP)
    return fn


def _add_joint_plate(s, row, side, zc, tilted=False):
    """Heavy riveted iron expansion-joint strap wrapping down the inner bevel so riders read the 10 m rhythm."""
    hw_p = 0.42
    lift = 0.068
    col = IRON_RUST if tilted else tone(IRON_GG, IRON_DK, int(round(zc)), 0.38)
    z0, z1 = zc - hw_p, zc + hw_p
    t0 = 0.24 if tilted else 0.0
    t1 = 0.06 if tilted else 0.0
    pts_a = [(0.12, 0.26), (1.05, 0.68), (2.35, 0.72), (2.42, 0.42)]
    ra = [_pt_on_ground(row, side, dx, z0, dy + (t0 if j >= 2 else 0.0)) for j, (dx, dy) in enumerate(pts_a)]
    ra += [_pt_on_ground(row, side, dx, z0, dy + lift + (t0 if j >= 2 else 0.0)) for j, (dx, dy) in reversed(list(enumerate(pts_a)))]
    rb = [_pt_on_ground(row, side, dx, z1, dy + (t1 if j >= 2 else 0.0)) for j, (dx, dy) in enumerate(pts_a)]
    rb += [_pt_on_ground(row, side, dx, z1, dy + lift + (t1 if j >= 2 else 0.0)) for j, (dx, dy) in reversed(list(enumerate(pts_a)))]
    _hull(s, ra, rb, col)


def build_iron(row):
    def fn(s):
        # 1. Evenly spaced expansion-joint iron plates every 10 m on both rims (22 per side)
        for side in (-1, 1):
            for bi in range(N_BAYS + 1):
                zc = Z_START + bi * BAY_LEN
                tilted = (side == 1 and bi == 11)
                _add_joint_plate(s, row, side, zc, tilted=tilted)

        # 2. Bent rusted rebar rods strictly outside rolling surface (|lx| >= hw + 0.55 m, max y + 0.84 m)
        for (side, bi), pat in BREAKS.items():
            za = Z_START + bi * BAY_LEN + SEAM_HALF
            if pat == "corner_spall":
                for k, dx in enumerate((0.95, 1.45, 1.95)):
                    _bar(s, [
                        _pt_on_ground(row, side, dx, za + 6.75, 0.58 - k * 0.04),
                        _pt_on_ground(row, side, dx + 0.22 * (k - 0.5), za + 7.9, 0.72 - k * 0.10),
                        _pt_on_ground(row, side, dx + 0.45, za + 8.85, 0.32),
                    ], 0.040, IRON_RUST if k % 2 == 0 else IRON_DK)
            elif pat == "mid_bite":
                for k, (dx, lift_m, bend) in enumerate(((1.05, 0.76, 0.18), (1.42, 0.44, -0.15), (1.78, 0.80, 0.32), (2.02, 0.42, 0.42))):
                    _bar(s, [
                        _pt_on_ground(row, side, dx, za + 2.95, 0.56),
                        _pt_on_ground(row, side, dx + bend, za + 4.8, lift_m),
                        _pt_on_ground(row, side, dx, za + 6.65, 0.56),
                    ], 0.040, IRON_RUST if k < 2 else IRON_GG)
            elif pat == "cracked_slump":
                for k, dx in enumerate((1.05, 1.55, 2.00)):
                    _bar(s, [
                        _pt_on_ground(row, side, dx, za + 5.2, 0.60),
                        _pt_on_ground(row, side, dx + 0.08, za + 5.68, 0.52),
                        _pt_on_ground(row, side, dx + 0.16, za + 6.1, 0.34),
                    ], 0.038, IRON_RUST)
            elif pat == "sheared_joint":
                for k, dx in enumerate((1.0, 1.48, 1.98)):
                    _bar(s, [
                        _pt_on_ground(row, side, dx, za + 2.6, 0.58),
                        _pt_on_ground(row, side, dx + 0.25, za + 1.35, 0.76 - k * 0.10),
                        _pt_on_ground(row, side, dx + 0.55, za + 0.25, 0.30),
                    ], 0.040, IRON_RUST if k != 1 else IRON_DK)
            elif pat == "wide_collapse":
                for k, dx in enumerate((0.90, 1.25, 1.60, 1.95, 2.15)):
                    ang = -0.35 + k * 0.22
                    _bar(s, [
                        _pt_on_ground(row, side, dx, za + 2.45, 0.58),
                        _pt_on_ground(row, side, dx + 0.25 + ang * 0.4, za + 3.9, 0.82 - (k % 2) * 0.30),
                        _pt_on_ground(row, side, dx + 0.55 + ang * 0.6, za + 5.1, 0.28 + (k % 3) * 0.10),
                    ], 0.040, IRON_RUST if k % 2 == 0 else IRON_DK)
                for k, dx in enumerate((1.15, 1.75)):
                    _bar(s, [
                        _pt_on_ground(row, side, dx, za + 7.35, 0.58),
                        _pt_on_ground(row, side, dx + 0.28, za + 6.3, 0.68 - k * 0.12),
                        _pt_on_ground(row, side, dx + 0.52, za + 5.7, 0.34),
                    ], 0.040, IRON_RUST)
            elif pat == "edge_chip_long":
                for k, z_mid in enumerate((za + 3.2, za + 7.2)):
                    for j, dx in enumerate((1.05, 1.58, 1.95)):
                        _bar(s, [
                            _pt_on_ground(row, side, dx, z_mid - 1.15, 0.56),
                            _pt_on_ground(row, side, dx + 0.14 * (j + 1), z_mid, 0.72 - j * 0.10),
                            _pt_on_ground(row, side, dx, z_mid + 1.15, 0.56),
                        ], 0.036, IRON_RUST if (k + j) % 2 == 0 else IRON_GG)
            elif pat == "double_notch":
                for k, (zs, ze) in enumerate(((za + 1.65, za + 3.65), (za + 6.05, za + 8.35))):
                    for j, dx in enumerate((1.12, 1.72)):
                        _bar(s, [
                            _pt_on_ground(row, side, dx, zs, 0.58),
                            _pt_on_ground(row, side, dx + 0.22, 0.5 * (zs + ze), 0.76 - j * 0.14),
                            _pt_on_ground(row, side, dx + 0.08, ze, 0.56),
                        ], 0.038, IRON_RUST if k == 0 else IRON_DK)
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
