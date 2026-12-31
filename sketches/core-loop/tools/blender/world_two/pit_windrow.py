"""The Pit's windrow: 48 m of graded spoil along the haul road, laid over the low bank that is there already.

Fines with cobbles, mostly fist to head size beside a two-metre ball, a few larger ones and more of them at the foot.
The bank under it is 10 m wide and 1.5 m high with a round back, and the ball rolls on that bank, so nothing here stands
more than PROUD above it. src/world/kit_dressing.gd lays it: x along the road, y up, the crest of the bank at the origin.

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/world_two/pit_windrow.py -- [--out FOLDER]
"""

import math
import os
import random
import sys

import bmesh
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _set_common import Part, at, common, stand

NAME = "pit_windrow"
LONG = 48.0
HIGH, HALF = 1.5, 5.0
PROUD = 0.30
STONES = 400
common.SLOTS["world_rock_loose"] = {"vc": True, "rough": 0.95, "metal": 0.0}


def bank(z):
    return -HIGH * (z / HALF) ** 2


def worn(film, dark):
    """The rock's shader reads a pale film off the red of the vertex colour and dark varnish off the blue."""
    return (film, 0.0, dark)


def half_wide(x):
    return HALF * (0.80 + 0.13 * noise.noise((x * 0.35, 3.1, 0.0)))


def skin(x, z):
    v = z / half_wide(x)
    ends = min(1.0, (LONG / 2 - abs(x)) / 2.5)
    lump = 0.17 + 0.10 * noise.noise((x * 0.8, z * 0.8, 1.0)) + 0.06 * noise.noise((x * 2.3, z * 2.3, 5.0))
    return bank(z) - 0.22 + (0.22 + lump) * (1.0 - v ** 4) * (0.35 + 0.65 * ends)


def fines(p):
    """The heap's own skin: lumpy on top, its edges under the road and frayed along it."""
    idx = p._slot("world_rock_loose")
    cols, rows = 96, 12
    grid = []
    for i in range(cols + 1):
        x = -LONG / 2 + LONG * i / cols
        line = []
        for j in range(rows + 1):
            z = (2.0 * j / rows - 1.0) * half_wide(x)
            line.append(p.bm.verts.new(at(x, skin(x, z), z)))
        grid.append(line)
    for i in range(cols):
        for j in range(rows):
            f = p.bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
            f.material_index, f.smooth = idx, True
            for loop in f.loops:
                loop[p.col] = common.rgba(worn(0.1, 0.55 + 0.3 * noise.noise(loop.vert.co * 0.5)))


def stone(p, x, z, size, rng):
    """One broken stone, let into the heap so far that its top keeps under PROUD."""
    bm = bmesh.new()
    for _ in range(10):
        d = Vector([rng.gauss(0, 1) for _ in range(3)]).normalized() * rng.uniform(0.8, 1.0)
        bm.verts.new((d.x * size, d.y * size * rng.uniform(0.7, 0.9), d.z * size * 0.7))
    bmesh.ops.convex_hull(bm, input=bm.verts[:])
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    turn = Matrix.Rotation(rng.uniform(0, math.tau), 3, "Z") @ Matrix.Rotation(rng.uniform(-0.4, 0.4), 3, "X")
    spots = {v: turn @ v.co for v in bm.verts}
    # Blender's axes: a point's own place across the bank is -y.
    room = min(PROUD + bank(z - q.y) - q.z for q in spots.values())
    # Its underside is in the fines, even where the skin runs straight between two of its points.
    low, high = min(q.z for q in spots.values()), max(q.z for q in spots.values())
    seat = skin(x, z) - min(0.16, 0.5 * (high - low)) - low
    middle = at(x, min(seat, room), z)
    new = {v: p.bm.verts.new(middle + q) for v, q in spots.items()}
    p.paint([p.bm.faces.new([new[v] for v in f.verts]) for f in bm.faces], "world_rock_loose", worn(rng.uniform(0.0, 0.4), rng.uniform(0.1, 0.7)))
    bm.free()


def main():
    opts = common.args()
    common.reset()
    root = common.empty("PitWindrow")
    rng = random.Random(1916)
    p = Part("Windrow")
    fines(p)
    for _ in range(STONES):
        z = rng.gauss(0.0, 1.0) * HALF * 0.42
        x = rng.uniform(-LONG / 2 + 0.6, LONG / 2 - 0.6)
        if abs(z) > half_wide(x) * 0.88:
            continue
        big = rng.random() < 0.05 + 0.10 * abs(z) / HALF
        stone(p, x, z, rng.uniform(0.45, 0.8) if big else rng.uniform(0.14, 0.40), rng)
    whole = stand(p, root, (0, 0, 0))
    folder = opts["out"] or os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../assets/models/world_two")
    common.export(root, os.path.join(folder, NAME + ".glb"), recalc_closed=False)
    print("tris", common.tris(whole))


main()
