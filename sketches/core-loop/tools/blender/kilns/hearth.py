"""What a hearth in the ground is built of: hearth.glb with Brick_0 and Brick_1 (one brick of its rim, near and far), Bar_0 and
Bar_1 (2 m of a cast fire bar, near and far) and Hatch (a coal hole beside it, full to the brim, its iron lid laid back).

A brick's length lies along x and a bar's along z. Their upper faces are at height 0, so whoever lays them says how proud they stand.
Nothing on the ground is thicker than 10 cm: a ball rolls over all of it.

Run: python3 hearth.py --out <glb_dir>
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import _kilns_common as kc  # noqa: E402

BRICK = (0.80, 0.24)
BAR_M = 2.0


def brick(part, near):
    """The end at +x is the outer one: it runs down into the ground. The one at -x hangs over the fire."""
    lx, lz = BRICK[0] * 0.5, BRICK[1] * 0.5
    b = 0.022
    if near:
        def ring(inset, y):
            return [(-lx + inset, y, -lz + inset), (lx - inset * 2.0, y, -lz + inset), (lx - inset * 2.0, y, lz - inset), (-lx + inset, y, lz - inset)]
        top, edge = ring(b, 0.0), ring(0.0, -b)
        # Worn hollow by what rolls over it.
        mids = [(0.0, -0.008, -lz + b), (0.0, -0.008, lz - b)]
        for q in ((top[0], mids[0], mids[1], top[3]), (mids[0], top[1], top[2], mids[1])):
            part.face("fired_brick", q, (0, 1, 0), None, (0.35, 0.0, 0.25))
        for i in range(4):
            j = (i + 1) % 4
            out = ((edge[i][0] + edge[j][0]) * 0.5, 0.05, (edge[i][2] + edge[j][2]) * 0.5)
            if i == 0:
                part.face("fired_brick", (top[0], edge[0], edge[1], top[1], mids[0]), out, None, (0.1, 0.0, 0.35))
            elif i == 2:
                part.face("fired_brick", (top[2], edge[2], edge[3], top[3], mids[1]), out, None, (0.1, 0.0, 0.35))
            else:
                part.face("fired_brick", (top[i], edge[i], edge[j], top[j]), out, None, (0.2, 0.0, 0.3))
    else:
        edge = [(-lx, 0.0, -lz), (lx, 0.0, -lz), (lx, 0.0, lz), (-lx, 0.0, lz)]
        part.face("fired_brick", edge, (0, 1, 0), None, (0.35, 0.0, 0.25))
    foot = [(-lx, -0.16, -lz), (lx + 0.05, -0.2, -lz), (lx + 0.05, -0.2, lz), (-lx, -0.16, lz)]
    for i in range(4) if near else (1, 3):
        j = (i + 1) % 4
        out = (edge[i][0] + edge[j][0], 0.0, edge[i][2] + edge[j][2])
        part.face("fired_brick", (edge[i], foot[i], foot[j], edge[j]), out, None, (0.0, 0.0, 0.9 if i == 3 else 0.2))


def bar(part, near):
    """Broad on top and thin below, so ash falls through, with a lug at each end that keeps the next one off."""
    top, low, tall, half = 0.075, 0.03, 0.17, BAR_M * 0.5
    cuts = [-half, -half + 0.12, -half + 0.2, half - 0.2, half - 0.12, half] if near else [-half, half]
    wide = [top + 0.09, top + 0.09, top, top, top + 0.09, top + 0.09] if near else [top, top]
    b = 0.018 if near else 0.0
    col = (0.25, 0.0, 0.2)
    for (z0, w0), (z1, w1) in zip(zip(cuts, wide), list(zip(cuts, wide))[1:]):
        part.face("fire_bar", ((-w0 + b, 0, z0), (w0 - b, 0, z0), (w1 - b, 0, z1), (-w1 + b, 0, z1)), (0, 1, 0), None, col)
        for s in (-1.0, 1.0):
            if near:
                part.face("fire_bar", ((s * (w0 - b), 0, z0), (s * w0, -b, z0), (s * w1, -b, z1), (s * (w1 - b), 0, z1)), (s, 1, 0), None, col)
            part.face("fire_bar", ((s * w0, -b, z0), (s * low, -tall, z0), (s * low, -tall, z1), (s * w1, -b, z1)), (s, 0, 0), None, (0.0, 0.0, 0.1))


def stone(part, x, z, y, r, seed, under=0.02):
    """One lump of coal: a few flat, broken faces. It goes so far under what it lies on."""
    n = 5
    turn = math.tau * kc.hn(seed, 1)
    low, high = [], []
    for i in range(n):
        a = turn + math.tau * (i + 0.6 * (kc.hn(seed, 3 + i) - 0.5)) / n
        k = r * (0.8 + 0.4 * kc.hn(seed, 9 + i))
        low.append((x + math.cos(a) * k, y - under, z + math.sin(a) * k))
        k *= 0.45 + 0.3 * kc.hn(seed, 15 + i)
        high.append((x + math.cos(a) * k, y + r * (0.32 + 0.3 * kc.hn(seed, 21 + i)), z + math.sin(a) * k))
    shade = (0.0, 0.0, 0.2 + 0.3 * kc.hn(seed, 30))
    for i in range(n):
        j = (i + 1) % n
        m = ((low[i][0] + low[j][0]) * 0.5 - x, 0.4 * r, (low[i][2] + low[j][2]) * 0.5 - z)
        part.face("coal", (low[i], low[j], high[j]), m, None, shade)
        part.face("coal", (low[i], high[j], high[i]), m, None, shade)
        part.face("coal", ((x, y + r * 0.5, z), high[i], high[j]), (0, 1, 0), None, shade)


def hatch(part):
    """2.6 m wide, 1.5 m deep. Its fire is on the side of -z."""
    hx, hz, rim = 1.3, 0.75, 0.13
    top = 0.07
    for x, z, sx, sz in ((0, hz, 2 * hx + rim, rim), (0, -hz, 2 * hx + rim, rim), (hx, 0, rim, 2 * hz - rim), (-hx, 0, rim, 2 * hz - rim)):
        part.block("iron_frame", (x, top - 0.1, z), (sx, 0.2, sz), col=(0.15, 0.0, 0.2))
    part.face("coal", ((-hx, 0.0, -hz), (hx, 0.0, -hz), (hx, 0.0, hz), (-hx, 0.0, hz)), (0, 1, 0), None, (0.0, 0.0, 0.8))
    n = 0
    for i in range(9):
        for j in range(5):
            n += 1
            x = -hx + 0.2 + (2 * hx - 0.4) * (i + 0.5 * (j % 2) + 0.3 * (kc.hn(3, n) - 0.5)) / 8.5
            z = -hz + 0.17 + (2 * hz - 0.34) * (j + 0.4 * (kc.hn(5, n) - 0.5)) / 4.0
            stone(part, max(-hx + 0.16, min(hx - 0.16, x)), max(-hz + 0.16, min(hz - 0.16, z)), -0.005, 0.11 + 0.05 * kc.hn(7, n), n)
    # What fell off the shovel on the way to the fire.
    for i in range(16):
        stone(part, 1.6 * (kc.hn(11, i) - 0.5), -hz - 0.2 - 0.9 * kc.hn(13, i) ** 1.5, 0.0, 0.05 + 0.05 * kc.hn(17, i), 100 + i, 0.2)
    # The lid lies on its back, two straps and a ring on it.
    part.block("iron_frame", (0.0, 0.0, hz + 0.95), (2 * hx, 0.06, 1.5), col=(0.35, 0.0, 0.1))
    for x in (-0.8, 0.8):
        part.block("iron_frame", (x, 0.045, hz + 0.86), (0.16, 0.045, 1.6), col=(0.1, 0.0, 0.3))
        for z in (0.3, 0.95, 1.55):
            part.block("iron_frame", (x, 0.075, hz + z), (0.07, 0.03, 0.07), a=0.78, col=(0.0, 0.0, 0.3))
    for i in range(10):
        a, b = math.tau * i / 10, math.tau * (i + 1) / 10
        for r0, r1 in ((0.13, 0.18),):
            part.face("iron_frame", ((r0 * math.cos(a), 0.06, hz + 1.3 + r0 * math.sin(a)), (r1 * math.cos(a), 0.06, hz + 1.3 + r1 * math.sin(a)),
                                     (r1 * math.cos(b), 0.06, hz + 1.3 + r1 * math.sin(b)), (r0 * math.cos(b), 0.06, hz + 1.3 + r0 * math.sin(b))), (0, 1, 0), None, (0, 0, 0.1))


def build(to):
    kc.reset()
    root = kc.make_root("hearth")
    for name, make in (("Brick", brick), ("Bar", bar)):
        for level in range(2):
            part = kc.Part(f"{name}_{level}")
            make(part, level == 0)
            part.build(root)
    part = kc.Part("Hatch")
    hatch(part)
    part.build(root)
    kc.save(root, "hearth", to)


if __name__ == "__main__":
    build(sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else None)
