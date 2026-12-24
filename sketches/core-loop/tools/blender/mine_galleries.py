"""World 2's upper works, above the playable quarry and lava tubes.

Run Blender in background with --python tools/blender/mine_galleries.py [-- --out DIR].
Positions are metres in the park files' X, Z plane. Read the real terrain for each run
of ledges, rail and hangers so the two lower galleries can follow the falling ground.
"""

from math import sin, cos, tau, hypot
from pathlib import Path
from random import Random
import sys

import bmesh
from mathutils import Vector
from mathutils.geometry import intersect_point_quad_2d

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common
from park.dam_dressing import Ground
from rim_vault import site, surface, face, tooth, light_rock, cradle, UP

# Bay lights and overhang roots use (x, z). Each vent also specifies half-width and half-length.
# Winder columns: crosscut, half span, deck height, upper stop, the pair of guide positions.
# Outer spur pairs are (x, z, rail height) at the two stops.
PIT = {
    "spurs": [
        ((-82, -438, 31), (106, -388, 39)),
        ((467, -268, 34), (518, -35, 28)),
        ((11, 548, 34), (177, 590, 27)),
        ((-512, -145, 32), (-548, 111, 39)),
        ((-417, 661, 39), (-227, 589, 35)),
    ],
    "hoist": (322, 158, 54, -19, (-51, 51)),
    "bays": [
        (-313, -486),
        (-320, -57),
        (-316, 241),
        (204, -145),
        (-111, 127),
        (284, 125),
        (227, 297),
        (72, 663),
    ],
    "vents": [
        (0, 250, 130, 162),
        (-235, -341, 77, 109),
        (380, 83, 76, 81),
        (-435, 202, 93, 61),
        (261, -624, 90, 51),
        (-95, 584, 68, 94),
    ],
    "drifts": [
        (-287, -434),
        (-169, -449),
        (-98, -288),
        (142, -221),
        (190, -114),
        (239, -22),
        (328, 134),
        (258, 306),
        (197, 385),
        (63, 459),
        (-126, 402),
        (-166, 270),
        (-234, 177),
        (-287, -26),
        (-254, -184),
        (-320, -311),
    ],
    "keys": [
        (-293, -398),
        (-242, -496),
        (-211, -265),
        (-67, -435),
        (129, -281),
        (253, -157),
        (-126, -153),
        (-268, -25),
        (-328, 187),
        (-189, 292),
        (-33, 98),
        (-92, 239),
        (155, 148),
        (313, 135),
        (223, 372),
        (5, 487),
        (-375, 422),
        (511, 311),
        (-610, -116),
        (613, -287),
        (-105, 680),
        (240, -615),
        (442, -543),
    ],
}
SINK = {
    "spurs": [
        ((-524, 659, 32), (-335, 722, 43)),
        ((-235, 676, 30), (-96, 565, 39)),
        ((-20, 542, 27), (124, 695, 36)),
        ((210, 604, 33), (410, 678, 29)),
        ((365, 742, 44), (579, 629, 36)),
    ],
    "hoist": (382, 153, 166, 72, (-74, 74)),
    # From where to where along the rail, in metres, anybody under the cave's roof sees it (mine_gallery.gd has the same
    # numbers for the carts), and which of the bays' lamps. The rest is a part of its own.
    "in_sight_m": [(63, 506), (959, 1412), (1523, 1679)],
    "bays_in_sight": (1, 2, 3, 5, 6),
    # Over the land outside the cave no rock hides the end of this lamp's cable.
    "bays_outside": (1,),
    "bays": [
        (-608, -676),
        (-514, -629),
        (-217, -526),
        (-192, -205),
        (232, 162),
        (53, -82),
        (139, 59),
        (-4, 624),
    ],
    "vents": [
        (4, 356, 120, 101),
        (-263, -220, 74, 79),
        (135, -227, 58, 123),
        (0, -20, 53, 49),
        (-425, -569, 92, 56),
        (484, 22, 72, 78),
        (-362, 319, 72, 63),
        # Narrow chimneys (no width: the one plate overhead) light the drop, the lamp road and the tube mouth.
        (-246, -614, 0, 0),
        (-188, -456, 0, 0),
        (0, -355, 0, 0),
    ],
    "drifts": [
        (-634, -704),
        (-492, -616),
        (-318, -648),
        (-152, -603),
        (-73, -468),
        (30, -366),
        (126, -258),
        (190, -97),
        (209, 77),
        (205, 172),
        (58, 239),
        (-101, 226),
        (-193, 117),
        (-158, -49),
        (-297, -249),
        (-263, -401),
        (-437, -488),
        (-616, -562),
    ],
    "keys": [
        (-631, -711),
        (-505, -637),
        (-351, -603),
        (-189, -501),
        (-79, -402),
        (19, -301),
        (178, -309),
        (-189, -277),
        (-325, -125),
        (-187, -84),
        (82, -116),
        (236, -43),
        (-46, -12),
        (-229, 90),
        (235, 113),
        (27, 130),
        (-105, 231),
        (134, 269),
        (-85, 459),
        (-580, -106),
        (540, -72),
        (-18, 665),
        (-569, 241),
        (427, -421),
    ],
}

SANDSTONE = ("a04e33", "c87d48", "893c2f", "794040", "a76348", "ca7042")
BASALT = ("3c3f44", "46494e", "35383d", "4f5155", "42454a", "383b40")


def high(floor, x, z, radius):
    """Include the whole footprint. Hidden ridges and narrow banks rise faster than the centre."""
    i, j, _, _ = floor.cell(x, z)
    half = int(radius * 0.5 + 1.5)
    return float(floor.H[max(0, j - half) : j + half + 2, max(0, i - half) : i + half + 2].max())


def salt(rock, rng, points, tint, gain=1):
    face(rock, points, common.rgba(tint), rng.uniform(0.79, 1.03) * gain)


def vault(rock, floor, vents, beds, rng):
    """Broken plies around open skylights, with a wall of slumped beds beyond the arena."""
    rows = []
    chimneys = {}
    for j in range(43):
        row = []
        for i in range(43):
            x = (i - 21) * 49 + rng.uniform(-13, 13)
            z = (j - 21) * 49 + rng.uniform(-13, 13)
            undulation = 16 * sin(0.017 * x + 0.021 * z) + 9 * sin(0.062 * x - 0.013 * z)
            if beds == BASALT:
                # The shaft opens into a dome over the caisson. The cartway sits much lower.
                height = 213 - hypot(x, z - 388) * (0.112 if z < 277 else 0.06)
            else:
                height = 69 + 0.061 * hypot(x, z - 255)
            h = max(high(floor, x, z, 53) + 68, height + undulation + rng.uniform(-16, 23))
            row.append(rock.bm.verts.new(site(x, z, h)))
            if i and j:
                corners = [rows[-1][i - 1], rows[-1][i], row[i], row[i - 1]]
                mid = sum((v.co for v in corners), Vector()) * 0.25
                flat = [c.co.xy for c in corners]
                over = [
                    (a, b)
                    for a, b, w, _ in vents
                    if w == 0 and intersect_point_quad_2d(Vector((a, -b)), *flat)
                ]
                if over:
                    chimneys.update(dict.fromkeys(corners, over[0]))
                    rng.choice(beds), rng.uniform(0.79, 1.03)  # keep the draws of the plate that is not laid
                elif not any(w and ((mid.x - a) / w) ** 2 + ((mid.y + b) / d) ** 2 < 1 for a, b, w, d in vents):
                    salt(rock, rng, corners, rng.choice(beds))
        rows.append(row)
    # Build a separate succession of shelves down the outer wall and up the chimneys.
    for v in list(rock.bm.verts):
        if not v.link_faces:
            rock.bm.verts.remove(v)
    edges = [e.link_loops[0] for e in rock.bm.edges if e.is_boundary]
    profile = {}
    spare = Random(355)  # chimney walls draw apart, so cutting one moves nothing else in the gallery
    for e in edges:
        v = e.vert
        x, y, h = v.co
        if max(abs(x), abs(y)) > 954:
            offsets = [
                (0, 0),
                (-37, -0.15),
                (-75, -0.19),
                (-76, -0.37),
                (-19, -0.4),
                (-35, -0.64),
                (-110, -0.72),
                (-92, -1.0),
            ]
            outward = Vector((x, y, 0)).normalized()
            drop = h + 205
        else:
            offsets = [(0, 0), (-6, 0.11), (-8, 0.24), (9, 0.29), (16, 0.68), (31, 1.0)]
            a, b, _, _ = min(vents, key=lambda u: hypot(x - u[0], y + u[1]))
            if v in chimneys:
                # A chimney is seen only from far below: three rock courses, inside the vault's triangle budget.
                offsets = [(0, 0), (5, 0.11), (12, 0.29), (31, 1.0)]  # never leans in over the daylight
                a, b = chimneys[v]
            outward = Vector((x - a, y + b, 0)).normalized()
            drop = 87
        draw = spare if v in chimneys else rng
        profile[v] = [v]
        for inset, frac in offsets[1:]:
            p = v.co + outward * (inset + draw.uniform(-5, 5)) + UP * (drop * frac + draw.uniform(-5, 6))
            profile[v].append(rock.bm.verts.new(p))
    for e in edges:
        a, b = profile[e.vert], profile[e.link_loop_next.vert]
        draw = spare if e.vert in chimneys else rng
        for i in range(1, len(a)):
            salt(rock, draw, [b[i - 1], a[i - 1], a[i], b[i]], beds[(3 * i + draw.randrange(3)) % len(beds)])
    bmesh.ops.triangulate(rock.bm, faces=rock.bm.faces[:], quad_method="FIXED")


def buttress(rock, rng, root, foot, width, beds):
    """An offset stack, with a lip, a dark eroded joint and an undercut along the grain."""
    angle = rng.uniform(0, tau)
    fringe = []
    for i in range(9):
        a = angle + (i + rng.uniform(-0.24, 0.24)) * tau / 9
        fringe.append(site(cos(a), 0.76 * sin(a), rng.uniform(-0.13, 0.13)) * rng.uniform(0.78, 1.12))
    base = None
    for j, (progress, extent) in enumerate(
        [(0, 1), (0.5, 0.94), (0.59, 0.81), (0.66, 0.85), (0.68, 0.99), (0.89, 0.91), (1, 0.58)]
    ):
        center = root.lerp(foot, progress)
        outer = [rock.bm.verts.new(center + p * width * (extent + rng.uniform(-0.05, 0.05))) for p in fringe]
        tint = beds[rng.randrange(len(beds))]
        if base is not None:
            for i, v in enumerate(outer):
                salt(rock, rng, [base[i - 1], base[i], v, outer[i - 1]], tint, 0.41 if j == 3 else 1.0)
        else:
            salt(rock, rng, outer[::-1], tint)
        base = outer
    salt(rock, rng, base, beds[-1])


def _hanging_column_cluster(rock, rng, cap_pt, drop_len, width, beds):
    """Tightly packed hanging 5- and 6-sided basalt columns grown down from the ceiling vault."""
    # Build concentric rings of tightly packed prismatic shafts, tall in center, stepped shorter outward.
    hex_dx = width * 0.24
    hex_dz = hex_dx * 0.8660254
    slots = []
    for iz in range(-2, 3):
        off = hex_dx * 0.5 if (iz % 2) else 0.0
        for ix in range(-2, 3):
            ox = ix * hex_dx + off
            oz = iz * hex_dz
            dist = hypot(ox, oz) / max(0.5, width * 0.56)
            if dist <= 1.02:
                slots.append((ox, oz, dist))
    for ox, oz, dist in slots:
        sides = 5 if rng.random() < 0.28 else 6
        rad = hex_dx * rng.uniform(0.52, 0.59)
        ang0 = rng.uniform(0.0, tau)
        col_drop = drop_len * max(0.14, (max(0.0, 1.0 - dist * dist) ** 1.35)) * rng.uniform(0.76, 1.12)
        top_z = cap_pt.z + 6.0
        bot_z = cap_pt.z - col_drop
        mid_z = top_z - (top_z - bot_z) * rng.uniform(0.45, 0.72)
        tilt_x = rng.uniform(-0.14, 0.14)
        tilt_y = rng.uniform(-0.14, 0.14)
        tint = beds[rng.randrange(len(beds))]
        poly = [(cos(ang0 + k * tau / sides) * rad, sin(ang0 + k * tau / sides) * rad) for k in range(sides)]
        r_top = [rock.bm.verts.new(Vector((cap_pt.x + ox + px * 1.08, cap_pt.y + oz + py * 1.08, top_z))) for px, py in poly]
        r_mid = [rock.bm.verts.new(Vector((cap_pt.x + ox + px, cap_pt.y + oz + py, mid_z))) for px, py in poly]
        r_bot = [rock.bm.verts.new(Vector((cap_pt.x + ox + px * 0.94, cap_pt.y + oz + py * 0.94, bot_z + px * tilt_x + py * tilt_y))) for px, py in poly]
        for k in range(sides):
            k1 = (k + 1) % sides
            salt(rock, rng, [r_top[k], r_top[k1], r_mid[k1], r_mid[k]], tint, 1.0)
            salt(rock, rng, [r_mid[k], r_mid[k1], r_bot[k1], r_bot[k]], tint, 0.88)
        salt(rock, rng, r_bot, beds[-1], 0.82)
        salt(rock, rng, r_top[::-1], beds[0], 0.75)


def seam(rock, floor, ceiling, rng, roots, beds, glows, holder):
    """Grow dense fans off real contacts. For basalt, build tightly packed hanging column clusters."""
    for i, (x, z) in enumerate(roots):
        # Find the rim if the line goes through a skylight.
        for j in range(55):
            u, v = x + sin(j * 2.4) * j * 2.7, z + cos(j * 2.4) * j * 2.7
            start = site(u, v, high(floor, u, v, 19) + 22)
            top = ceiling.ray_cast(start, UP, 385)[0]
            if top is not None and top.z - start.z > 33:
                break
        else:
            raise ValueError(("no mantle over bedding", x, z))
        w = rng.uniform(12, 20)
        # Keep the collar open to the beacon. Low crystals hang out at the sides under it.
        r = hypot(u, v - (388 if beds == BASALT else 255))
        horizon = 171 - 0.094 * r if beds == BASALT else 43
        if beds == BASALT and (r < 735 or abs(u + 0.52 * (388 - v)) < 0.12 * max(0, 388 - v) + 32):
            start.z = max(start.z, horizon)
        if beds == SANDSTONE:
            start.z = max(start.z, horizon)
        foot = start + UP * rng.uniform(10, 22)
        foot.z = min(foot.z, top.z - 10)
        cap = top + UP * 19
        if beds == BASALT:
            # Hanging packed basalt column clusters grown from the ceiling, never lonely bulbous lumps.
            drop_len = max(24.0, (cap.z - foot.z) * rng.uniform(0.75, 1.05))
            _hanging_column_cluster(rock, rng, cap, drop_len, w * 1.15, beds)
            n = foot + site(-0.07, -0.35, 0.06) * w
            glows.append((n + site(-2, -6, -6), w * 2.4))
            if i % 3 != 2:
                common.empty("OreLode_%02d" % i, n - UP * 6, holder)
            continue
        buttress(rock, rng, cap, foot, w, beds)
        for k in range(2):
            side = site((-1 if k else 1) * 0.79, rng.uniform(-0.5, 0.52), 0.12) * w
            a = cap.lerp(foot, 0.33) + side * 0.54
            b = foot + side + UP * rng.uniform(7, 19)
            tooth(rock, rng, a, b, w * rng.uniform(0.46, 0.74), broad=True, beds=beds)
        for k in range(7):
            delta = site(rng.uniform(-0.51, 0.52), rng.uniform(-0.39, 0.34), 0) * w
            point = foot + delta
            point.z = max(foot.z - rng.uniform(4, 22), high(floor, point.x, -point.y, 6) + 18)
            tooth(rock, rng, foot + delta * 0.8 + UP * 12, point, rng.uniform(1.6, 5.1), beds=beds)
        n = foot + site(-0.07, -0.35, 0.06) * w
        for j in range(5):
            t = n + site(rng.uniform(-0.55, 0.55), rng.uniform(-0.61, 0.03), -rng.uniform(0.21, 0.82)) * w
            t.z = max(t.z, high(floor, t.x, -t.y, 5) + 18)
            tooth(rock, rng, foot + UP * 9, t, rng.uniform(1.23, 3.9), gem=(beds != BASALT), gem_shape=(beds == BASALT), beds=beds)
        glows.append((n + site(-2, -6, -6), w * 2.4))
        if i % 3 != 2:
            common.empty("OreLode_%02d" % i, n - UP * 6, holder)


def spline(points, divisions):
    out = []
    for i, b in enumerate(points):
        a, c, d = points[i - 1], points[(i + 1) % len(points)], points[(i + 2) % len(points)]
        for j in range(divisions):
            t = j / divisions
            out.append(b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * b - a - 3 * c + d))))
    return out


def track(steel, path, normals, loop, blue_bus=True, only=None):
    sections = []
    # The paired lips carry the trolley. In the Pit a blue bus runs along each outside edge;
    # in the Sinkhole it stays plain weathered iron (F162).
    cross = [
        (-1.28, -0.69),
        (1.28, -0.69),
        (1.28, -0.25),
        (0.68, -0.25),
        (0.68, 0.45),
        (1.23, 0.45),
        (1.23, 0.81),
        (-1.23, 0.81),
        (-1.23, 0.45),
        (-0.68, 0.45),
        (-0.68, -0.25),
        (-1.28, -0.25),
    ]
    # `only` holds the stretches to build, each named after its later end.
    count = len(path)
    for i, (p, n) in enumerate(zip(path, normals)):
        used = only is None or i in only or (i + 1) % count in only
        sections.append([steel.bm.verts.new(p + n * x + UP * z) for x, z in cross] if used else None)
    for i in range(0 if loop else 1, len(sections)):
        if only is not None and i not in only:
            continue
        row = sections[i]
        prev = sections[i - 1]
        for j, v in enumerate(row):
            bright = j in (0, 2)
            if blue_bus:
                col_hex = "308ffe" if bright else ("b86838" if j in (4, 10) else "542f30")
                alpha = 0.35 if bright else 1
            else:
                col_hex = "4a4c50" if bright else ("7a5236" if j in (4, 10) else "3e3836")
                alpha = 1
            face(
                steel,
                [prev[j - 1], prev[j], v, row[j - 1]],
                common.rgba(col_hex),
                1,
                alpha,
            )


def spill_socket(name, source, holder, floor):
    """Keep the hood and its visible beam at the emitter. A lower, virtual
    source lights the landing even where the rail crosses a deep bench."""
    emitter = common.empty(name, source, holder)
    landing = source.copy()
    landing.z = min(source.z, floor.h(source.x, -source.y) + 14)
    common.empty("Bounce_" + name, landing, emitter)


def side_galleries(rock, steel, floor, shell, crossings, beds, holder, warm, cool):
    """Short ore lines between broken beds on the outer benches. Set each lip
    back from its stop, leaving the carriage and its slung bin a clear run."""
    rng = Random(9031)
    split = Random(7805)
    for i, (start, end) in enumerate(crossings):
        a, b = site(*start), site(*end)
        forward = (b - a).normalized()
        side = UP.cross(forward).normalized()
        run = [a - forward * 13, b + forward * 13]
        track(steel, run, [side, side], loop=False, blue_bus=(beds != BASALT))
        for j, point in enumerate([a, b]):
            common.empty("Spur%d_%02d" % (j, i), point, holder)
            out = forward * (2 * j - 1)
            sign = 1 if (i + j) % 2 else -1
            toe = point + out * 24 + side * sign * rng.uniform(2, 11)
            toe.z = max(high(floor, toe.x, -toe.y, 26) + 31, point.z + rng.uniform(2, 11))
            # The shaft beacon rises 140 m above the southern wash. Rake the
            # underside up along that sightline as it gets closer to the shaft.
            if beds == BASALT:
                toe.z = max(toe.z, 162 - (abs(toe.y) - 388) * .335)
            seat = toe + out * 11 - side * sign * 8
            top = shell.ray_cast(seat, UP, 350)[0]
            assert top is not None, ("no bedding over spur", i, seat)
            root = top + UP * 18
            width = rng.uniform(27, 37)
            buttress(rock, rng, root, toe, width, beds)
            # A separate, higher wedge breaks up the contour of the opening.
            knee = toe + side * sign * width * .83 + UP * rng.uniform(13, 30)
            tooth(rock, rng, root.lerp(toe, .18), knee, width * .86, broad=True, beds=beds)
            shoulder = toe - side * sign * width * .94 + UP * split.uniform(17, 36)
            buttress(rock, split, root + side * sign * 8, shoulder, width * .81, beds)
            for k in range(2):
                tip = toe + side * (k - .5) * 17 + out * rng.uniform(-9, 5)
                tip.z = max(toe.z - rng.uniform(6, 18), high(floor, tip.x, -tip.y, 5) + 19)
                tooth(rock, rng, tip + UP * 29, tip, rng.uniform(3.3, 6.6), beds=beds)
            # The fractured blue fan grows on one end. Hooded sodium lamps rake
            # across the other end and the cradle between them.
            if sign < 0:
                vein = toe - out * 10 - side * 7
                for k in range(5):
                    tip = vein + side * (k - 2) * 4 + out * rng.uniform(-6, 4)
                    tip.z = max(vein.z - rng.uniform(9, 22), high(floor, tip.x, -tip.y, 6) + 19)
                    tooth(rock, rng, vein + UP * 12, tip, rng.uniform(1.9, 4.6), gem=(beds != BASALT), gem_shape=(beds == BASALT), beds=beds)
                source = vein - UP * 12
                spill_socket("OreLode_Spur%02d" % i, source, holder, floor)
                cool.append((source, 67))
            # The stop seals the exposed rail profile. Steel shoes tie the line into the bed.
            steel.beam("paint", run[j] - side * 1.8, run[j] + side * 1.8, 2.2, color="763527")
            pad = point + 9 * out + UP * 2
            steel.beam("paint", pad - side * 4, pad + side * 4, 2.6, color="914932")
            for s in (-1, 1):
                socket = pad + side * s * 3
                steel.beam("paint", socket, toe + UP * 17, 1.3, color="ac6132")
                steel.beam("paint", socket - UP * 1.5, socket + UP * 1.5, 1.66, color="ff902f", alpha=.17)

        for j, fraction in enumerate((.075, .44 if i % 2 else .57, .925)):
            point = a.lerp(b, fraction) + UP * 1.45
            steel.beam("paint", point - side * 5.5, point + side * 5.5, 1.32, color="ad603b")
            for s in (-1, 1):
                dock = point + s * side * 4.65
                mount = shell.ray_cast(dock, UP, 350)[0]
                if mount is not None:
                    steel.beam("paint", dock, mount + UP * 2, .57, color="734038")
                    steel.beam("paint", point + side * s, dock + UP * 5, .81, color="c37531")
            if j == (2 if i % 2 == 0 else 0):
                continue
            socket = point + side * (-4.65 if j == 1 else 4.65) - UP * 3
            steel.rod("paint", socket, socket + UP * 3, 2.1, 7, "9a582b", r2=.85)
            steel.rod("paint", socket - UP * .75, socket, 1.72, 7, "ffb74d", alpha=.03)
            spill_socket("Gantry_Spur%02d_%d" % (i, j), socket, holder, floor)
            warm.append((socket - UP * 2, 98))


def rail(steel, beyond, hangers, floor, rooms, design, root, lamps, veins):
    """A descending ore conveyor. Lift the wire ahead of each ridge, then smooth its crests.
    The rods up to the arch are a part of their own, and so is what nobody under a rock roof sees: a park with such a
    roof leaves both out."""
    guides = spline([site(x, z, 0) for x, z in design["drifts"]], 4)
    clearance = spline(guides, 8)
    for i, p in enumerate(clearance):
        p.z = high(floor, p.x, -p.y, 9) + 32 + 5 * sin(i * 0.065)
        # The line sweeps high over the canyon and both banks of the upper cartway.
        if design is PIT:
            p.z = max(p.z, 33 + 11 * cos(i * 0.042) ** 2)
            if p.x < -155 and p.y > 131:
                p.z = max(p.z, 55)
        if design is SINK and p.x < -340 and p.y > 410:
            p.z = max(p.z, 21)
    for p in guides:
        p.z = max(q.z - 0.31 * hypot(p.x - q.x, p.y - q.y) for q in clearance)
    for i, p in enumerate(guides):
        common.empty("ChainPin_%03d" % i, p, root)
    path = spline(guides, 3)
    normals = [UP.cross(path[(i + 1) % len(path)] - path[i - 1]).normalized() for i in range(len(path))]
    metres = [0.0]
    for i in range(1, len(path)):
        metres.append(metres[-1] + (path[i] - path[i - 1]).length)
    runs = design.get("in_sight_m", [(-100, 1e9)])
    middle = [m - (path[i] - path[i - 1]).length * 0.5 for i, m in enumerate(metres)]
    seen = {i for i, m in enumerate(middle) if any(a - 1 <= m <= b + 1 for a, b in runs)}
    track(steel, path, normals, loop=True, blue_bus=(design is not SINK), only=seen)
    track(beyond, path, normals, loop=True, blue_bus=(design is not SINK), only=set(range(len(path))) - seen)
    whole = steel
    for i in range(0, len(path), 6):
        p, n = path[i], normals[i]
        steel = whole if i in seen else beyond
        mid = p + UP * 1.31

        def beam(a, b, width, colour, alpha=1, part=steel):
            part.beam("paint", a, b, width, color=colour, alpha=alpha)

        # A bridge across a skylight can carry a lamp but has no hanging anchor in the void.
        beam(mid - n * 5.2, mid + n * 5.2, 1.06, "c66e39")
        for sign in (-1, 1):
            socket = mid + n * sign * 4.71
            aim = (UP + n * sign * 0.078).normalized()
            if design is SINK and socket.y < 251 and socket.x < 0:
                # Splay the support pairs outward around the view up through the caisson.
                reach = max(0, 388 + socket.y)
                offset = socket.x + 0.506 * reach
                margin = 0.106 * reach - abs(offset)
                if margin > -9:
                    aim = Vector(
                        (
                            (1 if offset >= 0 else -1) * (margin + 12),
                            0,
                            max(16, 126 - 0.15 * reach - socket.z),
                        )
                    ).normalized()
            contact = rooms.ray_cast(socket, aim, 380)[0]
            if contact is not None and contact.z > socket.z + 4:
                beam(socket, contact + aim * 2, 0.52, "795045", part=hangers)
                beam(socket, socket + aim * 4.2, 0.89, "d68d4b", part=hangers)
                beam(contact - aim * 1.3, contact + aim * 2, 2.1, "a3502a", part=hangers)
            beam(mid + n * sign * 1.4, socket + UP * 2.8, 0.61, "73322a")
            steel.box("paint", (1.37, 1.37, 1.27), socket, color="4c3842")
            steel.box("paint", (1.18, 1.18, 0.87), socket - UP, color="ffb14d", alpha=0.08)
        key = mid + n * 4.7 - UP
        lamps.append((key, 67))
        veins.append((p - n * 1.5, 36))
        if i % 12 == 0:
            common.empty("Gantry_%03d" % i, key, root)


def working_lights(steel, beyond, hangers, floor, ceiling, design, holder, warm):
    """Hooded service lights on the hoist benches, in the chute and around the bore."""
    whole = steel
    for i, (x, z) in enumerate(design["bays"]):
        steel = whole if i in design.get("bays_in_sight", range(len(design["bays"]))) else beyond
        source = site(x, z, high(floor, x, z, 8) + 24)
        scale = 1.14 if i % 2 else 0.95
        top = source + UP * 12
        dock = ceiling.ray_cast(top, UP, 359)[0]
        assert dock is not None, ("lift cables miss rock", x, z)
        # The light cage ends in a short yoke with a single drop cable. A rock roof hides its first 30 m, the rest is
        # a hanger.
        cradle(steel, source, scale, lambda u, v, h: site(u, v, top.z - 4))
        steel.beam("paint", top - site(5.2, 0, 0), top + site(5.2, 0, 0), 0.92, 3.31, "906047")
        cable = beyond if i in design.get("bays_outside", ()) else steel
        cable.beam("paint", top, top + UP * 30, 0.4, color="532f25")
        hangers.beam("paint", top + UP * 30, dock + UP * 3, 0.4, color="532f25")
        steel.rod("paint", top, top + UP * 3, 1, 8, "bd5b2b")
        hangers.rod("paint", dock - UP * 2, dock + UP * 2, 1.6, 8, "74402d")
        common.empty("Gantry_Lift%02d" % i, source, holder)
        warm.append((source - UP, 88))


def car(trolley, body, blue_accents=True):
    """A wheel carriage and two steel straps holding a tapered bin below the rail."""
    for side in (-1, 1):
        hub = site(side * 1.67, 0, -1.29)
        for y in (-1.66, 1.66):
            a = site(side * 0.86, y, 0.22)
            b = site(side * 1.67, y, 0.22)
            trolley.rod("paint", a, b, 0.47, 10, "48383d")
            trolley.rod("paint", b, b + site(0.23 * side, 0, 0), 0.24, 8, "ffae46", alpha=0.08)
            trolley.beam("paint", b, hub, 0.48, color="b16c39")
            body.beam("paint", hub, site(side * 1.64, y, -3.48), 0.36, color="76563f")
        trolley.rod("paint", hub - site(side * 0.51, 0, 0), hub + site(side * 0.57, 0, 0), 0.54, 8, "73442f")
        trolley.rod(
            "paint",
            hub + site(side * 0.57, 0, 0),
            hub + site(side * 0.75, 0, 0),
            0.32,
            8,
            "5fbaff" if blue_accents else "3e4044",
            alpha=0.12 if blue_accents else 1.0,
        )
        body.box(
            "paint", (4.53, 0.4, 3.7), site(0, side * 2.31, -5.14), rot=(-side * 0.25, 0, 0), color="8c4129"
        )
        body.box(
            "paint", (0.45, 5.4, 3.7), site(side * 2.16, 0, -5.14), rot=(0, side * 0.21, 0), color="d47c32"
        )
        body.box("paint", (0.57, 6.35, 0.57), site(side * 2.6, 0, -3.51), color="c59a62")
        body.box("paint", (5.7, 0.58, 0.57), site(0, side * 2.84, -3.51), color="62372a")
        for y in (-1.86, 0, 1.86):
            body.box(
                "paint",
                (0.39, 0.37, 3.48),
                site(side * 2.45, y, -5.11),
                rot=(0, side * 0.21, 0),
                color="784128",
            )
        body.box("paint", (0.39, 4.4, 0.45), site(side * 2.65, 0, -4.04), color="ff9c28", alpha=0.08)
    body.box("paint", (4.17, 4.14, 0.55), site(0, 0, -6.96), color="4e444a")
    body.box("paint", (3.62, 3.67, 0.4), site(0, 0, -7.31), color="ffb054", alpha=0.09)
    for i in range(7):
        body.ico(
            "paint",
            1.28,
            loc=site(1.22 * cos(i), 1.62 * sin(i), -3.52),
            rot=(i * 0.47, i, 0.31 * i),
            scale=(0.76, 1, 0.77),
            color=("4b6779" if blue_accents else "3b3d42") if i % 2 else "453745",
        )


def winder(frame, cage, rock, floor, plan, root):
    """A winding bridge in the shaft, with twin cages moving in opposite directions."""
    z, footing, deck, run, feet = plan["hoist"]
    axis = site(1, 0, 0)
    cross = site(0, 1, 0)
    # Chords run across the shaft above its beacon. Sling them from undisturbed rock
    # on the two sides of the opening rather than driving new piers into the ride.
    for side in (-1, 1):
        end = site(side * footing, z, deck)
        for offset in (-4, 4):
            foot = end + cross * offset
            direction = (UP + axis * side * 0.23 - cross * offset * 0.053).normalized()
            anchor = rock.ray_cast(foot, direction, 266)[0]
            assert anchor is not None, ("anchor in a skylight", foot)
            frame.beam("paint", foot, anchor + direction * 3, 2.6, color="a36743")
            frame.rod("paint", anchor - direction * 5, anchor + direction * 4, 3.54, 9, "694536")
            for height in (0, 11):
                chord = site(0, z + offset, deck + height)
                frame.beam("paint", chord, chord + axis * side * footing, 2.5, color="964923")
            for k in range(10):
                start = site(side * footing * k * 0.1, z + offset, deck + 11 * (k % 2))
                finish = site(side * footing * (k + 1) * 0.1, z + offset, deck + 11 * ((k + 1) % 2))
                frame.beam("paint", start, finish, 1.52, color="6d4132")
                if k % 2 == 0:
                    frame.box(
                        "paint", (3.25, 0.86, 1.57), start + cross * offset * 0.32, color="ffac40", alpha=0.13
                    )
        frame.beam("paint", end - cross * 5, end + cross * 5, 3.4, color="784732")
    for index, x in enumerate(feet):
        wheel = site(x, z, deck + 3)
        frame.beam("paint", wheel - cross * 5, wheel + cross * 5, 4.4, color="5c4140")
        frame.rod("paint", wheel - cross * 3, wheel + cross * 3, 6.58, 18, "35272a")
        for side in (-1, 1):
            axle = wheel + cross * side * 4.7
            frame.rod("paint", axle - cross * 0.65, axle + cross * 0.65, 7.52, 18, "c66d30")
            frame.rod("paint", axle, axle + cross * side * 1.1, 5.65, 16, "53363b")
            frame.rod("paint", axle, axle + cross * side * 1.72, 2.23, 10, "ffbe5a", alpha=0.16)
        # Two strand guides pass through outriggers on each cage.
        bed = site(x, z, high(floor, x, z, 9) + 20)
        frame.box("paint", (15.4, 3.8, 2.62), bed, color="71432f")
        for side in (-1, 1):
            axle = bed + axis * side * 6.6
            frame.beam("paint", axle, wheel + axis * side * 6.6, 0.47, color="b77946")
            frame.box("paint", (1.7, 4.2, 4.22), axle, color="9a5c39")
            frame.box("paint", (2.73, 2.29, 1.32), axle - UP * 2.18, color="ffa83a", alpha=0.12)
        common.empty("Gantry_Stop%d" % index, bed - UP * 2, root)
        common.empty("HoistLow_%d" % index, bed + UP * 10, root)
        common.empty("HoistHigh_%d" % index, site(x, z, run), root)
    # Open octagonal basket with paired guide shoes, clamped around the mined seam.
    for height in (-6.35, 5.4):
        ring = UP * height
        cage.rod("paint", ring - UP * 1.02, ring + UP * 0.81, 6.48, 8, "6e372d", 5.48)
        cage.rod("paint", ring - UP * 0.64, ring - UP * 0.19, 6.61, 8, "ffc46b", alpha=0.23)
        for side in (-1, 1):
            cage.box("paint", (2.7, 3.14, 2.9), ring + axis * side * 6.45, color="a26637")
    for i in range(8):
        a = i * tau / 8
        centre = site(cos(a), sin(a), 0) * 5.78
        cage.beam("paint", centre - UP * 6.51, centre + UP * 5.53, 0.93, color="b76538")
        joint = centre + UP * 5.26
        cage.beam("paint", joint, UP * 8.3, 0.83, color="643535")
        if i % 2:
            cage.beam("paint", centre - UP * 5.99, centre + UP * 5.28, 0.36, color="ffd188", alpha=0.26)
    rng = Random(4943)
    for i in range(6):
        a = i * tau / 6
        foot = site(cos(a), sin(a), 0)
        tooth(
            cage,
            rng,
            foot * 1.7 - UP * 5.6,
            foot * 3.72 + UP * rng.uniform(1.6, 5.44),
            rng.uniform(1.61, 2.53),
            gem=(plan is not SINK),
            gem_shape=(plan is SINK),
            beds=BASALT if plan is SINK else None,
        )
    cage.rod("paint", -UP * 7.2, -UP * 7.8, 3.93, 8, "fba449", alpha=0.1)


def _ensure_signed_outward(bm):
    """Orient every closed manifold component strictly outward by exact signed volume."""
    import collections
    bm.faces.ensure_lookup_table()
    visited = set()
    for f0 in bm.faces:
        if f0.index in visited:
            continue
        comp = []
        q = collections.deque([f0])
        visited.add(f0.index)
        closed = True
        while q:
            f = q.popleft()
            comp.append(f)
            for e in f.edges:
                if len(e.link_faces) != 2:
                    closed = False
                else:
                    for nf in e.link_faces:
                        if nf.index not in visited:
                            visited.add(nf.index)
                            q.append(nf)
        if not closed:
            continue
        bmesh.ops.recalc_face_normals(bm, faces=comp)
        vol = 0.0
        for f in comp:
            vs = [v.co for v in f.verts]
            for i in range(1, len(vs) - 1):
                vol += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
        if vol < 0.0:
            bmesh.ops.reverse_faces(bm, faces=comp)


def exports(out, label, items, parent):
    for part in items:
        if label == "sinkhole_vault":
            _ensure_signed_outward(part.bm)
        part.to_object(parent=parent)
    count = common.tri_total(parent)
    print("TRIS", label, count)
    assert count <= 16000 and len(items) <= 5, (label, count, len(items))
    common.export(parent, str(out / (label + ".glb")), recalc_closed=(label != "sinkhole_vault"))


def build(out, key, design, beds):
    common.reset()
    rng = Random(20213)
    floor = Ground(Path(common.SKETCH) / ("assets/park/park_" + key + "/ground.bin"))
    dome = common.Part("BrokenArch")
    minerals = common.Part("PendantStone")
    steel = common.Part("GantryRail")
    beyond = common.Part("RailBeyond")
    hangers = common.Part("RailHangers")
    bucket = common.Part("SuspendedSkip")
    trolley = common.Part("CarrierWheels")
    bridge = common.Part("WindingBridge")
    cage = common.Part("HoistCage")
    for part in [dome, minerals, steel, beyond, hangers, trolley, bucket, bridge, cage]:
        part.slots = ["paint"]
    root = common.empty("Gallery")
    vault(dome, floor, design["vents"], beds, rng)
    shell = surface(dome)
    lamps = []
    veins = []
    seam(minerals, floor, shell, rng, design["keys"], beds, veins, root)
    rail(steel, beyond, hangers, floor, shell, design, root, lamps, veins)
    working_lights(steel, beyond, hangers, floor, shell, design, root, lamps)
    car(trolley, bucket, blue_accents=(design is not SINK))
    winder(bridge, cage, shell, floor, design, root)
    for i, (x, z, w, d) in enumerate(design["vents"]):
        at = site(x, z, floor.h(x, z))
        assert shell.ray_cast(at, UP, 390)[0] is None, ("closed", key, x, z)
        common.empty("Rift_%02d" % i, at, root)
        lamps.append((at + UP * 73, 185))
    ceiling = common.empty("Ceiling")
    warm, cool = [], []
    side_galleries(dome, bridge, floor, shell, design["spurs"], beds, ceiling, warm, cool)
    for part in (steel, beyond, hangers, bucket, trolley, bridge, cage):
        uv = part.bm.loops.layers.uv.new()
        part.bm.normal_update()
        for polygon in part.bm.faces:
            axis = max(range(3), key=lambda k: abs(polygon.normal[k]))
            for loop in polygon.loops:
                q = loop.vert.co
                loop[uv].uv = q[(axis + 1) % 3] / 5.5, q[(axis + 2) % 3] / 5.5
    light_rock(dome, lamps + warm, veins + cool, rng)
    light_rock(minerals, lamps, veins, rng)
    exports(out, key + "_vault", [dome, bridge, cage], ceiling)
    exports(out, key + "_lodes", [minerals], common.empty("Crust"))
    exports(out, key + "_haulage", [steel, hangers, bucket, trolley] + ([beyond] if beyond.bm.faces else []), root)


if __name__ == "__main__":
    a = common.args()
    folder = Path(a["out"] or Path(common.MODELS) / "dig")
    only = a.get("only", "")
    if not only or only == "pit":
        build(folder, "pit", PIT, SANDSTONE)
    if not only or only == "sinkhole":
        build(folder, "sinkhole", SINK, BASALT)
