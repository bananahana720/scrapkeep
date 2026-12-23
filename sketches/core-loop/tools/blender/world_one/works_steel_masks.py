"""Bakes the masks the powerhouse's steel shader mixes paint, primer, rust and bare metal with
(assets/shaders/works_steel.gdshader), 2048 and tileable, 4 m to the tile:

  works_steel_wear.webp   R rust blooms, G paint flakes, B scratches along the plate (U), A runs down it (V)
  works_steel_dents.webp  normal map of the plate itself: rolling waves, hammer dents, pits

Every wear channel is spread so that its values are even between 0 and 1: a shader that asks for
`wear < 0.3` gets 30 % of the surface, whatever the noise looked like. All noise is made in the
frequency domain, so the tiles have no seam. Same input, same bytes.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/works_steel_masks.py
"""
import os
import struct
import subprocess
import tempfile
import zlib

import numpy as np

SIDE = 2048
OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets",
                                    "textures", "pbr"))
FX = np.fft.fftfreq(SIDE)[None, :] * SIDE
FY = np.fft.fftfreq(SIDE)[:, None] * SIDE


def field(seed, low, high, slope=1.0, stretch_x=1.0, stretch_y=1.0):
    """Noise with waves between `low` and `high` to the tile. A stretch above 1 draws it out along that axis."""
    f = np.sqrt((FX * stretch_x) ** 2 + (FY * stretch_y) ** 2)
    gate = 1.0 / (1.0 + (low / np.maximum(f, 0.5)) ** 6) / (1.0 + (f / high) ** 6)
    spectrum = np.fft.fft2(np.random.RandomState(seed).standard_normal((SIDE, SIDE)))
    out = np.real(np.fft.ifft2(spectrum * gate * np.maximum(f, 0.5) ** -slope))
    return (out - out.mean()) / out.std()


def warp(img, dx, dy):
    """Moves every texel by (dx, dy) texels, wrapped, with linear reading."""
    y, x = np.mgrid[0:SIDE, 0:SIDE].astype(np.float64)
    x, y = x + dx, y + dy
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    a = img[y0 % SIDE, x0 % SIDE] * (1 - fx) + img[y0 % SIDE, (x0 + 1) % SIDE] * fx
    b = img[(y0 + 1) % SIDE, x0 % SIDE] * (1 - fx) + img[(y0 + 1) % SIDE, (x0 + 1) % SIDE] * fx
    return a * (1 - fy) + b * fy


def spread(img):
    order = np.argsort(img, axis=None, kind="stable")
    out = np.empty(img.size)
    out[order] = np.linspace(0.0, 1.0, img.size)
    return out.reshape(img.shape)


def step(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def blooms():
    """Rust starts at points and eats outward: soft islands with a grainy, bitten edge."""
    base = field(11, 2, 40, 1.5)
    bite = field(12, 40, 700, 0.7)
    return spread(warp(base, 14 * field(13, 8, 60), 14 * field(14, 8, 60)) + 0.42 * bite)


def flakes():
    """Paint leaves in chips: patches with sharp, angular borders, and small chips beside the big ones."""
    big = warp(field(21, 3, 60, 1.2), 9 * np.sign(field(22, 30, 160)), 9 * np.sign(field(23, 30, 160)))
    chips = np.abs(field(24, 24, 240, 0.6))
    return spread(big - 0.9 * np.maximum(0.0, chips - 1.5) + 0.16 * field(25, 200, 900, 0.3))


def scratches():
    fine = field(31, 30, 900, 0.2, stretch_x=46)
    gouges = np.maximum(0.0, field(32, 30, 500, 0.2, stretch_x=26) - 2.1) * 2.4
    return spread(fine + gouges + 0.5 * field(33, 4, 40, 1.0, stretch_x=6))


def runs():
    """Stains that start at a point and thin out on their way down."""
    wide = field(41, 5, 90, 0.8, stretch_y=16)
    thin = field(42, 40, 420, 0.5, stretch_y=30)
    return spread(wide + 0.55 * thin + 0.25 * field(43, 60, 500, 0.6))


def dents():
    waves = 0.9 * field(51, 2, 9, 1.0)
    hammer = 0.12 * field(52, 14, 40, 0.8)
    pits = -0.20 * np.maximum(0.0, field(53, 120, 700, 0.4) - 1.1) * step(-0.3, 1.2, field(54, 3, 24, 1.2))
    skin = 0.018 * field(55, 200, 900, 0.2)
    return waves * 1.0 + hammer + pits + skin


def write(name, rgb):
    data = np.clip(np.round(rgb * 255.0), 0, 255).astype(np.uint8)
    rows = b"".join(b"\0" + row.tobytes() for row in data)

    def chunk(tag, body):
        return struct.pack(">I", len(body)) + tag + body + struct.pack(">I", zlib.crc32(tag + body))

    kind = 6 if data.shape[2] == 4 else 2
    path = os.path.join(OUT, name + ".webp")
    with tempfile.NamedTemporaryFile(suffix=".png") as out:
        out.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", SIDE, SIDE, 8, kind, 0, 0, 0))
                  + chunk(b"IDAT", zlib.compress(rows, 1)) + chunk(b"IEND", b""))
        out.flush()
        subprocess.run(["magick", out.name, "-quality", "94", "-define", "webp:exact=true", "-define",
                        "webp:alpha-quality=94", "-define", "webp:use-sharp-yuv=1", path], check=True)
    print("wrote", path)


def main():
    write("works_steel_wear", np.stack((blooms(), flakes(), scratches(), runs()), axis=-1))
    height = dents()
    # Each wave adds by its slope, so the broad ones need their height scaled up to be seen at all.
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 2.6
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 2.6
    n = np.stack((-dx, dy, np.ones_like(height)), axis=-1)
    write("works_steel_dents", n / np.linalg.norm(n, axis=-1, keepdims=True) * 0.5 + 0.5)


main()
