"""The parks' smoke: a simulated column baked with light from six sides.

A small gas solver (buoyancy, vorticity, dissolve) runs the column, then every frame is lit from
right, left, top, bottom, front and back by summing density along each axis, and seen from the
front. The game blends the six by where the sun is, and leans the column with its own wind. Two
textures hold a looping flipbook:

  <name>_a.png  R right, G top,    B back,  A opacity
  <name>_b.png  R left,  G bottom, B front, A 255

Run inside Blender for its numpy; nothing of Blender's scene is used. The same seed gives the
same smoke.

Usage:
  blender -b --factory-startup --python-exit-code 1 \\
    --python sketches/core-loop/tools/blender/smoke_column.py -- [--out-dir DIR] [--cache DIR]
      [--variant column]
"""

import argparse
import math
import os
import struct
import sys
import time
import zlib

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "..", "..", "assets", "smoke")

FRAMES = 64
# Frames of the next loop blended back into the first ones, so the flipbook closes.
BLEND = 16
ATLAS_COLS = 8
VARIANTS = {
    "column": {
        # Cells across, across and up; the card keeps that shape.
        "grid": (128, 96, 224), "warmup": 340, "step": 2, "seed": 3,
        "source": 9.0, "heat": 1.0, "rise": 0.065, "weight": 0.012, "swirl": 0.34,
        "push": 0.8, "stir": 0.14, "cool": 0.997, "fade": 0.996, "extinction": 0.5,
        # Above this share of the height the column thins out, so its head ends in the air.
        "thin_from": 0.62, "thin": 0.022,
        # The thinnest smoke kept and where it is already solid: what gives each billow an edge.
        # 8 x 8 cells make the sheet: 256 high keeps its long side at 2048, the texture budget.
        "edge": (0.05, 0.42), "tile": (146, 256),
    },
}


class Gas:
    """Smoke on a grid, one cell to the unit and one step to the unit of time."""

    def __init__(self, cfg):
        self.cfg = cfg
        self.shape = cfg["grid"]
        self.rng = np.random.default_rng(cfg["seed"])
        self.vel = np.zeros((3,) + self.shape, dtype=np.float32)
        self.smoke = np.zeros(self.shape, dtype=np.float32)
        self.heat = np.zeros(self.shape, dtype=np.float32)
        self.cells = np.stack(np.meshgrid(*[np.arange(n, dtype=np.float32) for n in self.shape], indexing="ij"))
        waves = [2.0 * np.pi * np.fft.fftfreq(n) for n in self.shape[:2]] + [2.0 * np.pi * np.fft.rfftfreq(self.shape[2])]
        k = np.meshgrid(*waves, indexing="ij")
        # Central differences in both the gradient and the divergence, so they cancel exactly.
        self.wave = np.stack([1j * np.sin(part) for part in k]).astype(np.complex64)
        self.spread = (self.wave ** 2).sum(axis=0).real.astype(np.float32)
        self.spread[np.abs(self.spread) < 1e-6] = np.inf
        # Lumps of fuel that wander the hearth: each is one billow's worth of start.
        self.lumps = self.rng.random((7, 4)) * np.array([1.0, 2.0 * np.pi, 2.0 * np.pi, 1.0])
        top = np.linspace(0.0, 1.0, self.shape[2], dtype=np.float32)
        self.sponge = 1.0 - np.clip((top - 0.9) / 0.1, 0.0, 1.0) * 0.4
        self.thinning = 1.0 - np.clip((top - cfg["thin_from"]) / (1.0 - cfg["thin_from"]), 0.0, 1.0) * cfg["thin"]
        self.tick = 0

    def feed(self):
        cfg = self.cfg
        deep = 8
        xy = self.cells[:2, :, :, :deep]
        centre = np.array(self.shape[:2], dtype=np.float32)[:, None, None, None] / 2.0
        fuel = np.zeros(xy.shape[1:], dtype=np.float32)
        for reach, turn, beat, size in self.lumps:
            angle = turn + self.tick * 0.021 * (0.5 + size)
            at = np.array([np.cos(angle), np.sin(angle)], dtype=np.float32)[:, None, None, None]
            off = xy - centre - at * np.sqrt(reach) * cfg["source"]
            strength = max(0.0, np.sin(self.tick * 0.13 * (0.6 + size) + beat)) * 1.6
            fuel += strength * np.exp(-(off ** 2).sum(axis=0) / (cfg["source"] * (0.3 + 0.35 * size)) ** 2)
        fuel = np.minimum(fuel, 1.5)
        slab = (slice(None), slice(None), slice(1, deep + 1))
        hot = fuel > 0.05
        self.smoke[slab][hot] = np.maximum(self.smoke[slab][hot], fuel[hot])
        self.heat[slab][hot] = np.maximum(self.heat[slab][hot], fuel[hot] * cfg["heat"])
        jitter = self.rng.standard_normal((3,) + fuel.shape, dtype=np.float32) * cfg["stir"]
        jitter[2] += cfg["push"]
        self.vel[(slice(None),) + slab] += (jitter - self.vel[(slice(None),) + slab] * 0.5) * hot * 0.5

    def forces(self):
        cfg = self.cfg
        self.vel[2] += cfg["rise"] * self.heat - cfg["weight"] * self.smoke
        curl = np.stack([
            diff(self.vel[2], 1) - diff(self.vel[1], 2),
            diff(self.vel[0], 2) - diff(self.vel[2], 0),
            diff(self.vel[1], 0) - diff(self.vel[0], 1),
        ])
        size = np.sqrt((curl ** 2).sum(axis=0))
        toward = np.stack([diff(size, axis) for axis in range(3)])
        toward /= np.sqrt((toward ** 2).sum(axis=0)) + 1e-5
        # Put back the small whirls the grid smooths away: they are the cauliflower.
        self.vel += cfg["swirl"] * np.cross(toward, curl, axis=0).astype(np.float32)

    def project(self):
        spectrum = np.fft.rfftn(self.vel, axes=(1, 2, 3))
        pressure = (self.wave * spectrum).sum(axis=0) / self.spread
        spectrum -= self.wave * pressure
        self.vel = np.fft.irfftn(spectrum, s=self.shape, axes=(1, 2, 3)).astype(np.float32)

    def carry(self):
        back = Lookup(self.shape, self.cells - self.vel)
        ahead = Lookup(self.shape, self.cells + self.vel)
        # Forward and back again measures the blur; half of it is taken back out.
        first = back(self.smoke)
        low, high = back.bounds(self.smoke)
        self.smoke = np.clip(first + 0.5 * (self.smoke - ahead(first)), low, high) * self.cfg["fade"]
        self.heat = back(self.heat) * self.cfg["cool"]
        self.vel = np.stack([back(part) for part in self.vel])
        self.vel *= self.sponge
        self.smoke *= self.sponge * self.thinning
        self.smoke[:, :, 0] = 0.0
        # Nothing may come round the far side of a periodic box.
        for field in (self.smoke, self.heat):
            field[:2] = field[-2:] = 0.0
            field[:, :2] = field[:, -2:] = 0.0

    def step(self):
        self.feed()
        self.forces()
        self.project()
        self.carry()
        self.tick += 1


def diff(field, axis):
    return (np.roll(field, -1, axis) - np.roll(field, 1, axis)) * 0.5


class Lookup:
    """Trilinear reads at many points at once; the corners are found once and reused."""

    def __init__(self, shape, points):
        nx, ny, nz = shape
        x = np.clip(points[0], 0.0, nx - 1.001)
        y = np.clip(points[1], 0.0, ny - 1.001)
        z = np.clip(points[2], 0.0, nz - 1.001)
        ix, iy, iz = x.astype(np.int32), y.astype(np.int32), z.astype(np.int32)
        self.fx, self.fy, self.fz = x - ix, y - iy, z - iz
        base = (ix * ny + iy) * nz + iz
        self.corners = [base + dx * ny * nz + dy * nz + dz for dx in (0, 1) for dy in (0, 1) for dz in (0, 1)]

    def __call__(self, field):
        flat = field.ravel()
        c = [flat.take(at) for at in self.corners]
        for weight in (self.fz, self.fy, self.fx):
            c = [c[i] + (c[i + 1] - c[i]) * weight for i in range(0, len(c), 2)]
        return c[0]

    def bounds(self, field):
        flat = field.ravel()
        low = flat.take(self.corners[0])
        high = low.copy()
        for at in self.corners[1:]:
            value = flat.take(at)
            np.minimum(low, value, out=low)
            np.maximum(high, value, out=high)
        return low, high


def simulate(cfg, keep):
    """Yields the density at each of `keep` frames after the warm-up."""
    gas = Gas(cfg)
    start = time.monotonic()
    for _ in range(cfg["warmup"]):
        gas.step()
        if gas.tick % 50 == 0:
            reach = np.nonzero(gas.smoke.max(axis=(0, 1)) > 0.05)[0]
            print("SMOKE step %d top %d speed %.2f %.0f s" % (gas.tick, reach.max() if reach.size else 0,
                  float(np.abs(gas.vel).max()), time.monotonic() - start), flush=True)
    for _ in range(keep):
        low, high = cfg["edge"]
        t = np.clip((gas.smoke - low) / (high - low), 0.0, 1.0)
        yield t * t * (3.0 - 2.0 * t)
        for _ in range(cfg["step"]):
            gas.step()


def before(tau, axis, from_high):
    """Optical depth between each cell and the side the light comes from."""
    if from_high:
        tau = np.flip(tau, axis)
    total = np.cumsum(tau, axis=axis) - tau * 0.5
    return np.flip(total, axis) if from_high else total


def through(depth):
    # One straight path and a weaker, longer one standing in for light bounced inside the cloud.
    return 0.72 * np.exp(-depth) + 0.28 * np.exp(-depth * 0.16)


def six_ways(rho, cfg):
    """(z, x) images: right, left, top, bottom, front, back lit, each times opacity, then opacity.

    Held times opacity so that filtering and cross-fading never mix in the dark of empty air.
    """
    tau = rho * cfg["extinction"]
    seen = np.exp(-before(tau, 1, False)) * (1.0 - np.exp(-tau))
    opacity = 1.0 - np.exp(-tau.sum(axis=1))
    lit = []
    for axis, from_high in ((0, True), (0, False), (2, True), (2, False), (1, False), (1, True)):
        light = (seen * through(before(tau, axis, from_high))).sum(axis=1)
        lit.append(light / np.maximum(seen.sum(axis=1), 1e-5) * opacity)
    # x, z -> rows from the top, columns left to right.
    return [np.flipud(image.T) for image in lit] + [np.flipud(opacity.T)]


def shrink(image, size):
    """Box-filter a (rows, cols) image down to (height, width)."""
    height, width = size[1], size[0]
    rows = (np.arange(height + 1) * image.shape[0] / height).astype(int)
    cols = (np.arange(width + 1) * image.shape[1] / width).astype(int)
    total = np.add.reduceat(np.add.reduceat(image, rows[:-1], axis=0), cols[:-1], axis=1)
    count = np.outer(np.diff(rows), np.diff(cols))
    return total / np.maximum(count, 1)


def write_png(path, rgba):
    height, width, _ = rgba.shape
    raw = b"".join(b"\x00" + rgba[row].tobytes() for row in range(height))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    with open(path, "wb") as out:
        out.write(b"\x89PNG\r\n\x1a\n")
        out.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)))
        out.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        out.write(chunk(b"IEND", b""))


def frames(cfg, cache):
    """The looping flipbook: FRAMES entries of seven (height, width) images."""
    cut = []
    for index, rho in enumerate(simulate(cfg, FRAMES + BLEND)):
        cut.append(np.stack([shrink(image, cfg["tile"]) for image in six_ways(rho, cfg)]))
        if cache and index == 0:
            os.makedirs(cache, exist_ok=True)
            np.save(os.path.join(cache, "first.npy"), rho)
        if index % 16 == 0:
            print("SMOKE lit %d/%d" % (index, FRAMES + BLEND), flush=True)
    for index in range(BLEND):
        share = index / BLEND
        cut[index] = cut[index + FRAMES] * (1.0 - share) + cut[index] * share
    return cut[:FRAMES]


def pack(cfg, book, out_dir, name):
    width, height = cfg["tile"]
    rows = math.ceil(FRAMES / ATLAS_COLS)
    a = np.zeros((height * rows, width * ATLAS_COLS, 4), dtype=np.uint8)
    b = np.zeros_like(a)
    b[..., 3] = 255
    for index, images in enumerate(book):
        opacity = images[6]
        # Empty air takes the frame's mean light, so a filtered edge stays the smoke's colour.
        fill = images[:6].sum(axis=(1, 2)) / max(float(opacity.sum()), 1e-5)
        right, left, top, bottom, front, back = (images[:6] + fill[:, None, None] * 0.02) / (opacity + 0.02)
        # A soft frame edge, so a card never shows where the box stopped.
        x = np.linspace(-1.0, 1.0, width)
        y = np.linspace(1.0, -1.0, height)
        fade = np.clip((1.0 - np.abs(x)) * 5.0, 0.0, 1.0)[None, :] * np.clip((1.0 - y) * 3.0, 0.0, 1.0)[:, None]
        top_at, left_at = (index // ATLAS_COLS) * height, (index % ATLAS_COLS) * width
        for atlas, channels in ((a, (right, top, back, opacity * fade)), (b, (left, bottom, front))):
            for channel, image in enumerate(channels):
                atlas[top_at:top_at + height, left_at:left_at + width, channel] = np.clip(image * 255.0 + 0.5, 0, 255)
    os.makedirs(out_dir, exist_ok=True)
    write_png(os.path.join(out_dir, name + "_a.png"), a)
    write_png(os.path.join(out_dir, name + "_b.png"), b)
    mean = book[0][6].mean()
    print("SMOKE wrote %s %dx%d mean opacity %.3f" % (name, a.shape[1], a.shape[0], mean))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=OUT_DIR)
    parser.add_argument("--cache", help="also keep the first frame's density here")
    parser.add_argument("--variant", default="column", choices=sorted(VARIANTS))
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    cfg = VARIANTS[args.variant]
    start = time.monotonic()
    pack(cfg, frames(cfg, args.cache), args.out_dir, args.variant)
    print("SMOKE done in %.0f s" % (time.monotonic() - start))


main()
