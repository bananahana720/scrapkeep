"""High-craft 1920s canyon-works rebuilds for the Flume giants (branch t3/look-flume-giants).

  gap_work_deck        Steel deck-truss bridge painted chalky grey-green over old red lead primer,
                       with rust runs below joints, timber plank deck flush with the unchanged wedge
                       collider, pipe rails with hit gaps, and four splayed-leg lattice bents seated
                       on concrete footings sampled directly from park_flume/ground.bin.
  crib_pier_24x28x20   Authentic log-cabin timber crib filled with broken stones: full-length 0.55 m
  crib_wall_60x24x6    bark-stripped weathered-grey logs, 0.17 m open shadow gaps between courses,
                       alternating saddle-notched corners projecting 0.50 m, dark wet waterline at
                       foot, -6 m skirt foundation, 0.5-1.5 m angular stone fill recessed deep behind
                       the logs, and loose stones fallen out at the foot.
  flume_pour_spout     Bleached sun-silvered timber-clad box launder reinforced with faded grey-green
                       steel stiffeners and knee-brace brackets anchored into wall plates at z=0,
                       dark/green wet algae streaks strictly where seams leak, lime drips at lip.

Each piece preserves its exact original collider mesh, node names, origin, size, and rail empties,
and uses the game's existing W1_PBR_SETS material slots (sluice_iron, timber, canal_timber,
canyon_curb) so scanned textures from origin/t3/look-materials drop straight in.
"""
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import dam_dressing
from grind import FLUME, block, stud, strut, tone

# Bridge & ironwork: chalky weathered grey-green over old red lead primer + rust runs (2 stops lighter).
PAINT_GG = "94a698"
PAINT_GG_LT = "aabaa8"
PAINT_GG_DK = "748678"
RED_LEAD = "a85640"
RED_LEAD_DK = "884430"
RUST_RUN = "8e4c30"
CONC_LT = "d0c8b8"
CONC_MID = "b4ab9c"

# Crib logs: bark stripped, sun-bleached silver-grey (bright cool tint offsets warm wood albedo).
LOG_GREY_LT = "ffffff"
LOG_GREY_MID = "e6eaec"
LOG_GREY_DK = "b8beba"
LOG_WET = "7a756c"
LOG_END = "e0dcd0"

# Broken fill stone (0.5-1.5 m angular rock packed tightly behind the 0.20 m log gaps).
STONE_LT = "d2c4aa"
STONE_MID = "9e8e76"
STONE_DK = "5a4e40"
STONE_IRON = "926246"

# Launder side planks: sun-bleached silvered wood, dark/green ONLY at leaks.
PLANK_BLEACH = "ffffff"
PLANK_SUN = "eef2f0"
PLANK_MID = "c8cece"
LEAK_GREEN = "425c36"
LEAK_DARK = "2a3624"
LIME_STREAK = "f2ece0"
LIME_MID = "dad2c0"

# Bridge deck planks.
DECK_DRY = "b09c7e"
DECK_MID = "8e7a5e"
DECK_WET = "524434"

GAP_L, GAP_H, GAP_W = 272.9, 32.0, 24.0
GAP_ROW = {"at": (-215.0, -349.5), "y": 61.0, "yaw_deg": 152.0}
GAP_GROUND_CACHE = None

SPOUT_L = 14.0


def _gap_ground():
    global GAP_GROUND_CACHE
    if GAP_GROUND_CACHE is None:
        gb = Path(__file__).resolve().parents[3] / "assets/park/park_flume/ground.bin"
        GAP_GROUND_CACHE = dam_dressing.Ground(gb)
    return GAP_GROUND_CACHE


def _gap_local_ground(lx, lz):
    g = _gap_ground()
    cx, cz = GAP_ROW["at"]
    cy = GAP_ROW["y"]
    a = math.radians(GAP_ROW["yaw_deg"])
    ax, az = math.sin(a), math.cos(a)
    bx, bz = math.cos(a), -math.sin(a)
    return float(g.h(cx + lz * ax + lx * bx, cz + lz * az + lx * bz)) - cy


def _wy(lz):
    return GAP_H * (0.5 - lz / GAP_L)


def _hull(s, ring_a, ring_b, color):
    n = len(ring_a)
    faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))] + [
        (i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)
    ]
    s.add([tuple(p) for p in ring_a] + [tuple(p) for p in ring_b], faces, color)


def _box_rotated(s, p0, p1, half_u, half_v, color):
    dx, dy, dz = p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]
    ln = math.sqrt(dx * dx + dy * dy + dz * dz)
    if ln < 1e-4:
        return
    d = (dx / ln, dy / ln, dz / ln)
    ref = (0.0, 1.0, 0.0) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0)
    ux = d[1] * ref[2] - d[2] * ref[1]
    uy = d[2] * ref[0] - d[0] * ref[2]
    uz = d[0] * ref[1] - d[1] * ref[0]
    ul = math.sqrt(ux * ux + uy * uy + uz * uz)
    u = (ux / ul * half_u, uy / ul * half_u, uz / ul * half_u)
    vx = d[1] * u[2] - d[2] * u[1]
    vy = d[2] * u[0] - d[0] * u[2]
    vz = d[0] * u[1] - d[1] * u[0]
    vl = math.sqrt(vx * vx + vy * vy + vz * vz)
    v = (vx / vl * half_v, vy / vl * half_v, vz / vl * half_v)

    def ring(pt):
        return [
            tuple(pt[k] - u[k] - v[k] for k in range(3)),
            tuple(pt[k] + u[k] - v[k] for k in range(3)),
            tuple(pt[k] + u[k] + v[k] for k in range(3)),
            tuple(pt[k] - u[k] + v[k] for k in range(3)),
        ]

    _hull(s, ring(p0), ring(p1), color)


def _round_log(s, p0, p1, radius, color, sides=6):
    """Round bark-stripped log with subtle organic taper and axe-cut end caps."""
    dx, dy, dz = p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]
    ln = math.sqrt(dx * dx + dy * dy + dz * dz)
    if ln < 1e-4:
        return
    d = (dx / ln, dy / ln, dz / ln)
    ref = (0.0, 1.0, 0.0) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0)
    ux = d[1] * ref[2] - d[2] * ref[1]
    uy = d[2] * ref[0] - d[0] * ref[2]
    uz = d[0] * ref[1] - d[1] * ref[0]
    ul = math.sqrt(ux * ux + uy * uy + uz * uz)
    u = (ux / ul, uy / ul, uz / ul)
    vx = d[1] * u[2] - d[2] * u[1]
    vy = d[2] * u[0] - d[0] * u[2]
    vz = d[0] * u[1] - d[1] * u[0]
    vl = math.sqrt(vx * vx + vy * vy + vz * vz)
    v = (vx / vl, vy / vl, vz / vl)

    def ring(pt, rad):
        return [
            tuple(pt[k] + (math.cos(math.tau * i / sides) * u[k] + math.sin(math.tau * i / sides) * v[k]) * rad for k in range(3))
            for i in range(sides)
        ]

    _hull(s, ring(p0, radius), ring(p1, radius * 0.96), color)


def _hash(i, j=0, k=0):
    v = (i * 73856093) ^ (j * 19349663) ^ (k * 83492791)
    v = ((v >> 16) ^ v) * 0x45D9F3B
    return ((v >> 16) ^ v) & 0xFFFF


def _boulder(s, cx, cy, cz, rx, ry, rz, seed, color):
    """Angular broken rock (10 verts, 16 tris)."""
    ang = (_hash(seed, 3, 7) % 628) / 100.0

    def jitter(idx, amt=0.26):
        return 1.0 + amt * (((_hash(seed, idx, 11) % 100) / 50.0) - 1.0)

    top = (cx + rx * 0.14 * jitter(0, 1.0), cy + ry * jitter(1, 0.22), cz + rz * 0.14 * jitter(2, 1.0))
    bot = (cx + rx * 0.12 * jitter(3, 1.0), cy - ry * jitter(4, 0.22), cz + rz * 0.12 * jitter(5, 1.0))
    ring_a, ring_b = [], []
    for k in range(4):
        th = ang + math.tau * k / 4.0 + 0.22 * (jitter(10 + k, 1.0) - 1.0)
        j1, j2 = jitter(20 + k, 0.28), jitter(30 + k, 0.26)
        ring_a.append((cx + math.cos(th) * rx * j1, cy - ry * 0.34, cz + math.sin(th) * rz * j1))
        th2 = th + 0.40
        ring_b.append((cx + math.cos(th2) * rx * j2 * 0.90, cy + ry * 0.34, cz + math.sin(th2) * rz * j2 * 0.90))
    verts = [bot, top] + ring_a + ring_b
    faces = []
    for k in range(4):
        kn = (k + 1) % 4
        faces += [(0, 2 + kn, 2 + k), (1, 6 + k, 6 + kn), (2 + k, 2 + kn, 6 + kn, 6 + k)]
    s.add(verts, faces, color)


# ==============================================================================
# 1. GAP WORK DECK — lighter grey-green steel deck-truss over old red lead
# ==============================================================================

TRUSS_X = 10.1
TRUSS_DEPTH = 6.6
BAY_COUNT = 22
BENT_ZS = [-124.0, -84.0, -44.0, -4.0]


def _gap_z_stations(n=BAY_COUNT):
    return [-GAP_L * 0.5 + GAP_L * i / n for i in range(n + 1)]


def _bent_top_y(z):
    return _wy(z) - TRUSS_DEPTH


def _leg_foot_xz(x_sign, z_sign, top_x, top_z, leg_len):
    return top_x + x_sign * 0.135 * leg_len, top_z + z_sign * 0.085 * leg_len


def gap_iron(s):
    zs = _gap_z_stations(BAY_COUNT)
    for sg in (-1.0, 1.0):
        tx = sg * TRUSS_X
        for i in range(BAY_COUNT):
            za, zb = zs[i], zs[i + 1]
            yta, ytb = _wy(za) - 0.52, _wy(zb) - 0.52
            yba, ybb = yta - TRUSS_DEPTH, ytb - TRUSS_DEPTH
            col_c = tone(PAINT_GG_LT if i % 3 else PAINT_GG, PAINT_GG_DK, i + (sg > 0), 0.35)
            col_d = tone(PAINT_GG, RED_LEAD, i * 2 + (sg > 0), 0.28 if i % 3 else 0.62)
            _box_rotated(s, (tx, yta, za), (tx, ytb, zb), 0.34, 0.36, col_c)
            _box_rotated(s, (tx, yba, za), (tx, ybb, zb), 0.38, 0.36, tone(PAINT_GG_DK, RED_LEAD_DK, i, 0.32))
            _box_rotated(s, (tx, yba, za), (tx, yta, za), 0.22, 0.24, col_d)
            if i % 2 == 0:
                _box_rotated(s, (tx, yba, za), (tx, ytb, zb), 0.18, 0.20, tone(PAINT_GG, RED_LEAD, i, 0.25))
            else:
                _box_rotated(s, (tx, yta, za), (tx, ybb, zb), 0.18, 0.20, tone(PAINT_GG, RED_LEAD, i + 1, 0.25))
        ze = zs[-1]
        ye = _wy(ze) - 0.52
        _box_rotated(s, (tx, ye - TRUSS_DEPTH, ze), (tx, ye, ze), 0.28, 0.28, PAINT_GG_DK)

    for i in range(0, BAY_COUNT + 1, 2):
        z = zs[i]
        yt = _wy(z) - 0.52
        yb = yt - TRUSS_DEPTH
        _box_rotated(s, (-TRUSS_X, yt, z), (TRUSS_X, yt, z), 0.22, 0.24, PAINT_GG)
        _box_rotated(s, (-TRUSS_X, yb, z), (TRUSS_X, yb, z), 0.20, 0.20, PAINT_GG_DK)
        if i % 4 == 0:
            _box_rotated(s, (-TRUSS_X, yb, z), (TRUSS_X, yt, z), 0.14, 0.14, RED_LEAD)
            _box_rotated(s, (TRUSS_X, yb, z), (-TRUSS_X, yt, z), 0.14, 0.14, RED_LEAD)

    for sx in (-6.6, -2.2, 2.2, 6.6):
        _box_rotated(s, (sx, _wy(zs[0]) - 0.36, zs[0]), (sx, _wy(zs[-1]) - 0.36, zs[-1]), 0.18, 0.24, PAINT_GG_DK)

    hit_gaps = {(-68.0, -52.0, -1.0), (20.0, 36.0, 1.0)}
    for sg in (-1.0, 1.0):
        rx = sg * 11.72
        for i in range(BAY_COUNT):
            za, zb = zs[i], zs[i + 1]
            zm = 0.5 * (za + zb)
            if any(g0 <= zm <= g1 and gsg == sg for (g0, g1, gsg) in hit_gaps):
                continue
            ya, yb = _wy(za), _wy(zb)
            _box_rotated(s, (rx, ya, za), (rx, ya + 1.05, za), 0.06, 0.06, PAINT_GG_DK)
            _box_rotated(s, (rx, ya + 1.02, za), (rx, yb + 1.02, zb), 0.05, 0.05, PAINT_GG_LT)
            _box_rotated(s, (rx, ya + 0.55, za), (rx, yb + 0.55, zb), 0.04, 0.04, RED_LEAD)

    for bi, bz in enumerate(BENT_ZS):
        y_top = _bent_top_y(bz)
        half_z_top = 2.6
        corners = []
        for sx in (-1.0, 1.0):
            for sz in (-1.0, 1.0):
                top_x = sx * TRUSS_X
                top_z = bz + sz * half_z_top
                est_len = max(6.0, y_top - _gap_local_ground(top_x, top_z))
                fx, fz = _leg_foot_xz(sx, sz, top_x, top_z, est_len)
                leg_len = max(4.0, y_top - _gap_local_ground(fx, fz) + 1.2)
                fx, fz = _leg_foot_xz(sx, sz, top_x, top_z, leg_len)
                g_y = _gap_local_ground(fx, fz)
                foot_top_y = g_y + 1.4
                foot_bot_y = g_y - 2.6
                _box_rotated(s, (top_x, y_top, top_z), (fx, foot_top_y - 0.3, fz), 0.38, 0.38, tone(PAINT_GG, PAINT_GG_DK, bi, 0.3))
                bot_r, top_r = 1.65, 1.12
                hull_b = [(fx - bot_r, foot_bot_y, fz - bot_r), (fx + bot_r, foot_bot_y, fz - bot_r),
                          (fx + bot_r, foot_bot_y, fz + bot_r), (fx - bot_r, foot_bot_y, fz + bot_r)]
                hull_t = [(fx - top_r, foot_top_y, fz - top_r), (fx + top_r, foot_top_y, fz - top_r),
                          (fx + top_r, foot_top_y, fz + top_r), (fx - top_r, foot_top_y, fz + top_r)]
                _hull(s, hull_b, hull_t, tone(CONC_LT, CONC_MID, bi, 0.3))
                corners.append((sx, sz, (top_x, y_top, top_z), (fx, foot_top_y, fz)))

        def pt_at(leg, t):
            p0, p1 = leg[2], leg[3]
            return tuple(p0[k] + (p1[k] - p0[k]) * t for k in range(3))

        avg_h = sum(c[2][1] - c[3][1] for c in corners) / 4.0
        tiers = max(1, min(4, int(round(avg_h / 9.0))))
        pairs = [(corners[0], corners[1]), (corners[2], corners[3]), (corners[0], corners[2]), (corners[1], corners[3])]
        for ti in range(tiers):
            t0, t1 = ti / tiers, (ti + 1) / tiers
            for c0, c1 in pairs:
                a0, b0 = pt_at(c0, t0), pt_at(c1, t0)
                a1, b1 = pt_at(c0, t1), pt_at(c1, t1)
                _box_rotated(s, a1, b1, 0.16, 0.16, PAINT_GG_DK)
                _box_rotated(s, a0, b1, 0.12, 0.12, RED_LEAD if ti == 0 else tone(PAINT_GG, RED_LEAD, ti, 0.45))
                _box_rotated(s, b0, a1, 0.12, 0.12, RED_LEAD if ti == 0 else tone(PAINT_GG, RED_LEAD, ti + 1, 0.45))

    az = 36.0
    ay_top = _wy(az) - 0.5
    ag = _gap_local_ground(0.0, az)
    block(s, -TRUSS_X - 1.5, TRUSS_X + 1.5, min(ag - 2.0, ay_top - 4.0), ay_top + 0.1, az - 2.0, az + 2.0, CONC_LT)


def gap_timber(s):
    n = 48
    half_w = GAP_W * 0.5
    plank_t = 0.28
    for j in range(n):
        za = -GAP_L * 0.5 + GAP_L * j / n
        zb = -GAP_L * 0.5 + GAP_L * (j + 1) / n
        z1 = zb - (0.08 if j % 2 == 1 else 0.0)
        ya, yb = _wy(za), _wy(z1)
        col = tone(DECK_DRY, DECK_MID, j * 3, 0.45)
        ra = [(-half_w, ya - plank_t, za), (half_w, ya - plank_t, za), (half_w, ya, za), (-half_w, ya, za)]
        rb = [(-half_w, yb - plank_t, z1), (half_w, yb - plank_t, z1), (half_w, yb, z1), (-half_w, yb, z1)]
        _hull(s, ra, rb, col)
    for sg in (-1.0, 1.0):
        x0, x1 = sorted((sg * (half_w - 0.6), sg * half_w))
        z0, z1 = -GAP_L * 0.5, GAP_L * 0.5
        y0, y1 = _wy(z0), _wy(z1)
        ra = [(x0, y0 - 0.45, z0), (x1, y0 - 0.45, z0), (x1, y0, z0), (x0, y0, z0)]
        rb = [(x0, y1 - 0.45, z1), (x1, y1 - 0.45, z1), (x1, y1, z1), (x0, y1, z1)]
        _hull(s, ra, rb, DECK_WET)


def gap_d1_iron(s):
    """Red-lead-peeling gusset plates & vertical rust runs dripping down below every joint."""
    zs = _gap_z_stations(BAY_COUNT)
    for sg in (-1.0, 1.0):
        ox = sg * TRUSS_X + sg * 0.38
        for i in range(BAY_COUNT + 1):
            z = zs[i]
            yt = _wy(z) - 0.52
            yb = yt - TRUSS_DEPTH
            block(s, ox - 0.05, ox + 0.05, yt - 0.85, yt + 0.25, z - 0.72, z + 0.72, tone(RED_LEAD, PAINT_GG_DK, i, 0.38))
            block(s, ox - 0.05, ox + 0.05, yb - 0.25, yb + 0.85, z - 0.72, z + 0.72, tone(RED_LEAD_DK, RUST_RUN, i, 0.45))
            # Rust streak running down the post from top gusset
            block(s, ox - 0.06, ox + 0.06, yt - 2.6, yt - 0.85, z - 0.16, z + 0.16, RUST_RUN)
    for i in range(0, BAY_COUNT, 2):
        za, zb = zs[i], zs[i + 2]
        yba, ybb = _wy(za) - 0.52 - TRUSS_DEPTH, _wy(zb) - 0.52 - TRUSS_DEPTH
        _box_rotated(s, (-TRUSS_X, yba, za), (TRUSS_X, ybb, zb), 0.11, 0.11, RED_LEAD_DK)
        _box_rotated(s, (TRUSS_X, yba, za), (-TRUSS_X, ybb, zb), 0.11, 0.11, RED_LEAD_DK)


def gap_d2_iron(s):
    zs = _gap_z_stations(BAY_COUNT)
    for i in range(0, BAY_COUNT + 1, 2):
        z = zs[i]
        yb = _wy(z) - 0.52 - TRUSS_DEPTH
        for sg in (-1.0, 1.0):
            block(s, sg * TRUSS_X - 0.28, sg * TRUSS_X + 0.28, yb - 0.65, yb - 0.34, z - 0.45, z + 0.45, RUST_RUN)
    bz = BENT_ZS[1]
    y_top = _bent_top_y(bz)
    g_y = _gap_local_ground(TRUSS_X, bz)
    for k in range(max(4, int((y_top - g_y) / 1.1))):
        y = g_y + 1.5 + k * 1.1
        if y < y_top:
            t = (y_top - y) / max(1.0, y_top - g_y)
            lx = TRUSS_X + 0.135 * t * (y_top - g_y) + 0.55
            _box_rotated(s, (lx, y, bz - 0.35), (lx, y, bz + 0.35), 0.04, 0.04, RED_LEAD)


def gap_d2_timber(s):
    zs = _gap_z_stations(11)
    for sg in (-1.0, 1.0):
        x0, x1 = sorted((sg * 10.65, sg * 11.15))
        for i in range(len(zs) - 1):
            if i == 3 and sg < 0:
                continue
            za, zb = zs[i] + 0.2, zs[i + 1] - 0.2
            ya, yb = _wy(za), _wy(zb)
            ra = [(x0, ya, za), (x1, ya, za), (x1, ya + 0.016, za), (x0, ya + 0.016, za)]
            rb = [(x0, yb, zb), (x1, yb, zb), (x1, yb + 0.016, zb), (x0, yb + 0.016, zb)]
            _hull(s, ra, rb, tone(DECK_DRY, DECK_WET, i, 0.4))


def gap_far_iron(s):
    zs = _gap_z_stations(12)
    for sg in (-1.0, 1.0):
        tx = sg * TRUSS_X
        for i in range(12):
            za, zb = zs[i], zs[i + 1]
            yta, ytb = _wy(za) - 0.4, _wy(zb) - 0.4
            yba, ybb = yta - TRUSS_DEPTH, ytb - TRUSS_DEPTH
            _box_rotated(s, (tx, yta, za), (tx, ytb, zb), 0.50, 0.50, PAINT_GG)
            _box_rotated(s, (tx, yba, za), (tx, ybb, zb), 0.48, 0.48, PAINT_GG_DK)
            if i % 2 == 0:
                _box_rotated(s, (tx, yba, za), (tx, ytb, zb), 0.28, 0.28, RED_LEAD)
            else:
                _box_rotated(s, (tx, yta, za), (tx, ybb, zb), 0.28, 0.28, RED_LEAD)
    ra = [(-GAP_W * 0.5, _wy(zs[0]) - 0.5, zs[0]), (GAP_W * 0.5, _wy(zs[0]) - 0.5, zs[0]),
          (GAP_W * 0.5, _wy(zs[0]), zs[0]), (-GAP_W * 0.5, _wy(zs[0]), zs[0])]
    rb = [(-GAP_W * 0.5, _wy(zs[-1]) - 0.5, zs[-1]), (GAP_W * 0.5, _wy(zs[-1]) - 0.5, zs[-1]),
          (GAP_W * 0.5, _wy(zs[-1]), zs[-1]), (-GAP_W * 0.5, _wy(zs[-1]), zs[-1])]
    _hull(s, ra, rb, DECK_MID)
    for bz in BENT_ZS:
        y_top = _bent_top_y(bz)
        for sx in (-1.0, 1.0):
            for sz in (-1.0, 1.0):
                top_x, top_z = sx * TRUSS_X, bz + sz * 2.5
                est_len = max(6.0, y_top - _gap_local_ground(top_x, top_z))
                fx, fz = _leg_foot_xz(sx, sz, top_x, top_z, est_len)
                g_y = _gap_local_ground(fx, fz) - 2.0
                _box_rotated(s, (top_x, y_top, top_z), (fx, g_y, fz), 0.52, 0.52, PAINT_GG_DK)


# ==============================================================================
# 2. LOG-CABIN TIMBER CRIBS (crib_pier_24x28x20 AND crib_wall_60x24x6)
# ==============================================================================

def _log_color_pair(y, seed):
    if y < 2.2:
        return (LOG_WET, LOG_GREY_DK)
    if y < 4.8:
        return (LOG_GREY_DK, LOG_WET)
    return (LOG_GREY_LT, LOG_GREY_MID)


def _make_crib_builders(L, H, W, skip_base=6.0):
    hx, hz = W * 0.5, L * 0.5
    # Authentic saddle-notched log-cabin crib:
    # rad=0.28 m (0.56 m dia), single-axis step=0.38 m -> same-axis vertical pitch=0.76 m -> TRUE 0.20 m gap!
    # Crossing X and Z logs interlock by 0.18 m at every corner (real notch!) and project 0.52 m.
    rad = 0.28
    pitch = 0.38
    overhang = 0.52
    n_start = -int(round(skip_base / pitch))
    n_end = int(math.floor((H - 0.55) / pitch))
    is_thin = W <= 8.0
    # Fewer internal ties keeps total tris comfortably under 8,000 while keeping dense perimeter log walls
    z_ties = [(-hz + 0.45) + (L - 0.90) * i / max(1, (3 if L > 40 else 1)) for i in range((4 if L > 40 else 2))]
    x_ties = [-hx + 0.45, hx - 0.45]
    # sides=4 rotated log or sides=5 round bark-stripped log
    log_sides = 4 if L > 40 else 5

    def timber(s):
        for k in range(n_start, n_end + 1):
            yc = k * pitch + rad + 0.04
            if yc + rad > H - 0.32:
                continue
            col_a, col_b = _log_color_pair(yc, k)
            lean_ne = max(0.0, (yc - (H - 6.0)) / 6.0) * 0.18
            if k % 2 == 0:
                for ix, xc in enumerate(x_ties):
                    lean_z = -lean_ne if ix == len(x_ties) - 1 else 0.0
                    _round_log(s, (xc, yc, -hz - overhang + lean_z), (xc, yc, hz + overhang), rad, tone(col_a, col_b, k + ix, 0.35), log_sides)
            else:
                for iz, zc in enumerate(z_ties):
                    is_end = iz in (0, len(z_ties) - 1)
                    lean_x = lean_ne if iz == 0 else 0.0
                    e0 = overhang if is_end else overhang * 0.85
                    e1 = overhang + lean_x if is_end else overhang * 0.85
                    _round_log(s, (-hx - e0, yc, zc), (hx + e1, yc, zc), rad, tone(col_a, LOG_END if is_end else col_b, k + iz, 0.35), log_sides)
        # Flush weathered cap planks across the top (y = H)
        n_planks = max(4, min(14, round(W / 1.6)))
        for i in range(n_planks):
            x0 = -hx + W * i / n_planks + 0.02
            x1 = -hx + W * (i + 1) / n_planks - 0.02
            block(s, x0, x1, H - 0.42, H, -hz, hz, tone(LOG_GREY_LT, LOG_GREY_MID, i, 0.4))

    def stone(s):
        # Rough poured-stone core tucked BEHIND the inner log face (logs centered at hx-0.45, rad 0.28 -> inner face hx-0.73, outer hx-0.17)
        inset = min(0.78, W * 0.24)
        block(s, -hx + inset, hx - inset, -11.5, H - 0.45, -hz + inset, hz - inset, STONE_DK)
        # Angular broken fill stones (0.5 - 1.2 m) sitting STRICTLY BEHIND the logs, only bulging into the 0.20 m gaps!
        seed = 200 + int(L)
        z_step = 3.4 if L <= 30 else 5.8
        y_step = 2.6 if L <= 30 else 4.0
        n_z = max(3, int((L - 2.4) / z_step))
        n_x = max(2, int((W - 2.4) / 3.6))
        y = -1.2
        while y < H - 1.2:
            for sg in (-1.0, 1.0):
                for zi in range(n_z):
                    zc = -hz + 1.4 + (L - 2.8) * zi / max(1, n_z - 1)
                    sz = 0.56 + ((_hash(seed, zi, 3) % 100) / 100.0) * 0.44
                    rx = min(0.46, sz * 0.48)
                    # Outer tip reaches at most hx - 0.42 (safely inside outer log face hx - 0.17, bulging past inner face hx - 0.73!)
                    xc = sg * (hx - 0.90 + (0.06 if (zi % 2 == 0) else 0.0))
                    col = tone(STONE_LT, STONE_IRON if y < 4.5 else STONE_MID, seed, 0.5)
                    _boulder(s, xc, y + ((_hash(seed, 5) % 100) / 200.0 - 0.25), zc, rx, sz * 0.52, sz * 0.95, seed, col)
                    seed += 1
            if not is_thin:
                for sg in (-1.0, 1.0):
                    for xi in range(n_x):
                        xc = -hx + 1.6 + (W - 3.2) * xi / max(1, n_x - 1)
                        sz = 0.56 + ((_hash(seed, xi, 7) % 100) / 100.0) * 0.44
                        rz = min(0.46, sz * 0.48)
                        zc = sg * (hz - 0.90 + (0.06 if (xi % 2 == 0) else 0.0))
                        col = tone(STONE_LT, STONE_MID, seed, 0.5)
                        _boulder(s, xc, y, zc, sz * 0.95, sz * 0.52, rz, seed, col)
                        seed += 1
            y += y_step

        # Loose broken stones (0.55-1.3 m) slumped tightly against the crib foot (physically touching log wall!)
        n_drop_z = 7 if L <= 30 else 10
        for sg in (-1.0, 1.0):
            for i in range(n_drop_z):
                zc = -hz + 1.5 + (L - 3.0) * i / max(1, n_drop_z - 1)
                off = -0.22 + ((_hash(seed, i, 9) % 100) / 100.0) * 0.32
                sz = 0.56 + ((_hash(seed, i, 13) % 100) / 100.0) * 0.58
                _boulder(s, sg * (hx + off), -0.35 + sz * 0.25, zc, sz * 1.15, sz * 0.65, sz * 1.15, seed, tone(STONE_MID, STONE_LT, seed, 0.45))
                seed += 1
        # Sloped-side stone corner footings extending down to y=-11.5 m (no hanging corner!)
        for sx in (-1.0, 1.0):
            for sz_c in (-1.0, 1.0):
                cx, cz = sx * (hx - 0.55), sz_c * (hz - 0.55)
                block(s, cx - 1.1, cx + 1.1, -11.5, -skip_base + 0.5, cz - 1.1, cz + 1.1, STONE_DK)

    def d1_iron(s):
        for k in range(2, n_end, 4):
            y = k * pitch + rad
            for sx in (-1.0, 1.0):
                for sz in (-1.0, 1.0):
                    cx, cz = sx * (hx - 0.45), sz * (hz - 0.45)
                    block(s, cx - 0.12, cx + 0.12, y - 0.1, y + 0.55, sz * (hz + 0.46) - 0.04, sz * (hz + 0.46) + 0.04, PAINT_GG_DK)
                    block(s, sx * (hx + 0.46) - 0.04, sx * (hx + 0.46) + 0.04, y - 0.1, y + 0.55, cz - 0.12, cz + 0.12, RED_LEAD_DK)

    def d2_timber(s):
        # Cracked end-grain checks/splinters & leveling wedges tucked under low logs
        for k in (1, 4, 8, 13):
            y = k * pitch
            for sg in (-1.0, 1.0):
                block(s, sg * (hx - 0.35) - 0.18, sg * (hx - 0.35) + 0.18, y - 0.08, y + 0.08, -hz * 0.3, -hz * 0.3 + 0.9, LOG_END)

    def d2_stone(s):
        seed = 900 + int(L)
        for sg in (-1.0, 1.0):
            for i in range(5):
                zc = -hz + 2.0 + i * (L - 4.0) / 4.0
                _boulder(s, sg * (hx + 0.95), 0.12, zc, 0.42, 0.28, 0.55, seed, tone(STONE_DK, STONE_LT, seed, 0.4))
                seed += 1

    return timber, stone, d1_iron, d2_timber, d2_stone


_P_TIMBER, _P_STONE, _P_D1, _P_D2T, _P_D2S = _make_crib_builders(24.0, 28.0, 20.0, skip_base=10.5)
_W_TIMBER, _W_STONE, _W_D1, _W_D2T, _W_D2S = _make_crib_builders(60.0, 24.0, 6.0, skip_base=7.5)


# ==============================================================================
# 3. FLUME POUR SPOUT — bleached sun-silvered timber launder, leaks green/dark
# ==============================================================================

def _spout_dy(z):
    t = max(0.0, (z - (SPOUT_L - 2.0)) / 2.0)
    return -1.0 * t * t


def spout_timber(s):
    """Bleached sun-silvered planks on dry sunny faces, dark/green ONLY where seams leak."""
    f = FLUME
    zs = [0.0, 2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 13.0, 14.0]
    leak_bays = {1, 4, 6, 7}  # specific dripping joints & lip seam
    for j in range(len(zs) - 1):
        za, zb = zs[j], zs[j + 1]
        dya, dyb = _spout_dy(za), _spout_dy(zb)
        for side in (-1.0, 1.0):
            x_in, x_out = side * f["wall_in"], side * (f["base_out"] + 0.10)
            x0, x1 = sorted((x_in, x_out))
            # 3 horizontal side-plank strakes so top is bleached dry, bottom leaks near floor seam!
            for st_i in range(3):
                ya = f["under"] + (f["top"] - f["under"]) * st_i / 3.0
                yb = f["under"] + (f["top"] - f["under"]) * (st_i + 1) / 3.0
                if j in leak_bays and st_i == 0:
                    col = tone(LEAK_GREEN, LEAK_DARK, j, 0.45)
                elif j == 7 and st_i == 1:
                    col = tone(PLANK_MID, LEAK_GREEN, j, 0.40)
                else:
                    col = tone(PLANK_BLEACH if st_i == 2 else PLANK_SUN, PLANK_MID, j + st_i + (side > 0), 0.30)
                ra = [(x0, ya + dya * 0.25, za), (x1, ya + dya * 0.25, za), (x1, yb, za), (x0, yb, za)]
                rb = [(x0, ya + dyb * 0.25, zb), (x1, ya + dyb * 0.25, zb), (x1, yb, zb), (x0, yb, zb)]
                _hull(s, ra, rb, col)
        # Inside splash floor planks
        for i in range(4):
            x0 = -f["wall_in"] + 2.0 * f["wall_in"] * i / 4.0 + 0.03
            x1 = -f["wall_in"] + 2.0 * f["wall_in"] * (i + 1) / 4.0 - 0.03
            col = tone(LEAK_DARK if j >= 6 else PLANK_MID, LEAK_GREEN if j >= 5 else PLANK_SUN, i + j, 0.35)
            ra = [(x0, f["floor_y"] - 0.22 + dya, za), (x1, f["floor_y"] - 0.22 + dya, za),
                  (x1, f["floor_y"] + dya, za), (x0, f["floor_y"] + dya, za)]
            rb = [(x0, f["floor_y"] - 0.22 + dyb, zb), (x1, f["floor_y"] - 0.22 + dyb, zb),
                  (x1, f["floor_y"] + dyb, zb), (x0, f["floor_y"] + dyb, zb)]
            _hull(s, ra, rb, col)


def spout_iron(s):
    """Faded grey-green steel angle stiffeners, straps, flared drip lip & heavy wall brackets."""
    f = FLUME
    zs = [0.0, 2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 13.0, 14.0]
    for j in range(len(zs) - 1):
        za, zb = zs[j], zs[j + 1]
        dya, dyb = _spout_dy(za), _spout_dy(zb)
        for side in (-1.0, 1.0):
            fx0, fx1 = sorted((side * (f["base_out"] + 0.06), side * (f["base_out"] + 0.30)))
            block(s, fx0, fx1, f["top"] - 0.22, f["top"], za, zb, PAINT_GG)
            block(s, fx0, fx1, f["under"], f["under"] + 0.22, za, zb, PAINT_GG_DK)
        bot_col = LIME_STREAK if za >= 10.0 else tone(PAINT_GG, PAINT_GG_DK, j, 0.3)
        ra = [(-f["base_out"] - 0.10, f["under"] + dya, za), (f["base_out"] + 0.10, f["under"] + dya, za),
              (f["base_out"] + 0.10, f["floor_y"] - 0.22 + dya, za), (-f["base_out"] - 0.10, f["floor_y"] - 0.22 + dya, za)]
        rb = [(-f["base_out"] - 0.10, f["under"] + dyb, zb), (f["base_out"] + 0.10, f["under"] + dyb, zb),
              (f["base_out"] + 0.10, f["floor_y"] - 0.22 + dyb, zb), (-f["base_out"] - 0.10, f["floor_y"] - 0.22 + dyb, zb)]
        _hull(s, ra, rb, bot_col)

    for k, z in enumerate((0.4, 2.5, 5.0, 7.5, 10.0, 12.2)):
        dy = _spout_dy(z)
        for side in (-1.0, 1.0):
            sx0, sx1 = sorted((side * (f["base_out"] + 0.10), side * (f["base_out"] + 0.42)))
            block(s, sx0, sx1, f["under"] - 0.15 + dy, f["top"] - 0.10, z - 0.16, z + 0.16, tone(PAINT_GG, RED_LEAD, k, 0.32))
        block(s, -f["base_out"] - 0.28, f["base_out"] + 0.28, f["under"] - 0.50 + dy, f["under"] + dy, z - 0.22, z + 0.22, PAINT_GG_DK)

    de = _spout_dy(SPOUT_L)
    lip_a = [(-f["base_out"] - 0.16, f["under"] + de - 0.38, SPOUT_L - 0.35), (f["base_out"] + 0.16, f["under"] + de - 0.38, SPOUT_L - 0.35),
             (f["base_out"] + 0.16, f["floor_y"] + de - 0.10, SPOUT_L - 0.35), (-f["base_out"] - 0.16, f["floor_y"] + de - 0.10, SPOUT_L - 0.35)]
    lip_b = [(-f["base_out"] - 0.16, f["under"] + de - 0.72, SPOUT_L + 0.32), (f["base_out"] + 0.16, f["under"] + de - 0.72, SPOUT_L + 0.32),
             (f["base_out"] + 0.16, f["floor_y"] + de - 0.22, SPOUT_L + 0.32), (-f["base_out"] - 0.16, f["floor_y"] + de - 0.22, SPOUT_L + 0.32)]
    _hull(s, lip_a, lip_b, LIME_STREAK)

    for side in (-1.0, 1.0):
        bx = side * 3.15
        block(s, bx - 0.62, bx + 0.62, f["under"] - 4.4, f["under"] + 0.4, -0.35, 0.30, PAINT_GG_DK)
        _box_rotated(s, (bx, f["under"] - 3.9, 0.05), (bx, f["under"] - 0.25, 10.2), 0.28, 0.30, PAINT_GG_LT)
        _box_rotated(s, (bx, f["under"] - 2.3, 0.05), (bx, f["under"] - 0.25, 5.4), 0.22, 0.22, RED_LEAD)
        _box_rotated(s, (bx, f["under"] - 2.1, 5.4), (bx, f["under"] - 0.20, 5.4), 0.18, 0.18, PAINT_GG)
    _box_rotated(s, (-3.15, f["under"] - 2.1, 5.4), (3.15, f["under"] - 2.1, 5.4), 0.16, 0.16, PAINT_GG)
    _box_rotated(s, (-3.15, f["under"] - 3.6, 0.2), (3.15, f["under"] - 2.1, 5.4), 0.12, 0.12, RED_LEAD)
    _box_rotated(s, (3.15, f["under"] - 3.6, 0.2), (-3.15, f["under"] - 2.1, 5.4), 0.12, 0.12, RED_LEAD)


def spout_d1_iron(s):
    f = FLUME
    for z in (0.4, 2.5, 5.0, 7.5, 10.0, 12.2):
        for side in (-1.0, 1.0):
            ox = side * (f["base_out"] + 0.44)
            for y in (5.0, 6.0, 7.0):
                stud(s, (ox, y, z), (side, 0.0, 0.0), 0.06, 0.05, RUST_RUN, 4)
    for side in (-1.0, 1.0):
        bx = side * 3.15
        for dx in (-0.42, 0.42):
            for y in (f["under"] - 4.0, f["under"] - 2.6, f["under"] - 1.2):
                stud(s, (bx + dx, y, 0.32), (0.0, 0.0, 1.0), 0.09, 0.08, RED_LEAD_DK, 6)


def spout_d2_lime(s):
    f = FLUME
    de = _spout_dy(SPOUT_L)
    for i, x in enumerate((-1.4, -0.7, 0.0, 0.8, 1.5)):
        ln = 0.65 + (i % 3) * 0.32
        block(s, x - 0.14, x + 0.14, f["under"] + de - 0.72 - ln, f["under"] + de - 0.65, SPOUT_L - 0.22, SPOUT_L + 0.24, tone(LIME_STREAK, LIME_MID, i, 0.3))


def spout_d2_iron(s):
    f = FLUME
    for z in (2.5, 5.0, 7.5, 10.0):
        block(s, -0.35, 0.35, f["under"] - 0.66, f["under"] - 0.50, z - 0.18, z + 0.18, RUST_RUN)


GIANT_SPECS = {
    "gap_work_deck": {
        "base": [("gap_work_deck_iron", "sluice_iron", gap_iron), ("gap_work_deck_timber", "timber", gap_timber)],
        "d1": [("gap_work_deck_detail1_iron", "sluice_iron", gap_d1_iron)],
        "d2": [("gap_work_deck_detail2_iron", "sluice_iron", gap_d2_iron), ("gap_work_deck_detail2_timber", "timber", gap_d2_timber)],
        "far": [("gap_work_deck_far_iron", "sluice_iron", gap_far_iron)],
    },
    "crib_pier_24x28x20": {
        "base": [("crib_pier_24x28x20_timber", "timber_beam", _P_TIMBER), ("crib_pier_24x28x20_stone", "dam_concrete", _P_STONE)],
        "d1": [("crib_pier_24x28x20_detail1_iron", "sluice_iron", _P_D1)],
        "d2": [("crib_pier_24x28x20_detail2_timber", "timber_beam", _P_D2T), ("crib_pier_24x28x20_detail2_stone", "dam_concrete", _P_D2S)],
    },
    "crib_wall_60x24x6": {
        "base": [("crib_wall_60x24x6_timber", "timber_beam", _W_TIMBER), ("crib_wall_60x24x6_stone", "dam_concrete", _W_STONE)],
        "d1": [("crib_wall_60x24x6_detail1_iron", "sluice_iron", _W_D1)],
        "d2": [("crib_wall_60x24x6_detail2_timber", "timber_beam", _W_D2T), ("crib_wall_60x24x6_detail2_stone", "dam_concrete", _W_D2S)],
    },
    "flume_pour_spout": {
        "base": [("flume_pour_spout_iron", "sluice_iron", spout_iron), ("flume_pour_spout_timber", "timber_beam", spout_timber)],
        "d1": [("flume_pour_spout_detail1_iron", "sluice_iron", spout_d1_iron)],
        "d2": [("flume_pour_spout_detail2_lime", "canyon_curb", spout_d2_lime), ("flume_pour_spout_detail2_iron", "sluice_iron", spout_d2_iron)],
    },
}
