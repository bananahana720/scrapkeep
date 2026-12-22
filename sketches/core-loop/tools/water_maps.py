#!/usr/bin/env python3
"""Bake the two tiling maps every water in the game is drawn with. Requires numpy, scipy and opencv-python.

python tools/water_maps.py assets/textures/water [preview folder]

water_waves.png  8 m a side. RG slope of short, sharp-crested waves (0.5 is level, 1.0 is SLOPE_FULL), B their height.
water_foam.png   4 m a side. Each channel holds the order in which foam goes: at a coverage c, the pixels
                 over 1 - c are white. The values are ranked, so c is the share of the surface that is white at any c.
                 R torn pieces full of holes, G froth of small bubbles, B strings drawn out along U.
"""

import sys
from pathlib import Path

import cv2 as cv
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

N = 1024
SLOPE_FULL = 0.9
rng = np.random.default_rng(71)


def waves_k():
    f = np.fft.fftfreq(N) * N
    return np.meshgrid(f, f)


def noise(low, high, power, stretch=1.0):
    """Periodic noise between two wave numbers per tile, unit variance. Stretch lengthens it along U."""
    kx, ky = waves_k()
    k = np.hypot(kx * stretch, ky)
    amp = np.where((k >= low) & (k <= high), np.maximum(k, 1e-6) ** -power, 0.0)
    out = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * amp).real
    return (out - out.mean()) / out.std()


def slope(h):
    return (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5


def rank(v, even_px=70):
    # No place in the tile holds more foam than another, or the eye finds the tile again. The shader puts foam in places.
    calm = lambda a: gaussian_filter(a, even_px, mode="wrap")
    v = v - calm(v)
    v = v / np.sqrt(calm(v * v))
    order = np.empty(v.size)
    order[np.argsort(v, axis=None)] = np.linspace(0.0, 1.0, v.size)
    return order.reshape(v.shape)


def stirred(steps, reach, sizes):
    """Where the water at each pixel came from after it was stirred by eddies of falling size."""
    v, u = np.mgrid[0:N, 0:N].astype(float)
    for low, high in sizes:
        gx, gy = slope(noise(low, high, 2.0))
        speed = np.hypot(gx, gy).std()
        for _ in range(steps):
            du = map_coordinates(gy, [v % N, u % N], order=1, mode="grid-wrap")
            dv = map_coordinates(-gx, [v % N, u % N], order=1, mode="grid-wrap")
            u += du / speed * reach / low
            v += dv / speed * reach / low
    return u, v


def cells(u, v, count, jitter=1.0):
    """Distance to the nearest wall between two cells, in units of a cell."""
    side = int(np.sqrt(count))
    gy, gx = np.mgrid[0:side, 0:side]
    seeds = (np.stack([gx, gy], -1).reshape(-1, 2) + 0.5 + (rng.random((side * side, 2)) - 0.5) * jitter * 1.5) % side
    near, _ = cKDTree(seeds, boxsize=side).query(np.stack([(u % N) / N * side, (v % N) / N * side], -1).reshape(-1, 2), k=2, workers=4)
    return (near[:, 1] - near[:, 0]).reshape(N, N)


def bake_waves():
    kx, ky = waves_k()
    k = np.maximum(np.hypot(kx, ky), 1e-6)
    # Short crests across the current with a share from every side, falling off towards the ripples.
    spread = 0.35 + 0.65 * (kx / k) ** 2
    amp = np.where((k >= 2) & (k < 300), (k + 5.0) ** -2.3, 0.0) * spread * np.exp(-((k / 170.0) ** 2))
    spec = np.fft.fft2(rng.standard_normal((N, N))) * amp
    h = np.fft.ifft2(spec).real
    dx = np.fft.ifft2(-1j * kx / k * spec).real
    dy = np.fft.ifft2(-1j * ky / k * spec).real
    sx, sy = slope(h)
    lean = 0.30 / np.hypot(*slope(dx)).std() / 1.6
    v, u = np.mgrid[0:N, 0:N].astype(float)
    pu, pv = u.copy(), v.copy()
    for _ in range(12):
        pu = u - lean * map_coordinates(dx, [pv % N, pu % N], order=1, mode="grid-wrap")
        pv = v - lean * map_coordinates(dy, [pv % N, pu % N], order=1, mode="grid-wrap")
    h = map_coordinates(h, [pv % N, pu % N], order=3, mode="grid-wrap")
    sx, sy = slope(h)
    scale = 0.24 / np.sqrt((sx ** 2 + sy ** 2).mean() / 2)
    code = lambda s: np.clip(0.5 + s * scale / SLOPE_FULL * 0.5, 0, 1)
    print("waves: rms slope 0.24, height rms %.3f m" % (h.std() * scale * 8.0 / N))
    h = np.clip(0.5 + h / h.std() / 7.0, 0, 1)
    return np.stack([code(sx), code(sy), h], -1)


def bake_foam():
    # Eddies pull the foam apart a little. Stirred for longer it curls like marble, and no river does that.
    u, v = stirred(1, 2.5, [(3, 6), (8, 14)])
    big = cells(u, v, 9 ** 2)
    mid = cells(u, v, 21 ** 2)
    small = cells(u, v, 52 ** 2)
    tiny = cells(u, v, 120 ** 2, 1.2)
    at = lambda f: map_coordinates(f, [v % N, u % N], order=1, mode="grid-wrap")
    rags = at(noise(5, 60, 1.25))
    shreds = at(noise(18, 160, 1.0))
    grit = noise(60, 400, 0.6)
    web = lambda d, w: np.exp(-((np.maximum(d, 0) / w) ** 0.9))
    # A piece of foam is thick in its middle, holed by bubbles, and frays into crumbs at its rim.
    lace = 1.0 * rags + 0.42 * shreds + 0.75 * web(mid, 0.20) + 0.85 * web(small, 0.30) + 0.35 * web(tiny, 0.4) + 0.10 * grit
    u, v = stirred(1, 2.0, [(6, 11), (14, 24)])
    small, tiny = cells(u, v, 47 ** 2), cells(u, v, 110 ** 2, 1.2)
    froth = 0.8 * web(small, 0.3) + 0.85 * web(tiny, 0.4) + 0.20 * noise(4, 14, 1.0) + 0.05 * grit

    su, sv = stirred(1, 2.0, [(3, 6), (8, 14)])
    long_ = noise(3, 70, 0.75, 9.0)
    long_ = map_coordinates(long_, [sv % N, su % N], order=1, mode="grid-wrap")
    strings = long_ + 0.9 * web(mid, 0.2) + 0.7 * web(small, 0.3) + 0.35 * noise(1, 5, 1.2, 2.0) + 0.06 * grit
    return np.stack([rank(lace), rank(froth), rank(strings)], -1)


def save(path, rgb):
    cv.imwrite(str(path), np.round(rgb[..., ::-1] * 255).astype(np.uint8), [cv.IMWRITE_PNG_COMPRESSION, 9])


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    foam = bake_foam()
    save(out / "water_foam.png", foam)
    waves = bake_waves()
    save(out / "water_waves.png", waves)
    if len(sys.argv) > 2:
        see = Path(sys.argv[2])
        see.mkdir(parents=True, exist_ok=True)
        rows = []
        for c in range(3):
            row = []
            for share in (0.12, 0.3, 0.55, 0.85):
                m = np.clip((foam[..., c] - (1 - share)) / 0.12 + 0.5, 0, 1)[..., None]
                row.append(np.array([0.10, 0.17, 0.16]) * (1 - m) + np.array([0.87, 0.88, 0.83]) * m)
            rows.append(np.concatenate(row, 1))
        cv.imwrite(str(see / "foam.jpg"), cv.resize(np.concatenate(rows, 0)[..., ::-1] * 255, None, fx=0.5, fy=0.5, interpolation=cv.INTER_AREA))
        nx, ny = (waves[..., 0] - 0.5) * 2 * SLOPE_FULL, (waves[..., 1] - 0.5) * 2 * SLOPE_FULL
        lit = np.clip(0.5 + 0.9 * nx + 0.5 * ny, 0, 1)
        cv.imwrite(str(see / "waves.jpg"), np.tile(lit, (1, 2)) * 255)
