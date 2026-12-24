"""The leaf atlases and the barks of the plants, drawn from nothing.

  blender -b --python-exit-code 1 -P tools/blender/plants/textures.py

Writes assets/plants/w1_leaf.png (colour + cut-out), w1_leaf_n.png, w1_bark.png and
w1_bark_n.png, the grey cottonwood bark, the pale root skin w2_root, the saguaro hide and the four-square
atlases w1_broad and w2_cave. tiles.py names the squares; models.py reads it.
"""
import math
import os
import random
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import paint  # noqa: E402
import tiles  # noqa: E402
from tiles import ATLAS, BROAD, TILE, TILES  # noqa: E402

OUT = os.path.normpath(os.path.join(HERE, "..", "..", "..", "assets", "plants"))


def pick(rng, colors, spread=8.0):
    c = rng.choice(colors)
    k = rng.uniform(-spread, spread)
    return (c[0] + k, c[1] + k, c[2] + k * 0.8)


def curve(rng, start, heading, length, steps, bend, z, rise=0.0):
    pts = [(start[0], start[1], z)]
    x, y = start
    step = length / steps
    for i in range(steps):
        heading += bend + rng.uniform(-0.08, 0.08)
        x += math.cos(heading) * step
        y += math.sin(heading) * step
        pts.append((x, y, z + rise * (i + 1) / steps))
    return pts, heading


def heading_at(pts, i):
    a, b = pts[max(0, i - 1)], pts[min(len(pts) - 1, i + 1)]
    return math.atan2(b[1] - a[1], b[0] - a[0])


NEEDLE = [(96, 112, 80), (112, 128, 94), (82, 99, 70), (104, 116, 80), (122, 138, 104)]
NEEDLE_NEW = [(134, 146, 96), (146, 152, 104)]
NEEDLE_DEAD = [(168, 132, 78), (148, 112, 70), (178, 152, 102)]
TWIG = [(104, 90, 76), (122, 110, 96), (90, 76, 64)]


def needle(sheet, rng, root, angle, length, z, color, width=1.55):
    pts, _ = curve(rng, root, angle, length, 3, rng.uniform(-0.09, 0.09), z, rng.uniform(-6, 10))
    tip = (min(color[0] + 26, 255), min(color[1] + 24, 255), min(color[2] + 12, 255))
    sheet.path(pts, width, width * 0.55, (color[0] - 14, color[1] - 12, color[2] - 10), tip)


def needles(rng, seed, live=1.0):
    """A pinyon spray: a forked twig, needles in pairs along it and a brush at each tip."""
    sheet = paint.Sheet(TILE, TILE)
    main, _ = curve(rng, (TILE * 0.5, 4), math.pi / 2 + rng.uniform(-0.15, 0.15), TILE * 0.66, 7, rng.uniform(-0.04, 0.04), 0)
    twigs = [(main, 8.0, 3.2)]
    for i, t in enumerate((0.16, 0.3, 0.44, 0.57, 0.68, 0.8)):
        k = int(t * (len(main) - 1))
        side = 1 if i % 2 == 0 else -1
        a = heading_at(main, k) + side * rng.uniform(0.6, 1.1)
        length = TILE * rng.uniform(0.2, 0.36) * (1.0 - 0.3 * t)
        sub, _ = curve(rng, main[k][:2], a, length, 4, -side * rng.uniform(0.02, 0.14), rng.uniform(-30, 30))
        twigs.append((sub, 4.6, 2.4))
    for pts, r0, r1 in twigs:
        c = pick(rng, TWIG)
        sheet.path(pts, r0, r1, c, pick(rng, TWIG))
    for pts, _r0, _r1 in twigs:
        z0 = pts[0][2]
        base = pick(rng, NEEDLE, 6)
        for i in range(1, len(pts)):
            a, b = pts[i - 1], pts[i]
            along = heading_at(pts, i)
            span = math.hypot(b[0] - a[0], b[1] - a[1])
            for _ in range(int(span / 6.0)):
                if rng.random() > 0.82 * live:
                    continue
                t = rng.random()
                root = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
                dead = rng.random() < 0.07
                color = pick(rng, NEEDLE_DEAD if dead else [base, base, pick(rng, NEEDLE)])
                for _pair in range(2):
                    spread = rng.choice((-1, 1)) * rng.uniform(0.35, 1.15)
                    needle(sheet, rng, root, along + spread, rng.uniform(40, 68), z0 + rng.uniform(-18, 26), color)
        tip = pts[-1][:2]
        along = heading_at(pts, len(pts) - 1)
        for _ in range(int(30 * live)):
            color = pick(rng, NEEDLE_NEW if rng.random() < 0.3 else [base, pick(rng, NEEDLE)])
            needle(sheet, rng, tip, along + rng.uniform(-1.25, 1.25), rng.uniform(34, 66), z0 + rng.uniform(0, 30), color)
    return sheet.resolve(shade=0.5, reach=13, seed=seed)


SAGE = [(158, 166, 146), (140, 150, 128), (174, 178, 160), (126, 136, 114), (164, 170, 154)]
SAGE_STEM = [(146, 134, 114), (124, 112, 96), (160, 150, 132)]


def sage_leaf(sheet, rng, root, angle, length, z, color):
    ca, sa = math.cos(angle), math.sin(angle)
    mid = (root[0] + ca * length * 0.55, root[1] + sa * length * 0.55, z + 4)
    tip = (root[0] + ca * length, root[1] + sa * length, z + rng.uniform(0, 8))
    wide = length * rng.uniform(0.1, 0.15)
    sheet.capsule((root[0], root[1], z), mid, 1.1, wide * 0.8, (color[0] - 18, color[1] - 16, color[2] - 14), color, 0.35)
    sheet.capsule(mid, tip, wide * 0.8, wide, color, (color[0] + 16, color[1] + 16, color[2] + 14), 0.35)
    for side in (-0.55, 0.55):
        lobe = (tip[0] + math.cos(angle + side) * wide, tip[1] + math.sin(angle + side) * wide, tip[2])
        sheet.capsule(tip, lobe, wide * 0.6, wide * 0.35, color, (color[0] + 18, color[1] + 18, color[2] + 16), 0.35)


def sage(rng, seed):
    """A sagebrush sprig: upright pale stems crowded with small silver leaves."""
    sheet = paint.Sheet(TILE, TILE)
    stems = []
    for i in range(7):
        spread = (i - 3) * 0.17 + rng.uniform(-0.1, 0.1)
        start = (TILE * 0.5 + (i - 3) * 5, 4)
        pts, _ = curve(rng, start, math.pi / 2 - spread, TILE * rng.uniform(0.55, 0.9), 7, spread * 0.03 + rng.uniform(-0.05, 0.05), rng.uniform(-40, 40))
        stems.append(pts)
        sheet.path(pts, 5.2, 1.8, pick(rng, SAGE_STEM), pick(rng, SAGE_STEM))
    for pts in stems:
        z0 = pts[0][2]
        base = pick(rng, SAGE, 6)
        for i in range(1, len(pts)):
            a, b = pts[i - 1], pts[i]
            along = heading_at(pts, i)
            count = 3 + i
            for _ in range(count):
                if i < 2 and rng.random() < 0.7:
                    continue
                t = rng.random()
                root = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
                dead = rng.random() < 0.06
                color = pick(rng, [(150, 130, 96)] if dead else [base, pick(rng, SAGE)])
                sage_leaf(sheet, rng, root, along + rng.choice((-1, 1)) * rng.uniform(0.3, 1.1), rng.uniform(24, 46), z0 + rng.uniform(-10, 22), color)
        if rng.random() < 0.55:
            tip = pts[-1]
            along = heading_at(pts, len(pts) - 1)
            top, _ = curve(rng, tip[:2], along, TILE * 0.1, 3, 0.0, tip[2])
            sheet.path(top, 1.8, 1.0, (150, 138, 100), (170, 158, 112))
            for p in top:
                for _ in range(5):
                    at = (p[0] + rng.uniform(-9, 9), p[1] + rng.uniform(-9, 9), p[2] + rng.uniform(0, 8))
                    sheet.capsule(at, (at[0] + 2, at[1] + 4, at[2]), 3.0, 2.0, pick(rng, [(178, 164, 108), (158, 146, 100)]))
    return sheet.resolve(shade=0.45, reach=12, seed=seed)


DEAD = [(146, 136, 124), (120, 110, 100), (166, 156, 142), (100, 90, 80)]


def dead_twigs(rng, seed):
    sheet = paint.Sheet(TILE, TILE)

    def branch(start, angle, length, width, z, depth):
        pts, end = curve(rng, start, angle, length, 4, rng.uniform(-0.2, 0.2), z)
        sheet.path(pts, width, width * 0.55, pick(rng, DEAD), pick(rng, DEAD))
        if depth <= 0:
            return
        for k in (1, 2, 3, 4):
            if rng.random() < 0.7:
                a = heading_at(pts, k) + rng.choice((-1, 1)) * rng.uniform(0.5, 1.2)
                branch(pts[k][:2], a, length * rng.uniform(0.35, 0.6), width * 0.55, z + rng.uniform(-12, 12), depth - 1)

    for spread in (-0.45, 0.05, 0.5):
        branch((TILE * 0.5, 4), math.pi / 2 + spread, TILE * rng.uniform(0.45, 0.6), 6.5, rng.uniform(-10, 10), 3)
    return sheet.resolve(shade=0.4, reach=8, seed=seed)


def litter(rng, seed):
    """What has dropped under a plant, seen from above; thins out to nothing at the rim."""
    sheet = paint.Sheet(TILE, TILE)
    colors = [(132, 100, 68), (104, 80, 58), (158, 128, 88), (88, 70, 54), (170, 146, 106), (120, 110, 96)]
    mid = TILE * 0.5
    for _ in range(5200):
        r = abs(rng.gauss(0.0, 0.2)) * TILE
        a = rng.uniform(0, math.tau)
        if r > TILE * 0.47:
            continue
        at = (mid + math.cos(a) * r, mid + math.sin(a) * r)
        heading = rng.uniform(0, math.tau)
        z = rng.uniform(0, 24)
        kind = rng.random()
        if kind < 0.82:
            pts, _ = curve(rng, at, heading, rng.uniform(16, 34), 2, rng.uniform(-0.2, 0.2), z)
            sheet.path(pts, 1.3, 0.8, pick(rng, colors))
        elif kind < 0.93:
            pts, _ = curve(rng, at, heading, rng.uniform(30, 70), 3, rng.uniform(-0.25, 0.25), z)
            sheet.path(pts, 3.0, 1.4, pick(rng, DEAD))
        else:
            to = (at[0] + math.cos(heading) * 8, at[1] + math.sin(heading) * 8, z)
            sheet.capsule((at[0], at[1], z), to, rng.uniform(4, 9), rng.uniform(3, 7), pick(rng, colors), None, 0.3)
    return sheet.resolve(shade=0.55, reach=9, seed=seed)


STRAW = [(206, 182, 128), (190, 164, 108), (218, 198, 148), (172, 146, 96), (196, 176, 130)]


def blades(rng, seed):
    """Eight blade skins side by side, base at the bottom. The mesh gives the outline."""
    sheet = paint.Sheet(TILE, TILE)
    width = TILE / 8
    bases = [(118, 122, 80), (128, 108, 72), (134, 130, 90), (112, 96, 70), (140, 122, 84), (104, 112, 76), (150, 134, 98), (126, 116, 100)]
    tops = [STRAW[0], STRAW[1], STRAW[2], STRAW[3], STRAW[4], STRAW[1], STRAW[2], (176, 168, 152)]
    for i in range(8):
        x = i * width + width * 0.5
        for k in range(16):
            y0, y1 = k * TILE / 16, (k + 1) * TILE / 16
            t0, t1 = min(1.0, k / 16 * 1.7), min(1.0, (k + 1) / 16 * 1.7)
            c0 = tuple(bases[i][j] + (tops[i][j] - bases[i][j]) * t0 for j in range(3))
            c1 = tuple(bases[i][j] + (tops[i][j] - bases[i][j]) * t1 for j in range(3))
            sheet.capsule((x, y0, 0), (x, y1, 0), width * 0.62, width * 0.62, c0, c1, 0.25)
        for _ in range(9):
            vx = x + rng.uniform(-width * 0.42, width * 0.42)
            y0 = rng.uniform(0, TILE * 0.7)
            shade = rng.uniform(-26, 24)
            c = tuple(tops[i][j] + shade for j in range(3))
            sheet.capsule((vx, y0, 14), (vx + rng.uniform(-2, 2), y0 + rng.uniform(60, 260), 14), 0.8, 0.8, c, None, 0.4)
        for _ in range(14):
            sx, sy = x + rng.uniform(-width * 0.4, width * 0.4), rng.uniform(0, TILE)
            sheet.capsule((sx, sy, 20), (sx, sy + rng.uniform(1, 7), 20), 1.3, 1.0, (112, 88, 62))
    return sheet.resolve(shade=0.1, reach=6, grain=0.1, seed=seed)


def seed_head(rng, seed):
    sheet = paint.Sheet(TILE, TILE)
    stalk, _ = curve(rng, (TILE * 0.5, 2), math.pi / 2 + rng.uniform(-0.06, 0.06), TILE * 0.9, 9, rng.uniform(-0.03, 0.03), 0)
    sheet.path(stalk, 5.0, 2.0, (190, 168, 116), (204, 186, 138))
    for i in range(3, len(stalk)):
        for side in (-1, 1):
            a = heading_at(stalk, i) + side * rng.uniform(0.2, 0.55)
            start = (stalk[i][0] + rng.uniform(-3, 3), stalk[i][1] + rng.uniform(-26, 12))
            end = (start[0] + math.cos(a) * 46, start[1] + math.sin(a) * 46, rng.uniform(-6, 10))
            body = pick(rng, [(214, 196, 148), (192, 168, 118), (226, 212, 170)])
            sheet.capsule((start[0], start[1], 2), end, 7.0, 2.6, (body[0] - 30, body[1] - 30, body[2] - 26), body)
            awn, _ = curve(rng, end[:2], a + rng.uniform(-0.1, 0.1), 40, 2, side * 0.05, end[2])
            sheet.path(awn, 1.3, 0.8, body)
    return sheet.resolve(shade=0.3, reach=8, seed=seed)


def clump(rng, seed):
    """A whole bunch of grass from the side, for the far steps."""
    sheet = paint.Sheet(TILE, TILE)
    for i in range(300):
        side = rng.gauss(0.0, 0.34)
        start = (TILE * 0.5 + side * TILE * 0.16, 2)
        angle = math.pi / 2 - side * rng.uniform(0.9, 1.8)
        length = TILE * rng.uniform(0.4, 0.86)
        pts, _ = curve(rng, start, angle, length, 6, -side * rng.uniform(0.04, 0.2), rng.uniform(-60, 60))
        c = pick(rng, STRAW, 12)
        sheet.path(pts, 3.4, 1.1, (c[0] - 70, c[1] - 62, c[2] - 46), c)
    return sheet.resolve(shade=0.5, reach=16, seed=seed)


def dry_leaf(rng, seed):
    """One fallen leaf, seen flat, curled a little: what drifts down under the trees."""
    sheet = paint.Sheet(TILE, TILE)
    body = pick(rng, [(164, 122, 66), (146, 98, 54), (180, 146, 80)], 6)
    dark = (body[0] - 30, body[1] - 28, body[2] - 18)
    spine, _ = curve(rng, (TILE * 0.5, TILE * 0.1), math.pi / 2 + rng.uniform(-0.12, 0.12), TILE * 0.82, 16, rng.uniform(-0.035, 0.035), 0)
    for i in range(len(spine) - 1):
        t0, t1 = i / (len(spine) - 1), (i + 1) / (len(spine) - 1)
        # Broad below the middle and drawn out to a point.
        r0, r1 = (TILE * 0.24 * math.sin(math.pi * t ** 0.72) ** 0.9 * (1.0 + 0.07 * (i % 2)) + 3.0 for t in (t0, t1))
        sheet.capsule(spine[i], spine[i + 1], r0, r1, pick(rng, [body], 9), pick(rng, [body], 9), 0.12)
    for i in range(2, len(spine) - 2, 2):
        for side in (-1, 1):
            t = i / (len(spine) - 1)
            reach = TILE * 0.2 * math.sin(math.pi * t ** 0.72)
            vein, _ = curve(rng, spine[i][:2], heading_at(spine, i) + side * 0.85, reach, 3, -side * 0.08, 60)
            sheet.path(vein, 2.6, 1.0, dark)
    sheet.path([(p[0], p[1], 64) for p in spine], 6.0, 1.6, dark)
    sheet.path([(TILE * 0.5, 6, 0), (spine[0][0], spine[0][1], 0)], 4.0, 5.0, dark)
    return sheet.resolve(shade=0.25, reach=10, grain=0.16, seed=seed)


# Late December: what a cottonwood still holds is yellow going to brown.
COTTON = [(196, 160, 66), (184, 142, 58), (170, 126, 54), (206, 176, 82), (146, 106, 52), (124, 92, 50)]


def cotton_leaf(sheet, rng, root, angle, length, z, color):
    """Broad just above the stalk and drawn out to a point, with a toothed edge."""
    dark = (color[0] - 40, color[1] - 36, color[2] - 18)
    spine, _ = curve(rng, root, angle, length, 9, rng.uniform(-0.04, 0.04), z, rng.uniform(-8, 8))
    for i in range(len(spine) - 1):
        r0, r1 = (length * 0.44 * math.sin(math.pi * min(1.0, 0.06 + t) ** 0.62) ** 1.1 * (1.0 + 0.1 * (i % 2)) + 0.8
                  for t in (i / (len(spine) - 1), (i + 1) / (len(spine) - 1)))
        sheet.capsule(spine[i], spine[i + 1], r0, r1, color, None, 0.12)
    for i in (2, 4, 6):
        for side in (-1, 1):
            vein, _ = curve(rng, spine[i][:2], heading_at(spine, i) + side * 0.8, length * 0.26, 2, -side * 0.1, z + 9)
            sheet.path(vein, 1.0, 0.6, dark)
    sheet.path([(p[0], p[1], p[2] + 9) for p in spine[:-1]], 1.8, 0.6, dark)


def cottonwood_spray(rng, seed):
    """A forked twig with its last leaves, each on a long flat stalk, so they shiver."""
    sheet = paint.Sheet(TILE, TILE)
    main, _ = curve(rng, (TILE * 0.5, 4), math.pi / 2 + rng.uniform(-0.2, 0.2), TILE * 0.72, 8, rng.uniform(-0.05, 0.05), 0)
    twigs = [main]
    for i, at in enumerate((2, 3, 4, 5, 6)):
        side = 1 if i % 2 == 0 else -1
        sub, _ = curve(rng, main[at][:2], heading_at(main, at) + side * rng.uniform(0.7, 1.15), TILE * rng.uniform(0.18, 0.34),
                       4, -side * rng.uniform(0.02, 0.12), rng.uniform(-30, 30))
        twigs.append(sub)
    bark_colors = [(150, 138, 120), (128, 116, 100), (170, 158, 136)]
    for k, pts in enumerate(twigs):
        sheet.path(pts, 6.0 if k == 0 else 3.4, 1.8, pick(rng, bark_colors), pick(rng, bark_colors))
    for pts in twigs:
        for i in range(1, len(pts)):
            for _ in range(rng.choice((1, 1, 2))):
                root = pts[i][:2]
                way = heading_at(pts, i) + rng.uniform(-1.6, 1.6)
                stalk, _ = curve(rng, root, way, rng.uniform(16, 34), 2, rng.uniform(-0.25, 0.25), pts[i][2] + rng.uniform(-30, 30))
                sheet.path(stalk, 1.3, 1.0, (150, 128, 74))
                length = rng.uniform(40, 62)
                end = stalk[-1]
                if not (length < end[0] < TILE - length and length < end[1] < TILE - length):
                    continue
                cotton_leaf(sheet, rng, end[:2], way + rng.uniform(-0.7, 0.7), length, end[2], pick(rng, COTTON, 10))
    return sheet.resolve(shade=0.35, reach=10, grain=0.12, seed=seed)


def rabbit_fan(rng, seed):
    """Rabbitbrush in December: a fan of thin grey-green stems, each topped with the pale
    fluff its flowers left."""
    sheet = paint.Sheet(TILE, TILE)
    stems = [(146, 150, 112), (166, 164, 124), (128, 128, 98), (182, 176, 138)]
    fluff = [(216, 198, 146), (196, 172, 116), (230, 218, 178), (170, 144, 94)]
    for k in range(26):
        lean = (k / 25 - 0.5) * 1.25 + rng.uniform(-0.1, 0.1)
        length = TILE * rng.uniform(0.62, 0.86) * (1.0 - abs(lean) * 0.18)
        root = (TILE * 0.5 + rng.uniform(-22, 22), 4)
        pts, _ = curve(rng, root, math.pi / 2 - lean, length, 7, rng.uniform(-0.03, 0.03), rng.uniform(-30, 30))
        sheet.path(pts, 3.4, 1.4, pick(rng, stems), pick(rng, stems))
        for at in (3, 4, 5):
            if rng.random() < 0.7:
                side, _ = curve(rng, pts[at][:2], heading_at(pts, at) + rng.choice((-1, 1)) * rng.uniform(0.3, 0.6),
                                length * rng.uniform(0.14, 0.26), 3, 0.02, pts[at][2])
                sheet.path(side, 1.8, 0.9, pick(rng, stems), pick(rng, stems))
        end = pts[-1]
        for _ in range(rng.randint(3, 5)):
            cx, cy = end[0] + rng.uniform(-18, 18), end[1] + rng.uniform(-20, 12)
            if not (20 < cx < TILE - 20 and 20 < cy < TILE - 20):
                continue
            sheet.path([(end[0], end[1], end[2]), (cx, cy, end[2] + 4)], 1.2, 0.8, stems[0], stems[1])
            color = pick(rng, fluff, 10)
            for _ in range(16):
                a, r = rng.uniform(0, math.tau), rng.uniform(5, 15)
                sheet.capsule((cx, cy, end[2] + 10), (cx + math.cos(a) * r, cy + math.sin(a) * r, end[2] + rng.uniform(0, 22)),
                              1.7, 0.7, color, None, 0.15)
    return sheet.resolve(shade=0.3, reach=9, grain=0.14, seed=seed)


LEAFLET = [(94, 126, 58), (80, 112, 50), (108, 138, 68), (70, 98, 46)]
LEAFLET_DRY = [(196, 186, 138), (146, 112, 72), (168, 140, 88)]
STALK = [(46, 34, 30), (62, 44, 34)]


def leaflet(sheet, rng, root, angle, size, z, color):
    """A maidenhair leaflet: a little fan of blunt lobes on a hair of a stalk."""
    end = (root[0] + math.cos(angle) * size * 0.3, root[1] + math.sin(angle) * size * 0.3, z)
    sheet.path([root, end], 1.0, 0.8, STALK[0])
    dark = (color[0] - 26, color[1] - 30, color[2] - 16)
    for k, turn in enumerate((-0.95, -0.48, 0.0, 0.48, 0.95)):
        reach = size * rng.uniform(0.62, 0.8)
        tip = (end[0] + math.cos(angle + turn) * reach, end[1] + math.sin(angle + turn) * reach, z + rng.uniform(1, 6) + k)
        sheet.capsule(end, tip, 1.4, size * 0.19, dark, pick(rng, [color], 7), 0.14)


def frond(rng, seed, dry):
    """One maidenhair frond, foot at the bottom: black stalks, fans of leaflets, gaps."""
    sheet = paint.Sheet(TILE, TILE)
    stem, _ = curve(rng, (TILE * 0.5, 2), math.pi / 2 + rng.uniform(-0.08, 0.08), TILE * 0.86, 14, rng.uniform(-0.02, 0.02), 0)
    sheet.path(stem, 3.6, 1.2, STALK[1], STALK[0])
    for i in range(3, len(stem)):
        side = 1 if i % 2 else -1
        t = i / (len(stem) - 1)
        branch, _ = curve(rng, stem[i][:2], heading_at(stem, i) + side * rng.uniform(0.85, 1.2),
                          TILE * (0.36 - 0.24 * t) * rng.uniform(0.85, 1.1), 4, -side * rng.uniform(0.02, 0.1), rng.uniform(-24, 24))
        sheet.path(branch, 1.8, 0.8, STALK[0])
        for j in range(1, len(branch)):
            for turn in ((-1, 1) if j < len(branch) - 1 else (0,)):
                dead = rng.random() < dry
                color = pick(rng, LEAFLET_DRY if dead else LEAFLET, 8)
                leaflet(sheet, rng, branch[j], heading_at(branch, j) + turn * rng.uniform(0.8, 1.2), rng.uniform(28, 40),
                        branch[j][2] + rng.uniform(-8, 14), color)
    leaflet(sheet, rng, stem[-1], heading_at(stem, len(stem) - 1), 38.0, stem[-1][2] + 8, pick(rng, LEAFLET, 8))
    return sheet.resolve(shade=0.25, reach=9, grain=0.1, seed=seed)


def moss(rng, seed):
    """Moss from above: thousands of tiny shoots, thinning to a ragged edge."""
    sheet = paint.Sheet(TILE, TILE)
    greens = [(72, 80, 42), (88, 92, 48), (56, 64, 36), (100, 98, 58), (84, 72, 46)]
    lobes = [(rng.uniform(0.02, 0.07), rng.randrange(3, 9), rng.uniform(0, math.tau)) for _ in range(3)]
    for _ in range(11000):
        a, r = rng.uniform(0, math.tau), math.sqrt(rng.random())
        edge = 0.8 + sum(k * math.sin(n * a + w) for k, n, w in lobes)
        x, y = TILE * (0.5 + 0.47 * r * math.cos(a)), TILE * (0.5 + 0.47 * r * math.sin(a))
        # The rock shows through more and more toward the edge, in blotches, and a few
        # lone tufts sit beyond it.
        bare = min(1.0, max(0.0, (r / edge - 0.45) / 0.6))
        blotch = math.sin(x * 0.083 + math.sin(y * 0.051) * 2.0) * math.sin(y * 0.071 + math.sin(x * 0.047) * 2.0)
        if blotch < bare * 1.7 - 0.85 and rng.random() < 0.985:
            continue
        if r > edge and rng.random() < 0.9:
            continue
        # Patches of one green, as cushions of one plant.
        patch = math.sin(x * 0.031 + 1.7) + math.sin(y * 0.027 - 0.6) + math.sin((x + y) * 0.019)
        color = pick(rng, [greens[int((patch + 3.0) * 0.82) % len(greens)]] * 2 + greens, 9)
        way, length = rng.uniform(0, math.tau), rng.uniform(4, 11)
        sheet.capsule((x, y, patch * 9 + rng.uniform(-6, 6)), (x + math.cos(way) * length, y + math.sin(way) * length, patch * 9 + rng.uniform(2, 12)),
                      3.2, 1.2, (color[0] - 20, color[1] - 20, color[2] - 10), color, 0.8)
    return sheet.resolve(shade=0.55, reach=12, grain=0.18, seed=seed)


def root_hair(rng, seed):
    """The pale threads that hang off a root, thickest at the top."""
    sheet = paint.Sheet(TILE, TILE)
    pale = [(150, 134, 110), (132, 116, 94), (166, 152, 128)]
    for _ in range(30):
        x, y = TILE * (0.5 + rng.gauss(0.0, 0.14)), TILE - rng.uniform(4, 90)
        pts, _ = curve(rng, (x, y), -math.pi / 2 + rng.uniform(-0.3, 0.3), rng.uniform(TILE * 0.2, y - 10), 9, rng.uniform(-0.03, 0.03),
                       rng.uniform(-30, 30))
        sheet.path(pts, rng.uniform(3.2, 6.0), 1.6, pick(rng, pale), pick(rng, pale))
        for i in range(1, len(pts) - 1, 2):
            side, _ = curve(rng, pts[i][:2], heading_at(pts, i) + rng.choice((-1, 1)) * rng.uniform(0.4, 1.0), rng.uniform(14, 44), 3,
                            0.05, pts[i][2])
            sheet.path(side, 2.4, 1.4, pick(rng, pale))
    return sheet.resolve(shade=0.3, reach=8, grain=0.12, seed=seed)


def root_bark():
    """A young root's skin: pale, smooth, with long stringy creases. Wraps both ways."""
    w, h = 256, 512
    rng = random.Random(83)
    sheet = paint.Sheet(w, h, wrap=True)
    for x in range(0, w, 12):
        for y in range(0, h, 70):
            sheet.capsule((x, y, -20), (x, y + 100, -20), 10, 10, pick(rng, [(222, 184, 134), (206, 168, 118)]), None, 0.2)
    skins = [(250, 214, 160), (234, 194, 140), (255, 232, 186), (214, 170, 116)]
    for _ in range(260):
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        length = rng.uniform(40, 150)
        sheet.path([(x, y, 0), (x + rng.uniform(-6, 6), y + length * 0.5, rng.uniform(0, 8)), (x + rng.uniform(-9, 9), y + length, 0)],
                   rng.uniform(3, 8), rng.uniform(2, 6), pick(rng, skins, 12), pick(rng, skins, 12), 0.5)
    for _ in range(120):
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        sheet.capsule((x, y, 14), (x + rng.uniform(4, 14), y + rng.uniform(-2, 2), 14), 1.6, 1.0, (136, 112, 84), None, 0.2)
    rgb, _alpha, normal = sheet.resolve(shade=0.35, reach=8, grain=0.14, seed=84)
    paint.write_png(os.path.join(OUT, "w2_root.png"), np.round(rgb).astype(np.uint8))
    paint.write_png(os.path.join(OUT, "w2_root_n.png"), np.round((normal * 0.5 + 0.5) * 255).astype(np.uint8))


def cave_atlas():
    makers = {tiles.FRONDS[0]: lambda r, s: frond(r, s, 0.03), tiles.FRONDS[1]: lambda r, s: frond(r, s, 0.3),
              tiles.MOSS: moss, tiles.HAIR: root_hair}
    four_squares("w2_cave", 3000, makers)


def four_squares(name, first_seed, makers):
    color = np.zeros((BROAD, BROAD, 4), np.uint8)
    normal = np.full((BROAD, BROAD, 3), (128, 128, 255), np.uint8)
    for slot, make in makers.items():
        seed = first_seed + slot * 41
        rgb, alpha, n = make(random.Random(seed), seed)
        x, y = (slot % 2) * TILE, (slot // 2) * TILE
        color[y:y + TILE, x:x + TILE, :3] = np.round(rgb).astype(np.uint8)
        color[y:y + TILE, x:x + TILE, 3] = np.round(alpha * _margin(TILE, 6) * 255).astype(np.uint8)
        normal[y:y + TILE, x:x + TILE] = np.round((n * 0.5 + 0.5) * 255).astype(np.uint8)
        print(name, "tile", slot, "cover %.2f" % alpha.mean(), flush=True)
    paint.write_png(os.path.join(OUT, name + ".png"), color)
    paint.write_png(os.path.join(OUT, name + "_n.png"), normal)


def broad_atlas():
    four_squares("w1_broad", 2000, {slot: rabbit_fan if slot == tiles.RABBIT else cottonwood_spray for slot in range(4)})


def cottonwood_bark():
    """Old cottonwood: thick grey ridges, never two alike, that run up the trunk, wander,
    fork into each other and leave long furrows between them."""
    w, h = 512, 1024
    rng = random.Random(91)
    sheet = paint.Sheet(w, h, wrap=True)
    for x in range(0, w, 44):
        for y in range(0, h, 110):
            sheet.capsule((x, y, -34), (x, y + 150, -34), 32, 32, pick(rng, [(122, 110, 96), (108, 98, 86), (134, 122, 106)]), None, 0.1)
    greys = [(166, 158, 144), (184, 176, 162), (148, 140, 128), (196, 188, 172), (160, 148, 130)]
    lanes = []
    x = 0.0
    while x < w - 30:
        lanes.append(x)
        x += rng.uniform(46, 84)
    steps = 24
    paths = []
    for lane in lanes:
        walk = [lane]
        for _ in range(steps - 1):
            walk.append(walk[-1] + rng.uniform(-17, 17))
        # Ends where it began, so the tile repeats.
        walk = [p - (walk[-1] - lane) * i / (steps - 1) for i, p in enumerate(walk)]
        paths.append([(p, i * h / (steps - 1), rng.uniform(2, 16)) for i, p in enumerate(walk)])
    for pts in paths:
        thick = rng.uniform(12, 22)
        broken = rng.randrange(steps)
        for i, (p, q) in enumerate(zip(pts, pts[1:])):
            thick = max(9.0, min(25.0, thick + rng.uniform(-4, 4)))
            if i == broken:
                continue
            sheet.capsule(p, q, thick, thick * rng.uniform(0.85, 1.12), pick(rng, greys, 9), None, 0.6)
    for k, pts in enumerate(paths):
        over = paths[(k + 1) % len(paths)]
        shift = w if k == len(paths) - 1 else 0
        for i in rng.sample(range(1, steps - 4), 3):
            j = i + rng.randint(2, 3)
            a, b = pts[i], over[j]
            sheet.capsule((a[0], a[1], 4), (b[0] + shift, b[1], 4), rng.uniform(8, 13), rng.uniform(7, 11),
                          pick(rng, greys, 9), None, 0.55)
    for _ in range(1500):
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        length = rng.uniform(14, 70)
        c = pick(rng, greys, 14)
        sheet.path([(x, y, 20), (x + rng.uniform(-7, 7), y + length, 24)], rng.uniform(1.2, 3.2), 0.8,
                   (c[0] - 18, c[1] - 18, c[2] - 18), c, 0.5)
    for _ in range(220):
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        sheet.capsule((x, y, 34), (x + rng.uniform(8, 24), y + rng.uniform(-4, 4), 34), 1.4, 0.9, (116, 104, 90), None, 0.2)
    rgb, _alpha, normal = sheet.resolve(shade=0.5, reach=20, grain=0.16, seed=92)
    paint.write_png(os.path.join(OUT, "w1_bark_grey.png"), np.round(rgb).astype(np.uint8))
    paint.write_png(os.path.join(OUT, "w1_bark_grey_n.png"), np.round((normal * 0.5 + 0.5) * 255).astype(np.uint8))


MAKERS = {"needles": needles, "sage": sage, "dead": dead_twigs, "litter": litter, "blades": blades,
          "seed_head": seed_head, "clump": clump, "leaf": dry_leaf}


def atlas():
    color = np.zeros((ATLAS, ATLAS, 4), np.uint8)
    normal = np.full((ATLAS, ATLAS, 3), (128, 128, 255), np.uint8)
    for kind, slots in TILES.items():
        for variant, slot in enumerate(slots):
            seed = 1000 + slot * 37
            rng = random.Random(seed)
            rgb, alpha, n = MAKERS[kind](rng, seed)
            x, y = (slot % 4) * TILE, (slot // 4) * TILE
            # A clear margin keeps a tile's mipmaps out of its neighbour.
            edge = 1.0 if kind == "blades" else _margin(TILE, 6)
            color[y:y + TILE, x:x + TILE, :3] = np.round(rgb).astype(np.uint8)
            color[y:y + TILE, x:x + TILE, 3] = np.round(alpha * edge * 255).astype(np.uint8)
            normal[y:y + TILE, x:x + TILE] = np.round((n * 0.5 + 0.5) * 255).astype(np.uint8)
            print("tile", slot, kind, variant, "cover %.2f" % alpha.mean(), flush=True)
    paint.write_png(os.path.join(OUT, "w1_leaf.png"), color)
    paint.write_png(os.path.join(OUT, "w1_leaf_n.png"), normal)


def _margin(size, px):
    ramp = np.clip((np.minimum(np.arange(size), np.arange(size)[::-1]) - 2) / px, 0.0, 1.0)
    return np.minimum.outer(ramp, ramp)


def bark():
    """Juniper bark: long grey shreds that peel over darker furrows. Wraps both ways."""
    w, h = 512, 1024
    rng = random.Random(77)
    sheet = paint.Sheet(w, h, wrap=True)
    for x in range(0, w, 14):
        for y in range(0, h, 120):
            sheet.capsule((x + rng.uniform(-5, 5), y, -20), (x + rng.uniform(-5, 5), y + 150, -20), 14, 14,
                          pick(rng, [(72, 60, 50), (60, 50, 42), (86, 70, 56)]), None, 0.2)
    colors = [(128, 116, 104), (152, 140, 126), (108, 96, 86), (170, 160, 146), (120, 100, 82), (138, 130, 122)]
    for _ in range(1500):
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        length = rng.uniform(60, 300)
        width = rng.uniform(1.6, 6.5)
        z = rng.uniform(-6, 24)
        pts = [(x, y, z)]
        drift = rng.uniform(-0.05, 0.05)
        steps = 6
        for i in range(steps):
            x += drift * length / steps + rng.uniform(-3.5, 3.5) + math.sin(y * math.tau / h * 2) * 3.0
            y += length / steps
            pts.append((x, y, z + rng.uniform(-4, 6) + (10 if i == steps - 1 and rng.random() < 0.3 else 0)))
        c = pick(rng, colors, 10)
        sheet.path(pts, width, width * rng.uniform(0.3, 0.8), (c[0] - 12, c[1] - 12, c[2] - 12), c, 0.7)
    rgb, _alpha, normal = sheet.resolve(shade=0.55, reach=11, grain=0.16, seed=78)
    paint.write_png(os.path.join(OUT, "w1_bark.png"), np.round(rgb).astype(np.uint8))
    paint.write_png(os.path.join(OUT, "w1_bark_n.png"), np.round((normal * 0.5 + 0.5) * 255).astype(np.uint8))


def saguaro_skin():
    """A saguaro's skin, left half: one rib from furrow to furrow with its crest of spine
    cushions. Right half: the corky brown-grey hide of an old foot. Wraps both ways."""
    w, h = 256, 512
    rng = random.Random(95)
    sheet = paint.Sheet(w, h, wrap=True)
    for y in range(0, h, 8):
        for x in range(4, 128, 8):
            crest = 1.0 - abs(x - 64) / 64.0
            c = (70 + 62 * crest, 86 + 62 * crest, 58 + 42 * crest)
            sheet.capsule((x, y, -30 + 26 * crest), (x, y + 10, -30 + 26 * crest), 7, 7, pick(rng, [c], 5), None, 0.3)
    for _ in range(700):
        x, y = rng.uniform(4, 124), rng.uniform(0, h)
        crest = 1.0 - abs(x - 64) / 64.0
        c = (78 + 58 * crest, 96 + 56 * crest, 66 + 40 * crest)
        sheet.capsule((x, y, -2), (x + rng.uniform(-1, 1), y + rng.uniform(4, 14), -2), 2.2, 1.4, pick(rng, [c], 12), None, 0.3)
    for _ in range(26):
        x, y = rng.uniform(10, 118), rng.uniform(0, h)
        sheet.capsule((x, y, 12), (x + rng.uniform(-3, 3), y + rng.uniform(2, 9), 12), 2.6, 1.8, (128, 104, 70), None, 0.3)
    for k in range(13):
        y = (k + 0.5) * h / 13 + rng.uniform(-6, 6)
        sheet.capsule((64, y - 4, 24), (64, y + 4, 24), 5.0, 5.0, (150, 128, 96), None, 0.5)
        for _ in range(9):
            a = rng.uniform(0, math.tau)
            reach = rng.uniform(8, 22)
            sheet.capsule((64, y, 28), (64 + math.cos(a) * reach, y + math.sin(a) * reach * 0.8, 34), 1.1, 0.5,
                          pick(rng, [(214, 204, 176), (176, 160, 128)], 8), None, 0.3)
    for y in range(0, h, 16):
        for x in range(134, 256, 14):
            sheet.capsule((x, y, -22), (x, y + 24, -22), 9, 9, pick(rng, [(120, 102, 82), (104, 90, 74), (134, 118, 96)], 8), None, 0.2)
    corks = [(148, 130, 106), (168, 152, 128), (112, 94, 76), (128, 116, 102)]
    for _ in range(360):
        x, y = rng.uniform(134, 250), rng.uniform(0, h)
        sheet.capsule((x, y, rng.uniform(-6, 8)), (x + rng.uniform(-5, 5), y + rng.uniform(5, 26), rng.uniform(-6, 8)),
                      rng.uniform(2, 6), rng.uniform(1.5, 4), pick(rng, corks, 10), None, 0.5)
    for _ in range(90):
        x, y = rng.uniform(134, 250), rng.uniform(0, h)
        sheet.capsule((x, y, 14), (x + rng.uniform(4, 16), y + rng.uniform(-2, 2), 14), 1.2, 0.8, (70, 58, 48), None, 0.2)
    rgb, _alpha, normal = sheet.resolve(shade=0.4, reach=9, grain=0.12, seed=96)
    paint.write_png(os.path.join(OUT, "w1_saguaro.png"), np.round(rgb).astype(np.uint8))
    paint.write_png(os.path.join(OUT, "w1_saguaro_n.png"), np.round((normal * 0.5 + 0.5) * 255).astype(np.uint8))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    bark()
    cottonwood_bark()
    atlas()
    broad_atlas()
    cave_atlas()
    root_bark()
    saguaro_skin()
