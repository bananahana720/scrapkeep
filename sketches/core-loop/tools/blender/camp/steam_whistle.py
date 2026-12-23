"""Small brass steam whistle: a bell with three mouths over a cup, on a valve with a lever and a pull ring.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/camp/steam_whistle.py -- [--out-dir DIR] [--render DIR]

Metres, 1.10 high. It hangs from the eye at its top. The bell has a dent beside one mouth, so it is a little flat.
The large whistle on the pump of the Flume is the same family: mouths round a neck, a plug in the middle.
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

NAME = "steam_whistle"
SEGS = 18
LIP = 0.545
# One mouth of the bell from its middle to its side: degrees, and how high the edge stands there. Two points lie close
# together where the side goes straight up. The last ones are the plain edge up to the next mouth.
MOUTH = [(0.0, 0.135), (13.0, 0.122), (22.0, 0.088), (23.5, 0.0), (42.0, 0.0)]
# Where the bell was hit, and how deep.
DENT_AT, DENT_Z, DENT = math.radians(-62.0), 0.77, 0.048


def _bell_angles():
    """Round the bell: (angle, how high its lower edge stands there)."""
    out = []
    for m in range(3):
        side = [(-a, z) for a, z in reversed(MOUTH[1:])] + MOUTH + [(60.0, 0.0)]
        out += [(math.radians(120.0 * m + a), z) for a, z in side]
    return out


def _lathe(p, slot, outline, segs, rgb=(0.0, 0.0, 0.0), shape=None):
    """A closed turned piece from (radius, height) pairs. `segs` is a count or a list of angles, `shape(k, a, r, z)` may
    move a point."""
    angles = segs if isinstance(segs, list) else [2.0 * math.pi * k / segs for k in range(segs)]
    segs = len(angles)
    rings = []
    for r, z in outline:
        ring = []
        for k in range(segs):
            a = angles[k]
            rr, zz = shape(k, a, r, z) if shape else (r, z)
            ring.append(p.bm.verts.new((rr * math.cos(a), rr * math.sin(a), zz)))
        rings.append(ring)
    faces = [p.bm.faces.new(list(reversed(rings[0]))), p.bm.faces.new(rings[-1])]
    for a, b in zip(rings, rings[1:]):
        for k in range(segs):
            m = (k + 1) % segs
            faces.append(p.bm.faces.new((a[k], a[m], b[m], b[k])))
    return p.paint(faces, slot, rgb)


def _bell_shape(k, a, r, z):
    """Three arched mouths in the lower edge, and the dent."""
    if z < LIP + 0.01:
        z += _bell_angles()[k][1]
    away = (a - DENT_AT + math.pi) % (2.0 * math.pi) - math.pi
    r -= DENT * math.exp(-(away / 0.36) ** 2 - ((z - DENT_Z) / 0.075) ** 2) * (1.0 if r > 0.1 else 0.0)
    return r, z


def build():
    pk.reset_scene()
    p = pk.CampPart(NAME)
    # The foot it was once bolted down by, with one bolt still in it.
    _lathe(p, "camp_iron", [(0.150, 0.0), (0.155, 0.008), (0.155, 0.038), (0.145, 0.046), (0.075, 0.050)], 12, (0.15, 0.0, 0.3))
    for k in range(3):
        a = 2.0 * math.pi * k / 3 + 0.5
        at = Vector((0.118 * math.cos(a), 0.118 * math.sin(a), 0.042))
        p.rod("camp_iron", at, at + Vector((0, 0, 0.034 if k else 0.012)), 0.020, segs=6)
    # The valve: a round body, a collar, a bonnet to the side and the stem up to the cup.
    _lathe(p, "camp_brass", [(0.058, 0.046), (0.062, 0.09), (0.098, 0.115), (0.112, 0.155), (0.098, 0.195), (0.060, 0.220), (0.052, 0.27)], 12)
    p.cyl("camp_brass", 0.082, 0.082, 0.052, segs=6, loc=(0, 0, 0.292))
    _lathe(p, "camp_brass", [(0.050, 0.315), (0.056, 0.345), (0.12, 0.385), (0.178, 0.43), (0.190, 0.460), (0.190, 0.488), (0.168, 0.478)], SEGS)
    # The plug that leaves only a narrow slot for the steam.
    _lathe(p, "camp_iron", [(0.150, 0.470), (0.150, 0.500), (0.135, 0.508)], 12, (0.0, 0.0, 0.5))
    # The bell, hollow: up its outside, over the dome.
    _lathe(p, "camp_brass", [(0.150, 0.92), (0.162, 0.77), (0.162, LIP), (0.188, LIP), (0.188, 0.71), (0.188, 0.77), (0.188, 0.83),
                             (0.188, 0.885), (0.202, 0.892), (0.202, 0.914), (0.172, 0.948), (0.120, 0.976), (0.055, 0.988)], [a for a, _ in _bell_angles()], shape=_bell_shape)
    # The rod through it all, a nut on the dome and the eye it hangs from.
    p.rod("camp_iron", (0, 0, 0.50), (0, 0, 0.94), 0.020, segs=8, rgb=(0.0, 0.0, 0.4))
    p.cyl("camp_iron", 0.050, 0.046, 0.034, segs=6, loc=(0, 0, 1.002))
    p.ring("camp_iron", 0.024, 0.044, 0.020, segs=10, loc=(0, 0, 1.056), rot=(math.radians(90.0), 0, 0))
    # The lever: a bonnet, a fork, a long arm, and the ring somebody pulled.
    p.rod("camp_brass", (0.08, 0, 0.155), (0.165, 0, 0.155), 0.044, segs=10)
    p.rod("camp_iron", (0.155, 0, 0.155), (0.195, 0, 0.155), 0.028, segs=6)
    p.beam("camp_iron", (0.182, 0, 0.13), (0.215, 0, 0.315), 0.022, 0.040)
    p.beam("camp_iron", (0.205, 0, 0.305), (0.385, 0, 0.365), 0.024, 0.036)
    p.rod("camp_iron", (0.205, -0.03, 0.305), (0.205, 0.03, 0.305), 0.018, segs=8)
    for k in range(3):
        p.ring("camp_iron", 0.013, 0.024, 0.010, segs=6, loc=(0.375, 0, 0.332 - 0.037 * k), rot=(math.radians(90.0), 0, math.radians(90.0 * (k % 2))))
    p.ring("camp_brass", 0.040, 0.056, 0.015, segs=14, loc=(0.375, 0, 0.180), rot=(math.radians(90.0), 0, 0))

    def wear(co, n, slot, cur):
        r, g, b = cur
        # Soot stays round the mouths and in the bell, dust on what looks up.
        if slot == "camp_brass" and 0.40 < co.z < 0.92:
            inside = math.hypot(co.x, co.y) < 0.172
            b = max(b, 0.75 if inside else 0.55 * math.exp(-((co.z - 0.60) / 0.09) ** 2))
        return max(r, 0.14 * max(0.0, n.z)), g, b

    p.paint_fn(wear)
    made = p.to_object()
    made.data.shade_smooth()
    made.data.set_sharp_from_angle(angle=math.radians(36.0))
    made.data.calc_loop_triangles()
    print("whistle tris", len(made.data.loop_triangles))
    return made


def main():
    out_dir, render_dir = pk.parse_out_dir(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, NAME + ".glb")
    pk.export_camp_glb(build(), path)
    pk.check_glb_color_attrs(path)
    if render_dir:
        pk.render_distances(path, render_dir, NAME, target=(0, 0, 0.55), size=1.2,
                            distances=(10.0, 2.0), extra_angle=(1.2, -1.4, 0.75), front_offset=0.45)


if __name__ == "__main__":
    main()
