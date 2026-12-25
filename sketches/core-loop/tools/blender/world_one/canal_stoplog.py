"""The wall of timbers across the Dam's canal: eight stoplogs in a slotted frame.

canal_stoplog        11 x 1.2 x 1.2, dry (stacked 5th to 8th), pivot at the middle of the log
canal_stoplog_line   the 4th log: the old water line runs along it
canal_stoplog_wet    1st to 3rd: below the water line, dark and weedy
*_snap               the same log in two halves, StoplogHalfNegX and StoplogHalfPosX
canal_stoplog_frame  14 x 11 x 2.2, concrete piers with iron slots and a head girder

The painted gauge repeats every 0.3 m, so eight stacked logs carry one unbroken ruler; the numbers
for it are on the +x pier. Logs sit at y = 0.6 + 1.2 i.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_stoplog.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import TAU, V, g, kit, mix, noise, shade  # noqa: E402

RECIPE = "canal_stoplog.py"
HALF = 0.6
# Half depth of the timber; its top and bottom sit at HALF so stacked logs leave no slit.
BODY = 0.58
SHOE_X = 4.6
END_X = 5.5
SNAP_X = 0.45
GAUGE_X = 3.7
# Heights across the log's faces; the pair at 0.0 and 0.13 is the silt line of the _line log.
YS = [-HALF + 0.09, -0.3, 0.0, 0.13, 0.3, HALF - 0.09]
ZS = [-BODY + 0.09, 0.0, BODY - 0.09]
XS = [-SHOE_X - 0.05, -3.9, -3.1, -2.2, -1.3, -0.45, SNAP_X, 1.3, 2.1, 2.75, 3.0, 3.9, 4.25, SHOE_X + 0.05]


def ring():
    """(y, z) around the log: front (-z), top, back, bottom. Each entry also says which face."""
    front = [(y, -BODY, "front") for y in YS]
    top = [(HALF, z, "top") for z in ZS]
    back = [(y, BODY, "back") for y in reversed(YS)]
    bottom = [(-HALF, z, "bottom") for z in reversed(ZS)]
    return front + top + back + bottom


def point(x, k, key):
    """Ring point k at station x: hewn a little inward, split along two long checks."""
    y, z, face = ring()[k]
    flat = face == "front" and 2.6 < x < 4.1
    hew = 0.0 if flat else 0.022 * noise(key, "hew", round(x, 2), k)
    z -= math.copysign(hew, z) if abs(z) > BODY - 0.01 else 0.0
    for name, want, at, x0, x1, deep in (("a", "front", 1, -3.9, -0.45, 0.085), ("b", "front", 4, 0.45, 2.75, 0.07),
                                         ("t", "top", 7, -2.2, 2.1, 0.09)):
        if face == want and k == at and x0 <= x <= x1:
            t = math.sin(math.pi * (x - x0 + 0.35) / (x1 - x0 + 0.7))
            if want == "front":
                z += deep * t
                y += (noise(key, name, round(x, 2)) - 0.5) * 0.08
            else:
                y -= deep * t
    return V(x, y, z)


def wood(kind, x, y, k, key):
    """Paint for one face of the log: grain by run, stains by height."""
    grain = noise(key, "grain", k)
    tone = 0.9 + 0.2 * noise(key, "tone", round(x, 1), k)
    dry = mix(c.TIMBER, c.TIMBER_DRY if grain > 0.55 else c.TIMBER_DARK, abs(grain - 0.55) * 1.2)
    drip = noise(key, "drip", round(x * 1.7), k // 3)
    if kind == "wet" or (kind == "line" and y < 0.0):
        base = mix(dry, c.TIMBER_WET, 0.78)
        if drip > 0.78 and y < -0.2:
            base = mix(base, c.WEED_STAIN, 0.7)
    elif kind == "line" and y < 0.13:
        base = mix(c.SILT, dry, 0.15)
    else:
        base = dry
        if drip > 0.8:
            base = mix(dry, c.TIMBER_DARK, 0.6)
    return shade(base, tone)


def body(b, kind, x0, x1, key, broken_end=None):
    """The timber from x0 to x1. broken_end is +1 or -1 for the end that snapped."""
    xs = [x0] + [x for x in XS if x0 + 0.25 < x < x1 - 0.25] + [x1]
    spec = ring()
    n = len(spec)

    def jag(k):
        return (noise("snap", key, k) - 0.5) * 1.1 + (0.35 if k % 5 == 2 else 0.0)

    rows = []
    for x in xs:
        pts = [point(x, k, key) for k in range(n)]
        if broken_end and x == (x1 if broken_end > 0 else x0):
            pts = [p + V(jag(k), 0, 0) for k, p in enumerate(pts)]
        rows.append([b.bm.verts.new(g(p)) for p in pts])
    faces = []
    for i in range(len(rows) - 1):
        for k in range(n):
            j = (k + 1) % n
            f = b.bm.faces.new((rows[i][k], rows[i][j], rows[i + 1][j], rows[i + 1][k]))
            y = (spec[k][0] + spec[j][0]) / 2.0
            colour = wood(kind, (xs[i] + xs[i + 1]) / 2.0, y, k, key)
            corner = {spec[k][2], spec[j][2]}
            if len(corner) > 1:
                # A worn top arris catches the sky and the one under it does not: a stack reads log by log.
                colour = shade(colour, 1.5 if "top" in corner else 0.65)
            b.p.paint([f], "canal_timber", colour)
            faces.append(f)
    for row, x, broken in ((rows[0], x0, broken_end == -1), (rows[-1], x1, broken_end == 1)):
        if not broken:
            f = b.bm.faces.new(row)
            b.p.paint([f], "canal_timber", shade(c.TIMBER_END, 0.8))
            faces.append(f)
            continue
        # The snapped face: an inner ring of long splinters and a heart point, all fresh wood.
        inner = []
        for k in range(n):
            y, z, _face = spec[k]
            out = (noise("splinter", key, k) - 0.35) * 1.2 * broken_end
            inner.append(b.bm.verts.new(g(V(x + jag(k) * 0.5 + out * (0.9 if k % 3 == 0 else 0.2),
                                            y * 0.55, z * 0.55))))
        heart = b.bm.verts.new(g(V(x + broken_end * 0.1, 0.0, 0.0)))
        for k in range(n):
            j = (k + 1) % n
            f = b.bm.faces.new((row[k], row[j], inner[j], inner[k]))
            b.p.paint([f], "canal_timber", shade(c.TIMBER_FRESH, 0.75 + 0.35 * noise("fresh", key, k)))
            t = b.bm.faces.new((inner[k], inner[j], heart))
            b.p.paint([t], "canal_timber", shade(c.TIMBER_END, 0.7 + 0.4 * noise("core", key, k)))
            faces += [f, t]
    c.solid(b, faces)


def shoe(b, side, kind, key):
    """The iron sleeve on one end, with raised lips, four bolts a face and what runs off them."""
    lo, hi = sorted((side * SHOE_X, side * END_X))
    iron = c.IRON if kind == "dry" else mix(c.IRON, c.RUST, 0.45 if kind == "line" else 0.6)
    c.slab(b, "sluice_iron", (lo, -HALF, -HALF), (hi, HALF, HALF), iron, chamfer=0.04, edge=c.IRON_EDGE)
    for x in (lo + 0.065, hi - 0.065):
        c.slab(b, "sluice_iron", (x - 0.065, -HALF - 0.025, -HALF - 0.025), (x + 0.065, HALF + 0.025, HALF + 0.025),
               mix(iron, c.IRON_EDGE, 0.75), chamfer=0.02)
    for face in (-1.0, 1.0):
        for i, x in enumerate((lo + 0.3, hi - 0.27)):
            for j, y in enumerate((-0.3, 0.3)):
                at = V(x, y, face * HALF)
                run = None
                if noise(key, side, face, i, j) > 0.35:
                    end = y - 0.14 - 0.14 * noise(key, "len", side, i, j)
                    run = [((x, y - 0.05, face * (HALF + 0.004)), 0.05), ((x, end, face * (HALF + 0.004)), 0.0)]
                b.bolt("sluice_iron", at, (0, 0, face), 0.085, c.IRON_EDGE, h=0.045, drip=run,
                       drip_color=c.RUST_DARK)


def gauge(b, x0, x1, kind):
    """The painted ruler: a spine and four ticks, the lowest the long one."""
    z = -BODY
    paint = c.PAINT_WHITE if kind == "dry" else shade(mix(c.PAINT_WHITE, "8a785c", 0.25), 0.95)
    if not x0 < GAUGE_X < x1:
        return
    c.stroke(b, "flat_paint", [(GAUGE_X, -0.6, z), (GAUGE_X, 0.6, z)], 0.09, (0, 0, -1), paint, key=("spine", kind),
             wear=0.3)
    for i, y in enumerate((-0.45, -0.15, 0.15, 0.45)):
        length = 0.75 if i == 0 else 0.36
        c.stroke(b, "flat_paint", [(GAUGE_X - length, y, z), (GAUGE_X, y, z)], 0.11, (0, 0, -1), paint,
                 key=("tick", kind, i), wear=0.3)


def whole(asset, kind):
    root = kit.node("CanalStoplogModel")
    b = c.Build("Stoplog")
    body(b, kind, XS[0], XS[-1], kind)
    for side in (-1, 1):
        shoe(b, side, kind, kind)
    gauge(b, XS[0], XS[-1], kind)
    b.done(parent=root)
    boxes = c.Boxes()
    boxes.add("log", [V(-END_X, -HALF, -HALF), V(END_X, HALF, HALF)], "Stoplog")
    c.ship(root, asset, "prop", RECIPE,
           "%s stoplog: heavy squared timber with checks, iron-shod ends, painted gauge ticks that run "
           "unbroken up a stack of eight" % {"dry": "Dry", "line": "Water-line", "wet": "Drowned"}[kind],
           "middle of the log; stack at y = 0.6 + 1.2 i, unrotated, gauge face towards -z (upstream)", boxes,
           exception={"draws": 3},
           why="timber, iron shoes and flat paint for the gauge: painted on iron or wood, the marks vanish in shade")


def snapped(asset, kind):
    root = kit.node("CanalStoplogSnapModel")
    for name, x0, x1, end, side in (("StoplogHalfNegX", XS[0], SNAP_X, 1, -1),
                                    ("StoplogHalfPosX", SNAP_X, XS[-1], -1, 1)):
        b = c.Build(name)
        body(b, kind, x0, x1, kind, broken_end=end)
        shoe(b, side, kind, kind)
        gauge(b, x0, x1, kind)
        b.done(origin=((x0 + x1) / 2.0, 0, 0), parent=root)
    c.ship(root, asset, "chunk", RECIPE,
           "The same log snapped into two splintered halves; swap for the whole one in place. Visual chunks, no "
           "collision", "model origin as the whole log; each half's node sits at its own middle")


def frame():
    root = kit.node("CanalStoplogFrameModel")
    boxes = c.Boxes()
    b = c.Build("StoplogFrame")
    for side in (-1, 1):
        label = "neg_x" if side < 0 else "pos_x"

        def span(a, z, side=side):
            return sorted((side * a, side * z))

        with boxes.around(b, "pier_" + label):
            x0, x1 = span(5.55, 7.0)
            # Three pours, and the old water line across the first of them.
            for y0, y1, tone in ((0.0, 0.42, c.CONCRETE_DARK), (0.42, c.TIDE - 0.02, c.CONCRETE_WET),
                                 (c.TIDE - 0.02, c.TIDE + 0.24, c.CONCRETE_SILT), (c.TIDE + 0.24, 7.3, c.CONCRETE),
                                 (7.3, 10.2, shade(c.CONCRETE, 1.04))):
                c.slab(b, "dam_concrete", (x0, y0, -1.1), (x1, y1, 1.1), tone, chamfer=0.05, edge=c.CONCRETE_EDGE)
        for face in (-1.0, 1.0):
            with boxes.around(b, "slot_%s_%s" % (label, "front" if face < 0 else "back")):
                x0, x1 = span(4.95, 5.6)
                z0, z1 = sorted((face * 0.64, face * 0.8))
                c.slab(b, "sluice_iron", (x0, 0.0, z0), (x1, 10.2, z1), c.PLATE, chamfer=0.035,
                       edge=c.IRON_EDGE)
            z = face * 0.8
            for i in range(20):
                y = 0.35 + 0.5 * i
                x = side * 5.18
                run = None
                if noise("frame", side, face, i) > 0.62:
                    run = [((x, y - 0.04, z + face * 0.004), 0.04), ((x, y - 0.3, z + face * 0.004), 0.0)]
                b.bolt("sluice_iron", (x, y, z), (0, 0, face), 0.07, c.IRON_EDGE, h=0.045, drip=run,
                       drip_color=c.RUST)
        # The back of the slot, rubbed bright where the logs slide.
        x0, x1 = span(5.5, 5.6)
        c.slab(b, "sluice_iron", (x0, 0.0, -0.66), (x1, 10.2, 0.66), c.IRON, chamfer=0.02)
        # Holding-down plates at the foot.
        x0, x1 = span(5.5, 7.0)
        for face in (-1.0, 1.0):
            z0, z1 = sorted((face * 1.08, face * 1.16))
            with boxes.around(b, "foot_%s_%s" % (label, "front" if face < 0 else "back")):
                c.slab(b, "sluice_iron", (x0 + 0.08, 0.0, z0), (x1 - 0.08, 0.55, z1), c.IRON, chamfer=0.02,
                       edge=c.IRON_EDGE)
                for x in (x0 + 0.3, x1 - 0.3):
                    b.bolt("sluice_iron", (x, 0.3, face * 1.16), (0, 0, face), 0.11, c.IRON_EDGE, h=0.08)
    # Head girder, seating on both piers.
    with boxes.around(b, "head_girder"):
        for y0, y1, depth in ((10.2, 10.34, 1.5), (10.34, 10.86, 0.3), (10.86, 11.0, 1.5)):
            c.slab(b, "sluice_iron", (-7.0, y0, -depth / 2), (7.0, y1, depth / 2), c.PLATE, chamfer=0.03,
                   edge=c.IRON_EDGE)
    for i in range(9):
        x = -6.4 + 1.6 * i
        c.slab(b, "sluice_iron", (x - 0.05, 10.3, -0.66), (x + 0.05, 10.9, 0.66), c.PLATE_DARK, chamfer=0.02)
        for face in (-1.0, 1.0):
            b.bolt("sluice_iron", (x + 0.32, 10.27, face * 0.75), (0, 0, face), 0.055, c.IRON_EDGE)
            b.bolt("sluice_iron", (x - 0.32, 10.93, face * 0.75), (0, 0, face), 0.055, c.IRON_EDGE)
    # The hand winch that raised the logs: a drum on two cheeks on the girder's face, with its wheel.
    with boxes.around(b, "winch"):
        for x in (5.05, 5.95):
            c.slab(b, "sluice_iron", (x - 0.07, 9.45, -1.1), (x + 0.07, 10.45, -0.7), c.IRON, chamfer=0.02,
                   edge=c.IRON_EDGE)
        b.cyl("sluice_iron", (4.9, 9.75, -0.95), (6.75, 9.75, -0.95), 0.1, 8, c.IRON_DARK)
        b.cyl("sluice_iron", (5.12, 9.75, -0.95), (5.88, 9.75, -0.95), 0.24, 10, c.RUST)
        wheel = [(6.65, 9.75 + 0.55 * math.sin(TAU * k / 14), -0.95 + 0.55 * math.cos(TAU * k / 14)) for k in range(15)]
        b.tube("sluice_iron", wheel, 0.065, 6, c.PAINT_RUST, caps=False)
        for k in range(4):
            a = TAU * k / 4 + 0.4
            b.beam("sluice_iron", (6.65, 9.75, -0.95), (6.65, 9.75 + 0.55 * math.sin(a), -0.95 + 0.55 * math.cos(a)),
                   0.07, color=c.PAINT_RUST)
    # A slack chain off the drum, hooked back to the pier.
    for i in range(13):
        t = i / 12.0
        y = 9.6 - 1.7 * t
        x = 5.5 + 0.75 * t * t
        z = -1.0 - 0.17 * min(1.0, t * 2.0)
        flat = (0.05, 0.19, 0.11) if i % 2 else (0.11, 0.19, 0.05)
        b.box("sluice_iron", flat, (x, y, z), c.IRON_DARK)
    b.bolt("sluice_iron", (6.25, 7.9, -1.1), (0, 0, -1), 0.14, c.IRON_EDGE, h=0.1)
    # The gauge board up the +x pier: a pale painted strip so the numbers read in shade.
    for y0, y1 in ((0.08, c.TIDE - 0.02), (c.TIDE + 0.02, 9.55)):
        c.slab(b, "dam_concrete", (5.82, y0, -1.14), (6.74, y1, -1.08), shade(c.PAINT_WHITE, 0.94 if y1 > c.TIDE else 0.8),
               chamfer=0.015)
    # Numbers up the +x pier, one to a log.
    for i in range(8):
        c.number(b, "dam_concrete", str(i + 1), (6.28, 0.6 + 1.2 * i, -1.14), 0.62, (0, 0, -1), (-1, 0, 0),
                 c.PAINT_RUST if i < 3 else c.PAINT_BLACK, key=i)
    c.stood_in_water(b)
    b.done(parent=root)
    c.ship(root, "canal_stoplog_frame", "park_large", RECIPE,
           "Two three-pour concrete piers with iron log slots, a riveted head girder, hand winch and chain; "
           "numbers 1 to 8 for the gauge. Stays when the logs go",
           "floor, middle of the opening; unrotated, front towards -z (upstream)", boxes)


for asset, kind in (("canal_stoplog", "dry"), ("canal_stoplog_line", "line"), ("canal_stoplog_wet", "wet")):
    whole(asset, kind)
    snapped(asset + "_snap", kind)
frame()
