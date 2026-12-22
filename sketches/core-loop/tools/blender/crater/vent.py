"""The vent at the bottom of the very old hole: an old spillway throat cut into the slope.

A broken concrete apron, a bolted cast iron collar, a bell mouth that turns down into an iron
lined shaft, what is left of the grate, and (vent_debris.glb) what was torn off and thrown. Origin is the ground at the vent's middle; +Y up in
Godot. Everything that meets the ground follows the slope of src/world/old_hole_shape.gd.

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/crater/vent.py -- [--out PATH]
"""

import math
import os
import random
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
from common import Part

common.reset()
# Named for the World 1 surface sets the game lays over them (spillway_scenery.gd).
for _slot, _metal in (("dam_concrete", 0.0), ("sluice_iron", 0.35), ("penstock_iron", 0.4)):
    common.SLOTS[_slot] = {"vc": True, "rough": 0.85, "metal": _metal}

# Mirrors src/world/old_hole_shape.gd; tests/crater_test.gd holds the two together.
RIM_R, SLOPE, ROUND_R = 110.0, 0.58, 18.0
FLOOR_Y = -SLOPE * (RIM_R - ROUND_R * 0.5)
VENT_AT = (0.0, 22.0)

MOUTH_R = 7.6
COLLAR_R = 9.2
APRON_R = 11.6
THROAT_R = 4.9
DEPTH = 26.0


def smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def ground(x, z):
    r = math.hypot(x, z)
    y = FLOOR_Y + (SLOPE * r * r / (2.0 * ROUND_R) if r < ROUND_R else SLOPE * (r - ROUND_R * 0.5))
    if r < 16.0:
        return y
    crest = max(0.0, -math.cos(4.0 * math.atan2(x, z)))
    return y + 7.0 * crest * crest * smooth(16.0, 46.0, r) * (1.0 - smooth(84.0, 108.0, r))


BASE = ground(*VENT_AT)


def lie(x, z):
    """Height of the ground at a point about the vent's middle, in the vent's own frame."""
    return ground(VENT_AT[0] + x, VENT_AT[1] + z) - BASE


def polar(r, a):
    return r * math.sin(a), r * math.cos(a)


def to_blender(x, y, z):
    return Vector((x, -z, y))


def shade(rgb, f):
    return tuple(min(max(c * f, 0.0), 1.0) for c in rgb)


CONCRETE = (0.66, 0.62, 0.55)
STAINED = (0.40, 0.36, 0.30)
MINERAL = (0.86, 0.84, 0.78)
RUSTED = (0.52, 0.27, 0.15)
IRON = (0.40, 0.33, 0.29)
BARE = (0.62, 0.54, 0.45)
SOOT = (0.16, 0.13, 0.12)


def face(part, slot, points, color):
    verts = [part.bm.verts.new(to_blender(*p)) for p in points]
    f = part.bm.faces.new(verts)
    part.paint([f], slot, color)
    return f


def band(part, slot, profile, a0, a1, steps, colour_at):
    """A closed solid swept round the vent from angle a0 to a1. profile is a loop of
    (radius, height over the ground), clockwise seen with radius right and height up."""
    rows = []
    for k in range(steps + 1):
        a = a0 + (a1 - a0) * k / steps
        row = []
        for r, lift in profile:
            x, z = polar(r, a)
            row.append(part.bm.verts.new(to_blender(x, lie(x, z) + lift, z)))
        rows.append(row)
    n = len(profile)
    for k in range(steps):
        am = a0 + (a1 - a0) * (k + 0.5) / steps
        for i in range(n):
            j = (i + 1) % n
            f = part.bm.faces.new((rows[k][i], rows[k][j], rows[k + 1][j], rows[k + 1][i]))
            part.paint([f], slot, colour_at(am, i))
    for row, flip in ((rows[0], True), (rows[-1], False)):
        f = part.bm.faces.new(list(reversed(row)) if flip else row)
        part.paint([f], slot, colour_at(a0, 0))


def apron(p, rng):
    """Poured slabs round the collar, cracked apart and chipped at their outer edge."""
    count = 13
    for k in range(count):
        a0 = math.tau * k / count + 0.012 + rng.uniform(-0.04, 0.04)
        a1 = math.tau * (k + 1) / count - 0.012 + rng.uniform(-0.04, 0.04)
        outer = APRON_R + rng.uniform(-0.9, 0.5)
        lift = 0.16 + rng.uniform(-0.05, 0.08)
        tone = rng.uniform(0.86, 1.1)
        profile = [(COLLAR_R - 0.25, -0.45), (COLLAR_R - 0.25, lift), (outer - 0.3, lift + rng.uniform(-0.04, 0.04)),
                   (outer, lift - 0.14), (outer + 0.12, -0.45)]

        def colour(a, i, tone=tone):
            damp = 0.5 + 0.5 * math.sin(a * 5.0 + 1.7)
            base = shade(CONCRETE, tone)
            if i == 1:
                return tuple(base[c] * (1.0 - 0.35 * damp) + STAINED[c] * 0.35 * damp for c in range(3))
            return shade(base, 0.82)

        band(p, "dam_concrete", profile, a0, a1, 5, colour)


def collar(p, rng):
    """Cast segments bolted to the concrete, with a flange at every joint."""
    count = 18
    for k in range(count):
        a0 = math.tau * k / count + 0.006
        a1 = math.tau * (k + 1) / count - 0.006
        tone = rng.uniform(0.82, 1.16)
        rust = rng.uniform(0.0, 0.7)
        body = tuple(IRON[c] * (1.0 - rust) + RUSTED[c] * rust for c in range(3))

        def colour(a, i, tone=tone, body=body):
            if i == 2:
                return shade(BARE, tone * 0.92)
            return shade(body, tone)

        profile = [(MOUTH_R - 0.05, -0.5), (MOUTH_R - 0.05, 0.34), (MOUTH_R + 0.30, 0.55),
                   (COLLAR_R - 0.22, 0.52), (COLLAR_R, 0.30), (COLLAR_R, -0.3)]
        band(p, "penstock_iron", profile, a0, a1, 4, colour)
        flange = [(MOUTH_R + 0.25, 0.4), (MOUTH_R + 0.25, 0.72), (COLLAR_R - 0.2, 0.69), (COLLAR_R - 0.2, 0.4)]
        band(p, "penstock_iron", flange, a0, a0 + 0.02, 1, lambda a, i: shade(body, 1.05))
        for t in (0.2, 0.5, 0.8):
            a = a0 + (a1 - a0) * t
            for r in (MOUTH_R + 0.55, COLLAR_R - 0.42):
                x, z = polar(r, a)
                y = lie(x, z) + 0.53
                p.rod("penstock_iron", to_blender(x, y - 0.05, z), to_blender(x, y + 0.13, z), 0.13, 6,
                      color=shade(RUSTED, rng.uniform(0.8, 1.2)))


def lip(a):
    x, z = polar(MOUTH_R, a)
    return lie(x, z) + 0.34


def shaft_at(a, t):
    """Radius and height of the throat at angle a, t from the lip (0) to the foot (1)."""
    bell = max(0.0, 1.0 - t / 0.24)
    r = THROAT_R + (MOUTH_R - 0.05 - THROAT_R) * bell * bell
    top = lip(a)
    bottom = -DEPTH
    return r, top + (bottom - top) * t


def throat(concrete, cast, rng):
    around = 72
    cuts = [0.0, 0.015, 0.035, 0.06, 0.09, 0.12, 0.16, 0.2, 0.24]
    liner_from = 0.24
    rings = 7
    for k in range(rings):
        t0 = liner_from + (1.0 - liner_from) * k / rings
        t1 = liner_from + (1.0 - liner_from) * (k + 1) / rings
        cuts += [t0 + (t1 - t0) * f for f in (0.45, 0.9, 0.93, 0.97, 1.0)]
    cuts = sorted(set(round(c, 5) for c in cuts))
    streak = [rng.uniform(0.0, 1.0) for _ in range(around)]
    soft = [(streak[i - 1] + 2.0 * streak[i] + streak[(i + 1) % around]) / 4.0 for i in range(around)]
    for n in range(len(cuts) - 1):
        t0, t1 = cuts[n], cuts[n + 1]
        iron = t0 >= liner_from - 1e-6
        for i in range(around):
            a0 = math.tau * i / around
            a1 = math.tau * (i + 1) / around
            pts = []
            for a, t in ((a0, t0), (a0, t1), (a1, t1), (a1, t0)):
                r, y = shaft_at(a, t)
                if iron:
                    seg = ((t - liner_from) / (1.0 - liner_from) * rings) % 1.0
                    if 0.905 <= seg <= 0.975:
                        r -= 0.22
                x, z = polar(r, a)
                pts.append((x, y, z))
            # Daylight gives out a little way down.
            deep = smooth(0.02, 0.5, (t0 + t1) * 0.5)
            run = soft[i] * smooth(0.02, 0.2, (t0 + t1) * 0.5)
            if iron:
                base = tuple(IRON[c] * (1.0 - run * 0.8) + RUSTED[c] * run * 0.8 for c in range(3))
                colour = shade(base, 1.0 - 0.86 * deep)
            else:
                base = tuple(CONCRETE[c] * (1.0 - run * 0.75) + STAINED[c] * run * 0.75 for c in range(3))
                if t0 < 0.05 and streak[i] > 0.55:
                    base = MINERAL
                colour = shade(base, (0.9 if (n % 2 == 0) else 0.8) * (1.0 - 0.82 * deep))
            # Seen from inside the shaft.
            face(cast if iron else concrete, "penstock_iron" if iron else "dam_concrete", pts[::-1], colour)


def bar(part, a, b, r, color):
    part.rod("sluice_iron", to_blender(*a), to_blender(*b), r, 8, color=color)


def grate(p, rng):
    """What is left across the mouth: stubs still in the collar, bent the way the throws went."""
    for k in range(-6, 7):
        off = k * 1.15
        half = math.sqrt(max(0.0, (MOUTH_R - 0.1) ** 2 - off * off))
        if half < 1.2:
            continue
        for side in (-1.0, 1.0):
            if rng.random() < 0.3:
                continue
            start = (off, 0.0, side * half)
            y0 = lie(start[0], start[2]) - 0.1
            reach = min(rng.uniform(0.5, 2.6), half - 0.3)
            if abs(k) >= 4:
                reach = min(reach * 1.4, half - 0.3)
            elbow = (off + rng.uniform(-0.1, 0.1), y0 - rng.uniform(0.0, 0.25), side * (half - reach * 0.6))
            tip = (off + rng.uniform(-0.4, 0.4), elbow[1] + rng.uniform(-0.2, 1.0), side * (half - reach))
            colour = shade(RUSTED, rng.uniform(0.6, 1.0))
            bar(p, (start[0], y0, start[2]), elbow, 0.17, colour)
            bar(p, elbow, tip, 0.15, shade(SOOT, rng.uniform(1.0, 1.6)))


def lattice(part, centre, turn, tilt, wide, long, rng):
    """One torn off section of grate lying on the ground, each bar following it."""
    cx, cz = centre
    c, s = math.cos(turn), math.sin(turn)

    def at(u, v, up=0.0):
        x = cx + u * c - v * s
        z = cz + u * s + v * c
        return (x, lie(x, z) + 0.34 + up + u * tilt, z)

    colour = shade(RUSTED, rng.uniform(0.7, 1.0))
    for i in range(int(wide / 0.9) + 1):
        u = -wide / 2 + i * 0.9 + rng.uniform(-0.12, 0.12)
        if rng.random() < 0.18:
            continue
        cut0 = -long / 2 - rng.uniform(-1.1, 0.8)
        cut1 = long / 2 + rng.uniform(-1.1, 0.8)
        # Torn ends curl up or splay sideways.
        bend0 = at(u + rng.uniform(-0.45, 0.45), cut0, rng.uniform(-0.1, 0.9 if rng.random() < 0.3 else 0.15))
        bend1 = at(u + rng.uniform(-0.45, 0.45), cut1, rng.uniform(-0.1, 0.9 if rng.random() < 0.3 else 0.15))
        tone = shade(colour, rng.uniform(0.75, 1.15))
        bar(part, bend0, at(u, cut0 * 0.55, 0.06), 0.15, tone)
        bar(part, at(u, cut0 * 0.55, 0.06), at(u + rng.uniform(-0.1, 0.1), cut1 * 0.55, 0.1), 0.15, tone)
        bar(part, at(u, cut1 * 0.55, 0.06), bend1, 0.15, tone)
    for v in (-long * 0.3, long * 0.3):
        left = -wide / 2 - rng.uniform(-0.9, 0.5)
        right = wide / 2 + rng.uniform(-0.9, 0.5)
        middle = rng.uniform(left * 0.4, right * 0.4)
        for a, b in ((left, middle), (middle, right)):
            part.beam("sluice_iron", to_blender(*at(a, v + rng.uniform(-0.25, 0.25), 0.14)),
                      to_blender(*at(b, v, 0.16)), 0.34, 0.18, color=shade(colour, 0.8))


def scattered(p, rng):
    for angle, dist, wide, long in ((0.7, 13.6, 3.6, 2.6), (2.5, 14.8, 2.7, 3.2), (4.1, 12.9, 4.5, 2.2),
                                    (5.3, 17.5, 2.7, 2.0), (1.6, 19.0, 1.8, 2.4)):
        lattice(p, polar(dist, angle), rng.uniform(0.0, math.tau), rng.uniform(-0.04, 0.04), wide, long, rng)
    for _ in range(16):
        x, z = polar(rng.uniform(12.0, 21.0), rng.uniform(0.0, math.tau))
        a = rng.uniform(0.0, math.tau)
        half = rng.uniform(0.3, 1.1)
        dx, dz = math.sin(a) * half, math.cos(a) * half
        bar(p, (x - dx, lie(x - dx, z - dz) + 0.14, z - dz), (x + dx, lie(x + dx, z + dz) + 0.14, z + dz), 0.14,
            shade(RUSTED, rng.uniform(0.6, 1.1)))


def hearth(p, rng):
    """The broken floor far down, where the light comes from: blocks with fire between them."""
    # The floor they sit on, just under the bed of embers the game lays.
    p.rod("sluice_iron", to_blender(0.0, -DEPTH - 0.35, 0.0), to_blender(0.0, -DEPTH - 0.1, 0.0), THROAT_R, 36, color=SOOT)
    for _ in range(46):
        x, z = polar(math.sqrt(rng.random()) * (THROAT_R - 0.6), rng.uniform(0.0, math.tau))
        size = rng.uniform(0.7, 2.1)
        p.ico("sluice_iron", size * 0.6, 1, loc=to_blender(x, -DEPTH + rng.uniform(-0.05, 0.05), z),
              scale=(1.0, rng.uniform(0.7, 1.3), rng.uniform(0.35, 0.7)),
              rot=(rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.uniform(0.0, 3.0)), color=shade(SOOT, rng.uniform(0.7, 1.3)))


def main():
    rng = random.Random(1122)
    root = common.empty("CraterVent")
    # One object to a surface set, so the whole vent is three draws.
    concrete, cast, bars = Part("Concrete"), Part("Cast"), Part("Bars")
    apron(concrete, rng)
    collar(cast, rng)
    throat(concrete, cast, rng)
    grate(bars, rng)
    hearth(bars, rng)
    for part in (concrete, cast, bars):
        part.to_object(parent=root)
    out = common.args()["out"] or os.path.join(common.MODELS, "crater", "vent.glb")
    common.export(root, out, recalc_closed=False)
    print("triangles", common.tri_total(root))
    # What was thrown clear lies on the slope round about, in its own file.
    common.reset()
    root = common.empty("CraterVentDebris")
    thrown = Part("Thrown")
    scattered(thrown, rng)
    thrown.to_object(parent=root)
    common.export(root, os.path.join(os.path.dirname(out), "vent_debris.glb"), recalc_closed=False)
    print("debris triangles", common.tri_total(root))


main()
