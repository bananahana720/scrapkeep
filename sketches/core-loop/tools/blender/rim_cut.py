"""The Dig's drop-in. Coordinates are across the ramp, downhill, and above spawn.

blender -b --factory-startup --threads 2 --python-exit-code 1 --python sketches/core-loop/tools/blender/rim_cut.py
"""

from math import cos, sin, pi, tau, copysign
from pathlib import Path
from random import Random
import sys

import bpy
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common
import rim_vault

rng = Random(28118)
jitter = rng.uniform
common.reset()
canopy = common.empty("Canopy")
machine = common.empty("Drive")
upper = common.Part("SandstoneUpper")
lower = common.Part("SandstoneLower")
roof = common.Part("SandstoneRoof")
horizon = common.Part("SandstoneHorizon")
rocks = (upper, lower, roof, horizon)
for rock in rocks:
    rock.slots.append("paint")
works = common.Part("Haulage")
common.SLOTS["work_light"] = {"color": "ffb85b", "emit": 3.1}
common.SLOTS["reactor"] = {"color": "299fff", "emit": 4.0}
common.SLOTS["core"] = {"color": "8ce2ff", "emit": 5.5}
beds = ["a75539", "c87645", "b44d31", "885039", "d78f56", "b5633b", "985441", "c27d56"]


def floor(t):
    return -0.2115 * t


def point(x, t, y):
    return Vector((x, -t, y))


def power(a, n):
    return copysign(abs(a) ** n, a)


def shelf(stone, x, t, w, d, low, high, tint, *, angle=0.0, count=18, rake=0.0):
    """Fracture one bed along a wind-cut outline. Its outer lip shelters a narrow dark return."""
    h = high - low
    start = jitter(0, tau)
    exponent = jitter(.55, .84)
    corners = []
    for k in range(count):
        a = (k + jitter(-.27, .27)) * tau / count
        r = 1 + .07 * sin(3 * a + start) + .044 * sin(5 * a - start) + jitter(-.075, .075)
        u, v = w * r * power(cos(a), exponent), d * r * power(sin(a), exponent)
        corners.append((cos(angle) * u - sin(angle) * v, sin(angle) * u + cos(angle) * v, jitter(-.085, .085)))
    rings = []
    for f, scale, shade in [(0, .80, .46), (.16, .966, .88), (.69, 1, 1), (.91, .953, 1.10), (1, .78, 1.03)]:
        ring = []
        for u, v, step in corners:
            s = scale + jitter(-.036, .036)
            a = x + u * s + (f - .5) * rake
            b = t - v * s
            dip = .054 * u + .083 * v + .45 * sin(.18 * b + .085 * a)
            y = low + h * (f + step + jitter(-.045, .045)) + dip
            ring.append(stone.bm.verts.new(point(a, b, y)))
        rings.append((ring, shade))
    pigment = common.rgba(tint)
    def face(indices, tones):
        polygon = stone.bm.faces.new(indices)
        polygon.smooth = True
        for loop, value in zip(polygon.loops, tones):
            loop[stone.col] = (*[min(1, c * value) for c in pigment[:3]], 1)
    for (lower, dark), (upper, light) in zip(rings, rings[1:]):
        for i in range(count):
            j = (i + 1) % count
            face([lower[i], lower[j], upper[j], upper[i]], [dark, dark, light, light])
    for level, z, shade in [(0, low, .53), (-1, high, 1.04)]:
        centre = stone.bm.verts.new(point(x, t, z))
        ring = rings[level][0]
        for i in range(count):
            j = (i + 1) % count
            face([ring[j], ring[i], centre] if level == 0 else [ring[i], ring[j], centre], [shade] * 3)


# Eroded spurs alternate with open cuts on both banks. The east bank recedes at the wash.
# centre, half spans, rise, lean towards the road at the cap
spurs = [
    (-46, 6, 20, 28, 62, 9), (42, 21, 17, 28, 65, 9),
    (-48, 62, 20, 35, 79, 11), (59, 76, 20, 33, 70, 9),
    (-62, 114, 22, 30, 68, 11), (79, 117, 25, 29, 94, 10),
    (-117, 147, 28, 32, 87, 12), (90, 173, 24, 36, 89, 6),
    (-146, 213, 28, 52, 79, 8), (-131, 263, 21, 30, 59, 5),
]
for x, t, w, d, rise, lean in spurs:
    bank = upper if t < 115 else lower
    side = 1 if x > 0 else -1
    levels = [-13, 1, 8, 12, 21, 25, 38, 47, 53, 69, 81, 94]
    for i, (base, top) in enumerate(zip(levels, levels[1:])):
        if base >= rise:
            break
        offset = min(1, max(0, (base - 3) / 25))
        cx = x - side * (offset * lean + jitter(-2, 2))
        low = (-106 if x < -75 else -62) if i == 0 else floor(t) + base - 1.35
        high = floor(t) + top + 1.1
        shelf(bank, cx, t + jitter(-4, 4), w * jitter(.9, 1.12), d * jitter(.84, 1.07),
              low, high, beds[i % len(beds)], angle=jitter(-.25, .25), rake=jitter(-3.5, 3.5))
    for _ in range(12):
        dt = t + jitter(-.84, .84) * d
        size = jitter(1.2, 5.5)
        cx = side * max(22 + size, abs(x) - w + jitter(-4, 2))
        # Beyond the 120 m spoil dump the outcrop continues down to the valley floor.
        foot = -106 if x < -75 else -58 if x > 0 or abs(cx) >= 60 else floor(dt) - 7
        shelf(bank, cx, dt, size, size * jitter(.9, 1.9), foot, floor(dt) + jitter(1.2, 7.0),
              rng.choice(beds), count=8, angle=jitter(-.6, .6))

# The rim disappears behind these fallen slabs, which continue down to the outer face of the bank.
for x, t, w, d, h in [(-33, 108, 6, 8, 6), (-36, 100, 5, 11, 10), (-36, 117, 9, 7, 5),
                      (-37, 134, 8, 10, 3.5), (-34, 127, 4.5, 7.5, 4)]:
    shelf(upper, x, t, w, d, floor(t) - 6, floor(t) + h, rng.choice(beds), angle=.32, count=11, rake=-3)


def opening(t):
    # Behind the crank, the strata and the two cable runs turn out along the far wall.
    f = min(1, max(0, (t - 124) / 65))
    return f * f * (3 - 2 * f)


def undercut(stone):
    # A fast bank off the sump carries out to the west side of the bowl.
    # Recess the rock toe around that arc and keep the cap high over the rider.
    for v in stone.bm.verts:
        x, t, z = v.co
        arc = min(1, max(0, (-t - 200) / 49))
        toe = min(1, max(0, (-z - 16) / 29))
        v.co.x -= 38 * arc * arc * (3 - 2 * arc) * toe * min(1, max(0, (-x - 50) / 28))


# Carve the low faces back from both bank crests, leaving the capstones projecting overhead.
for bank in (upper, lower):
    for v in bank.bm.verts:
        x, t, z = v.co
        gap = 27 + 1.8 * sin(t * .085) + 1.2 * cos(t * .22)
        gap += 5 * min(1, max(0, (12 - z + floor(-t)) / 11))
        flank = max(abs(x), gap + .23 * (abs(x) - gap))
        if x > 0:
            # The outside of the bank opens into a long drop to the valley floor.
            # Set the toes back below the cap so the full shoulder is clear for a bailout.
            wash = min(1, max(0, (-t - 72) / 90))
            low = min(1, max(0, (19 - z + floor(-t)) / 11))
            flank += low * (15 + 15 * wash * wash * (3 - 2 * wash))
        # A joint crossing several beds leaves a steep broken nose and a sheltered return.
        phase = t * .19 + x * .077 + z * .046
        fault = max(0, sin(phase) + .46 * sin(phase * 2.65) - .25)
        flank += min(1, max(0, (flank - gap) / 12)) * (fault * 5.6 - 1.45)
        v.co.z += 1.18 * sin(.135 * t + x * .19) - .68 * fault
        v.co.x = copysign(flank, x)
undercut(lower)

# The roof is cut by three different faults. A wedge of daylight falls between each.
for x, t, w, d, height, angle in [(-5, 9, 52, 20, 23, .1), (0, 72, 53, 24, 24, -.24),
                                  (-6, 143, 74, 24, 28, .25), (-19, 191, 51, 17, 38, -.12)]:
    first = len(roof.bm.verts)
    y = floor(t) + height
    shelf(roof, x, t, w, d, y, y + 11, "a25a3a", angle=angle, count=29)
    shelf(roof, x + 4, t + 1, w * 1.12, d * .89, y + 7, y + 28, "be6c44", angle=angle, count=25)
    for k in range(14):
        u = jitter(-.76, .76) * w
        v = jitter(-.74, .35) * d
        r = jitter(2.9, 9)
        a, b = x + u, t + v - angle * u
        bottom = max(floor(b) + 14.5, y - jitter(1, 9) + .035 * u)
        if a > 8 and b > 91:
            bottom = max(bottom, floor(b) + 27)
        if bottom < y + 4:
            shelf(roof, a, b, r * 1.4, r, bottom, y + 7, rng.choice(beds), angle=angle, count=10, rake=jitter(-4, 4))

    # The fracture opens on the headframe side. See under the lip from the high bank.
    roof.bm.verts.ensure_lookup_table()
    for v in roof.bm.verts[first:]:
        a, b, z = v.co
        exposure = min(1, max(0, 1.65 - abs(a + b * .245) / 20))
        lift = max(0, 8 + .023 * b - z)
        v.co.z += exposure * lift

# The far rim turns east beyond the playable square. Convert its world sites into the drop frame.
skyline = [(-1040, 642), (-1040, 810)]
skyline.extend((-935 + i * 144, 1030) for i in range(14))
skyline.extend((1040, 845 - i * 174) for i in range(8))
yaw = pi / 12
for i, (east, north) in enumerate(skyline):
    x = (east + 560) * cos(yaw) - (north + 770) * sin(yaw)
    t = (east + 560) * sin(yaw) + (north + 770) * cos(yaw)
    height = 280 + 115 * sin(i * 1.48) + jitter(-93, 138)
    for j in range(4):
        width = jitter(124, 160) * (1 - j * .115)
        bottom = -370 if j == 0 else height * j * .25 - 87
        shelf(horizon, x + jitter(-17, 17), t, width, jitter(85, 141), bottom,
              height * (j + 1) * .25, beds[(i + j) % len(beds)], count=8, rake=jitter(-30, 30))

# Bone-coloured wear on the cut rim, recessed petrol vanes and glass kept behind the teeth.
eye = common.Part("BuriedDrive")
for inner, outer, depth, y, colour in [
    (.01, 13.6, 10, -5.3, "20272f"), (10.7, 12.6, 2.5, .3, "3d5352"),
    (11.8, 12.1, .4, 1.55, "b0a287"), (9.7, 10.4, .8, .42, "657976"),
    (4.5, 6.0, 2.3, .72, "47635f"), (5.0, 5.4, .6, 2, "93a59d"),
    (2.2, 4.1, 1.45, .66, "263638"), (.01, 1.3, 1.8, 1.1, "192d31")
]:
    eye.ring("hydraulic", inner, outer, depth, 48, loc=(0, 0, y), color=colour, taper=.09)
for i in range(12):
    a = i * tau / 12 + .14
    arc = (a + .018, a + pi / 6 - .032)
    eye.ring("hydraulic", 9.0, 11.2, 1.6, 5, loc=(0, 0, 1.6), color="375b57", arc=arc, taper=.33)
    eye.ring("reactor", 8.5, 8.94, .42, 5, loc=(0, 0, 1.15), arc=arc)
    eye.ring("hydraulic", 5.6, 8.36, .85, 4, loc=(0, 0, .46), color="1a363d", arc=arc)
    eye.ring("reactor", 6.25, 7.55, .12, 3, loc=(0, 0, .94), arc=(a + .045, a + .18))
    if i % 3 == 0:
        eye.ring("hydraulic", 4.2, 12.9, 1.25, 2, loc=(0, 0, 2.55), color="586861", arc=(a - .115, a + .115), taper=.24)
    else:
        for k in range(3):
            b = a + .235 + .073 * k
            eye.ring("hydraulic", 6.6, 8.1, .62, 1, loc=(0, 0, 1.04), color="538290", arc=(b, b + .032))
    for r in (6.1, 10.1):
        eye.rod("hydraulic", (cos(a) * r, sin(a) * r, .9), (cos(a) * r, sin(a) * r, 3.35 if i % 3 == 0 else 2.47), .26, 8, "a6a28e")
eye.ring("reactor", 2.0, 3.77, .5, 40, loc=(0, 0, 1.29))
eye.ring("core", 1.29, 2.0, .5, 36, loc=(0, 0, 1.5))
eye.ring("reactor", 4.4, 4.7, .3, 40, loc=(0, 0, 1.85))
n = Vector((.82, .56, -.09)).normalized()
across = Vector((-n.y, n.x, 0)).normalized()
basis = Matrix((across, n.cross(across), n)).transposed()
centre = point(-34.5, 122, floor(122) + 14.7)
for v in eye.bm.verts:
    v.co = centre + basis @ v.co
eye.to_object(parent=machine)
blue = [common.empty("DriveLight", centre + n * 8, machine),
        common.empty("DriveSpill", point(-9, 135, floor(135) + 10), machine)]
amber = []


def cable(a, b, sag, radius, colour):
    tip = a
    for i in range(1, 13):
        f = i / 12
        end = a.lerp(b, f) - Vector((0, 0, 4 * sag * f * (1 - f)))
        works.rod("hydraulic", tip, end, radius, 6, colour)
        tip = end


# Use the actual rock surface for both ends of the lamp brackets. Each cable runs into a socket.
vertices, polygons = [], []
for rock in rocks:
    rock.bm.normal_update()
    rock.bm.verts.index_update()
    offset = len(vertices)
    vertices.extend(v.co.copy() for v in rock.bm.verts)
    polygons.extend([offset + v.index for v in f.verts] for f in rock.bm.faces)
bvh = BVHTree.FromPolygons(vertices, polygons)
up = Vector((0, 0, 1))


def anchor(origin, direction):
    ray = direction.normalized()
    end = bvh.ray_cast(origin, ray, 65)[0]
    assert end is not None, (origin, direction)
    return end + ray * .65


for x, t in [(15, 16), (-15, 60), (25, 83), (-15, 181)]:
    joint = point(x, t, floor(t) + (14.8 if x < 0 else 12.4))
    # The high east face over the wash is set back. Its cage hangs from the roof alone.
    if t not in (83, 181):
        top_pin = anchor(joint, Vector((x, -2.5, 5)))
        bottom_pin = anchor(joint, Vector((x, -2.5, -.75)))
        works.beam("hydraulic", joint, top_pin, 1.08, .94, "94431e")
        works.beam("hydraulic", joint, bottom_pin, .53, .65, "512f25")
        for i in range(1, 5):
            f = i / 5
            brace = joint.lerp(top_pin, f)
            works.beam("hydraulic", joint.lerp(bottom_pin, f - .08), brace, .25, .26, "c58140")
            works.beam("hydraulic", joint.lerp(bottom_pin, f + .08), brace, .25, .26, "c58140")
        cable(joint, anchor(joint, Vector((x, -1, 11))), 3, .14, "171e20")
    for dx in [-1.35, 1.35]:
        hook = joint + Vector((dx, 0, 0))
        pin = anchor(hook, Vector((dx * .12, 0, 1)))
        works.rod("hydraulic", hook, pin, .134, 8, "312d2a")
        works.rod("hydraulic", hook, hook + up * 2.3, .24, 8, "ce7736")
        works.rod("hydraulic", pin, pin - up * 1.52, .55, 8, "6c4c33")
    works.box("hydraulic", (4.1, 1.75, 1.58), joint, color="242c30")
    works.box("hydraulic", (4.36, 2.0, .34), joint + Vector((0, 0, .85)), color="db7b26")
    works.box("hydraulic", (4.22, 1.85, .3), joint - Vector((0, 0, .91)), color="ab521d")
    for j in range(-2, 3):
        works.box("work_light", (.57, 1.15, 1.21), joint + Vector((j * .746, .58, -.28)), rot=(-.47, 0, 0))
    for z in [-.74, .19]:
        works.rod("hydraulic", joint + Vector((-2, 1.43, z)), joint + Vector((2, 1.43, z)), .064, 6, "33251e")
    amber.append(common.empty("Flood_%d" % t, joint + Vector((-x * .16, 1.6, -1.8)), canopy))
# The hoist's paired power lines sag from the first head to the suspended cage.
for offset in [-.27, .27]:
    cable(point(16 + offset, 16, floor(16) + 13.5), point(24 + offset, 83, floor(83) + 13.5),
          3.3 + offset, .106, "221d1c")
works.to_object(parent=canopy)

# The static bulbs tint the rock without putting live lights among the combat particles.
def spill(v, fixtures, radius):
    result = 0.0
    for socket in fixtures:
        ray = socket.location - v.co
        if ray.length_squared >= radius ** 2:
            continue
        distance = (1.0 + ray.length_squared) ** .5
        incidence = max(0.0, v.normal.dot(ray) / distance)
        result += (1.0 - (ray.length / radius) ** 4) ** 2 * (incidence + .08) * 14.0 / distance
    return result


# Store occlusion in the paint and incident light in UV. glTF flips the V axis on export.
rays = [Vector((cos(tau * k / 13), sin(tau * k / 13), jitter(-1, 1))).normalized() for k in range(13)]


def paint_rock(stone, scene, lamps, taps, radius):
    uv = stone.bm.loops.layers.uv.new() if stone is not horizon else None
    for v in stone.bm.verts:
        n = v.normal
        p = v.co + n * .12
        light = 0.0
        for ray in rays:
            direction = (n + ray).normalized()
            hit = scene.ray_cast(p, direction, 11)[3]
            light += 1 if hit is None else hit / 11
        gain = .21 + .79 * (light / len(rays))
        if uv:
            pools = spill(v, lamps, radius), 1.0 - spill(v, taps, radius)
        for loop in v.link_loops:
            if uv:
                loop[uv].uv = pools
            c = loop[stone.col]
            loop[stone.col] = (c[0] * gain, c[1] * gain, c[2] * gain, 1)


for stone in (upper, roof, horizon):
    paint_rock(stone, bvh, amber, blue, 38)

# Each bank can fall out of the frustum separately. The skyline stays up past the lamp range.
roof.to_object(parent=canopy)
out = Path(common.args()["out"] or Path(common.MODELS) / "dig")
for name, node in [("rim_cut", canopy), ("rim_drive", machine), ("rim_upper", upper.to_object()),
                   ("rim_horizon", horizon.to_object())]:
    print("TRIS", name, common.tri_total(node))
    common.export(node, str(out / (name + ".glb")))

# The upper ironstone cap and two successively lower beds face the downhill road.
# The front of the lowest bed stops outside the two playable banks (25 m).
benches = common.Part("SandstoneBenches")
benches.slots.append("paint")
haul = common.Part("CutFeed")
cut = common.empty("Undercut")
for level, (lip, rise, first_t, last_t) in enumerate([(30.8, 1.2, 3, 208), (28.5, -4.2, 17, 200), (26.3, -10.7, 29, 178)]):
    t = first_t
    while t < last_t:
        length = jitter(6.3, 13.4)
        z = floor(t) + rise + jitter(-1.4, 1.0)
        w = jitter(4.2, 7)
        x = -lip - w + jitter(-1.2, 1.5)
        start = len(benches.bm.verts)
        shelf(benches, x, t, w, length * 1.35, z - 9, z, rng.choice(beds), angle=jitter(-.24, .24), count=12)
        shelf(benches, x + 1.35, t + 1, w, length, z - 3.4, z + .15,
              rng.choice(beds), count=10, angle=jitter(-.25, .25), rake=1.5)
        benches.bm.verts.ensure_lookup_table()
        for v in benches.bm.verts[start:]:
            v.co.x = min(v.co.x, -25.65 + .3 * sin(.72 * v.co.y))
            bend = opening(-v.co.y)
            v.co.x -= 92 * bend
            v.co.z += .11 * (v.co.y + t) - 17 * bend
        t += length * 1.65

benches.bm.normal_update()
benches.bm.verts.index_update()
rock_face = BVHTree.FromPolygons([v.co for v in benches.bm.verts],
                                 [[v.index for v in f.verts] for f in benches.bm.faces])
cages = []
conductors = []
outward = Vector((1, 0, 0))
# Paired slit lamps on the upper haul cut. The older blue insulators below lead to the drive.
for low, stations in [(False, [17, 36, 65, 82, 116, 151, 171, 193]),
                      (True, [32, 52, 78, 101, 132, 161, 181])]:
    cable_start = None
    for t in stations:
        level = (-9.5 if low else -1.7) + jitter(-1.4, .8)
        origin = point(-24 - 92 * opening(t), t, floor(t) + level - 17 * opening(t))
        hit = rock_face.ray_cast(origin, -outward, 20)[0]
        assert hit is not None, (low, t)
        socket = origin - outward * (1.95 if low else 2.9)
        haul.beam("hydraulic", socket, hit - outward * .65, .46, .63, "462e23")
        haul.beam("hydraulic", socket - up * .19, hit - outward * .86 - up * 1.65, .29, .31, "b45b23")
        if low:
            haul.rod("hydraulic", socket - up * 1.6, socket + up * 1.2, .48, 7, "28424c")
            for h in (-.64, 0, .64):
                haul.rod("reactor", socket + up * (h - .14), socket + up * (h + .14), .59, 8)
            conductors.append(common.empty("Tap_%d" % t, socket + outward, cut))
        else:
            haul.box("hydraulic", (1.1, 3.25, 1.28), socket, color="693515")
            for dy in (-.78, .78):
                haul.box("work_light", (1.1, 1.14, .72), socket + Vector((.25, dy, 0)))
            for h in (-.67, .67):
                haul.box("hydraulic", (1.48, 3.63, .29), socket + up * h, color="e48937")
            cages.append(common.empty("Sconce_%d" % t, socket + outward, cut))
        if cable_start:
            tip = cable_start
            for k in range(1, 7):
                f = k / 6
                end = cable_start.lerp(socket, f) - up * (f * (1 - f) * 7)
                haul.rod("hydraulic", tip, end, .155, 5, "261e1e")
                tip = end
        cable_start = socket

# Small lamp pools catch the fractured lips and die away before the bottom of the cut.
paint_rock(benches, rock_face, cages, conductors, 12.0)

# Long splits in the roof break the sun's footprint over the edge of the cut.
# Each flake grows down from a measured contact, narrower and askew at its foot.
faults = common.Part("SandstoneFaults")
faults.slots.append("paint")
for x, t, width, reach, drop, angle in [
        (-11, 26, 7, 6, 9, .46), (17, 27, 6, 8, 8, -.42),
        (-14, 51, 9, 10, 7, .57), (-2, 48, 4, 7, 6, .36),
        (-9, 91, 7, 10, 10, .52), (1, 93, 6, 7, 6, -.41), (13, 96, 6, 8, 9, -.32),
        (-6, 119, 6, 12, 10, .42), (6, 117, 8, 8, 9, .43), (15, 115, 4, 8, 6, -.13),
        (-15, 156, 7, 8, 14, .28), (-8, 179, 9, 12, 11, -.58), (6, 181, 7, 11, 8, .18)]:
    pin = bvh.ray_cast(point(x, t, floor(t)), up, 64)[0]
    assert pin is not None, (x, t)
    first = len(faults.bm.verts)
    bottom = max(floor(t) + 14.5, pin.z - drop)
    shelf(faults, x, t, width, reach, bottom, pin.z + 5, rng.choice(beds),
          angle=angle, count=13, rake=-3)
    for j in (-1, 1):
        shelf(faults, x + width * j * .41, t + reach * .23, width * .34, reach * .76,
              bottom - jitter(1.6, 5), pin.z + 2, rng.choice(beds), angle=angle, count=8, rake=2 * j)
    faults.bm.verts.ensure_lookup_table()
    for v in faults.bm.verts[first:]:
        f = min(1, max(0, (pin.z - v.co.z) / drop))
        v.co.x += (x - v.co.x) * .37 * f
        v.co.z = max(v.co.z, floor(-v.co.y) + 12.7)

faults.bm.normal_update()
paint_rock(faults, bvh, amber, blue, 38)


def join_meshes(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    return objects[0]


# Brass, insulators and lamp slits share one surface. The paint mask carries
# the non-emissive share; project the pitting before the mechanism starts moving.
def metal_object(part, parent):
    for face in part.bm.faces:
        spec = common.SLOTS[part.slots[face.material_index]]
        if "emit" in spec:
            colour = common.rgba(spec["color"])
            for loop in face.loops:
                loop[part.col] = (*colour[:3], 1 - spec["emit"] / 4)
        face.material_index = 0
    part.slots = ["hydraulic"]
    obj = part.to_object(parent=parent)
    mesh = obj.data
    uv = mesh.uv_layers.new()
    for face in mesh.polygons:
        axis = max(range(3), key=lambda k: abs(face.normal[k]))
        for i in face.loop_indices:
            x, y, z = mesh.vertices[mesh.loops[i].vertex_index].co
            u, v = ((z, -y), (x, z), (x, -y))[axis]
            uv.data[i].uv = (u * .31, 1 - v * .31)
    return obj


join_meshes([benches.to_object(parent=cut), faults.to_object(parent=cut)])
metal_object(haul, cut)

# An old crank pump exposed in the far wall, with the Fleet's feed hanging off its frame.
# The moving meshes share a local origin on the axle. Their XY plane is the face of the drive.
mount = common.empty("PumpMount", parent=cut)
mount.matrix_basis = Matrix.Translation(centre) @ basis.to_4x4()
rail = common.Part("PumpFrame")
crank = common.Part("WheelCrank")
link = common.Part("ConnectingRod")
ram = common.Part("Crosshead")
for side in (-1, 1):
    foot = Vector((side * 4.1, -16.5, 3.1))
    cheek = Vector((side * 2.15, -1.1, 3.1))
    rail.beam("hydraulic", foot, cheek, 1.45, 1.9, "7b4830")
    rail.beam("hydraulic", foot, (side * 10, -10.8, -2), 1.3, 2.4, "8d592e")
    rail.beam("hydraulic", foot, (side * 5, -20, -4), 2.5, 2.9, "374043")
    rail.box("hydraulic", (1.5, 12, 2.2), (side * 2.31, -15.8, 6.32), color="3b4242")
    rail.box("hydraulic", (.37, 11.7, .4), (side * 1.76, -15.8, 7.49), color="e6bd81")
    for y in (-10.7, -19.7):
        rail.box("hydraulic", (2.35, 1.45, 6.4), (side * 2.7, y, 4.7), color="ac5c23")
        rail.box("reactor", (1.1, .38, .4), (side * 2.7, y, 8))
# Bolted iron-and-concrete footing plinths + rock-wall anchor plates anchoring the static CrankPump frame.
for y_foot in (-10.7, -19.7):
    rail.box("hydraulic", (10.4, 3.2, 2.2), (0, y_foot, 0.45), color="584f47")
    rail.box("hydraulic", (9.6, 2.6, 0.65), (0, y_foot, 1.78), color="323738")
    for sx in (-4.3, -2.7, 2.7, 4.3):
        rail.rod("hydraulic", (sx, y_foot - 0.9, 2.05), (sx, y_foot - 0.9, 2.48), 0.24, 6, "d6a459")
        rail.rod("hydraulic", (sx, y_foot + 0.9, 2.05), (sx, y_foot + 0.9, 2.48), 0.24, 6, "d6a459")
for side in (-1, 1):
    # Static rock-wall anchor flange plates & gussets tying the frame into the orange canyon bank.
    rail.box("hydraulic", (1.6, 4.4, 4.2), (side * 10.2, -10.8, -1.6), color="5a544e")
    rail.box("hydraulic", (0.55, 3.6, 3.4), (side * 9.5, -10.8, -1.6), color="8c8378")
    rail.box("hydraulic", (0.95, 2.6, 2.4), (side * 3.1, -15.2, 4.5), color="736c64")
rail.rod("hydraulic", (0, 0, -0.5), (0, 0, 1.55), 3.95, 12, "4e463f")
rail.rod("hydraulic", (0, 0, 1.3), (0, 0, 4.55), 2.92, 16, "473f37")
rail.rod("hydraulic", (0, 0, 3.8), (0, 0, 4.6), 3.42, 16, "db9a50")
rail.rod("hydraulic", (0, -27, 6.3), (0, -20, 6.3), 2.23, 10, "3e4441")
rail.rod("reactor", (0, -20.7, 6.3), (0, -20.1, 6.3), 2.31, 10)
crank.beam("hydraulic", (-5, 0, 5.26), (5, 0, 5.26), 1.61, 2.14, "db7428")
crank.ring("hydraulic", 4.7, 7.8, 1.7, 9, loc=(0, 0, 5.28), color="ad5a26", arc=(pi - .72, pi + .72))
crank.ring("hydraulic", 7.45, 7.98, 1.92, 9, loc=(0, 0, 5.28), color="8c8378", arc=(pi - .74, pi + .74))
for bi in range(5):
    ba = pi - .56 + bi * .28
    crank.rod("hydraulic", (cos(ba) * 6.2, sin(ba) * 6.2, 6.08),
              (cos(ba) * 6.2, sin(ba) * 6.2, 6.46), 0.34, 6, "d6a459")
crank.ring("reactor", 6.5, 6.93, .19, 9, loc=(0, 0, 6.15), arc=(pi - .64, pi + .64))
crank.rod("hydraulic", (0, 0, 4.45), (0, 0, 6.55), 1.95, 12, "724c36")
crank.rod("hydraulic", (0, 0, 6.5), (0, 0, 6.9), 1.45, 8, "d4bc90")
crank.rod("hydraulic", (5, 0, 4.65), (5, 0, 9.05), 1.24, 12, "af7636")
for y in (0, -14):
    link.rod("hydraulic", (0, y, 7.23), (0, y, 9.46), 1.51, 12, "735233")
    link.rod("hydraulic", (0, y, 9.4), (0, y, 9.97), .91, 8, "d1c8ab")
    link.rod("reactor", (0, y, 9.86), (0, y, 10.06), .43, 8)
link.box("hydraulic", (1.48, 14, 1.24), (0, -7, 8.83), color="ba844f")
link.box("hydraulic", (.7, 10.2, .22), (0, -7, 9.45), color="2c373b")
ram.box("hydraulic", (3.65, 2.75, 2.41), (0, 0, 6.13), color="d87327")
ram.rod("hydraulic", (0, 0, 6.3), (0, -13, 6.3), .95, 10, "c4c9bc")

# Each member follows a single rigid joint with its origin at the drive axle.
# Blender's +Z becomes the local Y axis of the joints on import.
members = (rail, crank, link, ram)
bones = bpy.data.armatures.new("DriveJoints")
rig = bpy.data.objects.new("DriveJoints", bones)
bpy.context.scene.collection.objects.link(rig)
rig.parent = mount
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for part in members:
    joint = bones.edit_bones.new(part.name)
    joint.tail = (0, 0, 1)
bpy.ops.object.mode_set(mode="OBJECT")
pieces = []
for part in members:
    obj = metal_object(part, mount)
    group = obj.vertex_groups.new(name=part.name)
    group.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    pieces.append(obj)
pump = join_meshes(pieces)
pump.name = "CrankPump"
pump.parent = rig
pump.modifiers.new(name="Rigid links", type="ARMATURE").object = rig
print("TRIS", "rim_undercut", common.tri_total(cut))
common.export(cut, str(out / "rim_undercut.glb"))

# The mine widens past the pump. A tilted fault leaves a high bridge of rock over
# the runout, with the bottom of the shaft visible between the two abutments.
gallery = common.empty("HaulGallery")
wall = common.Part("SandstoneGallery")
wall.slots.append("paint")
tram = common.Part("HaulRail")
skip = common.Part("OreSkip")


def slab(x, t, w, d, bottom, top, pitch, yaw, colour):
    first = len(wall.bm.verts)
    shelf(wall, x, t, w, d, bottom, top, colour, count=11, angle=yaw, rake=jitter(-5, 5))
    wall.bm.verts.ensure_lookup_table()
    for v in wall.bm.verts[first:]:
        a, b, z = v.co
        u, v_down = a - x, -b - t
        # The outer edge has broken away, leaving alternating cliffs and deep pockets.
        v.co.z += pitch * u - .19 * v_down + min(0, .55 * u + .32 * v_down + .24 * w)
        v.co.x += 1.8 * sin(.34 * b + .07 * z) + .14 * v_down


for x, t, w, d, base, cap, tilt, yaw in [
        (-77, 116, 23, 23, -102, -37, -.21, -.6), (-79, 119, 27, 22, -48, -6, -.17, -.6),
        (-83, 109, 35, 23, -14, 17, .16, -.3), (-91, 135, 22, 18, -13, 32, .12, .1),
        (-145, 240, 23, 36, -105, -43, -.26, .21), (-141, 259, 32, 29, -78, -19, .38, .14),
        (-118, 292, 23, 29, -97, -36, -.27, .53), (-123, 284, 31, 26, -49, -4, -.19, .32),
        (-111, 277, 25, 27, -15, 33, -.24, .47), (-127, 251, 33, 19, 5, 45, .13, .14),
        (-78, 263, 48, 18, -22, 9, .19, .36), (-62, 266, 52, 20, 2, 34, -.16, -.04),
        (-33, 248, 21, 28, -18, 21, .36, -.33), (-31, 217, 23, 26, -4, 26, .08, .33),
        (-53, 213, 38, 14, 6, 27, -.16, .54), (-95, 201, 43, 19, 18, 40, .28, .55),
        (-99, 190, 29, 25, 5, 32, -.06, -.19), (-70, 169, 39, 15, 9, 39, -.32, -.3)]:
    slab(x, t, w, d, base, cap, tilt, yaw, rng.choice(beds))

# Sunlit sandstone in thin broken leaves beneath the overhang, and the talus below it.
for x, t, height, width, yaw in [
        (-122, 211, -39, 13, .2), (-120, 253, -49, 15, .41), (-109, 274, -58, 12, .84),
        (-123, 193, -69, 10, -.45), (-97, 286, -33, 8, .23), (-110, 273, -5, 13, .7),
        (-89, 261, -19, 14, .62), (-51, 248, -15, 10, .38), (-35, 254, -13, 14, .22),
        (-39, 212, 4, 9, -.35), (-56, 212, 2, 12, -.19), (-83, 192, 16, 15, -.32)]:
    for i in range(3):
        low = height + i * jitter(2.3, 6)
        slab(x + jitter(-4, 4), t + jitter(-5, 5), width * jitter(.67, 1.18), jitter(7, 15),
             low, low + jitter(9, 19), jitter(-.31, .31), yaw, rng.choice(beds))

undercut(wall)
# Long slabs dive under the opposite rim. The fracture exposes a chain of
# smaller, differently pitched ledges above the floor of the sump.
for block in [
        (-108, 302, 47, 26, -23, 17, .16, .27, "ac5336"),
        (-72, 288, 37, 19, -22, 12, .31, -.46, "9d4734"),
        (-61, 278, 32, 16, -16, 17, -.17, .37, "c46e42"),
        (-95, 292, 24, 22, -34, -5, .23, .4, "a84d35"),
        (-153, 299, 23, 30, -42, -5, -.26, .25, "ce7849"),
        (-160, 284, 24, 31, -89, -26, .22, -.17, "865048"),
        (-145, 260, 16, 25, -70, -51, .32, .36, "d57442"),
        (-152, 235, 19, 22, -86, -64, .29, -.2, "a2563e"),
        (-130, 212, 16, 20, -88, -76, -.25, -.45, "c0794d"),
        (-124, 193, 12, 24, -86, -71, -.23, .32, "d38750"),
        (-144, 279, 13, 15, -54, -36, .28, .3, "b46039"),
        (-146, 295, 9, 17, -48, -35, .21, -.3, "a26044")]:
    slab(*block)
wall.bm.normal_update()
wall.bm.verts.index_update()
gallery_face = BVHTree.FromPolygons([v.co for v in wall.bm.verts],
                                    [[v.index for v in f.verts] for f in wall.bm.faces])

# The bucket line shares its control points with the game. Catmull-Rom gives
# continuous track at each pin, including the return leg through the far wall.
pins = [point(*p) for p in [
    (-43, 150, -27), (-38, 166, -36), (-43, 186, -49), (-50, 208, -63), (-62, 232, -75),
    (-84, 248, -78), (-101, 232, -68), (-99, 201, -55), (-78, 180, -48), (-61, 159, -37)]]
track = []
for i, b in enumerate(pins):
    common.empty("HaulPin_%02d" % i, b, gallery)
    a, c, d = pins[i - 1], pins[(i + 1) % len(pins)], pins[(i + 2) % len(pins)]
    for k in range(8):
        f = k / 8
        track.append(b + .5 * f * (c - a + f * (2*a - 5*b + 4*c - d + f * (3*b - a - 3*c + d))))
normals = [up.cross(track[(i + 1) % len(track)] - track[i - 1]).normalized() for i in range(len(track))]


def girder(side, z, width, depth, slot, colour=None):
    rings = []
    for p, across in zip(track, normals):
        rings.append([tram.bm.verts.new(p + across * (side + u * width) + up * (z + v * depth))
                      for u, v in ((-.5, -.5), (.5, -.5), (.5, .5), (-.5, .5))])
    for i, ring in enumerate(rings):
        back = rings[i - 1]
        for j in range(4):
            tram.paint([tram.bm.faces.new([back[j-1], back[j], ring[j], ring[j-1]])], slot, colour)


girder(0, -1.2, 1.82, 1.2, "hydraulic", "653421")
girder(0, -1.82, .42, .1, "reactor")
for side in (-1, 1):
    girder(side * 1.48, -.24, .72, .48, "hydraulic", "987255")
    girder(side * 1.84, -.25, .09, .27, "reactor")
for i, (p, across) in enumerate(zip(track, normals)):
    seat = p - up * .59
    tram.beam("hydraulic", seat - across * 2.05, seat + across * 2.05, .42, .61, "384144")
    if i % 8 != 0:
        continue
    # Drop paired slings from real contacts on the underside of the roof.
    tram.beam("hydraulic", seat - across * 5, seat + across * 5, .67, .92, "a45828")
    for sign in (-1, 1):
        shoe = seat + across * sign * 4.65
        sling = Vector((0, {32: .23, 40: -.23, 48: .23}.get(i, 0), 1)).normalized()
        hits = [face.ray_cast(shoe, sling, 150)[0] for face in (gallery_face, bvh)]
        pin = min((hit for hit in hits if hit is not None), key=lambda hit: hit.z, default=None)
        assert pin is not None, ("missing roof", i, shoe)
        # Goldilocks warm-lit brushed-steel cable + copper turnbuckle + diagonal truss bracket.
        tram.rod("hydraulic", shoe, pin + sling * 1.4, .20, 5, "a69c8f")
        mid = shoe.lerp(pin, 0.5)
        tram.rod("hydraulic", mid - sling * 1.15, mid + sling * 1.15, .44, 5, "b77843", r2=.36)
        tram.beam("hydraulic", seat + across * sign * 2.0, shoe + sling * 2.8, .24, .24, "857c72")
        # Brushed-steel yoke collar & hooded sodium lamp drum seated on the rail crossbeam.
        tram.rod("hydraulic", shoe - up * 0.25, shoe + up * 0.65, .58, 4, "736c64")
        tram.rod("hydraulic", shoe + up * 0.55, shoe + up * 2.05, .36, 4, "be6530")
        tram.rod("work_light", shoe + up * 2.0, shoe + up * 2.92, .38, 5)
        tram.rod("hydraulic", shoe + up * 2.86, shoe + up * 3.30, .54, 4, "8c8378")
        # Weathered steel ceiling rock-anchor bell gripping the mine roof.
        tram.rod("hydraulic", pin - sling * 1.7, pin + sling * 0.8, .58, 5, "837b72", r2=1.18)
    amber.append(common.empty("HaulLamp_%02d" % i, seat + across * 4.65 + up * 2.3, gallery))
    blue.append(common.empty("HaulFeed_%02d" % i, seat - across * 1.89, gallery))

# The lower workings are cut into the far bank. Their paired slit lamps stay
# well below the rail at the pump end and climb back to daylight at the wash.
last = None
for t, z in [(190, -75), (210, -80), (235, -70), (259, -59), (280, -46), (296, -39)]:
    hit = gallery_face.ray_cast(point(-105, t, z), -outward, 80)[0]
    assert hit is not None, ("missing abutment", t, z)
    ledge = hit + outward * 3.6
    tram.beam("hydraulic", hit - outward, ledge, 1.25, .92, "70391e")
    tram.beam("hydraulic", hit - up * 3 - outward, ledge, .55, .6, "d87331")
    tram.box("hydraulic", (1.6, 5.9, 2.2), ledge, color="462c25")
    for y in (-1.4, 1.4):
        tram.box("work_light", (1.6, 1.97, .87), ledge + Vector((.3, y, .18)))
    if last:
        middle = (last + ledge) * .5 - up * 2.75
        tram.rod("hydraulic", last, middle, .23, 5, "261f20")
        tram.rod("hydraulic", middle, ledge, .23, 5, "261f20")
    last = ledge
    amber.append(common.empty("GalleryLamp_%d" % t, ledge + outward * 2, gallery))

# The skips keep their local axle on the rail. The paired wheels carry a
# splayed, riveted hopper with its load standing proud of the chipped lip.
skip.box("hydraulic", (3.97, 5.4, .78), (0, 0, 1.07), color="373d42")
for y in (-1.72, 1.72):
    skip.rod("hydraulic", (-2, y, .68), (2, y, .68), .31, 8, "512f20")
    for s in (-1, 1):
        skip.rod("hydraulic", (s * 1.18, y, .68), (s * 1.83, y, .68), .68, 12, "666569")
        skip.rod("work_light", (s * 1.84, y, .68), (s * 2.08, y, .68), .29, 8)
skip.box("hydraulic", (3.25, 4.9, 2.34), (0, 0, 2.46), color="78361f")
for side in (-1, 1):
    skip.box("hydraulic", (.31, 5.43, 2.69), (side * 1.86, 0, 2.68), rot=(0, side * .31, 0), color="db7731")
    skip.box("hydraulic", (4.47, .31, 2.68), (0, side * 2.59, 2.68), rot=(-side * .24, 0, 0), color="d36825")
    skip.box("hydraulic", (.5, 6.3, .45), (side * 2.3, 0, 4.0), color="d6a459")
    skip.box("hydraulic", (.29, 5.57, .42), (side * 2.11, 0, 2.79), rot=(0, side * .31, 0), color="354347")
    skip.box("hydraulic", (4.9, .51, .45), (0, side * 2.95, 4.0), color="653522")
    for j in (-1, 0, 1):
        skip.box("hydraulic", (.27, .38, 2.97), (side * 2.09, j * 1.96, 2.64),
                 rot=(0, side * .31, 0), color="71351c")
    for j in (-1, 1):
        skip.box("work_light", (.85, .33, .4), (j * 1.4, side * 2.99, 3.57))
        skip.bolt((side * 2.48, j * 1.96, 3.61), (side, 0, 0), .16, .18, slot="work_light")
skip.ico("reactor", 1.54, loc=(0, 0, 4.07), scale=(1.0, 1.28, .61))
for i in range(12):
    skip.ico("hydraulic", jitter(.6, 1.25), loc=(jitter(-1.28, 1.28), jitter(-1.9, 1.9), jitter(3.68, 4.3)),
             scale=(1.0, 1.25, .92), rot=(jitter(-1, 1), .4, i), color=rng.choice(["2e4456", "526378", "49545b"]))

paint_rock(wall, gallery_face, amber, blue, 46)
paint_rock(lower, bvh, amber + cages, blue + conductors, 42)
bank = lower.to_object()
print("TRIS", "rim_lower", common.tri_total(bank))
common.export(bank, str(out / "rim_lower.glb"))
wall.to_object(parent=gallery)
metal_object(tram, gallery)
metal_object(skip, gallery)
print("TRIS", "rim_haul", common.tri_total(gallery))
common.export(gallery, str(out / "rim_haul.glb"))

rim_vault.build(out, bvh, gallery_face, amber, blue)
