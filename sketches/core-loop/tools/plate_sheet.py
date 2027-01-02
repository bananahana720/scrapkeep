#!/usr/bin/env python3
"""Bake the tiling sheet of enamelled iron plates that big machines wear. Requires numpy, scipy and Pillow.

python3 tools/plate_sheet.py assets/textures/plates

It is modelled as a height field at four times the size of the pictures: lapped plates in four rows, rivets, weld beads,
dents, and enamel that has sprung off down to the iron. The pictures are what that relief gives:
plates_albedo.png  What to multiply the paint's own colour with: white is clean.
plates_normal.png  The relief.
plates_orm.png     R how open a place lies, G roughness, B metal.
Up on a wall is up in the picture. Rows are a quarter of the tile high, plates half of it wide.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates

OUT = 1024
FINE = 4
N = OUT * FINE
# A tile is this many metres wide as the machine is drawn.
METRES = 6.0
PX = METRES / N
ROWS, COLUMNS = 4, 2
RIVETS = 12
rng = np.random.default_rng(2409)


def blur(a, metres):
    return gaussian_filter(a, metres / PX, mode="wrap", truncate=3.0)


def noise(low, high, power, size=1024, stretch=1.0):
    """Periodic noise between two wave numbers per tile, ranked from 0 to 1. Stretch draws it out downwards."""
    f = np.fft.fftfreq(size) * size
    kx, ky = np.meshgrid(f, f)
    k = np.hypot(kx, ky * stretch)
    amp = np.where((k >= low) & (k <= high), np.maximum(k, 1e-6) ** -power, 0.0)
    out = np.fft.ifft2(np.fft.fft2(rng.standard_normal((size, size))) * amp).real
    order = np.empty(out.size)
    order[np.argsort(out, axis=None, kind="stable")] = np.linspace(0.0, 1.0, out.size)
    return grow(order.reshape(out.shape))


def grow(a):
    if a.shape[0] == N:
        return a
    at = (np.arange(N) + 0.5) * a.shape[0] / N - 0.5
    return map_coordinates(a, np.meshgrid(at, at, indexing="ij"), order=1, mode="grid-wrap")


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def spread(mask, metres):
    """How near a place is to the mask, 1 on it and 0 from `metres` away. Goes round the tile's edge."""
    pad = int(metres / PX) + 2
    far = distance_transform_edt(~np.pad(mask, pad, mode="wrap"))[pad:-pad, pad:-pad] * PX
    return np.clip(1.0 - far / metres, 0.0, 1.0)


def main(folder):
    v, u = (np.mgrid[0:N, 0:N].astype(np.float32) + 0.5) * PX
    row_m, plate_m = METRES / ROWS, METRES / COLUMNS
    row = (v / row_m).astype(int)
    down = v - row * row_m
    aside = (u + (row % 2) * plate_m * 0.5) % plate_m
    plate = row * COLUMNS + ((u + (row % 2) * plate_m * 0.5) / plate_m).astype(int) % COLUMNS

    # Plates: each hangs a little differently, its foot laps over the one below.
    tilt = rng.normal(0.0, 1.0, (ROWS * COLUMNS, 3))
    height = 0.004 * tilt[plate, 0] * 0.3 + 0.010 * step(0.15, 1.0, down / row_m)
    height += 0.0022 * (noise(3, 14, 1.0) - 0.5) * 2.0
    for _ in range(14):
        cx, cy, wide = rng.uniform(0, METRES), rng.uniform(0, METRES), rng.uniform(0.07, 0.24)
        dx, dy = (u - cx + METRES / 2) % METRES - METRES / 2, (v - cy + METRES / 2) % METRES - METRES / 2
        height -= wide * 0.085 * np.exp(-((dx / wide) ** 2 + (dy / (wide * rng.uniform(0.6, 1.3))) ** 2))

    # Upright joints are welded: a bead laid in ripples.
    off = np.minimum(aside, plate_m - aside)
    wander = 0.006 * (noise(2, 30, 0.6) - 0.5)
    bead = np.clip(1.0 - ((off + wander) / 0.030) ** 2, 0.0, 1.0)
    height += 0.011 * np.sqrt(bead) * (0.78 + 0.22 * np.sin(v / 0.021 * np.pi + 9.0 * off))
    height -= 0.004 * step(0.055, 0.03, off) * (bead <= 0.0)

    # Rivets along the foot of every row, one or two gone.
    pitch = plate_m / RIVETS
    along = (aside + pitch * 0.5) % pitch - pitch * 0.5
    turn = (aside / pitch + 0.5).astype(int) % RIVETS
    gone = rng.random((ROWS * COLUMNS, RIVETS)) < 0.05
    r = np.hypot(along, down - (row_m - 0.085))
    head = np.clip(1.0 - (r / 0.034) ** 2, 0.0, 1.0)
    lost = gone[plate, turn]
    height += np.where(lost, -0.012 * (head > 0.3), 0.017 * np.sqrt(head))
    seat = step(0.075, 0.034, r)

    # Where enamel lets go: in a few places, at edges and rivets first. The flats stay whole.
    lap = step(0.05, 0.0, np.minimum(row_m - down, down + 0.02))
    flakes = 0.72 * noise(5, 40, 1.6) + 0.28 * noise(20, 300, 1.2)
    weak = flakes + 0.34 * lap + 0.20 * bead + 0.14 * seat + 0.45 * (noise(2, 6, 1.0) - 0.5)
    chip = weak > np.quantile(weak, 0.978)
    chip |= (head > 0.2) & (weak > np.quantile(weak, 0.88))
    halo = spread(chip, 0.045)
    pits = noise(60, 500, 0.4)
    iron = blur(chip.astype(np.float32), 0.002)
    height -= iron * (0.0045 + 0.0035 * pits)

    small = lambda a: a.reshape(OUT, FINE, OUT, FINE).mean((1, 3))
    grade = lambda a, axis: (np.roll(a, -1, axis) - np.roll(a, 1, axis)) / (2.0 * PX)
    gx, gy = small(grade(height, 1)), small(grade(height, 0))
    normal = np.dstack([-gx, gy, np.ones_like(gx)])
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)

    sunk = sum(np.clip((blur(height, m) - height) / m, 0.0, 1.0) * k for m, k in ((0.012, 1.6), (0.04, 2.2), (0.12, 2.5)))
    proud = np.clip((height - blur(height, 0.02)) / 0.006, 0.0, 1.0)
    shut = np.clip(sunk, 0.0, 0.8)

    # Rust runs down from what is open, soot and grease stay in the corners.
    run = np.zeros((OUT, OUT), np.float32)
    feed = small(chip.astype(np.float32)) * small(noise(8, 90, 0.5) > 0.62)
    carried = np.zeros(OUT, np.float32)
    fade = np.exp(-METRES / OUT / 0.20)
    for i in range(2 * OUT):
        carried = np.maximum(carried * fade, feed[i % OUT])
        carried = 0.06 * np.roll(carried, 1) + 0.88 * carried + 0.06 * np.roll(carried, -1)
        run[i % OUT] = carried
    run = np.clip(run * 1.5, 0.0, 1.0)

    cloud, grain = noise(2, 9, 1.0), noise(40, 400, 0.5)
    tone = np.ones((N, N, 3), np.float32) * (0.95 + 0.05 * grain + 0.05 * (rng.random(ROWS * COLUMNS) - 0.5)[plate])[..., None]
    lay = lambda base, colour, share: base + (np.array(colour, np.float32) - base) * share[..., None]
    tone = lay(tone, (0.62, 0.52, 0.40), np.clip(shut * 1.1 + 0.10 * step(0.55, 1.0, cloud), 0.0, 0.75))
    tone = lay(tone, (0.62, 0.36, 0.20), 0.55 * halo**2 * (0.4 + 0.6 * grain))
    rust = np.array((0.13, 0.10, 0.09), np.float32) + np.array((0.22, 0.09, 0.03), np.float32) * step(0.35, 0.85, 0.5 * pits + 0.5 * cloud)[..., None]
    tone = tone + (rust - tone) * iron[..., None]
    bright = iron * proud * step(0.5, 0.8, grain)
    tone = lay(tone, (0.62, 0.60, 0.58), 0.7 * bright)
    albedo = np.dstack([small(tone[..., i]) for i in range(3)])
    albedo = lay(albedo, (0.56, 0.31, 0.17), 0.55 * run)

    rough = 0.34 + 0.14 * cloud + 0.30 * shut + 0.10 * halo + 0.06 * grain
    rough = rough + (0.86 - 0.42 * bright - rough) * iron
    orm = np.dstack([1.0 - small(shut), np.clip(small(rough) + 0.15 * run, 0.0, 1.0), small(iron * (0.35 + 0.5 * bright))])

    out = Path(folder)
    out.mkdir(parents=True, exist_ok=True)
    srgb = np.where(albedo <= 0.0031308, albedo * 12.92, 1.055 * np.clip(albedo, 1e-6, 1.0) ** (1 / 2.4) - 0.055)
    for name, picture in (("albedo", srgb), ("normal", normal * 0.5 + 0.5), ("orm", orm)):
        Image.fromarray((np.clip(picture, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)).save(out / f"plates_{name}.png", optimize=True)
    print("mean tone", albedo.mean((0, 1)).round(3), "iron", round(float(iron.mean()), 3))


if __name__ == "__main__":
    main(sys.argv[1])
