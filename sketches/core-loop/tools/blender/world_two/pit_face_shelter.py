"""The Pit's shelter against flying rock: walls of squared timber filled with stone, a log roof under a heap of it, a bench
with one worn place in front of a board of chalk strokes, a reel of wire, an empty box, a bleached rag of a flag on its pole.

One file, read by src/world/scene_set.gd: its head says what the names of the parts mean. The flag hangs from "cloth_20"
and comes down with "pole_20".
Meshes wear the shared surfaces: canal_timber, canal_beam, canyon_curb, sluice_iron, and flat_paint for chalk and cloth.
Godot's axes in every number: x along the front, y up, +z the open side; the full wall behind is at -z.

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/world_two/pit_face_shelter.py -- [--out FOLDER] [--render FOLDER]
"""

import math
import os
import random
import sys

import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _set_common import (IRON, OLD_WOOD, RUSTED, WOOD, Bits, Part, at, beam, bent, blend, common, join, render, shade, stand, tone)

NAME = "pit_face_shelter"
HALF = 2.6
REEL_X = 3.45
FRONT, BACK = 1.35, -1.7
FILL_TO = -3.1
COURSE = 0.44
COURSES = 6
ROOF_Y = 3.2
SEAT_X, SEAT_Z, SEAT_Y = -0.5, -0.95, 0.62
BOARD_Z = BACK + 0.27

DARK_WOOD = (0.52, 0.50, 0.48)
ROCK = (0.62, 0.64, 0.66)
BOARD = (0.17, 0.17, 0.18)
CHALK = (0.93, 0.92, 0.87)
FADED, BLEACHED = (0.50, 0.33, 0.28), (0.70, 0.58, 0.50)


def rock(p, middle, size, rng, falls=False):
    """One broken stone: the hull of a few points. One that falls comes down by the gap under it."""
    bm = bmesh.new()
    for _ in range(13):
        d = Vector([rng.gauss(0, 1) for _ in range(3)]).normalized() * rng.uniform(0.8, 1.0)
        bm.verts.new((d.x * size * 0.62, d.y * size * 0.52, d.z * size * 0.44))
    bmesh.ops.convex_hull(bm, input=bm.verts[:])
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    turn = Matrix.Rotation(rng.uniform(0, 6.28), 3, "Z") @ Matrix.Rotation(rng.uniform(-0.5, 0.5), 3, "X")
    spots = {v: middle + turn @ v.co for v in bm.verts}
    if falls:
        below = BVHTree.FromBMesh(p.bm)
        room = [hit[3] for hit in (below.ray_cast(q, Vector((0, 0, -1))) for q in spots.values()) if hit[0] is not None]
        spots = {v: q - Vector((0, 0, min(room) + 0.05)) for v, q in spots.items()}
    new = {v: p.bm.verts.new(q) for v, q in spots.items()}
    p.paint([p.bm.faces.new([new[v] for v in f.verts]) for f in bm.faces], "canyon_curb", tone(rng, ROCK, 0.18))
    bm.free()


def squared(p, a, b, thick, rng, base=WOOD):
    """A squared timber, no two quite the same length or lying quite the same."""
    a, b = Vector(a), Vector(b)
    way = (b - a).normalized()
    a, b = a - way * rng.uniform(0.0, 0.14), b + way * rng.uniform(0.0, 0.14)
    lift = Vector((0, rng.uniform(-0.012, 0.012), 0))
    beam(p, a + lift, b - lift, thick * rng.uniform(0.94, 1.0), thick * rng.uniform(0.93, 0.98), rng, base)


def crib(rng):
    """The wall that takes the stones: two rows of timbers, ties between them, broken rock inside."""
    p = Bits("crib_0")
    for k in range(COURSES):
        y = 0.22 + k * COURSE
        for z in (BACK, FILL_TO):
            p.split()
            squared(p, (-HALF - 0.25, y, z), (HALF + 0.25, y, z), 0.42, rng)
    for x in (-HALF, 0.0, HALF):
        for k in range(COURSES - 1):
            p.split()
            squared(p, (x, 0.44 + k * COURSE, FILL_TO - 0.3), (x, 0.44 + k * COURSE, BACK - 0.2), 0.30, rng, DARK_WOOD)
    for k in range(34):
        p.split()
        x = -HALF + 0.35 + (k % 9) * 0.58 + rng.uniform(-0.1, 0.1)
        y = 0.50 + (k // 9) * 0.70 + rng.uniform(-0.06, 0.06)
        rock(p, at(x, min(y, 2.75), (BACK + FILL_TO) / 2 + rng.uniform(-0.12, 0.12)), rng.uniform(0.75, 1.0), rng)
    return p


def sides(rng):
    out = []
    for n, x in enumerate((-HALF, HALF)):
        p = Bits("wall_%d" % n)
        for k in range(COURSES):
            p.split()
            squared(p, (x, 0.22 + k * COURSE, BACK + 0.22), (x, 0.22 + k * COURSE, FRONT - 0.28), 0.40, rng)
        out.append(p)
    return out


def posts(rng):
    out = []
    for n, (x, z) in enumerate(((-HALF, FRONT), (HALF, FRONT), (-HALF + 0.42, BACK + 0.42), (HALF - 0.42, BACK + 0.42))):
        p = Part("post_%d" % n)
        beam(p, (x, 0.0, z), (x + rng.uniform(-0.03, 0.03), ROOF_Y - 0.46, z), 0.40 if z > 0 else 0.24, 0.40 if z > 0 else 0.24, rng)
        if z > 0:
            side = -1 if x > 0 else 1
            beam(p, (x + side * 0.1, ROOF_Y - 1.15, z), (x + side * 0.72, ROOF_Y - 0.48, z), 0.18, 0.18, rng, DARK_WOOD)
            for y in (0.5, ROOF_Y - 0.75):
                p.rod("sluice_iron", at(x, y, z + 0.19), at(x, y, z + 0.235), 0.05, 6, shade(RUSTED, 0.8))
        out.append(p)
    return out


def roof(rng):
    p = Part("roof_0")
    squared(p, (-HALF - 0.45, ROOF_Y - 0.24, FRONT), (HALF + 0.45, ROOF_Y - 0.24, FRONT), 0.44, rng)
    squared(p, (-HALF + 0.1, ROOF_Y - 0.25, BACK + 0.42), (HALF - 0.1, ROOF_Y - 0.25, BACK + 0.42), 0.42, rng)
    squared(p, (-HALF - 0.2, ROOF_Y - 0.30, FILL_TO + 0.12), (HALF + 0.2, ROOF_Y - 0.30, FILL_TO + 0.12), 0.56, rng)
    for k in range(12):
        x = -HALF - 0.2 + k * (2 * HALF + 0.4) / 11
        r = rng.uniform(0.20, 0.25)
        y, end = ROOF_Y + r - 0.02, FRONT + rng.uniform(0.35, 0.7)
        p.rod("canal_beam", at(x, y, FILL_TO - rng.uniform(0.2, 0.45)), at(x + rng.uniform(-0.04, 0.04), y, end), r, 10, tone(rng, WOOD, 0.16))
        p.rod("flat_paint", at(x, y, end - 0.01), at(x, y, end + 0.012), r * 0.86, 10, tone(rng, (0.62, 0.53, 0.40), 0.12))
    for k in range(40):
        u, v = (k % 8) / 7.0, (k // 8) / 4.0
        high = 0.22 + 0.62 * math.sin(math.pi * (0.12 + 0.76 * u)) * math.sin(math.pi * (0.2 + 0.6 * v))
        rock(p, at(-2.45 + 4.9 * u + rng.uniform(-0.15, 0.15), ROOF_Y + 0.33 + high * rng.uniform(0.75, 1.0),
                   -2.55 + 3.1 * v + rng.uniform(-0.15, 0.15)),
             rng.uniform(0.62, 1.05), rng, True)
    return p


def stroke(p, a, b, wide, rng, worn=0.0):
    """Chalk dragged over boards by hand: a strip that wavers, thinner where it lets go. A worn one is grey and
    narrow."""
    a, b = Vector(a), Vector(b)
    side = Vector((b.y - a.y, a.x - b.x)).normalized()
    steps, rows = 10, []
    bow = rng.uniform(-0.02, 0.02)
    for k in range(steps + 1):
        u = k / steps
        mid = a.lerp(b, u) + side * (bow * math.sin(math.pi * u) + rng.uniform(-0.004, 0.004))
        half = wide * 0.5 * (1.0 - 0.45 * u ** 3) * rng.uniform(0.75 - 0.2 * worn, 1.1) * (1.0 - 0.45 * worn)
        rows.append([at(mid.x + side.x * s * half, mid.y + side.y * s * half, BOARD_Z + 0.037) for s in (-1, 1)])
    colour = tone(rng, CHALK, 0.03)
    # A sleeve has gone over it somewhere, and there it is almost gone.
    wiped, reach = rng.uniform(0.1, 0.9), rng.uniform(0.12, 0.3)
    fade = [blend(colour, BOARD, min(0.93, worn * (0.75 + 0.9 * math.exp(-((k / steps - wiped) / reach) ** 2)) + rng.uniform(-0.05, 0.05) * worn))
            for k in range(steps + 1)]
    for k, (lo, hi) in enumerate(zip(rows, rows[1:])):
        f = p.bm.faces.new([p.bm.verts.new(v) for v in (lo[0], lo[1], hi[1], hi[0])])
        ends = dict(zip(f.verts, (fade[k], fade[k], fade[k + 1], fade[k + 1])))
        f.normal_update()
        if f.normal.y > 0:
            f.normal_flip()
        p.paint([f], "flat_paint", colour)
        for loop in f.loops:
            loop[p.col] = common.rgba(ends[loop.vert])


def tally(rng):
    """Three broad boards, on each a row of strokes in fives, older and more rubbed towards the top. The last row stops in
    the middle of a five; those three are the newest and stand alone."""
    p = Bits("board_0")
    for row in range(3):
        p.split()
        y = 2.40 - row * 0.70
        for half in (-1, 1):
            beam(p, (-2.32, y + half * 0.172, BOARD_Z), (2.32, y + half * 0.172, BOARD_Z), 0.05, 0.335, rng, BOARD)
        for five in range(5 if row < 2 else 1):
            x, age = -1.80 + five * 0.80, rng.uniform(0.15, 0.45) + (0.15 if row == 0 else 0.0)
            for k in range(4 if row < 2 else 3):
                lean, low = rng.uniform(-0.03, 0.03), rng.uniform(-0.04, 0.04)
                if row < 2:
                    worn = min(0.9, age + rng.choice((-0.1, 0.0, 0.0, 0.35)))
                    stroke(p, (x + k * 0.14 + lean, y + 0.26 + low), (x + k * 0.14 - lean, y - 0.25 + low), 0.066, rng, worn)
                else:
                    stroke(p, (x + 0.02 + k * 0.17 + lean, y + 0.28 + low), (x + 0.02 + k * 0.17 - lean, y - 0.27 + low), 0.080, rng)
            if row < 2:
                stroke(p, (x - 0.10, y - 0.17 + rng.uniform(-0.04, 0.04)), (x + 0.52, y + 0.19 + rng.uniform(-0.04, 0.04)), 0.066, rng, age)
    return p


def bench(rng):
    """Two planks on blocks. One place is sat hollow and pale."""
    p = Bits("bench_0")
    idx = p._slot("canal_beam")
    for n, z in enumerate((SEAT_Z - 0.17, SEAT_Z + 0.17)):
        p.split()
        colour, steps, rings = tone(rng, DARK_WOOD), 48, []
        for k in range(steps + 1):
            x = -2.25 + 4.5 * k / steps
            sat = math.exp(-((x - SEAT_X) / 0.30) ** 2)
            top = SEAT_Y - 0.045 * sat
            ring = [(x, SEAT_Y - 0.09, z - 0.16), (x, SEAT_Y - 0.09, z + 0.16), (x, top - 0.02 * sat * n, z + 0.16), (x, top, z - 0.16)]
            rings.append(([p.bm.verts.new(at(*v)) for v in ring], blend(colour, (1.0, 0.97, 0.90), 0.9 * min(1.0, sat * 1.3))))
        for (a, ca), (b, cb) in zip(rings, rings[1:]):
            for e in range(4):
                f = p.bm.faces.new((a[e], b[e], b[(e + 1) % 4], a[(e + 1) % 4]))
                f.material_index = idx
                for loop in f.loops:
                    loop[p.col] = common.rgba(ca if loop.vert in a else cb)
        for ring, turn in ((rings[0], 1), (rings[-1], -1)):
            p.paint([p.bm.faces.new(ring[0][::turn])], "canal_beam", colour)
    for x in (-1.75, 1.75):
        p.split()
        squared(p, (x, 0.14, SEAT_Z - 0.2), (x, 0.14, SEAT_Z + 0.2), 0.27, rng, DARK_WOOD)
        squared(p, (x, 0.40, SEAT_Z - 0.18), (x, 0.40, SEAT_Z + 0.18), 0.25, rng, DARK_WOOD)
    return p


def reel(rng):
    """Wire on a drum between two round boards, a crank on its axle."""
    p, x, z, y = Part("thing_0"), REEL_X, 0.7, 0.66
    for s in (-1, 1):
        p.rod("canal_timber", at(x + s * 0.34, y, z), at(x + s * 0.40, y, z), 0.56, 22, tone(rng))
        for side in (-1, 1):
            beam(p, (x + s * 0.52, 0.0, z + side * 0.42), (x + s * 0.52, y + 0.06, z), 0.09, 0.11, rng, DARK_WOOD)
        beam(p, (x + s * 0.52, 0.12, z - 0.4), (x + s * 0.52, 0.12, z + 0.4), 0.06, 0.10, rng, DARK_WOOD)
    p.rod("sluice_iron", at(x - 0.62, y, z), at(x + 0.66, y, z), 0.03, 8, IRON)
    for k in range(13):
        a = x - 0.31 + k * 0.0517
        p.rod("flat_paint", at(a - 0.024, y, z), at(a + 0.024, y, z), 0.36 + 0.012 * (k % 2) + rng.uniform(0, 0.01), 20, tone(rng, (0.50, 0.31, 0.17), 0.12))
    bent(p, [at(x + 0.64, y, z), at(x + 0.64, y + 0.30, z + 0.06), at(x + 0.80, y + 0.30, z + 0.06)], 0.024, IRON, 7)
    return p


def box(rng):
    """The box is open and there is nothing in it."""
    p, lid = Part("thing_1"), Part("thing_2")
    x, z = 1.55, 0.25
    turn = Matrix.Translation(at(x, 0, z)) @ Matrix.Rotation(0.22, 4, "Z")
    pine = (0.98, 0.90, 0.74)
    for mid, size in (((0, 0, 0.03), (0.92, 0.54, 0.05)), ((0, -0.26, 0.27), (0.92, 0.035, 0.44)), ((0, 0.26, 0.27), (0.92, 0.035, 0.44)),
                      ((-0.445, 0, 0.27), (0.035, 0.50, 0.44)), ((0.445, 0, 0.27), (0.035, 0.50, 0.44))):
        r = bmesh.ops.create_cube(p.bm, size=1.0, matrix=turn @ Matrix.Translation(mid) @ Matrix.Diagonal((*size, 1.0)))
        p.paint(p._faces(r["verts"]), "canal_beam", tone(rng, pine, 0.07))
    for s in (-1, 1):
        pts = [turn @ Vector((s * 0.47, y, h)) for y, h in ((-0.13, 0.36), (-0.09, 0.27), (0.09, 0.27), (0.13, 0.36))]
        for a, b in zip(pts, pts[1:]):
            p.rod("flat_paint", a, b, 0.017, 6, (0.60, 0.50, 0.34))
    lean = turn @ Matrix.Translation((0.02, 0.47, 0.27)) @ Matrix.Rotation(-1.05, 4, "X") @ Matrix.Diagonal((0.96, 0.58, 0.035, 1.0))
    r = bmesh.ops.create_cube(lid.bm, size=1.0, matrix=lean)
    lid.paint(lid._faces(r["verts"]), "canal_beam", tone(rng, pine, 0.07))
    return [p, lid]


POLE_FOOT, POLE_TOP = (-3.22, 0.0, 1.80), (-3.27, 4.15, 1.76)


def flag(rng):
    pole, cloth = Part("pole_20"), Part("cloth_20")
    pole.rod("canal_timber", at(*POLE_FOOT), at(*POLE_TOP), 0.055, 9, WOOD)
    for k in range(6):
        rock(pole, at(POLE_FOOT[0] + 0.24 * math.cos(k * 1.05), 0.17, POLE_FOOT[2] + 0.24 * math.sin(k * 1.05)), 0.36, rng)
    top = Vector(POLE_TOP) - Vector((0, 0.10, 0))
    down = (Vector(POLE_FOOT) - Vector(POLE_TOP)).normalized()
    across, high, idx = 40, 26, cloth._slot("flat_paint")
    jag = [rng.uniform(-0.07, 0.07) for _ in range(high + 1)]
    points = []
    for j in range(high + 1):
        v = j / high
        # The lower half is torn away, down to a ragged edge.
        left = 1.0 - 0.52 * min(1.0, max(0.0, (v - 0.38) / 0.10)) + jag[j] * (1.0 if v > 0.30 else 0.35)
        for i in range(across + 1):
            u = left * i / across
            # No wind: it falls from the pole in folds, close to it.
            away = 0.34 * (1.0 - math.exp(-3.2 * u)) + 0.05 * u
            fold = (0.12 * math.sin(u * 15.0 + v * 2.2) + 0.05 * math.sin(u * 31.0 - v * 3.0)) * min(1.0, u * 3.0)
            q = top + down * (1.15 * v * (1.0 - 0.18 * u)) + Vector((-away + 0.04 * math.sin(u * 11.0 + v * 4.0) * u, -1.36 * u ** 1.25, fold))
            bleach = min(1.0, 0.35 + 0.75 * u + 1.8 * fold + 0.12 * math.sin(v * 19.0 + u * 7.0))
            points.append((at(q.x, q.y, q.z), max(0.0, bleach)))
    for flip in (False, True):
        vs = [cloth.bm.verts.new(p + Vector((0, 0.004 if flip else 0.0, 0))) for p, _b in points]
        for j in range(high):
            for i in range(across):
                k = j * (across + 1) + i
                quad = (k, k + across + 1, k + across + 2, k + 1)
                f = cloth.bm.faces.new([vs[q] for q in (quad[::-1] if not flip else quad)])
                f.material_index, f.smooth = idx, True
                for loop, q in zip(f.loops, quad[::-1] if not flip else quad):
                    loop[cloth.col] = common.rgba(shade(blend(FADED, BLEACHED, points[q][1]), 0.94 if flip else 1.0))
    for v in (0.02, 0.98):
        c = top + down * (1.15 * v)
        cloth.rod("flat_paint", at(c.x - 0.05, c.y, c.z), at(c.x + 0.07, c.y, c.z), 0.022, 6, (0.60, 0.50, 0.34))
    return pole, cloth, at(*top)


def footing(rng):
    """What lies on the ground: boards before the bench, the wire that runs out behind."""
    p = Part("footing")
    for k in range(5):
        x = -1.9 + k * 0.95 + rng.uniform(-0.04, 0.04)
        beam(p, (x - 0.44, 0.03, -0.1 + rng.uniform(-0.05, 0.05)), (x + 0.44, 0.03, -0.1), 0.30, 0.05, rng, DARK_WOOD)
    line = [at(REEL_X, 0.32, 0.55), at(REEL_X + 0.03, 0.04, 0.2)] + [at(REEL_X + 0.12 * math.sin(k * 1.1), 0.02, -0.4 - k * 0.7) for k in range(8)]
    bent(p, line, 0.016, (0.42, 0.30, 0.22), 5)
    return p


VIEWS = (("front", (0.4, 1.7, 10.5), (0, 2.0, 0), 30), ("board", (0.2, 1.8, 4.6), (-0.2, 1.4, -1.4), 30), ("left", (-7.0, 2.4, 7.0), (-0.5, 1.9, 0), 32), ("flag", (-4.6, 2.2, 6.5), (-3.8, 3.0, 1.5), 45),
         ("back", (5.0, 3.0, -9.0), (0, 1.8, -1), 32))


def build():
    common.reset()
    root = common.empty("PitFaceShelter")
    rng = random.Random(1907)
    loose = [crib(rng), *sides(rng), tally(rng), bench(rng)]
    bits = [stand(b, root) for p in loose for b in p.bits()]
    pole, cloth, tie = flag(rng)
    still = [stand(p, root) for p in [*posts(rng), roof(rng), *loose, reel(rng), *box(rng), pole]]
    still.append(stand(footing(rng), root, (0, 0, 0)))
    stand(cloth, root, tie)
    whole = join("whole", still, root)
    return root, still + bits, whole


def main():
    opts = common.args()
    root, still, whole = build()
    folder = opts["out"] or os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../assets/models/world_two")
    common.export(root, os.path.join(folder, NAME + ".glb"))
    print("whole", common.tris(whole), "all", common.tri_total(root))
    if opts["render"]:
        render(opts["render"], still, VIEWS)


main()
