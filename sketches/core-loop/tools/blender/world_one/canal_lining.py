"""The poured lining of the canal's banks: 46 m of slabs, 8 high.

canal_lining    one slab sunk and cracked
canal_lining_b  the same pour with other joints and none sunk, to stand next to it

The old water line runs at one height along both (TIDE, shared with the stoplogs), grass grows in
the joints and iron weep pipes have stained what is under them. Pivot on the floor at the middle of
the face; the face is -z and the concrete goes back 0.6 m. Butt them end to end.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_lining.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import V, g, kit, mix, noise, shade  # noqa: E402

RECIPE = "canal_lining.py"
LENGTH = 46.0
HIGH = 8.0
DEPTH = 0.6
JOINT = 0.11
MID = 5.3


def concrete(y, key):
    """The colour of the face at a height: silted and dark below the line, a pale crust on it."""
    tone = 0.93 + 0.14 * noise(key, "tone")
    if y < c.TIDE - 0.12:
        base = mix(c.CONCRETE_WET, c.CONCRETE, 0.12 * noise(key, "blot", round(y)))
        if y < 0.9:
            base = mix(base, c.CONCRETE_SILT, 0.45)
    elif y < c.TIDE + 0.18:
        base = mix(c.CONCRETE_SILT, c.CONCRETE_EDGE, 0.25)
    else:
        base = c.CONCRETE
    return shade(base, tone)


def slab(b, x0, x1, y0, y1, key, sink=0.0, tilt=0.0):
    """One pour, chamfered, its face banded so the water line stays level even where the slab has not."""
    ch = 0.09

    def place(x, y, z):
        # A sunk slab drops at one side and falls back into the bank.
        u = (x - x0) / (x1 - x0)
        return V(x, y - sink * (0.45 + 0.55 * u), z + sink * 0.8 * (1.0 - (y - y0) / (y1 - y0)) + tilt * u)

    levels = [y0, y0 + ch]
    for y in (0.9, 2.1, 3.1, c.TIDE - 0.12, c.TIDE + 0.18, 6.7):
        if y0 + ch + 0.05 < y < y1 - ch - 0.05:
            levels.append(y)
    levels += [y1 - ch, y1]
    columns = [x0 + ch, x0 + (x1 - x0) * 0.33, x0 + (x1 - x0) * 0.66, x1 - ch]

    def ring(y, inset):
        front = [V(x0 + inset, y, ch - inset)] + [V(x, y, 0.0 + inset) for x in columns] + [V(x1 - inset, y, ch - inset)]
        return [place(p.x, p.y, p.z) for p in front + [V(x1 - inset, y, DEPTH), V(x0 + inset, y, DEPTH)]]

    rings = [ring(y, ch * 0.8 if i in (0, len(levels) - 1) else 0.0) for i, y in enumerate(levels)]

    def paint(seg, side):
        if seg < 0 or seg >= len(levels) - 1:
            return c.CONCRETE_EDGE
        y = (levels[seg] + levels[seg + 1]) / 2.0 - sink * 0.7
        if side in (0, 4) or seg in (0, len(levels) - 2):
            return mix(concrete(y, (key, seg)), c.CONCRETE_EDGE, 0.45)
        return concrete(y, (key, seg, side))

    c.loft(b, "dam_concrete", rings, paint)


def grass(b, at, key, size=1.0):
    """A tuft growing out of a joint: five tapering blades."""
    for k in range(5):
        a = (k - 2) * 0.42 + (noise(key, k, "a") - 0.5) * 0.3
        length = size * (0.35 + 0.35 * noise(key, k, "l"))
        base = V(at) + V((k - 2) * 0.045, 0.0, 0.03)
        mid = base + V(math.sin(a) * length * 0.45, math.cos(a) * length * 0.55, -0.1 * size)
        tip = base + V(math.sin(a) * length, math.cos(a) * length * 0.75, -0.2 * size)
        rings = []
        for p, w in ((base, 0.04), (mid, 0.028), (tip, 0.005)):
            rings.append([p + V(-w, 0, 0), p + V(0, 0, -w * 0.45), p + V(w, 0, 0), p + V(0, 0, w * 0.45)])
        c.loft(b, "flat_paint", rings, shade(mix("70763a", "b09a52", noise(key, k, "c")), 1.0))


def weep(b, x, y, key):
    """An iron drain mouth and the stain under it."""
    b.tube("sluice_iron", [(x, y, 0.12), (x, y - 0.02, -0.16)], 0.17, 10, c.IRON, caps=False, smooth=False)
    b.tube("sluice_iron", [(x, y - 0.02, -0.16), (x, y - 0.025, -0.2)], 0.21, 10, c.IRON_EDGE, smooth=False)
    b.tube("sluice_iron", [(x, y - 0.025, -0.202), (x, y - 0.03, -0.214)], 0.13, 10, "2c2723", smooth=False)
    y0 = y - 0.17
    for i in range(4):
        h = 0.45 + 0.3 * noise(key, i)
        w0, w1 = 0.15 - 0.03 * i, 0.12 - 0.03 * i
        ring = lambda yy, w: [V(x - w, yy, 0.01), V(x, yy, -0.012 - 0.001 * i), V(x + w, yy, 0.01), V(x, yy, 0.03)]
        c.loft(b, "dam_concrete", [ring(y0, max(0.02, w0)), ring(y0 - h, max(0.015, w1))],
               mix(c.CONCRETE_WET, c.RUST, 0.5 - 0.09 * i))
        y0 -= h


def lining(asset, widths, sunk, key, note):
    root = kit.node("CanalLiningModel")
    b = c.Build("CanalLining")
    assert abs(sum(widths) - LENGTH) < 1e-6
    # The dark bed the joints show.
    c.slab(b, "dam_concrete", (-LENGTH / 2 + 0.02, 0.0, 0.2), (LENGTH / 2 - 0.02, HIGH - 0.15, DEPTH - 0.04),
           shade(c.CONCRETE_WET, 0.7), chamfer=0.03)
    x = -LENGTH / 2.0
    xs = []
    for n, width in enumerate(widths):
        x0, x1 = x + JOINT / 2.0, x + width - JOINT / 2.0
        xs.append((x, x + width))
        sink = 0.34 if n == sunk else 0.0
        slab(b, x0, x1, 0.0, MID - JOINT / 2.0, (key, n, "low"), sink=sink)
        slab(b, x0, x1, MID + JOINT / 2.0, HIGH, (key, n, "high"), sink=sink * 0.35)
        x += width
    # Grass along the joints, thicker low down; some along the coping.
    for n, (x0, x1) in enumerate(xs):
        if n:
            for k in range(3):
                y = 0.4 + 6.6 * noise(key, "tuft", n, k) ** 1.6
                grass(b, (x0, y, 0.0), (key, n, k), 1.0 if y < MID else 0.8)
        if n == sunk:
            continue  # its faces have moved; no tuft can sit on them
        for k in range(2):
            grass(b, (x0 + (x1 - x0) * noise(key, "seam", n, k), MID - 0.04, 0.0), (key, "s", n, k), 0.8)
        if noise(key, "cope", n) > 0.4:
            grass(b, (x0 + (x1 - x0) * noise(key, "copex", n), HIGH - 0.02, 0.16), (key, "c", n), 1.3)
        grass(b, (x0 + (x1 - x0) * noise(key, "foot", n), 0.0, 0.03), (key, "f", n), 1.2)
    # Weep pipes under the line, on every other slab.
    for n, (x0, x1) in enumerate(xs):
        if n % 3 == 1:
            weep(b, x0 + (x1 - x0) * (0.3 + 0.4 * noise(key, "weep", n)), 2.9 + 0.4 * noise(key, "wy", n), (key, n))
    # The sunk slab's crack, and a patch of newer concrete elsewhere.
    for n, (x0, x1) in enumerate(xs):
        if n == sunk:
            pts = [(x0 + 1.0 + 0.55 * i + 0.3 * noise(key, "crack", i), MID - 0.2 - 0.66 * i, -0.0) for i in range(7)]
            pts = [(px, py, 0.34 * 0.8 * (1.0 - py / MID) - 0.004) for px, py, _ in pts]
            c.stroke(b, "dam_concrete", pts, 0.07, (0, 0, -1), "4a443b", lift=0.02, key="crack")
    b.done(parent=root)
    boxes = c.Boxes()
    boxes.add("lining", [V(-LENGTH / 2, 0.0, 0.0), V(LENGTH / 2, HIGH, DEPTH)], "CanalLining")
    c.ship(root, asset, "park_large", RECIPE, note, "floor, middle of the face; face towards -z, 0.6 m deep", boxes)


lining("canal_lining", [5.6, 6.2, 5.4, 6.0, 5.8, 6.1, 5.3, 5.6], 5, "a",
       "46 x 8 m of poured slabs with joints, one level water line, grass, weep stains and one sunk cracked slab")
lining("canal_lining_b", [6.1, 5.2, 6.3, 5.5, 6.0, 5.4, 6.2, 5.3], -1, "b",
       "The same lining with other joints and no sunk slab, to alternate with canal_lining")
