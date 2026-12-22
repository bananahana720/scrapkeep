"""Bakes the powerhouse's two tiling texture sets: bare hot steel and soot (1024, albedo, normal,
roughness) into assets/textures/pbr/nb3_w1_{hot_steel,soot}_*.png, where W1_PBR_SETS finds them.

The game multiplies albedo by each piece's vertex colour, so both albedos sit light and carry only
what paint cannot: mill scale, temper tints, pitting and rust freckles; soft soot clumps and ash.
All noise is periodic, so the tiles have no seam. Same input, same bytes.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/ph_textures.py
"""
import os
import struct
import zlib

import numpy as np

SIDE = 1024
OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets",
                                    "textures", "pbr"))


def noise(seed, cells_x, cells_y=None):
    """Periodic value noise in [0, 1], cells_x by cells_y lattice cells to the tile."""
    cells_y = cells_y or cells_x
    lat = np.random.RandomState(seed).random_sample((cells_y, cells_x))

    def axis(cells):
        t = np.arange(SIDE) * cells / SIDE
        i = t.astype(int)
        f = t - i
        return i % cells, (i + 1) % cells, f * f * (3 - 2 * f)

    x0, x1, fx = axis(cells_x)
    y0, y1, fy = axis(cells_y)
    top = lat[np.ix_(y0, x0)] * (1 - fx) + lat[np.ix_(y0, x1)] * fx
    low = lat[np.ix_(y1, x0)] * (1 - fx) + lat[np.ix_(y1, x1)] * fx
    return top * (1 - fy[:, None]) + low * fy[:, None]


def fbm(seed, cells, octaves=4, gain=0.55):
    total, amp, norm = 0.0, 1.0, 0.0
    for k in range(octaves):
        total = total + amp * noise(seed + 17 * k, cells << k)
        norm += amp
        amp *= gain
    return total / norm


def step(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def blend(rgb, colour, weight):
    return rgb + (np.array(colour) - rgb) * weight[..., None]


def normal_map(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.stack((-dx, -dy, np.ones_like(height)), axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def write_png(path, rgb):
    data = (np.clip(rgb, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
    raw = b"".join(b"\0" + data[y].tobytes() for y in range(SIDE))

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", SIDE, SIDE, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    print("WROTE", path)


def gray(a):
    return np.repeat(a[..., None], 3, axis=-1)


def hot_steel():
    rgb = np.ones((SIDE, SIDE, 3)) * np.array((0.80, 0.78, 0.76))
    scale = step(0.5, 0.58, fbm(3, 6))
    rgb = blend(rgb, (0.62, 0.62, 0.66), scale * 0.85)
    straw = step(0.55, 0.78, fbm(41, 3, 3))
    violet = step(0.56, 0.8, fbm(59, 3, 3))
    rgb = blend(rgb, (0.90, 0.74, 0.50), straw * 0.6)
    rgb = blend(rgb, (0.62, 0.62, 0.86), violet * 0.55)
    runs = step(0.56, 0.82, noise(71, 96, 4)) * step(0.45, 0.7, fbm(73, 5, 2))
    rgb = blend(rgb, (0.55, 0.42, 0.33), runs * 0.45)
    freckle = step(0.66, 0.8, fbm(11, 48, 3)) * step(0.45, 0.68, fbm(13, 5, 3))
    rgb = blend(rgb, (0.78, 0.44, 0.26), freckle * 0.9)
    pits = step(0.78, 0.9, noise(23, 160))
    rgb = blend(rgb, (0.42, 0.39, 0.38), pits * 0.55)
    grain = noise(29, 384) - 0.5
    rgb = rgb + grain[..., None] * 0.07 + (fbm(31, 12) - 0.5)[..., None] * 0.14
    height = scale * 0.6 + fbm(5, 24) * 0.5 - pits * 0.7 + freckle * 0.35 + grain * 0.12
    rough = 0.55 - scale * 0.14 + freckle * 0.35 + runs * 0.15 + (fbm(37, 20) - 0.5) * 0.25
    return rgb, normal_map(height, 2.2), gray(rough)


def soot():
    rgb = np.ones((SIDE, SIDE, 3)) * np.array((0.66, 0.64, 0.63))
    clump = fbm(101, 8, 5, 0.65)
    rgb = blend(rgb, (0.36, 0.34, 0.34), step(0.48, 0.68, clump) * 0.9)
    bare = step(0.6, 0.8, fbm(103, 4, 4))
    rgb = blend(rgb, (0.80, 0.70, 0.62), bare * 0.5)
    streak = step(0.55, 0.85, noise(107, 64, 3)) * step(0.4, 0.65, fbm(109, 4, 2))
    rgb = blend(rgb, (0.30, 0.28, 0.28), streak * 0.6)
    ash = step(0.8, 0.9, noise(113, 200)) * step(0.5, 0.7, fbm(127, 6, 3))
    rgb = blend(rgb, (0.98, 0.95, 0.90), ash * 0.85)
    grain = noise(131, 320) - 0.5
    rgb = rgb + grain[..., None] * 0.1
    height = clump * 0.8 + fbm(137, 40, 3) * 0.5 + grain * 0.2 + ash * 0.2
    rough = 0.9 + (clump - 0.5) * 0.2
    return rgb, normal_map(height, 2.0), gray(rough)


for name, bake in (("hot_steel", hot_steel), ("soot", soot)):
    albedo, normal, rough = bake()
    for channel, image in (("albedo", albedo), ("normal", normal), ("roughness", rough)):
        write_png(os.path.join(OUT, "nb3_w1_%s_%s.png" % (name, channel)), image)
