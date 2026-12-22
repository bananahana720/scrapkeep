"""The roller shutter over a gallery mouth, with the hand wheel that raises it.

gallery_shutter        4 x 5: ShutterFrame (guides, head box), ShutterCurtain (slats and bottom bar,
                       origin at its top so it can roll up), ShutterWheel (origin at its hub)
gallery_shutter_torn   the frame and wheel, the slats still hanging, a bent flap and five loose slats

Pivot on the floor at the middle, the model 2.5 cm above it; face -z, and the ball goes through towards +z.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_gallery_shutter.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import TAU, V, g, kit, mix, noise, shade  # noqa: E402

RECIPE = "canal_gallery_shutter.py"
TEAL_EDGE = (1.0, 1.0, 0.98)
HALF = 1.68
SLATS = 14
FOOT, HEAD = 0.34, 4.42
RISE = (HEAD - FOOT) / SLATS
HUB = V(-1.56, 1.45, -0.42)


def slat(b, i, x0, x1, bend=None, ragged=None, n=7):
    """One slat: a shallow ridge in section, lit along its crown. bend(x) moves it in z and y; ragged
    names the end that is torn."""
    y = FOOT + RISE * i
    profile = [(0.0, 0.02), (0.035, -0.035), (RISE * 0.5, -0.07), (RISE - 0.035, -0.035), (RISE - 0.004, 0.02),
               (RISE * 0.5, 0.045)]
    rings = []
    for s in range(n + 1):
        x = x0 + (x1 - x0) * s / n
        dz, dy = bend(x) if bend else (0.0, 0.0)
        ring = []
        for k, (h, z) in enumerate(profile):
            jag = 0.0
            if ragged is not None and s == (n if ragged > 0 else 0):
                jag = (noise("rag", i, k) - 0.5) * min(0.4, 0.8 * (x1 - x0) / n)
            ring.append(V(x + jag, y + h + dy, z + dz))
        rings.append(ring)

    def paint(seg, side):
        if seg < 0 or seg >= n:
            return c.IRON_EDGE
        if side == 1:
            return TEAL_EDGE
        if side == 3 or side == 4:
            return kit.TEAL_DARK
        return shade(kit.TEAL, 0.92 + 0.16 * noise("slat", i, seg // 3))

    c.loft(b, "teal_paint", rings, paint)


def bottom_bar(b):
    c.slab(b, "sluice_iron", (-HALF, FOOT - 0.2, -0.11), (HALF, FOOT + 0.02, 0.07), c.IRON, chamfer=0.03,
           edge=c.IRON_EDGE)
    for k in range(8):
        x = -1.55 + 0.4 * k
        c.stroke(b, "sluice_iron", [(x, FOOT - 0.17, -0.11), (x + 0.18, FOOT - 0.01, -0.11)], 0.11, (0, 0, -1),
                 "d8a93a", key=("bar", k), wear=0.2)
    for x in (-0.55, 0.55):
        b.tube("sluice_iron", [(x - 0.14, FOOT - 0.09, -0.11), (x - 0.1, FOOT - 0.09, -0.22),
                               (x + 0.1, FOOT - 0.09, -0.22), (x + 0.14, FOOT - 0.09, -0.11)], 0.028, 6,
               c.IRON_EDGE)


def frame(b, boxes):
    for side in (-1, 1):
        label = "neg_x" if side < 0 else "pos_x"
        x0, x1 = sorted((side * 1.66, side * 2.0))
        with boxes.around(b, "guide_" + label):
            c.slab(b, "sluice_iron", (x0, 0.0, -0.2), (x1, 4.45, -0.08), c.IRON, chamfer=0.025, edge=c.IRON_EDGE)
            c.slab(b, "sluice_iron", (x0, 0.0, 0.08), (x1, 4.45, 0.2), c.IRON_DARK, chamfer=0.025, edge=c.IRON_EDGE)
            web = sorted((side * 1.9, side * 2.0))
            c.slab(b, "sluice_iron", (web[0], 0.0, -0.09), (web[1], 4.45, 0.09), c.IRON_DARK, chamfer=0.015)
        for k in range(8):
            y = 0.3 + 0.55 * k
            b.bolt("sluice_iron", (side * 1.83, y, -0.2), (0, 0, -1), 0.05, c.IRON_EDGE, h=0.03,
                   drip=[((side * 1.83, y - 0.04, -0.204), 0.025), ((side * 1.83, y - 0.24, -0.204), 0.0)]
                   if noise("guide", side, k) > 0.6 else None, drip_color=c.RUST)
    # The head box the curtain rolls into, its end cheeks and the straps round it.
    with boxes.around(b, "head_box"):
        c.slab(b, "teal_paint", (-1.9, 4.4, -0.34), (1.9, 5.0, 0.34), kit.TEAL_DARK, chamfer=0.14, edge=TEAL_EDGE)
        for side in (-1, 1):
            x0, x1 = sorted((side * 1.88, side * 2.0))
            c.slab(b, "sluice_iron", (x0, 4.34, -0.38), (x1, 5.0, 0.38), c.IRON, chamfer=0.03, edge=c.IRON_EDGE)
    for x in (-1.2, 0.0, 1.2):
        c.slab(b, "sluice_iron", (x - 0.06, 4.38, -0.37), (x + 0.06, 5.0, 0.37), c.IRON, chamfer=0.02,
               edge=c.IRON_EDGE)
        for y in (4.56, 4.84):
            b.bolt("sluice_iron", (x, y, -0.37), (0, 0, -1), 0.04, c.IRON_EDGE)
    # The shaft that carries the wheel's turning up to the drum.
    b.cyl("sluice_iron", (HUB.x, HUB.y, -0.3), (HUB.x, 4.5, -0.3), 0.045, 8, c.IRON_DARK)
    for y in (2.4, 3.5):
        c.slab(b, "sluice_iron", (HUB.x - 0.09, y - 0.06, -0.36), (HUB.x + 0.09, y + 0.06, -0.19), c.IRON,
               chamfer=0.015, edge=c.IRON_EDGE)
        b.cyl("sluice_iron", (HUB.x, y, -0.2), (-1.83, y, -0.2), 0.035, 6, c.IRON_DARK)
    c.slab(b, "sluice_iron", (HUB.x - 0.16, HUB.y - 0.2, -0.36), (HUB.x + 0.16, HUB.y + 0.2, -0.19), c.IRON,
           chamfer=0.04, edge=c.IRON_EDGE)
    b.cyl("sluice_iron", (HUB.x, HUB.y, -0.2), (-1.83, HUB.y, -0.2), 0.07, 8, c.IRON_DARK)


def wheel(root, boxes):
    b = c.Build("ShutterWheel")
    boxes.add("wheel", [HUB + V(-0.47, -0.47, -0.18), HUB + V(0.47, 0.47, 0.06)], "ShutterWheel")
    rim = [HUB + V(0.42 * math.cos(TAU * k / 16), 0.42 * math.sin(TAU * k / 16), 0) for k in range(17)]
    b.tube("sluice_iron", rim, 0.048, 7, c.PAINT_RED, caps=False)
    for k in range(4):
        a = TAU * k / 4 + 0.5
        b.beam("sluice_iron", HUB, HUB + V(0.4 * math.cos(a), 0.4 * math.sin(a), 0), 0.055, color=c.PAINT_RED)
    b.cyl("sluice_iron", HUB + V(0, 0, 0.06), HUB + V(0, 0, -0.08), 0.1, 10, c.IRON_EDGE, smooth=False)
    b.cyl("sluice_iron", HUB + V(0.3, 0.3, 0), HUB + V(0.3, 0.3, -0.18), 0.035, 6, c.PAINT_WHITE, smooth=False)
    b.done(origin=HUB, parent=root)


def whole():
    root = kit.node("GalleryShutterModel")
    boxes = c.Boxes()
    b = c.Build("ShutterFrame")
    frame(b, boxes)
    b.done(parent=root)
    b = c.Build("ShutterCurtain")
    with boxes.around(b, "curtain", "ShutterCurtain"):
        for i in range(SLATS):
            slat(b, i, -HALF, HALF)
        bottom_bar(b)
    b.done(origin=(0.0, HEAD, 0.0), parent=root)
    wheel(root, boxes)
    c.ship(root, "gallery_shutter", "gate", RECIPE,
           "Roller shutter in two iron guides under a riveted head box; red hand wheel and shaft on the -x side; "
           "hazard paint on the bottom bar", "floor level, middle; face towards -z (the approach). The model stands 2.5 cm above it, so place the pivot on the floor", boxes, lift=c.PROUD)


def torn():
    root = kit.node("GalleryShutterTornModel")
    boxes = c.Boxes()
    b = c.Build("ShutterFrame")
    frame(b, boxes)
    b.done(parent=root)
    b = c.Build("ShutterRemnant")
    for i in range(10, SLATS):
        slat(b, i, -HALF, HALF)
    # Under them, stubs still in the guides, shorter the lower they are.
    for i, left, right in ((9, 1.1, 0.7), (8, 0.55, 0.9), (7, 0.7, 0.35), (6, 0.3, 0.55)):
        slat(b, i, -HALF, -HALF + left, ragged=1)
        slat(b, i, HALF - right, HALF, ragged=-1)
    b.done(origin=(0.0, HEAD, 0.0), parent=root)
    b = c.Build("ShutterFlap")
    for i in range(6):
        reach = 1.5 * (1.0 - 0.09 * i)
        curl = lambda x, i=i: (1.15 * ((x + HALF) / 1.5) ** 2 * (1.0 - 0.08 * i), -0.02 * (x + HALF))
        # In straight lengths that lap: a shell bent this far in one piece is exported inside out.
        for k in range(4):
            slat(b, i, -HALF + reach * k / 4, -HALF + reach * min(1.0, (k + 1.08) / 4), bend=curl,
                 ragged=1 if k == 3 else None, n=1)
    b.done(origin=(-HALF, FOOT, 0.0), parent=root)
    spots = [(0.5, 0.005, 1.4, 4), (-0.3, 0.005, 2.3, -17), (1.0, 0.005, 2.9, 23), (0.2, 0.005, 3.6, -38),
             (-0.9, 0.005, 3.2, 61)]
    for n, (x, y, z, yaw) in enumerate(spots):
        b = c.Build("ShutterSlat%d" % (n + 1))
        length = 1.0 + 0.9 * noise("loose", n)
        a = math.radians(yaw)
        axis = V(math.cos(a), 0, math.sin(a))
        side = V(-math.sin(a), 0, math.cos(a))
        rings = []
        for s in range(5):
            u = s / 4.0 - 0.5
            mid = V(x, y, z) + axis * (u * length) + V(0, 0.22 * (u * u - 0.12) * noise("curl", n), 0)
            jag = [(noise("e", n, s, k) - 0.5) * 0.3 if s in (0, 4) else 0.0 for k in range(4)]
            corners = [side * -0.14, side * 0.14, side * 0.07 + V(0, 0.07, 0), side * -0.07 + V(0, 0.07, 0)]
            rings.append([mid + q + axis * jag[k] for k, q in enumerate(corners)])
        c.loft(b, "teal_paint", rings, lambda seg, sd, n=n: TEAL_EDGE if sd == 2 else shade(kit.TEAL, 0.95))
        b.done(origin=(x, y, z), parent=root)
    wheel(root, boxes)
    c.ship(root, "gallery_shutter_torn", "gate", RECIPE,
           "The frame and wheel as before; the top slats and ragged stubs still in the guides, the lower left "
           "peeled inward, five slats thrown through. Flap and slats are visual only",
           "floor level, middle, as gallery_shutter", boxes, lift=c.PROUD)


whole()
torn()
