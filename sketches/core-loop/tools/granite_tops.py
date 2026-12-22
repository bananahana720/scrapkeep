#!/usr/bin/env python3
"""Draw the slabs of a granite table top, once, offline.

usage: granite_tops.py [preview.png]

Writes assets/textures/surfaces/granite_tops.webp, a map 128 m wide that repeats without a seam.
Red and green are the slope of the bare rock along x and z, blue is how high the rock stands
at that place (joints are low) and alpha is how much soil the hollow there can hold.
Granite lies in sheets that peel off one by one, cut by joints 3 to 12 m apart.
Needs numpy, scipy and Pillow.
"""

from pathlib import Path
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

OUT = Path(__file__).resolve().parent.parent / "assets/textures/surfaces/granite_tops.webp"
SIZE = 2048
METRES = 128.0
SLOPE = 0.6  # Rise over run at full red or green.

rng = np.random.default_rng(7319)


def noise(scale_m, octaves=4, gain=0.5):
    """Smooth noise that repeats after METRES, about -1..1."""
    out, total, amp = np.zeros((SIZE, SIZE)), 0.0, 1.0
    for _ in range(octaves):
        white = np.fft.rfft2(rng.standard_normal((SIZE, SIZE)))
        f = np.hypot(np.fft.fftfreq(SIZE)[:, None], np.fft.rfftfreq(SIZE)[None, :]) * SIZE / METRES * scale_m
        layer = np.fft.irfft2(white * np.exp(-(f**2) * 2.2) * (f > 0), s=(SIZE, SIZE))
        out += amp * layer / layer.std()
        total += amp**2
        amp *= gain
        scale_m /= 2.1
    return out / np.sqrt(total) / 2.0


def joints(x, y, spacing_m, turn):
    """Distance to the nearest joint and the number of the slab, wrapped."""
    n = int(METRES / spacing_m)
    cell = METRES / n
    gx, gy = np.meshgrid(np.arange(n), np.arange(n))
    pts = np.stack([gx.ravel(), gy.ravel()], 1) + 0.5 + rng.uniform(-0.42, 0.42, (n * n, 2))
    pts *= cell
    # Shear the metric so slabs are longer along one joint set.
    m = np.array([[np.cos(turn), np.sin(turn)], [-1.75 * np.sin(turn), 1.75 * np.cos(turn)]])
    copies = np.concatenate([pts + np.array([a, b]) * METRES for a in (-1, 0, 1) for b in (-1, 0, 1)])
    ids = np.tile(np.arange(n * n), 9)
    at = np.stack([x.ravel() % METRES, y.ravel() % METRES], 1)
    tree = cKDTree(copies @ m.T)
    dist, who = tree.query(at @ m.T, k=2, workers=8)
    # True distance to the line half-way between the two nearest seeds.
    a, b = copies[who[:, 0]] @ m.T, copies[who[:, 1]] @ m.T
    edge = (dist[:, 1] ** 2 - dist[:, 0] ** 2) / (2 * np.linalg.norm(a - b, axis=1) + 1e-6)
    return edge.reshape(SIZE, SIZE), ids[who[:, 0]].reshape(SIZE, SIZE), n * n


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


axis = (np.arange(SIZE) + 0.5) * METRES / SIZE
x, y = np.meshgrid(axis, axis)
warp_x, warp_y = noise(17, 5, 0.55) * 2.3, noise(17, 5, 0.55) * 2.3
big, big_id, big_n = joints(x + warp_x, y + warp_y, 9.4, 0.55)
small, small_id, small_n = joints(x + warp_x * 0.8, y + warp_y * 0.8, 3.7, -0.5)
# Only some of the big slabs broke up further.
broken = (rng.random(big_n) < 0.38)[big_id]
edge = np.where(broken, np.minimum(big, small), big)

dome = 0.13 * step(0.0, 0.55, edge) + 0.05 * step(0.3, 2.6, edge)
lean = rng.normal(0, 0.028, (big_n, 2))[big_id] + np.where(broken[..., None], rng.normal(0, 0.045, (small_n, 2))[small_id], 0)
swell = noise(26, 4, 0.5)
# Peeled sheets: a terrace with a crisp lip wherever the swell crosses a level.
peel = swell * 3.4 + noise(6, 4, 0.55) * 0.42 + rng.random(big_n)[big_id] * 1.3
sheet = np.floor(peel) + step(0.0, 0.045, peel % 1.0)
rock = dome + 0.085 * sheet + 0.32 * swell + 0.018 * noise(1.1, 3, 0.6)
rock = gaussian_filter(rock, 0.8, mode="wrap")
sx = (np.roll(rock, -1, 1) - np.roll(rock, 1, 1)) * SIZE / METRES / 2 + lean[..., 0]
sy = (np.roll(rock, -1, 0) - np.roll(rock, 1, 0)) * SIZE / METRES / 2 + lean[..., 1]

stands = np.clip(0.18 + 0.62 * step(0.0, 0.5, edge) + 0.2 * (peel % 1.0), 0, 1)
hollow = 0.5 - 0.52 * swell - 0.27 * noise(11, 4, 0.55) - 0.10 * noise(2.2, 3, 0.6)
hollow += 0.22 * (1 - step(0.0, 0.62, edge))
hollow = np.clip(hollow, 0, 1)


def byte(v):
    return (np.clip(v, 0, 1) * 254 + 0.5).astype(np.uint8)


sheet_out = np.dstack([byte(0.5 + sx / SLOPE / 2), byte(0.5 + sy / SLOPE / 2), byte(stands), byte(hollow)])
Image.fromarray(sheet_out).save(OUT, quality=88, alpha_quality=88, method=5, exact=True)
print(f"{OUT.name} {OUT.stat().st_size / 1e6:.1f} MB, soil over 0.5 on {(hollow > 0.5).mean():.0%}")
if len(sys.argv) > 1:
    light = np.clip(0.55 - 0.9 * sx - 0.5 * sy, 0, 1)
    rgb = np.dstack([light] * 3) * np.where((hollow > 0.52)[..., None], [0.5, 0.62, 0.3], [0.95, 0.92, 0.88])
    Image.fromarray(byte(rgb)).save(sys.argv[1])
