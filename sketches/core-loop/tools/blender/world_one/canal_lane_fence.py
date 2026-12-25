"""The low fence across the lane beside the Dam's slot.

canal_lane_fence        20 x 2.6: twenty upright planks on two rails, the intake boards' red and white slashes
canal_lane_fence_broken ten pieces, two planks and their rails each, in place

It stands lower than the intake boards, so the lane behind it shows over the top.
Pivot on the floor at the middle; the painted face is -z, upstream.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_lane_fence.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import V, kit, mix, noise, shade  # noqa: E402

RECIPE = "canal_lane_fence.py"
COUNT = 20
PITCH = 1.0
HALF = COUNT * PITCH / 2.0
THICK = 0.09
RAILS = [0.6, 1.8]


def top_of(i):
    return 2.3 + 0.3 * noise("lane top", i)


def plank(b, i):
    x0, x1 = -HALF + i * PITCH + 0.03, -HALF + (i + 1) * PITCH - 0.03
    lean = (noise("lane lean", i) - 0.5) * 0.08
    base = mix(c.TIMBER, c.TIMBER_DRY if noise("lane dry", i) > 0.5 else c.TIMBER_DARK, noise("lane mix", i))
    tone = 0.85 + 0.3 * noise("lane tone", i)
    levels = [0.0, 0.32, 1.2, top_of(i)]

    def ring(y, cut):
        jag = [(noise("lane cut", i, k) - 0.5) * 0.14 if cut else 0.0 for k in range(2)]
        at = lean * y
        return [V(x0 + at, y + jag[0], -THICK), V(x1 + at, y + jag[1], -THICK),
                V(x1 + at, y + jag[1], THICK), V(x0 + at, y + jag[0], THICK)]

    def paint(seg, side):
        if seg < 0 or seg >= len(levels) - 1:
            return shade(c.TIMBER_END, 0.9)
        colour = shade(base, tone * (0.9 + 0.2 * noise("lane grain", i, seg, side)))
        return mix(colour, c.TIMBER_WET, 0.5) if seg == 0 else colour

    c.loft(b, "canal_timber", [ring(y, n == len(levels) - 1) for n, y in enumerate(levels)], paint)
    c.stroke(b, "sluice_iron", [(x0 + 0.12, 0.95, -THICK), (x1 - 0.08, 1.5, -THICK)], 0.26, (0, 0, -1),
             mix(c.PAINT_WHITE if i % 2 else c.PAINT_BLUE, "b59a78", 0.12), lift=0.016, key=("lane sign", i), wear=0.5)
    for y in RAILS:
        b.bolt("sluice_iron", ((x0 + x1) / 2.0, y, -THICK - 0.008), (0, 0, -1), 0.065, c.IRON_EDGE, h=0.035)


def rails(b, x0, x1, torn):
    for y in RAILS:
        def ring(x, y=y):
            return [V(x, y - 0.13, THICK - 0.01), V(x, y + 0.13, THICK - 0.01),
                    V(x, y + 0.13, THICK + 0.16), V(x, y - 0.13, THICK + 0.16)]
        c.loft(b, "canal_timber", [ring(x0), ring(x1)],
               lambda seg, _side: (c.TIMBER_FRESH if torn else c.TIMBER_END) if seg != 0 else mix(c.TIMBER, c.TIMBER_DARK, 0.5))


def whole():
    root = kit.node("CanalLaneFenceModel")
    b = c.Build("LaneFence")
    boxes = c.Boxes()
    with boxes.around(b, "fence"):
        for i in range(COUNT):
            plank(b, i)
        rails(b, -HALF + 0.05, HALF - 0.05, False)
    b.done(parent=root)
    c.ship(root, "canal_lane_fence", "prop", RECIPE,
           "Twenty upright planks on two rails with red and white slashes", "floor, middle; painted face towards -z (upstream)", boxes)


def broken():
    root = kit.node("CanalLaneFenceBrokenModel")
    for n in range(0, COUNT, 2):
        b = c.Build("LaneFencePiece%d" % (n // 2 + 1))
        plank(b, n)
        plank(b, n + 1)
        x0 = -HALF + n * PITCH
        rails(b, x0 + 0.06, x0 + 2.0 * PITCH - 0.06, True)
        b.done(origin=(x0 + PITCH, 1.2, 0.0), parent=root)
    c.ship(root, "canal_lane_fence_broken", "chunk", RECIPE,
           "The fence in ten pieces, in place, to be thrown; visual chunks, no collision",
           "model origin as the whole fence; each piece's node sits at its own middle")


whole()
broken()
