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
CORE_SHADOW = "241d18"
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
# 2. LOG-CABIN TIMBER CRIBS (crib_pier_24x28x20{,_b} AND crib_wall_60x24x6{,_b})
# ==============================================================================

def _log_color_pair(y, seed):
    if y < 2.2:
        return (LOG_WET, LOG_GREY_DK)
    if y < 4.8:
        return (LOG_GREY_DK, LOG_WET)
    return (LOG_GREY_LT, LOG_GREY_MID)


def _crib_profile(L, H, W, variant="a"):
    """Deterministic silhouette profile for each crib variant:
    - Stepped top edge over 4-5 log layers on one end (+Z for _a, -Z for _b), never above H.
    - Slumped upper corner (+X,+Z for _a, -X,-Z for _b).
    - Missing log bays and uneven corner overhangs (0.5-1.5 m above y=5 m; flush <=0.08 m below y=5 m).
    - Foot spill of fill stones + 2-3 fallen logs on -X side only (<=2.85 m out).
    """
    is_b = variant == "b"
    pitch = 0.49
    # Step down over 5 layers on _a (4.9 m) or 4 layers on _b (3.92 m)
    step_layers = 4 if is_b else 5
    step_dir = -1.0 if is_b else 1.0  # +Z steps down on _a, -Z steps down on _b
    slump_sx = -1.0 if is_b else 1.0
    slump_sz = -1.0 if is_b else 1.0
    slump_max = (1.65 if is_b else 1.90) if L <= 30 else (1.55 if is_b else 1.80)
    slump_layers = 5 if is_b else 6
    seed_base = 1000 * (2 if is_b else 1) + int(L) * 7

    def top_y_at_z(z):
        # Normalized position along step direction: 0 at high end, 1 at low stepped end
        t = (z / (L * 0.5)) * step_dir  # -1..+1
        # Stay flat full height H on the high third, then step down crisply in discrete layers
        if t < -0.20:
            drop = 0
        else:
            u = min(1.0, (t + 0.20) / 1.18)
            drop = min(step_layers, int(math.floor(u * (step_layers + 0.45))))
        # Add a secondary chip/saddle so neither variant is a clean wedge
        if is_b and L > 40 and 0.12 <= t <= 0.36:
            drop = max(drop, 2)
        elif (not is_b) and L > 40 and t < -0.78:
            drop = max(drop, 2)
        elif is_b and L <= 30 and 0.08 <= (z / (L * 0.5)) <= 0.42:
            drop = max(drop, 1)
        return H - drop * 2.0 * pitch

    def slump_drop(x, z, yc):
        # Smooth sagging drop near the slumped upper corner (top slump_layers courses only)
        y_band_top = top_y_at_z(z)
        band_h = slump_layers * pitch
        ty = max(0.0, min(1.0, (yc - (y_band_top - band_h)) / max(0.5, band_h)))
        if ty <= 0.0:
            return 0.0
        hx, hz = W * 0.5, L * 0.5
        dx = max(0.0, (x * slump_sx) / max(1.0, hx))
        dz = max(0.0, (z * slump_sz) / max(1.0, hz))
        w = (dx ** 1.3) * (dz ** 1.6)
        return -slump_max * ty * ty * w

    def overhang_for(yc, key):
        # Keep sides a ball can roll along completely flush below y = 5 m!
        if yc - 0.42 < 5.0:
            return 0.06
        h = _hash(seed_base, key, int(round(yc * 10.0)))
        r = (h % 100) / 100.0
        # Roughly 15% broken short, 85% boldly jutting 0.50..1.50 m
        if r < 0.15:
            return 0.18 + r * 1.1
        return 0.50 + ((r - 0.15) / 0.85) * 1.00

    return {
        "is_b": is_b,
        "pitch": pitch,
        "step_layers": step_layers,
        "step_dir": step_dir,
        "slump_sx": slump_sx,
        "slump_sz": slump_sz,
        "slump_max": slump_max,
        "seed_base": seed_base,
        "top_y_at_z": top_y_at_z,
        "slump_drop": slump_drop,
        "overhang_for": overhang_for,
    }


def _make_crib_builders(L, H, W, skip_base=6.0, variant="a"):
    hx, hz = W * 0.5, L * 0.5
    prof = _crib_profile(L, H, W, variant)
    rad = 0.29
    pitch = prof["pitch"]
    n_start = -int(round(skip_base / pitch))
    n_end = int(math.floor((H - 0.55) / pitch))
    is_thin = W <= 8.0
    is_b = prof["is_b"]
    seed_base = prof["seed_base"]
    top_y_at_z = prof["top_y_at_z"]
    slump_drop = prof["slump_drop"]
    overhang_for = prof["overhang_for"]

    # Longitudinal X-wall logs (span along Z) and transverse Z-tie logs (span along X).
    # For the 60 m wall, split upper courses into 3 segments so missing logs create real notches/holes.
    z_ties = [(-hz + 0.45) + (L - 0.90) * i / max(1, (3 if L > 40 else 1)) for i in range((4 if L > 40 else 2))]
    x_ties = [-hx + 0.45, hx - 0.45]
    log_sides = 4 if L > 40 else 5

    def _missing_seg(k, seg_idx, face_idx):
        if k * pitch < 6.5:
            return False
        # Leave 4-6 distinct missing log segments in upper courses
        h = _hash(seed_base + 55, k, seg_idx * 7 + face_idx * 13)
        return (h % 29) == 0

    def _clamped_log(s, p0, p1, radius, color, sides=log_sides):
        # Guarantee nothing ever exceeds H
        q0 = (p0[0], min(H - radius * 0.95, p0[1]), p0[2])
        q1 = (p1[0], min(H - radius * 0.95, p1[1]), p1[2])
        _round_log(s, q0, q1, radius, color, sides)

    def timber(s):
        for k in range(n_start, n_end + 1):
            yc = k * pitch + rad + 0.04
            if yc + rad > H - 0.30:
                continue
            col_a, col_b = _log_color_pair(yc, k)
            if k % 2 == 0:
                # Logs running along Z on the ±X faces
                z_splits = ([-hz, -10.0, 10.0, hz] if (L > 40 and yc >= 6.0) else [-hz, hz])
                for ix, xc in enumerate(x_ties):
                    for si in range(len(z_splits) - 1):
                        za, zb = z_splits[si], z_splits[si + 1]
                        zm = 0.5 * (za + zb)
                        if yc + rad > top_y_at_z(zm) - 0.25:
                            continue
                        if _missing_seg(k, si, ix):
                            continue
                        e0 = overhang_for(yc, ix * 17 + k * 3 + 1) if si == 0 else -0.05
                        e1 = overhang_for(yc, ix * 17 + k * 3 + 2) if si == len(z_splits) - 2 else -0.05
                        # Trim ends cleanly where top steps down
                        za_ext = za - e0
                        zb_ext = zb + e1
                        ya = yc + slump_drop(xc, za, yc)
                        yb = yc + slump_drop(xc, zb, yc)
                        _clamped_log(s, (xc, ya, za_ext), (xc, yb, zb_ext), rad, tone(col_a, col_b, k + ix + si, 0.36))
            else:
                # Logs running along X on the ±Z ends and internal ties
                for iz, zc in enumerate(z_ties):
                    if yc + rad > top_y_at_z(zc) - 0.25:
                        continue
                    is_end = iz in (0, len(z_ties) - 1)
                    if is_end and _missing_seg(k, iz, 3):
                        continue
                    e0 = overhang_for(yc, iz * 23 + k * 5 + 3) if is_end else 0.0
                    e1 = overhang_for(yc, iz * 23 + k * 5 + 4) if is_end else 0.0
                    if is_end:
                        ya = yc + slump_drop(-hx, zc, yc)
                        yb = yc + slump_drop(hx, zc, yc)
                    else:
                        ya, yb = yc, yc
                    col = tone(col_a, LOG_END if is_end else col_b, k + iz, 0.36)
                    _clamped_log(s, (-hx - e0, ya, zc), (hx + e1, yb, zc), rad, col)

        # Stepped cap planks strictly on each surviving top terrace (never above H)
        n_slices = 6 if L <= 30 else 10
        for j in range(n_slices):
            za = -hz + L * j / n_slices + 0.05
            zb = -hz + L * (j + 1) / n_slices - 0.05
            zm = 0.5 * (za + zb)
            ty = min(H, top_y_at_z(zm))
            ya = min(ty, ty + slump_drop(-hx * 0.4, za, ty) * 0.35)
            yb = min(ty, ty + slump_drop(hx * 0.4, zb, ty) * 0.35)
            n_pl = max(2, min(6, round(W / 3.0)))
            for i in range(n_pl):
                # Omit one plank occasionally for ruined look
                if (_hash(seed_base + 11, j, i) % 13) == 0:
                    continue
                x0 = -hx + W * i / n_pl + 0.04
                x1 = -hx + W * (i + 1) / n_pl - 0.04
                xc = 0.5 * (x0 + x1)
                sy0 = min(H, ty + slump_drop(xc, za, ty))
                sy1 = min(H, ty + slump_drop(xc, zb, ty))
                ra = [(x0, sy0 - 0.36, za), (x1, sy0 - 0.36, za), (x1, sy0, za), (x0, sy0, za)]
                rb = [(x0, sy1 - 0.36, zb), (x1, sy1 - 0.36, zb), (x1, sy1, zb), (x0, sy1, zb)]
                _hull(s, ra, rb, tone(LOG_GREY_LT, LOG_GREY_MID, i + j, 0.42))

        # One prominent exterior tie beam on the +X face (y >= 9 m, tilted 4-5 deg, reads at 150 m)
        # Embedded cleanly into the outer log faces (hx - 0.16) so there is zero air gap (L35 clean).
        tb_y = H * (0.58 if is_b else 0.64)
        tb_z0 = (-hz * 0.35 if is_b else -hz * 0.15) if L <= 30 else (-hz * 0.52 if is_b else -hz * 0.12)
        tb_z1 = (-hz - 1.15 if is_b else hz + 1.25) if L <= 30 else (hz * 0.08 if is_b else hz * 0.56)
        tb_dy = (-0.95 if is_b else 1.05)
        tb_x = hx - 0.04
        _box_rotated(s, (tb_x, tb_y, tb_z0), (tb_x, tb_y + tb_dy, tb_z1), 0.24, 0.28, LOG_END)

        # 2 or 3 fallen logs lying clearly on top of the -X stone spill (drawn only, outer surface <= 2.90 m past -hx)
        n_fallen = 2 if (is_b and L <= 30) else 3
        z_anchor = (-hz * 0.34 if is_b else hz * 0.24)
        fallen_specs = [
            (-hx - 1.10, 0.30, z_anchor - 4.4, -hx - 1.98, 0.22, z_anchor + 3.2),
            (-hx - 0.72, 0.62, z_anchor - 0.2, -hx - 2.38, 0.22, z_anchor + 6.0),
            (-hx - 1.52, 0.28, z_anchor - 6.8, -hx - 2.52, 0.24, z_anchor + 0.2),
        ]
        for fi in range(n_fallen):
            x0, y0, z0, x1, y1, z1 = fallen_specs[fi]
            # Clamp Z strictly inside [-hz + 1.0, hz - 1.0] so corners stay clean
            z0 = max(-hz + 1.0, min(hz - 1.0, z0))
            z1 = max(-hz + 1.0, min(hz - 1.0, z1))
            _round_log(s, (x0, y0, z0), (x1, y1, z1), 0.29, tone(LOG_GREY_LT, LOG_WET, fi + (2 if is_b else 0), 0.45), log_sides)

    def stone(s):
        # Stepped deep-shadow stone core tucked BEHIND inner log face so wide 0.40 m gaps read crisp black at 150 m
        # and the core NEVER sticks above the stepped top edge!
        inset = min(0.88, W * 0.26)
        n_core = 6 if L <= 30 else 10
        for j in range(n_core):
            za = -hz + inset + (L - 2.0 * inset) * j / n_core
            zb = -hz + inset + (L - 2.0 * inset) * (j + 1) / n_core
            zm = 0.5 * (za + zb)
            ty = min(H - 0.45, top_y_at_z(zm) - 0.55)
            ty = max(ty, 4.0)
            block(s, -hx + inset, hx - inset, -11.5, ty, za, zb, CORE_SHADOW)

        # Angular broken fill stones strictly BEHIND the logs (outer tip <= hx - 0.42), bulging into gaps
        seed = seed_base + 200
        z_step = 4.2 if L <= 30 else 7.5
        y_step = 3.2 if L <= 30 else 4.6
        n_z = max(3, int((L - 2.4) / z_step))
        n_x = max(2, int((W - 2.4) / 4.2))
        y = 0.8
        while y < H - 1.4:
            for sg in (-1.0, 1.0):
                for zi in range(n_z):
                    zc = -hz + 1.4 + (L - 2.8) * zi / max(1, n_z - 1)
                    if y > top_y_at_z(zc) - 1.2:
                        continue
                    sz = 0.56 + ((_hash(seed, zi, 3) % 100) / 100.0) * 0.42
                    rx = min(0.45, sz * 0.46)
                    xc = sg * (hx - 0.92 + (0.06 if (zi % 2 == 0) else 0.0))
                    col = tone(STONE_LT, STONE_IRON if y < 4.5 else STONE_MID, seed, 0.5)
                    _boulder(s, xc, y + ((_hash(seed, 5) % 100) / 200.0 - 0.25), zc, rx, sz * 0.52, sz * 0.92, seed, col)
                    seed += 1
            if not is_thin:
                for sg in (-1.0, 1.0):
                    for xi in range(n_x):
                        xc = -hx + 1.6 + (W - 3.2) * xi / max(1, n_x - 1)
                        if y > top_y_at_z(sg * hz) - 1.2:
                            continue
                        sz = 0.56 + ((_hash(seed, xi, 7) % 100) / 100.0) * 0.42
                        rz = min(0.45, sz * 0.46)
                        zc = sg * (hz - 0.92 + (0.06 if (xi % 2 == 0) else 0.0))
                        col = tone(STONE_LT, STONE_MID, seed, 0.5)
                        _boulder(s, xc, y, zc, sz * 0.92, sz * 0.52, rz, seed, col)
                        seed += 1
            y += y_step

        # Buried ground-level tie-pad connecting the -X tumbled boulders & fallen logs to the stone core (L35 clean)
        # without drawing a flat concrete ramp above the ground; angular boulders + fallen logs form the visible pile.
        z_center = (-hz * 0.34 if is_b else hz * 0.24)
        z_half = 7.4 if L <= 30 else 13.5
        mound_za = max(-hz + 1.0, z_center - z_half)
        mound_zb = min(hz - 1.0, z_center + z_half)
        block(s, -hx - 2.55, -hx + inset + 0.15, -0.38, 0.04, mound_za, mound_zb, STONE_DK)

        n_spill = 14 if L <= 30 else 18
        for i in range(n_spill):
            u = (i / max(1, n_spill - 1)) - 0.5
            zc = max(-hz + 1.4, min(hz - 1.4, z_center + u * (z_half - 0.6) * 2.0))
            dist = 0.35 + ((_hash(seed, i, 9) % 100) / 100.0) * 1.85  # 0.35 .. 2.20 m past -hx
            sz = 0.58 + ((_hash(seed, i, 13) % 100) / 100.0) * 0.50
            rx = min(0.65, sz * 0.90)
            xc = -hx - min(dist, 2.75 - rx)
            yc = 0.06 + max(0.0, 1.0 - dist / 2.2) * 0.28
            _boulder(s, xc, yc, zc, rx, sz * 0.72, sz * 1.12, seed, tone(STONE_MID, STONE_LT, seed, 0.45))
            seed += 1

        # Solid corner footings extending down to y = -11.5 m (no hanging corner!)
        for sx in (-1.0, 1.0):
            for sz_c in (-1.0, 1.0):
                cx, cz = sx * (hx - 0.55), sz_c * (hz - 0.55)
                block(s, cx - 1.05, cx + 1.05, -11.5, -skip_base + 0.5, cz - 1.05, cz + 1.05, STONE_DK)

    def d1_iron(s):
        # Corner iron straps along upper notched corners
        for k in range(int(round(5.0 / pitch)), n_end, 5):
            y = k * pitch + rad
            for sx in (-1.0, 1.0):
                for sz in (-1.0, 1.0):
                    if y > top_y_at_z(sz * hz) - 0.8:
                        continue
                    cx, cz = sx * (hx - 0.45), sz * (hz - 0.45)
                    block(s, cx - 0.12, cx + 0.12, y - 0.1, y + 0.52, sz * (hz + 0.44) - 0.04, sz * (hz + 0.44) + 0.04, PAINT_GG_DK)
                    block(s, sx * (hx + 0.44) - 0.04, sx * (hx + 0.44) + 0.04, y - 0.1, y + 0.52, cz - 0.12, cz + 0.12, RED_LEAD_DK)

        # Iron clamp plates pinning the exterior tie beam
        tb_y = H * (0.58 if is_b else 0.64)
        tb_z0 = (-hz * 0.35 if is_b else -hz * 0.15) if L <= 30 else (-hz * 0.52 if is_b else -hz * 0.12)
        tb_z1 = (-hz - 1.15 if is_b else hz + 1.25) if L <= 30 else (hz * 0.08 if is_b else hz * 0.56)
        tb_dy = (-0.95 if is_b else 1.05)
        for frac in (0.18, 0.52, 0.82):
            tz = tb_z0 + (tb_z1 - tb_z0) * frac
            ty = tb_y + tb_dy * frac
            block(s, hx + 0.10, hx + 0.56, ty - 0.34, ty + 0.34, tz - 0.20, tz + 0.20, PAINT_GG_DK)

        # One iron strap hanging LOOSE from an upper face log (kinked free tail, y >= 7.5 m)
        sz_top = (-hz + 3.2 if is_b else hz - 3.6) if L <= 30 else (-hz + 8.5 if is_b else hz - 9.0)
        sy_top = min(H - 2.6, top_y_at_z(sz_top) - 1.8)
        sx_face = hx + 0.42
        drop_m = 4.8 if is_b else 5.5
        p0 = (sx_face, sy_top, sz_top)
        p1 = (sx_face + 0.35, sy_top - drop_m * 0.52, sz_top + (0.65 if is_b else -0.80))
        p2 = (sx_face + 0.72, sy_top - drop_m, sz_top + (1.35 if is_b else -1.55))
        _box_rotated(s, p0, p1, 0.19, 0.06, RED_LEAD_DK)
        _box_rotated(s, p1, p2, 0.18, 0.06, PAINT_GG_DK)

    def d2_timber(s):
        # Cracked end-grain splinters tucked on upper courses
        for k in (12, 18, 25, 34):
            y = k * pitch
            if y < 6.0 or y > H - 2.0:
                continue
            for sg in (-1.0, 1.0):
                block(s, sg * (hx - 0.35) - 0.16, sg * (hx - 0.35) + 0.16, y - 0.07, y + 0.07, -hz * 0.25, -hz * 0.25 + 0.8, LOG_END)

    def d2_stone(s):
        # Fine gravel pebbles tucked into the -X foot spill ONLY
        seed = seed_base + 900
        z_center = (-hz * 0.34 if is_b else hz * 0.24)
        for i in range(7):
            zc = max(-hz + 1.4, min(hz - 1.4, z_center + (i - 3) * (1.8 if L <= 30 else 3.2)))
            _boulder(s, -hx - 1.65 - (i % 3) * 0.35, 0.08, zc, 0.36, 0.22, 0.44, seed, tone(STONE_DK, STONE_LT, seed, 0.4))
            seed += 1

    def far_timber(s):
        # Coarse far silhouette preserving stepped top, slumped corner, jagged overhangs, tie beam, and fallen logs
        step_pitch = pitch * 2.0
        n_f = int(math.floor((H - 0.55) / step_pitch))
        # Keep far mesh ends clear of the corner zone below y = 5 m as well
        for k in range(-int(round(skip_base / step_pitch)), n_f + 1):
            yc = k * step_pitch + rad * 1.4
            if yc > H - 0.45:
                continue
            col_a, col_b = _log_color_pair(yc, k)
            for ix, xc in enumerate(x_ties):
                za, zb = -hz, hz
                # Clip to stepped profile
                z_lo, z_hi = za, zb
                if top_y_at_z(za) < yc:
                    z_lo = -hz * 0.15
                if top_y_at_z(zb) < yc:
                    z_hi = hz * 0.15
                if z_hi - z_lo < 2.0:
                    continue
                e0 = overhang_for(yc - 0.10, ix * 17 + k * 6 + 1)
                e1 = overhang_for(yc - 0.10, ix * 17 + k * 6 + 2)
                ya = yc + slump_drop(xc, z_lo, yc)
                yb = yc + slump_drop(xc, z_hi, yc)
                _box_rotated(s, (xc, min(H - 0.35, ya), z_lo - e0), (xc, min(H - 0.35, yb), z_hi + e1), 0.52, 0.32, tone(col_a, col_b, k + ix, 0.35))
        # Tie beam stays snug against outer core (hx - 0.04) and coarse far logs embed into far_stone (L35 clean)
        tb_y = H * (0.58 if is_b else 0.64)
        tb_z0 = (-hz * 0.35 if is_b else -hz * 0.15) if L <= 30 else (-hz * 0.52 if is_b else -hz * 0.12)
        tb_z1 = (-hz - 1.15 if is_b else hz + 1.25) if L <= 30 else (hz * 0.08 if is_b else hz * 0.56)
        _box_rotated(s, (hx - 0.04, tb_y, tb_z0), (hx - 0.04, tb_y + (-0.95 if is_b else 1.05), tb_z1), 0.30, 0.30, LOG_END)

    def far_stone(s):
        inset = min(0.88, W * 0.26)
        n_core = 5 if L <= 30 else 8
        for j in range(n_core):
            za = -hz + inset + (L - 2.0 * inset) * j / n_core
            zb = -hz + inset + (L - 2.0 * inset) * (j + 1) / n_core
            ty = max(4.0, min(H - 0.45, top_y_at_z(0.5 * (za + zb)) - 0.55))
            block(s, -hx + inset, hx - inset, -skip_base, ty, za, zb, CORE_SHADOW)
        # Foot spill wedge on -X side only, overlapping the core cleanly (L35 clean)
        z_center = (-hz * 0.34 if is_b else hz * 0.24)
        z_half = 5.5 if L <= 30 else 11.0
        za, zb = max(-hz + 1.0, z_center - z_half), min(hz - 1.0, z_center + z_half)
        _hull(s,
              [(-hx - 2.6, -0.3, za), (-hx + inset + 0.15, -0.3, za), (-hx + inset + 0.15, 1.35, za), (-hx, 1.25, za)],
              [(-hx - 2.6, -0.3, zb), (-hx + inset + 0.15, -0.3, zb), (-hx + inset + 0.15, 1.35, zb), (-hx, 1.25, zb)],
              STONE_MID)

    return timber, stone, d1_iron, d2_timber, d2_stone, far_timber, far_stone


_P_TIMBER, _P_STONE, _P_D1, _P_D2T, _P_D2S, _P_FT, _P_FS = _make_crib_builders(24.0, 28.0, 20.0, skip_base=10.5, variant="a")
_PB_TIMBER, _PB_STONE, _PB_D1, _PB_D2T, _PB_D2S, _PB_FT, _PB_FS = _make_crib_builders(24.0, 28.0, 20.0, skip_base=10.5, variant="b")
_W_TIMBER, _W_STONE, _W_D1, _W_D2T, _W_D2S, _W_FT, _W_FS = _make_crib_builders(60.0, 24.0, 6.0, skip_base=7.5, variant="a")
_WB_TIMBER, _WB_STONE, _WB_D1, _WB_D2T, _WB_D2S, _WB_FT, _WB_FS = _make_crib_builders(60.0, 24.0, 6.0, skip_base=7.5, variant="b")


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
        "far": [("crib_pier_24x28x20_far_timber", "timber_beam", _P_FT), ("crib_pier_24x28x20_far_stone", "dam_concrete", _P_FS)],
    },
    "crib_pier_24x28x20_b": {
        "base": [("crib_pier_24x28x20_b_timber", "timber_beam", _PB_TIMBER), ("crib_pier_24x28x20_b_stone", "dam_concrete", _PB_STONE)],
        "d1": [("crib_pier_24x28x20_b_detail1_iron", "sluice_iron", _PB_D1)],
        "d2": [("crib_pier_24x28x20_b_detail2_timber", "timber_beam", _PB_D2T), ("crib_pier_24x28x20_b_detail2_stone", "dam_concrete", _PB_D2S)],
        "far": [("crib_pier_24x28x20_b_far_timber", "timber_beam", _PB_FT), ("crib_pier_24x28x20_b_far_stone", "dam_concrete", _PB_FS)],
    },
    "crib_wall_60x24x6": {
        "base": [("crib_wall_60x24x6_timber", "timber_beam", _W_TIMBER), ("crib_wall_60x24x6_stone", "dam_concrete", _W_STONE)],
        "d1": [("crib_wall_60x24x6_detail1_iron", "sluice_iron", _W_D1)],
        "d2": [("crib_wall_60x24x6_detail2_timber", "timber_beam", _W_D2T), ("crib_wall_60x24x6_detail2_stone", "dam_concrete", _W_D2S)],
        "far": [("crib_wall_60x24x6_far_timber", "timber_beam", _W_FT), ("crib_wall_60x24x6_far_stone", "dam_concrete", _W_FS)],
    },
    "crib_wall_60x24x6_b": {
        "base": [("crib_wall_60x24x6_b_timber", "timber_beam", _WB_TIMBER), ("crib_wall_60x24x6_b_stone", "dam_concrete", _WB_STONE)],
        "d1": [("crib_wall_60x24x6_b_detail1_iron", "sluice_iron", _WB_D1)],
        "d2": [("crib_wall_60x24x6_b_detail2_timber", "timber_beam", _WB_D2T), ("crib_wall_60x24x6_b_detail2_stone", "dam_concrete", _WB_D2S)],
        "far": [("crib_wall_60x24x6_b_far_timber", "timber_beam", _WB_FT), ("crib_wall_60x24x6_b_far_stone", "dam_concrete", _WB_FS)],
    },
    "flume_pour_spout": {
        "base": [("flume_pour_spout_iron", "sluice_iron", spout_iron), ("flume_pour_spout_timber", "timber_beam", spout_timber)],
        "d1": [("flume_pour_spout_detail1_iron", "sluice_iron", spout_d1_iron)],
        "d2": [("flume_pour_spout_detail2_lime", "canyon_curb", spout_d2_lime), ("flume_pour_spout_detail2_iron", "sluice_iron", spout_d2_iron)],
    },
}
