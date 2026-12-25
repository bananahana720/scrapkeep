"""What hides behind the canal: a patch of loose brick, and a star-cracked plate in the floor.

canal_loose_bricks          4 x 3 x 0.45: loose courses under a dripping pipe stub, stained
canal_loose_bricks_broken   the stub and twelve clumps of brick, in place
cracked_plate               5 x 5: a concrete plate in an iron frame, a star crack and a worn red ring
cracked_plate_broken        the frame and five wedges

The bricks stand on the floor, face -z. The plate's pivot is at floor level: place it on the floor
and its concrete stands 2.5 cm proud.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_secrets.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import TAU, V, g, kit, mix, noise, shade  # noqa: E402

RECIPE = "canal_secrets.py"
COURSE, BRICK = 0.272, 0.236
W, ROWS = 4.0, 11
RED = ["a9573c", "b96a47", "96482f", "8a5444", "c07b55"]


def bricks():
    """(key, centre, size, colour) for every brick, running bond, a few gaps and sags."""
    out = []
    for r in range(ROWS):
        x = -W / 2.0 - (0.27 if r % 2 else 0.0)
        k = 0
        while x < W / 2.0 - 0.08:
            x0, x1 = max(-W / 2.0, x), min(W / 2.0, x + 0.53)
            x += 0.565
            k += 1
            if x1 - x0 < 0.12 or (r, k) in ((4, 4), (7, 2)):
                continue
            cx, cy = (x0 + x1) / 2.0, COURSE * r + BRICK / 2.0
            loose = noise("loose", r, k)
            push = -0.05 * noise("push", r, k) if loose > 0.72 else (noise("set", r, k) - 0.5) * 0.02
            sag = -0.025 if loose > 0.85 and r else 0.0
            colour = c.pick(("red", r, k), *RED)
            # The leak runs down from the stub: wet and near black in the middle, damp at its edges.
            off = abs(cx - 0.25 - 0.25 * math.sin(cy * 2.1))
            below = cy < 2.72
            if below and off < 0.4:
                colour = mix(colour, "120f0c", 0.82)
            elif below and off < 0.7:
                colour = mix(colour, "231813", 0.4 + 0.25 * noise("damp", r, k))
            elif cy < 0.3:
                colour = mix(colour, c.CONCRETE_WET, 0.45)
            out.append(((r, k), V(cx, cy + sag, -0.02 + push), V(x1 - x0, BRICK, 0.3), colour))
    return out


def brick(b, centre, size, colour):
    lo, hi = centre - size / 2.0, centre + size / 2.0
    c.slab(b, "dam_concrete", lo, hi, colour, chamfer=0.022, edge=shade(colour, 1.3))


def stub(b):
    """The pipe end that drips, above the stain."""
    b.tube("sluice_iron", [(0.25, 2.82, 0.15), (0.25, 2.82, -0.26), (0.25, 2.74, -0.36)], 0.12, 9, c.RUST,
           caps=False, smooth=False)
    b.tube("sluice_iron", [(0.25, 2.76, -0.335), (0.25, 2.73, -0.372)], 0.15, 9, c.IRON_EDGE, smooth=False)
    b.cyl("sluice_iron", (0.25, 2.755, -0.342), (0.25, 2.722, -0.384), 0.095, 9, "2c2723", smooth=False)


def running_line(b):
    """The water still running: one thin pale line down the middle of the wet stain."""
    path = []
    for i in range(10):
        y = 2.66 - (2.66 - 0.12) * i / 9.0
        x = 0.25 + 0.25 * math.sin(y * 2.1) * min(1.0, i / 3.0) + 0.05 * (noise("run", i) - 0.5)
        path.append(V(x, y, -0.19))
    c.stroke(b, "flat_paint", path, 0.032, (0, 0, -1), "c3d0d0", key="run")


def bed(b):
    c.slab(b, "dam_concrete", (-W / 2.0, 0.0, 0.1), (W / 2.0, 3.0, 0.22), shade(c.CONCRETE_WET, 0.55), chamfer=0.02)


def whole_bricks():
    root = kit.node("CanalLooseBricksModel")
    b = c.Build("LooseBricks")
    bed(b)
    for _key, centre, size, colour in bricks():
        brick(b, centre, size, colour)
    stub(b)
    running_line(b)
    for k, x in enumerate((-0.25, 0.35, 0.72)):
        for n in range(4):
            a = (n - 1.5) * 0.45
            base = V(x + 0.04 * n, 0.0, -0.21)
            tip = base + V(math.sin(a) * 0.3, 0.2 + 0.16 * noise("weed", k, n), -0.1)
            rings = [[base + V(-0.035, 0, 0), base + V(0, 0, -0.018), base + V(0.035, 0, 0), base + V(0, 0, 0.05)],
                     [tip + V(-0.005, 0, 0), tip + V(0, 0, -0.004), tip + V(0.005, 0, 0), tip + V(0, 0, 0.004)]]
            c.loft(b, "flat_paint", rings, mix(c.WEED, "a89a50", noise("wc", k, n)))
    b.done(parent=root)
    boxes = c.Boxes()
    boxes.add("bricks", [V(-W / 2.0, 0.0, -0.2), V(W / 2.0, 3.0, 0.22)], "LooseBricks")
    boxes.add("drip_stub", [V(0.1, 2.6, -0.38), V(0.4, 2.94, -0.2)], "LooseBricks")
    c.ship(root, "canal_loose_bricks", "park_large", RECIPE,
           "Eleven loose courses with two bricks missing, a dripping pipe stub, a dark stain with a lime crust and "
           "weed at its foot", "floor, middle; face towards -z", boxes)


def broken_bricks():
    root = kit.node("CanalLooseBricksBrokenModel")
    b = c.Build("DripStub")
    stub(b)
    b.done(parent=root)
    seeds = [V(-1.5 + 1.0 * i + 0.3 * (noise("sx", i, j) - 0.5), 0.5 + 1.0 * j + 0.3 * (noise("sy", i, j) - 0.5), 0)
             for j in range(3) for i in range(4)]
    clumps = [[] for _ in seeds]
    for row in bricks():
        at = row[1]
        clumps[min(range(len(seeds)), key=lambda i: math.hypot(at.x - seeds[i].x, at.y - seeds[i].y))].append(row)
    for n, clump in enumerate(clumps):
        b = c.Build("BrickClump%02d" % (n + 1))
        for _key, centre, size, colour in clump:
            brick(b, centre, size, colour)
            # The mortar it comes away with, which holds a clump together.
            c.slab(b, "dam_concrete", (centre.x - size.x / 2.0 - 0.022, max(0.0, centre.y - BRICK / 2.0 - 0.022), 0.08),
                   (centre.x + size.x / 2.0 + 0.022, centre.y + BRICK / 2.0 + 0.022, 0.13), c.CONCRETE_DARK,
                   chamfer=0.0)
        mid = sum((row[1] for row in clump), V(0, 0, 0)) / len(clump)
        b.done(origin=mid, parent=root)
    c.ship(root, "canal_loose_bricks_broken", "chunk", RECIPE,
           "The pipe stub (it stays) and twelve clumps of brick in place; visual chunks, no collision",
           "model origin as the whole patch; each clump's node sits at its own middle")


HALF, INNER, THICK = 2.5, 2.36, 0.36
EYE = (0.22, -0.18)
# Where each crack leaves the plate, as distance along the inner square's edge from its (+x, +z) corner.
EXITS = [1.3, 5.2, 9.1, 12.6, 16.4]
SIDE = 2 * INNER


def rim(s):
    """A point on the inner square's edge, s metres round it from (+x, +z) towards -x."""
    s %= 4 * SIDE
    corners = [(INNER, INNER), (-INNER, INNER), (-INNER, -INNER), (INNER, -INNER)]
    i = int(s // SIDE)
    a, b = corners[i], corners[(i + 1) % 4]
    t = (s - i * SIDE) / SIDE
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def crack(n):
    """The jagged line from the star's eye to the edge."""
    end = rim(EXITS[n])
    dx, dz = end[0] - EYE[0], end[1] - EYE[1]
    length = math.hypot(dx, dz)
    px, pz = -dz / length, dx / length
    out = [EYE]
    for k in range(1, 5):
        t = k / 5.0
        side = (0.2 if k % 2 else -0.2) * (0.5 + noise("crack", n, k))
        out.append((EYE[0] + dx * t + px * side, EYE[1] + dz * t + pz * side))
    return out + [end]


def wedge(n):
    """The outline between crack n and the next."""
    a, b = crack(n), crack((n + 1) % len(EXITS))
    s0, s1 = EXITS[n], EXITS[(n + 1) % len(EXITS)]
    if s1 <= s0:
        s1 += 4 * SIDE
    corners = [rim(k * SIDE) for k in range(int(s0 // SIDE) + 1, int(s1 // SIDE) + 1) if s0 < k * SIDE < s1]
    return a + corners + list(reversed(b))[:-1]


def shrunk(points, gap):
    """The outline drawn in from its own cracks (not from the frame) by gap."""
    cx = sum(p[0] for p in points) / len(points)
    cz = sum(p[1] for p in points) / len(points)
    out = []
    for x, z in points:
        if max(abs(x), abs(z)) > INNER - 1e-6:
            out.append((x, z))
            continue
        d = math.hypot(cx - x, cz - z)
        out.append((x + (cx - x) * gap / d, z + (cz - z) * gap / d))
    return out


def concrete_wedge(b, n, gap):
    points = shrunk(wedge(n), gap)
    top = [V(x, 0.0, z) for x, z in points]
    bottom = [V(x, -THICK, z) for x, z in points]
    faces = b.poly_solid("dam_concrete", top, bottom, c.CONCRETE_WET)
    c.solid(b, faces)
    b.p.paint([faces[0]], "dam_concrete", shade(c.CONCRETE_WET, 0.85 + 0.25 * noise("wedge", n)))


def ring_paint(b, n):
    """The wedge's share of the red ring round the eye, and an arrow pointing down into it."""
    a, z_next = crack(n)[2], crack((n + 1) % len(EXITS))[2]
    a0 = math.atan2(a[1] - EYE[1], a[0] - EYE[0])
    a1 = math.atan2(z_next[1] - EYE[1], z_next[0] - EYE[0])
    while a1 <= a0:
        a1 += TAU
    span = a1 - a0
    pts = [V(EYE[0] + 1.35 * math.cos(a0 + span * (0.12 + 0.76 * i / 5)), 0.0,
             EYE[1] + 1.35 * math.sin(a0 + span * (0.12 + 0.76 * i / 5))) for i in range(6)]
    # "Hit here" is cream, on a black bed: cream alone drowns in the pale concrete.
    c.stroke(b, "dam_concrete", pts, 0.38, (0, 1, 0), c.PAINT_BLACK, lift=0.006, key=("bed", n), wear=0.3)
    c.stroke(b, "dam_concrete", pts, 0.2, (0, 1, 0), c.PAINT_WHITE, key=("ring", n), wear=0.4)
    mid = a0 + span / 2.0
    d = V(math.cos(mid), 0, math.sin(mid))
    side = V(-d.z, 0, d.x)
    eye = V(EYE[0], 0.0, EYE[1])
    tip = [eye + d * 2.0 + side * 0.28, eye + d * 1.65, eye + d * 2.0 - side * 0.28]
    c.stroke(b, "dam_concrete", tip, 0.3, (0, 1, 0), c.PAINT_BLACK, lift=0.006, key=("arrow bed", n), wear=0.3)
    c.stroke(b, "dam_concrete", tip, 0.14, (0, 1, 0), c.PAINT_WHITE, key=("arrow", n), wear=0.3)


def plate_frame(b, boxes=None):
    for k, (lo, hi) in enumerate((((-HALF, -THICK, INNER), (HALF, 0.01, HALF)),
                                  ((-HALF, -THICK, -HALF), (HALF, 0.01, -INNER)),
                                  ((INNER, -THICK, -INNER), (HALF, 0.01, INNER)),
                                  ((-HALF, -THICK, -INNER), (-INNER, 0.01, INNER)))):
        c.slab(b, "sluice_iron", lo, hi, c.IRON, chamfer=0.025, edge=c.IRON_EDGE)
    for k in range(7):
        t = -2.1 + 0.7 * k
        for x, z in ((t, HALF - 0.07), (t, -HALF + 0.07), (HALF - 0.07, t), (-HALF + 0.07, t)):
            b.bolt("sluice_iron", (x, 0.01, z), (0, 1, 0), 0.05, c.IRON_EDGE, h=0.018)


def whole_plate():
    root = kit.node("CrackedPlateModel")
    b = c.Build("CrackedPlate")
    plate_frame(b)
    for n in range(len(EXITS)):
        concrete_wedge(b, n, 0.045)
        ring_paint(b, n)
    # The dark under the crack.
    c.slab(b, "dam_concrete", (-INNER, -THICK, -INNER), (INNER, -0.01, INNER), "2a2724", chamfer=0.0)
    b.done(parent=root)
    boxes = c.Boxes()
    boxes.add("plate", [V(-HALF, -THICK, -HALF), V(HALF, 0.0, HALF)], "CrackedPlate")
    c.ship(root, "cracked_plate", "prop", RECIPE,
           "Five wedges of concrete in a bolted iron frame: a star crack, a worn red ring and arrows into its eye",
           "floor level, middle; the concrete stands 2.5 cm above it, so it can lie on the floor without "
           "flickering", boxes, lift=c.PROUD)


def broken_plate():
    root = kit.node("CrackedPlateBrokenModel")
    b = c.Build("PlateFrame")
    plate_frame(b)
    b.done(parent=root)
    for n in range(len(EXITS)):
        b = c.Build("PlateWedge%d" % (n + 1))
        concrete_wedge(b, n, 0.045)
        ring_paint(b, n)
        points = wedge(n)
        b.done(origin=(sum(p[0] for p in points) / len(points), -THICK / 2.0,
                       sum(p[1] for p in points) / len(points)), parent=root)
    c.ship(root, "cracked_plate_broken", "chunk", RECIPE,
           "The frame (it stays, with the hole inside it) and the five wedges in place; visual chunks, no collision",
           "model origin as the whole plate; each wedge's node sits at its own middle", lift=c.PROUD)


whole_bricks()
broken_bricks()
whole_plate()
broken_plate()
