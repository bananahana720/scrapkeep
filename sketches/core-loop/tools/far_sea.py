"""The top of the cloud sea as one repeating tile: `far_sea.py`.

Heads of cloud are domes that carry smaller domes, down to a few metres. In some places they
crowd and tower, in others they lie flat and wide. Written as four grey tiles in one picture,
like the land's own maps: slope to the east, slope to the south, height, open sky.
"""
from pathlib import Path

import numba
import numpy as np
from PIL import Image
from scipy import ndimage

from far_import import settings

OUT = Path(__file__).resolve().parent.parent / "assets" / "far" / "sea.webp"
SIDE = 4096.0  # metres, as SEA_TILE in far_cloud.gdshaderinc
N = 1024
HIGH = 340.0   # metres from black to white, as SEA_HIGH there


@numba.njit(cache=True)
def heads(h, px, pz, radius, flat, dx):
    """Lay a dome at every point upon the shape so far. Where two meet a seam stays."""
    n = h.shape[0]
    out = h.copy()
    for i in range(px.size):
        r = radius[i]
        k = int(r / dx) + 1
        cx, cz = int(px[i] / dx), int(pz[i] / dx)
        seat = h[cz % n, cx % n] - 0.45 * r * flat[i]
        for j in range(cz - k, cz + k + 1):
            for l in range(cx - k, cx + k + 1):
                d2 = ((j + 0.5) * dx - pz[i]) ** 2 + ((l + 0.5) * dx - px[i]) ** 2
                if d2 < r * r:
                    top = seat + np.sqrt(r * r - d2) * flat[i]
                    if top > out[j % n, l % n]:
                        out[j % n, l % n] = top
    return out


def swell(rng, metres):
    """Smooth random ground that repeats, about 0 to 1."""
    a = ndimage.gaussian_filter(rng.standard_normal((N, N)).astype(np.float32), metres * N / SIDE, mode="wrap")
    a = (a - a.mean()) / a.std()
    return np.clip(0.5 + 0.25 * a, 0, 1)


def main():
    rng = np.random.default_rng(23)
    dx = SIDE / N
    crowd = swell(rng, 330)
    h = 70 * swell(rng, 420) + 26 * swell(rng, 120)
    for size, share in ((330, 0.7), (150, 0.8), (68, 0.75), (31, 0.6)):
        count = int(share * (SIDE / size) ** 2)
        px, pz = rng.random(count) * SIDE, rng.random(count) * SIDE
        thick = crowd[(pz / dx).astype(int) % N, (px / dx).astype(int) % N]
        radius = size * (0.45 + 0.75 * rng.random(count) ** 1.5) * (0.65 + 0.7 * thick)
        h = heads(h.astype(np.float64), px, pz, radius, 0.16 + 0.62 * thick, dx)
        h = ndimage.gaussian_filter(h, size * 0.075 / dx, mode="wrap")
    h -= np.percentile(h, 0.1)
    print(f"height {h.max():.0f} m, mean {h.mean():.0f} m")
    east = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * dx)
    south = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * dx)
    k = 1 / np.sqrt(1 + east ** 2 + south ** 2)
    sky = np.ones_like(h)
    for s in (8, 24, 70, 200):
        sky -= 0.24 * np.clip((ndimage.gaussian_filter(h, s / dx, mode="wrap") - h) / (0.3 * s), -0.2, 1.0)
    tiles = [np.clip(a, 0, 1) for a in (0.5 - 0.5 * east * k, 0.5 - 0.5 * south * k, h / HIGH, sky)]
    row = np.vstack([np.hstack(tiles[:2]), np.hstack(tiles[2:])])
    Image.fromarray((row * 255 + 0.5).astype(np.uint8), "L").save(OUT, "WEBP", quality=84, method=4)
    settings(OUT, "raw")
    print(f"{OUT.name} {OUT.stat().st_size / 1e6:.2f} MB")
    sun = np.array([0.80, 0.0, 0.52]); up = np.sin(np.radians(16))
    lit = np.clip((-east * 0.8 - south * 0.52) * k * np.cos(np.radians(16)) + k * up, 0, 1) * 0.8 + 0.25 * np.clip(sky, 0, 1)
    look = OUT.resolve().parents[4] / "artifacts" / "local" / "far" / "sea.png"
    Image.fromarray((np.clip(lit, 0, 1) * 255).astype(np.uint8)[:1000]).save(look)


main()
