"""Bottle kiln: bottle_kiln.glb, _lod1, _lod2 and the walled-up door kiln_wicket.glb.

The wall follows BOTTLE in src/world/heat_works.gd, the profile the ball touches, read from that file. Points here are in
Godot's axes: y up, the door toward +z, the origin in the middle of the kiln's box. Every face carries UVs in metres, so the
brick of the game runs in level courses round the wall. Vertex colour: R ash, G wet, B soot.

Nodes: StumpOut, StumpIn, CrownOut, CrownIn (the insides are drawn alone while a ball is in there), Belt_0 to Belt_6 from the
foot up, Break (the torn edge a burst kiln shows) and Piece_0 to Piece_9 (what flies off).

Run: python3 bottle_kiln.py --out <glb_dir>     (Blender 5.2 as a module, or blender -b -P)
"""
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import _kilns_common as kc  # noqa: E402

RADIUS, HEIGHT = 11.0, 26.0
WORKS = open(os.path.join(HERE, "../../../src/world/heat_works.gd"), encoding="utf-8").read()


def number(name):
    return int(re.search(rf"const {name} := (\d+)", WORKS).group(1))


PROFILE = [(float(a) * RADIUS, float(b) * HEIGHT) for a, b in
           re.findall(r"\[([\d.]+), ([\d.]+)\]", re.search(r"const BOTTLE := \[(.*)\]", WORKS).group(1))]
STUMP_Y = PROFILE[number("STUMP_RINGS")][1]
DOOR_Y = PROFILE[number("DOOR_RINGS")][1]
DOOR_A = math.pi * number("DOOR_SIDES") / number("BOTTLE_SIDES")
DOOR_HALF = math.sin(DOOR_A) * RADIUS
# The arch lies as much over the straight top of the solid as under it.
ARCH_LOW, ARCH_HIGH = DOOR_Y - 0.36, DOOR_Y + 0.36
WALL = 0.27
UNDER = 1.6
BELTS = 7
PIECES = 10
COURSE = 0.25
LEVELS = [{"cols": 120, "step": 0.5, "small": True, "tag": ""}, {"cols": 60, "step": 0.75, "small": False, "tag": "_lod1"},
          {"cols": 30, "step": 0.0, "small": False, "tag": "_lod2"}]


def radius(y):
    if y <= 0.0:
        return RADIUS
    for (r0, y0), (r1, y1) in zip(PROFILE, PROFILE[1:]):
        if y <= y1:
            return r0 + (r1 - r0) * (y - y0) / (y1 - y0)
    return PROFILE[-1][0]


def at(a, y, r):
    return (math.sin(a) * r, y, math.cos(a) * r)


def arch(a):
    """Height of the door's opening at that angle, 0 beside it."""
    if abs(a) >= DOOR_A - 1e-6:
        return -UNDER
    x = math.sin(a) / math.sin(DOOR_A)
    return ARCH_LOW + (ARCH_HIGH - ARCH_LOW) * math.sqrt(max(0.0, 1.0 - x * x))


def noise(a, k):
    return 0.5 + 0.25 * math.sin(a * 5.0 + k) + 0.25 * math.sin(a * 11.0 + k * 2.3)


FIRES = [math.radians(d) for d in (52, 94, 137, 180, 223, 266, 308)]
SPY = [math.radians(d) for d in (30, 73, 115, 158, 202, 245, 287, 330)]


def soot(a, y):
    """Smoke climbs out of the door, the fire mouths and the neck, and thins as it goes."""
    a = (a + math.pi) % math.tau - math.pi
    out = 0.0
    lick = max(0.0, 1.0 - abs(a) / (DOOR_A * 1.5))
    if y > DOOR_Y - 1.5:
        out = max(out, lick ** 0.6 * max(0.0, 1.0 - (y - DOOR_Y) / (6.0 + 6.0 * noise(a * 3.0, 1.0))))
    for f in FIRES:
        off = abs((a - f + math.pi) % math.tau - math.pi) * RADIUS
        if y > 1.3:
            out = max(out, max(0.0, 1.0 - off / 2.1) * max(0.0, 1.0 - (y - 1.6) / (3.5 + 4.0 * noise(f, 3.0))))
    out = max(out, max(0.0, (y - 17.5 - 4.0 * noise(a, 7.0)) / 5.0))
    return min(1.0, out * 1.25)


def angles(cols):
    """Even steps round the wall with the jambs of the door among them."""
    out = [-DOOR_A + 2.0 * DOOR_A * i / max(4, cols // 8) for i in range(max(4, cols // 8))]
    rest = cols - len(out)
    return out + [DOOR_A + (math.tau - 2.0 * DOOR_A) * i / rest for i in range(rest + 1)]


def ledges(step):
    """[y, radius] up the outside. From the shoulder up each band of courses steps in, so it corbels like laid brick."""
    out = [(-UNDER, RADIUS + 0.05)]
    # A plinth, then the plain drum.
    out += [(0.75, RADIUS + 0.22), (0.95, RADIUS + 0.06), (STUMP_Y, RADIUS + 0.04)]
    out[0] = (-UNDER, RADIUS + 0.22)
    # A band of three courses that stands out where the shoulder begins.
    for up, stand in ((DOOR_Y + 0.75, 0.04), (DOOR_Y + 0.75, 0.12), (DOOR_Y + 1.0, 0.13), (DOOR_Y + 1.0, 0.22), (DOOR_Y + 1.35, 0.22)):
        out.append((up, radius(min(up, DOOR_Y)) + stand - (0.0 if up <= DOOR_Y else RADIUS - radius(up))))
    y = DOOR_Y + 1.35
    if step <= 0.0:
        out += [(yy, rr + 0.05) for rr, yy in PROFILE if y < yy < 24.0]
        y = 24.2
    while y < 24.2:
        top = min(24.2, y + step)
        r = radius((y + top) * 0.5) + 0.05
        out += [(y, r), (top, r)]
        y = top
    # The rim: courses that stand out one over the other, a worn lip, and the bore.
    for y0, y1, stand in ((24.2, 24.7, 0.16), (24.7, 25.2, 0.26), (25.2, 25.75, 0.29), (25.75, 26.0, 0.14)):
        r = radius((y0 + y1) * 0.5) + stand
        out += [(y0, r), (y1, r)]
    return out


def wall(part, rings, cols, y_from, y_to, side):
    ways = angles(cols)
    n = 0.0
    for (y0, r0), (y1, r1) in zip(rings, rings[1:]):
        n0 = n
        n += math.hypot(y1 - y0, r1 - r0)
        if y1 <= y_from or y0 >= y_to:
            continue
        for a0, a1 in zip(ways, ways[1:]):
            mid = (a0 + a1) * 0.5
            open_to = [arch(a0), arch(a1)] if abs(mid) < DOOR_A else [-99.0, -99.0]
            if abs(mid) < DOOR_A:
                open_to = [ARCH_LOW if abs(a) >= DOOR_A - 1e-6 else arch(a) for a in (a0, a1)]
            q = []
            for a, y, r, low in ((a0, y0, r0, open_to[0]), (a1, y0, r0, open_to[1]), (a1, y1, r1, open_to[1]), (a0, y1, r1, open_to[0])):
                lift = max(y, low, y_from)
                lift = min(lift, max(y_to, y_from))
                rr = r if abs(y1 - y0) < 1e-6 or lift == y else r0 + (r1 - r0) * min(1.0, max(0.0, (lift - y0) / (y1 - y0)))
                q.append((a, lift, rr))
            if y0 == y1 and y0 < max(open_to):
                continue
            pts = [at(*c) for c in q]
            out = (math.sin(mid) * side, 0.0001 if y1 > y0 else (1.0 if (r1 - r0) * side < 0 else -1.0), math.cos(mid) * side)
            if y0 == y1:
                out = (0.0, 1.0 if (r1 - r0) * side < 0 else -1.0, 0.0)
            uv, col = [], []
            for (a, y, r), across in zip(q, (0, 0, 1, 1)):
                uv.append((a * RADIUS * max(0.35, round(radius((y0 + y1) * 0.5) / RADIUS * 4.0) / 4.0), y if y0 != y1 else y + (r - r0)))
                ash = 0.75 if y0 == y1 and out[1] > 0 else 0.55 * max(0.0, 1.0 - y / 1.5) if side > 0 else 0.0
                black = soot(a, y) if side > 0 else 0.55 + 0.4 * min(1.0, y / HEIGHT)
                col.append((ash, 0.0, min(1.0, black)))
            part.face("fired_brick" if side > 0 else "soot_brick", pts, out, uv, col)


def reveal(part, y0, y1):
    """The thickness of the wall in the door's jambs."""
    for s in (-1.0, 1.0):
        a = s * DOOR_A
        ro, ri = RADIUS + 0.05, RADIUS - WALL
        part.face("fired_brick", [at(a, y0, ro), at(a, y1, ro), at(a, y1, ri), at(a, y0, ri)], (-s * math.cos(a), 0.0, math.sin(abs(a))),
                  [(0.0, y0), (0.0, y1), (0.4, y1), (0.4, y0)], (0.0, 0.0, 0.6))


def door(stump, crown, small):
    """Voussoirs over the arch, brick quoins beside it, and a riveted iron frame."""
    r = RADIUS + 0.04
    # The frame's inner edge is the opening's.
    n = 18 if small else 9
    edge = []
    for i in range(n + 1):
        a = -DOOR_A + 2.0 * DOOR_A * i / n
        edge.append((a, ARCH_LOW if i in (0, n) else arch(a)))
    for i in range(n):
        (a0, y0), (a1, y1) = edge[i], edge[i + 1]
        a, y = (a0 + a1) * 0.5, (y0 + y1) * 0.5
        long = math.hypot((a1 - a0) * r, y1 - y0)
        lean = math.atan2(y1 - y0, (a1 - a0) * r)
        fan = 0.32 * (a / DOOR_A)
        key = i in (n // 2, n // 2 - 1)
        deep = 0.82 if key else 0.74
        up = (y + 0.28 + deep * 0.5)
        crown.block("fired_brick", at(a, up, radius(up) + 0.05), (long * 0.95 + abs(fan) * 0.08, deep, 0.3 + (0.05 if key else 0.0)), a, -fan + lean * 0.3,
                    (0.12, 0.0, 0.45 + 0.4 * (i % 3) / 2.0), True)
        rim = radius(y + 0.13) + 0.1
        crown.block("iron_frame", at(a, y + 0.13, rim), (long * 1.03, 0.28, 0.26), a, lean, (0.1, 0.0, 0.5))
        if small and i % 2 == 0:
            crown.block("iron_frame", at(a, y + 0.13, rim + 0.15), (0.13, 0.13, 0.08), a, lean + 0.78)
    for s in (-1.0, 1.0):
        a = s * (DOOR_A + 0.013)
        for part, y0, y1 in ((stump, -0.4, STUMP_Y), (crown, STUMP_Y, ARCH_LOW + 0.2)):
            part.block("iron_frame", at(a, (y0 + y1) * 0.5, r + 0.1), (0.28, y1 - y0, 0.3), a, 0.0, (0.1, 0.0, 0.4))
            y, k = max(y0, 0.0), 0
            while y + 0.45 <= y1 + 0.01:
                if small:
                    part.block("iron_frame", at(a, y + 0.22, r + 0.25), (0.13, 0.13, 0.08), a, 0.78)
                # Quoins, long and short in turn.
                wide = 0.95 if k % 2 else 0.6
                if small or k % 2:
                    part.block("fired_brick", at(s * (DOOR_A + 0.03 + wide * 0.5 / RADIUS), y + 0.225, r + 0.0), (wide, 0.4, 0.3), a, 0.0, (0.1, 0.0, 0.3 + 0.25 * (k % 3)), True)
                y += 0.45
                k += 1
        # Hinge pins the shut door once hung on.
        for part, y in ((stump, 1.2), (stump, 3.6), (crown, 5.7)):
            part.block("iron_frame", at(s * (DOOR_A + 0.06), y, r + 0.16), (0.9, 0.2, 0.2), a, 0.0)


def fires(stump, small):
    """Small arched fire mouths round the foot, with iron bars before the coals."""
    r = RADIUS + 0.04
    for f in FIRES:
        half, tall = 0.75, 1.15
        stump.block("ember_hole", at(f, 0.98, r - 0.02), (half * 2.0, 1.15, 0.1), f, 0.0, None, True)
        n = 7 if small else 4
        for i in range(n):
            t = math.pi * (i + 0.5) / n
            x, y = math.cos(t) * (half + 0.2), 1.35 + math.sin(t) * 0.62
            stump.block("fired_brick", at(f + x / RADIUS, y, r + 0.06), (math.pi * 0.85 / n * 0.95, 0.42, 0.34), f, t - math.pi * 0.5, (0.0, 0.0, 0.85), True)
        for s in (-1.0, 1.0):
            stump.block("fired_brick", at(f + s * (half + 0.2) / RADIUS, 0.6, r + 0.06), (0.42, 1.5, 0.34), f, 0.0, (0.3, 0.0, 0.6), True)
        stump.block("ash", at(f, 0.3, r + 0.08), (half * 2.0, 0.25, 0.4), f, 0.0, (0.9, 0.0, 0.0))
        if small:
            for x in (-0.5, -0.17, 0.17, 0.5):
                stump.block("iron_frame", at(f + x / RADIUS, 0.98, r + 0.1), (0.09, 1.2, 0.09), f)


def spies(part, y, small, ways):
    """Holes to look at the fire through, each in a collar of brick."""
    r = radius(y) + 0.06
    for a in ways:
        part.block("ember_hole", at(a, y, r + 0.0), (0.42, 0.42, 0.1), a, 0.0, None, True)
        for x, up, w, h in ((0.0, 0.33, 0.95, 0.24), (0.0, -0.33, 0.95, 0.24), (-0.34, 0.0, 0.25, 0.42), (0.34, 0.0, 0.25, 0.42)):
            part.block("fired_brick", at(a + x / r, y + up, radius(y + up) + 0.06), (w, h, 0.26), a, 0.0, (0.2 if up > 0 else 0.0, 0.0, 0.8 if up >= 0 else 0.3), True)


def drips(crown, small):
    """Salt and ash that melted on the shoulder and ran down as glaze."""
    n = 34 if small else 17
    for i in range(n):
        a = math.tau * (i + 0.6 * kc.hn(3, i)) / n
        if abs((a + math.pi) % math.tau - math.pi) < DOOR_A * 1.25:
            continue
        top, long = 15.6 + 1.8 * kc.hn(5, i), 2.2 + 5.2 * kc.hn(7, i) ** 1.5
        wide = 0.22 + 0.3 * kc.hn(9, i)
        slot = "glazed_brick_green" if kc.hn(11, i) < 0.62 else "glazed_brick_brown"
        cuts = 14 if small else 7
        rows = []
        for k in range(cuts + 1):
            t = k / cuts
            y = top - long * t
            # It gathers, runs thin and hangs in a drop.
            w = wide * (0.15 + 0.85 * math.sin(min(1.0, t / 0.22) * math.pi / 2)) * (1.0 - 0.6 * min(1.0, max(0.0, t - 0.22) / 0.4))
            if t > 0.75:
                w = wide * 0.62 * math.sqrt(max(0.02, 1.0 - ((t - 0.86) / 0.14) ** 2))
            rows.append((y, w, radius(y) + 0.19))
        for (y0, w0, r0), (y1, w1, r1) in zip(rows, rows[1:]):
            mid0, mid1 = at(a, y0, r0 + 0.07), at(a, y1, r1 + 0.07)
            for s in (-1.0, 1.0):
                e0, e1 = at(a + s * w0 / r0, y0, r0), at(a + s * w1 / r1, y1, r1)
                f0, f1 = at(a + s * w0 / r0, y0, r0 - 0.3), at(a + s * w1 / r1, y1, r1 - 0.3)
                crown.face(slot, [e0, e1, f1, f0], (math.cos(a) * s, 0.0, -math.sin(a) * s), None, (0.0, 0.9, 0.1))
                crown.face(slot, [mid0, mid1, e1, e0], (math.sin(a), 0.2, math.cos(a)), None, (0.0, 0.9, 0.1))


def skirt(stump, cols):
    """Swept ash against the foot. It lies flat enough to roll over, and not before the door."""
    ways = [w for w in angles(cols) if w >= DOOR_A + 0.03 - 1e-6 or w == DOOR_A]
    ways = [max(w, DOOR_A + 0.05) for w in ways if w <= math.tau - DOOR_A + 1e-6]
    ways[-1] = math.tau - DOOR_A - 0.05
    rows = [(RADIUS + 0.1, 0.34), (RADIUS + 0.55, 0.16), (RADIUS + 1.0, 0.07), (RADIUS + 2.0, 0.0), (RADIUS + 2.8, -0.4)]
    for (r0, y0), (r1, y1) in zip(rows, rows[1:]):
        for a0, a1 in zip(ways, ways[1:]):
            wob = [1.0 + 0.24 * (noise(a, 2.0) - 0.5) for a in (a0, a1)]
            q = [at(a0, y0, RADIUS + (r0 - RADIUS) * wob[0]), at(a1, y0, RADIUS + (r0 - RADIUS) * wob[1]),
                 at(a1, y1, RADIUS + (r1 - RADIUS) * wob[1]), at(a0, y1, RADIUS + (r1 - RADIUS) * wob[0])]
            stump.face("ash", q, (0.0, 1.0, 0.0), [(p[0], p[2]) for p in q], (0.9, 0.0, 0.0))


def loose_bricks(part, y0, y1, count, seed):
    """Headers left proud by whoever laid them, and a few that slipped."""
    for i in range(count):
        a = DOOR_A * 1.4 + (math.tau - DOOR_A * 2.8) * kc.hn(seed, i)
        y = y0 + (y1 - y0) * kc.hn(seed + 1, i)
        y = round(y / COURSE) * COURSE + COURSE * 0.5
        part.block("fired_brick", at(a, y, radius(y) + 0.08), (0.52, 0.22, 0.24 + 0.1 * kc.hn(seed + 2, i)), a, 0.05 * (kc.hn(seed + 3, i) - 0.5),
                   (0.25, 0.0, min(1.0, soot(a, y) + 0.25 * kc.hn(seed + 4, i))), True)


def belt(i, cols, small):
    """A flat hoop with rivets, drawn tight by one turnbuckle. The two low ones end in the door's frame."""
    part = kc.Part(f"Belt_{i}", HEIGHT * 0.5)
    y = (i + 0.6) / BELTS * HEIGHT
    tall, thick = 0.34, 0.07
    ways = angles(cols)
    if y < ARCH_HIGH + 0.4:
        ways = [w for w in ways if w >= DOOR_A - 1e-6]
    # On the outermost ledge it crosses, so it touches brick all round.
    lo, hi = y - tall * 0.5, y + tall * 0.5
    r = max(rr for yy, rr in ledges(LEVELS[0]["step"]) if lo - 0.55 <= yy <= hi + 0.05) if y > DOOR_Y else RADIUS + 0.05
    ro = r + thick
    for a0, a1 in zip(ways, ways[1:]):
        m = (math.sin((a0 + a1) * 0.5), 0.0, math.cos((a0 + a1) * 0.5))
        for y0, r0, y1, r1, out in ((lo, ro, hi, ro, m), (hi, ro, hi, r - 0.7, (0, 1, 0)), (lo, ro, lo, r - 0.7, (0, -1, 0))):
            part.face("iron_belt", [at(a0, y0, r0), at(a1, y0, r0), at(a1, y1, r1), at(a0, y1, r1)], out,
                      [(a0 * r0, y0 + r0 - r1), (a1 * r0, y0 + r0 - r1), (a1 * r0, y1), (a0 * r0, y1)], (0.0, 0.0, 0.3))
    if small:
        n = int(r * 3.2)
        for k in range(n):
            a = ways[0] + (ways[-1] - ways[0]) * (k + 0.5) / n
            part.block("iron_belt", at(a, y, ro + 0.03), (0.14, 0.14, 0.07), a, 0.78)
    # The turnbuckle, each a little further round than the one below.
    a = math.radians(38 + 9 * i)
    for s in (-1.0, 1.0):
        part.block("iron_belt", at(a + s * 0.62 / r, y, ro + 0.07), (0.2, 0.56, 0.24), a)
        part.block("iron_belt", at(a + s * 0.33 / r, y, ro + 0.1), (0.34, 0.12, 0.12), a)
    part.block("iron_belt", at(a, y, ro + 0.1), (0.34, 0.26, 0.2), a)
    return part


def torn(cols):
    """The edge a burst kiln shows: courses broken off in steps, over the stump."""
    part = kc.Part("Break", HEIGHT * 0.5)
    ways = angles(cols)
    k = 0
    for a0, a1 in zip(ways, ways[1:]):
        k += 1
        mid = (a0 + a1) * 0.5
        if abs(mid) < DOOR_A:
            continue
        tall = COURSE * (kc.hn(21, k // 2) * 1.0 + 0.25)
        tall = COURSE * math.ceil(tall / COURSE * 2.0) / 2.0
        part.block("fired_brick", at(mid, STUMP_Y + tall * 0.5 - 0.02, RADIUS - 0.11), ((a1 - a0) * RADIUS * 1.02, tall, 0.33), mid, 0.0, (0.5, 0.0, 0.2 + 0.7 * kc.hn(23, k)))
    return part


def pieces(level):
    """The whole crown in ten pieces, the neck in one, each about its own middle; the node carries where it was. They share their
    torn edges, so in the first moment they are the crown."""
    out = []
    rows = [(STUMP_Y, 12.0, 4), (12.0, 17.0, 3), (17.0, 21.5, 2), (21.5, HEIGHT, 1)]
    turns, steps = 24, 3

    def torn(row, j):
        return 0.0 if row == len(rows) else (0.3 if row == 0 else 1.5) * (kc.hn(31 + row, j % turns) - 0.5)
    k = 0
    for r, (y0, y1, n) in enumerate(rows):
        cuts = turns // n
        for i in range(n):
            part = kc.Part(f"Piece_{k}", HEIGHT * 0.5)
            ym = (y0 + y1) * 0.5
            mid = at(math.tau * (i + 0.5) / n, ym, radius(ym) * (0.8 if n > 1 else 0.1))

            def spot(j, step, off):
                turn = math.tau * j / turns
                y = y0 + torn(r, j) + (y1 + torn(r + 1, j) - y0 - torn(r, j)) * step / steps
                return tuple(p - o for p, o in zip(at(turn, y, radius(y) + off), mid)), turn, y
            for c in range(cuts):
                j = i * cuts + c
                m = (math.sin(math.tau * (j + 0.5) / turns), 0.0, math.cos(math.tau * (j + 0.5) / turns))
                for off, slot, s in ((0.05, "fired_brick", 1.0), (-0.45, "soot_brick", -1.0)):
                    for step in range(steps):
                        q = [spot(j, step, off), spot(j + 1, step, off), spot(j + 1, step + 1, off), spot(j, step + 1, off)]
                        part.face(slot, [e[0] for e in q], tuple(v * s for v in m), [(e[1] * RADIUS, e[2]) for e in q],
                                  [(0.0, 0.0, soot(e[1], e[2]) if s > 0 else 0.7) for e in q])
                for step, way in ((steps, (0, 1, 0)), (0, (0, -1, 0))):
                    part.face("fired_brick", [spot(j, step, 0.05)[0], spot(j + 1, step, 0.05)[0], spot(j + 1, step, -0.45)[0], spot(j, step, -0.45)[0]], way)
            for j, s in ((i * cuts, -1.0), ((i + 1) * cuts, 1.0)) if n > 1 else ():
                turn = math.tau * j / turns
                for step in range(steps):
                    part.face("fired_brick", [spot(j, step, 0.05)[0], spot(j, step + 1, 0.05)[0], spot(j, step + 1, -0.45)[0], spot(j, step, -0.45)[0]], (math.cos(turn) * s, 0.0, -math.sin(turn) * s))
            out.append((part, mid))
            k += 1
    return out


def kiln(level, out_dir):
    kc.reset()
    small = level["small"]
    root = kc.make_root("bottle_kiln")
    stump, crown = kc.Part("StumpOut", HEIGHT * 0.5), kc.Part("CrownOut", HEIGHT * 0.5)
    rings = ledges(level["step"])
    wall(stump, rings, level["cols"], -UNDER, STUMP_Y, 1.0)
    wall(crown, rings, level["cols"], STUMP_Y, HEIGHT, 1.0)
    # The lip runs over the rim into the bore.
    top = rings[-1][1]
    ways = angles(level["cols"])
    for a0, a1 in zip(ways, ways[1:]):
        crown.face("fired_brick", [at(a0, HEIGHT, top), at(a1, HEIGHT, top), at(a1, HEIGHT, radius(HEIGHT) - WALL), at(a0, HEIGHT, radius(HEIGHT) - WALL)], (0, 1, 0),
                   None, (0.1, 0.0, 1.0))
    reveal(stump, -0.4, STUMP_Y)
    reveal(crown, STUMP_Y, ARCH_LOW)
    door(stump, crown, small)
    fires(stump, small)
    skirt(stump, 96 if small else 40)
    drips(crown, small)
    spies(crown, 12.2, small, SPY)
    if small:
        spies(stump, 3.55, small, SPY[1:-1])
        loose_bricks(stump, 1.6, 4.6, 40, 51)
        loose_bricks(crown, 9.0, 23.0, 110, 61)
        for k in range(24):
            y = 1.2 + k * 0.95
            a = math.radians(171)
            part = stump if y < STUMP_Y else crown
            for s in (-0.3, 0.3):
                part.block("iron_frame", at(a + s / radius(y), y, radius(y) + 0.04), (0.08, 0.08, 0.54), a)
            part.block("iron_frame", at(a, y, radius(y) + 0.27), (0.7, 0.08, 0.08), a)
    lining = [(-UNDER, RADIUS - WALL)] + [(y, r - WALL) for r, y in PROFILE]
    stump_in, crown_in = kc.Part("StumpIn", HEIGHT * 0.5), kc.Part("CrownIn", HEIGHT * 0.5)
    wall(stump_in, lining, max(24, level["cols"] // 3), -UNDER, STUMP_Y, -1.0)
    wall(crown_in, lining, max(24, level["cols"] // 3), STUMP_Y, HEIGHT, -1.0)
    parts = [stump, crown, stump_in, crown_in]
    if small:
        parts += [belt(i, 72, True) for i in range(BELTS)] + [torn(120)]
        for part, mid in pieces(level):
            obj = part.build(root)
            for v in obj.data.vertices:
                v.co.z += HEIGHT * 0.5
            obj.location = kc.g(mid[0], mid[1] - HEIGHT * 0.5, mid[2])
    for part in parts:
        part.build(root)
    kc.save(root, "bottle_kiln" + level["tag"], out_dir)


def daub(part, x0, x1, y0, y1, z, seed):
    """A smear of clay, thick in the middle, its edge drawn out by the hand that spread it."""
    nx, ny = max(2, round((x1 - x0) / 0.22)), max(2, round((y1 - y0) / 0.22))

    def p(i, j):
        u, v = i / nx, j / ny
        rim = min(u, 1.0 - u, 0.5) * 2.0 * min(v, 1.0 - v, 0.5) * 2.0
        k = seed * 37 + i * 13 + j
        # The rim itself lies in the brick.
        out = -0.03 if rim < 1e-6 else 0.02 + 0.05 * kc.hn(5, k) * min(1.0, 3.0 * rim)
        pull = 0.09 * (kc.hn(7, k) - 0.5)
        return (x0 + (x1 - x0) * u + pull, y0 + (y1 - y0) * v + 0.09 * (kc.hn(9, k) - 0.5), z + out)
    for i in range(nx):
        for j in range(ny):
            q = (p(i, j), p(i + 1, j), p(i + 1, j + 1), p(i, j + 1))
            part.face("clay", q, (0, 0, 1), None, (0.25 * kc.hn(3, i * 7 + j), 0.0, 0.1 + 0.25 * j / ny))


# The door in the wall is 7.4 m wide. Its fill stands back from the ring of the arch, as in every kiln that was ever walled up.
FILL_Z, FILL_DEEP = 0.24, 0.62
PEEP = (0.35, 0.35, 0.36, 0.34)
CHUNKS = (5, 6)


def fill_top(x):
    """How high the fill reaches over the middle of the 7.4 m box."""
    k = max(0.0, 1.0 - (x / 3.7) ** 2)
    return 3.7 - 0.30 + 0.30 * math.sqrt(k)


def wicket(out_dir):
    """The door bricked up for a firing, 7.4 x 7.4 x 1.2 m about its middle: Whole, and the lumps it breaks into, Lump_0 and so on,
    each about its own middle. Brick by brick, laid dry by whoever was in a hurry, the joint round the arch closed with clay."""
    kc.reset()
    root = kc.make_root("kiln_wicket")
    whole = kc.Part("Whole")
    lumps = [[] for _ in range(CHUNKS[0] * CHUNKS[1])]
    k, y = 0, -3.7
    row = 0
    while y < 3.7:
        x = -3.7 - (0.28 if row % 2 else 0.0)
        while x < 3.7:
            w = 0.56 if kc.hn(71, k) > 0.12 else 0.28
            k += 1
            a, b = max(x, -3.68), min(x + w, 3.68)
            x += w
            top = min(y + COURSE, fill_top((a + b) * 0.5))
            if b - a < 0.08 or top - y < 0.06:
                continue
            # Cut to fit round the spy hole.
            if abs((y + top) * 0.5 - PEEP[1]) < PEEP[3] * 0.5 + 0.12:
                left, right = PEEP[0] - PEEP[2] * 0.5 - 0.13, PEEP[0] + PEEP[2] * 0.5 + 0.13
                if a < left < b:
                    b = left
                elif left <= a < right:
                    a = right
                if b - a < 0.08:
                    continue
            mid = ((a + b) * 0.5, (y + top) * 0.5)
            proud = 0.05 * (kc.hn(73, k) - 0.5) + (0.07 if kc.hn(74, k) > 0.94 else 0.0)
            # Smoke has come through where the joints are open, most under the arch.
            col = (0.12 * kc.hn(75, k), 0.0, min(1.0, 0.1 + 0.35 * kc.hn(77, k) + 0.4 * max(0.0, mid[1] / 3.7) ** 2))
            slot = "fired_brick" if kc.hn(79, k) > 0.1 else "soot_brick"
            size = (b - a - 0.028, top - y - 0.026, 0.2)
            part_at = (mid[0], mid[1], FILL_Z - 0.1 + proud)
            whole.block(slot, part_at, size, 0.012 * (kc.hn(81, k) - 0.5), 0.02 * (kc.hn(83, k) - 0.5), col, True)
            # A lump takes the bricks whose middles are in its share of the wall, so its edge is toothed.
            c = min(CHUNKS[0] - 1, int((mid[0] + 3.7) / 7.4 * CHUNKS[0]))
            r = min(CHUNKS[1] - 1, int((mid[1] + 3.7) / 7.4 * CHUNKS[1]))
            lumps[r * CHUNKS[0] + c].append((slot, part_at, size, col))
        y += COURSE
        row += 1
    # Dark behind the joints, and behind that the lining that takes the fire.
    n = 14
    for i in range(n):
        x0, x1 = -3.68 + 7.36 * i / n, -3.68 + 7.36 * (i + 1) / n
        for z, way, slot, soot in ((FILL_Z - 0.17, 1.0, "fired_brick", 1.0), (FILL_Z - FILL_DEEP, -1.0, "soot_brick", 0.6)):
            whole.face(slot, ((x0, -3.7, z), (x1, -3.7, z), (x1, fill_top(x1), z), (x0, fill_top(x0), z)), (0, 0, way), None, (0.0, 0.0, soot))
    whole.face("soot_brick", ((-3.68, -3.7, FILL_Z - 0.17), (3.68, -3.7, FILL_Z - 0.17), (3.68, -3.7, FILL_Z - FILL_DEEP), (-3.68, -3.7, FILL_Z - FILL_DEEP)), (0, -1, 0), None, (0.0, 0.0, 0.6))
    # The clay all round under the arch and down the jambs, and over what was mended.
    for i in range(12):
        a, b = -3.72 + 7.44 * i / 12, -3.72 + 7.44 * (i + 1) / 12
        top = fill_top((a + b) * 0.5)
        daub(whole, a - 0.06, b + 0.06, top - 0.24 - 0.16 * kc.hn(91, i), top + 0.05, FILL_Z + 0.01, i)
    for side in (-1, 1):
        for i in range(9):
            y0 = -3.7 + 7.1 * i / 9
            deep = 0.22 + 0.2 * kc.hn(93 + side, i)
            xs = sorted((side * 3.72, side * (3.72 - deep)))
            daub(whole, xs[0], xs[1], y0 - 0.05, y0 + 0.85, FILL_Z + 0.01, 20 + i + 20 * side)
    for i, (x, y0, wx, wy) in enumerate(((-2.1, 1.1, 1.5, 0.5), (1.9, -1.4, 1.1, 0.9), (-1.2, -2.3, 1.7, 0.45), (2.2, 1.9, 0.9, 0.7))):
        daub(whole, x - wx * 0.5, x + wx * 0.5, y0, y0 + wy, FILL_Z + 0.02, 70 + i)
    # The spy hole: four bricks round it, the fire at its end, the clay plug that shuts it set down on the ledge under it.
    sx, sy, sw, sh = PEEP
    whole.block("ember_hole", (sx, sy, FILL_Z - 0.16), (sw, sh, 0.04), 0.0, 0.0, (0, 0, 0.0))
    for x, y0, w, h in ((sx, sy + sh * 0.5 + 0.07, sw + 0.34, 0.14), (sx, sy - sh * 0.5 - 0.07, sw + 0.42, 0.14), (sx - sw * 0.5 - 0.07, sy, 0.14, sh), (sx + sw * 0.5 + 0.07, sy, 0.14, sh)):
        whole.block("soot_brick", (x, y0, FILL_Z - 0.01), (w, h, 0.26), 0.0, 0.0, (0.1, 0.0, 0.9))
    whole.block("clay", (sx + 0.02, sy - sh * 0.5 - 0.05, FILL_Z + 0.17), (0.3, 0.22, 0.13), 0.2, 0.08, (0.2, 0.0, 0.3))
    # Where the clay has cracked the fire shows: a few thin joints, low down.
    for i in range(7):
        x, y0 = -3.1 + 6.1 * kc.hn(95, i), -3.7 + COURSE * (2 + int(9 * kc.hn(97, i)))
        whole.block("ember_hole", (x, y0, FILL_Z - 0.05), (0.3 + 0.35 * kc.hn(99, i), 0.022, 0.1), 0.0, 0.0, (0, 0, 0))
    whole.build(root)
    for i, bricks in enumerate(lumps):
        if not bricks:
            continue
        mid = [sum(b[1][a] for b in bricks) / len(bricks) for a in range(2)]
        lump = kc.Part(f"Lump_{i}")
        for m, (slot, at_, size, col) in enumerate(bricks):
            lump.block(slot, (at_[0] - mid[0], at_[1] - mid[1], 0.05 * (kc.hn(101, m) - 0.5)), (size[0], size[1], 0.42 if kc.hn(103, m + i) > 0.25 else 0.2), 0.0, 0.0, col)
        lump.build(root).location = kc.g(mid[0], mid[1], FILL_Z - 0.2)
    kc.save(root, "kiln_wicket", out_dir)


if __name__ == "__main__":
    to = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else None
    if "--door-only" not in sys.argv:
        for lvl in LEVELS:
            kiln(lvl, to)
    wicket(to)
