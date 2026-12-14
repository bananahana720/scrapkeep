"""Bake four original cumulus banks and a tile of cloud tops into one atlas.

Run with Python, NumPy and Pillow. The game only draws the resulting texture.
Red and green are light and opacity seen across the wind. Blue looks down.
"""

from pathlib import Path
import sys

import numpy as np
from PIL import Image


def noise(rng, shape, scale):
    """Smooth value noise, interpolated in one dimension at a time."""
    block = rng.standard_normal(tuple(int(n / scale) + 2 for n in shape), dtype=np.float32)
    for axis, n in enumerate(shape):
        pos = np.arange(n, dtype=np.float32) / scale
        i = pos.astype(np.int32)
        t = (pos - i).astype(np.float32)
        t = (t * t * (3 - 2 * t)).reshape([-1 if k == axis else 1 for k in range(3)])
        block = np.take(block, i, axis=axis) * (1 - t) + np.take(block, i + 1, axis=axis) * t
    return block


def bank(seed):
    rng = np.random.default_rng(seed)
    shape = (64, 128, 512)
    z, y, x = np.ogrid[-32:32, -64:64, -256:256]
    field = np.full(shape, -100, dtype=np.float32)
    for _ in range(40):
        cx = rng.uniform(-210, 210)
        cz = rng.uniform(-13, 13)
        size = rng.uniform(8, 32) * (1 - (cx / 280) ** 2)
        cy = 18 - size * rng.uniform(0.65, 1.35)
        extent = int(size * 2.5 + 26)
        area = np.s_[:, :, max(0, int(cx) + 256 - extent):int(cx) + 256 + extent]
        dx = (x[area] - cx) * rng.uniform(0.50, 0.95)
        dist = np.sqrt(dx ** 2 + (y - cy) ** 2 + (z - cz) ** 2)
        field[area] = np.maximum(field[area], size - dist)
    for octave in range(6):
        field += noise(rng, shape, 33 * 0.51**octave) * (5.5 * 0.62**octave)
    density = np.clip((field + 6) * 0.085, 0, 1) ** 2
    # Leave transparent gutters between rows, including the first mip levels.
    density *= np.clip((60 - abs(y)) / 15.0, 0, 1) ** 2
    density *= np.clip((252 - abs(x)) / 20.0, 0, 1) ** 2
    # Sweep optical depth from the sun, then integrate it along the eye rays.
    shadow = np.zeros_like(density)
    for i in range(1, shape[1]):
        shadow[:, i, 1:] = 0.96 * (shadow[:, i - 1, :-1] + density[:, i - 1, :-1])
    light = 0.52 * np.exp(-0.16 * shadow) + 0.42 - 0.0028 * y
    transmission = np.exp(-0.24 * density)
    weight = (1 - transmission) * np.cumprod(transmission, axis=0) / transmission
    alpha = weight.sum(axis=0)
    lit = (weight * light).sum(axis=0) / np.maximum(alpha, 0.0001)
    return np.stack([lit, alpha], axis=-1)


def cloud_tops():
    """A seamless field of overlapping domes with sun from the upper left."""
    rng = np.random.default_rng(9182)
    y, x = np.ogrid[:512, :512]
    surface = np.full((512, 512), -20.0, dtype=np.float32)
    for _ in range(48):
        cx, cy = rng.uniform(0, 512, 2)
        height = rng.uniform(1, 34)
        for r in (62, 45, 34, 27, 22, 16):
            dx = (x - cx - rng.normal(0, 29) + 256) % 512 - 256
            dy = (y - cy - rng.normal(0, 29) + 256) % 512 - 256
            d = np.sqrt(dx*dx + dy*dy) / r
            dome = height + r*(.32 - .51*d*d) - np.maximum(d-1, 0)*26
            np.maximum(surface, dome, out=surface)
    # Give the smooth caps a ragged edge before lighting them. Blend wrapped
    # neighbours so the same tile joins in both directions.
    for scale in (32, 16, 8, 4, 2):
        size = 512 // scale
        knots = rng.standard_normal((size, size), dtype=np.float32)
        for axis in (0, 1):
            i = np.arange(512) // scale
            t = (np.arange(512) % scale / scale).reshape((-1, 1) if axis == 0 else (1, -1))
            t = t*t*(3 - 2*t)
            knots = np.take(knots, i, axis) * (1-t) + np.take(knots, (i+1) % size, axis) * t
        surface += knots * (.27 * scale**.83)
    relief = surface - np.roll(surface, (6, 9), axis=(0, 1))
    shade = np.zeros_like(surface)
    for i in range(1, 21):
        ridge = np.roll(surface, (2*i, 3*i), axis=(0, 1))
        shade += np.maximum(0, ridge - surface - i*1.6)
    return np.clip(.40 + surface*.007 + .22*np.tanh(relief*.14) - .18*np.tanh(shade*.021), 0, 1)


if __name__ == "__main__":
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "assets/textures/highdraft_clouds.png"
    atlas = np.concatenate([bank(n) for n in (11, 47, 29, 16)])
    atlas = np.dstack((atlas, cloud_tops()))
    Image.fromarray(np.clip(atlas * 255.0 + 0.5, 0, 255).astype(np.uint8)).save(path)
