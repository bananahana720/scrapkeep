"""Fire-clay boxes that pots are fired in: saggars.glb with Saggar_0 (lidded), Saggar_1 (open rim), Saggar_2 (cracked, a piece
out of its wall) and Saggar_3 (half of one that fell). They fill the 2.4 x 0.94 x 2.4 m of BOX_M in src/world/smash_show.gd,
with corners as round as the solid allows. Origins in the middle.

Run: python3 saggars.py --out <glb_dir>
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import _kilns_common as kc  # noqa: E402

HALF, TALL, WALL = 1.2, 0.94, 0.13


def outline(half, n=36):
    """[x, z, along] round a square with round corners."""
    out, long = [], 0.0
    for i in range(n + 1):
        a = math.tau * i / n
        c, s = math.cos(a), math.sin(a)
        # A superellipse, close to a square with round corners.
        k = (abs(c) ** 3.2 + abs(s) ** 3.2) ** (-1 / 3.2)
        out.append((half * k * c, half * k * s))
    walk = [0.0]
    for p, q in zip(out, out[1:]):
        long += math.dist(p, q)
        walk.append(long)
    return [(x, z, w) for (x, z), w in zip(out, walk)]


def shell(part, rings, seed, gone=lambda i, y: False, inside=False):
    n = 0.0
    for k, ((h0, y0), (h1, y1)) in enumerate(zip(rings, rings[1:])):
        a, b = outline(h0), outline(h1)
        step = math.hypot(h1 - h0, y1 - y0)
        for i in range(len(a) - 1):
            if gone(i, (y0 + y1) * 0.5):
                continue
            bump = [0.012 * (kc.hn(seed + k + e, (i + d) % 36) - 0.5) for e, d in ((0, 0), (0, 1), (1, 1), (1, 0))]
            pts = [(p[0] * (1 + u), y, p[1] * (1 + u)) for p, y, u in ((a[i], y0, bump[0]), (a[i + 1], y0, bump[1]), (b[i + 1], y1, bump[2]), (b[i], y1, bump[3]))]
            m = ((a[i][0] + a[i + 1][0]) * 0.5, (a[i][1] + a[i + 1][1]) * 0.5)
            s = -1.0 if inside else 1.0
            flat = abs(y1 - y0) < 0.03
            out = (0.0, (1.0 if h1 < h0 else -1.0) * s, 0.0) if flat else (m[0] * s, 0.0, m[1] * s)
            soot = 0.8 if inside else 0.15 + 0.5 * max(0.0, math.sin(m[0] * 1.7 + m[1] * 2.3 + seed)) * (0.4 + y1 + 0.47)
            part.face("clay", pts, out, [(a[i][2], n), (a[i + 1][2], n), (b[i + 1][2], n + step), (b[i][2], n + step)], (0.5 if flat and out[1] > 0 else 0.05, 0.0, min(1.0, soot)))
        n += step


def cap(part, half, y, up, soot):
    ring = outline(half)
    for p, q in zip(ring, ring[1:]):
        part.face("clay", [(0, y, 0), (p[0], y, p[1]), (q[0], y, q[1])], (0, up, 0), None, (0.6 if up > 0 else 0.0, 0.0, soot))


def drip(part, seed):
    """Ash that melted on it and ran."""
    for i in range(3):
        a = math.tau * kc.hn(seed, i)
        k = (abs(math.cos(a)) ** 3.2 + abs(math.sin(a)) ** 3.2) ** (-1 / 3.2) * (HALF - 0.035)
        x, z = math.cos(a) * k, math.sin(a) * k
        side = (-math.sin(a), math.cos(a))
        w, long = 0.07 + 0.08 * kc.hn(seed + 1, i), 0.25 + 0.4 * kc.hn(seed + 2, i)
        for y0, y1, w0, w1 in ((0.34, 0.34 - long * 0.6, 1.4, 0.8), (0.34 - long * 0.6, 0.34 - long, 0.8, 0.25)):
            for s in (-1, 1):
                part.face("glazed_brick_green" if kc.hn(seed + 3, i) < 0.6 else "glazed_brick_brown",
                          [(x * 1.03, y0, z * 1.03), (x * 1.03, y1, z * 1.03), (x + side[0] * w * w1 * s, y1, z + side[1] * w * w1 * s), (x + side[0] * w * w0 * s, y0, z + side[1] * w * w0 * s)],
                          (x, 0, z), None, (0, 0.9, 0.1))


def build(to):
    kc.reset()
    root = kc.make_root("saggars")
    foot = -TALL * 0.5
    for i in range(4):
        part = kc.Part(f"Saggar_{i}")
        lid = i == 0
        body = [(HALF - 0.09, foot), (HALF - 0.03, foot + 0.05), (HALF - 0.05, foot + 0.3), (HALF - 0.04, foot + 0.36), (HALF - 0.06, foot + 0.42)]
        if lid:
            body += [(HALF - 0.05, 0.27), (HALF - 0.1, 0.275), (HALF - 0.1, 0.31), (HALF, 0.315), (HALF, 0.43), (HALF - 0.06, 0.47)]
        else:
            body += [(HALF - 0.05, 0.3), (HALF, 0.34), (HALF, 0.44), (HALF - 0.03, 0.47), (HALF - WALL, 0.47)]

        def gone(k, y, i=i):
            if i == 2:
                return k in (3, 4, 5, 6) and y > -0.05 + 0.1 * (k % 2) or k in (4, 5) and y > -0.12
            if i == 3:
                return k >= 17 + (1 if y > 0.1 else 0) and k <= 33 or y > 0.2 and k in (6, 7, 8)
            return False
        shell(part, body, 3 + 7 * i, gone)
        cap(part, HALF - 0.09, foot, -1.0, 0.7)
        if lid:
            cap(part, HALF - 0.06, 0.47, 1.0, 0.2)
        else:
            shell(part, [(HALF - WALL, 0.47), (HALF - WALL, foot + 0.12)], 5 + 7 * i, gone, True)
            cap(part, HALF - WALL, foot + 0.12, 1.0, 0.75)
        drip(part, 11 + 5 * i) if i < 3 else None
        part.build(root)
    kc.save(root, "saggars", to)


if __name__ == "__main__":
    build(sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else None)
