"""Pack a scanned sky for the dome beyond the land.

  python far_sky.py <name> <scan.hdr>     Radiance equirect, 8192 x 4096
  python far_sky.py <name> clear          A cloudless evening, worked out instead of scanned

The scan is split in two. A small HDR picture holds colour and the smooth fall of
light. A large grey picture holds how far each fine point departs from it, in
stops, so clouds stay crisp without storing every pixel in HDR and clear sky cannot band.
Rows run from 64 degrees above the horizon to 2 below. The sun's disc is cut out,
the shader draws it where the stage's light stands. Prints the sun's bearing in the scan.
"""

import sys
from pathlib import Path

import numba as nb
import numpy as np
from PIL import Image
from scipy import ndimage

from far_import import settings

OUT = Path(__file__).resolve().parent.parent / "assets" / "far" / "sky"
TOP, LOW = 64.0, -2.0
FINE = (8192, 1024)
SMALL = (1024, 160)
STOPS = 2.5


@nb.njit(cache=True)
def unpack(data, out):
    h, w = out.shape[:2]
    q = 0
    for y in range(h):
        q += 4
        for c in range(4):
            x = 0
            while x < w:
                n = data[q]
                q += 1
                if n > 128:
                    for k in range(n - 128):
                        out[y, x + k, c] = data[q]
                    q += 1
                    x += n - 128
                else:
                    for k in range(n):
                        out[y, x + k, c] = data[q + k]
                    q += n
                    x += n


def read_hdr(path):
    blob = Path(path).read_bytes()
    a = blob.index(b"\n\n") + 2
    b = blob.index(b"\n", a)
    size = blob[a:b].split()
    raw = np.empty((int(size[1]), int(size[3]), 4), np.uint8)
    unpack(np.frombuffer(blob, np.uint8, offset=b + 1), raw)
    return raw


def linear(raw):
    return raw[..., :3].astype(np.float32) * np.ldexp(1.0, raw[..., 3].astype(np.int32) - 136).astype(np.float32)[..., None]


def write_hdr(path, rgb):
    top = np.maximum(rgb.max(2), 1e-9)
    m, e = np.frexp(top)
    out = np.zeros(rgb.shape[:2] + (4,), np.uint8)
    out[..., :3] = np.clip(rgb * (m * 256 / top)[..., None], 0, 255)
    out[..., 3] = np.clip(e + 128, 0, 255)
    head = f"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y {rgb.shape[0]} +X {rgb.shape[1]}\n".encode()
    Path(path).write_bytes(head + out.tobytes())


def cut(name, whole, quality):
    """The round of the horizon in four pictures of 2048."""
    for i in range(4):
        path = OUT / f"{name}_fine_{i}.webp"
        whole.crop((i * 2048, 0, (i + 1) * 2048, whole.height)).save(path, "WEBP", quality=quality, method=4)
        settings(path, "raw")


def main(name, path):
    raw = read_hdr(path)
    h, w = raw.shape[:2]
    a, b = int((90 - TOP) / 180 * h), int((90 - LOW) / 180 * h)
    sky = linear(raw[a:b])
    luma = sky @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    soft = ndimage.gaussian_filter(luma, 6, mode=("nearest", "wrap"))
    y, x = np.unravel_index(np.argmax(soft), soft.shape)
    print(f"{name}: sun {TOP - (y + 0.5) / h * 180:.1f} degrees up, at {x / w:.4f} of the width")
    # Even skies: the median of the upper sky becomes 0.35. The disc is held to a soft bright patch.
    scale = 0.35 / np.median(luma)
    sky, luma = sky * scale, luma * scale
    cap = 9.0
    sky *= (np.minimum(luma, cap) / np.maximum(luma, 1e-6))[..., None]
    luma = np.minimum(luma, cap)
    small = np.stack([np.asarray(Image.fromarray(sky[..., i]).resize(SMALL, Image.BOX)) for i in range(3)], 2)
    small = ndimage.gaussian_filter(small, (0.7, 0.7, 0), mode=("nearest", "wrap", "nearest"))
    fine = np.asarray(Image.fromarray(luma).resize(FINE, Image.LANCZOS))
    base = small @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    gy = np.clip((np.arange(FINE[1]) + 0.5) / FINE[1] * SMALL[1] - 0.5, 0, SMALL[1] - 1)
    gx = (np.arange(FINE[0]) + 0.5) / FINE[0] * SMALL[0] - 0.5
    grid = np.meshgrid(gy, gx, indexing="ij")
    under = ndimage.map_coordinates(base, grid, order=1, mode="grid-wrap")
    stops = np.log2(np.maximum(fine, 1e-5) / np.maximum(under, 1e-5))
    code = np.clip(stops / (2 * STOPS) + 0.5, 0, 1)
    OUT.mkdir(parents=True, exist_ok=True)
    cut(name, Image.fromarray((code * 255 + 0.5).astype(np.uint8), "L"), 90)
    write_hdr(OUT / f"{name}_light.hdr", small)
    settings(OUT / f"{name}_light.hdr", "exact")


# A cloudless sky with the sun on the horizon: colour at each height in degrees, towards the
# sun, a quarter turn from it and away from it, where the pink band stands over the earth's own shade.
EVENING = {
    "up": [-2, 0, 3, 7, 13, 22, 36, 64],
    "sun": [(1.50, .62, .20), (1.75, .78, .27), (1.55, .86, .38), (1.12, .80, .50), (.66, .64, .60), (.34, .47, .64), (.17, .31, .57), (.09, .19, .43)],
    "side": [(.58, .40, .36), (.66, .45, .39), (.68, .50, .45), (.55, .49, .52), (.36, .43, .58), (.215, .345, .60), (.135, .26, .54), (.085, .175, .42)],
    "away": [(.25, .27, .38), (.28, .30, .42), (.38, .34, .46), (.47, .38, .49), (.34, .36, .55), (.19, .30, .56), (.12, .235, .51), (.08, .165, .41)],
}
EVENING_SUN = 0.6


def clear(name):
    up = TOP - (np.arange(SMALL[1]) + 0.5) / SMALL[1] * (TOP - LOW)
    turn = np.abs(((np.arange(SMALL[0]) + 0.5) / SMALL[0] - EVENING_SUN + 0.5) % 1 - 0.5) * 2
    column = {k: np.stack([np.interp(up, EVENING["up"], np.log([c[i] for c in EVENING[k]])) for i in range(3)], 1) for k in ("sun", "side", "away")}
    near = np.exp(-(turn / 0.30) ** 2)[None, :, None]
    far = (0.5 - 0.5 * np.cos(np.pi * np.clip((turn - 0.35) / 0.6, 0, 1)))[None, :, None]
    log = column["side"][:, None] * (1 - near) * (1 - far) + column["sun"][:, None] * near + column["away"][:, None] * far * (1 - near)
    # Forward glow round the place where the sun went down.
    glow = np.exp(-turn * 180 / 13) * np.exp(-np.maximum(up[:, None], 0) / 7)
    sky = np.exp(log) * (1 + 1.5 * glow[..., None])
    sky = ndimage.gaussian_filter(sky, (3, 6, 0), mode=("nearest", "wrap", "nearest"))
    write_hdr(OUT / f"{name}_light.hdr", sky)
    for i in range(4):  # no cloud, no fine shapes
        path = OUT / f"{name}_fine_{i}.webp"
        Image.fromarray(np.full((16, 16), 128, np.uint8), "L").save(path, "WEBP", lossless=True)
        settings(path, "raw")
    settings(OUT / f"{name}_light.hdr", "exact")


if __name__ == "__main__":
    if sys.argv[2] == "clear":
        clear(sys.argv[1])
    else:
        main(sys.argv[1], sys.argv[2])
