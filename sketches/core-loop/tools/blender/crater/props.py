"""What stands in the very old hole besides the vent: the lamps at the ends of the ridge lines, the
lamps of the way home, the gate on the rim and the lunch tin.

One file to a piece, with one mesh to a material and no more than three. Meshes are named for the
World 1 surface set laid over them in game; "<piece>_glass" is lit by src/world/old_hole.gd.
Origin is where the piece meets the ground; +Y up in Godot.

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/crater/props.py -- [--out FOLDER]
"""

import math
import os
import random
import sys

from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
from common import Part

SETS = {"canal_timber": 0.0, "sluice_iron": 0.35, "dam_concrete": 0.0, "flat_paint": 0.0, "glass_glow": 0.0}
for _slot, _metal in SETS.items():
    common.SLOTS[_slot] = {"vc": True, "rough": 0.8, "metal": _metal}

IRON = (0.34, 0.29, 0.26)
RUSTED = (0.55, 0.28, 0.14)
STONE = (0.62, 0.57, 0.50)
WOOD = (0.95, 0.92, 0.86)
CORD = (0.14, 0.11, 0.09)
GLASS = (1.0, 0.80, 0.48)
ENAMEL = (0.34, 0.10, 0.07)
TINWARE = (0.62, 0.60, 0.55)
BARE_WOOD = (0.50, 0.34, 0.20)


def at(x, y, z):
    return Vector((x, -z, y))


def shade(rgb, f):
    return tuple(min(max(c * f, 0.0), 1.0) for c in rgb)


class Piece:
    def __init__(self, name):
        self.name = name
        self.parts = {}

    def __getitem__(self, slot):
        if slot not in self.parts:
            label = "glass" if slot == "glass_glow" else slot
            self.parts[slot] = Part("%s_%s" % (self.name, label))
        return self.parts[slot]

    def rod(self, slot, a, b, r, segs=8, colour=None, r2=None):
        self[slot].rod(slot, at(*a), at(*b), r, segs, color=colour, r2=r2)

    def beam(self, slot, a, b, w, h=None, colour=None, roll=0.0):
        self[slot].beam(slot, at(*a), at(*b), w, h, color=colour, roll=roll)

    def box(self, slot, size, loc, colour, rot=(0, 0, 0)):
        self[slot].box(slot, (size[0], size[2], size[1]), at(*loc), rot, color=colour)

    def stone(self, loc, scale, colour, rng):
        self["dam_concrete"].ico("dam_concrete", 1.0, 1, loc=at(*loc), scale=(scale[0], scale[2], scale[1]),
                                 rot=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), rng.uniform(0.0, 6.3)), color=colour)

    def write(self, folder, file):
        root = common.empty(self.name)
        for part in self.parts.values():
            part.to_object(parent=root)
        common.export(root, os.path.join(folder, file + ".glb"), recalc_closed=False)
        print(file, "triangles", common.tri_total(root))


def lantern(p, x, y, z, wide, tall, rng):
    """Glass in an iron cage: floor plate, four bent bars, a pitched cap with a ring on it."""
    w, h = wide * 0.5, tall * 0.5
    p.rod("glass_glow", (x, y - h * 0.86, z), (x, y - h * 0.2, z), w * 0.55, 10, GLASS, r2=w * 0.78)
    p.rod("glass_glow", (x, y - h * 0.2, z), (x, y + h * 0.82, z), w * 0.78, 10, GLASS, r2=w * 0.5)
    iron = shade(IRON, rng.uniform(0.85, 1.15))
    p.rod("sluice_iron", (x, y - h - 0.04, z), (x, y - h * 0.84, z), w * 0.85, 10, iron)
    for k in range(4):
        a = math.tau * (k + 0.5) / 4.0
        dx, dz = math.sin(a), math.cos(a)
        foot = (x + dx * w * 0.72, y - h * 0.9, z + dz * w * 0.72)
        belly = (x + dx * w, y, z + dz * w)
        head = (x + dx * w * 0.6, y + h * 0.9, z + dz * w * 0.6)
        p.rod("sluice_iron", foot, belly, wide * 0.035, 5, iron)
        p.rod("sluice_iron", belly, head, wide * 0.035, 5, iron)
    p.rod("sluice_iron", (x, y + h * 0.82, z), (x, y + h * 0.95, z), w * 0.72, 10, iron)
    p.rod("sluice_iron", (x, y + h * 0.95, z), (x, y + h * 1.4, z), w * 1.15, 10, shade(RUSTED, rng.uniform(0.7, 1.0)), r2=w * 0.16)
    p.rod("sluice_iron", (x, y + h * 1.4, z), (x, y + h * 1.62, z), w * 0.14, 6, iron)


def ridge_lamp(rng):
    """A survey lamp on a riveted iron mast, footed in concrete and stayed with three rods."""
    p = Piece("RidgeLamp")
    p.rod("dam_concrete", (0, -1.0, 0), (0, 0.45, 0), 0.86, 10, STONE, r2=0.68)
    p.rod("sluice_iron", (0, 0.45, 0), (0, 0.56, 0), 0.68, 10, IRON)
    for k in range(6):
        a = math.tau * k / 6.0
        p.rod("sluice_iron", (math.sin(a) * 0.34, 0.5, math.cos(a) * 0.34),
              (math.sin(a) * 0.34, 0.68, math.cos(a) * 0.34), 0.05, 6, RUSTED)
    p.rod("sluice_iron", (0, 0.5, 0), (0, 3.35, 0), 0.17, 10, shade(IRON, 1.1), r2=0.11)
    for y in (1.4, 2.6, 3.3):
        p.rod("sluice_iron", (0, y, 0), (0, y + 0.1, 0), 0.19, 10, RUSTED)
    for k in range(3):
        a = math.tau * (k + 0.2) / 3.0
        p.rod("sluice_iron", (math.sin(a) * 1.63, -1.0, math.cos(a) * 1.63), (0, 2.6, 0), 0.035, 5, CORD)
        p.stone((math.sin(a) * 1.16, 0.05, math.cos(a) * 1.16), (0.26, 0.2, 0.26), shade(STONE, 0.8), rng)
    p.rod("sluice_iron", (0, 3.35, 0), (0, 3.5, 0), 0.34, 10, IRON)
    lantern(p, 0.0, 4.1, 0.0, 1.0, 1.15, rng)
    for k in range(7):
        a = rng.uniform(0.0, math.tau)
        d = rng.uniform(0.75, 1.15)
        p.stone((math.sin(a) * d, 0.02, math.cos(a) * d), (rng.uniform(0.2, 0.42),) * 3, shade(STONE, rng.uniform(0.7, 1.05)), rng)
    return p


def way_lamp(rng):
    """A peeled post with an iron arm and a hurricane lantern hung under it."""
    p = Piece("WayLamp")
    p.rod("canal_timber", (0, -0.5, 0), (0.03, 2.95, -0.02), 0.19, 9, WOOD, r2=0.13)
    for y in (0.35, 2.5):
        p.rod("sluice_iron", (0, y, 0), (0, y + 0.12, 0), 0.2, 9, RUSTED)
    p.beam("sluice_iron", (0.0, 2.86, 0), (0.62, 2.86, 0), 0.07, 0.07, IRON)
    p.rod("sluice_iron", (0.08, 2.45, 0), (0.45, 2.84, 0), 0.03, 6, IRON)
    p.rod("sluice_iron", (0.58, 2.84, 0), (0.58, 2.68, 0), 0.015, 5, CORD)
    lantern(p, 0.58, 2.28, 0.0, 0.48, 0.55, rng)
    for k in range(5):
        a = math.tau * k / 5.0 + rng.uniform(-0.3, 0.3)
        p.beam("canal_timber", (math.sin(a) * 0.34, -0.5, math.cos(a) * 0.34),
               (math.sin(a) * 0.15, rng.uniform(0.18, 0.34), math.cos(a) * 0.15), 0.13, 0.1, shade(WOOD, rng.uniform(0.5, 0.75)))
    return p


def gate(rng):
    """Two masts off an old crane, a beam lashed across and a string of lanterns hung for supper."""
    p = Piece("Gate")
    for side in (-1.0, 1.0):
        x = side * 8.0
        p.rod("canal_timber", (x, -1.0, 0), (x - side * 0.08, 13.0, 0), 0.52, 12, shade(WOOD, 0.9), r2=0.36)
        # Cribbing packed round the foot of each mast.
        for k in range(4):
            y = -0.55 + k * 0.32
            for off in (-0.62, 0.62):
                tone = shade(WOOD, rng.uniform(0.55, 0.8))
                if k % 2 == 0:
                    p.beam("canal_timber", (x - 1.0, y, off), (x + 1.0, y, off), 0.3, 0.3, tone)
                else:
                    p.beam("canal_timber", (x + off, y, -1.0), (x + off, y, 1.0), 0.3, 0.3, tone)
        for y in (0.9, 6.4, 11.2, 12.6):
            p.rod("sluice_iron", (x, y, 0), (x, y + 0.2, 0), 0.55 - y * 0.012, 12, shade(RUSTED, rng.uniform(0.7, 1.0)))
        p.beam("canal_timber", (x, 9.5, 0), (x - side * 2.3, 11.55, 0), 0.34, 0.34, shade(WOOD, 0.85))
        p.rod("sluice_iron", (x, 12.7, 0), (x + side * 4.6, -0.3, 3.4), 0.04, 5, CORD)
        p.rod("sluice_iron", (x, 12.7, 0), (x + side * 4.6, -0.3, -3.4), 0.04, 5, CORD)
        lantern(p, x, 13.55, 0.0, 1.3, 1.35, rng)
    p.beam("canal_timber", (-8.9, 11.72, 0), (8.9, 11.6, 0), 0.62, 0.55, WOOD)
    for side in (-1.0, 1.0):
        for k in range(5):
            x = side * 8.0 + (k - 2) * 0.13
            p.rod("sluice_iron", (x - 0.3, 11.2, 0.42), (x + 0.3, 12.2, -0.42), 0.05, 5, (0.45, 0.36, 0.22))

    def sag(t):
        return (-7.7 + 15.4 * t, 11.0 - 2.3 * (1.0 - (2.0 * t - 1.0) ** 2), 0.0)

    for k in range(24):
        p.rod("sluice_iron", sag(k / 24.0), sag((k + 1) / 24.0), 0.045, 5, CORD)
    for k in range(9):
        x, y, z = sag((k + 1) / 10.0)
        p.rod("sluice_iron", (x, y, z), (x, y - 0.28, z), 0.02, 5, CORD)
        lantern(p, x, y - 0.68, z, rng.uniform(0.5, 0.62), rng.uniform(0.6, 0.75), rng)
    return p


def rounded(w, d, r, steps=4):
    out = []
    for cx, cz, a0 in ((w - r, d - r, 0.0), (-w + r, d - r, 0.5), (-w + r, -d + r, 1.0), (w - r, -d + r, 1.5)):
        for k in range(steps + 1):
            a = math.pi * (a0 + 0.5 * k / steps)
            out.append((cx + r * math.cos(a), cz + r * math.sin(a)))
    return out


def shell(p, slot, colour, w, d, y0, y1, wall, hinge=None):
    """A wall round a rounded rectangle. With hinge (y, z, angle) it swings about that line."""
    def place(x, y, z):
        if hinge is None:
            return at(x, y, z)
        hy, hz, turn = hinge
        dy, dz = y - hy, z - hz
        c, s = math.cos(turn), math.sin(turn)
        return at(x, hy + dy * c - dz * s, hz + dy * s + dz * c)

    part = p[slot]
    rows = [[part.bm.verts.new(place(x, y, z)) for x, z in rounded(w - inset, d - inset, max(0.05, 0.26 - inset))]
            for y, inset in ((y0, wall), (y0, 0.0), (y1, 0.0), (y1, wall))]
    n = len(rows[0])
    faces = []
    for i in range(n):
        j = (i + 1) % n
        for a, b in ((0, 1), (1, 2), (2, 3), (3, 0)):
            faces.append(part.bm.faces.new((rows[a][i], rows[b][i], rows[b][j], rows[a][j])))
    part.paint(faces, slot, colour)
    # The closed end, seen from both sides: a tin's floor, or the top of its lid.
    end = y0 + wall * 0.6 if hinge is None else y1 - wall * 0.6
    ring = [place(x, end, z) for x, z in rounded(w - wall * 0.5, d - wall * 0.5, max(0.05, 0.26 - wall * 0.5))]
    for way, tone in ((ring, TINWARE), (ring[::-1], colour)):
        part.paint([part.bm.faces.new([part.bm.verts.new(v) for v in way])], slot, shade(tone, 0.55))
    return place


def tin(rng):
    """A workman's enamel lunch tin, open and empty."""
    p = Piece("Tin")
    w, d, tall = 1.2, 0.7, 0.9
    shell(p, "flat_paint", ENAMEL, w, d, 0.0, tall, 0.07)
    shell(p, "sluice_iron", TINWARE, w + 0.02, d + 0.02, tall - 0.05, tall + 0.03, 0.1)
    for x in (-0.55, 0.0, 0.55):
        p.beam("flat_paint", (x, 0.12, d), (x, tall - 0.16, d), 0.09, 0.03, shade(ENAMEL, 1.2))
    hinge = (tall + 0.03, -d, math.radians(-108.0))
    shell(p, "flat_paint", shade(ENAMEL, 0.92), w + 0.01, d + 0.01, tall + 0.04, tall + 0.36, 0.07, hinge)
    for x in (-0.7, 0.7):
        p.rod("sluice_iron", (x - 0.16, tall + 0.02, -d - 0.03), (x + 0.16, tall + 0.02, -d - 0.03), 0.07, 8, RUSTED)
    p.box("sluice_iron", (0.26, 0.22, 0.05), (0.0, tall - 0.14, d + 0.03), TINWARE)
    # Carrying handle, fallen forward.
    for a, b in (((-0.75, tall * 0.7, d + 0.04), (-0.55, 0.14, d + 0.5)), ((0.75, tall * 0.7, d + 0.04), (0.55, 0.14, d + 0.5)),
                 ((-0.55, 0.14, d + 0.5), (0.55, 0.14, d + 0.5))):
        p.rod("sluice_iron", a, b, 0.045, 7, IRON)
    p.rod("sluice_iron", (-0.28, 0.14, d + 0.5), (0.28, 0.14, d + 0.5), 0.09, 8, BARE_WOOD)
    for x in (-w + 0.08, w - 0.08):
        for z in (-d + 0.1, d - 0.1):
            p.box("flat_paint", (0.07, 0.12, 0.05), (x * 0.98, tall * rng.uniform(0.15, 0.8), z * 1.04), shade(RUSTED, 0.7))
    return p


def main():
    rng = random.Random(1122)
    folder = common.args()["out"] or os.path.join(common.MODELS, "crater")
    for file, build in (("ridge_lamp", ridge_lamp), ("way_lamp", way_lamp), ("gate", gate), ("lunch_tin", tin)):
        common.reset()
        build(rng).write(folder, file)


main()
