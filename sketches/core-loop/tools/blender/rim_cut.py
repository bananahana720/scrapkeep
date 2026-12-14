"""The Dig's drop-in. Coordinates are across the ramp, downhill, and above spawn.

blender -b --factory-startup --threads 2 --python-exit-code 1 --python sketches/core-loop/tools/blender/rim_cut.py
"""

from math import cos, sin, pi, tau, copysign
from pathlib import Path
from random import Random
import sys

from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common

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
    (-54, 158, 22, 29, 87, 12), (90, 173, 24, 36, 89, 6),
    (-45, 212, 21, 32, 79, 8), (-38, 239, 13, 14, 59, 5),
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
        low = -62 if i == 0 else floor(t) + base - 1.35
        high = floor(t) + top + 1.1
        shelf(bank, cx, t + jitter(-4, 4), w * jitter(.9, 1.12), d * jitter(.84, 1.07),
              low, high, beds[i % len(beds)], angle=jitter(-.25, .25), rake=jitter(-3.5, 3.5))
    for _ in range(12):
        dt = t + jitter(-.84, .84) * d
        size = jitter(1.2, 5.5)
        cx = side * max(22 + size, abs(x) - w + jitter(-4, 2))
        # Beyond the 120 m spoil dump the outcrop continues down to the valley floor.
        foot = -58 if x > 0 or abs(cx) >= 60 else floor(dt) - 7
        shelf(bank, cx, dt, size, size * jitter(.9, 1.9), foot, floor(dt) + jitter(1.2, 7.0),
              rng.choice(beds), count=8, angle=jitter(-.6, .6))

# The rim disappears behind these fallen slabs, which continue down to the outer face of the bank.
for x, t, w, d, h in [(-33, 108, 6, 8, 6), (-36, 100, 5, 11, 10), (-36, 117, 9, 7, 5),
                      (-37, 134, 8, 10, 3.5), (-34, 127, 4.5, 7.5, 4)]:
    shelf(upper, x, t, w, d, floor(t) - 6, floor(t) + h, rng.choice(beds), angle=.32, count=11, rake=-3)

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
        v.co.x = copysign(flank, x)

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
    if t != 83:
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
def spill(v, fixtures):
    result = 0.0
    for socket in fixtures:
        ray = socket.location - v.co
        if ray.length_squared >= 38 ** 2:
            continue
        distance = (1.0 + ray.length_squared) ** .5
        incidence = max(0.0, v.normal.dot(ray) / distance)
        result += (1.0 - (ray.length / 38) ** 4) ** 2 * (incidence + .08) * 14.0 / distance
    return result


# Store occlusion in the paint and incident light in UV. glTF flips the V axis on export.
rays = [Vector((cos(tau * k / 13), sin(tau * k / 13), jitter(-1, 1))).normalized() for k in range(13)]
for stone in rocks:
    uv = stone.bm.loops.layers.uv.new() if stone is not horizon else None
    for v in stone.bm.verts:
        n = v.normal
        p = v.co + n * .12
        light = 0.0
        for ray in rays:
            direction = (n + ray).normalized()
            hit = bvh.ray_cast(p, direction, 11)[3]
            light += 1 if hit is None else hit / 11
        gain = .21 + .79 * (light / len(rays))
        if uv:
            pools = spill(v, amber), 1.0 - spill(v, blue)
        for loop in v.link_loops:
            if uv:
                loop[uv].uv = pools
            c = loop[stone.col]
            loop[stone.col] = (c[0] * gain, c[1] * gain, c[2] * gain, 1)

# Each bank can fall out of the frustum separately. The skyline stays up past the lamp range.
roof.to_object(parent=canopy)
out = Path(common.args()["out"] or Path(common.MODELS) / "dig")
for name, node in [("rim_cut", canopy), ("rim_drive", machine), ("rim_upper", upper.to_object()),
                   ("rim_lower", lower.to_object()), ("rim_horizon", horizon.to_object())]:
    print("TRIS", name, common.tri_total(node))
    common.export(node, str(out / (name + ".glb")))
