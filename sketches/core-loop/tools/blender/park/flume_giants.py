"""High-craft 1920s canyon-works rebuilds for the three Flume giants (branch t3/look-flume-giants).

  gap_work_deck        Steel deck-truss bridge (two 6.6 m Warren trusses, cross-frames, timber plank
                       deck on steel stringers, pipe rail with hit gaps, four splayed-leg lattice
                       bents + north abutment collar standing on concrete footings sampled straight
                       from park_flume/ground.bin).
  crib_pier_24x28x20   Notched squared-timber crib (0.38-0.40 m logs alternating courses with real
                       gaps, leaning upper-NE corner, dark wet silt band at foot) filled with
                       angular multi-faceted boulders visible through every gap.
  flume_pour_spout     Riveted steel box launder with vertical angle-iron stiffeners, flared drip
                       lip, pale lime efflorescence streaks below, timber splash liner planks, and
                       heavy triangulated knee-brace brackets anchored into bolted wall plates at z=0.

Each piece preserves its exact original collider mesh, node names, origin, size, and rail empties,
and uses the game's existing W1_PBR_SETS material slots (sluice_iron, timber, canal_timber,
canyon_curb) so scanned texture replacements drop straight in without further mesh edits.
"""
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import dam_dressing
from grind import FLUME, block, stud, strut, tone, DARK, IRON, CONCRETE, FORM, SAND, OXIDE, COPPER

# Vertex-colour tints multiplied against the W1 PBR maps (lifted so iron reads riveted & weathered in shadow).
IRON_DARK = "5c5952"
IRON_MID = "847f75"
IRON_RUST = "8c5d40"
IRON_CONC = "bab2a4"
IRON_LIME = "e6e0ce"
WOOD_DRY = "9e8260"
WOOD_MID = "7e6242"
WOOD_WET = "3d3124"
WOOD_SPLIT = "b09068"
STONE_LIGHT = "b49876"
STONE_DARK = "6e5842"
STONE_IRON = "8c543a"
LIME_STREAK = "dfd8c4"
LIME_MID = "c8beaa"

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
    """Exact baked ground height expressed in gap_work_deck local Y (y = 0 at row y = 61)."""
    g = _gap_ground()
    cx, cz = GAP_ROW["at"]
    cy = GAP_ROW["y"]
    a = math.radians(GAP_ROW["yaw_deg"])
    ax, az = math.sin(a), math.cos(a)
    bx, bz = math.cos(a), -math.sin(a)
    wx = cx + lz * ax + lx * bx
    wz = cz + lz * az + lx * bz
    return float(g.h(wx, wz)) - cy


def _wy(lz):
    """Deck top surface matching the wedge collider: y=H at z=-L/2 to y=0 at z=+L/2."""
    return GAP_H * (0.5 - lz / GAP_L)


def _hull(s, ring_a, ring_b, color):
    n = len(ring_a)
    faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))] + [
        (i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)
    ]
    s.add([tuple(p) for p in ring_a] + [tuple(p) for p in ring_b], faces, color)


def _box_rotated(s, p0, p1, half_u, half_v, color):
    """Solid rectangular beam from p0 to p1 with real cross-section (2*half_u x 2*half_v)."""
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
    # build 4 corners around each end
    def ring(pt):
        return [
            tuple(pt[k] - u[k] - v[k] for k in range(3)),
            tuple(pt[k] + u[k] - v[k] for k in range(3)),
            tuple(pt[k] + u[k] + v[k] for k in range(3)),
            tuple(pt[k] - u[k] + v[k] for k in range(3)),
        ]
    _hull(s, ring(p0), ring(p1), color)


def _pipe(s, p0, p1, radius, color, sides=6):
    dx, dy, dz = p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]
    ln = math.sqrt(dx * dx + dy * dy + dz * dz)
    if ln < 1e-4:
        return
    strut(s, p0, p1, radius, color)


def _hash(i, j=0, k=0):
    v = (i * 73856093) ^ (j * 19349663) ^ (k * 83492791)
    v = ((v >> 16) ^ v) * 0x45D9F3B
    return ((v >> 16) ^ v) & 0xFFFF


def _boulder(s, cx, cy, cz, rx, ry, rz, seed, color):
    """Low-poly angular rock (10 verts, 16 tris) — never a sphere or box."""
    h = _hash(seed, 3, 7)
    ang = (h % 628) / 100.0
    ca, sa = math.cos(ang), math.sin(ang)
    def jitter(idx, amt=0.22):
        return 1.0 + amt * (((_hash(seed, idx, 11) % 100) / 50.0) - 1.0)
    top = (cx + rx * 0.1 * jitter(0, 1.0), cy + ry * jitter(1, 0.2), cz + rz * 0.1 * jitter(2, 1.0))
    bot = (cx + rx * 0.08 * jitter(3, 1.0), cy - ry * jitter(4, 0.2), cz + rz * 0.08 * jitter(5, 1.0))
    ring_a = []
    ring_b = []
    for k in range(4):
        th = ang + math.tau * k / 4.0 + 0.18 * (jitter(10 + k, 1.0) - 1.0)
        j1 = jitter(20 + k, 0.26)
        j2 = jitter(30 + k, 0.24)
        ring_a.append((cx + math.cos(th) * rx * j1, cy - ry * 0.34, cz + math.sin(th) * rz * j1))
        th2 = th + 0.35
        ring_b.append((cx + math.cos(th2) * rx * j2 * 0.92, cy + ry * 0.34, cz + math.sin(th2) * rz * j2 * 0.92))
    verts = [bot, top] + ring_a + ring_b
    faces = []
    for k in range(4):
        kn = (k + 1) % 4
        faces.append((0, 2 + kn, 2 + k))
        faces.append((1, 6 + k, 6 + kn))
        faces.append((2 + k, 2 + kn, 6 + kn, 6 + k))
    s.add(verts, faces, color)


# ==============================================================================
# 1. GAP WORK DECK — 1920s steel deck-truss bridge on splayed lattice bents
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
    batter_x = 0.135
    batter_z = 0.085
    return top_x + x_sign * batter_x * leg_len, top_z + z_sign * batter_z * leg_len


def gap_iron(s):
    zs = _gap_z_stations(BAY_COUNT)
    # Two parallel 6.6 m deep Warren deck trusses with top/bottom chords, verticals, and diagonals
    for sg in (-1.0, 1.0):
        tx = sg * TRUSS_X
        for i in range(BAY_COUNT):
            za, zb = zs[i], zs[i + 1]
            yta, ytb = _wy(za) - 0.52, _wy(zb) - 0.52
            yba, ybb = yta - TRUSS_DEPTH, ytb - TRUSS_DEPTH
            col_c = tone(IRON_MID, IRON_DARK, i + (sg > 0), 0.35)
            col_d = tone(IRON_DARK, IRON_RUST, i * 2 + (sg > 0), 0.25)
            # Top & bottom chords (deep flanged box-sections)
            _box_rotated(s, (tx, yta, za), (tx, ytb, zb), 0.34, 0.36, col_c)
            _box_rotated(s, (tx, yba, za), (tx, ybb, zb), 0.38, 0.36, col_c)
            # Vertical post at start of bay
            _box_rotated(s, (tx, yba, za), (tx, yta, za), 0.22, 0.24, col_d)
            # Alternating Warren diagonal
            if i % 2 == 0:
                _box_rotated(s, (tx, yba, za), (tx, ytb, zb), 0.18, 0.20, col_d)
            else:
                _box_rotated(s, (tx, yta, za), (tx, ybb, zb), 0.18, 0.20, col_d)
        # End vertical post
        ze = zs[-1]
        ye = _wy(ze) - 0.52
        _box_rotated(s, (tx, ye - TRUSS_DEPTH, ze), (tx, ye, ze), 0.28, 0.28, IRON_DARK)

    # Cross-frames & sway bracing every 2 bays between the two trusses
    for i in range(0, BAY_COUNT + 1, 2):
        z = zs[i]
        yt = _wy(z) - 0.52
        yb = yt - TRUSS_DEPTH
        _box_rotated(s, (-TRUSS_X, yt, z), (TRUSS_X, yt, z), 0.22, 0.24, IRON_MID)
        _box_rotated(s, (-TRUSS_X, yb, z), (TRUSS_X, yb, z), 0.20, 0.20, IRON_DARK)
        if i % 4 == 0:
            _box_rotated(s, (-TRUSS_X, yb, z), (TRUSS_X, yt, z), 0.14, 0.14, IRON_RUST)
            _box_rotated(s, (TRUSS_X, yb, z), (-TRUSS_X, yt, z), 0.14, 0.14, IRON_RUST)

    # Four longitudinal steel stringers directly beneath the timber deck planks
    for sx in (-6.6, -2.2, 2.2, 6.6):
        _box_rotated(s, (sx, _wy(zs[0]) - 0.36, zs[0]), (sx, _wy(zs[-1]) - 0.36, zs[-1]), 0.18, 0.24, IRON_DARK)

    # Pipe rails on both edges with two knocked-out hit gaps for worn canyon character
    hit_gaps = {(-68.0, -52.0, -1.0), (20.0, 36.0, 1.0)}
    for sg in (-1.0, 1.0):
        rx = sg * 11.72
        for i in range(BAY_COUNT):
            za, zb = zs[i], zs[i + 1]
            zm = 0.5 * (za + zb)
            in_gap = any(g0 <= zm <= g1 and gsg == sg for (g0, g1, gsg) in hit_gaps)
            if in_gap:
                continue
            ya, yb = _wy(za), _wy(zb)
            _box_rotated(s, (rx, ya, za), (rx, ya + 1.05, za), 0.06, 0.06, IRON_DARK)
            _box_rotated(s, (rx, ya + 1.02, za), (rx, yb + 1.02, zb), 0.05, 0.05, IRON_MID)
            _box_rotated(s, (rx, ya + 0.55, za), (rx, yb + 0.55, zb), 0.04, 0.04, IRON_MID)

    # Four splayed-leg steel lattice tower bents grounded via park_flume/ground.bin
    for bi, bz in enumerate(BENT_ZS):
        y_top = _bent_top_y(bz)
        half_z_top = 2.6
        # Compute exact local ground height at each of the 4 splayed footing positions
        corners = []
        for sx in (-1.0, 1.0):
            for sz in (-1.0, 1.0):
                top_x = sx * TRUSS_X
                top_z = bz + sz * half_z_top
                # 2-step fixed-point solve for exact batter landing on terrain
                est_len = max(6.0, y_top - _gap_local_ground(top_x, top_z))
                fx, fz = _leg_foot_xz(sx, sz, top_x, top_z, est_len)
                g_y = _gap_local_ground(fx, fz)
                leg_len = max(4.0, y_top - g_y + 1.2)
                fx, fz = _leg_foot_xz(sx, sz, top_x, top_z, leg_len)
                g_y = _gap_local_ground(fx, fz)
                foot_top_y = g_y + 1.4
                foot_bot_y = g_y - 2.6
                # Main splayed corner column
                _box_rotated(s, (top_x, y_top, top_z), (fx, foot_top_y - 0.3, fz), 0.38, 0.38, tone(IRON_MID, IRON_DARK, bi, 0.25))
                # Concrete footing pedestal planted 2.6 m into ground
                bot_r, top_r = 1.65, 1.12
                hull_b = [(fx - bot_r, foot_bot_y, fz - bot_r), (fx + bot_r, foot_bot_y, fz - bot_r),
                          (fx + bot_r, foot_bot_y, fz + bot_r), (fx - bot_r, foot_bot_y, fz + bot_r)]
                hull_t = [(fx - top_r, foot_top_y, fz - top_r), (fx + top_r, foot_top_y, fz - top_r),
                          (fx + top_r, foot_top_y, fz + top_r), (fx - top_r, foot_top_y, fz + top_r)]
                _hull(s, hull_b, hull_t, tone(IRON_CONC, FORM, bi, 0.3))
                corners.append((sx, sz, (top_x, y_top, top_z), (fx, foot_top_y, fz)))

        # Group legs by side for X-bracing tiers
        def pt_at(leg, t):
            p0, p1 = leg[2], leg[3]
            return tuple(p0[k] + (p1[k] - p0[k]) * t for k in range(3))

        # Horizontal + X-bracing tiers scaled by bent height
        avg_h = sum(c[2][1] - c[3][1] for c in corners) / 4.0
        tiers = max(1, min(4, int(round(avg_h / 9.0))))
        pairs = [
            (corners[0], corners[1]),  # -X longitudinal face
            (corners[2], corners[3]),  # +X longitudinal face
            (corners[0], corners[2]),  # -Z transverse face
            (corners[1], corners[3]),  # +Z transverse face
        ]
        for ti in range(tiers):
            t0 = ti / tiers
            t1 = (ti + 1) / tiers
            for c0, c1 in pairs:
                a0, b0 = pt_at(c0, t0), pt_at(c1, t0)
                a1, b1 = pt_at(c0, t1), pt_at(c1, t1)
                _box_rotated(s, a1, b1, 0.16, 0.16, IRON_DARK)
                _box_rotated(s, a0, b1, 0.12, 0.12, IRON_RUST)
                _box_rotated(s, b0, a1, 0.12, 0.12, IRON_RUST)

    # Low concrete abutment wall grounding the high end (+Z slope meet near z=+38)
    az = 36.0
    ay_top = _wy(az) - 0.5
    ag = _gap_local_ground(0.0, az)
    block(s, -TRUSS_X - 1.5, TRUSS_X + 1.5, min(ag - 2.0, ay_top - 4.0), ay_top + 0.1, az - 2.0, az + 2.0, IRON_CONC)


def gap_timber(s):
    """Weathered transverse timber plank deck flush with the collider slope (y = _wy(z))."""
    n = 48
    half_w = GAP_W * 0.5
    plank_t = 0.28
    for j in range(n):
        za = -GAP_L * 0.5 + GAP_L * j / n
        zb = -GAP_L * 0.5 + GAP_L * (j + 1) / n
        # Tiny 0.08 m gap between plank groups reads as real decking without catching the ball
        gap = 0.08 if j % 2 == 1 else 0.0
        z1 = zb - gap
        ya, yb = _wy(za), _wy(z1)
        col = tone(WOOD_DRY, WOOD_MID, j * 3, 0.45) if j % 5 != 0 else tone(WOOD_SPLIT, WOOD_MID, j, 0.35)
        ra = [(-half_w, ya - plank_t, za), (half_w, ya - plank_t, za), (half_w, ya, za), (-half_w, ya, za)]
        rb = [(-half_w, yb - plank_t, z1), (half_w, yb - plank_t, z1), (half_w, yb, z1), (-half_w, yb, z1)]
        _hull(s, ra, rb, col)
    # Heavy edge timber curb beams along both deck margins (flush top)
    for sg in (-1.0, 1.0):
        x0, x1 = sorted((sg * (half_w - 0.6), sg * half_w))
        z0, z1 = -GAP_L * 0.5, GAP_L * 0.5
        y0, y1 = _wy(z0), _wy(z1)
        ra = [(x0, y0 - 0.45, z0), (x1, y0 - 0.45, z0), (x1, y0, z0), (x0, y0, z0)]
        rb = [(x0, y1 - 0.45, z1), (x1, y1 - 0.45, z1), (x1, y1, z1), (x0, y1, z1)]
        _hull(s, ra, rb, WOOD_WET)


def gap_d1_iron(s):
    """Riveted gusset plates at truss joints, base anchor bolts, and lower wind-bracing."""
    zs = _gap_z_stations(BAY_COUNT)
    for sg in (-1.0, 1.0):
        tx = sg * TRUSS_X
        ox = tx + sg * 0.38
        for i in range(BAY_COUNT + 1):
            z = zs[i]
            yt = _wy(z) - 0.52
            yb = yt - TRUSS_DEPTH
            # Top & bottom gusset plates
            block(s, ox - 0.05, ox + 0.05, yt - 0.85, yt + 0.25, z - 0.72, z + 0.72, tone(IRON_DARK, IRON_RUST, i, 0.3))
            block(s, ox - 0.05, ox + 0.05, yb - 0.25, yb + 0.85, z - 0.72, z + 0.72, tone(IRON_DARK, IRON_RUST, i + 1, 0.3))
    # Lower lateral wind X-bracing between truss bottom chords
    for i in range(0, BAY_COUNT, 2):
        za, zb = zs[i], zs[i + 2]
        yba, ybb = _wy(za) - 0.52 - TRUSS_DEPTH, _wy(zb) - 0.52 - TRUSS_DEPTH
        _box_rotated(s, (-TRUSS_X, yba, za), (TRUSS_X, ybb, zb), 0.11, 0.11, IRON_RUST)
        _box_rotated(s, (TRUSS_X, yba, za), (-TRUSS_X, ybb, zb), 0.11, 0.11, IRON_RUST)


def gap_d2_iron(s):
    """Rust/grime bosses, ladder rungs on bent -84, and rail stanchion base flanges."""
    zs = _gap_z_stations(BAY_COUNT)
    for i in range(0, BAY_COUNT + 1, 2):
        z = zs[i]
        yb = _wy(z) - 0.52 - TRUSS_DEPTH
        for sg in (-1.0, 1.0):
            block(s, sg * TRUSS_X - 0.28, sg * TRUSS_X + 0.28, yb - 0.45, yb - 0.34, z - 0.45, z + 0.45, IRON_RUST)
    # Inspection ladder on bent -84 (+X leg side)
    bz = BENT_ZS[1]
    y_top = _bent_top_y(bz)
    g_y = _gap_local_ground(TRUSS_X, bz)
    n_rungs = max(4, int((y_top - g_y) / 1.1))
    for k in range(n_rungs):
        y = g_y + 1.5 + k * 1.1
        if y < y_top:
            t = (y_top - y) / max(1.0, y_top - g_y)
            lx = TRUSS_X + 0.135 * t * (y_top - g_y) + 0.55
            _box_rotated(s, (lx, y, bz - 0.35), (lx, y, bz + 0.35), 0.04, 0.04, IRON_RUST)


def gap_d2_timber(s):
    """Heavy timber wheel guards & bolted splice plates along outer deck edges."""
    zs = _gap_z_stations(11)
    for sg in (-1.0, 1.0):
        x0, x1 = sorted((sg * 10.65, sg * 11.15))
        for i in range(len(zs) - 1):
            if i == 3 and sg < 0:
                continue  # broken gap matches rail hit gap
            za, zb = zs[i] + 0.2, zs[i + 1] - 0.2
            ya, yb = _wy(za), _wy(zb)
            ra = [(x0, ya, za), (x1, ya, za), (x1, ya + 0.016, za), (x0, ya + 0.016, za)]
            rb = [(x0, yb, zb), (x1, yb, zb), (x1, yb + 0.016, zb), (x0, yb + 0.016, zb)]
            _hull(s, ra, rb, tone(WOOD_DRY, WOOD_WET, i, 0.4))


def gap_far_iron(s):
    """Clean lattice silhouette readable against the canyon sky at 500 m."""
    zs = _gap_z_stations(12)
    for sg in (-1.0, 1.0):
        tx = sg * TRUSS_X
        for i in range(12):
            za, zb = zs[i], zs[i + 1]
            yta, ytb = _wy(za) - 0.4, _wy(zb) - 0.4
            yba, ybb = yta - TRUSS_DEPTH, ytb - TRUSS_DEPTH
            _box_rotated(s, (tx, yta, za), (tx, ytb, zb), 0.50, 0.50, IRON_DARK)
            _box_rotated(s, (tx, yba, za), (tx, ybb, zb), 0.48, 0.48, IRON_DARK)
            if i % 2 == 0:
                _box_rotated(s, (tx, yba, za), (tx, ytb, zb), 0.28, 0.28, IRON_MID)
            else:
                _box_rotated(s, (tx, yta, za), (tx, ybb, zb), 0.28, 0.28, IRON_MID)
    # Deck ribbon
    ra = [(-GAP_W * 0.5, _wy(zs[0]) - 0.5, zs[0]), (GAP_W * 0.5, _wy(zs[0]) - 0.5, zs[0]),
          (GAP_W * 0.5, _wy(zs[0]), zs[0]), (-GAP_W * 0.5, _wy(zs[0]), zs[0])]
    rb = [(-GAP_W * 0.5, _wy(zs[-1]) - 0.5, zs[-1]), (GAP_W * 0.5, _wy(zs[-1]) - 0.5, zs[-1]),
          (GAP_W * 0.5, _wy(zs[-1]), zs[-1]), (-GAP_W * 0.5, _wy(zs[-1]), zs[-1])]
    _hull(s, ra, rb, WOOD_MID)
    # 4 splayed-leg bents
    for bi, bz in enumerate(BENT_ZS):
        y_top = _bent_top_y(bz)
        for sx in (-1.0, 1.0):
            for sz in (-1.0, 1.0):
                top_x, top_z = sx * TRUSS_X, bz + sz * 2.5
                est_len = max(6.0, y_top - _gap_local_ground(top_x, top_z))
                fx, fz = _leg_foot_xz(sx, sz, top_x, top_z, est_len)
                g_y = _gap_local_ground(fx, fz) - 2.0
                _box_rotated(s, (top_x, y_top, top_z), (fx, g_y, fz), 0.52, 0.52, IRON_DARK)


# ==============================================================================
# 2. CRIB PIER 24x28x20 — notched squared-timber crib filled with angular stone
# ==============================================================================

CRIB_L, CRIB_H, CRIB_W = 24.0, 28.0, 20.0


def _crib_course_hex(y):
    if y < 3.6:
        return (WOOD_WET, WOOD_MID, 0.25)
    if y < 6.2:
        return (WOOD_MID, WOOD_WET, 0.55)
    return (WOOD_DRY, WOOD_MID, 0.45)


def crib_timber(s):
    hx, hz = CRIB_W * 0.5, CRIB_L * 0.5
    thick = 0.40  # real 40 cm squared timbers
    log_h = 0.52
    overhang = 0.22  # notched log ends proud of corners (within 0.3 m rule)
    # Perimeter + 2 internal tie-wall rows every alternating course, plus -6 m foundation skirt for sloped ground
    for k in range(-6, int(CRIB_H)):
        y0 = k * 1.0 + 0.04
        y1 = y0 + log_h
        lean_ne = max(0.0, (k - 22) / 5.0) * 0.16
        c_a, c_b, c_w = _crib_course_hex(y0)
        if k % 2 == 0:
            for iz, zc in enumerate((-hz + 0.55, -hz * 0.33, hz * 0.33, hz - 0.55)):
                lean_x = lean_ne if iz == 0 else 0.0
                block(s, -hx - overhang, hx + overhang + lean_x, y0, y1, zc - thick * 0.5, zc + thick * 0.5, tone(c_a, WOOD_SPLIT if y0 >= 6.2 else c_b, k + iz, c_w))
        else:
            for ix, xc in enumerate((-hx + 0.55, -hx * 0.33, hx * 0.33, hx - 0.55)):
                lean_z = -lean_ne if ix == 3 else 0.0
                block(s, xc - thick * 0.5, xc + thick * 0.5, y0, y1, -hz - overhang + lean_z, hz + overhang, tone(c_a, c_b, k + ix, c_w))
    # Flush weathered timber cap deck at y = CRIB_H (preserves exact rideable top surface)
    n_planks = 12
    for i in range(n_planks):
        x0 = -hx + CRIB_W * i / n_planks + 0.02
        x1 = -hx + CRIB_W * (i + 1) / n_planks - 0.02
        block(s, x0, x1, CRIB_H - 0.48, CRIB_H, -hz, hz, tone(WOOD_DRY, WOOD_SPLIT, i, 0.4))


def crib_stone(s):
    """Recessed angular cobbles/boulders packed visibly behind every timber course gap."""
    hx, hz = CRIB_W * 0.5, CRIB_L * 0.5
    # Inner stone core recessed right behind the timber face (reaches y=-6 so sloped bench never shows a gap)
    block(s, -hx + 0.62, hx - 0.62, -6.0, CRIB_H - 0.55, -hz + 0.62, hz - 0.62, STONE_DARK)
    # Packed multi-faceted boulders protruding into the gaps between horizontal logs
    seed = 100
    for k in range(-4, int(CRIB_H) - 1, 2):
        yc = k + 0.95
        # West & East faces
        for sg in (-1.0, 1.0):
            for zi in range(5):
                zc = -hz + 2.4 + zi * (CRIB_L - 4.8) / 4.0 + (((_hash(seed, zi, k) % 100) / 100.0) - 0.5) * 0.8
                xc = sg * (hx - 0.62)
                col = tone(STONE_LIGHT, STONE_IRON if k < 6 else STONE_DARK, seed, 0.55)
                _boulder(s, xc, yc, zc, 0.65, 0.58, 1.05, seed, col)
                seed += 1
        # North & South faces
        for sg in (-1.0, 1.0):
            for xi in range(4):
                xc = -hx + 2.4 + xi * (CRIB_W - 4.8) / 3.0 + (((_hash(seed, xi, k) % 100) / 100.0) - 0.5) * 0.8
                zc = sg * (hz - 0.62)
                col = tone(STONE_LIGHT, STONE_DARK, seed, 0.5)
                _boulder(s, xc, yc, zc, 1.05, 0.58, 0.65, seed, col)
                seed += 1


def crib_d1_iron(s):
    """Forged iron corner straps, drift-pin heads, and tie-rod washers at notched corners."""
    hx, hz = CRIB_W * 0.5, CRIB_L * 0.5
    for k in range(1, int(CRIB_H) - 1, 3):
        y = k + 0.30
        for sx in (-1.0, 1.0):
            for sz in (-1.0, 1.0):
                cx = sx * (hx - 0.55)
                cz = sz * (hz - 0.55)
                block(s, cx - 0.14, cx + 0.14, y - 0.06, y + 0.62, sz * (hz + 0.18) - 0.04, sz * (hz + 0.18) + 0.04, IRON_DARK)
                block(s, sx * (hx + 0.18) - 0.04, sx * (hx + 0.18) + 0.04, y - 0.06, y + 0.62, cz - 0.14, cz + 0.14, IRON_RUST)


def crib_d2_timber(s):
    """Timber leveling shims wedged between lower courses."""
    hx, hz = CRIB_W * 0.5, CRIB_L * 0.5
    for k in (1, 3, 5, 9, 14):
        for sg in (-1.0, 1.0):
            block(s, sg * (hx - 0.35) - 0.16, sg * (hx - 0.35) + 0.16, k + 0.56, k + 0.72, -3.5 + k * 0.4, -2.5 + k * 0.4, WOOD_SPLIT)


def crib_d2_stone(s):
    """Loose talus rubble tucked along the wet foot of the crib."""
    hx, hz = CRIB_W * 0.5, CRIB_L * 0.5
    seed = 900
    for sg in (-1.0, 1.0):
        for i in range(6):
            zc = -hz + 1.8 + i * (CRIB_L - 3.6) / 5.0
            _boulder(s, sg * (hx - 0.15), 0.35, zc, 0.55, 0.38, 0.70, seed, tone(STONE_DARK, STONE_LIGHT, seed, 0.4))
            seed += 1
        for i in range(5):
            xc = -hx + 1.8 + i * (CRIB_W - 3.6) / 4.0
            _boulder(s, xc, 0.35, sg * (hz - 0.15), 0.70, 0.38, 0.55, seed, tone(STONE_DARK, STONE_IRON, seed, 0.4))
            seed += 1


# ==============================================================================
# 3. FLUME POUR SPOUT — riveted steel box launder on heavy wall brackets
# ==============================================================================

def _spout_dy(z):
    t = max(0.0, (z - (SPOUT_L - 2.0)) / 2.0)
    return -1.0 * t * t


def spout_iron(s):
    f = FLUME
    # Heavy outer flanged steel box launder matching the FLUME trough cross-section
    zs = [0.0, 2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 13.0, 14.0]
    for j in range(len(zs) - 1):
        za, zb = zs[j], zs[j + 1]
        dya, dyb = _spout_dy(za), _spout_dy(zb)
        col = tone(IRON_MID, IRON_DARK, j, 0.35)
        for side in (-1.0, 1.0):
            # Box launder side plate
            x_in = side * f["wall_in"]
            x_out = side * (f["base_out"] + 0.12)
            x0, x1 = sorted((x_in, x_out))
            ra = [(x0, f["under"], za), (x1, f["under"], za), (x1, f["top"], za), (x0, f["top"], za)]
            rb = [(x0, f["under"], zb), (x1, f["under"], zb), (x1, f["top"], zb), (x0, f["top"], zb)]
            _hull(s, ra, rb, col)
            # Top & bottom angle flange rims
            fx0, fx1 = sorted((side * (f["base_out"] - 0.05), side * (f["base_out"] + 0.34)))
            block(s, fx0, fx1, f["top"] - 0.24, f["top"], za, zb, IRON_DARK)
            block(s, fx0, fx1, f["under"], f["under"] + 0.26, za, zb, IRON_DARK)
        # Heavy bottom steel plate following the curved pour lip
        bot_col = IRON_LIME if za >= 10.0 else tone(IRON_DARK, IRON_MID, j, 0.3)
        ra = [(-f["base_out"] - 0.12, f["under"] + dya, za), (f["base_out"] + 0.12, f["under"] + dya, za),
              (f["base_out"] + 0.12, f["floor_y"] - 0.22 + dya, za), (-f["base_out"] - 0.12, f["floor_y"] - 0.22 + dya, za)]
        rb = [(-f["base_out"] - 0.12, f["under"] + dyb, zb), (f["base_out"] + 0.12, f["under"] + dyb, zb),
              (f["base_out"] + 0.12, f["floor_y"] - 0.22 + dyb, zb), (-f["base_out"] - 0.12, f["floor_y"] - 0.22 + dyb, zb)]
        _hull(s, ra, rb, bot_col)

    # Vertical angle-iron stiffener ribs every 2.0 m along both outer faces + cross-tie soffit beams
    for k, z in enumerate((0.4, 2.5, 5.0, 7.5, 10.0, 12.2)):
        dy = _spout_dy(z)
        for side in (-1.0, 1.0):
            sx0, sx1 = sorted((side * (f["base_out"] + 0.10), side * (f["base_out"] + 0.44)))
            block(s, sx0, sx1, f["under"] - 0.15 + dy, f["top"] - 0.12, z - 0.16, z + 0.16, tone(IRON_DARK, IRON_RUST, k, 0.3))
        block(s, -f["base_out"] - 0.30, f["base_out"] + 0.30, f["under"] - 0.50 + dy, f["under"] + dy, z - 0.22, z + 0.22, IRON_DARK)

    # Flared sharp steel drip lip at the pour end (z = 13.7..14.35)
    de = _spout_dy(SPOUT_L)
    lip_a = [(-f["base_out"] - 0.16, f["under"] + de - 0.38, SPOUT_L - 0.35), (f["base_out"] + 0.16, f["under"] + de - 0.38, SPOUT_L - 0.35),
             (f["base_out"] + 0.16, f["floor_y"] + de - 0.10, SPOUT_L - 0.35), (-f["base_out"] - 0.16, f["floor_y"] + de - 0.10, SPOUT_L - 0.35)]
    lip_b = [(-f["base_out"] - 0.16, f["under"] + de - 0.72, SPOUT_L + 0.32), (f["base_out"] + 0.16, f["under"] + de - 0.72, SPOUT_L + 0.32),
             (f["base_out"] + 0.16, f["floor_y"] + de - 0.22, SPOUT_L + 0.32), (-f["base_out"] - 0.16, f["floor_y"] + de - 0.22, SPOUT_L + 0.32)]
    _hull(s, lip_a, lip_b, IRON_LIME)

    # Heavy triangulated steel knee-brace brackets anchored back into bolted wall plates at z = 0
    for side in (-1.0, 1.0):
        bx = side * 3.15
        # Bolted wall anchor plate at z = 0 (spans well down the wall face)
        block(s, bx - 0.62, bx + 0.62, f["under"] - 4.4, f["under"] + 0.4, -0.35, 0.30, IRON_DARK)
        # Main diagonal compression strut out to z = 10.2 under the launder
        _box_rotated(s, (bx, f["under"] - 3.9, 0.05), (bx, f["under"] - 0.25, 10.2), 0.28, 0.30, IRON_MID)
        # Secondary short brace out to z = 5.4
        _box_rotated(s, (bx, f["under"] - 2.3, 0.05), (bx, f["under"] - 0.25, 5.4), 0.22, 0.22, IRON_RUST)
        # Vertical tie down to diagonal at z = 5.4
        _box_rotated(s, (bx, f["under"] - 2.1, 5.4), (bx, f["under"] - 0.20, 5.4), 0.18, 0.18, IRON_DARK)
    # Cross-bracing between the two knee-brace brackets
    _box_rotated(s, (-3.15, f["under"] - 2.1, 5.4), (3.15, f["under"] - 2.1, 5.4), 0.16, 0.16, IRON_DARK)
    _box_rotated(s, (-3.15, f["under"] - 3.6, 0.2), (3.15, f["under"] - 2.1, 5.4), 0.12, 0.12, IRON_RUST)
    _box_rotated(s, (3.15, f["under"] - 3.6, 0.2), (-3.15, f["under"] - 2.1, 5.4), 0.12, 0.12, IRON_RUST)


def spout_timber(s):
    """Weathered timber wear planks lining the inside floor of the steel launder."""
    f = FLUME
    zs = [0.1, 3.0, 6.0, 9.0, 12.0, 13.0, 13.9]
    for j in range(len(zs) - 1):
        za, zb = zs[j], zs[j + 1]
        dya, dyb = _spout_dy(za), _spout_dy(zb)
        for i in range(4):
            x0 = -f["wall_in"] + 2.0 * f["wall_in"] * i / 4.0 + 0.03
            x1 = -f["wall_in"] + 2.0 * f["wall_in"] * (i + 1) / 4.0 - 0.03
            col = tone(WOOD_WET if za >= 10.0 else WOOD_MID, WOOD_DRY, i + j, 0.35)
            ra = [(x0, f["floor_y"] - 0.22 + dya, za), (x1, f["floor_y"] - 0.22 + dya, za),
                  (x1, f["floor_y"] + dya, za), (x0, f["floor_y"] + dya, za)]
            rb = [(x0, f["floor_y"] - 0.22 + dyb, zb), (x1, f["floor_y"] - 0.22 + dyb, zb),
                  (x1, f["floor_y"] + dyb, zb), (x0, f["floor_y"] + dyb, zb)]
            _hull(s, ra, rb, col)


def spout_d1_iron(s):
    """Raised rivet rows along stiffeners, gussets, and wall anchor bolts."""
    f = FLUME
    for z in (0.4, 2.5, 5.0, 7.5, 10.0, 12.2):
        for side in (-1.0, 1.0):
            ox = side * (f["base_out"] + 0.46)
            for y in (5.0, 6.0, 7.0):
                stud(s, (ox, y, z), (side, 0.0, 0.0), 0.06, 0.05, IRON_DARK, 4)
    for side in (-1.0, 1.0):
        bx = side * 3.15
        for dx in (-0.42, 0.42):
            for y in (f["under"] - 4.0, f["under"] - 2.6, f["under"] - 1.2):
                stud(s, (bx + dx, y, 0.32), (0.0, 0.0, 1.0), 0.09, 0.08, IRON_DARK, 6)


def spout_d2_lime(s):
    """Calcified pale mineral lime streaks hanging along the drip lip & underside."""
    f = FLUME
    de = _spout_dy(SPOUT_L)
    for i, x in enumerate((-1.4, -0.7, 0.0, 0.8, 1.5)):
        ln = 0.55 + (i % 3) * 0.28
        block(s, x - 0.14, x + 0.14, f["under"] + de - 0.72 - ln, f["under"] + de - 0.65, SPOUT_L - 0.22, SPOUT_L + 0.24, tone(LIME_STREAK, LIME_MID, i, 0.3))


def spout_d2_iron(s):
    """Rust boss drips below cross-tie soffit beams."""
    f = FLUME
    for k, z in enumerate((2.5, 5.0, 7.5, 10.0)):
        block(s, -0.35, 0.35, f["under"] - 0.66, f["under"] - 0.50, z - 0.18, z + 0.18, IRON_RUST)


# Map recipe id -> (base slots, detail1 slots, detail2 slots, optional far slots)
GIANT_SPECS = {
    "gap_work_deck": {
        "base": [("gap_work_deck_iron", "sluice_iron", gap_iron), ("gap_work_deck_timber", "timber", gap_timber)],
        "d1": [("gap_work_deck_detail1_iron", "sluice_iron", gap_d1_iron)],
        "d2": [("gap_work_deck_detail2_iron", "sluice_iron", gap_d2_iron), ("gap_work_deck_detail2_timber", "timber", gap_d2_timber)],
        "far": [("gap_work_deck_far_iron", "sluice_iron", gap_far_iron)],
    },
    "crib_pier_24x28x20": {
        "base": [("crib_pier_24x28x20_timber", "canal_timber", crib_timber), ("crib_pier_24x28x20_stone", "canyon_curb", crib_stone)],
        "d1": [("crib_pier_24x28x20_detail1_iron", "sluice_iron", crib_d1_iron)],
        "d2": [("crib_pier_24x28x20_detail2_timber", "canal_timber", crib_d2_timber), ("crib_pier_24x28x20_detail2_stone", "canyon_curb", crib_d2_stone)],
    },
    "flume_pour_spout": {
        "base": [("flume_pour_spout_iron", "sluice_iron", spout_iron), ("flume_pour_spout_timber", "timber", spout_timber)],
        "d1": [("flume_pour_spout_detail1_iron", "sluice_iron", spout_d1_iron)],
        "d2": [("flume_pour_spout_detail2_lime", "canyon_curb", spout_d2_lime), ("flume_pour_spout_detail2_iron", "sluice_iron", spout_d2_iron)],
    },
}
