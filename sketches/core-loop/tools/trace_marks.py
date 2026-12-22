#!/usr/bin/env python3
"""Draw the marks a small ball leaves on the ground (src/presentation/ground_traces.gd lays them).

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
LAP_M = 0.3
BAND_M = 0.42
WHEEL_M = 0.6
WHEEL_HALF_M = 0.05
SKID_M = 2 * (TILES["skid_a"][0] - LAP_M)


def lay_out(tile):
    global LONG_M, UU, VV
    LONG_M, rows = TILES[tile]
    across = (np.arange(WIDE) + 0.5) / WIDE * WIDE_M - WIDE_M / 2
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
    if tile in ("start", "skid_a"):
        head = step(0.0, TILES["start"][0] - LAP_M, VV) ** 1.3
    if tile == "skid_b":
        tail = np.ones_like(VV)
    faint = np.minimum(head, tail)
    bare = 1.0 - (1.0 - np.minimum(strength, 0.985)) ** faint
    # Halfway between what the relief needs and what the colour needs.
    return 0.5 * (bare + strength * faint)


def normal(height):
    dx = np.gradient(height, WIDE_M / WIDE, axis=1)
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


GROUNDS = {"dust": dust, "hard": hard}


def main(folder):
    folder.mkdir(parents=True, exist_ok=True)
    for ground, draw in GROUNDS.items():
        for k, tile in enumerate(TILES):
            lay_out(tile)
            tone, strength, height, shade, rough = draw(tile, np.random.default_rng(4100 if tile.startswith("skid") else 4101 + k))
            tone = np.clip(tone, 0, 1)
            # The tones above are linear light. The file holds sRGB.
            srgb = np.where(tone < 0.0031308, tone * 12.92, 1.055 * np.maximum(tone, 1e-6) ** (1 / 2.4) - 0.055)
            pictures = {
                "colour": np.dstack([srgb, srgb, srgb, ends(tile, strength)]),
                "surface": np.dstack([np.clip(shade, 0, 1), np.clip(rough, 0.05, 1), np.zeros_like(shade)]),
            }
            if height.any():
                pictures["normal"] = normal(height) * 0.5 + 0.5
            for part, picture in pictures.items():
                pixels = (picture * 255.0 + 0.5).clip(0, 255).astype(np.uint8)
                Image.fromarray(pixels).save(folder / f"{ground}_{tile}_{part}.png", optimize=True)


if __name__ == "__main__":
    main(Path(sys.argv[1]) if len(sys.argv) > 1 else HOME)
