"""The Pit's old timber barricade across a haul road, 4.0 x 2.6 x 1.4 m: a wall the ball smashes through.

pit_barricade         eight upright slabs of weathered mine timber with daylight between them, on two rails and
                      four raking struts. One slab is snapped and hangs, one is split from the top.
pit_barricade_broken  the same barricade in the pieces it flies apart into, in place, and the stumps that stay

Pivot on the floor at the middle; both faces read the same way, for the ball comes from either side.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_two/pit_barricade.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "world_one"))
import _canal_common as c  # noqa: E402
from _canal_common import V, kit, mix, noise, shade  # noqa: E402

# kit.finish writes beside the World 1 models.
kit.OUT = os.path.join(c.common.SKETCH, "assets", "models", "world_two")

COUNT = 8
PITCH = 0.528
WIDE = 0.3
THICK = 0.055
HIGH = 2.6
RAILS = [0.62, 1.86]
RAIL_Z = THICK + 0.07
STUMP = 0.34
SNAPPED = 5
SPLIT = 2
STUMPS = (1, 4, 6)
STRUTS = [(-2, 1), (-2, -1), (2, 1), (2, -1)]


def weathered(*key):
    base = mix(c.TIMBER, c.TIMBER_DARK, 0.25 + 0.75 * noise("tone", *key))
    return shade(base, 0.8 + 0.25 * noise("shade", *key))


def middle(i):
    return (i - (COUNT - 1) / 2.0) * PITCH


def top_of(i):
    return HIGH if i == 3 else HIGH - 0.08 - 0.34 * noise("top", i)


def stave(b, i, y0, y1, x0=-WIDE / 2, x1=WIDE / 2, torn0=False, torn1=False, place=None):
    """One upright slab from y0 to y1. A torn end is ragged and shows fresh wood."""
    colour = weathered("stave", i)
    lean = (noise("lean", i) - 0.5) * 0.05
    steps = [y0, y0 + (y1 - y0) * 0.45, y1]

    def ring(n, y):
        torn = torn0 if n == 0 else torn1 if n == len(steps) - 1 else False
        reach = 0.3 if torn else 0.05 if n == len(steps) - 1 else 0.0
        out = []
        for k, (x, z) in enumerate([(x0, -THICK), (0.45 * x0 + 0.55 * x1, -THICK), (x1, -THICK),
                                    (x1, THICK), (0.6 * x0 + 0.4 * x1, THICK), (x0, THICK)]):
            rag = (noise("rag", i, n, k) - 0.5) * reach
            q = V(middle(i) + x + lean * y + (noise("edge", i, n, k) - 0.5) * 0.02, y + rag, z)
            out.append(place(q) if place else q)
        return out

    def paint(seg, side):
        if seg < 0:
            return c.TIMBER_FRESH if torn0 else c.TIMBER_DARK
        if seg >= len(steps) - 1:
            return c.TIMBER_FRESH if torn1 else c.TIMBER_END
        worn = shade(colour, 0.92 + 0.16 * noise("grain", i, seg, side))
        return mix(worn, c.TIMBER_WET, 0.45) if seg == 0 and y0 < 0.1 else worn

    c.loft(b, "canal_timber", [ring(n, y) for n, y in enumerate(steps)], paint)


def bolts(b, i):
    for y in RAILS:
        if y < top_of(i) and not (i == SNAPPED and y > 1.0):
            b.bolt("sluice_iron", (middle(i), y, -THICK - 0.006), (0, 0, -1), 0.045, c.IRON_DARK, h=0.03)


def hanging(i):
    """The upper half of the snapped slab swings on its one bolt at the upper rail."""
    at, turn = V(middle(i), RAILS[1], 0.0), 0.85
    co, si = math.cos(turn), math.sin(turn)

    def place(q):
        d = q - at
        return V(at.x + d.x * co - d.y * si, at.y + d.x * si + d.y * co, q.z - 2.0 * THICK - 0.02)
    return place


def slab(b, i, low=0.0):
    if i == SNAPPED:
        stave(b, i, low, 0.8, torn1=True)
        stave(b, i, 1.36, top_of(i), torn0=True, place=hanging(i))
    elif i == SPLIT:
        stave(b, i, low, 1.05)
        for side in (-1, 1):
            def open_up(q, side=side):
                return V(q.x + side * 0.07 * max(0.0, q.y - 1.0) / 1.4, q.y, q.z)
            half = (-WIDE / 2, -0.01) if side < 0 else (0.01, WIDE / 2)
            stave(b, i, 1.0, top_of(i) - (0.32 if side > 0 else 0.0), *half, torn1=side > 0, place=open_up)
    else:
        stave(b, i, low, top_of(i), torn0=low > 0.0)
    bolts(b, i)


def rail(b, y, x0, x1, torn=False):
    def ring(x):
        sag = -0.05 * (1.0 - (x / 2.0) ** 2)
        return [V(x, y + sag - 0.085, THICK), V(x, y + sag + 0.085, THICK),
                V(x, y + sag + 0.085, RAIL_Z + 0.07), V(x, y + sag - 0.085, RAIL_Z + 0.07)]
    c.loft(b, "canal_timber", [ring(x0 + (x1 - x0) * k / 4.0) for k in range(5)],
           lambda seg, side: (c.TIMBER_FRESH if torn else c.TIMBER_END) if seg in (-1, 4) else weathered("rail", y, side))


def strut(b, x, side):
    """A raker from the ground to the upper rail, standing in a gap between two slabs."""
    foot, head = V(x, 0.0, side * 0.7), V(x, 1.78, side * 0.12)
    ring = lambda q: [q + V(-0.075, 0, -0.07), q + V(0.075, 0, -0.07), q + V(0.075, 0, 0.07), q + V(-0.075, 0, 0.07)]  # noqa: E731
    foot.z -= side * 0.07
    c.loft(b, "canal_timber", [ring(foot), ring(head)],
           lambda seg, k: c.TIMBER_END if seg != 0 else weathered("strut", x, side, k))


def whole():
    root = kit.node("PitBarricadeModel")
    b = c.Build("Barricade")
    for i in range(COUNT):
        slab(b, i)
    for y in RAILS:
        rail(b, y, -2.0, 2.0)
    for k, side in STRUTS:
        strut(b, k * PITCH, side)
    b.done(parent=root)
    kit.finish(root, "pit_barricade.glb", 2000, 2)


def broken():
    root = kit.node("PitBarricadeBrokenModel")
    for i in range(COUNT):
        b = c.Build("Slab%d" % (i + 1))
        slab(b, i, STUMP if i in STUMPS else 0.0)
        for y in RAILS:
            rail(b, y, middle(i) - PITCH / 2 + 0.03, middle(i) + PITCH / 2 - 0.03, True)
        b.done(origin=(middle(i), 1.2, 0.0), parent=root)
    for n, side in enumerate((-1, 1)):
        b = c.Build("Struts%d" % (n + 1))
        for k in (-2, 2):
            strut(b, k * PITCH, side)
        b.done(origin=(0.0, 0.8, side * 0.4), parent=root)
    b = c.Build("Stumps")
    for i in STUMPS:
        stave(b, i, 0.0, STUMP - 0.08 * noise("stump", i), torn1=True)
    b.done(parent=root)
    kit.finish(root, "pit_barricade_broken.glb", 3600, 20)


whole()
broken()
