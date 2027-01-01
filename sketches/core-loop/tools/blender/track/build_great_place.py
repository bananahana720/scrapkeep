"""What stands round the last bowl of the great track, too high up for any ball: the arcade on its rim, the stack over its
hearth, the spout over its basin, the posts of its two ways and the vault over the end of the climb. And the brick
of its three mouths, whole and in lumps.

    python3 tools/blender/track/build_great_place.py -- <out folder> [part ...]

Axes, colours and the finish are those of build_track_parts.py.
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.dirname(os.path.dirname(os.path.abspath(__file__)))]
import one_skin  # noqa: E402
from build_track_parts import ARCH, OUT, Piece, g, glazed_wall, main  # noqa: E402

# One bay of the arcade: from the middle of a pier to the middle of the next.
BAY_M = 30.0
PIER_W = 6.4
SPRING = 9.0
# Deep enough for the lowest ground on the rim, over the mouths.
FOOT = -28.0
BURIED = 4


def pier(p, rng, x, top, deep=8.0):
    """A stepped buttress. Every course sits a little further back than the one below, and leans on the hill behind it."""
    y, k = FOOT, 0
    while y < top - 0.2:
        tall = min(rng.uniform(2.3, 3.0), top - y)
        out = max(0.0, 7.5 - 0.95 * max(0, k - BURIED))
        wide = PIER_W + max(0.0, 2.4 - 0.4 * max(0, k - BURIED))
        cut = 0.5 + rng.uniform(-0.12, 0.12)
        for a, b in ((0.0, cut), (cut, 1.0)):
            if k % 2 and a > 0:
                continue
            c, d = (0.0, 1.0) if k % 2 else (a, b)
            p.box((x + wide * ((c + d) * 0.5 - 0.5), y + tall * 0.5, (out - deep) * 0.5 + 1.5), (wide * (d - c) - 0.08, tall - 0.08, deep + out), "track_clay" if k % 5 else "track_stone",
                  bevel=0.16, tone=rng.uniform(0.70, 1.02))
        y += tall
        k += 1


def arch(p, rng, x, keep=1.0):
    """From the pier at x to the next. `keep` is the share of its stones that still hang, from both ends."""
    half = (BAY_M - PIER_W) * 0.5
    middle = x + BAY_M * 0.5
    n = 13
    for i in range(n):
        if keep < 1.0 and abs(i + 0.5 - n * 0.5) < n * 0.5 * (1.0 - keep):
            continue
        a = math.pi * (i + 0.5) / n
        r = half + 1.0
        p.box((middle + math.cos(a) * r, SPRING + math.sin(a) * r * 0.86, -1.5), (math.pi * r / n - 0.10, 2.3, 6.4), "track_clay", roll=math.atan2(math.sin(a) * 0.86, math.cos(a)) - math.pi * 0.5,
              bevel=0.16, tone=rng.uniform(0.78, 1.05))
    crown = SPRING + (half + 1.0) * 0.86 + 1.3
    # The spandrels, course on course up to the walk on top.
    y = SPRING + 0.4
    while y < crown + 1.6:
        tall = 2.2
        up = (y + tall * 0.2 - SPRING) / ((half + 2.4) * 0.86)
        clear = (half + 2.4) * math.sqrt(max(0.0, 1.0 - up * up)) if up < 1.0 else 0.0
        for s in (-1, 1):
            a, b = clear, half + 0.2
            if keep < 1.0:
                a = max(a, half * (1.0 - keep) + rng.uniform(0.0, 2.0) + (y - SPRING) * 0.3)
            if b - a > 0.6:
                p.box((middle + s * (a + b) * 0.5, y + tall * 0.5, -1.7), (b - a - 0.08, tall - 0.08, 5.2), "track_clay", bevel=0.16, tone=rng.uniform(0.70, 0.95))
        y += tall
    if keep >= 1.0:
        p.box((middle, y + 0.5, -1.7), (BAY_M - PIER_W + 0.6, 1.1, 6.6), "track_stone", bevel=0.2, tone=0.95)
        for i in range(5):
            p.box((middle + (i - 2) * 4.6, y + 1.7, 0.7), (2.4, 1.5, 1.0), "track_clay", bevel=0.12, tone=0.9)


def whole():
    p, rng = Piece("Whole"), random.Random(4)
    pier(p, rng, 0.0, 23.0)
    p.box((0, 23.5, -2.2), (PIER_W + 0.9, 1.1, 8.0), "track_stone", bevel=0.2)
    p.box((0, 24.9, -2.2), (PIER_W - 1.2, 1.9, 4.4), "track_clay", bevel=0.2, taper=0.6)
    arch(p, rng, 0.0)
    p.finish()


def broken():
    p, rng = Piece("Broken"), random.Random(9)
    pier(p, rng, 0.0, 23.0)
    p.box((0, 23.5, -2.2), (PIER_W + 0.9, 1.1, 8.0), "track_stone", bevel=0.2)
    arch(p, rng, 0.0, 0.52)
    return p.finish()


def alone():
    p, rng = Piece("Alone"), random.Random(12)
    pier(p, rng, 0.0, 17.5)
    p.box((-1.0, 18.2, -2.0), (3.4, 1.6, 5.0), "track_clay", bevel=0.2, roll=0.05, tone=0.8)
    return p.finish()


def ruin():
    """The two bays that are rare, in one piece and so in one draw. Blue is 1 on what only the broken one has, alpha on what only
    the pier alone has, and the colour of each instance says which it shows (track_finish.gdshader)."""
    both = [broken(), alone()]
    for ob, mark in zip(both, ((1.0, 0.0), (0.0, 1.0))):
        colour = ob.data.color_attributes[0].data
        for c in colour:
            c.color = (c.color[0], c.color[1], *mark)
    with bpy.context.temp_override(active_object=both[0], selected_editable_objects=both):
        bpy.ops.object.join()
    both[0].name = both[0].data.name = "Ruin"


def face_block(p, at, size, mat, roll, pitch, bevel, tone):
    """A box that lies on something: what nobody sees, the side it lies on, is left open."""
    hx, hy, hz = (s * 0.5 for s in size)
    turn = Matrix.Rotation(pitch, 3, "X") @ Matrix.Rotation(roll, 3, "Z")
    rings = [(hx, -hy, hz), (hx, hy - bevel, hz), (hx - bevel, hy, hz - bevel)]
    verts = [g(*(turn @ Vector((sx * x, y, sz * z)) + Vector(at))) for x, y, z in rings for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    faces = [[k * 4 + i, k * 4 + (i + 1) % 4, k * 4 + 4 + (i + 1) % 4, k * 4 + 4 + i] for k in range(2) for i in range(4)]
    p.take(verts, faces + [[8, 9, 10, 11]], mat, tone)


def stack():
    """The chimney over the hearth: a bottle of brick in bronze hoops on a square foot. Its flue lies down the slope along +z."""
    p, rng = Piece("Stack", smooth_deg=30), random.Random(2)
    p.box((0, -2.0, 0), (25.0, 14.0, 25.0), "track_clay", bevel=0.4, taper=0.93, tone=0.85)
    shape = [(10.6, 4.5), (11.2, 7.0), (11.4, 12.0), (10.9, 18.0), (9.6, 25.0), (7.4, 33.0), (5.6, 40.0), (4.7, 48.0), (4.5, 57.0), (5.3, 58.0), (5.4, 60.0), (4.4, 60.4), (3.6, 60.0), (3.4, 52.0), (0.0, 50.0)]
    rows = []
    segs = 30
    # Each course leans back a little to the one above, and that one stands out over it again.
    for (r0, y0), (r1, y1) in zip(shape[:-6], shape[1:-5]):
        steps = max(1, round((y1 - y0) / 1.5))
        for i in range(steps):
            k = i / steps
            r, y = r0 + (r1 - r0) * k, y0 + (y1 - y0) * k
            rows += [(r, y + 0.10), (r - 0.10, y + (y1 - y0) / steps)]
    p.lathe(rows, "track_clay", segs=segs, tone=0.88)
    # The lip sits on the course below it.
    p.lathe([(shape[-7][0] - 0.10, shape[-7][1])] + shape[-6:], "track_stone", segs=segs, tone=0.9)
    for r, y in ((11.5, 11.0), (10.6, 20.0), (8.2, 30.5), (5.4, 42.0)):
        p.lathe([(r - 0.3, y - 0.8), (r + 0.25, y - 0.7), (r + 0.2, y + 0.7), (r - 0.4, y + 0.8)], "track_bronze", segs=segs, tone=0.9)
    # The flue: a vault of brick laid on the hill, down to where a ball could come.
    for i in range(16):
        z = 12.5 + i * 3.1
        y = -4.0 - (i + 0.5) * 3.1 * 0.633
        for k in range(7):
            a = math.pi * (k + 0.5) / 7
            face_block(p, (math.cos(a) * 5.2, y + 1.5 + math.sin(a) * 4.6, z), (2.5, 1.7, 3.3), "track_clay", roll=a - math.pi * 0.5, pitch=math.atan(0.633), bevel=0.14, tone=rng.uniform(0.72, 1.0))
    p.finish()


def spout():
    """The head of the water: two leaning piers, a bronze trough between them and its lip out over the slope, along +z."""
    p, rng = Piece("Spout"), random.Random(6)
    for s in (-1, 1):
        for i in range(12):
            y = -17.0 + i * 2.9
            p.box((s * (7.4 - 0.16 * i), y + 1.45, 2.0 - 0.45 * i), (5.4 - 0.1 * i, 2.89, 9.0 - 0.35 * i), "track_clay" if i % 4 else "track_stone", bevel=0.18, tone=rng.uniform(0.74, 1.02))
        p.box((s * 5.6, 18.4, -3.2), (6.6, 1.2, 6.8), "track_stone", bevel=0.2)
    p.box((0, 20.0, -3.4), (15.5, 2.1, 5.2), "track_clay", bevel=0.2)
    # What the trough lies on, from pier to pier.
    p.box((0, 3.5, 0.6), (14.0, 2.4, 2.4), "track_stone", bevel=0.2)
    for i in range(9):
        a = math.pi + math.pi * i / 8
        p.box((math.cos(a) * 2.9, 6.6 + math.sin(a) * 2.6, 4.0), (1.35, 0.42, 21.0), "track_bronze", roll=a - math.pi * 0.5, pitch=0.12, bevel=0.06, tone=0.8 if i in (0, 8) else 0.62)
    p.finish()


def post():
    """Stands in each way. 24 m tall, a third of it on the solid's foot, no wider than its solid."""
    p = Piece("Post", smooth_deg=35)
    p.lathe([(0.0, 12.0), (1.1, 11.95), (1.55, 11.5), (1.6, 10.6), (1.45, 10.4), (1.62, 9.8), (1.8, 2.0), (2.0, -4.0), (2.05, -12.0)], "track_stone", segs=28)
    for y, r in ((10.0, 1.68), (4.5, 1.80), (-1.6, 1.98), (-7.0, 2.06)):
        p.lathe([(r - 0.1, y - 0.55), (r + 0.10, y - 0.48), (r + 0.10, y + 0.48), (r - 0.1, y + 0.55)], "track_bronze", segs=28)
        for i in range(8):
            a = math.tau * i / 8
            p.rivet((math.sin(a) * (r + 0.10), y, math.cos(a) * (r + 0.10)), (math.sin(a), 0, math.cos(a)), 0.14)
    p.finish()


LUMPS = 10


def lumps():
    """What a post breaks into: five courses of two halves, each closed on all sides and turning round its own middle."""
    rng = random.Random(14)
    tall = 24.0 / (LUMPS // 2)
    for i in range(LUMPS):
        s, k = (-1, 1)[i % 2], i // 2
        at = Vector((s * 0.92, -12.0 + tall * (k + 0.5), 0.0))
        p = Piece("Lump%d" % i, smooth_deg=30)
        p.box((0, 0, 0), (1.76, tall - 0.08, 3.4), "track_stone", bevel=0.55, taper=rng.uniform(0.86, 0.97), tone=rng.uniform(0.75, 1.0))
        p.box((s * 0.3, rng.uniform(-1.2, 1.2), 0), (1.4, 0.9, 3.5), "track_bronze", bevel=0.4, tone=0.9)
        p.finish(ao=False)
        bpy.data.objects[p.name].location = g(*at)


# --- the vault ---

HOLE_M = 5.0
HOLE_UP = 50.0
WIDE = 80.0
HIGH = 48.0
# It is open along -z from here on, where the climb comes in.
FRONT = -54.0


def over(r):
    return HOLE_UP - HIGH + HIGH * math.sqrt(max(0.0, 1.0 - (r / WIDE) ** 2))


def stones(p, mat, rows):
    """A row of big stones that touch, as one skin: `rows` has the two ends of each, as points round its section, and its tone.
    At every joint the skin goes in by a hand, so that each stone stands by itself."""
    verts, tones, faces = [], [], []
    for first, last, tone in rows:
        middle = (sum(first, Vector()) + sum(last, Vector())) / (len(first) * 2)
        way = (sum(last, Vector()) - sum(first, Vector())).normalized()
        for ring, end in ((first, 1), (last, -1)):
            inner = [v + (middle - v - way * (middle - v).dot(way)).normalized() * 0.2 for v in ring]
            outer = [v + way * 0.16 * end for v in ring]
            for one in (inner, outer)[::end]:
                verts += one
                tones += [tone] * len(one)
    n = len(rows[0][0])
    for k in range(len(verts) // n - 1):
        if k % 4 == 3:
            continue
        faces += [[k * n + i, k * n + i + 1, k * n + n + i + 1, k * n + n + i] for i in range(n - 1)]
    for v, tone in zip(p.take([g(*v) for v in verts], faces, mat), tones):
        v[p.tone] = tone


def vault():
    p, rng = Piece("Vault", smooth_deg=28), random.Random(8)
    ribs, side = 16, 3
    segs = ribs * side
    # Rings of brick, each a step lower than the one before: from under it, the steps are its courses.
    radii = [HOLE_M + 0.6]
    while radii[-1] < WIDE - 3.0:
        radii.append(min(WIDE - 2.0, radii[-1] + 2.8 + 0.042 * radii[-1]))
    for k in range(len(radii) - 1):
        r0, r1 = radii[k], radii[k + 1]
        y0 = over(r1) + 0.45
        below = over(radii[min(k + 2, len(radii) - 1)]) + 0.40
        verts, faces = [], []
        for i in range(segs):
            a = math.tau * i / segs
            for r, y in ((r0, y0), (r1 + 0.02, y0 - 0.45), (r1 + 0.02, below)):
                verts.append((r * math.sin(a), y, r * math.cos(a)))
        for i in range(segs):
            j = (i + 1) % segs
            for m in (0, 1):
                quad = [i * 3 + m, i * 3 + m + 1, j * 3 + m + 1, j * 3 + m]
                if min(verts[q][2] for q in quad) > FRONT:
                    faces.append(quad)
        p.take([g(*v) for v in verts], faces, "track_clay", tone=0.86 - 0.10 * (k % 3) + rng.uniform(-0.04, 0.04))
    # Ribs of big stones, from the walls to the ring round the hole.
    for i in range(ribs):
        a = math.tau * (i + 0.5) / ribs
        out = Vector((math.sin(a), 0, math.cos(a)))
        across = Vector((math.cos(a), 0, -math.sin(a)))
        r = HOLE_M + 2.2
        rows = []
        while r < WIDE - 4.0:
            long = 4.0 + 0.059 * r
            m = r + long * 0.5
            if (out * m).z > FRONT + 2.0:
                wide = (1.5 + 0.022 * m) * 0.5
                lean = math.atan2(over(r) - over(r + long), long)
                up = out * math.sin(lean) + Vector((0, math.cos(lean), 0))
                ends = [out * e + Vector((0, over(m) - 1.3 - (e - m) * math.tan(lean), 0)) for e in (r, r + long)]
                rows.append([[end + across * x * wide + up * y * 1.3 for x, y in ((-1, 1), (-1, -1), (1, -1), (1, 1))] for end in ends] + [rng.uniform(0.82, 1.05)])
            r += long
        stones(p, "track_stone", rows)
    # The hole: a collar of glazed brick in two bronze rings, polished by the air that goes through it.
    p.lathe([(HOLE_M + 3.6, HOLE_UP - 0.6), (HOLE_M + 3.4, HOLE_UP - 1.7), (HOLE_M + 1.0, HOLE_UP - 2.1), (HOLE_M + 0.7, HOLE_UP - 1.2), (HOLE_M + 0.6, HOLE_UP + 5.0)], "track_glaze", segs=32)
    for r, y in ((HOLE_M + 3.5, HOLE_UP - 1.6), (HOLE_M + 0.95, HOLE_UP - 1.9)):
        p.tube([(r * math.sin(math.tau * i / 32), y, r * math.cos(math.tau * i / 32)) for i in range(33)], 0.32, "track_bronze", segs=5, cap=False)
    # The open side: an arch of big stones where the shell is cut.
    reach = math.sqrt((WIDE - 4.0) ** 2 - FRONT ** 2)
    n = 36
    rows = []
    for i in range(n):
        x0, x1 = (-reach + 2.0 * reach * (i + e) / n for e in (0.0, 1.0))
        y0, y1 = (over(math.hypot(x, FRONT)) for x in (x0, x1))
        up = Vector((y0 - y1, x1 - x0, 0)).normalized()
        rows.append([[Vector((x, y - 0.6, FRONT)) + up * v * 2.1 + Vector((0, 0, w * 2.5)) for w, v in ((-1, 1), (-1, -1), (1, -1), (1, 1))] for x, y in ((x0, y0), (x1, y1))] + [rng.uniform(0.85, 1.05)])
    stones(p, "track_stone", rows)
    p.finish(ao=False, inward=True)


# --- the walled mouth ---

BITS = 22
# Where the bone of each lump stands.
MIDDLES = {}


def shut_wall():
    """The bricks of glazed_wall, laid so close that they hold each other."""
    for at, (wide, tall, deep), mat, tone in glazed_wall(random.Random(5)):
        yield at, (wide + 0.03, tall + 0.03, deep), mat, tone


def door():
    """What shuts a mouth, in lumps of a few bricks, as they come out of the wall, and the dark behind it. It looks along +z and
    stands on its sill. In the file all of it is one skin: each lump hangs on a bone in its own middle."""
    rng = random.Random(21)
    bricks = list(shut_wall())
    seeds = []
    while len(seeds) < BITS:
        s = Vector((rng.uniform(-ARCH, ARCH), rng.uniform(-1.0, 2.0 * ARCH - 1.0), 0.0))
        if (s.y < ARCH or (s - Vector((0, ARCH, 0))).length < ARCH) and all((s - o).length > 2.9 for o in seeds):
            seeds.append(s)
    lumps = [[] for _ in seeds]
    for brick in bricks:
        at = Vector(brick[0])
        lumps[min(range(BITS), key=lambda i: (at - seeds[i]).length_squared)].append(brick)
    for i, lump in enumerate(lumps):
        name = "Bit%02d" % i
        MIDDLES[name] = sum((Vector(b[0]) for b in lump), Vector()) / len(lump)
        p = Piece(name, smooth_deg=30)
        for at, size, mat, tone in lump:
            p.box(at, size, mat, bevel=0.07, tone=tone)
        p.finish(ao=False)
    MIDDLES["Dark"] = Vector((0, 0, 0))
    p = Piece("Dark")
    p.box((0, 9.9, -0.12), (ARCH * 2 - 0.5, 23.5, 0.3), "track_dark", bevel=0.0)
    p.finish(ao=False)


GREAT = {"great_rim": [whole, ruin], "great_stack": [stack], "great_spout": [spout], "great_post": [post, lumps], "great_vault": [vault], "great_mouth": [door]}

if __name__ == "__main__":
    main(GREAT)
    if MIDDLES:
        one_skin.fold(os.path.join(OUT, "great_mouth.glb"), "Brick", {name: name for name in MIDDLES}, MIDDLES, keeps_rest=True)
