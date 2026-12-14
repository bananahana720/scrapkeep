"""Bake four original cumulus banks into one light and opacity atlas.

Run with Python, NumPy and Pillow. The game only draws the resulting texture.
Each slice looks across the wind, with direct light from above and to the left.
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


if __name__ == "__main__":
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "assets/textures/highdraft_clouds.png"
    atlas = np.concatenate([bank(n) for n in (11, 47, 29, 16)])
    Image.fromarray(np.clip(atlas * 255.0 + 0.5, 0, 255).astype(np.uint8)).save(path)
