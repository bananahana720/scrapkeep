"""The trash rack across the Dam's canal.

canal_trash_bar       one raked bar, 0.6 x 9, leaning with its head downstream, weed and wire in it
canal_trash_bar_bent  the same bar run over: a short stump and the rest laid along the floor
canal_trash_sill      4 m of the sill and head beam that stay, with the seat for one bar
canal_trash_post      the post at either end of the run of sills

A bar's pivot is its foot on the floor; -z is upstream. Six sills side by side, a post at each end,
make the rack.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_trash_rack.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import TAU, V, g, kit, mix, noise, shade  # noqa: E402

RECIPE = "canal_trash_rack.py"
HEIGHT = 9.0
# How far downstream the head of a bar stands from its foot.
RAKE = 2.2
WIDE = 0.6
DEEP = 0.26
HEAD_Y = 8.75
SPAN = 4.0


def axis(y):
    return V(0.0, y, RAKE * y / HEIGHT)


def section(centre, along, wide=WIDE, deep=DEEP):
    """A bar's cross-section at centre, square to its run: a flat bar with a proud nose."""
    t = V(along).normalized()
    x = V(1, 0, 0)
    # One rule all along the run: upstream on a standing bar, upward where it lies, so a bend never twists it.
    out = -x.cross(t).normalized()
    h, d = wide / 2.0, deep / 2.0
    shape = [(-h, d * 0.6), (-h, -d * 0.55), (-h * 0.55, -d), (-0.07, -d), (0.0, -d * 1.45), (0.07, -d),
             (h * 0.55, -d), (h, -d * 0.55), (h, d * 0.6), (h * 0.6, d), (-h * 0.6, d)]
    return [V(centre) + x * u - out * v for u, v in shape]


def bar(b, path, key):
    """The steel of one bar along path, rusted below the water line, its edges worn pale."""
    rings = []
    for i, p in enumerate(path):
        along = V(path[min(i + 1, len(path) - 1)]) - V(path[max(i - 1, 0)])
        rings.append(section(p, along))

    def paint(seg, side):
        y = V(path[max(0, min(seg, len(path) - 1))]).y
        base = c.IRON if y > 4.3 else mix(c.IRON, c.RUST, 0.55)
        if 4.0 < y <= 4.6:
            base = mix(c.IRON, c.CONCRETE_SILT, 0.7)
        base = shade(base, 0.88 + 0.24 * noise(key, seg, side))
        return mix(base, c.IRON_EDGE, 0.75) if side in (1, 3, 4, 6) else base

    c.loft(b, "sluice_iron", rings, paint)


def weed(b, root_at, length, key):
    """A hank of weed snagged on the bar and hanging: a few flat tapering tails."""
    for t in range(4):
        start = V(root_at) + V((noise(key, t, "x") - 0.5) * 0.42, (noise(key, t, "y") - 0.5) * 0.14, -0.02 * t)
        drop = length * (0.55 + 0.6 * noise(key, t, "l"))
        sway = (noise(key, t, "s") - 0.5) * 0.45
        rings = []
        for i in range(4):
            u = i / 3.0
            p = start + V(sway * u * u, -drop * u, -0.05 * math.sin(math.pi * u))
            w = 0.085 * (1.0 - u) + 0.012
            d = 0.028 * (1.0 - u) + 0.008
            rings.append([p + V(-w, 0, 0), p + V(0, 0, -d), p + V(w, 0, 0), p + V(0, 0, d)])
        c.loft(b, "flat_paint", rings, shade(c.WEED, 0.8 + 0.6 * noise(key, t, "c")))
    # The mat where they are wrapped round the steel.
    b.lump("flat_paint", V(root_at) + V(0, 0, 0.02), (0.5, 0.24, 0.16), key, c.WEED)


def coil(b, centre, key, turns=2.3):
    """Fence wire wound round the bar, with a loose end."""
    points = []
    n = 22
    for i in range(n):
        u = i / (n - 1.0)
        a = TAU * turns * u
        wobble = 1.0 + 0.18 * noise(key, i)
        points.append(V(centre) + V(0.36 * math.cos(a) * wobble, 0.5 * (u - 0.5) + 0.05 * noise(key, i, "y"),
                                    0.22 * math.sin(a) * wobble))
    tail = points[-1]
    points += [tail + V(0.25, -0.2, -0.12), tail + V(0.34, -0.55, -0.16)]
    b.tube("sluice_iron", points, 0.026, 4, c.RUST, smooth=False)


def rivets(b, path_fn, ys, key):
    for i, y in enumerate(ys):
        p, along = path_fn(y)
        out = -V(1, 0, 0).cross(V(along).normalized()).normalized()
        for x in (-0.19, 0.19):
            at = p + V(x, 0, 0) + out * DEEP / 2.0
            b.bolt("sluice_iron", at, out, 0.06, c.IRON_EDGE, h=0.035)


def foot_plate(b):
    """A bolted steel foot plate with a low rust collar seated at the real canal slab (~0.24 m above bar pivot).
    headrace_bar_1..6 are sunk ~0.20 m into ground.bin plus the ~0.04 m canal drape, so the buried anchor runs 0.0..0.25 m
    while the bolted plate (0.22..0.34 m) and rust collar (0.33..0.44 m) sit cleanly visible on the concrete slab."""
    c.slab(b, "sluice_iron", (-0.36, 0.0, -0.24), (0.36, 0.24, 0.28), mix(c.IRON, c.RUST, 0.65),
           chamfer=0.015, edge=c.RUST)
    c.slab(b, "sluice_iron", (-0.46, 0.22, -0.36), (0.46, 0.34, 0.40), mix(c.IRON, c.RUST, 0.35),
           chamfer=0.018, edge=c.IRON_EDGE)
    c.slab(b, "sluice_iron", (-0.38, 0.33, -0.25), (0.38, 0.44, 0.28), mix(c.IRON, c.RUST, 0.72),
           chamfer=0.022, edge=c.RUST)
    for x in (-0.36, 0.36):
        for z in (-0.26, 0.30):
            b.bolt("sluice_iron", (x, 0.34, z), (0, 1, 0), 0.052, c.IRON_EDGE, h=0.045)


def standing():
    root = kit.node("CanalTrashBarModel")
    b = c.Build("TrashBar")
    path = [axis(y) for y in (0.0, 1.1, 2.3, 3.4, 4.0, 4.6, 5.8, 7.0, 8.1, HEIGHT)]
    bar(b, path, "bar")
    foot_plate(b)
    rivets(b, lambda y: (axis(y), axis(1.0) - axis(0.0)), [0.45 + 0.9 * i for i in range(10)], "bar")
    front = V(0, 0, -DEEP * 0.75)
    for y, length in ((4.35, 1.5), (3.1, 1.0), (1.5, 0.75), (6.2, 0.5)):
        weed(b, axis(y) + front + V((noise("w", y) - 0.5) * 0.24, 0, 0), length, "weed%.1f" % y)
    coil(b, axis(2.5), "wire_low")
    coil(b, axis(5.3), "wire_high", turns=1.4)
    c.stood_in_water(b)
    b.done(parent=root)
    boxes = c.Boxes()
    # The rake as three upright steps, so no box stands far from the steel.
    for n, (y0, y1) in enumerate(((0.0, 3.0), (3.0, 6.0), (6.0, 9.0))):
        boxes.add("bar_%d" % (n + 1), [axis(y0) + V(-WIDE / 2, 0, -DEEP / 2), axis(y1) + V(WIDE / 2, 0, DEEP / 2)],
                  "TrashBar")
    hull = [[round(x, 3), round(p.y, 3), round(p.z + z, 3)] for p in (axis(0.0), axis(HEIGHT))
            for x in (-WIDE / 2, WIDE / 2) for z in (-DEEP * 0.73, DEEP * 0.55)]
    boxes.shape("bar_hull", "TrashBar", shape="convex", points=hull)
    c.ship(root, "canal_trash_bar", "prop", RECIPE,
           "A raked flat bar with a proud nose and rivets, rust and a silt line, snagged weed and wire. Use the "
           "convex hull for collision; the three boxes are the fallback", "foot of the bar on the floor, head "
           "leaning to +z (downstream)", boxes)


def bent():
    root = kit.node("CanalTrashBarBentModel")
    b = c.Build("TrashBarBent")
    path = [axis(0.0), axis(0.45), V(0, 0.78, 0.3), V(0, 0.92, 0.72), V(0, 0.82, 1.35), V(0.06, 0.55, 2.4),
            V(0.14, 0.33, 3.6), V(0.24, 0.2, 5.0), V(0.34, 0.17, 6.4), V(0.45, 0.19, 7.6), V(0.55, 0.22, 8.7)]
    bar(b, path, "bent")
    foot_plate(b)
    # The metal whitened and split where it folded.
    for x in (-0.2, 0.05, 0.22):
        b.box("sluice_iron", (0.08, 0.06, 0.55), (x, 1.06, 0.7), c.IRON_EDGE, rot=(8, 0, 0))
    weed(b, V(0.05, 0.98, 0.55), 0.8, "bent_weed")
    coil(b, V(0.16, 0.34, 3.7), "bent_wire", turns=1.6)
    for i, p in enumerate(path[5:10]):
        for x in (-0.19, 0.19):
            b.bolt("sluice_iron", p + V(x, DEEP / 2.0, 0), (0, 1, 0), 0.06, c.IRON_EDGE, h=0.035)
    b.done(parent=root)
    c.ship(root, "canal_trash_bar_bent", "prop", RECIPE,
           "The bar run over, laid downstream from a short stump; same foot as the whole bar. Lies under 1.1 m, no "
           "collision wanted", "foot of the bar on the floor, the rest laid towards +z")


def sill():
    root = kit.node("CanalTrashSillModel")
    b = c.Build("TrashSill")
    boxes = c.Boxes()
    half = SPAN / 2.0
    # A low sill with sloped faces either side, so the ball rides over it.
    profile = [(-0.75, 0.0), (-0.34, 0.16), (0.34, 0.16), (0.75, 0.0)]
    rings = [[V(x, y, z) for z, y in profile] for x in (-half, half)]
    with boxes.around(b, "sill"):
        c.loft(b, "dam_concrete", rings, c.CONCRETE)
    boxes.rows.pop()
    boxes.shape("sill", "TrashSill", shape="convex",
                points=[[x, y, z] for x in (-half, half) for z, y in profile])
    for x in (-0.34, 0.34):
        c.slab(b, "sluice_iron", (x - 0.06, 0.02, -0.3), (x + 0.06, 0.24, 0.3), c.IRON, chamfer=0.02,
               edge=c.IRON_EDGE)
        b.bolt("sluice_iron", (x, 0.24, -0.18), (0, 1, 0), 0.06, c.IRON_EDGE)
        b.bolt("sluice_iron", (x, 0.24, 0.18), (0, 1, 0), 0.06, c.IRON_EDGE)
    head_z = RAKE * HEAD_Y / HEIGHT
    with boxes.around(b, "head_beam"):
        for y0, y1, z0, z1 in ((HEAD_Y - 0.3, HEAD_Y - 0.18, -0.05, 0.75), (HEAD_Y - 0.18, HEAD_Y + 0.18, 0.22, 0.48),
                               (HEAD_Y + 0.18, HEAD_Y + 0.3, -0.05, 0.75)):
            c.slab(b, "sluice_iron", (-half, y0, head_z + z0), (half, y1, head_z + z1), c.PLATE, chamfer=0.025,
                   edge=c.IRON_EDGE)
    for i in range(5):
        x = -1.6 + 0.8 * i
        b.bolt("sluice_iron", (x, HEAD_Y, head_z + 0.22), (0, 0, -1), 0.07, c.IRON_EDGE, h=0.05)
    # The strap the bar's head was pinned to.
    for x in (-0.38, 0.38):
        c.slab(b, "sluice_iron", (x - 0.04, HEAD_Y - 0.34, head_z - 0.2), (x + 0.04, HEAD_Y + 0.12, head_z + 0.24),
               c.IRON, chamfer=0.015, edge=c.IRON_EDGE)
    c.stood_in_water(b)
    b.done(parent=root)
    c.ship(root, "canal_trash_sill", "park_large", RECIPE,
           "4 m of sill and head beam with the seat for one bar at the middle; stays when the bar goes. The sill's "
           "sloped faces let the ball ride over", "floor, under the bar's foot; x along the rack", boxes)


def post():
    root = kit.node("CanalTrashPostModel")
    b = c.Build("TrashPost")
    boxes = c.Boxes()
    with boxes.around(b, "post"):
        c.slab(b, "dam_concrete", (-0.55, 0.0, -0.7), (0.55, 0.5, 2.8), c.CONCRETE_DARK, chamfer=0.07,
               edge=c.CONCRETE_EDGE)
    head_z = RAKE * HEAD_Y / HEIGHT
    with boxes.hull(b, "leg_front"):
        b.beam("sluice_iron", (0, 0.45, -0.3), (0, HEAD_Y - 0.2, head_z + 0.1), 0.36, 0.36, color=c.PLATE)
    with boxes.hull(b, "leg_back"):
        b.beam("sluice_iron", (0, 0.45, 2.5), (0, HEAD_Y - 0.2, head_z + 0.6), 0.36, 0.36, color=c.PLATE_DARK)
    for y in (2.6, 5.4):
        z0 = -0.3 + (head_z + 0.4) * (y - 0.45) / (HEAD_Y - 0.65)
        z1 = 2.5 + (head_z - 1.9) * (y - 0.45) / (HEAD_Y - 0.65)
        b.beam("sluice_iron", (0, y, z0), (0, y, z1), 0.2, 0.2, color=c.PLATE_DARK)
    b.beam("sluice_iron", (0.02, 0.6, 2.4), (0.02, 5.3, RAKE * 5.3 / HEIGHT), 0.14, 0.14, color=c.IRON)
    with boxes.around(b, "head"):
        c.slab(b, "sluice_iron", (-0.3, HEAD_Y - 0.36, head_z - 0.15), (0.3, HEAD_Y + 0.36, head_z + 0.85), c.IRON,
               chamfer=0.03, edge=c.IRON_EDGE)
        for x in (-0.3, 0.3):
            for dy in (-0.2, 0.2):
                for dz in (0.05, 0.65):
                    b.bolt("sluice_iron", (x, HEAD_Y + dy, head_z + dz), (x, 0, 0), 0.07, c.IRON_EDGE, h=0.05)
    for z in (-0.45, 0.25, 2.2, 2.6):
        b.bolt("sluice_iron", (0.0, 0.5, z), (0, 1, 0), 0.09, c.IRON_EDGE, h=0.07)
    c.stood_in_water(b)
    b.done(parent=root)
    c.ship(root, "canal_trash_post", "park_large", RECIPE,
           "A raked A-frame on a concrete foot carrying the end of the head beam", "floor, at the line of the bars' "
           "feet; place half a sill beyond the last bar", boxes)


standing()
bent()
sill()
post()
