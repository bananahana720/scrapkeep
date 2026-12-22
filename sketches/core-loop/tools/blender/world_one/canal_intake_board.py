"""One of the old hoarding boards across the head of the Dam's canal.

canal_intake_board        5 x 4: five upright planks on three rails, a warning worn mostly off
canal_intake_board_broken six pieces: four whole planks with their lengths of rail, and the middle
                          one snapped in two

Pivot on the floor at the middle; the painted face is -z, upstream.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_intake_board.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import V, g, kit, mix, noise, shade  # noqa: E402

RECIPE = "canal_intake_board.py"
# Plank edges across the board; the gaps between them let the light through.
EDGES = [-2.5, -1.53, -0.52, 0.47, 1.49, 2.5]
TOPS = [3.82, 4.0, 3.9, 3.98, 3.74]
RAILS = [0.55, 2.05, 3.3]
THICK = 0.09
SNAP = 2.25
# The warning: a triangle with a bar and dot, over a band of slashes. Each is (colour, width, points).
SIGN = [
    (c.PAINT_RED, 0.22, [(-1.35, 1.45), (0.0, 3.55), (1.35, 1.45), (-1.35, 1.45)]),
    (c.PAINT_BLACK, 0.24, [(0.0, 2.9), (0.0, 2.15)]),
    (c.PAINT_BLACK, 0.26, [(0.0, 1.82), (0.0, 1.72)]),
] + [(c.PAINT_WHITE if i % 2 else c.PAINT_RED, 0.24, [(-2.42 + 0.56 * i, 0.82), (-2.0 + 0.56 * i, 1.24)])
     for i in range(9)]


def clip(a, b, x0, x1):
    """The part of the segment a-b between x0 and x1, or None."""
    dx = b[0] - a[0]
    if abs(dx) < 1e-6:
        return (a, b) if x0 <= a[0] <= x1 else None
    t0, t1 = sorted(((x0 - a[0]) / dx, (x1 - a[0]) / dx))
    t0, t1 = max(0.0, t0), min(1.0, t1)
    if t1 - t0 < 1e-3:
        return None
    return tuple(tuple(a[k] + (b[k] - a[k]) * t for k in range(2)) for t in (t0, t1))


def plank(b, i, y0, y1, broken=None):
    """Plank i from y0 to y1; broken is "top" or "bottom" for a snapped end."""
    x0, x1 = EDGES[i] + 0.025, EDGES[i + 1] - 0.025
    w = x1 - x0
    tone = 0.85 + 0.3 * noise("plank", i)
    base = mix(c.TIMBER, c.TIMBER_DRY if noise("dry", i) > 0.5 else c.TIMBER_DARK, noise("mix", i))
    xs = [x0, x0 + w * 0.3, x0 + w * 0.68, x1]
    levels = [y for y in (y0, 0.32, 0.9, 1.6, SNAP, 2.7, 3.45, y1) if y0 <= y <= y1]

    def ring(y, at_end):
        front, back = [], []
        for k, x in enumerate(xs):
            jag = 0.0
            if at_end == "cut":
                jag = (noise("top", i, k) - 0.5) * 0.14
            elif at_end == "snap":
                jag = (noise("snapped", i, k) - 0.5) * 0.7 + (0.22 if k == 2 else 0.0)
            warp = 0.022 * (noise("warp", i, round(y, 2)) - 0.5)
            front.append(V(x, y + jag, -THICK + warp))
            back.append(V(x, y + jag, THICK + warp))
        return front + list(reversed(back))

    rings = []
    for n, y in enumerate(levels):
        end = None
        if n == 0:
            end = "snap" if broken == "bottom" else None
        if n == len(levels) - 1:
            end = "snap" if broken == "top" else "cut"
        rings.append(ring(y, end))

    def paint(seg, side):
        if seg < 0 or seg >= len(rings) - 1:
            snapped = (broken == "bottom" and seg < 0) or (broken == "top" and seg >= 0)
            return shade(c.TIMBER_FRESH if snapped else c.TIMBER_END, 0.9)
        y = (levels[seg] + levels[seg + 1]) / 2.0
        colour = shade(base, tone * (0.9 + 0.2 * noise("grain", i, seg, side)))
        if y < 0.9:
            colour = mix(colour, c.TIMBER_WET, 0.55 if y < 0.32 else 0.35)
        return colour

    c.loft(b, "canal_timber", rings, paint)
    for colour, width, points in SIGN:
        for p, q in zip(points, points[1:]):
            inside = clip(p, q, x0 + 0.02, x1 - 0.02)
            if inside and y0 + 0.1 < min(inside[0][1], inside[1][1]) and max(inside[0][1], inside[1][1]) < y1 - 0.15:
                c.stroke(b, "sluice_iron", [(x, y, -THICK) for x, y in inside], width, (0, 0, -1),
                         mix(colour, "b59a78", 0.12), lift=0.016, key=("sign", i, p, q), wear=0.55)
    for r, y in enumerate(RAILS):
        if not y0 + 0.15 < y < y1 - 0.15:
            continue
        for k, x in enumerate((x0 + 0.17, x1 - 0.17)):
            run = None
            if noise("nail", i, r, k) > 0.4:
                end = y - 0.18 - 0.3 * noise("run", i, r, k)
                run = [((x, y - 0.03, -THICK - 0.014), 0.035), ((x, end, -THICK - 0.014), 0.0)]
            b.bolt("sluice_iron", (x + 0.04 * (noise("n", i, r, k) - 0.5), y, -THICK - 0.008), (0, 0, -1), 0.065,
                   c.IRON_EDGE, h=0.035, drip=run, drip_color=c.RUST)


def rail(b, y, x0, x1, ends=(False, False), key=0):
    """A rail nailed behind the planks, its snapped ends slanted."""
    slant = [(noise("rail", key, y, e) - 0.5) * 0.4 if broken else 0.0 for e, broken in enumerate(ends)]

    def ring(x, lean):
        return [V(x - lean, y - 0.14, THICK - 0.01), V(x + lean, y + 0.14, THICK - 0.01),
                V(x + lean, y + 0.14, THICK + 0.17), V(x - lean, y - 0.14, THICK + 0.17)]

    def paint(seg, _side):
        if seg < 0:
            return c.TIMBER_FRESH if ends[0] else c.TIMBER_END
        if seg >= 1:
            return c.TIMBER_FRESH if ends[1] else c.TIMBER_END
        return mix(c.TIMBER, c.TIMBER_DARK, 0.5)

    c.loft(b, "canal_timber", [ring(x0, slant[0]), ring(x1, slant[1])], paint)


def whole():
    root = kit.node("CanalIntakeBoardModel")
    b = c.Build("IntakeBoard")
    boxes = c.Boxes()
    with boxes.around(b, "planks"):
        for i in range(5):
            plank(b, i, 0.0, TOPS[i])
    with boxes.around(b, "rails"):
        for y in RAILS:
            rail(b, y, -2.46, 2.46)
    b.done(parent=root)
    c.ship(root, "canal_intake_board", "prop", RECIPE,
           "Five upright planks on three rails; a red triangle warning and a band of slashes, worn; nail heads "
           "with rust under them", "floor, middle; painted face towards -z (upstream)", boxes)


def broken():
    root = kit.node("CanalIntakeBoardBrokenModel")
    pieces = [(i, 0.0, TOPS[i], None, "IntakePlank%d" % (i + 1)) for i in (0, 1, 3, 4)]
    pieces += [(2, 0.0, SNAP, "top", "IntakePlank3Lower"), (2, SNAP, TOPS[2], "bottom", "IntakePlank3Upper")]
    for i, y0, y1, snap, name in pieces:
        b = c.Build(name)
        plank(b, i, y0, y1, broken=snap)
        for r, y in enumerate(RAILS):
            if y0 + 0.15 < y < y1 - 0.15:
                # Each plank takes its own length of rail with it, torn at the joints.
                ends = (i > 0, i < 4)
                rail(b, y, EDGES[i] + (0.06 if i else 0.04), EDGES[i + 1] - (0.06 if i < 4 else 0.04), ends, key=i)
        b.done(origin=((EDGES[i] + EDGES[i + 1]) / 2.0, (y0 + y1) / 2.0, 0.0), parent=root)
    c.ship(root, "canal_intake_board_broken", "chunk", RECIPE,
           "The board in six pieces, in place, to be thrown; visual chunks, no collision",
           "model origin as the whole board; each piece's node sits at its own middle")


whole()
broken()
