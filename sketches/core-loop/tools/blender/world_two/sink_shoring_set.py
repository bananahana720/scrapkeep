"""World 2 Sinkhole piece #4: sink_shoring_set.glb + sink_shoring_set_collapsed.glb.

8 x 7 x 1 m square timber tunnel frame (two posts, heavy cap beam, knee braces, iron corner
plates, and lagging boards over the roof & upper flanks). Eight stand in a row down the drift.
Collapsed: a low heap of rock and dirt with the snapped cap beam, the posts and the boards sunk in it.

Origin: ground center (0, 0, 0).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/sink_shoring_set.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, g, gbeam  # noqa: E402
import common  # noqa: E402


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("SinkShoringSet")
    timber = Part("Timber")
    steel = Part("Steel")

    # Twin stout posts at x = ±3.6 m (height 6.1 m under heavy cap beam -> total exact 7.0 m!)
    for sx in (-1.0, 1.0):
        # Iron foot bearing shoe
        cbox(steel, "steel", (0.86, 0.24, 0.86), (sx * 3.60, 0.12, 0.0), w2.C_IRON_LT, ch=0.02)
        cbox(timber, "timber", (0.64, 5.95, 0.64), (sx * 3.60, 3.16, 0.0), w2.C_TIMBER_DK, ch=0.03)
        # Lighter corner knee brace tying post tightly up into cap beam
        gbeam(timber, "timber", (sx * 3.45, 4.45, 0.0), (sx * 1.95, 6.08, 0.0), 0.34, w2.C_TIMBER_LT)
        # Iron collar straps & upper gusset plate
        cbox(steel, "steel", (0.76, 0.26, 0.76), (sx * 3.60, 2.15, 0.0), w2.C_RUST, ch=0.015)
        cbox(steel, "steel", (0.82, 0.74, 0.78), (sx * 3.60, 6.22, 0.0), w2.C_IRON_LT, ch=0.02)
        # Side upper lagging boards protecting walls behind posts
        for ly in (4.2, 4.85, 5.5):
            cbox(timber, "timber", (0.14, 0.56, 0.96), (sx * 3.94, ly, 0.0), w2.C_TIMBER, ch=0.015)

    # Heavy horizontal cap beam spanning 8.0 m (y = 5.98..6.72)
    cbox(timber, "timber", (8.00, 0.74, 0.72), (0.0, 6.35, 0.0), w2.C_TIMBER_LT, ch=0.03)
    # Center iron splice clamp band on cap beam
    cbox(steel, "steel", (0.62, 0.86, 0.84), (0.0, 6.35, 0.0), w2.C_IRON_LT, ch=0.02)
    # Overhead lagging boards spanning across cap beam roof (y = 6.72..7.00 -> exact 7.0 m!)
    for i in range(5):
        lx = -3.1 + i * 1.55
        col = w2.C_TIMBER_END if i % 2 == 0 else w2.C_TIMBER
        cbox(timber, "timber", (1.42, 0.22, 0.98), (lx, 6.84, 0.0), col, ch=0.015)

    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=2.2)
    w2.export_w2_camp(root, "sink_shoring_set", max_tris=2200, max_draws=2)


# The heap the ball rolls over: a crest HEAP_CREST metres to each side, rounded over HEAP_ROUND, then one flat slope all
# round that runs on under the ground, because a drift's floor is not level. pit_props.gd builds the same shape as the
# solid (_low_heap); nothing drawn stands more than HEAP_PROUD out of it.
HEAP_CREST = 2.0
HEAP_LOW = 0.55
HEAP_ROUND = 1.0
HEAP_SLOPE = 0.17
HEAP_UNDER = -0.6
HEAP_PROUD = 0.07
HEAP_TURN = 5


def heap_y(d):
    if d < HEAP_ROUND:
        return HEAP_LOW - HEAP_SLOPE * d * d / (2 * HEAP_ROUND)
    return HEAP_LOW - HEAP_SLOPE * (d - HEAP_ROUND / 2)


def on_heap(x, z):
    return heap_y(math.hypot(max(abs(x) - HEAP_CREST, 0.0), z))


def heap(part):
    """The drawn heap: broken rock and dirt, its outlines one behind the other from the crest outward."""
    deep = HEAP_ROUND / 2 + (HEAP_LOW - HEAP_UNDER) / HEAP_SLOPE
    rings = []
    for d in (0.0, HEAP_ROUND / 3, HEAP_ROUND * 2 / 3, HEAP_ROUND, 1.9, 2.8, 3.7, 4.8, deep):
        ring = []
        for q in range(2):
            for k in range(2 * HEAP_TURN + 1):
                a = math.pi * (q + k / (2 * HEAP_TURN)) - math.pi / 2
                ring.append((HEAP_CREST * (1 - 2 * q) + math.cos(a) * d, heap_y(d), math.sin(a) * d))
            x0 = HEAP_CREST * (1 - 2 * q)
            ring += [(x0 * (1 - 2 * k / 5), heap_y(d), ring[-1][2]) for k in range(1, 5)]
        rings.append([part.bm.verts.new(Vector(g(*p))) for p in ring])
    count = len(rings[0])
    for r in range(1, len(rings) - 1):
        for k in range(count):
            j = (k + 1) % count
            face = part.bm.faces.new((rings[r][k], rings[r][j], rings[r + 1][j], rings[r + 1][k]))
            shade = w2.hn(k * 7, r * 13, 51)
            part.paint([face], "rock", w2.mix3(w2.C_ROCK_DK, w2.C_ROCK if shade > 0.6 else w2.C_TIMBER_DK, 0.15 + 0.4 * shade))
    # The crest is a line, so the first outline has points that fall together.
    crest = {}
    for v in rings[0]:
        key = tuple(round(c, 4) for c in v.co)
        crest.setdefault(key, v)
    for k in range(count):
        j = (k + 1) % count
        a, b = (crest[tuple(round(c, 4) for c in rings[0][i].co)] for i in (k, j))
        corners = [a, b, rings[1][j], rings[1][k]] if a is not b else [a, rings[1][j], rings[1][k]]
        part.paint([part.bm.faces.new(corners)], "rock", w2.C_ROCK_DK)
    for v in rings[0]:
        if not v.link_faces:
            part.bm.verts.remove(v)


def build_collapsed():
    w2.setup_w2_slots()
    root = common.empty("SinkShoringSetCollapsed")
    timber = Part("Timber")
    rubble = Part("Rubble")
    heap(rubble)

    def lying(part, slot, a, b, thick, colour):
        """A timber that lies in the heap: both ends HEAP_PROUD out of it, the rest sunk in."""
        ends = [(x, on_heap(x, z) + HEAP_PROUD - thick / 2, z) for x, z in (a, b)]
        gbeam(part, slot, ends[0], ends[1], thick, colour)

    # The snapped cap beam, the two posts across it, and the lagging boards.
    lying(timber, "timber", (-4.7, -0.7), (-0.5, 0.35), 0.66, w2.C_TIMBER_LT)
    lying(timber, "timber", (4.6, 0.9), (0.3, -0.45), 0.66, w2.C_TIMBER)
    lying(timber, "timber", (-3.6, 1.5), (-0.6, 1.9), 0.60, w2.C_TIMBER_DK)
    lying(timber, "timber", (3.9, -1.7), (1.0, -2.1), 0.60, w2.C_TIMBER_DK)
    for i, (a, b) in enumerate((((-3.4, -1.9), (-2.0, -2.3)), ((-1.3, -1.2), (0.0, -1.7)), ((0.6, 1.0), (2.1, 1.3)),
            ((2.2, 2.2), (3.6, 1.8)), ((-0.4, 2.7), (1.0, 2.5)))):
        for side in (-0.13, 0.13):
            lying(timber, "timber", (a[0], a[1] + side), (b[0], b[1] + side), 0.25, w2.C_TIMBER_END if i % 2 == 0 else w2.C_TIMBER)
    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(rubble, (0.0, 0.0, 0.0), parent=root)
    w2.export_w2_camp(root, "sink_shoring_set_collapsed", max_tris=1500, max_draws=3)


if __name__ == "__main__":
    build_whole()
    build_collapsed()
