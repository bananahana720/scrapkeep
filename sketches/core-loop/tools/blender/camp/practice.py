"""Headless recipe for the camp's practice yard: camp_trial_track.glb, camp_trial_arch.glb, camp_sandbox_yard.glb and
camp_call_box.glb (camp kit, _camp.py header, PR-10 NB3 overhaul).

camp_trial_track (park_large): saved-ghost time trial bowl with banked half-pipe turns, rollers, kicker, and entry apron.
Physics sweep, collision mesh, sockets (start, finish, arch, checkpoint_0..3, ghost_00..31), and footprint preserved 100%;
upgraded with stepped copper-capped concrete turn buttresses and bolted apron entry bollards.

camp_trial_arch (gate): riveted concrete-and-steel start/finish gantry arch with steel angle-rib column cages, open-truss
header, framed amber timer display, scalloped twin-tone mint start banner, and three caged medal lanterns (bronze/silver/gold).

camp_sandbox_yard (park_large): fenced circular enemy sandbox with dressed sandstone perimeter curb stones, braced copper
fence posts, lantern-topped entry pillars, reinforced iron-cornered cover bunker, deeply treaded rebound tire stack,
perimeter bolted target frames, and a riveted Fleet cross-bar spawn grate with brass chevrons.

camp_call_box (detail): chunky bolted Fleet requisition dispatch box on fluted iron pedestal with rotary mint selector dial,
printed paper ticket chute, slotted pull-lever quadrant, caged top beacon lantern, and flanged copper pneumatic dispatch pipe.

Strict 1.0000 watertight manifold + 24-ray AO/UV2 bake across all four GLBs.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/camp/practice.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _camp as cp

T = cp.T
pk = cp.pk


def smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3.0 - 2.0 * x)


R = 16.0
STR = 28.0
TZ = 14.0
XS = 16.0
TURN = math.pi * R
LOOP = 2 * STR + 2 * TURN
HALF = 4.5
SLAB = 0.08
BANK_H = 4.0
BANK_U0 = -2.5
START_S = 6.0
RAMP_IN = 10.0
KICK_AT = STR + TURN
CARVE = 1.8
U_TOP = [-4.5, -4.15, -3.9, -2.5, -2.4, -1.5, -0.5, 0.5, 1.5, 2.5, 3.3, 3.9, 4.15, 4.5]
U_COL = [-4.5, -2.5, -0.5, 1.5, 3.3, 4.5]


def pos(s):
    """(x, z, tx, tz) on the loop centre line at path length s (clockwise from above, start straight heading -Z)."""
    s = s % LOOP
    if s < STR:
        return (-XS, TZ - s, 0.0, -1.0)
    s -= STR
    if s < TURN:
        p = s / R
        return (-R * math.cos(p), -TZ - R * math.sin(p), math.sin(p), -math.cos(p))
    s -= TURN
    if s < STR:
        return (XS, -TZ + s, 0.0, 1.0)
    s -= STR
    p = s / R
    return (R * math.cos(p), TZ + R * math.sin(p), -math.sin(p), math.cos(p))


def bank(s):
    """0 on the straights, 1 deep in a turn, blended over RAMP_IN metres across each turn's ends."""
    out = 0.0
    for a in (STR, 2 * STR + TURN):
        for sh in (-LOOP, 0.0, LOOP):
            d = s + sh - a
            out = max(out, smooth((d + 2.0) / RAMP_IN) * smooth((TURN - d + 2.0) / RAMP_IN))
    return out


def hump(s):
    """Rollers on the start straight, the kicker and its landing slope on the far straight."""
    s = s % LOOP
    y = 0.0
    if 10.0 <= s <= 26.0:
        x = s - 10.0
        y += (0.9 if x < 8.0 else 1.1) * math.sin(math.pi * x / 8.0) ** 2
    d = s - KICK_AT
    if 4.0 <= d <= 12.0:
        y += 2.0 * ((d - 4.0) / 8.0) ** 2
    elif 12.0 < d <= 24.0:
        y += 2.0 * (1.0 - (d - 12.0) / 12.0) ** 1.5
    return y


def bank_h(u):
    x = (u - BANK_U0) / (HALF - BANK_U0)
    return BANK_H * x ** 2.2 if x > 0 else 0.0


def deck_y(s, u, b=None):
    b = bank(s) if b is None else b
    return SLAB + hump(s) + b * bank_h(u)


def profile(s, us):
    """The closed cross-section at s as (u, y) points."""
    b = bank(s)
    pts = [(-HALF - 0.5, 0.0)]
    pts += [(u, deck_y(s, u, b)) for u in us]
    ye = deck_y(s, HALF, b) + 0.75 * b
    pts += [(HALF, ye - 0.3 * b), (HALF, ye), (HALF + 0.6 * b, ye), (HALF + 0.6 * b, ye - 0.2 * b), (HALF + 0.6, 0.0)]
    return pts


def frame(s):
    x, z, tx, tz = pos(s)
    return x, z, tz, -tx


def ring(s, us):
    x, z, nx, nz = frame(s)
    return [(x + nx * u, y, z + nz * u) for u, y in profile(s, us)], (nx, nz)


def sample_s(step, dense):
    vals = {round(k * step, 4) for k in range(int(LOOP / step) + 1)}
    for a, b, st in dense:
        k = 0
        while a + k * st <= b + 1e-9:
            vals.add(round(a + k * st, 4))
            k += 1
    return vals


JOINTS = [4.0 + 8.0 * k for k in range(int(LOOP // 8.0) + 1) if abs(4.0 + 8.0 * k - START_S) > 1.5 and 4.0 + 8.0 * k < LOOP]


def track_s(drawn):
    vals = sample_s(1.0, [(KICK_AT + 2.0, KICK_AT + 26.0, 0.5), (8.0, 28.0, 0.5)] if drawn else [])
    if drawn:
        vals |= {round(START_S + d, 4) for d in (-0.7, -0.5, 0.5, 0.7)}
        for j in JOINTS:
            vals |= {round(j + d, 4) for d in (-0.25, -0.06, 0.06, 0.25)}
    return sorted(v for v in vals if 0.0 <= v < LOOP - 1e-3)


def ring_kind(sv):
    if abs(sv - START_S) <= 0.5 + 1e-6:
        return "line"
    if any(abs(sv - j) <= 0.06 + 1e-6 for j in JOINTS):
        return "joint"
    return "plain"


AMBER_U = {-3.9, -2.5, 4.15, 4.5}


def point_colour(sv, kind, j, us):
    nu = len(us)
    slab = int(sv // 8)
    if j == 0 or j >= nu + 4:
        return "concrete_dk"
    if j <= nu:
        u = us[j - 1]
        if j == 1:
            return cp.jitter_tone("concrete", slab, 0.07)
        if kind == "line":
            return "mint"
        if u in AMBER_U:
            return "amber"
        if kind == "joint":
            return "concrete_dk"
        return cp.jitter_tone("concrete", slab, 0.07)
    if j == nu + 1:
        return cp.jitter_tone("concrete_lt", slab, 0.05)
    return "copper"


def sweep(s, svals, us, drawn):
    """The track as ONE closed welded solid: rings of the closed cross-section, coincident points merged."""
    verts, colors, rings = [], [], []
    for sv in svals:
        prof = ring(sv, us)[0]
        kind = ring_kind(sv) if drawn else "plain"
        idx, seen = [], {}
        for j, pt in enumerate(prof):
            key = tuple(round(c, 5) for c in pt)
            if key not in seen:
                seen[key] = len(verts)
                verts.append(pt)
                colors.append(point_colour(sv, kind, j, us) if drawn else "iron")
            idx.append(seen[key])
        rings.append(idx)
    faces = []
    n = len(rings[0])
    for i in range(len(rings)):
        ra, rb = rings[i], rings[(i + 1) % len(rings)]
        for j in range(n):
            k = (j + 1) % n
            quad = [ra[j], ra[k], rb[k], rb[j]]
            quad = [q for m, q in enumerate(quad) if q != quad[m - 1]]
            if len(set(quad)) >= 3:
                faces.append(tuple(quad))
    s.add(verts, faces, colors=colors)


def track_apron(s):
    """The roll-on apron: ground to deck over 6.5 m at the start straight's camp side, chamfered at its edges."""
    z0 = TZ - START_S
    xs = [(-34.5, 0.0), (-28.0, 1.0), (-20.5, 1.0)]
    zs = [(z0 - 5.0, 0.0), (z0 - 4.5, 1.0), (z0 + 4.5, 1.0), (z0 + 5.0, 0.0)]
    verts, cols, top, bot = [], [], {}, {}
    for i in range(3):
        for j in range(4):
            h = max(0.014, SLAB * xs[i][1] * zs[j][1])
            top[i, j] = len(verts)
            verts.append((xs[i][0], h, zs[j][0]))
            cols.append("concrete_dk" if j != 1 and j != 2 else cp.jitter_tone("concrete", 20 + min(i, 1), 0.07))
            bot[i, j] = len(verts)
            verts.append((xs[i][0], 0.0, zs[j][0]))
            cols.append("concrete_dk")
    faces = []

    def add(q):
        q = [v for m, v in enumerate(q) if v != q[m - 1]]
        if len(set(q)) >= 3:
            faces.append(tuple(q))

    for i in range(2):
        for j in range(3):
            add([top[i, j], top[i, j + 1], top[i + 1, j + 1], top[i + 1, j]])
            add([bot[i, j], bot[i + 1, j], bot[i + 1, j + 1], bot[i, j + 1]])
    for i in range(2):
        for j in (0, 3):
            add([top[i, j], top[i + 1, j], bot[i + 1, j], bot[i, j]])
    for j in range(3):
        for i in (0, 2):
            add([top[i, j], bot[i, j], bot[i, j + 1], top[i, j + 1]])
    s.add(verts, faces, colors=cols)
    # Bracketed mint threshold bar + twin unbroken iron-framed amber directional chevrons + entry guide bollards.
    cp.obox(s, (0.94, 0.022, 8.6), (-27.6, SLAB + 0.011, z0), T["iron_hi"])
    cp.obox(s, (0.68, 0.030, 8.3), (-27.6, SLAB + 0.018, z0), T["mint"])
    # Solid closed chevron polygons pointing +X into the start straight, positioned cleanly clear of the arch footing.
    chev_outer = [(-0.82, -1.62), (0.06, -1.62), (0.92, 0.0), (0.06, 1.62), (-0.82, 1.62), (0.04, 0.0)]
    chev_inner = [(-0.62, -1.44), (-0.02, -1.44), (0.76, 0.0), (-0.02, 1.44), (-0.62, 1.44), (0.16, 0.0)]
    for cx in (-25.8, -24.1):
        cp.flat_prism(s, chev_outer, SLAB + 0.006, 0.018, T["iron_hi"], at=(cx, z0))
        cp.flat_prism(s, chev_inner, SLAB + 0.018, 0.020, T["amber"], at=(cx, z0))
    for sz in (-1, 1):
        bx, bz = -27.6, z0 + sz * 4.55
        pk.frustum(s, 0.24, 0.20, SLAB, SLAB + 0.82, 6, T["iron_hi"], caps=(True, True), at=(bx, bz))
        pk.frustum(s, 0.26, 0.26, SLAB + 0.62, SLAB + 0.74, 6, T["copper"], caps=(True, True), at=(bx, bz))


def track_details(s):
    # Surgical high-impact stepped buttress pilasters + hammered-copper cap plates around both banked turns.
    for a in (STR, 2 * STR + TURN):
        d = 8.0
        while d <= TURN - 7.0:
            sv = a + d
            x, z, nx, nz = frame(sv)
            b = bank(sv)
            ye = deck_y(sv, HALF, b) + 0.75 * b
            pk.hexstud(s, (x + nx * (HALF + 0.3), ye, z + nz * (HALF + 0.3)), (0, 1, 0), 0.16, 0.07, T["copper_dk"])
            yaw = math.atan2(nx, nz)
            px, pz = x + nx * (HALF + 1.12), z + nz * (HALF + 1.12)
            cp.obox(s, (0.94, ye - 0.24, 1.04), (px, (ye - 0.24) / 2, pz),
                    cp.jitter_tone("concrete_dk", int(sv), 0.08), yaw=yaw)
            # Copper top cap & concrete base shoe on each outer banking buttress.
            cp.obox(s, (1.06, 0.16, 1.14), (px, ye - 0.16, pz), T["copper"], yaw=yaw)
            cp.obox(s, (1.18, 0.28, 1.28), (px, 0.14, pz), T["stone_dk"], yaw=yaw)
            d += 6.0
    track_apron(s)


def track(s):
    sweep(s, track_s(True), U_TOP, True)
    track_details(s)


def track_col(s):
    sweep(s, track_s(False), U_COL, False)
    z0 = TZ - START_S
    xa = [(-34.5, 0.0), (-28.0, SLAB), (-20.5, SLAB)]
    pts = [(x, h, z) for x, h in xa for z in (z0 - 4.5, z0 + 4.5)] + [(x, 0.0, z) for x, h in xa for z in (z0 - 4.5, z0 + 4.5)]
    s.add(pts, [(0, 2, 3, 1), (2, 4, 5, 3), (6, 7, 9, 8), (8, 9, 11, 10), (0, 2, 8, 6), (2, 4, 10, 8),
                (1, 3, 9, 7), (3, 5, 11, 9), (4, 5, 11, 10)], "iron")


GHOSTS = 32


def racing_line(sv):
    x, z, nx, nz = frame(sv)
    b = bank(sv)
    u = CARVE * b
    return (x + nx * u, deck_y(sv, u, b) + 1.0, z + nz * u)


def centre_point(sv):
    x, z, nx, nz = frame(sv)
    return (x, deck_y(sv, 0.0) + 1.0, z)


def track_sockets():
    x, z, _, _ = pos(START_S)
    out = {"start": (x, 1.0, z), "finish": (x, 1.0, z), "arch": (x, SLAB, z)}
    for k in range(4):
        out["checkpoint_%d" % k] = centre_point(START_S + LOOP * (k + 1) / 4)
    for k in range(GHOSTS):
        out["ghost_%02d" % k] = racing_line(START_S + LOOP * k / GHOSTS)
    return out


def check_track(s):
    x0, z0, _, _ = pos(0.0)
    x1, z1, _, _ = pos(LOOP - 1e-6)
    assert math.hypot(x0 - x1, z0 - z1) < 1e-3, "the loop does not close"
    assert abs(deck_y(0.0, 3.0) - deck_y(LOOP, 3.0)) < 1e-6, "deck height does not close"
    prev = None
    for k in range(int(LOOP * 4) + 1):
        sv = k / 4.0
        for u in (0.0, 4.5):
            p = (frame(sv)[0] + frame(sv)[2] * u, deck_y(sv, u), frame(sv)[1] + frame(sv)[3] * u)
            if u == 0.0:
                cur = p
        if prev is not None:
            assert abs(cur[1] - prev[1]) < 0.35 and math.hypot(cur[0] - prev[0], cur[2] - prev[2]) < 0.3, ("deck gap", sv)
        prev = cur
    gaps = []
    pts = [racing_line(START_S + LOOP * k / GHOSTS) for k in range(GHOSTS)]
    for k in range(GHOSTS):
        a, b = pts[k], pts[(k + 1) % GHOSTS]
        gaps.append(math.dist(a, b))
    assert max(gaps) < 1.35 * min(gaps) and gaps[-1] < 1.35 * min(gaps), ("ghost spacing does not close evenly", gaps)
    lo, hi = cp.bounds(s)
    assert max(abs(lo[0]), abs(hi[0])) <= 38.0 and max(abs(lo[2]), abs(hi[2])) <= 38.0, ("footprint", lo, hi)
    assert hi[0] - lo[0] <= 76.0 and hi[2] - lo[2] <= 76.0
    assert 4.5 <= hi[1] <= 5.4, ("wall height", hi[1])


POST_X = 5.9
CLEAR_Y = 7.2


def arch(s):
    # Stepped concrete plinths, riveted steel-caged concrete columns, and diagonal gantry knee-braces.
    for sx in (-1, 1):
        x = sx * POST_X
        cp.chamfer_box(s, (1.80, 0.34, 1.80), (x, 0.17, 0.0), T["stone_mid"], bevel=0.07)
        cp.chamfer_box(s, (1.52, 0.24, 1.52), (x, 0.44, 0.0), T["concrete_dk"], bevel=0.05)
        for ax in (-0.56, 0.56):
            for az in (-0.56, 0.56):
                pk.hexstud(s, (x + ax, 0.56, az), (0, 1, 0), 0.065, 0.05, T["copper_dk"])
        pk.frustum(s, 0.58, 0.46, 0.52, 7.62, 8, cp.jitter_tone("concrete", 2 + sx, 0.04), caps=(True, True), at=(x, 0))
        # Four vertical steel angle-iron column ribs strapped around each tapered pylon.
        for a in cp.around(4, math.pi / 4):
            pk.strut(s, (x + 0.58 * math.cos(a), 0.56, 0.58 * math.sin(a)),
                     (x + 0.48 * math.cos(a), 7.56, 0.48 * math.sin(a)), 0.11, 0.11, T["iron_hi"])
        for y in (2.0, 3.6, 5.2):
            r_col = 0.55 - (y - 0.5) * 0.017 + 0.06
            pk.frustum(s, r_col, r_col, y, y + 0.12, 8, T["iron"], caps=(True, True), at=(x, 0))
        pk.frustum(s, 0.66, 0.66, 0.60, 1.02, 8, T["copper"], caps=(True, True), at=(x, 0))
        pk.frustum(s, 0.54, 0.54, 6.80, 7.22, 8, T["copper"], caps=(True, True), at=(x, 0))
        cp.chamfer_box(s, (1.48, 0.36, 1.48), (x, 7.78, 0.0), T["iron_hi"], bevel=0.05)
        pk.strut(s, (x - sx * 0.44, 7.24, 0.0), (x - sx * 1.48, 7.82, 0.0), 0.24, 0.42, T["iron"])

    # Heavy riveted steel gantry header with diagonal front/rear truss flanges & copper moldings.
    s.box((13.3, 1.42, 1.02), (0, 8.50, 0), T["iron"])
    for y in (7.80, 9.20):
        s.box((13.56, 0.14, 1.18), (0, y, 0), T["copper"])
    for sx in (-1, 1):
        # Diagonal recessed structural truss struts flanking the central timer panel.
        for k in range(2):
            x0 = sx * (2.85 + k * 1.65)
            x1 = sx * (4.45 + k * 1.65)
            for sz in (-1, 1):
                pk.strut(s, (x0, 7.92, sz * 0.53), (x1, 9.08, sz * 0.53), 0.11, 0.08, T["iron_rim"])
                pk.strut(s, (x0, 9.08, sz * 0.53), (x1, 7.92, sz * 0.53), 0.11, 0.08, T["iron_rim"])
    for k in range(10):
        x = -5.4 + k * 1.2
        if abs(x) < 2.6:
            continue
        for sz in (-1, 1):
            pk.hexstud(s, (x, 8.50, sz * 0.53), (0, 0, sz), 0.09, 0.055, T["brass"])

    # Framed amber timer board with hammered-copper bezel & angled rain visor hood.
    s.box((4.96, 1.18, 0.16), (0, 8.50, 0.56), T["copper"])
    s.box((4.66, 0.94, 0.10), (0, 8.50, 0.62), T["iron_hi"])
    s.box((4.42, 0.76, 0.08), (0, 8.50, 0.66), T["amber"])
    cp.obox(s, (5.04, 0.10, 0.42), (0, 9.10, 0.72), T["copper_dk"], pitch=0.22)

    # Scalloped twin-tone mint start banner hung from copper grommet bar (strictly y >= 7.20 = CLEAR_Y).
    teeth = 14
    w = 12.6 / teeth
    for sz in (-1, 1):
        z = sz * 0.55
        s.box((12.6, 0.28, 0.055), (0, 7.66, z), T["mint"])
        s.box((12.68, 0.07, 0.09), (0, 7.78, z), T["copper_dk"])
        for k in range(teeth):
            x0 = -6.3 + k * w + 0.015
            x1 = -6.3 + (k + 1) * w - 0.015
            col = T["mint"] if k % 2 == 0 else T["mint_dk"]
            pts = [(x0, 7.51, z - 0.025), (x1, 7.51, z - 0.025), ((x0 + x1) / 2, 7.205, z - 0.025),
                   (x0, 7.51, z + 0.025), (x1, 7.51, z + 0.025), ((x0 + x1) / 2, 7.205, z + 0.025)]
            s.add(pts, [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], col)

    # Three sculpted caged medal lanterns (Bronze, Silver, Gold) mounted on stepped copper pedestals.
    for x, bulb, ped in ((-2.6, "copper_hi", "copper_dk"), (0.0, "bone", "iron_hi"), (2.6, "amber_hi", "brass_dk")):
        pk.frustum(s, 0.58, 0.50, 9.26, 9.46, 8, T[ped], caps=(True, True), at=(x, 0))
        pk.frustum(s, 0.44, 0.40, 9.44, 9.54, 8, T["copper"], caps=(True, True), at=(x, 0))
        cp.lamp(s, x, 9.90, 0.0, 0.30, bulb)
        for a in cp.around(4, math.pi / 4):
            bx, bz = 0.44 * math.cos(a), 0.44 * math.sin(a)
            pk.strut(s, (x + bx, 9.48, bz), (x + bx * 0.52, 10.52, bz * 0.52), 0.065, 0.065, T["iron_hi"])
        pk.frustum(s, 0.34, 0.14, 10.48, 10.72, 8, T["copper"], caps=(True, True), at=(x, 0))
        pk.frustum(s, 0.10, 0.04, 10.70, 10.88, 6, T["brass"], caps=(True, True), at=(x, 0))


def arch_col(s):
    for sx in (-1, 1):
        s.box((1.6, 7.9, 1.6), (sx * POST_X, 3.95, 0), T["iron"])


def arch_sockets():
    return {"timer": (0.0, 8.5, 0.66), "light_bronze": (-2.6, 9.9, 0.0), "light_silver": (0.0, 9.9, 0.0),
            "light_gold": (2.6, 9.9, 0.0)}


def check_arch(s):
    lo, hi = cp.bounds(s)
    assert 2 * (POST_X - 0.8) >= 10.0, "clear span"
    below = [v[1] for v in s.verts if abs(v[0]) < POST_X - 0.9 and v[1] < CLEAR_Y - 1e-6]
    assert not below, ("the arch dips under the clear height", min(below))
    assert hi[1] >= 10.0 and lo[1] >= 0.0


FENCE_R = 21.5
FENCE_N = 20
GAP = 4.0 / FENCE_R
FLOOR_R = 22.0
SAND = 0.12
GRATE_AT = (0.0, -15.0)
BLOCK_AT = (-8.5, -4.0)
BLOCK_YAW = 0.4
TYRE_AT = (8.0, -5.5)
CALL_BOX_AT = (6.0, 0.0, 17.6)


def fence_pts():
    step = (math.tau - 2 * GAP) / (FENCE_N - 1)
    return [GAP + k * step for k in range(FENCE_N)]


def rail_band(s, angles, yc, color):
    """A flat band 0.24 tall and 0.08 thick mounted outside the posts, one closed welded polyline."""
    pts = []
    for a in angles:
        rx, rz = math.sin(a), math.cos(a)
        rin, rout = FENCE_R + 0.2, FENCE_R + 0.28
        pts += [(rin * rx, yc - 0.12, rin * rz), (rout * rx, yc - 0.12, rout * rz),
                (rout * rx, yc + 0.12, rout * rz), (rin * rx, yc + 0.12, rin * rz)]
    faces = []
    for i in range(len(angles) - 1):
        for c in range(4):
            d = (c + 1) % 4
            faces.append((4 * i + c, 4 * i + d, 4 * i + 4 + d, 4 * i + 4 + c))
    faces.append((3, 2, 1, 0))
    last = 4 * (len(angles) - 1)
    faces.append((last, last + 1, last + 2, last + 3))
    s.add(pts, faces, color)


def target_frame(s, cx, cz, yaw):
    """A heavy bolted steel practice target stand & banded rebound bullseye disc tucked along the perimeter fence."""
    ca, sa = math.cos(yaw), math.sin(yaw)

    def pt(lx, ly, lz):
        return (cx + lx * ca + lz * sa, ly, cz - lx * sa + lz * ca)

    # Bolted A-frame iron trestle base on ground skids.
    for sx in (-1, 1):
        cp.obox(s, (0.28, 0.14, 1.35), pt(sx * 1.15, SAND + 0.07, 0.0), T["iron"], yaw=yaw)
        pk.strut(s, pt(sx * 1.15, SAND + 0.10, -0.52), pt(sx * 1.15, SAND + 2.48, 0.0), 0.14, 0.14, T["iron_hi"])
        pk.strut(s, pt(sx * 1.15, SAND + 0.10, 0.52), pt(sx * 1.15, SAND + 2.48, 0.0), 0.14, 0.14, T["iron_hi"])
        cp.obox(s, (0.24, 0.18, 0.24), pt(sx * 1.15, SAND + 2.54, 0.0), T["copper"], yaw=yaw)
    pk.tube(s, pt(-1.26, SAND + 2.38, 0.0), pt(1.26, SAND + 2.38, 0.0), 0.075, 0.075, 6, T["copper_dk"], caps=(True, True))
    # Suspended bolted rebound target plate (petrol + copper + amber bullseye, zero hazard red!).
    for sx in (-0.42, 0.42):
        pk.tube(s, pt(sx, SAND + 2.36, 0.0), pt(sx, SAND + 1.88, 0.0), 0.036, 0.036, 6, T["iron"], caps=(True, True))
    cp.obox(s, (1.56, 1.48, 0.16), pt(0.0, SAND + 1.24, 0.0), T["iron_hi"], yaw=yaw)
    cp.obox(s, (1.32, 1.24, 0.20), pt(0.0, SAND + 1.24, 0.0), T["petrol"], yaw=yaw)
    cp.obox(s, (0.86, 0.86, 0.24), pt(0.0, SAND + 1.24, 0.0), T["copper"], yaw=yaw, roll=math.pi / 4)
    cp.obox(s, (0.42, 0.42, 0.28), pt(0.0, SAND + 1.24, 0.0), T["amber"], yaw=yaw, roll=math.pi / 4)


def yard(s):
    n = 20
    pk.frustum(s, FLOOR_R + 0.5, FLOOR_R, 0.0, SAND, n, T["sandstone"], caps=(True, True))
    radii = [0.0, 6.0, 11.0, 16.0, FLOOR_R * math.cos(math.pi / n) - 0.04]
    for i in range(4):
        col = cp.jitter_tone("sand", i, 0.06) if i % 2 == 0 else cp.jitter_tone("plaza", i, 0.04)
        y1 = SAND + 0.012 + 0.004 * i
        if i == 0:
            pk.frustum(s, radii[1], radii[1], SAND - 0.02, y1, n, col, caps=(True, True))
        else:
            pk.ring_y(s, radii[i] + 0.04, radii[i + 1], SAND - 0.02, y1, n, col)

    # Dressed sandstone perimeter curb stones around the circular yard rim + braced copper fence posts.
    angles = fence_pts()
    for i in range(len(angles) - 1):
        a0, a1 = angles[i] + 0.02, angles[i + 1] - 0.02
        cp.disc_y(s, FENCE_R - 0.52, FENCE_R + 0.28, SAND - 0.02, SAND + 0.14, 2,
                  cp.jitter_tone("stone_lt", i, 0.08), arc=(a0, a1))
    for k, a in enumerate(angles):
        px, pz = FENCE_R * math.sin(a), FENCE_R * math.cos(a)
        pk.frustum(s, 0.30, 0.26, 0.0, 0.28, 8, T["stone_dk"], caps=(True, True), at=(px, pz))
        pk.frustum(s, 0.21, 0.16, 0.26, 1.56, 8, T["copper"], caps=(True, True), at=(px, pz))
        pk.frustum(s, 0.22, 0.14, 1.54, 1.66, 8, T["copper_dk"], caps=(True, True), at=(px, pz))
        # Cushioned rebound bumper bollard sleeves on every 3rd inner post.
        if k % 3 == 1:
            pk.frustum(s, 0.26, 0.26, 0.54, 0.96, 8, T["iron_hi"], caps=(True, True), at=(px, pz))
    rail_band(s, angles, 0.62, T["iron"])
    rail_band(s, angles, 1.22, T["iron_hi"])

    # Heavy stone-and-copper entry gate pillars flanking the +Z opening with hooded lanterns (keep hi[1] < 2.95!).
    for sx, a in ((-1, -GAP), (1, GAP)):
        x = FENCE_R * math.sin(a) + sx * 0.62
        z = FENCE_R * math.cos(a)
        cp.chamfer_box(s, (0.94, 0.32, 0.94), (x, 0.16, z), T["stone_dk"], bevel=0.05)
        cp.chamfer_box(s, (0.74, 1.66, 0.74), (x, 1.12, z), T["stone_mid"], bevel=0.05)
        cp.chamfer_box(s, (0.86, 0.16, 0.86), (x, 2.02, z), T["copper"], bevel=0.04)
        cp.lantern_cage(s, x, 2.38, z, r=0.16, h=0.40, hood_col="copper_dk", bar_col="iron_hi", bulb_col="glass_warm")

    # Bolted practice target frames tucked cleanly inside the left & right flanks of the circular yard.
    target_frame(s, -16.8, -1.5, math.radians(78))
    target_frame(s, 16.8, -1.5, math.radians(-78))

    # Upgraded Hard Cover Concrete Bunker Block (BLOCK_AT) with iron corner armor & amber chevron stripes.
    bx, bz = BLOCK_AT
    cp.obox(s, (3.00, 1.48, 1.60), (bx, 0.74 + SAND, bz), cp.jitter_tone("concrete", 3, 0.05), yaw=BLOCK_YAW)
    for dy in (0.48, 1.00):
        cp.obox(s, (3.06, 0.07, 1.66), (bx, dy + SAND, bz), T["concrete_dk"], yaw=BLOCK_YAW)
    cp.obox(s, (3.24, 0.16, 1.84), (bx, 1.56 + SAND, bz), T["concrete_lt"], yaw=BLOCK_YAW)
    # Bolted dark-iron vertical corner bumper guards on all 4 corners of the bunker cover wall.
    ca, sa = math.cos(BLOCK_YAW), math.sin(BLOCK_YAW)
    for sx in (-1, 1):
        for sz in (-1, 1):
            ox, oz = sx * 1.48, sz * 0.78
            cp.obox(s, (0.20, 1.50, 0.20), (bx + ox * ca + oz * sa, 0.75 + SAND, bz - ox * sa + oz * ca),
                    T["iron_hi"], yaw=BLOCK_YAW)
    # Painted amber-and-iron target chevron accent on the bunker's +Z face.
    cp.obox(s, (1.42, 0.24, 0.04), (bx + 0.82 * sa, 0.86 + SAND, bz + 0.82 * ca), T["amber"], yaw=BLOCK_YAW)

    # Upgraded Deeply-Treaded Rebound Tire Stack (TYRE_AT).
    tx, tz = TYRE_AT
    for k in range(3):
        y0 = SAND + k * 0.56
        ox = tx + 0.045 * k
        pk.frustum(s, 0.96, 1.02, y0, y0 + 0.28, 12, cp.jitter_tone("charcoal", k, 0.09), caps=(True, True), at=(ox, tz))
        pk.frustum(s, 1.02, 0.96, y0 + 0.26, y0 + 0.54, 12, T["iron"], caps=(True, True), at=(ox, tz))
        pk.ring_y(s, 0.54, 0.92, y0 + 0.48, y0 + 0.57, 12, T["iron_hi"], at=(ox, tz))
        # Raised rubber tread blocks around each tire's outer circumference.
        for j in range(8):
            ang = math.tau * j / 8 + k * 0.35
            cp.obox(s, (0.22, 0.36, 0.09), (ox + 1.01 * math.sin(ang), y0 + 0.27, tz + 1.01 * math.cos(ang)),
                    T["charcoal"], yaw=-ang)
    pk.frustum(s, 0.48, 0.48, SAND + 1.62, SAND + 1.70, 10, T["copper_dk"], caps=(True, True), at=(tx + 0.09, tz))

    # Riveted Fleet Cross-Bar Spawn Grate (GRATE_AT) with 16 hex bolts & hammered-brass Fleet chevrons.
    gx, gz = GRATE_AT
    pk.frustum(s, 3.34, 3.12, SAND, SAND + 0.20, 16, T["stone_mid"], caps=(True, True), at=GRATE_AT)
    pk.frustum(s, 2.98, 2.98, SAND + 0.16, SAND + 0.205, 16, T["charcoal"], caps=(True, True), at=GRATE_AT)
    pk.ring_y(s, 2.70, 3.08, SAND + 0.19, SAND + 0.31, 16, T["copper"], at=GRATE_AT)
    for k in range(16):
        ang = math.tau * k / 16
        pk.hexstud(s, (gx + 2.89 * math.sin(ang), SAND + 0.31, gz + 2.89 * math.cos(ang)), (0, 1, 0), 0.09, 0.04, T["brass"])
    for k in range(-2, 3):
        off = k * 1.0
        half = math.sqrt(max(2.74 ** 2 - off * off, 0.0))
        cp.obox(s, (0.20, 0.12, half * 2), (gx + off, SAND + 0.27, gz), T["iron_hi"] if k % 2 else T["iron"])
        if k != 0:
            cp.obox(s, (half * 2, 0.09, 0.16), (gx, SAND + 0.25, gz + off), T["iron"])
    pk.frustum(s, 1.28, 1.22, SAND + 0.24, SAND + 0.36, 12, T["iron"], caps=(True, True), at=GRATE_AT)
    chev = [(-1.0, 0.45), (0.0, -0.5), (1.0, 0.45), (1.0, 1.0), (0.0, 0.05), (-1.0, 1.0)]
    for dz in (-0.55, 0.45):
        cp.flat_prism(s, chev, SAND + 0.355, 0.032, T["brass"], at=(gx, gz + dz))

    # Concrete dispatch pad under call_box socket.
    cx, _, cz = CALL_BOX_AT
    cp.chamfer_box(s, (2.48, 0.08, 2.08), (cx, SAND + 0.04, cz), T["stone_lt"], bevel=0.03)


def yard_col(s):
    angles = fence_pts()
    for a in angles:
        x, z = FENCE_R * math.sin(a), FENCE_R * math.cos(a)
        cp.obox(s, (0.4, 1.55, 0.4), (x, 0.775, z), "iron", yaw=a)
    for i in range(len(angles) - 1):
        a0, a1 = angles[i], angles[i + 1]
        p0 = (FENCE_R * math.sin(a0), FENCE_R * math.cos(a0))
        p1 = (FENCE_R * math.sin(a1), FENCE_R * math.cos(a1))
        mid = ((p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2)
        length = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
        cp.obox(s, (0.2, 0.9, length), (mid[0] * 1.012, 0.8, mid[1] * 1.012), "iron", yaw=math.atan2(p1[0] - p0[0], p1[1] - p0[1]))
    bx, bz = BLOCK_AT
    cp.obox(s, (3.0, 1.5, 1.6), (bx, 0.75 + SAND, bz), "iron", yaw=BLOCK_YAW)
    tx, tz = TYRE_AT
    pk.frustum(s, 0.95, 1.0, SAND, SAND + 1.65, 10, T["iron"], caps=(True, True), at=(tx, tz))


def yard_sockets():
    gx, gz = GRATE_AT
    out = {"entry": (0.0, 1.0, FENCE_R), "spawn_pad": (gx, SAND + 0.36, gz), "call_box": CALL_BOX_AT}
    for k in range(4):
        a = math.tau * (k + 0.5) / 4
        out["enemy_spawn_%d" % k] = (gx + 1.9 * math.sin(a), SAND + 0.5, gz + 1.9 * math.cos(a))
    return out


def check_yard(s):
    lo, hi = cp.bounds(s)
    assert max(abs(lo[0]), abs(hi[0]), abs(lo[2]), abs(hi[2])) <= 23.0, ("yard extent", lo, hi)
    assert hi[1] < 3.0


def call_box(s):
    # Stepped chamfered concrete pedestal + anchor bolts + flanged iron dispatch column.
    cp.chamfer_box(s, (1.38, 0.24, 1.38), (0, 0.12, 0), T["stone_mid"], bevel=0.05)
    cp.chamfer_box(s, (1.12, 0.10, 1.12), (0, 0.28, 0), T["concrete_dk"], bevel=0.03)
    for sx in (-1, 1):
        for sz in (-1, 1):
            pk.hexstud(s, (sx * 0.44, 0.33, sz * 0.44), (0, 1, 0), 0.045, 0.035, T["copper_dk"])
    pk.frustum(s, 0.28, 0.24, 0.32, 1.14, 8, T["iron"], caps=(True, True))
    pk.frustum(s, 0.35, 0.35, 0.48, 0.62, 8, T["copper"], caps=(True, True))
    pk.frustum(s, 0.32, 0.32, 0.96, 1.08, 8, T["copper_dk"], caps=(True, True))

    # Riveted dispatch box body with copper armor frame, angled rain hood & stamped Fleet brass tag.
    s.box((1.52, 1.10, 0.82), (0, 1.66, 0), T["petrol_dk"])
    for y in (1.12, 2.20):
        s.box((1.62, 0.11, 0.90), (0, y, 0), T["copper"])
    for sx in (-1, 1):
        s.box((0.11, 1.08, 0.90), (sx * 0.76, 1.66, 0), T["copper_dk"])
        for ry in (1.32, 1.66, 2.00):
            pk.hexstud(s, (sx * 0.76, ry, 0.46), (0, 0, 1), 0.035, 0.025, T["brass"])
    cp.obox(s, (1.68, 0.08, 0.34), (0, 2.24, 0.52), T["iron_hi"], pitch=0.18)

    # Stamped brass Fleet header tag with solid 3D chevron emblem (closed watertight bars!).
    s.box((1.02, 0.26, 0.05), (0, 2.00, 0.42), T["brass"])
    for sx in (-1, 1):
        pk.bar_xy(s, (sx * 0.14, 2.00), sx * math.radians(52), 0.26, 0.055, 0.44, 0.47, T["iron"])

    # Deep rotary enemy selector dial with copper bezel, 8 tick pips, mint indicator pointer & brass center knob.
    dc = (-0.32, 1.52)
    pk.disc_z(s, 0, 0.42, 0.40, 0.49, 16, T["copper"], at=dc)
    pk.disc_z(s, 0, 0.33, 0.48, 0.53, 16, T["parchment"], at=dc)
    for k in range(8):
        a = math.tau * k / 8 + math.pi / 8
        pk.bar_xy(s, (dc[0] + 0.25 * math.sin(a), dc[1] + 0.25 * math.cos(a)), -a, 0.075, 0.036, 0.52, 0.55, T["charcoal"])
    pk.bar_xy(s, (dc[0] + 0.10 * math.sin(0.6), dc[1] + 0.10 * math.cos(0.6)), -0.6, 0.32, 0.075, 0.52, 0.59, T["mint"])
    pk.disc_z(s, 0, 0.08, 0.58, 0.64, 8, T["brass"], at=dc)

    # Recessed dispatch paper ticket slot + protruding printed requisition slip.
    s.box((0.54, 0.11, 0.06), (0.38, 1.50, 0.42), T["iron"])
    s.box((0.36, 0.36, 0.028), (0.38, 1.38, 0.45), T["ledger"])
    s.box((0.26, 0.035, 0.025), (0.38, 1.42, 0.465), T["copper_dk"])
    s.box((0.36, 0.035, 0.032), (0.38, 1.20, 0.455), T["bone"])

    # Slotted heavy iron side lever quadrant + copper handle + luminous mint spherical pull grip.
    s.box((0.12, 1.12, 0.52), (0.86, 1.75, 0), T["iron_hi"])
    s.box((0.05, 0.82, 0.15), (0.93, 1.78, 0), T["charcoal"])
    pk.strut(s, (0.96, 1.40, 0), (1.25, 2.50, 0), 0.15, 0.15, T["copper"])
    pk.tube(s, (0.96, 1.40, -0.10), (0.96, 1.40, 0.10), 0.15, 0.15, 8, T["brass_dk"], caps=(True, True))
    cp.lamp(s, 1.27, 2.62, 0.0, 0.21, "mint")

    # Caged top dispatch beacon lantern right at light_0 = (0.0, 2.68, 0.0).
    pk.frustum(s, 0.34, 0.28, 2.22, 2.38, 8, T["copper"], caps=(True, True))
    cp.lantern_cage(s, 0.0, 2.68, 0.0, r=0.22, h=0.52, hood_col="copper_dk", bar_col="iron_hi", bulb_col="glass_warm")

    # Flanged copper pneumatic dispatch tube diving into a chamfered ground manifold collar.
    way = [(0.3, 1.9, -0.40), (0.3, 1.9, -0.95), (0.3, 1.65, -1.20), (0.3, 0.55, -1.20), (0.3, 0.30, -1.45), (0.3, 0.30, -2.35)]
    cp.pipe_run(s, way, r=0.11, segs=8, color="copper", flange_color="copper_dk")
    cp.chamfer_box(s, (1.02, 0.34, 1.02), (0.3, 0.17, -2.50), T["stone_mid"], bevel=0.05)
    pk.frustum(s, 0.22, 0.20, 0.32, 0.40, 8, T["iron_hi"], caps=(True, True), at=(0.3, -2.50))
    pk.strut(s, (0.0, 1.00, -0.22), (0.3, 1.90, -0.42), 0.10, 0.10, T["iron_hi"])


def call_box_col(s):
    s.box((0.6, 1.2, 0.6), (0, 0.6, 0), T["iron"])
    s.box((1.6, 1.1, 0.9), (0, 1.65, 0), T["iron"])


def call_box_sockets():
    return {"interact": (0.0, 1.0, 1.7), "dial": (-0.32, 1.52, 0.62), "lever": (1.25, 2.5, 0.0), "light_0": (0.0, 2.68, 0.0)}


def check_call_box(s):
    lo, hi = cp.bounds(s)
    assert lo[1] >= -1e-6 and hi[1] < 3.6 and hi[2] <= 1.0 and lo[2] >= -3.1, (lo, hi)


def main():
    args = cp.options()
    cp.export("camp_trial_track", track, "park_large", args, col=track_col, sockets=track_sockets(), check=check_track)
    cp.export("camp_trial_arch", arch, "gate", args, col=arch_col, sockets=arch_sockets(), check=check_arch)
    cp.export("camp_sandbox_yard", yard, "park_large", args, col=yard_col, sockets=yard_sockets(), check=check_yard)
    cp.export("camp_call_box", call_box, "detail", args, col=call_box_col, sockets=call_box_sockets(), check=check_call_box)


if __name__ == "__main__":
    main()
