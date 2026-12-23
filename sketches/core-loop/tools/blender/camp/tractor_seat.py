"""Iron tractor seat: a pressed pan with a high back, two hollows for the legs, two to sit in and slots side by side, on its own coil spring.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/camp/tractor_seat.py -- [--out-dir DIR] [--render DIR]

Metres, 1.0 wide. The foot of the spring is at the origin, and one sits on it looking to the front (-Y). The middle of the
pan is SIT above the foot.
"""

import math
import os
import sys

from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_ROOT = os.path.normpath(os.path.join(HERE, ".."))
for _p in (HERE, BLENDER_ROOT):
    if _p not in sys.path:
        sys.path.insert(0, _p)
import parts_kit as pk  # noqa: E402

NAME = "tractor_seat"
SEGS = 32
SIT = 0.27
# How far out each ring of the pan lies, as a part of the way from its keel to its edge.
RINGS = [0.16, 0.30, 0.44, 0.62, 0.80, 0.93, 1.0]
THICK = 0.016
# The rings start from a short line across the pan, not from a point: so the slots run side by side from back to front, and
# the pan does not look like a dial.
KEEL = 0.27
# Where slots are cut: between which rings, and at which steps round the pan, the same on both sides.
SLOT_RINGS = (2, 3)
SLOT_STEPS = {2, 4, 6, 9, 11, 13, 20, 27}


def _front(a):
    """How far round from the middle of the front, in radians."""
    return (a - 1.5 * math.pi + math.pi) % (2.0 * math.pi) - math.pi


def _edge(a):
    """How far the edge is from the middle. 0 is the side, 90 degrees the back, 270 the front with its two hollows."""
    back = max(0.0, math.sin(a))
    leg = math.exp(-((abs(_front(a)) - 0.66) / 0.34) ** 2)
    return 0.50 - 0.06 * back ** 2 + 0.035 * leg - 0.17 * math.exp(-(_front(a) / 0.35) ** 2)


def _height(a, f):
    """The pan as it lies: deep in the middle, a high back, low where the legs go over, a hump between them."""
    back = max(0.0, math.sin(a))
    leg = math.exp(-((abs(_front(a)) - 0.66) / 0.42) ** 2)
    rim = 0.13 + 0.25 * back ** 1.3 - 0.17 * leg
    x, y = _spot(a, f)
    cheeks = math.exp(-((abs(x) - 0.19) / 0.12) ** 2 - ((y - 0.02) / 0.17) ** 2)
    return SIT + rim * f ** 2.2 - 0.035 * cheeks


def _spot(a, f):
    out = _edge(a) * f
    return (KEEL * (1.0 - f) + out) * math.cos(a), out * math.sin(a)


def _tube(p, slot, points, r, closed, rgb):
    """A wire through all the points, four-sided."""
    rows = []
    for i, at in enumerate(points):
        last = points[i - 1] if i or closed else at
        after = points[(i + 1) % len(points)] if i + 1 < len(points) or closed else at
        way = (after - last).normalized()
        side = way.cross(Vector((0, 0, 1))).normalized()
        up = side.cross(way)
        rows.append([p.bm.verts.new(at + side * r * c + up * r * s) for c, s in ((1, 0), (0, 1), (-1, 0), (0, -1))])
    faces = []
    for i in range(len(rows) if closed else len(rows) - 1):
        a, b = rows[i], rows[(i + 1) % len(rows)]
        faces += [p.bm.faces.new((a[k], b[k], b[(k + 1) % 4], a[(k + 1) % 4])) for k in range(4)]
    if not closed:
        faces += [p.bm.faces.new(rows[0]), p.bm.faces.new(list(reversed(rows[-1])))]
    p.paint(faces, slot, rgb)


def _pan(p):
    top, under = [], []
    for side, drop in ((top, 0.0), (under, THICK)):
        for f in RINGS:
            side.append([p.bm.verts.new((*_spot(a, f), _height(a, f) - drop))
                         for a in (2.0 * math.pi * k / SEGS for k in range(SEGS))])
    middle = [p.bm.verts.new((0.0, 0.0, z)) for z in (SIT, SIT - THICK)]
    worn, dull = [], []

    def open_at(i, k):
        return i in SLOT_RINGS and k % SEGS in SLOT_STEPS

    for k in range(SEGS):
        n = (k + 1) % SEGS
        worn.append(p.bm.faces.new((middle[0], top[0][k], top[0][n])))
        dull.append(p.bm.faces.new((middle[1], under[0][n], under[0][k])))
        dull.append(p.bm.faces.new((top[-1][k], under[-1][k], under[-1][n], top[-1][n])))
        for i in range(len(RINGS) - 1):
            corners = [(i, k), (i + 1, k), (i + 1, n), (i, n)]
            if open_at(i, k):
                # Walls on the sides where the pan goes on.
                beside = [(i, k - 1), (i + 1, k), (i, k + 1), (i - 1, k)]
                for (ia, ka), (ib, kb), next_to in zip(corners, corners[1:] + corners[:1], beside):
                    if open_at(*next_to):
                        continue
                    dull.append(p.bm.faces.new((top[ib][kb], top[ia][ka], under[ia][ka], under[ib][kb])))
                continue
            worn.append(p.bm.faces.new([top[a][b] for a, b in corners]))
            dull.append(p.bm.faces.new([under[a][b] for a, b in reversed(corners)]))
    p.paint(worn, "camp_worn")
    p.paint(dull, "camp_iron", (0.10, 0.0, 0.35))


def build():
    pk.reset_scene()
    p = pk.CampPart(NAME)
    _pan(p)
    # The rolled edge.
    round_it = [2.0 * math.pi * k / SEGS for k in range(SEGS)]
    _tube(p, "camp_iron", [Vector((_edge(a) * math.cos(a), _edge(a) * math.sin(a), _height(a, 1.0))) for a in round_it], 0.024, True, (0.0, 0.0, 0.2))
    # The spring between two plates, and the bolt through it all.
    p.cyl("camp_plate", 0.125, 0.125, 0.024, segs=12, loc=(0, 0, 0.012))
    p.cyl("camp_plate", 0.105, 0.125, 0.024, segs=12, loc=(0, 0, SIT - 0.030))
    turns = [2.0 * math.pi * k / 9.0 for k in range(28)]
    _tube(p, "camp_iron", [Vector((0.095 * math.cos(a), 0.095 * math.sin(a), 0.034 + 0.186 * a / turns[-1])) for a in turns], 0.019, False, (0.0, 0.1, 0.1))
    p.rod("camp_iron", (0, 0, 0.02), (0, 0, SIT + 0.004), 0.020, segs=6)
    p.cyl("camp_iron", 0.044, 0.034, 0.016, segs=10, loc=(0, 0, SIT + 0.008))

    def wear(co, n, slot, cur):
        r, g, b = cur
        if slot == "camp_worn":
            # Rust in the corners between slots and edge, nothing where one sits.
            out = math.hypot(co.x, co.y) / 0.5
            b = max(b, 0.42 * max(0.0, out - 0.62) / 0.38)
        return r, g, b

    p.paint_fn(wear)
    made = p.to_object()
    made.data.shade_smooth()
    made.data.set_sharp_from_angle(angle=math.radians(38.0))
    made.data.calc_loop_triangles()
    print("seat tris", len(made.data.loop_triangles), "verts", len(made.data.vertices))
    return made


def main():
    out_dir, render_dir = pk.parse_out_dir(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, NAME + ".glb")
    pk.export_camp_glb(build(), path)
    pk.check_glb_color_attrs(path)
    if render_dir:
        pk.render_distances(path, render_dir, NAME, target=(0, 0, 0.3), size=1.2,
                            distances=(10.0, 2.0), extra_angle=(1.2, -1.4, 0.75), front_offset=0.45)


if __name__ == "__main__":
    main()
