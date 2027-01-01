"""glass_hall.glb: the inside of the glass hall. Its floor is at 9 m, its roof lies at 32.9 m, and the ground climbs from 30 m
each side of its middle, so all of this stands in that bank or over it and the floor stays free.

Column     brick pier and cast-iron column. 0 is the floor, the top carries the roof.
Rib        half of an iron arch, from the middle of the roof out to its edge. 0 is the underside of the glass. It is no deeper
           than the glass itself wherever a ball may come through, and thickens to a pierced bracket at its column.
Bars       the glazing bars of one roof pane, 78 by 22.8 m about its middle. They hang under the glass.
Furnace    a brick pot furnace built into the bank. Its mouth looks along +z.
Bench      an iron-topped table with pipes and tools, on the solid that stands there (3 by 1.1 by 9 m about its middle).
ShelfCrates, ShelfPipes, ShelfWare   a brick step in the bank with what is kept on it. The front looks along +z.
Lantern    an iron bracket with a pale lamp, for the two columns at the way out. It looks along +z.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402,F401  (brings bmesh and mathutils)
import _fired_common as kc  # noqa: E402
import _glass_common as gc  # noqa: E402

HIGH = 23.9
ROOF_HALF = 39.0
PANE = (78.0, 22.8)
SHEETS = (30, 4)
COLUMN_X = 32.4


def column(b):
    b.box("fired_brick", (2.3, 5.6, 2.3), (0.0, -1.0, 0.0), ch=0.05)
    for y in (0.7, 1.5):
        b.box("fired_brick", (2.42, 0.22, 2.42), (0.0, y, 0.0), ch=0.03)
    b.box("lava_old", (2.6, 0.34, 2.6), (0.0, 1.97, 0.0), ch=0.08)
    b.box("iron_belt", (1.5, 0.14, 1.5), (0.0, 2.21, 0.0), ch=0.03)
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            b.cyl("iron_belt", (sx * 0.58, 2.26, sz * 0.58), (sx * 0.58, 2.38, sz * 0.58), 0.09, segs=6)
    shaft = [(0.62, 2.28), (0.62, 2.5), (0.48, 2.66), (0.52, 2.82), (0.40, 3.0), (0.37, 7.8), (0.47, 7.9), (0.47, 8.1), (0.36, 8.2),
             (0.33, 15.0), (0.43, 15.1), (0.43, 15.3), (0.32, 15.4), (0.29, 21.6), (0.42, 21.75), (0.36, 21.95), (0.40, 22.4), (0.66, 23.0), (0.72, 23.2), (0.72, 23.4), (0.0, 23.4)]
    # Eight flutes, so the light breaks along it.
    gc.turned(b, "iron_belt", shaft, 16, rough=lambda a, s: -0.07 * (0.5 + 0.5 * math.cos(8.0 * a)) if 3.0 < s < 21.6 else 0.0)
    b.box("iron_belt", (1.5, 0.5, 1.5), (0.0, 23.65, 0.0), ch=0.04)


def rib(b):
    iron = "iron_belt"
    b.box(iron, (ROOF_HALF, 0.62, 0.10), (ROOF_HALF * 0.5, 0.42, 0.0))
    b.box(iron, (ROOF_HALF, 0.09, 0.24), (ROOF_HALF * 0.5, 0.74, 0.0))
    b.box(iron, (ROOF_HALF, 0.09, 0.24), (ROOF_HALF * 0.5, 0.10, 0.0))
    for i in range(20):
        b.box(iron, (0.08, 0.56, 0.20), (1.0 + i * 1.95, 0.42, 0.0))
    # The bracket: a bent flange from the column to the arch, and iron rings that shrink into the corner.
    for x0, y0, x1, y1, way in ((31.9, -8.4, 26.6, 0.06, 1.0), (32.9, -5.8, 38.6, 0.06, -1.0)):
        path = []
        for k in range(13):
            a = k / 12.0 * math.pi * 0.5
            path.append((x1 + (x0 - x1) * math.cos(a), y0 + (y1 - y0) * math.sin(a), 0.0))
        for p, q in zip(path, path[1:]):
            mid = [(p[i] + q[i]) * 0.5 for i in range(3)]
            long = math.dist(p, q)
            b.box(iron, (long + 0.06, 0.13, 0.30), mid, (0.0, 0.0, math.atan2(q[1] - p[1], q[0] - p[0])))
        corner = (x0, y1)
        for share, r in ((0.60, 0.95), (0.34, 0.52), (0.16, 0.26)) if way > 0 else ((0.56, 0.74), (0.28, 0.42)):
            at = (corner[0] - way * r - 0.02 * way, corner[1] - (1.0 - share) * 0.0 - r - 0.02, 0.0)
            at = (at[0] - way * (1.0 if share == 0.60 else 0.0) * 0.55, at[1] - (0.95 if share == 0.60 else 0.0), 0.0) if way > 0 else at
            ring = [(at[0] + r * math.cos(math.tau * k / 16), at[1] + r * math.sin(math.tau * k / 16), 0.0) for k in range(16)]
            gc.bent(b, iron, ring, 0.075, segs=6, closed=True)
        b.cyl(iron, (x0, y0, 0.0), (x0, y1, 0.0), 0.12, segs=8)
        b.cyl(iron, (x0 - way * 0.1, y0 + 0.3, 0.0), ((x0 + x1) * 0.5, y1 - 0.05, 0.0), 0.07, segs=6)


def bars(b):
    wide, long = PANE
    for i in range(SHEETS[0] + 1):
        x = (i / SHEETS[0] - 0.5) * (wide - 0.14)
        heavy = i % 6 == 0
        b.box("iron_belt", (0.17 if heavy else 0.09, 0.42 if heavy else 0.20, long), (x, 0.26 if heavy else 0.36, 0.0))
    for j in range(SHEETS[1] + 1):
        z = (j / SHEETS[1] - 0.5) * (long - 0.14)
        b.box("iron_belt", (wide, 0.12, 0.10), (0.0, 0.38, z))


def mouth(b, wide, high, foot, z, deep):
    """An arched mouth: jambs, wedge bricks round the arch, and the glow behind them."""
    half = wide * 0.5
    spring = foot + high - half
    for sx in (-1.0, 1.0):
        b.box("soot_brick", (0.55, spring - foot, deep), (sx * (half + 0.27), (spring + foot) * 0.5, z + deep * 0.5), ch=0.03)
    n = 13
    for k in range(n):
        a = math.pi * (k + 0.5) / n
        b.box("soot_brick" if k % 2 else "fired_brick", (0.58, math.pi * (half + 0.29) / n * 0.96, deep + (0.05 if k % 2 else 0.0)),
              (math.cos(a) * (half + 0.29), spring + math.sin(a) * (half + 0.29), z + deep * 0.5), (0.0, 0.0, a), ch=0.02)
    rim = [(half, foot, z + 0.03), (half, spring, z + 0.03)] + [(math.cos(math.pi * k / 12) * half, spring + math.sin(math.pi * k / 12) * half, z + 0.03) for k in range(1, 12)] + [(-half, spring, z + 0.03), (-half, foot, z + 0.03)]
    b.plate_poly("ember_hole", rim, 0.04)


def furnace(b):
    brick = "fired_brick"
    # The front stands in the bank's foot. Everything behind it runs into the bank.
    b.box(brick, (6.8, 6.4, 6.0), (0.0, -0.2, -3.0), ch=0.08)
    b.box("lava_old", (7.2, 0.30, 0.9), (0.0, 0.12, 0.0), ch=0.06)
    b.box("soot_brick", (7.1, 0.34, 6.2), (0.0, 3.05, -2.95), ch=0.05)
    dome = [(3.35, 3.1), (3.3, 3.9), (3.05, 4.8), (2.55, 5.7), (1.9, 6.4), (1.25, 6.85), (1.15, 7.2), (1.0, 11.5), (0.95, 15.0), (1.15, 15.1), (1.15, 15.5), (0.80, 15.5), (0.78, 14.9), (0.0, 14.8)]
    gc.turned(b, brick, dome, 24, at=(0.0, 0.0, -3.1))
    for r, y in ((3.36, 3.75), (2.86, 5.25), (1.18, 7.4), (1.10, 10.4), (1.05, 13.2)):
        gc.turned(b, "iron_belt", [(r, y - 0.11), (r + 0.09, y - 0.10), (r + 0.09, y + 0.10), (r - 0.05, y + 0.11)], 24, at=(0.0, 0.0, -3.1))
    mouth(b, 2.3, 2.1, 0.95, 0.0, 0.62)
    # A sill of iron that has worn hollow, a rest for the pipes, and tie bars that hold the front together.
    b.box("iron_belt", (3.7, 0.16, 0.95), (0.0, 0.88, 0.42), ch=0.03)
    for sx in (-1.0, 1.0):
        b.box("iron_belt", (0.16, 5.6, 0.12), (sx * 2.75, 0.3, 0.06), ch=0.02)
        b.box("iron_belt", (0.42, 0.42, 0.14), (sx * 2.75, 2.45, 0.10), ch=0.05)
        b.cyl("iron_belt", (sx * 2.75, 2.45, 0.1), (sx * 2.75, 2.45, 0.32), 0.10, segs=6)
        # Small reheating holes left and right of the mouth.
        hole = [(sx * 2.1 + 0.24 * math.cos(math.tau * k / 10), 1.75 + 0.24 * math.sin(math.tau * k / 10), 0.05) for k in range(10)]
        b.plate_poly("ember_hole", hole, 0.03)
        ring = [(sx * 2.1 + 0.33 * math.cos(math.tau * k / 14), 1.75 + 0.33 * math.sin(math.tau * k / 14), 0.05) for k in range(14)]
        gc.bent(b, "soot_brick", ring, 0.10, segs=6, closed=True)
    b.box("iron_belt", (7.0, 0.13, 0.10), (0.0, 2.72, 0.07), ch=0.02)
    # Pipes that wait in the sill with their noses in the heat.
    for k, x in enumerate((-0.55, 0.05, 0.5)):
        b.cyl("iron_belt", (x * 0.7, 1.12, 0.1), (x * 1.6, 0.95 - 0.05 * k, 1.15), 0.05, segs=6)


def pipe(b, a, q):
    b.cyl("iron_belt", a, q, 0.035, 0.045, segs=6)


def bench(b):
    top = 0.55
    b.box("iron_belt", (2.9, 0.12, 8.9), (0.0, top - 0.06, 0.0), ch=0.03)
    for z in (-3.7, 0.0, 3.7):
        for sx in (-1.0, 1.0):
            b.box("timber_old", (0.30, 0.98, 0.30), (sx * 1.14, -0.06, z), ch=0.03)
        b.box("timber_old", (2.5, 0.24, 0.22), (0.0, 0.33, z), ch=0.02)
    for sx in (-1.0, 1.0):
        b.box("timber_old", (0.14, 0.26, 8.4), (sx * 1.2, 0.34, 0.0), ch=0.02)
    b.box("timber_old", (2.2, 0.08, 8.0), (0.0, -0.28, 0.0), ch=0.02)
    # Pipes lie in a notched rail along one side, their noses out over the end.
    for z in (-3.4, -1.4):
        b.box("timber_old", (1.2, 0.16, 0.14), (-0.65, top + 0.08, z), ch=0.02)
    for i in range(5):
        pipe(b, (-1.12 + i * 0.23, top + 0.19, -4.1 + 0.13 * (i % 3)), (-1.10 + i * 0.23, top + 0.19, -0.6 - 0.2 * (i % 2)))
    # Jacks: two blades on a sprung bow. Shears. Wooden blocks and a paddle, black from the glass.
    for x, z, s in ((0.55, -1.8, 1.0), (0.95, -0.5, 0.85)):
        gc.bent(b, "iron_belt", [(x - 0.03, top + 0.05, z + 0.55 * s), (x - 0.10, top + 0.05, z), (x - 0.12, top + 0.05, z - 0.30 * s), (x, top + 0.06, z - 0.46 * s),
                                 (x + 0.12, top + 0.05, z - 0.30 * s), (x + 0.10, top + 0.05, z), (x + 0.03, top + 0.05, z + 0.55 * s)], 0.03, segs=6)
    for x, z, r in ((0.3, 1.0, 0.26), (0.95, 1.35, 0.20), (0.45, 1.75, 0.17)):
        gc.turned(b, "timber_old", [(0.0, 0.0), (r * 0.8, 0.0), (r, r * 0.5), (r, r), (r * 0.8, r), (r * 0.55, r * 0.5), (0.0, r * 0.35)], 14, at=(x, top, z))
        b.cyl("timber_old", (x + r * 0.9, top + r * 0.6, z), (x + r * 0.9 + 0.5, top + r * 0.8, z + 0.1), 0.035, segs=6)
    # What came off the pipes last, set down to cool.
    for x, z, r, h in ((-0.7, 2.0, 0.22, 0.46), (-0.2, 2.6, 0.17, 0.38), (-0.85, 3.0, 0.19, 0.30), (0.5, 3.1, 0.24, 0.34), (0.95, 3.7, 0.15, 0.44)):
        vessel(b, (x, top, z), r, h)
    b.box("clay", (0.9, 0.05, 0.7), (0.8, top + 0.025, 2.5), ch=0.01)


def vessel(b, at, r, h, kind=0):
    if kind == 0:
        shape = [(0.0, 0.0), (r * 0.8, 0.0), (r, 0.12 * h), (r, 0.55 * h), (r * 0.75, 0.70 * h), (r * 0.30, 0.80 * h), (r * 0.26, 0.96 * h), (r * 0.36, h), (r * 0.18, h), (0.0, 0.90 * h)]
    elif kind == 1:
        shape = [(0.0, 0.0), (r * 0.55, 0.02 * h), (r * 0.95, 0.22 * h), (r, 0.42 * h), (r * 0.80, 0.66 * h), (r * 0.30, 0.80 * h), (r * 0.20, 0.95 * h), (r * 0.28, h), (0.0, 0.98 * h)]
    else:
        shape = [(0.0, 0.0), (r * 0.5, 0.0), (r * 0.62, 0.3 * h), (r, h), (r * 0.9, h), (r * 0.5, 0.35 * h), (0.0, 0.25 * h)]
    gc.turned(b, "glass_thick", shape, 12, at=at)


def step(b, wide):
    b.box("fired_brick", (wide, 3.0, 2.6), (0.0, -1.62, -1.3), ch=0.05)
    b.box("fired_brick", (wide + 0.12, 0.16, 0.36), (0.0, -0.16, 0.0), ch=0.03)
    b.box("timber_old", (wide, 0.10, 2.4), (0.0, -0.05, -1.2), ch=0.02)


def crate(b, x, y, z, w, h, d, turn, dice):
    ct, st = math.cos(turn), math.sin(turn)
    def at(px, py, pz):
        return (x + px * ct + pz * st, y + py, z - px * st + pz * ct)
    rot = (0.0, turn, 0.0)
    for k in range(3):
        for sz in (-1.0, 1.0):
            b.box("timber_old", (w, h * 0.27, 0.04), at(0.0, h * (0.17 + 0.33 * k), sz * d * 0.5), rot, ch=0.008)
        for sx in (-1.0, 1.0):
            b.box("timber_old", (0.04, h * 0.27, d), at(sx * w * 0.5, h * (0.17 + 0.33 * k), 0.0), rot, ch=0.008)
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            b.box("timber_old", (0.09, h, 0.09), at(sx * (w * 0.5 - 0.06), h * 0.5, sz * (d * 0.5 + 0.03)), rot)
    # Straw, and the necks that stand in it.
    b.box("clay", (w - 0.08, h * 0.7, d - 0.08), at(0.0, h * 0.42, 0.0), rot)
    for i in range(3):
        for j in range(2):
            px, pz = (i - 1) * w * 0.29, (j - 0.5) * d * 0.44
            if dice.random() < 0.86:
                vessel(b, at(px, h * 0.55, pz), 0.13, 0.46 + 0.10 * dice.random())


def shelf_crates(b):
    dice = random.Random(5)
    step(b, 5.6)
    crate(b, -1.7, 0.0, -0.85, 1.35, 0.85, 1.0, 0.06, dice)
    crate(b, -0.1, 0.0, -0.95, 1.35, 0.85, 1.0, -0.09, dice)
    crate(b, 1.7, 0.0, -0.85, 1.5, 0.95, 1.05, 0.12, dice)
    crate(b, -0.85, 0.87, -1.0, 1.35, 0.85, 1.0, 0.16, dice)


def shelf_pipes(b):
    dice = random.Random(8)
    step(b, 5.6)
    for x in (-2.4, 2.4):
        b.box("timber_old", (0.16, 2.7, 0.16), (x, 1.35, -1.0), ch=0.02)
    for y in (1.0, 2.35):
        b.box("timber_old", (5.1, 0.16, 0.12), (0.0, y, -0.94), ch=0.02)
    for i in range(13):
        x = -2.15 + i * 0.36 + dice.uniform(-0.06, 0.06)
        if i not in (4, 9):
            pipe(b, (x, 0.02, -0.45), (x + dice.uniform(-0.05, 0.05), 2.9 + dice.uniform(-0.25, 0.25), -0.83))
    # Three keep a cold knob of glass at the nose.
    for x in (-1.79, 0.37, 1.81):
        gc.turned(b, "glass_thick", [(0.0, 0.0), (0.10, 0.04), (0.17, 0.16), (0.15, 0.30), (0.06, 0.38), (0.0, 0.40)], 10, at=(x, 2.72, -0.81))


def shelf_ware(b):
    dice = random.Random(11)
    step(b, 5.6)
    for x in (-2.6, 0.0, 2.6):
        b.box("timber_old", (0.12, 2.5, 0.9), (x, 1.25, -1.25), ch=0.02)
    for y in (0.0, 1.05, 2.1):
        if y > 0.0:
            b.box("timber_old", (5.4, 0.09, 1.0), (0.0, y, -1.25), ch=0.02)
        x = -2.35
        while x < 2.4:
            r = dice.uniform(0.15, 0.27) if y > 0.0 else dice.uniform(0.24, 0.36)
            if abs(x + r) > r + 0.06 and x + r < 2.45 and dice.random() < 0.9:
                vessel(b, (x + r, y + (0.045 if y > 0.0 else 0.0), -1.2 + dice.uniform(-0.12, 0.12)), r, dice.uniform(1.9, 2.7) * r, dice.choice((0, 1, 1, 2)))
            x += 2.0 * r + dice.uniform(0.06, 0.16)


def lantern(b):
    iron = "iron_belt"
    b.box(iron, (0.36, 0.9, 0.10), (0.0, 0.2, 0.05), ch=0.03)
    gc.bent(b, iron, [(0.0, 0.45, 0.05), (0.0, 0.72, 0.5), (0.0, 0.70, 1.0), (0.0, 0.52, 1.25)], 0.055)
    gc.bent(b, iron, [(0.0, -0.10, 0.05), (0.0, 0.18, 0.42), (0.0, 0.62, 0.62)], 0.04)
    at = (0.0, -0.55, 1.25)
    gc.turned(b, "lamp_pale", [(0.0, 0.0), (0.24, 0.02), (0.30, 0.28), (0.27, 0.58), (0.16, 0.74), (0.0, 0.76)], 12, at=at)
    gc.turned(b, iron, [(0.0, 1.12), (0.10, 1.05), (0.16, 0.86), (0.42, 0.70), (0.42, 0.66), (0.20, 0.72), (0.0, 0.80)], 12, at=at)
    gc.turned(b, iron, [(0.0, -0.10), (0.20, -0.06), (0.26, 0.03), (0.0, 0.03)], 12, at=at)
    for k in range(4):
        a = math.tau * (k + 0.5) / 4
        c, s = math.cos(a), math.sin(a)
        gc.bent(b, iron, [(c * 0.25, at[1] + 0.0, at[2] + s * 0.25), (c * 0.33, at[1] + 0.30, at[2] + s * 0.33), (c * 0.30, at[1] + 0.68, at[2] + s * 0.30)], 0.02, segs=5)


kc.SLOT_COLORS["lamp_pale"] = ((1.0, 0.92, 0.74), 0.3, 0.0)
kc.reset()
root = kc.make_root("GlassHall")
gc.piece("Column", column, root, seed=2)
gc.piece("Rib", rib, root, seed=3)
gc.piece("Bars", bars, root, seed=4)
gc.piece("Furnace", furnace, root, soot=[((0.0, 2.6, 0.4), 2.6), ((0.0, 15.0, -3.1), 3.0)], seed=5)
gc.piece("Bench", bench, root, seed=6)
gc.piece("ShelfCrates", shelf_crates, root, seed=7)
gc.piece("ShelfPipes", shelf_pipes, root, seed=8)
gc.piece("ShelfWare", shelf_ware, root, seed=9)
gc.piece("Lantern", lantern, root, seed=10)
gc.finish("glass_hall", root, 40000, "res://src/presentation/glass_works.gd",
          "The glass hall from within: brick piers and cast-iron columns, pierced ribs, glazing bars, a pot furnace, a bench with its tools, shelves of crates, pipes and ware, and the lamps at the way out.")
