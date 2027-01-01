#!/usr/bin/env python3
"""Bake the two small tiling maps that give every surface its fine detail. Requires numpy, scipy and Pillow.

python3 tools/wear_maps.py assets/textures/wear [preview folder]

wear_fields.png  Each channel is ranked: its values are spread evenly from 0 to 1, so the pixels over 1 - c are the
                 share c of the surface, and its mean is 0.5, so it never makes a surface lighter or darker.
                 R clouds (stains, damp, sun), G grit (sand, pores), B strokes drawn out along U (scratches,
                 wood grain, rain), A flakes (the order in which a coat of paint lets go).
wear_slopes.png  The slope of the relief, 0.5 is level and 1.0 is SLOPE_FULL. RG of the grit, BA of the strokes.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

N = 512
SLOPE_FULL = 1.0
rng = np.random.default_rng(1907)


def noise(low, high, power, stretch=1.0):
    """Periodic noise between two wave numbers per tile, unit variance. Stretch lengthens it along U."""
    f = np.fft.fftfreq(N) * N
    kx, ky = np.meshgrid(f, f)
    k = np.hypot(kx * stretch, ky)
    amp = np.where((k >= low) & (k <= high), np.maximum(k, 1e-6) ** -power, 0.0)
    out = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * amp).real
    return (out - out.mean()) / out.std()


def rank(v, even_px):
    # No part of the tile holds more than another, or the eye finds the tile again.
    calm = lambda a: gaussian_filter(a, even_px, mode="wrap")
    v = v - calm(v)
    v = v / np.sqrt(calm(v * v))
    order = np.empty(v.size)
    order[np.argsort(v, axis=None, kind="stable")] = np.linspace(0.0, 1.0, v.size)
    return order.reshape(v.shape)


def bent(field, by, reach):
    """The field, pushed about by another one, so that no edge in it is straight or round."""
    v, u = np.mgrid[0:N, 0:N].astype(float)
    return map_coordinates(field, [(v + by[0] * reach) % N, (u + by[1] * reach) % N], order=1, mode="grid-wrap")


def cells(side):
    """Distance to the nearest wall between two cells and a number of its own for each, in units of a cell."""
    gy, gx = np.mgrid[0:side, 0:side]
    seeds = (np.stack([gx, gy], -1).reshape(-1, 2) + 0.5 + (rng.random((side * side, 2)) - 0.5) * 1.5) % side
    v, u = np.mgrid[0:N, 0:N] / N * side
    near, which = cKDTree(seeds, boxsize=side).query(np.stack([u, v], -1).reshape(-1, 2), k=2)
    return (near[:, 1] - near[:, 0]).reshape(N, N), rng.random(side * side)[which[:, 0]].reshape(N, N)


def pits(count, small, large):
    """Round holes of many sizes: 1 in the middle, 0 from the rim on."""
    at = rng.random((count, 2)) * N
    size = small * (large / small) ** (rng.random(count) ** 2.5)
    near, which = cKDTree(at, boxsize=N).query(np.stack(np.mgrid[0:N, 0:N], -1).reshape(-1, 2) + 0.5, k=3)
    return np.clip(1.0 - near / size[which], 0.0, 1.0).max(1).reshape(N, N)


def slopes(height, rms):
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    scale = rms / np.sqrt((gx ** 2 + gy ** 2).mean() / 2)
    return [np.clip(0.5 + g * scale / SLOPE_FULL * 0.5, 0.0, 1.0) for g in (gx, gy)]


def bake():
    push = noise(3, 40, 1.4), noise(3, 40, 1.4)
    clouds = bent(noise(2, 90, 1.35), push, 9.0)
    hole = pits(900, 1.5, 7.0)
    grit = noise(20, 210, 0.55) + 0.5 * noise(6, 30, 1.0) - 2.2 * hole
    sway = noise(1, 5, 1.0), noise(1, 5, 1.0)
    strokes = bent(noise(10, 240, 0.6, 26.0) + 0.5 * noise(3, 60, 0.8, 16.0), sway, 3.0)
    # Paint goes in plates: whole ones first, then along their cracks, each with a torn rim.
    wall, own = cells(17)
    wall_small, own_small = cells(43)
    tear = noise(8, 120, 1.1)
    flakes = bent(0.9 * own + 0.45 * own_small - 0.5 * np.minimum(wall, 0.5) - 0.3 * np.minimum(wall_small, 0.5), push, 5.0)
    flakes = (flakes - flakes.mean()) / flakes.std() + 0.55 * clouds + 0.42 * tear
    fields = np.stack([rank(clouds, 90), rank(grit, 60), rank(strokes, 60), rank(flakes, 90)], -1)
    relief = np.stack(slopes(0.55 * gaussian_filter(grit, 0.8, mode="wrap") - 0.9 * hole, 0.17)
                      + slopes(gaussian_filter(strokes, 0.6, mode="wrap"), 0.15), -1)
    return fields, relief


def save(path, data):
    Image.fromarray(np.round(data * 255).astype(np.uint8), "RGBA").save(path, optimize=True)


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    fields, relief = bake()
    save(out / "wear_fields.png", fields)
    save(out / "wear_slopes.png", relief)
    if len(sys.argv) > 2:
        see = Path(sys.argv[2])
        see.mkdir(parents=True, exist_ok=True)
        light = lambda a, b: np.clip(0.5 + 1.1 * (relief[..., a] - 0.5) + 0.8 * (relief[..., b] - 0.5), 0, 1)
        rows = [np.concatenate([fields[..., c] for c in range(4)], 1),
                np.concatenate([fields[..., 3] > 0.9, fields[..., 3] > 0.7, light(0, 1), light(2, 3)], 1)]
        Image.fromarray((np.concatenate(rows) * 255).astype(np.uint8)).save(see / "wear.png")
