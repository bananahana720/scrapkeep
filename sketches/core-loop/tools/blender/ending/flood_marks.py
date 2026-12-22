"""A cut-away section of the intake housing, for the World 1 ending picture: poured concrete in an
iron frame with the old high waters crusted on its face, this year's still wet above them, a depth
staff, and a work glove hung palm to the wall across the gap between the two.

Meshes are named for the World 1 surface sets laid over them. Origin is the middle of the foot;
the face looks along -Z in Godot.

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ending/flood_marks.py -- [--out PATH]
"""

import math
import os
import random
import sys

from mathutils import Vector, noise

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
from common import Part

common.reset()
for _slot, _metal in (("dam_concrete", 0.0), ("sluice_iron", 0.35), ("flat_paint", 0.0)):
    common.SLOTS[_slot] = {"vc": True, "rough": 0.85, "metal": _metal}

CONCRETE = (0.74, 0.69, 0.61)
SILT = (0.40, 0.27, 0.16)
CRUST = (0.95, 0.89, 0.72)
WET = (0.17, 0.19, 0.17)
IRON = (0.42, 0.36, 0.32)
RUSTED = (0.55, 0.28, 0.14)
STAFF = (0.90, 0.86, 0.72)
INK = (0.09, 0.08, 0.07)
LEATHER = (0.78, 0.36, 0.09)
CUFF = (0.33, 0.21, 0.12)

HALF_W, TALL, FACE = 2.7, 5.0, -0.32
# Old high waters, then the top of this year's wet, one hand above them.
OLD = (1.15, 1.55, 1.85)
THIS_YEAR = 2.85


def at(x, y, z):
    return Vector((x, -z, y))


def mix(a, b, t):
    t = min(max(t, 0.0), 1.0)
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def shade(rgb, f):
    return tuple(min(max(c * f, 0.0), 1.0) for c in rgb)


def wob(x, y, scale):
    return noise.noise(Vector((x * scale, y * scale, 0.37)))


def stain(x, y, rng_tone):
    """The colour of the face at (x, y)."""
    base = shade(CONCRETE, 1.0 + 0.1 * wob(x, y, 1.3) + 0.06 * wob(x, y, 4.0))
    # Each pour took its own tone, with a dark lift line between.
    lift = int(y / 1.02)
    base = shade(base, rng_tone[lift % len(rng_tone)])
    if abs((y + 0.02 * wob(x, y, 2.0)) % 1.02) < 0.025:
        base = shade(base, 0.6)
    silt = 1.0 - min(max((y - 0.85 - 0.14 * wob(x, 0.0, 1.7)) / 0.18, 0.0), 1.0)
    base = mix(base, SILT, 0.75 * silt)
    ragged = 0.05 * wob(x, 0.0, 2.6) + 0.025 * wob(x, 0.0, 9.0)
    for k, line in enumerate(OLD):
        d = y - line - ragged * (1.0 + 0.3 * k)
        if -0.045 < d < 0.035:
            base = mix(base, CRUST, 0.92)
        elif -0.24 < d <= -0.045:
            base = mix(base, SILT, 0.35 * (1.0 + d / 0.24))
    top = THIS_YEAR + 0.04 * wob(x, 0.0, 3.1)
    if 1.9 + 0.08 * wob(x, 0.0, 2.2) < y < top:
        base = mix(base, WET, 0.8 if y < top - 0.07 else 0.95)
    # Runs below the wet edge and under the bolts.
    run = max(0.0, wob(x, 0.0, 6.5) - 0.12)
    if y < top:
        base = mix(base, WET, run * (1.0 - min(1.0, (top - y) / 2.2)) * 1.6)
    for side in (-2.3, 2.3):
        d = abs(x - side - 0.06 * wob(x, y, 3.0))
        if d < 0.16:
            base = mix(base, RUSTED, (1.0 - d / 0.16) * min(1.0, max(0.0, (4.6 - y) / 2.0)) * (0.35 + 0.65 * max(0.0, wob(side, y, 1.9) + 0.3)))
    return base


def face_grid(part, rng):
    tones = [rng.uniform(0.9, 1.08) for _ in range(6)]
    across, up = 62, 82
    verts = []
    for j in range(up + 1):
        y = TALL * j / up
        row = []
        for i in range(across + 1):
            x = -HALF_W + 2.0 * HALF_W * i / across
            pit = 0.012 * max(0.0, wob(x, y, 5.0) - 0.1) + 0.006 * wob(x, y, 13.0)
            groove = 0.03 if abs(y % 1.02) < 0.03 else 0.0
            row.append(part.bm.verts.new(at(x, y, FACE + pit + groove)))
        verts.append(row)
    layer = part.col
    part._slot("dam_concrete")
    index = part.slots.index("dam_concrete")
    for j in range(up):
        for i in range(across):
            quad = (verts[j][i], verts[j][i + 1], verts[j + 1][i + 1], verts[j + 1][i])
            f = part.bm.faces.new(quad[::-1])
            f.material_index = index
            for loop in f.loops:
                p = loop.vert.co
                c = common.rgba(stain(p.x, p.z, tones))
                loop[layer] = (*c[:3], 1.0)


def box(part, slot, size, loc, colour):
    part.box(slot, (size[0], size[2], size[1]), at(*loc), color=colour)


def rod(part, slot, a, b, r, colour, segs=8, r2=None):
    part.rod(slot, at(*a), at(*b), r, segs, color=colour, r2=r2)


def frame(iron, rng):
    for x in (-2.92, 2.92):
        # A channel section post: web and two flanges.
        box(iron, "sluice_iron", (0.3, 5.5, 0.5), (x, 2.75, 0.02), shade(IRON, 0.9))
        for z in (-0.3, 0.34):
            box(iron, "sluice_iron", (0.46, 5.5, 0.09), (x, 2.75, z), IRON)
        for k in range(14):
            y = 0.35 + k * 0.38
            for dx in (-0.13, 0.13):
                rod(iron, "sluice_iron", (x + dx, y, -0.33), (x + dx, y, -0.39), 0.034, shade(RUSTED, rng.uniform(0.7, 1.2)), 6)
    box(iron, "sluice_iron", (6.4, 0.3, 0.5), (0, 5.32, 0.02), shade(IRON, 0.9))
    for y in (5.13, 5.51):
        box(iron, "sluice_iron", (6.5, 0.09, 0.82), (0, y, 0.02), IRON)
    for k in range(17):
        rod(iron, "sluice_iron", (-3.0 + k * 0.375, 5.51, -0.4), (-3.0 + k * 0.375, 5.6, -0.4), 0.04, shade(RUSTED, rng.uniform(0.7, 1.2)), 6)
    for x in (-2.3, 2.3):
        rod(iron, "sluice_iron", (x, 4.6, -0.3), (x, 4.6, -0.45), 0.11, RUSTED, 10)
        rod(iron, "sluice_iron", (x, 4.6, -0.45), (x, 4.6, -0.49), 0.055, shade(RUSTED, 0.7), 6)


def footing(concrete, rng):
    box(concrete, "dam_concrete", (6.7, 0.3, 1.3), (0, 0.13, 0.05), shade(CONCRETE, 0.86))
    box(concrete, "dam_concrete", (6.2, 4.95, 0.45), (0, 2.5, 0.02), shade(CONCRETE, 0.8))
    for k in range(26):
        x = rng.uniform(-3.4, 3.4)
        z = rng.uniform(-1.05, -0.62)
        s = rng.uniform(0.05, 0.17)
        concrete.ico("dam_concrete", s, 1, loc=at(x, s * 0.4, z), scale=(1.0, rng.uniform(0.7, 1.4), 0.6),
                     rot=(rng.uniform(-0.3, 0.3), 0.0, rng.uniform(0.0, 6.0)), color=shade(SILT, rng.uniform(0.9, 1.6)))


def staff(paint, iron):
    box(paint, "flat_paint", (0.42, 3.7, 0.07), (-1.95, 2.3, -0.36), STAFF)
    for k in range(36):
        y = 0.55 + k * 0.1
        long = 0.3 if k % 10 == 0 else 0.2 if k % 5 == 0 else 0.11
        box(paint, "flat_paint", (long, 0.028, 0.012), (-2.14 + long * 0.5, y, -0.4), INK)
    for y in (0.62, 2.3, 3.98):
        for x in (-2.14, -1.76):
            rod(iron, "sluice_iron", (x, y, -0.38), (x, y, -0.43), 0.026, RUSTED, 6)


def glove(paint, iron):
    """Palm to the wall, fingers down, hung by its cuff on a bent peg."""
    cx, z = 1.2, -0.46
    rod(iron, "sluice_iron", (cx, 3.72, -0.3), (cx, 3.72, -0.62), 0.04, shade(IRON, 1.1))
    rod(iron, "sluice_iron", (cx, 3.72, -0.62), (cx, 3.82, -0.66), 0.04, shade(IRON, 1.1))

    def seg(a, b, r0, r1, tone=1.0):
        rod(paint, "flat_paint", a, b, r0, shade(LEATHER, tone), 12, r1)
        paint.uv("flat_paint", r1, 10, 6, loc=at(*b), color=shade(LEATHER, tone * 0.94))

    # Cuff, wrist and the hanging loop.
    rod(iron, "sluice_iron", (cx - 0.02, 3.72, -0.5), (cx, 3.5, z), 0.016, CUFF)
    paint.cyl("flat_paint", 0.2, 0.25, 0.3, 14, loc=at(cx, 3.35, z), color=CUFF)
    paint.cyl("flat_paint", 0.212, 0.212, 0.05, 14, loc=at(cx, 3.21, z), color=shade(CUFF, 0.6))
    # The palm: a flattened swell, broader at the knuckles.
    for y, w, d in ((3.12, 0.19, 0.11), (2.98, 0.24, 0.12), (2.84, 0.27, 0.11), (2.76, 0.26, 0.09)):
        paint.uv("flat_paint", 1.0, 16, 8, loc=at(cx, y, z), scale=(w, d, 0.12), color=shade(LEATHER, 0.96 + 0.1 * (y - 2.9)))
    for k, (dx, long) in enumerate(((-0.18, 0.34), (-0.06, 0.42), (0.065, 0.4), (0.18, 0.3))):
        top = (cx + dx, 2.78, z)
        knuckle = (cx + dx * 1.12, 2.78 - long * 0.55, z - 0.012 * k)
        tip = (cx + dx * 1.18, 2.78 - long, z + 0.02)
        seg(top, knuckle, 0.066, 0.058, 1.0 - 0.04 * (k % 2))
        seg(knuckle, tip, 0.058, 0.05, 0.92)
        rod(iron, "sluice_iron", (top[0], 2.77, z - 0.065), (knuckle[0], knuckle[1] + 0.02, z - 0.06), 0.006, CUFF, 4)
    seg((cx - 0.2, 2.98, z), (cx - 0.38, 2.84, z - 0.01), 0.09, 0.066)
    seg((cx - 0.38, 2.84, z - 0.01), (cx - 0.43, 2.66, z), 0.066, 0.052, 0.92)
    # A patch stitched on the back.
    paint.box("flat_paint", (0.24, 0.02, 0.2), at(cx + 0.03, 2.93, z - 0.115), (0, 0.18, 0), color=shade(CUFF, 1.3))


def main():
    rng = random.Random(1122)
    root = common.empty("FloodMarksModel")
    concrete, iron, paint = Part("dam_concrete"), Part("sluice_iron"), Part("flat_paint")
    face_grid(concrete, rng)
    footing(concrete, rng)
    frame(iron, rng)
    staff(paint, iron)
    glove(paint, iron)
    for part in (concrete, iron, paint):
        part.to_object(parent=root)
    out = common.args()["out"] or os.path.join(common.MODELS, "ending", "flood_marks.glb")
    common.export(root, out, recalc_closed=False)
    print("triangles", common.tri_total(root))


main()
