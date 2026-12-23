"""A board under a small roof where lamps used to hang: two rails of empty hooks, and on the worn whitewash behind each
one the pale shape of what hung there. It stands on a slope, on two stacks of timber.

One file, read by src/world/scene_set.gd: its head says what the names of the parts mean.
Meshes wear the shared surfaces: whitewash and whitewash_beam for the painted boards, canal_timber and canal_beam for bare
wood, sluice_iron, and flat_paint for the pale shapes. The render here knows only the colours; the grain comes in the game.
Godot's axes in every number: x along the front, y up, +z the front.

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/world_two/sink_hook_rack.py -- [--out FOLDER] [--render FOLDER]
"""

import math
import os
import random
import sys

from mathutils import Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _set_common import (IRON, RUSTED, Bits, Part, at, beam, bent, blend, common, join, render, shade, stand, tone)

NAME = "sink_hook_rack"
POST_X = 2.85
WALL = 2.68
WALL_Y0, WALL_Y1 = 0.62, 2.72
WALL_Z = -0.06
RAILS = (2.50, 1.56)
HOOKS = 9
HOOK_X = [-2.32 + 0.58 * k for k in range(HOOKS)]
# The heads of the stacks the posts stand on, and how deep their lowest timber lies.
STACK_TOP, STACK_LOW = -0.42, -1.95

WHITEWASH = (0.70, 0.67, 0.59)
BARE = (0.40, 0.35, 0.29)
GRIME = (0.13, 0.11, 0.09)
SPARED = (0.72, 0.70, 0.62)
# Boards put in later, never whitewashed; and the discs over the hooks, gone dull.
NEWER = (0.60, 0.56, 0.50)
REPLACED = (1, 6)
# What the lamp spared on such a board: raw wood a little paler. flat_paint has no grain to darken it, so this is its own colour.
RAW_SPARED = (0.50, 0.375, 0.26)
DISC = (0.40, 0.41, 0.34)
POST_WOOD = (0.52, 0.48, 0.43)
DARK_WOOD = (0.40, 0.36, 0.32)
SHEET = (0.12, 0.115, 0.11)

# Half the width of a hanging lamp at each height above its foot.
LAMP = [(0.104, 0.0), (0.113, 0.018), (0.113, 0.050), (0.084, 0.064), (0.072, 0.085), (0.080, 0.150), (0.072, 0.215), (0.094, 0.234), (0.094, 0.250), (0.056, 0.298),
        (0.054, 0.324), (0.030, 0.345)]
LAMP_LOW = 0.76


def rub(x, y):
    """How dark hands and soot have made the wall here: a cloud round each lamp, and the spot under the hook."""
    most = 0.0
    for r, rail in enumerate(RAILS):
        for n, hx in enumerate(HOOK_X):
            strength = 0.80 + 0.30 * noise.noise(Vector((n * 1.7, r * 3.1, 4.0)))
            dx, dy = (x - hx) / 0.27, (y - rail + 0.50) / (0.40 if y < rail - 0.50 else 0.46)
            ragged = 1.0 + 0.45 * noise.noise(Vector((x * 5.0, y * 5.0, 2.0)))
            most = max(most, strength * math.exp(-((dx * dx + dy * dy) * ragged) ** 2))
    return most


def wash(x, y, bare=0.0):
    """Whitewash as the years left it: blotched, gone to the wood in places, dark where it was handled."""
    blotch = noise.noise(Vector((x * 1.9, y * 1.5, 0.3)))
    grain = noise.noise(Vector((x * 11.0, y * 2.2, 7.0)))
    colour = shade(WHITEWASH, 0.92 + 0.22 * blotch + 0.10 * grain)
    gone = min(1.0, max(0.0, (bare + 0.9 * grain + 0.9 * blotch - 0.10) * 1.6))
    colour = blend(colour, BARE, 0.85 * gone)
    return blend(colour, GRIME, min(0.94, rub(x, y)))


def plain(x, y):
    """A board that took the place of an older one: raw wood, not half as dark yet."""
    grain = noise.noise(Vector((x * 16.0, y * 0.9, 11.0)))
    colour = shade(NEWER, 1.0 + 0.16 * grain + 0.10 * noise.noise(Vector((x * 2.0, y * 1.7, 5.0))))
    return blend(colour, GRIME, min(0.62, 0.62 * rub(x, y)))


def board(p, x0, x1, y0, y1, z, thick, nx, ny, colour, slot):
    """An upright board whose front takes its colour point by point."""
    idx = p._slot(slot)
    front = [[p.bm.verts.new(at(x0 + (x1 - x0) * i / nx, y0 + (y1 - y0) * j / ny, z + thick / 2)) for i in range(nx + 1)] for j in range(ny + 1)]
    paint = [[common.rgba(colour(x0 + (x1 - x0) * i / nx, y0 + (y1 - y0) * j / ny)) for i in range(nx + 1)] for j in range(ny + 1)]
    for j in range(ny):
        for i in range(nx):
            f = p.bm.faces.new((front[j][i], front[j][i + 1], front[j + 1][i + 1], front[j + 1][i]))
            f.material_index = idx
            for loop, (a, b) in zip(f.loops, ((j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i))):
                loop[p.col] = paint[a][b]
    a, b, c, d = [(at(x, y, z + thick / 2), at(x, y, z - thick / 2)) for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
    quads = [(d[1], c[1], b[1], a[1])] + [(q[0], q[1], r[1], r[0]) for q, r in ((a, b), (b, c), (c, d), (d, a))]
    p.paint([p.bm.faces.new([p.bm.verts.new(v) for v in quad]) for quad in quads], slot, BARE)


def strip(p, rows, z, colours, slot="flat_paint"):
    """Flat on the wall: rows of (left, right, height), from the foot up."""
    idx = p._slot(slot)
    lines = [[p.bm.verts.new(at(x, y, z)) for x in (left, right)] for left, right, y in rows]
    for k, (lo, hi) in enumerate(zip(lines, lines[1:])):
        f = p.bm.faces.new((lo[0], lo[1], hi[1], hi[0]))
        f.material_index = idx
        for loop, n in zip(f.loops, (k, k, k + 1, k + 1)):
            loop[p.col] = common.rgba(colours[n])


def shape(p, x, rail, rng, spared=SPARED):
    """Where a lamp hung the wash kept its colour: some hung there for years, some not. The soot has crept in at the edge."""
    z, low, size = WALL_Z + 0.027, rail - LAMP_LOW, rng.uniform(1.04, 1.12)
    old = rng.uniform(0.0, 0.34)
    lean = rng.uniform(-0.035, 0.035)
    idx = p._slot("flat_paint")

    def colour(cx, cy, edge):
        blotch = noise.noise(Vector((cx * 9.0, cy * 7.0, 5.0)))
        return common.rgba(blend(spared, GRIME, min(0.8, max(0.0, old + 0.16 * blotch + edge))))

    def sheet(lines):
        made = [[(p.bm.verts.new(at(cx, cy, z)), colour(cx, cy, edge)) for cx, cy, edge in line] for line in lines]
        for lo, hi in zip(made, made[1:]):
            for k in range(len(lo) - 1):
                corners = (lo[k], lo[k + 1], hi[k + 1], hi[k])
                f = p.bm.faces.new([v for v, _c in corners])
                f.material_index = idx
                for loop, (_v, c) in zip(f.loops, corners):
                    loop[p.col] = c

    lines = []
    for half, y in LAMP:
        mid, cy = x + lean * (0.36 - y) + rng.uniform(-0.003, 0.003), low + y * size
        half *= size * rng.uniform(0.95, 1.05)
        foot = 0.22 * max(0.0, 1.0 - y / 0.05)
        lines.append([(mid + u * half, cy, foot + (0.30 if abs(u) == 1.0 else 0.0)) for u in (-1.0, -0.78, 0.0, 0.78, 1.0)])
    sheet(lines)
    # The ring it was carried by, up to the hook.
    mid, foot, high = x + lean * 0.02, lines[-1][0][1] - 0.012, rail - 0.235
    arc = [math.pi * (0.04 + 0.92 * k / 12) for k in range(13)]
    sheet([[(mid + r * math.cos(a), foot + (high - foot + (r - 0.066)) * math.sin(a), 0.14) for r in (0.070, 0.057)] for a in arc])


def wall(rng):
    """Upright boards; each takes the shapes on it along. A shape is never cut by a joint: the joints lie between the hooks."""
    p = Bits("wall_0")
    edges = [-WALL] + [(a + b) / 2 for a, b in zip(HOOK_X, HOOK_X[1:])] + [WALL]
    for n, (x0, x1) in enumerate(zip(edges, edges[1:])):
        p.split()
        bare, low, high = rng.uniform(0.0, 0.16), WALL_Y0 - rng.uniform(0.0, 0.07), WALL_Y1
        board(p, x0 + 0.006, x1 - 0.006, low, high, WALL_Z, 0.045, 12, 40,
              *((plain, "canal_timber") if n in REPLACED else (lambda x, y: wash(x, y, bare + 0.5 * max(0.0, 1.0 - (y - low) / 0.25)), "whitewash")))
        for rail in RAILS:
            shape(p, HOOK_X[n], rail, rng, RAW_SPARED if n in REPLACED else SPARED)
    return p


def hook(p, x, rail, rng):
    z, turn = WALL_Z + 0.115, rng.uniform(-0.03, 0.03)
    points = [(0.0, 0.05, 0.0), (0.0, -0.17, 0.03), (0.0, -0.225, 0.06), (turn, -0.245, 0.10), (turn * 1.6, -0.225, 0.14), (turn * 2.0, -0.165, 0.155)]
    bent(p, [at(x + a, rail + b, z + c) for a, b, c in points], 0.0165, shade(IRON, 0.62), 6)
    # A round of blank brass over each, rubbed by a thumb.
    p.rod("sluice_iron", at(x, rail + 0.055, z - 0.022), at(x, rail + 0.055, z + 0.004), 0.052, 12, tone(rng, DISC, 0.12))


def rails(rng):
    out = []
    for n, rail in enumerate(RAILS):
        p = Bits("rail_%d" % n)
        for part, (x0, x1) in enumerate(((-WALL - 0.06, -0.87), (-0.87, 0.87), (0.87, WALL + 0.06))):
            p.split()
            board(p, x0 + 0.004, x1 - 0.004, rail - 0.085, rail + 0.105, WALL_Z + 0.062, 0.055, 26, 3,
                  *((plain, "canal_beam") if (n, part) == (0, 2) else (lambda x, y: wash(x, y, 0.12), "whitewash_beam")))
            for x in HOOK_X:
                if x0 < x < x1:
                    hook(p, x, rail, rng)
        out.append(p)
    return out


def sign(rng):
    """Two broad boards over the hooks, and a small lamp cut from sheet iron nailed flat on them."""
    p = Bits("board_0")
    for n, (y0, y1) in enumerate(((2.75, 3.17), (3.18, 3.60))):
        p.split()
        board(p, -WALL, WALL, y0, y1, WALL_Z + 0.03, 0.05, 44, 5, lambda x, y: wash(x, y, 0.10 + 0.5 * max(0.0, (abs(x) - 2.2))), "whitewash_beam")
    p.split()
    z, size, low = WALL_Z + 0.075, 1.72, 2.83
    out = [(half * size, low + y * size) for half, y in LAMP]
    glass = [k for k, (_h, y) in enumerate(LAMP) if 0.07 < y < 0.23]
    dark = [tone(rng, SHEET, 0.1) for _ in LAMP]
    for part in (range(0, glass[0] + 1), range(glass[-1], len(LAMP))):
        strip(p, [(-out[k][0], out[k][0], out[k][1]) for k in part], z, [dark[k] for k in part], "sluice_iron")
    for s in (-1, 1):
        sides = [sorted((s * out[k][0], s * (out[k][0] - 0.040))) + [out[k][1]] for k in glass]
        strip(p, sides, z, [dark[k] for k in glass], "sluice_iron")
    # The flame, and the ring it is carried by.
    foot = out[glass[0]][1]
    strip(p, [(-0.026, 0.026, foot), (-0.034, 0.034, foot + 0.07), (-0.004, 0.004, foot + 0.17)], z, dark[:3], "sluice_iron")
    top = out[-1][1]
    ring = [at(0.088 * math.cos(a), top + 0.045 + 0.092 * math.sin(a), z) for a in (math.pi * (-0.12 + 1.24 * k / 9) for k in range(10))]
    bent(p, ring, 0.012, SHEET, 5)
    for x, y in ((-0.13, low + 0.05), (0.13, low + 0.05), (0.0, low + 0.52)):
        p.rod("sluice_iron", at(x, y, z - 0.03), at(x, y, z + 0.014), 0.013, 6, RUSTED)
    return p


def posts(rng):
    """Two posts let deep into the slope, each braced from behind; between and around them stand the stacks."""
    out = []
    for n, s in enumerate((-1, 1)):
        p = Part("post_%d" % n)
        x = s * POST_X
        beam(p, (x, STACK_LOW - 0.15, 0.0), (x + rng.uniform(-0.02, 0.02), 3.74, 0.0), 0.24, 0.24, rng, POST_WOOD)
        beam(p, (x, STACK_LOW, -1.42), (x, 1.55, -0.12), 0.15, 0.15, rng, DARK_WOOD)
        beam(p, (x - s * 0.06, 3.02, -0.16), (x - s * 0.62, 3.66, -0.16), 0.12, 0.12, rng, DARK_WOOD)
        for y in (0.42, 2.02):
            p.rod("sluice_iron", at(x, y, 0.115), at(x, y, 0.150), 0.036, 6, shade(RUSTED, 0.8))
        out.append(p)
    return out


def roof(rng):
    """Boards laid over each other, falling to the back, with a sheet of iron over one gap."""
    p = Part("roof_0")
    for x in (-POST_X, 0.0, POST_X):
        beam(p, (x, 3.86, 0.62), (x, 3.62, -0.72), 0.12, 0.14, rng, DARK_WOOD)
    beam(p, (-POST_X - 0.3, 3.70, 0.0), (POST_X + 0.3, 3.70, 0.0), 0.16, 0.16, rng, POST_WOOD)
    for k in range(5):
        u = k / 4.0
        y, z = 3.955 - 0.235 * u + 0.012 * (k % 2), 0.66 - 1.32 * u
        a, b = -POST_X - 0.42 - rng.uniform(0.0, 0.12), POST_X + 0.42 + rng.uniform(0.0, 0.12)
        beam(p, (a, y + rng.uniform(-0.01, 0.01), z), (b, y, z), 0.355, 0.032, rng, POST_WOOD)
    return p


def shelf(rng):
    p = Bits("bench_0")
    for z, w in ((0.10, 0.21), (0.32, 0.20)):
        p.split()
        beam(p, (-WALL - 0.06, 0.66, z), (WALL + 0.06, 0.66 + rng.uniform(-0.006, 0.006), z), w, 0.045, rng, POST_WOOD)
    for x in (-1.9, 0.0, 1.9):
        p.split()
        beam(p, (x, 0.40, 0.0), (x, 0.62, 0.36), 0.07, 0.07, rng, DARK_WOOD)
    return p


def can(rng):
    """An oil can with a long spout, and the funnel beside it, mouth down."""
    p, f = Part("thing_0"), Part("thing_1")
    x, y, z = 1.66, 0.685, 0.20
    tin = (0.42, 0.40, 0.36)
    p.rod("sluice_iron", at(x, y, z), at(x, y + 0.20, z), 0.105, 16, tin)
    p.rod("sluice_iron", at(x, y + 0.20, z), at(x, y + 0.27, z), 0.105, 16, shade(tin, 0.85), r2=0.035)
    bent(p, [at(x + 0.09, y + 0.05, z), at(x + 0.20, y + 0.16, z), at(x + 0.31, y + 0.31, z)], 0.014, tin)
    bent(p, [at(x - 0.10, y + 0.17, z), at(x - 0.18, y + 0.15, z), at(x - 0.18, y + 0.05, z), at(x - 0.10, y + 0.03, z)], 0.010, tin)
    f.rod("sluice_iron", at(x - 0.52, y, z + 0.02), at(x - 0.52, y + 0.11, z + 0.02), 0.095, 14, shade(tin, 0.9), r2=0.02)
    f.rod("sluice_iron", at(x - 0.52, y + 0.11, z + 0.02), at(x - 0.52, y + 0.20, z + 0.02), 0.018, 8, shade(tin, 0.9))
    return [p, f]


def footing(rng):
    """Two stacks of squared timber let into the slope, and a plank from one to the other to stand on."""
    p = Part("footing")
    thick = 0.26
    for s in (-1, 1):
        x, k, y = s * POST_X, 0, STACK_TOP - thick / 2
        while y > STACK_LOW:
            for side in (-1, 1):
                if k % 2 == 1:
                    beam(p, (x - 0.62 - rng.uniform(0, 0.12), y, -0.34 + side * 0.44), (x + 0.62 + rng.uniform(0, 0.12), y, -0.34 + side * 0.44), thick, thick, rng, DARK_WOOD)
                else:
                    beam(p, (x + side * 0.44, y, -1.02 - rng.uniform(0, 0.1)), (x + side * 0.44, y, 0.92 + rng.uniform(0, 0.1)), thick, thick, rng, DARK_WOOD)
            y -= thick
            k += 1
    for n, z in enumerate((0.42, 0.74)):
        beam(p, (-POST_X - 0.35 - 0.15 * n, STACK_TOP + 0.03, z), (POST_X + 0.3, STACK_TOP + 0.03, z), 0.29, 0.06, rng, POST_WOOD)
    return p


VIEWS = (("front", (0.3, 1.9, 9.0), (0, 1.7, 0), 34), ("near", (-0.9, 1.75, 2.9), (-0.7, 2.0, 0), 28), ("side", (-6.0, 2.2, 5.5), (0, 1.5, 0), 32), ("back", (5.0, 2.6, -6.5), (0, 1.4, 0), 32))


def build():
    common.reset()
    root = common.empty("SinkHookRack")
    rng = random.Random(1911)
    loose = [wall(rng), *rails(rng), sign(rng), shelf(rng)]
    bits = [stand(b, root) for p in loose for b in p.bits()]
    still = [stand(p, root) for p in [*posts(rng), roof(rng), *loose, *can(rng)]]
    still.append(stand(footing(rng), root, (0, 0, 0)))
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
