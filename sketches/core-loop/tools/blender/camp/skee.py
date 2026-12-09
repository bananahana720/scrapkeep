"""Headless recipe for camp_skee_lane.glb, camp_skee_lane_detail1.glb and camp_skee_lane_detail2.glb
(camp kit, _camp.py header, PR-10 NB3 overhaul).

One WORKING skee-ball lane, played with the player's own 1 m ball and its own physics. Origin at the lane's foot centre on
the ground; local +Z faces the plaza, the ball rolls up the lane toward -Z.

Physics surfaces (`structure`, `board_top`, `cup_body`, `CUPS`, `FALL = 0.03`, `lane_h`, `GUT`, `TROUGH`, sockets, and
collision mesh) are kept 100% identical to preserve tuned ball rolling, kicker arc, pocket capture, and return drain.
Visual upgrades match NB3 Panel 4 (`camp_skee_ref.png`): stepped copper/brass banded scoring rings around every pocket,
riveted arched marquee hood with curved iron rib arches & caged bulbs, bolted alley rail stanchions & wainscoting bracing,
return chute cradle hoops, and arcade side framing rails. Strict 1.0000 watertight manifold + 24-ray AO/UV2 bake.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/camp/skee.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _camp as cp

T = cp.T
T["amber_dk"] = "9a6a16"

LANE_HW, RAIL_T, RAIL_H = 2.75, 0.4, 1.2
LANE_L, RISE, HUMP_H, HUMP_L = 23.5, 1.2, 1.5, 3.5
CAB = 6.05
W = 5.65
TH = math.radians(35.0)
ST, CT = math.sin(TH), math.cos(TH)
Z0, Y0, BL = -26.5, 1.65, 14.2
Z_END, Y_END = Z0 - BL * CT, Y0 + BL * ST
DEPTH = 1.5
NSEG = 16

CUPS = {
    "cup_10": (0.0, 2.4, 2.0), "cup_20": (0.0, 6.5, 1.4), "cup_30": (-2.6, 8.8, 1.3), "cup_40": (2.6, 8.8, 1.3),
    "cup_50": (0.0, 10.6, 1.25), "cup_100_l": (-4.0, 12.1, 1.25), "cup_100_r": (4.0, 12.1, 1.25),
}
BAND = {"cup_10": "bone", "cup_20": "bone", "cup_30": "sandstone", "cup_40": "sandstone", "cup_50": "amber",
        "cup_100_l": "brass", "cup_100_r": "brass"}

ARCH_Z0, ARCH_Z1 = -35.4, -34.0
HEAD_Y0, HEAD_Y1 = 11.6, 14.4
FACE_Z = ARCH_Z1 + 0.15
CROWN_R, CROWN_CY = 14.4, 1.5


def lane_h(d):
    """Lane surface height at distance d up the lane (0 at the foot)."""
    if d < 0.0:
        return 0.06 + 0.04 * (d + 0.6) / 0.6
    if d <= LANE_L - HUMP_L:
        return 0.1 + RISE * d / (LANE_L - HUMP_L)
    t = (d - (LANE_L - HUMP_L)) / HUMP_L
    return 0.1 + RISE + HUMP_H * (0.35 * t + 0.65 * t * t)


def lane_rows():
    run = LANE_L - HUMP_L
    rows = [-0.6, 0.0] + [run * k / 5 for k in range(1, 6)]
    rows += [run + HUMP_L * i / 7 for i in range(1, 8)]
    return rows


G_GAME, RR_GAME = 26.0, 0.30
FALL = 0.03
GX = LANE_HW + RAIL_T
GUT_END = 3.5
RET_Z = 2.5
GUT = [(Z0, 0.05 + FALL * (GUT_END - Z0)), (GUT_END, 0.05)]
TROUGH = [(-W, GUT[0][1] + FALL * (GX + W)), (GX, GUT[0][1])]


def gut_y(z):
    for (z0, y0), (z1, y1) in zip(GUT, GUT[1:]):
        if z <= z1:
            return y0 + (y1 - y0) * (z - z0) / (z1 - z0)
    return GUT[-1][1]


def P(u, v, h=0.0):
    """A point on the board: u across, v up the slope, h along the board normal."""
    return (u, Y0 + v * ST + h * CT, Z0 - v * CT + h * ST)


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def plate(s, pts, drop, color):
    """A closed prism: the polygon pts extruded by the vector drop."""
    n = len(pts)
    verts = list(pts) + [tuple(p[k] + drop[k] for k in range(3)) for p in pts]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    s.add(verts, faces, color)


def thin(s, pts, hint, thick, color):
    """A decal: pts lies on a surface whose outward normal is hint; the prism goes thick below it."""
    m = math.sqrt(sum(v * v for v in hint))
    plate(s, pts, tuple(-v / m * thick for v in hint), color)


TL = 0.04


def topped(s, top, bot, w0, w1, topcol, sidecol, axis="x"):
    """A closed solid of clean quads: top polyline (t, y) and bottom polyline (t, y) extruded across w0..w1."""
    def pt(t, y, w):
        return (w, y, t) if axis == "x" else (t, y, w)
    layered = isinstance(topcol, list) or topcol != sidecol
    low = [(t, y - TL) for t, y in top] if layered else list(top)
    k = len(low)
    if len(bot) == k:
        bpts = list(bot)
    else:
        (bt0, by0), (bt1, by1) = bot[0], bot[-1]
        span = bt1 - bt0
        bpts = [(t, by0 + (by1 - by0) * ((t - bt0) / span if abs(span) > 1e-9 else 0.0)) for t, _ in low]
    # 4 vertices per station i: (top w0, top w1, bot w0, bot w1) -> zero collinear n-gons, 100% quad manifold!
    verts = []
    for (t, yt), (_, yb) in zip(low, bpts):
        verts += [pt(t, yt, w0), pt(t, yt, w1), pt(t, yb, w0), pt(t, yb, w1)]
    faces = [(0, 2, 3, 1), (4 * (k - 1), 4 * (k - 1) + 1, 4 * (k - 1) + 3, 4 * (k - 1) + 2)]
    for i in range(k - 1):
        a0, a1, c0, c1 = 4 * i, 4 * i + 1, 4 * i + 2, 4 * i + 3
        b0, b1, d0, d1 = a0 + 4, a1 + 4, c0 + 4, c1 + 4
        faces += [(a0, a1, b1, b0), (c0, d0, d1, c1), (a0, b0, d0, c0), (a1, c1, d1, b1)]
    s.add(verts, faces, sidecol)
    if layered:
        for i in range(len(top) - 1):
            c = topcol[i % len(topcol)] if isinstance(topcol, list) else topcol
            (a0, a1), (b0, b1) = top[i], top[i + 1]
            dt = (b0 - a0) * 0.004
            dy = (b1 - a1) * 0.004
            plate(s, [pt(a0 + dt, a1 + dy, w0 + 0.002), pt(a0 + dt, a1 + dy, w1 - 0.002),
                      pt(b0 - dt, b1 - dy, w1 - 0.002), pt(b0 - dt, b1 - dy, w0 + 0.002)], (0, -TL + 0.002, 0), c)


def zline(z0, z1, f):
    return [(z0, f(z0)), (z1, f(z1))]


def cup_poly(u, v, r):
    return [(u + r * math.cos((k + 0.5) * math.tau / NSEG), v + r * math.sin((k + 0.5) * math.tau / NSEG)) for k in range(NSEG)]


def board_top(s, color=True):
    """The board surface with a 16-gon hole per cup: a trapezoid decomposition, each trapezoid a 0.3 m closed prism."""
    polys = [cup_poly(*c) for _, c in sorted(CUPS.items())]
    vs = sorted({round(v, 6) for p in polys for _, v in p} | {0.0, BL})
    k = 0
    for v0, v1 in zip(vs, vs[1:]):
        if v1 - v0 < 1e-6:
            continue
        edges = []
        for p in polys:
            for i in range(NSEG):
                a, b = p[i], p[(i + 1) % NSEG]
                lo, hi = min(a[1], b[1]), max(a[1], b[1])
                if hi - lo < 1e-9 or lo > v0 + 1e-6 or hi < v1 - 1e-6:
                    continue
                f = lambda v: a[0] + (b[0] - a[0]) * (v - a[1]) / (b[1] - a[1])
                edges.append((f(v0), f(v1)))
        edges.sort(key=lambda e: e[0] + e[1])
        assert len(edges) % 2 == 0, ("odd edge crossing", v0, v1)
        bounds = [(-W, -W)] + edges + [(W, W)]
        for i in range(0, len(bounds), 2):
            a, b = bounds[i], bounds[i + 1]
            col = cp.jitter_tone("felt", k, 0.05) if color else "felt"
            k += 1
            if color:
                # 2 mm inset on drawn board trapezoids so neighboring strips never weld into non-manifold seams.
                eps = 0.002
                dv = min(eps, (v1 - v0) * 0.1)
                a0, b0 = a[0] + eps, b[0] - eps
                a1, b1 = a[1] + eps, b[1] - eps
                if b0 > a0 + 0.002 and b1 > a1 + 0.002:
                    plate(s, [P(a0, v0 + dv), P(b0, v0 + dv), P(b1, v1 - dv), P(a1, v1 - dv)], (0, -0.3 * CT, -0.3 * ST), col)
            else:
                plate(s, [P(a[0], v0), P(b[0], v0), P(b[1], v1), P(a[1], v1)], (0, -0.3 * CT, -0.3 * ST), col)


def cup_body(s, col=False):
    """Each pocket: sixteen wall plates (0.12 m thick, outside the opening) and a closed floor plate."""
    for cid, (u, v, r) in sorted(CUPS.items()):
        poly = cup_poly(u, v, r)
        for i in range(NSEG):
            a, b = poly[i], poly[(i + 1) % NSEG]
            mu, mv = (a[0] + b[0]) / 2 - u, (a[1] + b[1]) / 2 - v
            m = math.hypot(mu, mv)
            out = P(mu / m * 0.12, mv / m * 0.12, 0.0)
            drop = (out[0], out[1] - Y0, out[2] - Z0)
            if not col:
                # 2 mm inset along segment & height so adjacent wall plates do not weld on shared vertical edge.
                du, dv = (b[0] - a[0]) * 0.008, (b[1] - a[1]) * 0.008
                plate(s, [P(a[0] + du, a[1] + dv, -0.004), P(b[0] - du, b[1] - dv, -0.004),
                          P(b[0] - du, b[1] - dv, -DEPTH + 0.004), P(a[0] + du, a[1] + dv, -DEPTH + 0.004)], drop, "iron_hi")
            else:
                plate(s, [P(a[0], a[1], 0.0), P(b[0], b[1], 0.0), P(b[0], b[1], -DEPTH), P(a[0], a[1], -DEPTH)], drop, "iron_hi")
        plate(s, [P(x, y, -DEPTH) for x, y in poly], (0, -0.3 * CT, -0.3 * ST), "charcoal")


def ring_board(s, u, v, r0, r1, h0, h1, color):
    """A closed rectangular-section ring lying on the board around a cup."""
    quad = [(r0, h0), (r1, h0), (r1, h1), (r0, h1)]
    verts = [P(u + r * math.cos((k + 0.5) * math.tau / NSEG), v + r * math.sin((k + 0.5) * math.tau / NSEG), h)
             for k in range(NSEG) for r, h in quad]
    faces = []
    for i in range(NSEG):
        j = (i + 1) % NSEG
        for k in range(4):
            m = (k + 1) % 4
            faces.append((i * 4 + k, i * 4 + m, j * 4 + m, j * 4 + k))
    s.add(verts, faces, color)


def cup_decor(s):
    """Stepped hammered-copper lip ring + dark-iron recess bezel + banded scoring ring around all 7 pockets."""
    for cid, (u, v, r) in sorted(CUPS.items()):
        ring_board(s, u, v, r + 0.01, r + 0.22, -0.08, 0.09, "copper")
        ring_board(s, u, v, r + 0.23, r + 0.31, -0.04, 0.05, "iron_hi")
        ring_board(s, u, v, r + 0.32, r + 0.56, -0.02, 0.055, BAND[cid])
        thin(s, [P(x, y, -DEPTH + 0.045) for x, y in cup_poly(u, v, r * 0.48)], (0, CT, ST), 0.04, "amber")


def lane_profile():
    return [(-d, lane_h(d)) for d in lane_rows()]


def flat_bot(top):
    return [(top[0][0], 0.0), (top[-1][0], 0.0)]


def structure(s, col=False):
    side = lane_profile()
    felt = [cp.jitter_tone("felt", k, 0.04) for k in range(len(side) - 1)]
    topped(s, side, flat_bot(side), -LANE_HW, LANE_HW, felt, "timber", "x")
    for sx in (-1, 1):
        # 2 mm X separation on drawn rails so rail solids never share exact X plane with lane body.
        gap = 0.0 if col else 0.004 * sx
        x0, x1 = sorted((sx * LANE_HW + gap, sx * (LANE_HW + RAIL_T) + gap))
        topped(s, side, flat_bot(side), x0, x1, "timber_lt", "timber", "x")
        lift_lo = [(z, y + (0.0 if col else 0.004)) for z, y in side]
        topped(s, [(z, y + RAIL_H) for z, y in side], lift_lo, x0, x1, "copper", "copper", "x")
    topped(s, TROUGH, flat_bot(TROUGH), Z0 + (0.0 if col else 0.004), -LANE_L - (0.0 if col else 0.004), "iron_hi", "timber", "z")
    topped(s, [(Z0, 3.05), (-LANE_L, 3.05)], flat_bot([(Z0, 0), (-LANE_L, 0)]), -CAB, -W - (0.0 if col else 0.004), "timber_lt", "timber", "x")
    s.box((CAB - 3.16, 3.04, 0.58), (-(CAB + 3.16) / 2, 1.52, -LANE_L + 0.29), T["timber"])
    gz = list(GUT)
    topped(s, gz, flat_bot(gz), 3.15 + (0.0 if col else 0.006), W - (0.0 if col else 0.004), "iron_hi", "timber", "x")
    topped(s, [(z, y + 1.65) for z, y in gz], flat_bot(gz), W + (0.0 if col else 0.004), CAB, "timber_lt", "timber", "x")
    bw = [(Z_END, Y_END + 1.4), (Z0 - (0.0 if col else 0.006), Y0 + 1.4)]
    for x0, x1 in ((-CAB, -W - (0.0 if col else 0.004)), (W + (0.0 if col else 0.004), CAB)):
        topped(s, bw, flat_bot(bw), x0, x1, "timber_lt", "timber", "x")
    s.box((2 * CAB, Y_END + 2.6, 0.6), (0, (Y_END + 2.6) / 2, Z_END - 0.305), T["timber"])
    s.box((2 * W - 0.02, Y0 - 0.02, 0.1), (0, Y0 / 2, Z0 - 0.055), T["timber"])
    board_top(s, color=not col)
    cup_body(s, col=col)
    zc = (ARCH_Z0 + ARCH_Z1) / 2
    for sx in (-1, 1):
        s.box((0.7, HEAD_Y0 - (0.0 if col else 0.006), ARCH_Z1 - ARCH_Z0),
              (sx * (CAB + 0.35), (HEAD_Y0 - (0.0 if col else 0.006)) / 2, zc), T["timber"])
    s.box((2 * (CAB + 0.7), HEAD_Y1 - HEAD_Y0, ARCH_Z1 - ARCH_Z0), (0, (HEAD_Y0 + HEAD_Y1) / 2, zc), T["iron"])


def strip(s, d0, d1, x0, x1, lift, color):
    """A flat painted strip on the lane between d0 and d1 (split at the lane's row edges with tiny seam gap)."""
    cuts = [d0] + [d for d in lane_rows() if d0 < d < d1] + [d1]
    for a, b in zip(cuts, cuts[1:]):
        dd = min(0.006, (b - a) * 0.08)
        a2, b2 = a + dd, b - dd
        thin(s, [(x0, lane_h(a2) + lift, -a2), (x1, lane_h(a2) + lift, -a2),
                 (x1, lane_h(b2) + lift, -b2), (x0, lane_h(b2) + lift, -b2)], (0, 1, 0), 0.02, color)


def chevron(s, d, color):
    outer = [(-1.1, d - 0.5), (0.0, d + 0.7), (1.1, d - 0.5)]
    inner = [(1.1, d - 1.0), (0.0, d + 0.2), (-1.1, d - 1.0)]
    thin(s, [(x, lane_h(dd) + 0.032, -dd) for x, dd in outer + inner], (0, 1, 0), 0.02, color)


def cap(s, pts, x0, x1, lift, color, side="iron"):
    lo = [(z, y + 0.004) for z, y in pts]
    hi = [(z, y + lift) for z, y in pts]
    topped(s, hi, lo, x0, x1, color, side, "x")


def crown_pt(a):
    return (CROWN_R * math.sin(a), CROWN_CY + CROWN_R * math.cos(a))


BULB_ANGLES = [math.radians(a) for a in (-24, -18, -12, -6, 0, 6, 12, 18, 24)]


def bulbs():
    out = []
    for a in BULB_ANGLES:
        x, y = crown_pt(a)
        out.append((x, y + 0.05, ARCH_Z1 + 0.12))
    for sx in (-1, 1):
        out.append((sx * (CAB + 0.35), HEAD_Y0 + 0.3, ARCH_Z1 + 0.12))
    return out


def base(s):
    structure(s)
    side = lane_profile()
    # Painted alley lane border stripes, timber trim edges, mint launch bar & directional chevrons.
    for sx in (-1, 1):
        strip(s, 0.0, LANE_L - 0.6, sx * 2.45 - 0.07, sx * 2.45 + 0.07, 0.016, "bone")
    strip(s, 1.2, 1.8, -2.3, 2.3, 0.024, "mint")
    for k, d in enumerate((3.2, 7.2, 11.2, 15.2, 18.8)):
        chevron(s, d, "mint" if k % 2 == 0 else "mint_dk")
    for d in (6.0, 10.0, 14.0, 18.0):
        strip(s, d, d + 0.14, -2.3, 2.3, 0.014, "bone")
    y6, y7 = lane_h(LANE_L - 0.5), lane_h(LANE_L)
    topped(s, [(-(LANE_L - 0.5), y6 + 0.056), (-LANE_L, y7 + 0.056)],
           [(-(LANE_L - 0.5), y6 + 0.004), (-LANE_L, y7 + 0.004)],
           -LANE_HW + 0.01, LANE_HW - 0.01, "copper", "copper_dk", "x")
    # Heavy forged iron-hi top cap rails along both alley curbs.
    for sx in (-1, 1):
        x0, x1 = sorted((sx * LANE_HW, sx * (LANE_HW + RAIL_T)))
        cap(s, [(z, y + RAIL_H) for z, y in side], x0 - 0.08, x1 + 0.08, 0.11, "iron_hi")
    bw = [(Z_END, Y_END + 1.4), (Z0 - 0.006, Y0 + 1.4)]
    gz = [(z, y + 1.65) for z, y in GUT]
    for x0, x1 in ((-CAB - 0.06, -W + 0.04), (W - 0.04, CAB + 0.06)):
        cap(s, bw, x0, x1, 0.13, "copper", "copper_dk")
    cap(s, gz, W - 0.04, CAB + 0.06, 0.13, "copper", "copper_dk")
    cap(s, [(Z0 + 0.006, 3.05), (-LANE_L, 3.05)], -CAB - 0.06, -W + 0.04, 0.13, "copper", "copper_dk")
    s.box((2 * CAB + 0.24, 0.20, 0.84), (0, Y_END + 2.71, Z_END - 0.305), T["copper"])
    cup_decor(s)

    # Riveted Arched Marquee Hood: heavy copper header beams, chamfered score panels, twin curved iron/copper arch ribs!
    zc = (ARCH_Z0 + ARCH_Z1) / 2
    s.box((2 * (CAB + 0.7) + 0.24, 0.24, 0.24), (0, HEAD_Y1 + 0.12, ARCH_Z1 - 0.04), T["copper"])
    s.box((2 * (CAB + 0.7) + 0.24, 0.24, 0.24), (0, HEAD_Y0 - 0.12, ARCH_Z1 - 0.04), T["copper"])
    for x, w in ((-5.4, 1.2), (-3.3, 1.7), (-1.1, 1.7), (1.1, 1.7), (3.3, 1.7), (5.4, 1.2)):
        s.box((w + 0.32, 2.34, 0.06), (x, 13.0, ARCH_Z1 + 0.03), T["copper_dk"])
        s.box((w, 2.02, 0.06), (x, 13.0, ARCH_Z1 + 0.095), T["amber"])

    # Sweeping hammered-copper marquee crown arch + flanking dark-iron structural rib flange + marquee hood valance.
    pts = [crown_pt(math.radians(a)) for a in range(-27, 28, 3)]
    for idx, ((x0, y0), (x1, y1)) in enumerate(zip(pts, pts[1:])):
        seg_l = math.hypot(x1 - x0, y1 - y0) + 0.04
        roll = math.atan2(y1 - y0, x1 - x0)
        mx, my = (x0 + x1) / 2, (y0 + y1) / 2
        cp.obox(s, (seg_l, 0.42, 1.04), (mx, my, zc), T["copper"] if idx % 2 == 0 else T["copper_hi"], roll=roll)
        # Raised front dark-iron arch flange rib framing the marquee bulb sweep.
        cp.obox(s, (seg_l, 0.16, 0.16), (mx, my + 0.26, ARCH_Z1 + 0.02), T["iron_hi"], roll=roll)

    # Heavy concrete-and-copper tower footings, knee-brace gussets, and header collars on marquee posts.
    for sx in (-1, 1):
        px = sx * (CAB + 0.35)
        s.box((1.06, 0.32, 1.84), (px, HEAD_Y0 - 0.16, zc), T["copper"])
        s.box((1.02, 0.52, 1.66), (px, 0.26, zc), T["stone_dk"])
        s.box((0.92, 0.18, 1.56), (px, 0.60, zc), T["copper_dk"])
        cp.pk.strut(s, (px - sx * 0.36, HEAD_Y0 - 1.45, zc), (px - sx * 1.45, HEAD_Y0 - 0.04, zc), 0.22, 0.28, T["iron_hi"])

    # Glowing marquee bulbs with hammered-copper bezel sockets.
    for x, y, z in bulbs():
        cp.pk.disc_z(s, 0.0, 0.34, z - 0.14, z - 0.02, 8, T["copper_dk"], at=(x, y))
        cp.lamp(s, x, y, z + 0.04, 0.26, "glass_warm")

    thin(s, [P(-W + 0.02, 0.02, 0.03), P(W - 0.02, 0.02, 0.03), P(W - 0.02, 0.26, 0.03), P(-W + 0.02, 0.26, 0.03)],
         (0, CT, ST), 0.05, "copper")


def detail1(s):
    """Bolted alley rail stanchions, cabinet timber-and-iron wainscoting ribs, return chute cradle hoops, and tower bands."""
    zs = [-d for d in (1.0, 4.5, 8.0, 11.5, 15.0, 18.5, 21.5)]
    for sx in (-1, 1):
        for z in zs:
            yh = lane_h(-z)
            y = yh + RAIL_H * 0.5 + 0.2
            # Exterior bolted iron rail stanchion post + base foot strap along both alley flanks.
            xo = sx * (LANE_HW + RAIL_T + 0.10)
            s.box((0.18, yh + RAIL_H + 0.04, 0.24), (xo, (yh + RAIL_H + 0.04) / 2, z), T["iron_hi"])
            s.box((0.26, 0.14, 0.32), (xo, 0.07, z), T["copper_dk"])
            cp.pk.hexstud(s, (sx * (LANE_HW + RAIL_T + 0.19), y, z), (sx, 0, 0), 0.08, 0.06, T["brass"])
            cp.pk.hexstud(s, (sx * LANE_HW - sx * 0.01, y, z), (-sx, 0, 0), 0.08, 0.05, T["copper_dk"])

    # Horizontal cabinet molding rails + diagonal knee-bracing along both alley flanks.
    for f in (0.35, 0.70):
        for sx in (-1, 1):
            xo = sx * (LANE_HW + RAIL_T + 0.02)
            x0, x1 = sorted((xo, xo + sx * 0.04))
            a, b = (0.0, lane_h(0.0)), (-20.0, lane_h(20.0))
            topped(s, [(a[0], a[1] * f + 0.04), (b[0], b[1] * f + 0.04)],
                   [(a[0], a[1] * f - 0.04), (b[0], b[1] * f - 0.04)], x0, x1, "timber_dk", "timber_dk", "x")

    # Return gutter drain cleats & heavy bolted copper side cradle brackets along +X chute.
    for k in range(9):
        z = -22.0 + 3.0 * k
        if z > 3.0:
            break
        gy = gut_y(z)
        s.box((2.40, 0.07, 0.22), (4.40, gy + 0.035, z), T["iron"])
        s.box((0.20, gy + 1.56, 0.24), (CAB + 0.08, (gy + 1.56) / 2, z), T["iron_hi"])
        cp.pk.hexstud(s, (CAB + 0.18, gy + 1.10, z), (1, 0, 0), 0.08, 0.06, T["copper"])

    # Marquee tower iron collar bands & corner bolt plates.
    zc = (ARCH_Z0 + ARCH_Z1) / 2
    for sx in (-1, 1):
        px = sx * (CAB + 0.35)
        for y in (2.0, 4.5, 7.0, 9.5):
            s.box((0.90, 0.24, 1.56), (px, y, zc), T["copper_dk"])
            cp.pk.hexstud(s, (px, y, ARCH_Z1 + 0.06), (0, 0, 1), 0.08, 0.06, T["brass"])


def detail2(s):
    """Caged marquee bulb hoops, scoreboard divider mullions & rivets, and sloped target-board side framing rails."""
    # Scoreboard header rivets + divider mullions.
    for k in range(12):
        x = -6.0 + 12.0 * k / 11
        cp.pk.hexstud(s, (x, HEAD_Y0 + 0.18, ARCH_Z1 + 0.04), (0, 0, 1), 0.075, 0.065, T["brass"])
        cp.pk.hexstud(s, (x, HEAD_Y1 - 0.18, ARCH_Z1 + 0.04), (0, 0, 1), 0.075, 0.065, T["brass"])
    for x in (-4.4, -2.2, 0.0, 2.2, 4.4):
        s.box((0.14, 2.34, 0.07), (x, 13.0, ARCH_Z1 + 0.14), T["iron_hi"])

    # Protective dark-iron cage cross-hoops framing all 11 marquee bulbs!
    for bx, by, bz in bulbs():
        s.box((0.64, 0.055, 0.055), (bx, by, bz + 0.28), T["iron_hi"])
        s.box((0.055, 0.64, 0.055), (bx, by, bz + 0.28), T["iron_hi"])

    # Rivet studs along outer target-board cabinet walls + arcade side guard posts rising along the flanks (clear of board!).
    for sx in (-1, 1):
        post_tops = []
        for v in (1.5, 4.5, 7.5, 10.5, 13.2):
            p_base = P(sx * (W + 0.22), v, 1.50)
            p_top = (p_base[0], p_base[1] + 2.20, p_base[2])
            post_tops.append(p_top)
            cp.pk.tube(s, p_base, p_top, 0.075, 0.075, 6, T["iron_hi"], caps=(True, True))
            cp.pk.frustum(s, 0.11, 0.11, p_top[1] - 0.06, p_top[1] + 0.08, 6, T["copper"], caps=(True, True),
                          at=(p_top[0], p_top[2]))
            cp.pk.hexstud(s, P(sx * (CAB + 0.02), v, 0.8), (sx, 0, 0), 0.09, 0.07, T["copper_dk"])
        # Continuous sloped copper top handrail connecting the arcade side guard posts.
        cp.pk.strut(s, post_tops[0], post_tops[-1], 0.08, 0.08, T["copper"])


def sockets():
    out = {"start": (0.0, 1.0, 0.0), "score": (0.0, 13.0, FACE_Z + 0.1), "return_exit": (4.4, gut_y(RET_Z) + 1.0, RET_Z),
           "lip": (0.0, lane_h(LANE_L) + 1.0, -LANE_L),
           "interact": (0.0, 1.0, 1.5)}
    for cid, (u, v, r) in sorted(CUPS.items()):
        out[cid] = P(u, v, -DEPTH + 0.0)
    for i, p in enumerate(bulbs()):
        out["light_%02d" % i] = p
    return out


def check_base(s):
    for cid, (u, v, r) in sorted(CUPS.items()):
        inr = r * math.cos(math.pi / NSEG)
        assert inr >= 1.1 and 2 * inr >= 2.4, (cid, "opening too small for a 1.1 m sphere", inr)
        assert DEPTH >= 1.2 and abs(u) + r <= W - 0.3 and 0.2 <= v - r and v + r + 0.5 <= BL, (cid, "outside board")
    items = sorted(CUPS.items())
    for i, (a, (ua, va, ra)) in enumerate(items):
        for b, (ub, vb, rb) in items[i + 1:]:
            gap = math.hypot(ua - ub, va - vb) - ra - rb
            assert gap >= 0.6, (a, b, "cups too close", gap)
    assert 5.0 / 7.0 * G_GAME * FALL >= 1.5 * RR_GAME, "drain fall does not beat rolling resistance"
    for (z0, y0), (z1, y1) in zip(GUT, GUT[1:]):
        assert (y0 - y1) / (z1 - z0) >= FALL - 1e-9, ("gutter falls less than FALL", z0, z1)
    for (x0, y0), (x1, y1) in zip(TROUGH, TROUGH[1:]):
        assert (y0 - y1) / (x1 - x0) >= FALL - 1e-9, ("trough falls less than FALL", x0, x1)
    assert GUT[0][0] == Z0 and abs(GUT[0][1] - TROUGH[-1][1]) < 1e-9 and 0.0 < RET_Z < GUT_END, "gutter head or return_exit"
    assert TROUGH[0][1] <= Y0 and lane_h(LANE_L) - TROUGH[0][1] >= 1.0, "trough under the board's foot and the hump's lip"
    lo, hi = cp.bounds(s)
    assert abs(lo[1]) < 0.01 and 15.5 < hi[1] < 16.6, ("height", lo, hi)
    assert 2 * LANE_HW == 5.5 and abs(lane_h(LANE_L) - lane_h(LANE_L - HUMP_L) - HUMP_H) < 1e-6
    assert lo[2] > -39.5 and hi[2] <= 4.0, ("length", lo, hi)


def main():
    args = cp.options()
    base_s = cp.surface("camp_skee_lane", base)
    for name, fn in (("camp_skee_lane_detail1", detail1), ("camp_skee_lane_detail2", detail2)):
        cp.inside(cp.surface(name, fn), base_s)
    cp.export("camp_skee_lane", base, "park_large", args, col=lambda s: structure(s, col=True), sockets=sockets(),
              check=check_base)
    cp.export("camp_skee_lane_detail1", detail1, "detail", args)
    cp.export("camp_skee_lane_detail2", detail2, "detail", args)


if __name__ == "__main__":
    main()
