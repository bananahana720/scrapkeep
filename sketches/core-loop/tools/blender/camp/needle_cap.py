"""Copper cap of a lightning needle: a turning cowl of eight bent blades on an iron sleeve, a short rod and ball on top.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/camp/needle_cap.py -- [--out-dir DIR] [--render DIR]

Metres, 1.0 across and 1.34 high. The origin is on the sleeve's foot, the part that sits on a pole. It turns about its
own upright. One blade has been struck: its edge is burnt black and stands out a little.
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

NAME = "needle_cap"
BLADES = 8
STRUCK = 6
FOOT, HEAD = 0.27, 1.0
WAIST = 0.50
# How far a blade runs round between its foot and its head, and how deep it is bent.
SWEEP = math.radians(46.0)
CUP = 0.035
THICK = 0.014
# The free edge stands this far outside the tucked one, so that light falls through between two blades.
TURN_OUT = 0.19


def _radius(t):
    """The cowl's outline from its foot (0) to its head (1)."""
    return 0.17 + (WAIST - 0.17) * math.sin(math.pi * (0.13 + 0.74 * t)) ** 0.9


def _blade(p, k, rows, cols):
    """One closed copper blade, its outer edge free, its inner edge tucked in behind the next."""
    struck = k == STRUCK
    wide = 2.0 * math.pi / BLADES * 0.78
    front, back = [], []
    for j in range(rows + 1):
        t = j / rows
        z = FOOT + (HEAD - FOOT) * t
        a0 = 2.0 * math.pi * k / BLADES + SWEEP * (t - 0.5)
        line_f, line_b = [], []
        for i in range(cols + 1):
            u = i / cols
            a = a0 + wide * (u - 0.5)
            r = _radius(t) - TURN_OUT * (1.0 - u) * math.sin(math.pi * (0.12 + 0.76 * t)) + CUP * math.sin(math.pi * u) * math.sin(math.pi * t)
            if struck:
                r += 0.05 * u * u * math.exp(-((t - 0.62) / 0.20) ** 2)
            out = Vector((math.cos(a), math.sin(a), 0.0))
            at = out * r + Vector((0.0, 0.0, z))
            line_f.append(p.bm.verts.new(at))
            line_b.append(p.bm.verts.new(at - out * THICK))
        front.append(line_f)
        back.append(line_b)
    faces = []
    for j in range(rows):
        for i in range(cols):
            faces.append(p.bm.faces.new((front[j][i], front[j][i + 1], front[j + 1][i + 1], front[j + 1][i])))
            faces.append(p.bm.faces.new((back[j][i], back[j + 1][i], back[j + 1][i + 1], back[j][i + 1])))
    for j in range(rows):
        faces.append(p.bm.faces.new((front[j][0], front[j + 1][0], back[j + 1][0], back[j][0])))
        faces.append(p.bm.faces.new((front[j][cols], back[j][cols], back[j + 1][cols], front[j + 1][cols])))
    for i in range(cols):
        faces.append(p.bm.faces.new((front[0][i], back[0][i], back[0][i + 1], front[0][i + 1])))
        faces.append(p.bm.faces.new((front[rows][i], front[rows][i + 1], back[rows][i + 1], back[rows][i])))
    p.paint(faces, "camp_copper", (0.0, 0.0, 0.0))
    if struck:
        for f in faces:
            for loop in f.loops:
                co = loop.vert.co
                a = (math.atan2(co.y, co.x) - 2.0 * math.pi * k / BLADES) % (2.0 * math.pi)
                a = a - 2.0 * math.pi if a > math.pi else a
                burn = math.exp(-((co.z - 0.72) / 0.17) ** 2) * max(0.0, min(1.0, 0.45 + a * 1.6))
                loop[p.col] = (0.0, 0.0, burn, 1.0)
    return faces


def _lathe(p, slot, outline, segs, rgb=(0.0, 0.0, 0.0)):
    """A closed turned piece from (radius, height) pairs, bottom to top."""
    rings = [[p.bm.verts.new((r * math.cos(2 * math.pi * k / segs), r * math.sin(2 * math.pi * k / segs), z))
              for k in range(segs)] for r, z in outline]
    faces = [p.bm.faces.new(list(reversed(rings[0]))), p.bm.faces.new(rings[-1])]
    for a, b in zip(rings, rings[1:]):
        for k in range(segs):
            m = (k + 1) % segs
            faces.append(p.bm.faces.new((a[k], a[m], b[m], b[k])))
    return p.paint(faces, slot, rgb)


def build():
    pk.reset_scene()
    p = pk.CampPart(NAME)
    # One of it stands in the whole world: these counts keep it inside the budget of a small prop, in two surfaces.
    segs = 18
    rows, cols = 7, 3
    # The sleeve that slips over a pole, a collar and the set bolts that once held it.
    _lathe(p, "camp_iron", [(0.115, 0.0), (0.13, 0.015), (0.13, 0.19), (0.165, 0.20), (0.165, 0.235), (0.12, 0.25)], segs, (0.1, 0.0, 0.35))
    for k in range(3):
        a = 2.0 * math.pi * k / 3 + 0.4
        out = Vector((math.cos(a), math.sin(a), 0.0))
        p.hex_bolt("camp_iron", out * 0.13 + Vector((0, 0, 0.095)), out, r=0.022, h=0.04)
    # The lower ring the blades stand in, the shaft, and the round lid over them.
    _lathe(p, "camp_copper", [(0.21, 0.225), (0.315, 0.235), (0.33, 0.255), (0.33, 0.29), (0.31, 0.30), (0.20, 0.30)], segs)
    _lathe(p, "camp_iron", [(0.075, 0.24), (0.075, 1.02)], 6, (0.0, 0.0, 0.7))
    for k in range(BLADES):
        _blade(p, k, rows, cols)
    _lathe(p, "camp_copper", [(0.20, 0.965), (0.31, 0.975), (0.325, 0.995), (0.30, 1.02), (0.22, 1.055), (0.12, 1.085), (0.07, 1.10)], segs)
    # The rod: a turned neck, a ball, a point gone blunt.
    _lathe(p, "camp_copper", [(0.065, 1.09), (0.075, 1.105), (0.04, 1.125), (0.03, 1.15), (0.032, 1.165), (0.062, 1.185), (0.075, 1.215),
                             (0.062, 1.245), (0.03, 1.262), (0.022, 1.28), (0.010, 1.34)], 8)
    def wear(co, n, slot, cur):
        r, g, b = cur
        # Rain leaves dust only on the lid, soot sits low between the blades.
        if slot == "camp_copper":
            deep = max(0.0, 1.0 - math.hypot(co.x, co.y) / 0.34) if co.z < HEAD - 0.06 else 0.0
            b = max(b, 1.5 * deep)
            r = max(r, 0.12 * max(0.0, n.z))
        return r, g, b

    p.paint_fn(wear)
    made = p.to_object()
    # Beaten copper is round; only true edges stay hard.
    made.data.shade_smooth()
    made.data.set_sharp_from_angle(angle=math.radians(38.0))
    return made


def main():
    out_dir, render_dir = pk.parse_out_dir(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, NAME + ".glb")
    pk.export_camp_glb(build(), path)
    pk.check_glb_color_attrs(path)
    if render_dir:
        pk.render_distances(path, render_dir, NAME, target=(0, 0, 0.68), size=1.5,
                            distances=(10.0, 2.2), extra_angle=(1.3, -1.6, 0.9), front_offset=0.5)


if __name__ == "__main__":
    main()
