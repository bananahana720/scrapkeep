#!/usr/bin/env python3
"""Draw the marks a ball leaves on the ground (src/presentation/ground_traces.gd lays them).

usage: trace_marks.py [folder]

One shape everywhere: a smooth pressed band with a thin wheel line on either side. Every tile is up to three pictures:
colour with strength in alpha, OpenGL normal, and occlusion / roughness / metal. Hard ground has no normal, nothing was
pressed in there. A tile runs down the picture the way the ball rolled. All tiles meet at the same profile, so any may
follow any other. Needs numpy and Pillow.
"""

from pathlib import Path
import sys

import numpy as np
from PIL import Image

HOME = Path(__file__).resolve().parent.parent / "assets/textures/traces"
WIDE = 256
# Metres a tile covers, and rows of pixels. ground_traces.gd has the same lengths. The rows are coarse on purpose: a
# track is seen almost edge-on, and fine rows would drag the thin lines into a smaller, blurred picture.
WIDE_M = 2.4
TILES = {"run_a": (4.3, 256), "run_b": (4.3, 256), "start": (4.3, 256), "skid_a": (8.6, 512), "skid_b": (8.6, 512), "stop": (4.3, 256)}
# Marks that stand alone: metres across, metres along, pixels each way.
SINGLES = {"scratch": (2.4, 5.0, 256, 256), "dent": (4.0, 4.0, 256, 256)}
WALL = {"knock_a": (2.2, 2.2, 256, 256), "knock_b": (2.2, 2.2, 256, 256), "knock_c": (2.2, 2.2, 256, 256), "arrow": (1.0, 2.0, 128, 256), "hello": (1.0, 1.0, 128, 128),
        "line_a": (0.8, 4.0, 128, 256), "line_b": (0.8, 4.0, 128, 256),
        "crack_a": (2.4, 2.4, 256, 256), "crack_b": (2.4, 2.4, 256, 256), "split": (4.2, 4.2, 512, 512)}
SMALL = {"boot_print": (1.0, 1.6, 128, 192), "grease": (2.4, 2.4, 192, 192)}
# A track once more, for a look from far away: "left" and "right" say which edge of each wheel line has the light.
FAR = dict.fromkeys(["run_left", "run_right", "start_left", "start_right"], (4.3, 128))
LAP_M = 0.3
BAND_M = 0.42
WHEEL_M = 0.6
WHEEL_HALF_M = 0.05
SKID_M = 2 * (TILES["skid_a"][0] - LAP_M)


def lay_out(tile):
    global WIDE_M, LONG_M, UU, VV
    if tile in TILES or tile in FAR:
        (LONG_M, rows), WIDE_M, columns = {**TILES, **FAR}[tile], 2.4, WIDE
    else:
        WIDE_M, LONG_M, columns, rows = {**SINGLES, **WALL, **SMALL}[tile]
    across = (np.arange(columns) + 0.5) / columns * WIDE_M - WIDE_M / 2
    UU, VV = np.meshgrid(across, (np.arange(rows) + 0.5) / rows * LONG_M)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def noise(rng, across_m, along_m, gone_m=0.0):
    """Smooth noise from -1 to 1 whose lumps are about this big. Tiles that share a seed go on in each other at gone_m."""
    nx, ny = int(WIDE_M / across_m) + 4, int(2 * LONG_M / along_m) + 4
    grid = rng.uniform(-1.0, 1.0, (ny, nx))
    x = (UU + WIDE_M / 2) / across_m + rng.uniform(0, 1)
    y = (VV + gone_m) / along_m + rng.uniform(0, 1)
    i, j = x.astype(int), y.astype(int)
    fx, fy = step(0, 1, x - i), step(0, 1, y - j)
    top = grid[j, i] * (1 - fx) + grid[j, i + 1] * fx
    low = grid[j + 1, i] * (1 - fx) + grid[j + 1, i + 1] * fx
    return top * (1 - fy) + low * fy


def pitted(rng, lump_m):
    """Noise from about -1 to 1 that runs no way more than another."""
    white = rng.normal(0.0, 1.0, UU.shape)
    ku = np.fft.fftfreq(UU.shape[1], WIDE_M / UU.shape[1])
    kv = np.fft.fftfreq(UU.shape[0], LONG_M / UU.shape[0])
    soft = np.exp(-((ku[None, :] ** 2 + kv[:, None] ** 2) * (lump_m * 1.6) ** 2))
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * soft))
    return np.clip(out / (2.2 * out.std()), -1.0, 1.0)


def gone(tile):
    """Metres of the slide that lie before this tile."""
    return LONG_M - LAP_M if tile == "skid_b" else 0.0


def loose(tile):
    """1 where a tile may look like itself, 0 at an end where another kind follows."""
    head = np.ones_like(VV) if tile == "skid_b" else step(0.3, 1.2, VV)
    tail = np.ones_like(VV) if tile.startswith("skid") else step(0.3, 1.2, LONG_M - VV)
    return head * tail


def streaks(tile, rng, across_m, along_m):
    """Lines along the way. Every tile starts and ends on the same ones."""
    own = noise(rng, across_m, along_m, gone(tile))
    shared = noise(np.random.default_rng(77), across_m, 1000.0)
    return shared + (own - shared) * loose(tile)


def shape(tile, rng):
    """Where the band, the wheel lines and the pushed-up edges lie, each 0 to 1, and how far a slide has gone."""
    free = loose(tile)
    sway = 0.012 * noise(rng, 9.0, 1.1) * free
    slide = np.zeros_like(UU)
    if tile.startswith("skid"):
        done = gone(tile) + VV
        slide = np.clip(done / SKID_M, 0.0, 1.0)
        # The back of the ball steps out a little, and comes back.
        sway = 0.17 * slide * np.sin(slide * 5.2)
    u = UU - sway
    ragged = (0.022 * noise(rng, 0.09, 0.12, gone(tile)) + 0.026 * noise(rng, 0.3, 0.45, gone(tile))) * free
    band_m = BAND_M + 0.24 * step(0.15, 1.0, slide)
    band = 1.0 - step(band_m - 0.05, band_m + 0.025, np.abs(u) + ragged)
    wheel_m = WHEEL_M + 0.06 * slide
    wheel = 1.0 - step(WHEEL_HALF_M * 0.55, WHEEL_HALF_M * (1.25 + 0.9 * slide), np.abs(np.abs(u) - wheel_m + 0.4 * ragged))
    lip = np.exp(-(((np.abs(u) - wheel_m - 0.085) / 0.034) ** 2)) + 0.55 * np.exp(-(((np.abs(u) - band_m - 0.045) / 0.028) ** 2))
    lip *= 0.55 + 0.45 * noise(rng, 0.10, 0.22)
    pool = np.zeros_like(UU)
    if tile == "stop":
        middle = LONG_M / 2
        far = np.sqrt((UU / 0.72) ** 2 + ((VV - middle) / 1.28) ** 2) + 0.03 * noise(rng, 0.2, 0.2)
        pool = 1.0 - step(0.86, 1.02, far)
        rim = np.exp(-(((far - 1.10) / 0.075) ** 2)) * (0.7 + 0.3 * noise(rng, 0.14, 0.14))
        lip = np.maximum(lip * (1.0 - pool), rim)
        wheel = wheel * step(0.98, 1.08, far)
        band = np.maximum(band, pool)
    return u, band, wheel, np.clip(lip, 0.0, 1.0), slide, pool


def ends(tile, strength):
    """Two tiles overlap by LAP_M. Their fades multiply to the full strength there."""
    head = np.clip(VV / LAP_M, 0.0, 1.0)
    tail = np.clip((LONG_M - VV) / LAP_M, 0.0, 1.0)
    if tile.startswith("start") or tile == "skid_a":
        head = step(0.0, TILES["start"][0] - LAP_M, VV) ** 1.3
    if tile == "skid_b":
        tail = np.ones_like(VV)
    faint = np.minimum(head, tail)
    bare = 1.0 - (1.0 - np.minimum(strength, 0.985)) ** faint
    # Halfway between what the relief needs and what the colour needs.
    return 0.5 * (bare + strength * faint)


def normal(height):
    dx = np.gradient(height, WIDE_M / height.shape[1], axis=1)
    dy = np.gradient(height, LONG_M / len(height), axis=0)
    n = np.stack([-dx, dy, np.ones_like(height)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def dust(tile, rng):
    u, band, wheel, lip, slide, pool = shape(tile, rng)
    fine = noise(rng, 0.03, 0.035)
    combed = streaks(tile, rng, 0.035, 0.9)
    crumbs = np.maximum(0.0, noise(rng, 0.045, 0.05) - 0.35) * (0.25 + lip + slide)
    # Where the ground was loose it fell back in, and the band lets it show.
    patchy = step(-0.75, 0.35, noise(rng, 0.35, 0.7, gone(tile)) + 0.5 * noise(rng, 0.11, 0.16, gone(tile)))
    patchy = 1.0 - (1.0 - patchy) * loose(tile) * (1.0 - pool)
    grain = np.maximum(0.0, noise(rng, 0.028, 0.04) - 0.5) * loose(tile)
    hollow = 1.0 - np.clip(np.abs(u) / (BAND_M + 0.24 * slide), 0.0, 1.0) ** 2
    height = -0.030 * band * (0.55 + 0.45 * hollow) - 0.034 * wheel + 0.020 * lip + 0.014 * crumbs
    height += (0.0012 + 0.008 * slide) * combed * band + 0.0008 * fine - 0.045 * pool * (0.6 + 0.4 * hollow)
    if tile == "skid_b":
        # What the ball pushed ahead of itself stays where it let go.
        heap = np.exp(-(((VV - LONG_M + 0.75) / 0.2) ** 2)) * step(0.85, 0.35, np.abs(u))
        height += 0.05 * heap * (0.8 + 0.3 * noise(rng, 0.12, 0.12))
        lip = np.maximum(lip, heap)
    strength = np.clip(np.maximum.reduce([(0.52 + 0.34 * patchy) * band, 0.95 * wheel, 0.72 * lip]), 0.0, 1.0)
    tone = 0.40 + 0.09 * combed * band + 0.05 * fine + 0.10 * (1 - patchy) * band + 0.5 * grain
    tone = tone * (1 - wheel) + 0.17 * wheel
    tone = tone * (1 - 0.34 * pool) * (1 - 0.30 * slide * band * (0.6 + 0.4 * combed))
    # The foot of the band's edge lies in its own shade.
    foot = np.exp(-(((np.abs(u) - BAND_M - 0.24 * slide + 0.02) / 0.035) ** 2)) * (1 - pool)
    tone = tone * (1 - 0.45 * foot)
    tone = tone * (1 - lip) + 0.93 * lip
    shade = 1.0 - 0.6 * wheel - 0.35 * foot - 0.25 * pool
    rough = 0.94 - 0.30 * band * (1 - wheel) * (1 - lip) + 0.05 * fine
    return tone, strength, height, shade, rough


def hard(tile, rng):
    u, band, wheel, lip, slide, pool = shape(tile, rng)
    combed = streaks(tile, rng, 0.022, 1.3)
    worn = 0.5 + 0.5 * noise(rng, 0.16, 0.5, gone(tile))
    pores = np.maximum(0.0, noise(rng, 0.025, 0.03) - 0.45)
    rubbed = band * np.clip(0.60 + 0.24 * combed + 0.22 * worn - 0.6 * pores, 0.0, 1.0)
    line = wheel * np.clip(0.86 + 0.16 * combed - 0.5 * pores, 0.0, 1.0)
    burnt = band * slide * np.clip(0.55 + 0.75 * combed, 0.0, 1.0)
    strength = np.clip(np.maximum.reduce([0.88 * rubbed, 0.92 * line, 0.95 * burnt, 0.95 * pool * (0.75 + 0.25 * worn)]), 0.0, 1.0)
    tone = (0.15 + 0.03 * combed) * (1 - wheel) + 0.05 * wheel
    tone = tone * (1 - 0.85 * np.clip(burnt * 1.3, 0, 1)) * (1 - 0.55 * pool)
    rough = 0.30 + 0.12 * combed + 0.25 * wheel + 0.2 * burnt
    return tone, strength, np.zeros_like(UU), np.ones_like(UU), rough


def far(tile, rng):
    """What is left of a track at forty metres: two dark lines, wide enough to be seen, with the light on one edge."""
    sunny = -1.0 if tile.endswith("left") else 1.0
    ragged = 0.03 * noise(rng, 0.2, 0.5) * loose(tile)
    line = 1.0 - step(0.09, 0.15, np.abs(np.abs(UU) - WHEEL_M + ragged))
    edge = np.exp(-(((np.abs(UU + ragged - sunny * 0.22) - WHEEL_M) / 0.075) ** 2)) * (1.0 - line)
    band = 1.0 - step(BAND_M - 0.04, BAND_M + 0.04, np.abs(UU) + ragged)
    strength = np.maximum.reduce([0.45 * band, 0.97 * line, 0.9 * edge])
    tone = 0.16 * (1 - line) * (1 - edge) + 0.035 * line + 0.95 * edge
    return tone, strength, np.zeros_like(UU), None, None


def rings(at_u=0.0, at_v=None):
    """Metres from a point of the tile, and the angle there."""
    du, dv = UU - at_u, VV - (LONG_M / 2 if at_v is None else at_v)
    return np.hypot(du, dv), np.arctan2(dv, du)


def around(rng, angle, lumps, count=3):
    """A wavy value from about -1 to 1 for every angle."""
    out = np.zeros_like(angle)
    for k in range(count):
        out += rng.uniform(0.4, 1.0) * np.sin(angle * int(lumps * 1.7**k) + rng.uniform(0, 6.28)) / (k + 1)
    return out / 1.4


def line(points, half_m):
    """How near a pixel lies to a line through these points, 1 on it, 0 beside it."""
    far = np.full_like(UU, 99.0)
    for (au, av), (bu, bv) in zip(points, points[1:]):
        lu, lv = bu - au, bv - av
        k = np.clip(((UU - au) * lu + (VV - av) * lv) / (lu * lu + lv * lv), 0.0, 1.0)
        far = np.minimum(far, np.hypot(UU - au - k * lu, VV - av - k * lv))
    return 1.0 - step(half_m * 0.6, half_m * 1.2, far)


def knock(tile, rng):
    """A ball ran into a hard wall here: a dish as wide as the ball, a crushed floor, a broken rim, cracks going out."""
    far, angle = rings()
    wide = {"knock_a": 0.66, "knock_b": 0.60, "knock_c": 0.70}[tile] * (1.0 + 0.045 * around(rng, angle, 5))
    r = far / wide
    dish = np.clip(1.0 - r * r, 0.0, 1.0)
    inside = 1.0 - step(0.94, 1.03, r)
    lumps = 0.8 * pitted(rng, 0.12) + 0.35 * pitted(rng, 0.03)
    chipped = (1.0 - step(1.05, 1.20 + 0.10 * around(rng, angle, 9), r)) * (1.0 - inside)
    cracks = np.zeros_like(UU)
    for k in range(8):
        way = k * 6.283 / 8 + rng.uniform(-0.3, 0.3)
        out = [(np.cos(way) * wide_m, LONG_M / 2 + np.sin(way) * wide_m) for wide_m in [0.62]]
        reach = rng.uniform(0.16, 0.38)
        for _ in range(3):
            way += rng.uniform(-0.45, 0.45)
            out.append((out[-1][0] + np.cos(way) * reach / 2, out[-1][1] + np.sin(way) * reach / 2))
        cracks = np.maximum(cracks, line(out, 0.013) * (1.0 - step(0.75, 1.07, far)))
    height = -0.27 * dish**0.85 + 0.010 * lumps * inside - 0.035 * chipped * (0.7 + 0.5 * lumps) - 0.02 * cracks
    strength = np.maximum.reduce([0.97 * inside, 0.9 * chipped, 0.9 * cracks])
    # Fresh stone is pale where it broke, and dull where the ball pressed it.
    tone = 0.30 + 0.05 * lumps - 0.10 * dish
    tone = tone * (1 - chipped) + (0.56 + 0.08 * lumps) * chipped
    tone = tone * (1 - cracks) + 0.06 * cracks
    shade = 1.0 - 0.45 * dish - 0.5 * cracks
    return tone, strength, height, shade, 0.9 - 0.25 * dish


def crack(tile, rng):
    """A ball ran into stone at speed: a pale broken spot, and cracks that go out from it. "split" is stone that is close
    to giving way: its cracks are open, branch, and run across the whole thing."""
    far, angle = rings()
    split = tile == "split"
    spot_m = (0.46 if split else 0.30) * (1.0 + 0.20 * around(rng, angle, 4) + 0.10 * around(rng, angle, 11))
    spot = 1.0 - step(0.88, 1.0, far / spot_m)
    lumps = 0.7 * pitted(rng, 0.10) + 0.5 * pitted(rng, 0.03)
    open_m = np.zeros_like(UU)

    def run(u, v, way, long_m, half_m, forks):
        steps = 8
        for k in range(steps):
            way += rng.choice([-1, 1]) * rng.uniform(0.15, 0.5)
            nu, nv = u + np.cos(way) * long_m / steps, v + np.sin(way) * long_m / steps
            np.maximum(open_m, line([(u, v), (nu, nv)], half_m * (1.0 - 0.85 * k / steps)), out=open_m)
            u, v = nu, nv
            if forks and k in (2, 4):
                run(u, v, way + rng.choice([-1, 1]) * rng.uniform(0.6, 1.1), long_m * rng.uniform(0.3, 0.5), half_m * 0.55, False)

    ways = 6 if split else 5
    first = rng.uniform(0, 6.283)
    for k in range(ways):
        way = first + k * 6.283 / ways + rng.uniform(-0.35, 0.35)
        long_m = rng.uniform(1.45, 1.9) if split else rng.uniform(0.6, 1.0)
        run(0.0, LONG_M / 2, way, long_m, 0.046 if split else 0.021, True)
    # Along an open crack the edge has chipped off and shows fresh stone.
    near = np.clip(np.hypot(*np.gradient(pitted(rng, 0.05))) * 6.0, 0.0, 1.0)
    edge = np.zeros_like(UU)
    for du, dv in ((3, 0), (-3, 0), (0, 3), (0, -3)) if split else ((2, 0), (0, -2)):
        edge = np.maximum(edge, np.roll(open_m, (dv, du), (0, 1)))
    edge = edge * (1.0 - open_m) * (0.55 + 0.45 * near)
    inside = 1.0 - step(0.46 * WIDE_M, 0.5 * WIDE_M, far)
    strength = np.maximum.reduce([0.9 * spot, 0.95 * open_m, 0.8 * edge]) * inside
    tone = (0.62 + 0.12 * lumps) * (1.0 - open_m) + 0.02 * open_m
    height = (-0.07 * spot * (0.8 + 0.4 * lumps) - (0.10 if split else 0.05) * open_m) * inside
    return tone, strength, height, 1.0 - 0.7 * open_m, 0.92 - 0.1 * lumps


def chalk(tile, rng):
    """Drawn by hand, low down. The tile's way is the way the arrow points."""
    if tile == "arrow":
        strokes = [[(-0.03, 0.18), (0.02, 0.8), (-0.01, 1.76)], [(-0.36, 1.32), (-0.17, 1.56), (0.0, 1.80)], [(0.35, 1.28), (0.18, 1.54), (-0.02, 1.78)]]
        half = 0.05
    else:
        # An open hand, held up.
        strokes = [[(-0.20, 0.88), (-0.24, 0.58), (-0.36, 0.42)], [(-0.24, 0.60), (-0.20, 0.24)], [(-0.08, 0.52), (-0.06, 0.14)], [(0.06, 0.52), (0.09, 0.16)], [(0.18, 0.56), (0.24, 0.26)], [(0.18, 0.56), (0.17, 0.88)]]
        half = 0.022
    drawn = np.zeros_like(UU)
    for stroke in strokes:
        drawn = np.maximum(drawn, line([(u + rng.uniform(-0.01, 0.01), v) for u, v in stroke], half))
    grain = np.clip(0.75 + 0.9 * noise(rng, 0.016, 0.016) + 0.35 * noise(rng, 0.08, 0.08), 0.0, 1.0)
    # A hand wiped the place first, and the dark of it carries the chalk on a pale wall.
    r = np.hypot(UU / (0.47 * WIDE_M), (VV - LONG_M / 2) / (0.49 * LONG_M))
    wiped = (1.0 - step(0.72, 1.0, r + 0.10 * pitted(rng, 0.12))) * np.clip(0.7 + 0.5 * pitted(rng, 0.05), 0.0, 1.0)
    chalked = drawn * grain
    tone = 0.10 * (1.0 - chalked) + 0.95 * chalked
    return tone, np.maximum(0.96 * chalked, 0.55 * wiped), np.zeros_like(UU), np.ones_like(UU), np.full_like(UU, 0.95)


def chalk_line(tile, rng):
    """A piece of a line drawn by a walking hand on the ground, and rubbed out where wheels went over it. Both ends lie in the middle."""
    way = np.sin(np.pi * VV / LONG_M) * (0.05 * np.sin(VV * 1.7 + rng.uniform(0, 6.28)) + 0.03 * np.sin(VV * 4.1 + rng.uniform(0, 6.28)))
    half = 0.13 * (1.0 + 0.18 * noise(rng, 0.5, 0.7))
    drawn = 1.0 - step(0.75, 1.1, np.abs(UU - way) / half + 0.18 * noise(rng, 0.05, 0.07))
    grain = np.clip(0.78 + 0.55 * noise(rng, 0.025, 0.05) + 0.45 * noise(rng, 0.15, 0.4), 0.0, 1.0)
    rubbed = np.zeros_like(UU)
    for middle, slant in ((rng.uniform(0.9, 1.4), 0.5), (rng.uniform(2.5, 3.1), -0.35)):
        far = np.abs(VV - middle - slant * UU + 0.05 * noise(rng, 0.2, 0.2))
        rubbed = np.maximum(rubbed, 1.0 - step(0.13, 0.24, far))
    chalked = drawn * grain * (1.0 - 0.85 * rubbed)
    return np.full_like(UU, 0.86), 0.9 * chalked, np.zeros_like(UU), np.ones_like(UU), np.full_like(UU, 0.95)


def pressed(tile, rng):
    """One hit from above in soft ground: "dent" where a ball came down hard, "boot_print" two soles one after the other."""
    lumps = pitted(rng, 0.14) + 0.4 * pitted(rng, 0.04)
    if tile == "dent":
        far, angle = rings()
        r = far / (1.02 * (1.0 + 0.04 * around(rng, angle, 6)))
        dish = np.clip(1.0 - r * r, 0.0, 1.0)
        rim = np.exp(-(((r - 1.13) / 0.12) ** 2)) * (0.8 + 0.25 * around(rng, angle, 7))
        thrown = (1.0 - step(1.15, 1.75 + 0.25 * around(rng, angle, 11), r)) * step(0.9, 1.1, r)
        height = -0.36 * dish + 0.13 * rim + 0.02 * lumps * np.maximum(thrown, dish)
        strength = np.maximum.reduce([0.95 * step(0.0, 0.15, dish), 0.85 * rim, 0.55 * thrown * step(-0.2, 0.6, lumps)])
        tone = 0.42 - 0.16 * dish + 0.24 * np.clip(rim, 0, 1) + 0.05 * lumps
        return tone, np.clip(strength, 0, 1), height, 1.0 - 0.5 * dish, 0.92 - 0.2 * dish
    sole = np.zeros_like(UU)
    tread = np.zeros_like(UU)
    for u, v, turn in ((-0.17, 0.45, -0.10), (0.17, 1.15, 0.12)):
        du, dv = (UU - u) + turn * (VV - v), VV - v
        # A heel, a waist and a broad front, toes ahead.
        half = np.interp(dv, [-0.30, -0.24, -0.12, 0.0, 0.14, 0.24, 0.31], [0.03, 0.105, 0.11, 0.085, 0.135, 0.12, 0.03])
        one = (1.0 - step(0.88, 1.08, np.abs(du) / half + 0.12 * lumps)) * (np.abs(dv) < 0.31)
        one = one * np.where((dv > -0.11) & (dv < -0.03), 0.45, 1.0)
        sole = np.maximum(sole, one)
        tread += one * step(0.0, 0.8, np.sin(dv * 95.0)) * step(-0.9, 0.3, lumps)
    lip = np.clip(np.hypot(*np.gradient(sole)) * 5.0, 0, 1) * (1 - sole)
    height = -0.035 * sole - 0.012 * tread + 0.012 * lip
    return 0.36 - 0.09 * tread + 0.05 * lumps + 0.2 * lip, np.maximum(0.9 * sole, 0.6 * lip), height, 1.0 - 0.3 * sole, np.full_like(UU, 0.85)


def grease(tile, rng):
    """Drops that fell from something in a hurry."""
    spot = np.zeros_like(UU)
    for k in range(15):
        v = rng.uniform(0.15, 2.2)
        far, angle = rings(rng.normal(0.0, 0.22), v)
        spot = np.maximum(spot, 1.0 - step(0.8, 1.05, far / (rng.uniform(0.03, 0.17) * (1.0 + 0.12 * around(rng, angle, 4)))))
    return np.full_like(UU, 0.035), 0.93 * spot, np.zeros_like(UU), np.ones_like(UU), np.full_like(UU, 0.22)


def scratch(paint):
    """A start that came to nothing: the wheels spun, dug in, and let go after a few metres."""

    def drawn(tile, rng):
        tone, strength, height, shade, rough = paint("skid_a", rng)
        spun = np.exp(-(((VV - 0.75) / 0.42) ** 2)) * (1.0 - step(0.24, 0.56, np.abs(UU) + 0.35 * (VV - 0.75) ** 2))
        go = step(0.12, 0.75, VV - 0.9 * UU**2 + 0.1 * noise(rng, 0.12, 0.2)) * (1.0 - step(2.6, 4.7, VV + 0.35 * noise(rng, 0.16, 0.6)))
        tone = tone * (1.0 - 0.5 * spun * (1.0 if height.any() else 0.7))
        if height.any():
            height = (height - 0.10 * spun + 0.05 * np.exp(-(((VV - 0.24) / 0.12) ** 2)) * step(0.7, 0.4, np.abs(UU))) * go
        return tone, np.clip(np.maximum(strength, 0.95 * spun) * go, 0, 1), height, shade * (1 - 0.3 * spun), rough

    return drawn


# What is drawn for each ground: the tiles, and who draws them.
GROUNDS = {
    "dust": {**dict.fromkeys(TILES, dust), "scratch": scratch(dust), "dent": pressed, "boot_print": pressed, "grease": grease},
    "hard": {**dict.fromkeys(TILES, hard), "scratch": scratch(hard), "grease": grease},
    "far": dict.fromkeys(FAR, far),
    "wall": {"knock_a": knock, "knock_b": knock, "knock_c": knock, "arrow": chalk, "hello": chalk, "crack_a": crack, "crack_b": crack, "split": crack,
             "line_a": chalk_line, "line_b": chalk_line},
}


def main(folder):
    folder.mkdir(parents=True, exist_ok=True)
    for ground, tiles in GROUNDS.items():
        for k, (tile, draw) in enumerate(tiles.items()):
            lay_out(tile)
            tone, strength, height, shade, rough = draw(tile, np.random.default_rng(4100 if tile.startswith("skid") else 4101 + k))
            tone = np.clip(tone, 0, 1)
            # The tones above are linear light. The file holds sRGB.
            srgb = np.where(tone < 0.0031308, tone * 12.92, 1.055 * np.maximum(tone, 1e-6) ** (1 / 2.4) - 0.055)
            pictures = {
                "colour": np.dstack([srgb, srgb, srgb, ends(tile, strength) if tile in TILES or tile in FAR else strength]),
            }
            if shade is not None:
                pictures["surface"] = np.dstack([np.clip(shade, 0, 1), np.clip(rough, 0.05, 1), np.zeros_like(shade)])
            if height.any():
                pictures["normal"] = normal(height) * 0.5 + 0.5
            for part, picture in pictures.items():
                pixels = (picture * 255.0 + 0.5).clip(0, 255).astype(np.uint8)
                Image.fromarray(pixels).save(folder / f"{ground}_{tile}_{part}.png", optimize=True)


if __name__ == "__main__":
    main(Path(sys.argv[1]) if len(sys.argv) > 1 else HOME)
