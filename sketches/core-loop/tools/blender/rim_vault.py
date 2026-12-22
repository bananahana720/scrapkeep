"""Fluted limestone above the Pit and amber cable cradles hung in its joints.

Built by rim_cut.py so the roots can meet the actual canyon and railway cuts.
"""

from math import cos, sin, tau
from random import Random

import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import common

UP = Vector((0, 0, 1))
BEDS = ("ad745d", "964c39", "89564f", "d59b74", "7e4540", "c06d46")


def site(x, t, height):
    return Vector((x, -t, height))


def surface(part):
    part.bm.verts.index_update()
    return BVHTree.FromPolygons([v.co for v in part.bm.verts],
                                [[v.index for v in f.verts] for f in part.bm.faces])


def face(part, vertices, pigment, brightness=1, alpha=1):
    polygon = part.bm.faces.new(vertices)
    for loop in polygon.loops:
        loop[part.col] = (*[min(1, c * brightness) for c in pigment[:3]], alpha)
    return polygon


def sill(x, t):
    # The ridge has two galleries. The high one opens along the bearing to the
    # headframe. The other follows the sump, well above the returning skips.
    if t < 215:
        return max(-29, 12.8 - .212 * t)
    if -112 < x < -48 and 238 < t < 301:
        return -51 + max(0, abs(x + 80) - 17) * 1.1 + max(0, t - 281) * .9
    return -30


def canopy(stone, rng):
    """A box fold rising out of the far west wall. Several joints run across the arch."""
    rings = []
    for j in range(18):
        row = []
        for i in range(32):
            x = -521 + i * 25 + rng.uniform(-6, 6)
            edge = 282 - min(128, .76 * abs(x - 5)) + 8 * sin(.085 * x)
            t = edge + (638 - edge) * j / 17 + rng.uniform(-6, 6)
            fold = 9 * sin(.046 * x - .034 * t) + 6 * cos(.092 * t + .013 * x)
            z = 5 + fold + rng.uniform(-6, 5) - max(0, t - 344) * .072
            if x < -266 - .27 * t:
                z -= min(118, 1.83 * (-x - 266 - .27 * t))
            z = max(z, 8 - .018 * t) if abs(x - .22 * t) < 46 else z
            row.append(stone.bm.verts.new(site(x, t, z)))
        if rings:
            for i in range(len(row) - 1):
                upper = rings[-1]
                face(stone, [upper[i], upper[i+1], row[i+1], row[i]], common.rgba(rng.choice(BEDS)))
        rings.append(row)
    rim = rings[0] + [row[-1] for row in rings[1:]] + rings[-1][-2::-1] + [row[0] for row in rings[-2:0:-1]]
    cap = stone.bm.verts.new(site(-86, 396, 122))
    lids = [stone.bm.verts.new((v.co.x, v.co.y, rng.uniform(53, 89))) for v in rim]
    for i, (a, b) in enumerate(zip(rim, lids)):
        tint = common.rgba(rng.choice(BEDS))
        face(stone, [rim[i-1], a, b, lids[i-1]][::-1], tint)
        face(stone, [b, lids[i-1], cap], tint)
    bmesh.ops.triangulate(stone.bm, faces=stone.bm.faces[:], quad_method="FIXED")


def tooth(stone, rng, origin, foot, width, broad=False, gem=False, beds=None, gem_shape=False):
    """Unequal mineral flutes flare at the root, with a chipped taper or a prism at the tip."""
    axis = (origin - foot).normalized()
    east = Vector((0, 1, 0)).cross(axis).normalized()
    north = axis.cross(east)
    count = 7 if broad else 5
    phase = rng.random() * tau
    tint = common.rgba(rng.choice(beds if beds is not None else BEDS))
    profile = [(0, 1), (.41, .72), (.82, .43), (1, .13)]
    if broad:
        profile = [(0, 1), (.43, .98), (.67, .75), (.91, .68), (1, .28)]
    if gem or gem_shape:
        profile = [(0, .84), (.78, .58), (1, .088)]
    directions = []
    for i in range(count):
        angle = phase + tau * (i + rng.uniform(-.15, .15)) / count
        side = east * cos(angle) + north * sin(angle) * (.58 if broad else .81)
        directions.append(side * width * rng.uniform(.72, 1.15))
    rings = []
    for level, (fraction, scale) in enumerate(profile):
        ring = []
        for direction in directions:
            f = fraction if level == 0 else fraction + rng.uniform(-.055, .055)
            p = origin.lerp(foot, f) + direction * (scale + rng.uniform(-.075, .075))
            ring.append(stone.bm.verts.new(p))
        if rings:
            for i, v in enumerate(ring):
                points = [rings[-1][i-1], ring[i-1], v, rings[-1][i]]
                if gem:
                    colour = common.rgba(rng.choice(("53dcff", "208ce0", "213dbe", "82f5ff", "349fff")))
                    # Reserve the low half of alpha for the prism's growth axis.
                    facet = face(stone, points, colour)
                    for loop, ring_no in zip(facet.loops, (level - 1, level, level, level - 1)):
                        loop[stone.col][3] = .44 * (1 - profile[ring_no][0])
                else:
                    face(stone, points, tint, rng.uniform(.72, 1.11) * (.72 + .38 * fraction))
        rings.append(ring)
    face(stone, rings[0], tint, .48)
    face(stone, rings[-1][::-1], common.rgba("9fefff") if gem else tint, 1, 0 if gem else 1)


def light_rock(stone, lamps, geodes, rng):
    """Bake raking light in two channels. Shading on the underside survives shadow LODs."""
    stone.bm.normal_update()
    hull = surface(stone)
    uv = stone.bm.loops.layers.uv.new()
    rays = [Vector((cos(k * 2.4), sin(k * 2.4), rng.uniform(-1, 1))).normalized() for k in range(8)]
    for v in stone.bm.verts:
        pos = v.co + v.normal * .08
        shade = 0
        for ray in rays:
            hit = hull.ray_cast(pos, (v.normal + ray).normalized(), 15)[3]
            shade += 1 if hit is None else hit / 15
        amount = [.0, .0]
        for k, sources in enumerate([lamps, geodes]):
            for source, reach in sources:
                ray = source - v.co
                if ray.length >= reach:
                    continue
                fall = (1 - (ray.length / reach) ** 2) ** 2
                facing = .085 + max(0, v.normal.dot(ray.normalized()))
                amount[k] += fall * facing * reach / max(5, ray.length)
        for loop in v.link_loops:
            loop[uv].uv = amount[0], 1 - amount[1]
            c = loop[stone.col]
            if c[3] > .5:
                gain = .12 + .88 * (shade / len(rays)) ** 1.45
                loop[stone.col] = (c[0] * gain, c[1] * gain, c[2] * gain, 1)


def cradle(steel, socket, scale, roof):
    """A suspended service cage. Both legs of the yoke run into the ceiling."""
    def at(x, t, y):
        return socket + site(x, t, y) * scale

    def beam(a, b, size, tint, alpha=1):
        steel.beam("paint", a, b, size * scale, color=tint, alpha=alpha)

    for sign in (-1, 1):
        foot = at(4.3 * sign, 0, 4)
        anchor = roof(foot.x, -foot.y, foot.z + 1)
        assert anchor is not None
        for z in (-1.1, 1.1):
            beam(foot + site(0, z, 0), anchor + site(0, z, 5), .62, "60403b")
        beam(foot + site(0, -1.45, 0), foot + site(0, 1.45, 0), .85, "b57544")
        beam(at(4.3 * sign, 0, 3.4), at(4.3 * sign, 0, 5.3), .52, "724229")
        for f in (.1, .42, .74):
            mid = foot.lerp(anchor, f)
            beam(mid + site(0, -1.4, 0), mid + site(0, 1.4, 0), .81, "c87635")
        beam(foot, at(1.4 * sign, 0, .1), .62, "bd7137")
        beam(at(sign * 4.8, 0, 3.5), at(sign * 4.8, 0, 6), .58, "ffc665", .03)
        for j in range(4):
            x = sign * (j + .5)
            beam(at(x - .5, -.28, 3.5), at(x + .5, -.28, 5.1), .23, "d2985a")
    for z in (3.5, 5.25):
        beam(at(-5.1, 0, z), at(5.1, 0, z), .75, "86442c")
    steel.rod("paint", at(0, 0, -.1), at(0, 0, 2.87), 2.7 * scale, 10, "462e2b", 1.58 * scale)
    steel.rod("paint", at(0, 0, -.36), at(0, 0, .1), 2.5 * scale, 10, "ffb958", alpha=.02)
    for j in (-1.8, 0, 1.8):
        beam(at(j, -2.25, .36), at(j, -1.1, 2.8), .34, "ec9346")
    beam(at(-1.83, -2.62, .74), at(1.83, -2.62, .74), .51, "ffd68a", .07)


def build(out, canyon, gallery, work_lights, feed_lights):
    rng = Random(93974)
    root = common.empty("Vault")
    stone = common.Part("CalciteVault")
    stone.slots.append("paint")
    rig = common.Part("VaultCradles")
    canopy(stone, rng)
    lamps = [(bulb.location.copy(), 32) for bulb in work_lights]
    geodes = [(bulb.location.copy(), 31) for bulb in feed_lights]

    def roof(x, t, base):
        p = site(x, t, base)
        hits = [mesh.ray_cast(p, UP, 150) for mesh in (canyon, gallery, fault)]
        return min((h[0] for h in hits if h[0] is not None and h[1].z < -.12),
                   key=lambda q: q.z, default=None)

    # Long tilted blocks above the wash break up the arch. Leave a high notch
    # towards the headframe and a deep, offset return over the lower gallery.
    for x, t, width, low in [
            (-24, 289, 37, -22), (-65, 336, 48, -25), (-118, 361, 67, -26),
            (-183, 291, 49, -21), (-218, 256, 44, -26), (-264, 310, 61, -19),
            (47, 280, 43, -6), (99, 249, 61, -15), (171, 268, 55, -24),
            (-46, 457, 83, -31), (38, 436, 61, -27), (194, 436, 58, -31),
            (-169, 501, 96, -28), (-257, 416, 95, -24), (-257, 216, 60, -14)]:
        for _ in range(2 if t > 330 else 3):
            a = x + rng.uniform(-.5, .5) * width
            b = t + rng.uniform(-.34, .34) * width
            p = site(a, b, low + rng.uniform(-3, 5))
            tooth(stone, rng, p + site(7, -13, 62), p, rng.uniform(.46, .84) * width, broad=True)

    # A diagonal vent above the wash keeps the headframe in sight through the arch.
    for v in stone.bm.verts:
        x, y, z = v.co
        offset = max(0, abs(x + .24 * y) - 24)
        v.co.z = max(z, 6 + .023 * y - 1.25 * offset)

    fault = surface(stone)

    # Break the drapery into clustered fans, with loose slivers on the edges.
    # The same calcite seam crops out at the lip, the far arch and below the rail.
    for x, t, span, count, size, crystal in [
            (-12, 74, 11, 10, 8, False), (14, 83, 9, 9, 10, False),
            (-13, 133, 13, 14, 10, True), (3, 148, 9, 9, 11, False),
            (-29, 181, 17, 14, 15, False), (1, 194, 17, 14, 13, True),
            (-52, 213, 17, 12, 19, False), (-77, 217, 16, 12, 24, False),
            (-65, 258, 15, 15, 26, True), (-95, 275, 17, 14, 17, True),
            (-30, 261, 14, 11, 13, False), (8, 302, 18, 12, 23, True),
            (-39, 342, 34, 11, 29, False), (-176, 287, 42, 10, 28, True),
            (-183, 384, 48, 11, 30, False), (135, 299, 32, 10, 25, True)]:
        for j in range(count):
            a, b = (x, t) if not j else (x + rng.uniform(-span, span), t + rng.uniform(-.61, .61) * span)
            limit = sill(a, b)
            if .23 * b - 30 < a < .25 * b + 7:
                limit = max(limit, 2.2 - .024 * b)
            start = roof(a, b, limit - 2)
            if start is None:
                continue
            length = min(start.z - limit, size * (1 if not j else rng.uniform(.23, 1.16)))
            if length < 2:
                continue
            width = rng.uniform(.105, .35) * length
            tip = start + site(rng.uniform(-.21, .21), .08, -1) * length
            tooth(stone, rng, start + UP * width, tip, width)
            if not j and crystal:
                node = start.lerp(tip, .64)
                reach = min(44, 13 + .94 * length)
                geodes.append((node + site(1, -width, -3), reach))
                if t in (133, 258, 302):
                    common.empty("Vein_%d" % t, tip, root)
                for k in range(5):
                    s = length * (.88 if not k else rng.uniform(.22, .66))
                    end = node + site(rng.uniform(-.82, .64), rng.uniform(-.68, .08), -.64) * s
                    end.z = max(end.z, limit + .6)
                    tooth(stone, rng, node + UP * (.7 * width), end, s * rng.uniform(.064, .126), gem=True)

    # Two buttresses reach down into the sump on either side of the return.
    # Their exposed lower edges catch light from the service cage between them.
    for x, t, z, width in [(-106, 268, -54, 17), (-66, 267, -52, 20),
                            (-57, 253, -46, 12), (-121, 305, -32, 23), (-28, 323, -32, 22)]:
        base = site(x, t, z)
        tooth(stone, rng, base + site(-6, 9, 51), base, width, broad=True)
        for j in range(8):
            root_pos = base + site(rng.uniform(-.39, .39), rng.uniform(-.36, .16), .67) * width
            tip = base + site(rng.uniform(-.42, .42), rng.uniform(-.51, .03), rng.uniform(-.77, -.04)) * width
            tip.z = max(tip.z, -63 if t < 280 else -35)
            tooth(stone, rng, root_pos, tip, rng.uniform(.10, .26) * width)
        if t < 280:
            node = base + site(0, -.31, .21) * width
            geodes.append((node + site(1, -1, -4), 16))
            for j in range(5):
                end = node + site(rng.uniform(-.41, .37), rng.uniform(-.52, -.21), rng.uniform(-.58, -.1)) * width
                tooth(stone, rng, base + UP * 6, end, rng.uniform(.036, .084) * width, gem=True)

    for x, t, z, scale in [(18, 306, -27, 1.32), (-92, 259, -54, .93), (-156, 356, -32, 1.63)]:
        socket = site(x, t, z)
        cradle(rig, socket, scale, roof)
        common.empty("Cradle_%d" % t, socket, root)
        lamps.append((socket + site(0, -3, 2), 58 * scale))

    # A slack power feed connects the lights under the upper road. Small brass
    # junctions punctuate the length of the wire against the back of the vault.
    for a, b, sag in [(site(-92, 259, -50), site(-46, 285, -19), 3.1),
                      (site(-46, 285, -19), site(18, 306, -22), 9.2),
                      (site(18, 306, -22), site(28, 381, -4), 6.4)]:
        previous = a
        for k in range(1, 13):
            f = k / 12
            current = a.lerp(b, f) - UP * (4 * sag * f * (1 - f))
            rig.beam("paint", previous, current, .42, .38, "262334")
            if k in (3, 9):
                rig.box("paint", (1.3, 1.24, 1.8), current, color="d88c39")
                rig.box("paint", (1.1, 1.1, .47), current - UP * .91, color="ffb454", alpha=.08)
            previous = current
    for x, t, z in [(-46, 285, -19), (28, 381, -4)]:
        rig.beam("paint", site(x, t, z - 1), site(x, t, z + 46), .76, .76, "a06033")

    # A second fault crosses the back of the wash. Leave the high slit between
    # its two eastern teeth open to the headframe.
    for x, t, z, width in [(111, 307, -25, 23), (32, 316, -18, 16), (-63, 338, -27, 27)]:
        lip = site(x, t, z)
        tooth(stone, rng, lip + site(5, 11, 56), lip, width, broad=True)
        for sign in (-1, 1):
            root_pos = lip + site(sign * .22, -.17, 1.02) * width
            tip = lip + site(sign * .45, -.27, rng.uniform(-.32, .22)) * width
            tooth(stone, rng, root_pos, tip, .31 * width)
        for j in range(3):
            end = lip + site(.21 * j - .32, -.55, rng.uniform(-.28, .05)) * width
            tooth(stone, rng, lip + UP * (.61 * width), end, rng.uniform(.044, .09) * width, gem=True)
        geodes.append((lip + site(-.16, -.57, .18) * width, width * 1.65))

    light_rock(stone, lamps, geodes, rng)
    stone.to_object(parent=root)
    rig.to_object(parent=root)
    print("TRIS", "rim_vault", common.tri_total(root))
    common.export(root, str(out / "rim_vault.glb"))
