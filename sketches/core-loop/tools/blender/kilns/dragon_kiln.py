"""The great climbing kiln over the cut its road runs in: dragon_step.glb, dragon_mouth.glb, dragon_end.glb, each with _lod1.

One chamber is 8 m of road. The road climbs CLIMB in that, the chambers stand level, each a step over the one before. The vault
springs from the banks of the cut (BANK: how far out, how high over the road), where no ball gets to, and the lining lies on
them. +z is uphill. The origin is the middle of the road in the middle of the chamber.

Run: python3 dragon_kiln.py --out <glb_dir>
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import _kilns_common as kc  # noqa: E402

LONG, CLIMB = 8.0, 3.4
BANK = [(8.0, 0.0), (10.0, 2.6), (12.0, 7.8), (14.0, 13.0)]
# The vault inside: half its width, where it springs and how far it rises. BRICK is how thick it is.
HALF, SPRING, RISE, BRICK = 12.4, 5.5, 7.5, 1.0
# The lining lies this far over the ground.
LAID = 0.045
STOKE = [math.radians(d) for d in (71, 90, 109, 128)]
FROM, TO = math.radians(14), math.radians(166)


def vault(a, thick=0.0):
    return (math.cos(a) * (HALF + thick), SPRING + math.sin(a) * (RISE + thick))


def out_of(a, by):
    """A place `by` metres out of the vault, square to it."""
    x, y = vault(a)
    n = math.hypot(math.cos(a) * RISE, math.sin(a) * HALF)
    return x + math.cos(a) * RISE / n * by, y + math.sin(a) * HALF / n * by


def strip(part, slot, a0, a1, thick, z0, z1, side, col):
    (x0, y0), (x1, y1) = vault(a0, thick), vault(a1, thick)
    m = (a0 + a1) * 0.5
    r = HALF * 0.8
    part.face(slot, [(x0, y0, z0), (x1, y1, z0), (x1, y1, z1), (x0, y0, z1)], (math.cos(m) * side, math.sin(m) * side, 0.0),
              [(z0, a0 * r), (z0, a1 * r), (z1, a1 * r), (z1, a0 * r)], col)


def lining(part):
    """Brick on the banks, down to the edge of the road. It follows the ground, so it slopes where the vault steps."""
    for s in (-1.0, 1.0):
        n = 0.0
        for (x0, y0), (x1, y1) in zip(BANK, BANK[1:]):
            long = math.hypot(x1 - x0, y1 - y0)
            q, uv, col = [], [], []
            for x, y, m, z in ((x0, y0, n, -LONG / 2), (x1, y1, n + long, -LONG / 2), (x1, y1, n + long, LONG / 2), (x0, y0, n, LONG / 2)):
                q.append((s * x, y + z * CLIMB / LONG + LAID, z))
                uv.append((z, m))
                col.append((max(0.0, 0.7 - m * 0.2), 0.0, 0.12 + 0.03 * m))
            part.face("fired_brick", q, (-s * (y1 - y0), x1 - x0, 0.0), uv, col)
            n += long


def ring(part, small, thick, deep, high, z, slot, tint, seed, inner=0.0):
    """Voussoirs round the vault, one by one."""
    n = 40 if small else 16
    for i in range(n):
        a = FROM + (TO - FROM) * (i + 0.5) / n
        x, y = out_of(a, inner + high * 0.5)
        wide = (TO - FROM) / n * (math.hypot(HALF * math.sin(a), RISE * math.cos(a)) + thick)
        lean = math.atan2(-math.cos(a) * RISE, math.sin(a) * HALF)
        part.block(slot, (x, y, z), (wide * 0.97, high * (1.0 + 0.12 * (kc.hn(seed, i) - 0.5)), deep), 0.0, lean, (tint, 0.0, 0.25 + 0.6 * kc.hn(seed + 1, i)))


def stoke_hole(part, a, z, small):
    """A hole coal goes in by, in a collar, with its glow on the soot round it."""
    x, y = out_of(a, BRICK + 0.02)
    lean = math.atan2(-math.cos(a) * RISE, math.sin(a) * HALF)
    part.block("ember_hole", (x, y, z), (0.5, 0.2, 0.5), 0.0, lean)
    for dx, dz, w, d in ((-0.4, 0.0, 0.28, 1.1), (0.4, 0.0, 0.28, 1.1), (0.0, 0.4, 0.52, 0.28), (0.0, -0.4, 0.52, 0.28)):
        part.block("fired_brick", (x + dx * math.cos(lean), y + dx * math.sin(lean) - 0.15, z + dz), (w, 0.8, d), 0.0, lean, (0.2, 0.0, 0.85))


def chamber(small):
    kc.reset()
    root = kc.make_root("dragon_step")
    part = kc.Part("Chamber")
    n = 24 if small else 12
    ways = [FROM + (TO - FROM) * i / n for i in range(n + 1)]
    # Two windows in the haunch on +x, where the light of the fires shows from outside.
    windows = [(-2.6, -0.5), (0.7, 2.8)]
    cuts = [-LONG / 2] + [c for w in windows for c in w] + [LONG / 2]
    low, high = ways[max(1, n // 6)], ways[n // 3]
    for a0, a1 in zip(ways, ways[1:]):
        for z0, z1 in zip(cuts, cuts[1:]):
            if (z0, z1) in windows and low - 1e-6 <= a0 < high - 1e-6:
                continue
            up = math.sin((a0 + a1) * 0.5)
            strip(part, "soot_brick", a0, a1, 0.0, z0, z1, -1.0, (0.0, 0.0, 0.5 + 0.4 * up))
            strip(part, "fired_brick", a0, a1, BRICK, z0, z1, 1.0, (0.5 * up ** 3, 0.0, 0.3 + 0.35 * up))
    for z0, z1 in windows:
        for a, s in ((low, 1.0), (high, -1.0)):
            (x0, y0), (x1, y1) = vault(a), vault(a, BRICK)
            part.face("fired_brick", [(x0, y0, z0), (x1, y1, z0), (x1, y1, z1), (x0, y0, z1)], (-math.sin(a) * s, math.cos(a) * s, 0.0), None, (0.4, 0.0, 0.5))
        k = 5 if small else 2
        for z, s in ((z0, 1.0), (z1, -1.0)):
            for i in range(k):
                a0, a1 = low + (high - low) * i / k, low + (high - low) * (i + 1) / k
                p = [vault(a0), vault(a0, BRICK), vault(a1, BRICK), vault(a1)]
                part.face("fired_brick", [(x, y, z) for x, y in p], (0.0, 0.0, s), None, (0.0, 0.0, 0.6))
        if small:
            (x0, y0), (x1, y1) = vault(low, BRICK * 0.5), vault(high, BRICK * 0.5)
            for t in (-0.55, 0.0, 0.55):
                part.block("iron_frame", ((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5 + t), (math.dist((x0, y0), (x1, y1)) + 0.4, 0.12, 0.12), 0.0, math.atan2(y0 - y1, x0 - x1))
    # The face of the step: it closes the gap to the roof of the chamber below.
    for a0, a1 in zip(ways, ways[1:]):
        (x0, y0), (x1, y1) = vault(a0), vault(a1)
        (X0, Y0), (X1, Y1) = vault(a0, BRICK), vault(a1, BRICK)
        for zz, s, q in ((-LONG / 2, -1.0, [(X0, Y0), (X1, Y1), (x1, y1 - CLIMB), (x0, y0 - CLIMB)]), (-LONG / 2 + 0.4, 1.0, [(x0, y0), (x1, y1), (x1, y1 - CLIMB), (x0, y0 - CLIMB)])):
            part.face("fired_brick" if s < 0 else "soot_brick", [(x, y, zz) for x, y in q], (0.0, 0.0, s), None, [(0.1, 0.0, 0.35), (0.1, 0.0, 0.35), (0.0, 0.0, 0.85), (0.0, 0.0, 0.85)])
        part.face("fired_brick", [(x0, y0 - CLIMB, -LONG / 2), (x1, y1 - CLIMB, -LONG / 2), (x1, y1 - CLIMB, -LONG / 2 + 0.4), (x0, y0 - CLIMB, -LONG / 2 + 0.4)], (0, -1, 0), None, (0, 0, 0.9))
    ring(part, small, BRICK, 0.5, 0.45, -LONG / 2 - 0.12, "fired_brick", 0.15, 5, BRICK - 0.2)
    # An iron strap over the middle, tied down in the banks.
    for a0, a1 in zip(ways, ways[1:]):
        strip(part, "iron_frame", a0, a1, BRICK + 0.08, -0.35, 0.05, 1.0, (0.2, 0.0, 0.2))
    for i, a in enumerate(STOKE):
        stoke_hole(part, a, 1.9 if i % 2 else -2.0, small)
    # Glaze that ran where the salt went in.
    for i in range(7 if small else 3):
        a = FROM + (TO - FROM) * (0.2 + 0.6 * kc.hn(13, i))
        z = -3.2 + 6.4 * kc.hn(17, i)
        w = 0.25 + 0.3 * kc.hn(19, i)
        s = -1.0 if a < math.pi / 2 else 1.0
        for k in range(4):
            a0, a1 = a + s * 0.07 * k, a + s * 0.07 * (k + 1)
            (x0, y0), (x1, y1) = vault(a0, BRICK + 0.02), vault(a1, BRICK + 0.02)
            t = w * (1.0 - 0.2 * k)
            part.face("glazed_brick_green" if i % 3 else "glazed_brick_brown", [(x0, y0, z - t), (x1, y1, z - t * 0.8), (x1, y1, z + t * 0.8), (x0, y0, z + t)], (math.cos(a), math.sin(a), 0.0), None, (0.0, 0.9, 0.1))
    lining(part)
    part.build(root)
    return root


def face_wall(part, z, side, top, small):
    """A wall across the cut with the vault's opening in it. It runs into the banks on both sides."""
    n = 28 if small else 14
    ways = [math.radians(4) + math.radians(172) * i / n for i in range(n + 1)]
    for a0, a1 in zip(ways, ways[1:]):
        (x0, y0), (x1, y1) = vault(a0), vault(a1)
        q = [(x0, y0, z), (x0, max(top(x0), y0), z), (x1, max(top(x1), y1), z), (x1, y1, z)]
        part.face("fired_brick", q, (0.0, 0.0, side), None, [(0.0, 0.0, 0.95), (0.25, 0.0, 0.3), (0.25, 0.0, 0.3), (0.0, 0.0, 0.95)])
        part.face("fired_brick", [(x0, max(top(x0), y0), z), (x0, max(top(x0), y0), z - side * 1.6), (x1, max(top(x1), y1), z - side * 1.6), (x1, max(top(x1), y1), z)], (0, 1, 0), None, (0.8, 0.0, 0.2))
        part.face("fired_brick", [(x0, y0, z), (x0, y0, z - side * 1.6), (x1, y1, z - side * 1.6), (x1, y1, z)], (0, -1, 0), None, (0.0, 0.0, 0.9))
    for s in (-1.0, 1.0):
        x0, x1 = s * vault(ways[0])[0], s * 17.5
        part.face("fired_brick", [(x0, 0.0, z), (x1, 0.0, z), (x1, top(x1), z), (x0, top(x0), z)], (0, 0, side), None, (0.2, 0.0, 0.35))
        part.face("fired_brick", [(x0, top(x0), z), (x1, top(x1), z), (x1, top(x1), z - side * 1.6), (x0, top(x0), z - side * 1.6)], (0, 1, 0), None, (0.8, 0.0, 0.2))


def mouth(small):
    """The lower end: a brow of courses that step out, three rings of voussoirs, iron over the arch."""
    kc.reset()
    root = kc.make_root("dragon_mouth")
    part = kc.Part("Mouth")

    def top(x):
        return 17.0 - 2.4 * (abs(x) / 17.5) ** 2
    face_wall(part, 0.0, -1.0, top, small)
    for k, (stand, high, slot) in enumerate(((0.62, 0.95, "fired_brick"), (0.42, 0.8, "soot_brick"), (0.26, 0.7, "fired_brick"))):
        ring(part, small, 0.0, 1.0, high, -stand + 0.3, slot, 0.1, 31 + k * 3, sum((0.95, 0.8, 0.7)[:k]))
    # The iron the doors once hung on.
    n = 30 if small else 12
    for i in range(n):
        a = FROM + (TO - FROM) * (i + 0.5) / n
        x, y = out_of(a, 0.06)
        lean = math.atan2(-math.cos(a) * RISE, math.sin(a) * HALF)
        wide = (TO - FROM) / n * math.hypot(HALF * math.sin(a), RISE * math.cos(a))
        part.block("iron_frame", (x, y, -0.82), (wide * 1.04, 0.3, 0.2), 0.0, lean, (0.1, 0.0, 0.4))
        if small:
            part.block("iron_frame", (x, y, -0.95), (0.18, 0.18, 0.1), 0.0, lean + 0.78)
    # The brow, and a row of holes under it that glow.
    for k in range(4):
        y, stand = 14.95 + 0.42 * k, 0.12 + 0.13 * k
        for i in range(22 if small else 8):
            w = 27.0 / (22 if small else 8)
            x = -13.5 + w * (i + 0.5)
            part.block("fired_brick", (x, y - 1.5 * (abs(x) / 17.5) ** 2, -stand * 0.5), (w * 0.97, 0.4, stand + 0.3), 0.0, 0.0, (0.5 if k == 3 else 0.1, 0.0, 0.4 + 0.4 * kc.hn(43 + k, i)))
    part.build(root)
    return root


def end(small):
    """The upper end: a wall over the last chamber and five chimneys with a glow in each."""
    kc.reset()
    root = kc.make_root("dragon_end")
    part = kc.Part("End")

    def top(x):
        return 14.6 - 0.5 * (abs(x) / 12.0)
    face_wall(part, 0.8, 1.0, top, small)
    ring(part, small, 0.0, 0.8, 0.8, 0.9, "fired_brick", 0.1, 61)
    segs = 14 if small else 8
    for i, x in enumerate((-8.4, -4.2, 0.0, 4.2, 8.4)):
        tall = (16.6, 17.2, 17.8, 17.1, 16.5)[i]
        part.block("fired_brick", (x, 14.7, 0.0), (2.5, 1.5, 2.3), 0.0, 0.0, (0.4, 0.0, 0.3))
        rings = [(15.4, 1.1), (tall - 0.7, 0.86), (tall - 0.7, 1.04), (tall - 0.25, 1.08), (tall, 0.98), (tall, 0.62), (tall - 0.8, 0.6)]
        n = 0.0
        for (y0, r0), (y1, r1) in zip(rings, rings[1:]):
            for k in range(segs):
                a0, a1 = math.tau * k / segs, math.tau * (k + 1) / segs
                q = [(x + math.sin(a) * r, y, math.cos(a) * r) for a, y, r in ((a0, y0, r0), (a1, y0, r0), (a1, y1, r1), (a0, y1, r1))]
                m = (a0 + a1) * 0.5
                inside = r1 < 0.65 and r0 < 0.65
                out = (0, 1, 0) if y0 == y1 and r1 < r0 else (0, -1, 0) if y0 == y1 else (math.sin(m) * (-1 if inside else 1), 0.1, math.cos(m) * (-1 if inside else 1))
                part.face("ember_hole" if inside else "fired_brick", q, out, [(a0, n), (a1, n), (a1, n + abs(y1 - y0) + 0.1), (a0, n + abs(y1 - y0) + 0.1)],
                          [(0.1, 0.0, min(1.0, 0.25 + (y - 15.0) / (tall - 15.0) * 0.9)) for y in (y0, y0, y1, y1)])
            n += abs(y1 - y0) + 0.1
        part.block("iron_frame", (x, 16.2, 0.0), (2.15, 0.16, 0.2))
        part.block("iron_frame", (x, 16.2, 0.0), (0.2, 0.16, 2.15))
    part.build(root)
    return root


if __name__ == "__main__":
    to = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else None
    for near, tag in ((True, ""), (False, "_lod1")):
        for name, make in (("dragon_step", chamber), ("dragon_mouth", mouth), ("dragon_end", end)):
            kc.save(make(near), name + tag, to)
