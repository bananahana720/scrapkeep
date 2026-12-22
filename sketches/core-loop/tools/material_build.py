"""Tile construction for build_materials.py.

Every map is periodic: crops wrap, noise comes from a filtered spectrum, shapes are
drawn modulo the tile. Height is in metres and becomes the normal map and the
occlusion that darkens cracks; no line or light is painted on top of it.

Image axes: x right, y down. A tile is authored as it stands on a wall. `down`
says which image direction is world-down once the game has projected it: +1 for
Godot's triplanar materials, -1 for the World 1 architecture shader, which samples
v = world height and therefore stands a tile on its head.
"""

import zlib
from functools import lru_cache
from pathlib import Path

import numpy as np
from PIL import Image

LUMA = np.array([0.2126, 0.7152, 0.0722], np.float32)


# --- colour -----------------------------------------------------------------

def to_linear(c):
    c = np.asarray(c, np.float32)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(np.float32)


def to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055).astype(np.float32)


def lum(rgb):
    return rgb @ LUMA


def lightness(rgb_linear):
    y = lum(rgb_linear)
    return np.where(y > 0.008856, 116 * np.cbrt(y) - 16, 903.3 * y)


def srgb8(r, g, b):
    return to_linear(np.array([r, g, b], np.float32) / 255.0)


def lerp(a, b, t):
    if np.ndim(a) == 3 or np.ndim(b) == 3 or (np.ndim(t) == 2 and (np.ndim(a) == 1 or np.ndim(b) == 1)):
        t = np.asarray(t)[..., None]
    return a + (b - a) * t


def smooth(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# --- periodic fields --------------------------------------------------------

def blur(a, sigma):
    """Periodic gaussian blur."""
    if sigma <= 0.3:
        return a
    h, w = a.shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.rfftfreq(w)[None, :]
    g = np.exp(-2 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    return np.fft.irfft2(np.fft.rfft2(a) * g, s=a.shape).astype(np.float32)


def noise(rng, n, cell, stretch=(1.0, 1.0), rough=1.0):
    """Periodic fractal noise, 0..1, with features about `cell` pixels across.

    `stretch` widens features along (x, y)."""
    white = rng.standard_normal((n, n)).astype(np.float32)
    fy = np.fft.fftfreq(n)[:, None] * stretch[1]
    fx = np.fft.rfftfreq(n)[None, :] * stretch[0]
    f = np.sqrt(fx * fx + fy * fy)
    f0 = 1.0 / cell
    amp = (1.0 + (f / f0) ** 2) ** (-(1.0 + 0.5 * rough))
    amp[0, 0] = 0
    v = np.fft.irfft2(np.fft.rfft2(white) * amp, s=(n, n)).astype(np.float32)
    v = (v - v.mean()) / (v.std() + 1e-9)
    return np.clip(0.5 + v * 0.22, 0.0, 1.0)


def window(n, x0, y0, x1, y1):
    """Index grids and pixel-centre coordinates of a box on the torus."""
    ix = np.arange(int(np.floor(x0)), int(np.ceil(x1)) + 1)
    iy = np.arange(int(np.floor(y0)), int(np.ceil(y1)) + 1)
    return np.ix_(iy % n, ix % n), ix[None, :].astype(np.float32), iy[:, None].astype(np.float32)


# --- scans ------------------------------------------------------------------

# Marks too distinct to meet twice, as (x0, y0, x1, y1, shift) in 2048 px scan pixels;
# each is covered with the wood `shift` rows further along.
MARKS = {
    "rough_wood": [(1340, 60, 1690, 180, 260), (200, 1010, 460, 1100, 210),
                   (600, 690, 970, 2070, 0, 700)],
}
# Scratches that cross the grain and give a short scan away: smeared out of the
# relief by averaging along the grain (down the picture), this many source pixels.
ALONG_GRAIN = {"rough_wood": 22.0}
# Scans whose boards run across the picture; they are turned to run down it.
TURNED = {"weathered_brown_planks"}


def smear_down(a, sigma):
    """A periodic gaussian down the picture only."""
    f = np.fft.rfftfreq(a.shape[0])
    gain = np.exp(-2 * (np.pi * sigma * f) ** 2).reshape((-1,) + (1,) * (a.ndim - 1))
    return np.fft.irfft(np.fft.rfft(a, axis=0) * gain, a.shape[0], axis=0).astype(np.float32)


def cover_marks(a, marks):
    a = a.copy()
    for x0, y0, x1, y1, shift, *aside in marks:
        iy = np.arange(y0, y1) % a.shape[0]
        ix = np.arange(x0, x1) % a.shape[1]
        ramp = np.minimum(1, np.minimum(np.arange(y1 - y0), np.arange(y1 - y0)[::-1]) / 24)[:, None] \
            * np.minimum(1, np.minimum(np.arange(x1 - x0), np.arange(x1 - x0)[::-1]) / 24)[None, :]
        ramp = ramp.astype(np.float32).reshape(ramp.shape + (1,) * (a.ndim - 2))
        source = a[np.ix_((iy + shift) % a.shape[0], (ix + (aside[0] if aside else 0)) % a.shape[1])]
        a[np.ix_(iy, ix)] = a[np.ix_(iy, ix)] * (1 - ramp) + source * ramp
    return a


class Scans:
    """Scan maps resampled to a tile's pixels per metre, still periodic."""

    def __init__(self, cache, widths, scan_path):
        self.cache, self.widths, self.scan_path = cache, widths, scan_path

    @lru_cache(maxsize=None)
    def get(self, scan, ppm):
        size = max(8, int(round(self.widths[scan] * ppm)))
        out = {}
        for name in ("diff", "nor", "rough", "disp"):
            path = self.scan_path(self.cache, scan, name)
            if not path.is_file():
                raise SystemExit(f"missing {path}; run fetch first")
            image = Image.open(path)
            image = image.convert("RGB" if name in ("diff", "nor") else "L")
            a = cover_marks(np.asarray(image, np.float32) / 255.0, MARKS.get(scan, []))
            if name in ("nor", "disp") and scan in ALONG_GRAIN:
                a = smear_down(a, ALONG_GRAIN[scan] * image.width / 2048.0)
                if name == "disp":  # and its height keeps only what is narrow
                    a = a - blur(a, ALONG_GRAIN[scan] * image.width / 2048.0) + a.mean()
            a = np.pad(a, [(16, 16), (16, 16)] + [(0, 0)] * (a.ndim - 2), mode="wrap")
            planes = a[..., None] if a.ndim == 2 else a
            sized = [
                np.asarray(
                    Image.fromarray(planes[..., i]).resize(
                        (size, size), Image.LANCZOS, box=(16, 16, 16 + image.width, 16 + image.height)
                    ),
                    np.float32,
                )
                for i in range(planes.shape[2])
            ]
            out[name] = np.stack(sized, -1) if a.ndim == 3 else sized[0]
        alb = to_linear(np.clip(out["diff"], 0, 1))
        # Take the light out: flatten anything broader than a third of a metre.
        y = lum(alb)
        broad = blur(y, 0.33 * ppm)
        alb = alb * ((y.mean() / np.maximum(broad, 1e-4)) ** 0.8)[..., None]
        y = np.maximum(lum(alb), 1e-5)
        knee = float(np.percentile(y, 96))
        alb = alb * np.where(y > knee, (knee + (y - knee) * 0.25) / y, 1.0)[..., None]
        nor = out["nor"] * 2 - 1
        nz = np.maximum(nor[..., 2], 0.25)
        slope = np.stack([nor[..., 0] / nz, nor[..., 1] / nz], -1)  # right, image-up
        slope -= slope.mean((0, 1))
        disp = out["disp"]
        disp = disp - blur(disp, 0.1 * ppm)
        disp = disp / (np.abs(disp).std() * 3 + 1e-6)
        rough = out["rough"]
        rough = (rough - rough.mean()) / (rough.std() + 1e-6)
        if scan in TURNED:
            alb, disp, rough = (np.ascontiguousarray(np.swapaxes(a, 0, 1)) for a in (alb, disp, rough))
            turned = np.swapaxes(slope, 0, 1)
            slope = np.stack([-turned[..., 1], -turned[..., 0]], -1)
        return {"alb": alb.astype(np.float32), "slope": slope.astype(np.float32),
                "disp": np.clip(disp, -1.5, 1.5).astype(np.float32),
                "rough": np.clip(rough, -2.5, 2.5).astype(np.float32), "size": size}


def crop(field, x, y, w, h, flip_x=False, flip_y=False):
    """A wrapped w x h piece of a periodic scan field starting at (x, y)."""
    size = field.shape[0]
    ix = (np.arange(w) + x) % size
    iy = (np.arange(h) + y) % size
    if flip_x:
        ix = ix[::-1]
    if flip_y:
        iy = iy[::-1]
    return field[np.ix_(iy, ix)]


def crop_slope(field, x, y, w, h, flip_x=False, flip_y=False):
    piece = crop(field, x, y, w, h, flip_x, flip_y).copy()
    if flip_x:
        piece[..., 0] *= -1
    if flip_y:
        piece[..., 1] *= -1
    return piece


class Canvas:
    def __init__(self, name, n, metres, down):
        self.n, self.metres, self.down = n, float(metres), down
        self.ppm = n / float(metres)
        self.rng = np.random.default_rng(zlib.crc32(name.encode()))
        self.alb = np.zeros((n, n, 3), np.float32)
        self.height = np.zeros((n, n), np.float32)
        self.slope = np.zeros((n, n, 2), np.float32)  # right, image-up
        self.rough = np.zeros((n, n), np.float32)

    def px(self, metres):
        return metres * self.ppm

    def noise(self, cell_m, stretch=(1.0, 1.0), rough=1.0):
        return noise(self.rng, self.n, max(1.5, self.px(cell_m)), stretch, rough)

    def occlusion(self, strength=0.6, depth=0.006):
        """Cavity darkening from the height field, at joint and at plank scale."""
        occ = np.zeros_like(self.height)
        for radius, weight in ((0.006, 0.55), (0.025, 0.3), (0.08, 0.15)):
            occ += weight * np.clip((blur(self.height, self.px(radius)) - self.height) / depth, 0, 1)
        return 1.0 - strength * np.clip(occ * 1.4, 0, 1)

    def normal(self, detail=1.0, relief=1.0):
        h = self.height * relief
        step = 1.0 / self.ppm
        right = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * step)
        upward = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) / (2 * step)
        sx = self.slope[..., 0] * detail - right
        sy = self.slope[..., 1] * detail - upward
        # The World 1 shader reads green as world-up while its image-up is world-down.
        if self.down < 0:
            sy = -sy
        nor = np.stack([sx, sy, np.ones_like(sx)], -1)
        return nor / np.linalg.norm(nor, axis=-1, keepdims=True)


def match(alb, target_srgb, spread=None):
    """Bring the tile to a mean sRGB colour and, if asked, a CIELAB L* deviation.

    The gain and the gamma are solved on every third pixel and applied once."""
    target = to_linear(np.array(target_srgb, np.float32) / 255.0)
    sample = alb[1::3, 1::3].reshape(-1, 3)

    def gains(a):
        gain = np.ones(3, np.float32)
        for _ in range(10):
            mean = to_srgb(a * gain).mean(0)
            gain *= target / np.maximum(to_linear(mean), 1e-5)
        return gain

    def shape(a, gamma, mean):
        y = np.maximum(lum(a), 1e-5)
        return np.clip(a * ((mean * (y / mean) ** gamma) / y)[..., None], 0, 1)

    if spread is None:
        return np.clip(alb * gains(sample), 0, 1)
    sample = np.clip(sample * gains(sample), 0, 1)
    first = gains(alb[1::3, 1::3].reshape(-1, 3))
    mean = float(np.maximum(lum(sample), 1e-5).mean())
    lo, hi = 0.3, 3.0
    for _ in range(12):
        gamma = (lo + hi) / 2
        shaped = shape(sample, gamma, mean)
        shaped = np.clip(shaped * gains(shaped), 0, 1)
        if lightness(shaped).std() > spread:
            hi = gamma
        else:
            lo = gamma
    out = shape(np.clip(alb * first, 0, 1), gamma, mean)
    return np.clip(out * gains(out[1::3, 1::3].reshape(-1, 3)), 0, 1)


# --- wood -------------------------------------------------------------------

# Single boards inside the scans, as (scan, first column, last column) in scan pixels
# of the 2048 px original; every one of them repeats along its length.
# x ranges of the boards in each scan, at 2048 px. old_planks_02 has a seventh,
# whose curved gouges read as writing when they repeat; it is left out.
BOARDS = {
    "old": [("old_planks_02", a, b) for a, b in
            ((52, 328), (345, 632), (652, 924), (945, 1215), (1234, 1505), (1525, 1792))],
    "grey": [("wood_planks_grey", a, b) for a, b in
             ((18, 398), (428, 808), (838, 1218), (1248, 1628), (1660, 2036))],
    "rough": [("rough_wood", a, b) for a, b in
              ((0, 1100), (420, 1520), (900, 2048), (1300, 2348))],
    # Thirteen boards whose grain lines run unbroken for the scan's whole 1.8 m.
    "long": [("weathered_brown_planks", a + 14, b - 14) for a, b in
             zip((78, 233, 393, 549, 709, 864, 1024, 1180, 1339, 1499, 1655, 1815, 1970),
                 (233, 393, 549, 709, 864, 1024, 1180, 1339, 1499, 1655, 1815, 1970, 2126))],
}


def board_step(scans, canvas, board, width_px):
    """How many tenths the scan is enlarged for this board to come out `width_px` wide,
    held near true size so grain never turns into a different timber."""
    scan, a, b = board
    real = (b - a) / 2048.0 * scans.widths[scan]
    return float(1.1 ** np.clip(np.round(np.log(width_px / real / canvas.ppm) / np.log(1.1)), -3, 6))


def board_cut(scans, canvas, board, width_px, length_px):
    """One piece of a scanned board, at most as long as the scan so nothing repeats in it."""
    rng = canvas.rng
    scan, a, b = board
    # Enlargement is stepped, so a tile resamples each scan a handful of times and not
    # once a plank.
    data = scans.get(scan, canvas.ppm * board_step(scans, canvas, board, width_px))
    size = data["size"]
    x = int(round(a / 2048.0 * size))
    span = max(4, int(round((b - a) / 2048.0 * size)))
    take = min(span, width_px)
    x += int(rng.integers(0, span - take + 1))
    flip_x, flip_y = bool(rng.integers(2)), bool(rng.integers(2))
    y = int(rng.integers(size))
    out = {}
    for key in ("alb", "disp", "rough", "slope"):
        cut = crop_slope if key == "slope" else crop
        piece = cut(data[key], x, y, take, length_px, flip_x, flip_y)
        if take < width_px:
            reps = [1, int(np.ceil(width_px / take))] + [1] * (piece.ndim - 2)
            piece = np.tile(piece, reps)[:, :width_px]
        out[key] = piece
    return out


def board_strip(scans, canvas, pools, width, length, contrast, periodic=False, avoid=None,
                overlap_m=0.14, long=False, used=None, flatten_m=0.0):
    """A board `width` across and `length` along, spliced from random cuts when it is
    longer than a scan allows. `periodic` makes its two ends meet. `long` takes pieces
    as long as the enlarged scan is, and `used` hands each scanned board out in turn."""
    rng = canvas.rng
    overlap = max(2, int(canvas.px(overlap_m)))
    out, total = {}, np.zeros(length, np.float32)
    at, last = 0, avoid
    while at < length:
        pool = pools[int(rng.integers(len(pools)))]
        choices = BOARDS[pool]
        if used is None:
            pick = int(rng.integers(len(choices)))
            if (pool, pick) == last:
                pick = (pick + 1) % len(choices)
        else:
            if not used.get(pool):
                used[pool] = [int(i) for i in rng.permutation(len(choices))]
            pick = used[pool].pop()
        last = (pool, pick)
        scale = board_step(scans, canvas, choices[pick], width) * 0.95 if long else 0.8
        longest = max(overlap * 2, int(canvas.px(scans.widths[choices[pick][0]] * scale)) - overlap)
        rest = length - at
        if rest <= longest and not (periodic and at == 0):
            step = rest
        else:
            step = int(longest * rng.uniform(0.6, 1.0))
            if rest - step < canvas.px(0.25):
                step = rest // 2
        step = max(1, step)
        lead = overlap // 2 if (periodic or at > 0) else 0
        tail = overlap - overlap // 2 if (periodic or at + step < length) else 0
        size = step + lead + tail
        cut = board_cut(scans, canvas, choices[pick], width, size)
        if flatten_m:
            # Take out blotches broader than the grain, so none comes round again.
            y = np.maximum(lum(cut["alb"]), 1e-4)
            patch = np.maximum(blur(y, canvas.px(flatten_m)), 1e-4)
            cut["alb"] = cut["alb"] * ((y.mean() / patch) ** 0.75)[..., None]
        cut["alb"] = level(cut["alb"], contrast)
        index = np.arange(size)
        ramp = np.ones(size, np.float32)
        if lead:
            ramp = np.minimum(ramp, (index + 1) / overlap)
        if tail:
            ramp = np.minimum(ramp, (size - index) / overlap)
        iy = (index + at - lead) % length
        for key, value in cut.items():
            out.setdefault(key, np.zeros((length,) + value.shape[1:], np.float32))
            np.add.at(out[key], iy, value * ramp.reshape((-1,) + (1,) * (value.ndim - 1)))
        np.add.at(total, iy, ramp.astype(np.float32))
        at += step
    for key, value in out.items():
        out[key] = value / total.reshape((-1,) + (1,) * (value.ndim - 1))
    return out, last


def level(alb, contrast, hue=0.6):
    """Give a cut board a common weight and its own grain contrast, so the variation
    between boards is only the one the tile asks for."""
    y = np.maximum(lum(alb), 1e-4)
    alb = alb * ((y / y.mean()) ** (contrast - 1.0))[..., None]
    mean = np.maximum(alb.reshape(-1, 3).mean(0), 1e-4)
    weight = float(lum(mean))
    return (alb * (0.2 / weight) * (weight / mean) ** hue).astype(np.float32)


def ragged(canvas, length, amplitude_m):
    """A slow wander for a sawn edge: a few millimetres over a few decimetres."""
    wave = blur(canvas.rng.standard_normal((1, length)).astype(np.float32), max(1.0, canvas.px(0.05)))[0]
    fine = blur(canvas.rng.standard_normal((1, length)).astype(np.float32), max(0.8, canvas.px(0.008)))[0]
    wave = wave / (wave.std() + 1e-6) + 0.35 * fine / (fine.std() + 1e-6)
    return (wave * canvas.px(amplitude_m))[:, None]


def split(rng, total, mean, jitter):
    """Lengths that add up to `total` exactly."""
    count = max(1, int(round(total / mean)))
    parts = 1.0 + jitter * (rng.random(count) * 2 - 1)
    edges = np.round(np.concatenate([[0], np.cumsum(parts)]) / parts.sum() * total).astype(int)
    return [(int(edges[i]), int(edges[i + 1] - edges[i])) for i in range(count)]


def lay_boards(canvas, scans, pools, width_m, length_m, gap_m=0.007, gap_depth=0.012,
               chamfer_m=0.006, tone=0.11, warp_m=0.0025, butt=True, seam_blend_m=0.0,
               contrast=1.0, wander_m=0.0015, overlap_m=0.14, long=False, flatten_m=0.0):
    """Cover the canvas with boards whose grain runs down the image.

    Returns the joint mask (1 in a gap), the plank id and the list of pieces."""
    n, rng = canvas.n, canvas.rng
    joint = np.zeros((n, n), np.float32)
    ident = np.zeros((n, n), np.int32)
    pieces = []
    columns = split(rng, n, canvas.px(width_m), 0.14)
    gap, chamfer = canvas.px(gap_m), max(1.0, canvas.px(chamfer_m))
    blend = int(canvas.px(seam_blend_m))
    index = 0
    last = None
    used = {} if long else None
    for x0, width in columns:
        start = int(rng.integers(n))
        lengths = split(rng, n, canvas.px(length_m), 0.35) if butt else [(0, n)]
        for y0, length in lengths:
            wide = width + 2 * blend
            strip, last = board_strip(scans, canvas, pools, wide, length, contrast,
                                      periodic=not butt, avoid=last, overlap_m=overlap_m,
                                      long=long, used=used, flatten_m=flatten_m)
            iy = (np.arange(length) + y0 + start) % n
            ix = (np.arange(wide) + x0 - blend) % n
            at = np.ix_(iy, ix)
            x = np.arange(wide, dtype=np.float32)[None, :] - blend + 0.5
            y = np.arange(length, dtype=np.float32)[:, None] + 0.5
            gain = 1.0 + tone * (rng.random() * 2 - 1)
            warm = (rng.random() * 2 - 1) * tone * 0.35
            colour = strip["alb"] * gain * np.array([1 + warm, 1, 1 - warm], np.float32)
            across = np.minimum(x, width - x)
            along = np.minimum(y, length - y) if butt else np.full_like(y, 1e9)
            edge = np.minimum(across, along)
            lift = warp_m * (rng.random() * 2 - 1)
            cup = warp_m * 0.6 * (rng.random() - 0.3) * ((x / width - 0.5) ** 2 * 4)
            if blend:
                weight = smooth(-blend, blend, across)
                weight = np.broadcast_to(weight, (length, wide)).astype(np.float32)
                old = canvas.alb[at]
                first = (old.sum(-1) == 0)
                weight = np.where(first, 1.0, weight)
                canvas.alb[at] = lerp(old, colour, weight)
                canvas.slope[at] = lerp(canvas.slope[at], strip["slope"], weight)
                canvas.rough[at] = lerp(canvas.rough[at], strip["rough"], weight)
                canvas.height[at] = lerp(canvas.height[at], strip["disp"] * 0.0022, weight)
                ident[at] = np.where(across > 0, index, ident[at])
            else:
                # The arris: rounded, a little ragged, dropping into the gap.
                edge = edge + np.where(across <= along, ragged(canvas, length, wander_m), 0.0)
                inside = smooth(gap * 0.5 - 0.5, gap * 0.5 + 0.5, edge)
                round_off = 1.0 - (1.0 - np.clip((edge - gap * 0.5) / chamfer, 0, 1)) ** 2
                z = lift + cup + strip["disp"] * 0.0022 - chamfer_m * 0.7 * (1 - round_off)
                canvas.height[at] = np.where(inside > 0.5, z, -gap_depth)
                canvas.alb[at] = colour
                canvas.slope[at] = strip["slope"] * inside[..., None]
                canvas.rough[at] = strip["rough"]
                joint[at] = 1.0 - inside
                ident[at] = index
            pieces.append({"x": x0, "y": (y0 + start) % n, "w": width, "h": length})
            index += 1
    return joint, ident, pieces


def crack(canvas, mask, x, y, length, width, wander=0.6, jitter=0.8):
    """A check along the grain: a tapered slit that drifts a little sideways."""
    n, rng = canvas.n, canvas.rng
    steps = max(4, int(length))
    drift = np.cumsum(rng.standard_normal(steps)) * wander / np.sqrt(steps)
    drift += blur(rng.standard_normal((1, steps)).astype(np.float32), 1.5)[0] * jitter
    t = np.linspace(0, 1, steps)
    taper = np.sin(np.pi * np.clip(t * 0.94 + 0.03, 0, 1)) ** 0.7
    half = np.maximum(width * 0.5 * taper, 0.0)
    pad = int(width) + 3
    xs = x + drift
    x0, x1 = int(xs.min()) - pad, int(xs.max()) + pad
    at, gx, _ = window(n, x0, 0, x1, 0)
    iy = (np.arange(steps) + int(y)) % n
    cover = np.clip(half[:, None] - np.abs(gx - xs[:, None]) + 0.5, 0, 1).astype(np.float32)
    cover *= np.clip(half[:, None] * 2, 0, 1)
    ix = at[1]
    mask[iy[:, None], ix] = np.maximum(mask[iy[:, None], ix], cover)


def checks(canvas, per_m2, length_m, width_m, wander_m=0.0, jitter=0.8):
    mask = np.zeros((canvas.n, canvas.n), np.float32)
    rng = canvas.rng
    for _ in range(int(per_m2 * canvas.metres ** 2)):
        size = rng.random() ** 2
        crack(canvas, mask, rng.random() * canvas.n, rng.random() * canvas.n,
              canvas.px(length_m[0] + (length_m[1] - length_m[0]) * size),
              max(1.2, canvas.px(width_m[0] + (width_m[1] - width_m[0]) * size)),
              wander=max(0.6, canvas.px(wander_m)), jitter=jitter)
    return mask


def dome(canvas, cx, cy, radius_m, height_m, flat=0.25):
    """A raised round head; returns (indices, cover 0..1, profile 0..1)."""
    r = canvas.px(radius_m)
    at, x, y = window(canvas.n, cx - r - 2, cy - r - 2, cx + r + 2, cy + r + 2)
    d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2)
    cover = np.clip(r - d + 0.5, 0, 1).astype(np.float32)
    q = np.clip((d / r - flat) / (1 - flat), 0, 1)
    profile = np.sqrt(np.clip(1 - q * q * 0.8, 0, 1)).astype(np.float32)
    canvas.height[at] += cover * profile * height_m
    return at, cover, profile


def stain(canvas, field, x, y, length, width, strength):
    """A run below a point, thinning as it goes; `canvas.down` says which way that is."""
    n, rng = canvas.n, canvas.rng
    steps = max(3, int(length))
    t = np.linspace(0, 1, steps).astype(np.float32)
    drift = np.cumsum(rng.standard_normal(steps)) * 0.25
    xs = x + drift
    half = width * 0.5 * (1.0 - 0.55 * t)
    pad = int(width * 1.5) + 3
    at, gx, _ = window(n, xs.min() - pad, 0, xs.max() + pad, 0)
    iy = (int(y) + canvas.down * np.arange(steps)) % n
    across = np.abs(gx - xs[:, None]) / np.maximum(half[:, None], 0.5)
    value = np.clip(1.2 - across ** 2, 0, 1) * ((1 - t) ** 1.3)[:, None] * strength
    ix = at[1]
    field[iy[:, None], ix] = np.maximum(field[iy[:, None], ix], value.astype(np.float32))


def knots(canvas, count, joint):
    """Knots in boards whose grain runs down the image. The grain is pushed aside
    round each one; returns (heart, rim) masks."""
    n, rng = canvas.n, canvas.rng
    x = np.arange(n, dtype=np.float32)[None, :] + 0.5
    y = np.arange(n, dtype=np.float32)[:, None] + 0.5
    spots = []
    for i in range(count):
        for _ in range(40):
            cx, cy = rng.random() * n, (i + rng.uniform(0.2, 0.8)) / count * n
            if joint[int(cy), int(cx)] < 0.05:
                break
        spots.append((cx, cy, canvas.px(rng.uniform(0.016, 0.034))))
    shift = np.zeros((n, n), np.float32)
    for cx, cy, r in spots:
        dx = (x - cx + n / 2) % n - n / 2
        dy = (y - cy + n / 2) % n - n / 2
        side = np.tanh(dx / (r * 0.35))
        shift += (side * r * 1.15 * np.exp(-(dx / (r * 3.2)) ** 2) * np.exp(-(dy / (r * 4.5)) ** 2)).astype(np.float32)

    def bend(a):
        at = (x - shift) % n - 0.5
        left = np.floor(at).astype(np.int64)
        part = (at - left).astype(np.float32)
        a0 = np.take_along_axis(a, (left % n).reshape(n, n, *[1] * (a.ndim - 2)), 1)
        a1 = np.take_along_axis(a, ((left + 1) % n).reshape(n, n, *[1] * (a.ndim - 2)), 1)
        part = part.reshape(n, n, *[1] * (a.ndim - 2))
        return (a0 * (1 - part) + a1 * part).astype(np.float32)

    canvas.alb, canvas.height, canvas.rough = bend(canvas.alb), bend(canvas.height), bend(canvas.rough)
    canvas.slope = bend(canvas.slope)
    heart = np.zeros((n, n), np.float32)
    rim = np.zeros((n, n), np.float32)
    ragged = (canvas.noise(0.02) - 0.5) * 0.35
    for cx, cy, r in spots:
        dx = (x - cx + n / 2) % n - n / 2
        dy = (y - cy + n / 2) % n - n / 2
        d = (np.hypot(dx / r, dy / (r * 1.7)) + ragged).astype(np.float32)
        inside = np.clip((1.0 - d) * r * 0.7, 0, 1)
        rings = 0.75 + 0.25 * np.sin(d * 17.0)
        heart = np.maximum(heart, (inside * rings).astype(np.float32))
        rim = np.maximum(rim, np.exp(-((d - 1.0) / 0.14) ** 2).astype(np.float32))
    canvas.height += heart * 0.0012 - rim * 0.0015
    return heart, rim


def wood(canvas, scans, spec):
    """Boards, checks, nails and the dirt that settles in them."""
    across = spec.get("grain", "vertical") == "horizontal"
    n, rng = canvas.n, canvas.rng
    joint, ident, pieces = lay_boards(canvas, scans, spec["pools"], **spec["boards"])
    down = canvas.down
    heart = rim = None
    if spec.get("knots"):
        heart, rim = knots(canvas, spec["knots"], joint)

    split_mask = checks(canvas, spec.get("checks", 2.0), spec.get("check_length", (0.08, 0.5)),
                        spec.get("check_width", (0.002, 0.008)), spec.get("check_wander", 0.0),
                        spec.get("check_jitter", 0.8))
    split_mask *= 1.0 - joint
    canvas.height -= split_mask * 0.007

    nail = np.zeros((n, n), np.float32)
    if spec.get("nails"):
        inset = canvas.px(0.06)
        for piece in pieces:
            if piece["w"] < canvas.px(0.12):
                continue
            for end in (inset, piece["h"] - inset):
                for side in (0.28, 0.72):
                    if rng.random() > spec["nails"]:
                        continue
                    cx = piece["x"] + piece["w"] * side + rng.normal() * canvas.px(0.008)
                    cy = piece["y"] + end + rng.normal() * canvas.px(0.008)
                    radius = spec.get("nail_radius", 0.009)
                    at, cover, _ = dome(canvas, cx, cy, radius, 0.0025)
                    nail[at] = np.maximum(nail[at], cover)

    if across:
        # Boards were laid with the grain down the image; turn the whole lay so it runs across.
        def turn(a):
            return np.ascontiguousarray(np.swapaxes(a, 0, 1))
        canvas.alb, canvas.height, canvas.rough = turn(canvas.alb), turn(canvas.height), turn(canvas.rough)
        s = turn(canvas.slope)
        # Transposing swaps the axes: right' = down = -up, up' = -right.
        canvas.slope = np.stack([-s[..., 1], -s[..., 0]], -1)
        joint, ident, split_mask, nail = turn(joint), turn(ident), turn(split_mask), turn(nail)
        if heart is not None:
            heart, rim = turn(heart), turn(rim)

    alb = canvas.alb
    y = lum(alb)
    # Weathering: the sun greys the surface unevenly and leaves warmer wood in patches.
    grey_field = smooth(0.35, 0.7, canvas.noise(0.55, rough=1.4))
    grey = np.stack([y, y, y], -1) * np.array([1.02, 1.0, 0.97], np.float32)
    alb = lerp(alb, grey, np.clip(spec.get("greying", 0.35) + (grey_field - 0.5) * spec.get("grey_patches", 0.6), 0, 1))
    alb = lerp(alb, srgb8(*spec["cast"]) * (y / max(y.mean(), 1e-4))[..., None], spec.get("cast_amount", 0.35))
    blotch = canvas.noise(spec.get("blotch_cell", 0.35), rough=spec.get("blotch_rough", 1.6))
    alb = alb * (1.0 + (blotch - 0.5) * spec.get("blotch", 0.3))[..., None]

    if heart is not None:
        alb = lerp(alb, alb * np.array([0.6, 0.52, 0.46], np.float32), np.clip(heart, 0, 1))
        alb = lerp(alb, alb * 0.55, np.clip(rim, 0, 1))

    dirt_colour = srgb8(*spec.get("dirt", (34, 26, 20)))
    dark = np.clip(joint * 0.92 + split_mask * 0.85, 0, 1)
    seep = np.clip(blur(dark, canvas.px(0.008)) * 1.6, 0, 1) * (0.4 + 0.6 * canvas.noise(0.06))
    alb = lerp(alb, dirt_colour, np.clip(seep * spec.get("seep", 0.5) + dark * spec.get("in_gap", 0.62), 0, 1))

    iron = srgb8(62, 52, 46)
    if spec.get("nails"):
        runs = np.zeros((n, n), np.float32)
        ys, xs = np.nonzero((nail > 0.9) & (np.roll(nail, -down, 0) < 0.9))
        for i in range(0, len(ys), max(1, int(canvas.px(0.012)))):
            if rng.random() < 0.45:
                stain(canvas, runs, xs[i], ys[i], canvas.px(rng.uniform(0.04, 0.18)),
                      canvas.px(0.016), 0.7)
        runs = blur(runs, canvas.px(0.004)) * (0.5 + 0.9 * canvas.noise(0.02))
        alb = lerp(alb, srgb8(88, 46, 24), np.clip(runs, 0, 0.7))
        alb = lerp(alb, iron, nail)

    if spec.get("dust"):
        colour, amount = spec["dust"]
        ledge = np.zeros((n, n), np.float32)
        # Dust lies just above a gap, on the arris that faces the sky.
        for k in range(1, int(canvas.px(0.03)) + 1):
            ledge = np.maximum(ledge, np.roll(joint, -down * k, 0) * (1 - k / (canvas.px(0.03) + 1)))
        ledge *= (1 - joint)
        speckle = spec.get("dust_speckle", 0.4)
        dust = smooth(0.42, 0.8, canvas.noise(0.3, rough=1.2)) * (1 - speckle + speckle * canvas.noise(0.015))
        settle = np.clip(dust * amount + ledge * amount * 0.9 * canvas.noise(0.1), 0, 1)
        alb = lerp(alb, srgb8(*colour), settle * (1 - joint * 0.6))
        canvas.rough += settle * 1.5

    canvas.alb = np.clip(alb, 0, 1) * canvas.occlusion(spec.get("occlusion", 0.62))[..., None]

    base, spread = spec.get("rough", (0.82, 0.05))
    rough = base + canvas.rough * spread + dark * 0.1
    # Handled and rolled-over arrises and high spots polish a little.
    high = smooth(0.0015, 0.004, canvas.height - blur(canvas.height, canvas.px(0.03)))
    rough -= high * 0.08
    rough = lerp(rough, 0.45, nail)
    canvas.rough = np.clip(rough, 0.3, 0.98)
    canvas.slope *= spec.get("grain_relief", 1.0)


# --- plate iron -------------------------------------------------------------
# Riveted plate as on a dam gate or a ship's side: strakes a metre and more high,
# long plates with staggered butts, each lapped over the next so a seam is a step
# with shadow on one side and a rubbed edge on the other. One old skin covers all of
# it. Rust stays where water stands or runs.

def periodic_detail(canvas, scans, scan, fit, flatten_m):
    """The fine mottle of a scan as a gain around 1, taken from two places blended
    by a slow noise, so a tile wider than the scan never shows it twice the same."""
    data = scans.get(scan, canvas.ppm * fit)
    size, n, rng = data["size"], canvas.n, canvas.rng
    pieces = []
    for _ in range(2):
        ox, oy = int(rng.integers(size)), int(rng.integers(size))
        pieces.append((crop(data["alb"], ox, oy, n, n, bool(rng.integers(2)), bool(rng.integers(2))),
                       crop(data["rough"], ox, oy, n, n)))
    pick = smooth(0.4, 0.6, canvas.noise(0.5))
    colour = lerp(pieces[0][0], pieces[1][0], pick)
    y = np.maximum(lum(colour), 1e-4)
    gain = y / np.maximum(blur(y, canvas.px(flatten_m)), 1e-4)
    return np.clip(gain, 0.55, 1.5).astype(np.float32), lerp(pieces[0][1], pieces[1][1], pick)


def toward_edge(n, edge, reach):
    """1 just before `edge` along one axis, falling to 0 `reach` pixels before it."""
    behind = (edge - np.arange(n, dtype=np.float32) - 0.5) % n
    return np.clip(1.0 - behind / reach, 0, 1).astype(np.float32), behind.astype(np.float32)


def weld_patch(canvas, rect):
    """A plate welded over a hole: (inside, bead) masks, with the bead's height added."""
    n = canvas.n
    x0, y0, w, h = rect
    x = (np.arange(n, dtype=np.float32)[None, :] - x0 + 0.5) % n
    y = (np.arange(n, dtype=np.float32)[:, None] - y0 + 0.5) % n
    x = np.where(x > (n + w) / 2, x - n, x)
    y = np.where(y > (n + h) / 2, y - n, y)
    corner = canvas.px(0.03)
    qx = np.abs(x - w / 2) - (w / 2 - corner)
    qy = np.abs(y - h / 2) - (h / 2 - corner)
    d = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - corner
    rng = canvas.rng
    for sx, sy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        cut = min(w, h) * rng.uniform(0.03, 0.22)
        slant = rng.uniform(0.6, 1.0)
        ax = w / 2 - sx * (x - w / 2)
        ay = h / 2 - sy * (y - h / 2)
        d = np.maximum(d, (cut - ax - ay * slant) / np.hypot(1.0, slant))
    wander = (canvas.noise(0.03) - 0.5) * canvas.px(0.008)
    bead_w = max(2.0, canvas.px(0.009))
    bead = np.sqrt(np.clip(1 - ((d + wander) / bead_w) ** 2, 0, 1)).astype(np.float32)
    inside = np.clip(0.5 - d, 0, 1).astype(np.float32)
    lumpy = 0.6 + 0.8 * canvas.noise(0.014, rough=0.8)
    canvas.height += inside * 0.005 + bead * lumpy * 0.0045
    return inside, bead


def iron(canvas, scans, spec):
    n, rng = canvas.n, canvas.rng
    down, canvas.down = canvas.down, 1  # built as it hangs; turned over at the end
    x = np.arange(n, dtype=np.float32)[None, :] + 0.5
    y = np.arange(n, dtype=np.float32)[:, None] + 0.5

    # Plates.
    lift = spec.get("lap_lift", 0.010)
    strakes = split(rng, n, n / spec["strakes"], 0.06)
    top = int(rng.integers(n))
    ident = np.zeros((n, n), np.int32)
    ridge = np.zeros((n, n), np.float32)  # the rubbed edge of the plate on top
    under = np.zeros((n, n), np.float32)  # just past a step, where dirt and water sit
    butts, rows = [], []
    butt_x = int(rng.integers(n))
    edge_w = max(1.5, canvas.px(0.010))
    for i, (y0, height) in enumerate(strakes):
        y0 = (y0 + top) % n
        rows.append((y0, height))
        iy = (np.arange(height) + y0) % n
        ident[iy, :] = i * 3
        # Each strake hangs a little proud at its foot, over the head of the next.
        ramp = ((np.arange(height) + 0.5) / height).astype(np.float32)
        canvas.height[iy, :] += (lift * smooth(0.45, 1.0, ramp) ** 1.0)[:, None]
        foot = height - (np.arange(height) + 0.5)
        ridge[iy, :] = np.maximum(ridge[iy, :], np.clip(1 - foot / edge_w, 0, 1)[:, None])
        head_d = np.arange(height) + 0.5
        under[iy, :] = np.maximum(under[iy, :], np.clip(1 - head_d / canvas.px(0.03), 0, 1)[:, None])
        if spec["butts"][i % len(spec["butts"])]:
            bx = (butt_x + int(i * n * 0.47) + int(rng.integers(-n // 20, n // 20 + 1))) % n
            proud, behind = toward_edge(n, bx, canvas.px(0.6))
            canvas.height[iy, :] += (lift * 0.9 * smooth(0.0, 0.8, proud))[None, :]
            ridge[iy, :] = np.maximum(ridge[iy, :], np.clip(1 - behind / edge_w, 0, 1)[None, :])
            past = (np.arange(n) + 0.5 - bx) % n
            under[iy, :] = np.maximum(under[iy, :], np.clip(1 - past / canvas.px(0.03), 0, 1)[None, :] * 0.6)
            ident[iy, :] += (past < n / 2)[None, :]
            butts.append((bx, y0, height))
    # A rounded arris: the step is not a knife cut.
    canvas.height[:] = blur(canvas.height, canvas.px(0.0022))

    patches = []
    for i in range(spec.get("patches", 0)):
        y0, height = rows[i % len(rows)]
        w = int(canvas.px(rng.uniform(0.34, 0.5)))
        h = int(canvas.px(rng.uniform(0.2, 0.3)))
        px0 = int(butt_x + n * (0.2 + 0.45 * i + rng.uniform(0.0, 0.1)))
        py0 = int(y0 + height * rng.uniform(0.34, 0.44))
        patches.append((px0, py0, w, h))
    patched = np.zeros((n, n), np.float32)
    bead = np.zeros((n, n), np.float32)
    for rect in patches:
        inside, ring = weld_patch(canvas, rect)
        patched = np.maximum(patched, inside)
        bead = np.maximum(bead, ring)

    # Rivets: a row above each foot, two down each butt.
    radius = spec.get("rivet_radius", 0.017)
    pitch = canvas.px(spec.get("pitch", 0.085))
    inset = canvas.px(spec.get("inset", 0.042))
    spots = []
    for y0, height in rows:
        count = max(2, int(round(n / pitch)))
        phase = rng.random()
        spots += [(n * (k + phase) / count, y0 + height - inset) for k in range(count)]
    for bx, y0, height in butts:
        count = max(2, int(round((height - inset * 2.4) / pitch)))
        for off, shift in ((inset, 0.0), (inset + canvas.px(0.062), 0.5)):
            spots += [(bx - off, y0 + inset * 1.2 + (height - inset * 2.6) * (k + shift * 0.5) / count)
                      for k in range(count)]
    head = np.zeros((n, n), np.float32)
    foot_ring = np.zeros((n, n), np.float32)
    rivets = []
    for cx, cy in spots:
        cx = (cx + rng.normal() * canvas.px(0.002)) % n
        cy = (cy + rng.normal() * canvas.px(0.002)) % n
        if patched[int(cy), int(cx)] > 0 or bead[int(cy), int(cx)] > 0:
            continue
        if any(abs((cx - ox + n / 2) % n - n / 2) < canvas.px(radius * 2.4)
               and abs((cy - oy + n / 2) % n - n / 2) < canvas.px(radius * 2.4) for ox, oy in rivets):
            continue
        rivets.append((cx, cy))
        at, cover, _ = dome(canvas, cx, cy, radius, spec.get("rivet_height", 0.012), flat=0.15)
        head[at] = np.maximum(head[at], cover)
        ring, rcover, _ = dome(canvas, cx, cy, radius * 1.35, 0.0)
        foot_ring[ring] = np.maximum(foot_ring[ring], rcover)
    foot_ring = np.clip(blur(foot_ring, canvas.px(0.003)) - head, 0, 1)

    # One skin over everything.
    mottle, scan_rough = periodic_detail(canvas, scans, spec.get("steel", "rusty_metal_sheet"), 1.0, 0.09)
    grain = canvas.noise(0.012, rough=1.2)
    base = srgb8(*spec["mean"])
    alb = np.ones((n, n, 3), np.float32) * base
    alb = alb * (1.0 + (mottle - 1.0) * spec.get("mottle", 0.45))[..., None]
    alb = alb * (1.0 + (canvas.noise(1.1, rough=1.4) - 0.5) * spec.get("tone", 0.08))[..., None]
    plate_gain = 1.0 + 0.035 * (rng.random(3 * len(strakes) + 1) * 2 - 1)
    alb = alb * plate_gain[ident].astype(np.float32)[..., None]
    patch_tone = np.array(spec.get("patch_cast", (0.95, 0.95, 0.96)), np.float32)
    alb = lerp(alb, alb * patch_tone, patched)
    # Chalked paint and darker mill scale in broad soft islands.
    chalk = smooth(0.52, 0.8, canvas.noise(0.35, rough=1.6))
    alb = lerp(alb, alb * 1.05 + 0.006, chalk * 0.3)
    scale = smooth(0.58, 0.8, canvas.noise(0.22, rough=1.7))
    alb = lerp(alb, alb * np.array([0.88, 0.89, 0.91], np.float32), scale * spec.get("scale", 0.4))
    alb = alb * (0.96 + 0.08 * grain)[..., None]

    # Rust: blooms along a few feet, runs below some rivets and some laps.
    amount = spec.get("rust", 1.0)
    bloom = np.zeros((n, n), np.float32)
    runs = np.zeros((n, n), np.float32)
    metres2 = canvas.metres ** 2
    feet = [(y0 + height) % n for y0, height in rows]
    # Water stands along a stretch or two of a lap; the rest of the seam stays clean.
    wet = []
    for i, foot in enumerate(feet):
        first = rng.random() + i * 0.41
        for k in range(2):
            wet.append((foot, (first + k * rng.uniform(0.38, 0.62)) * n % n, n * rng.uniform(0.12, 0.24)))
    for _ in range(max(6, int(round(6.5 * canvas.metres * len(rows) / 3 * amount)))):
        foot, mid, span = wet[int(rng.integers(len(wet)))]
        cx = (mid + rng.triangular(-0.6, 0.0, 0.6) * span) % n
        half = canvas.px(0.04 + 0.2 * rng.random() ** 2)
        along = np.clip(1.4 * (1 - np.abs((x - cx + n / 2) % n - n / 2) / half), 0, 1)
        past = (y - foot) % n
        band = np.clip(1.3 * (1 - past / canvas.px(rng.uniform(0.04, 0.15))), 0, 1)
        bloom = np.maximum(bloom, (along * band).astype(np.float32))
        for _ in range(int(rng.integers(2, 7))):
            stain(canvas, runs, cx + rng.uniform(-0.8, 0.8) * half, foot + canvas.px(0.01),
                  canvas.px(0.08 + 0.5 * rng.random() ** 2), canvas.px(rng.uniform(0.012, 0.045)),
                  rng.uniform(0.45, 0.95))
    for px0, py0, w, h in patches:
        for _ in range(int(rng.integers(2, 5))):
            stain(canvas, runs, px0 + rng.uniform(0.05, 0.95) * w, py0 + h,
                  canvas.px(rng.uniform(0.07, 0.3)), canvas.px(rng.uniform(0.015, 0.05)),
                  rng.uniform(0.5, 0.9))
        along = np.clip(1.4 * (1 - np.abs((x - (px0 + w * rng.uniform(0.2, 0.8)) + n / 2) % n - n / 2)
                               / (w * 0.35)), 0, 1)
        band = np.clip(1.2 * (1 - ((y - py0 - h + canvas.px(0.015)) % n) / canvas.px(0.06)), 0, 1)
        bloom = np.maximum(bloom, (along * band).astype(np.float32))
    for _ in range(max(3, int(round(2.0 * metres2 * amount)))):
        cx, cy = rivets[int(rng.integers(len(rivets)))]
        stain(canvas, runs, cx + rng.normal() * canvas.px(0.003), cy + canvas.px(radius * 0.6),
              canvas.px(0.07 + 0.5 * rng.random() ** 2), canvas.px(rng.uniform(1.0, 1.7) * radius),
              rng.uniform(0.55, 1.0))
        at, cover, _ = dome(canvas, cx + rng.normal() * canvas.px(0.008),
                            cy + canvas.px(radius * 1.2), radius * rng.uniform(1.0, 1.8), 0.0)
        bloom[at] = np.maximum(bloom[at], cover * (1 - head[at]) * smooth(0.4, 0.7, canvas.noise(0.02))[at])
    broken = canvas.noise(0.022, rough=1.3)
    rust = np.clip(smooth(0.3, 0.85, bloom * (0.15 + 1.7 * broken)), 0, 1)
    rust = np.maximum(rust, smooth(0.93, 1.0, canvas.noise(0.012)) * smooth(0.55, 0.8, canvas.noise(0.3)) * 0.6)
    runs = blur(runs, canvas.px(0.002)) * (0.45 + 1.1 * canvas.noise(0.02, stretch=(1.0, 6.0)))
    rust_scan = scans.get("rust_coarse_01", canvas.ppm * 1.4)
    rust_y = lum(crop(rust_scan["alb"], int(rng.integers(rust_scan["size"])),
                      int(rng.integers(rust_scan["size"])), n, n))
    shade = np.clip(rust_y / max(rust_y.mean(), 1e-4), 0.55, 1.5)[..., None]
    rust_colour = lerp(srgb8(136, 92, 62) * shade, srgb8(176, 118, 72) * shade, smooth(0.4, 0.75, canvas.noise(0.05)))
    alb = lerp(alb, rust_colour, rust * 0.88)
    alb = lerp(alb, srgb8(*spec.get("run", (146, 96, 62))), np.clip(runs, 0, 0.75))
    canvas.share_rusted = float((np.maximum(rust, runs) > 0.3).mean())

    # Dirt packed round each foot and past each step; bare metal where things rub.
    alb = alb * (1.0 - foot_ring * 0.22 - under * 0.2 * (0.4 + canvas.noise(0.1)))[..., None]
    rub = smooth(0.4, 0.72, canvas.noise(0.07))
    crown = head * smooth(0.55, 0.85, canvas.noise(0.25))
    # A weld keeps the blue-brown of the heat beside it.
    alb = lerp(alb, alb * np.array([0.72, 0.68, 0.68], np.float32), np.clip(blur(bead, canvas.px(0.018)) * 1.3, 0, 1))
    worn = np.clip((ridge * (0.3 + 0.7 * rub) + bead * smooth(0.55, 0.8, canvas.noise(0.05)) * 0.3 + crown * 0.25)
                   * (1 - rust * 0.8), 0, 1)
    alb = lerp(alb, srgb8(*spec.get("bare", (188, 184, 176))), worn * spec.get("wear", 0.55))

    canvas.height += rust * (grain - 0.5) * 0.0012 + (mottle - 1.0) * 0.0004
    canvas.alb = np.clip(alb, 0, 1) * canvas.occlusion(spec.get("occlusion", 0.55))[..., None]
    rough = spec.get("rough", 0.56) + scan_rough * 0.025 - chalk * -0.06 - scale * 0.06
    rough = lerp(rough, 0.88 + (grain - 0.5) * 0.1, np.clip(np.maximum(rust, runs), 0, 1))
    canvas.rough = np.clip(lerp(rough, 0.3, worn), 0.22, 0.95).astype(np.float32)

    canvas.down = down
    if down < 0:
        canvas.alb, canvas.rough = canvas.alb[::-1].copy(), canvas.rough[::-1].copy()
        canvas.height = canvas.height[::-1].copy()
        canvas.slope = canvas.slope[::-1] * np.array([1.0, -1.0], np.float32)


# --- tiles ------------------------------------------------------------------

def _boards(width, length, **more):
    return dict(width_m=width, length_m=length, **more)


def _beam(size, metres, down, mean, spread, strip=0.22, **more):
    """A sawn beam: grain that runs the whole length, a few long drying cracks that are
    the darkest thing on it, and tone that changes over a metre or more."""
    boards = _boards(strip, metres, butt=False, long=True, overlap_m=0.5, seam_blend_m=0.045,
                     tone=0.03, contrast=1.15, flatten_m=0.018)
    return dict(kind=wood, size=size, metres=metres, down=down, mean=mean, spread=spread,
                pools=["long"], boards=boards, checks=2.6, check_length=(0.4, 2.5),
                check_width=(0.004, 0.011), check_wander=0.018, check_jitter=0.3, in_gap=0.8,
                seep=0.45, grey_patches=0.15, knots=3,
                blotch_cell=1.1, grain_relief=1.3, **more)


MINE = dict(greying=0.05, cast=(146, 98, 58), cast_amount=0.45, dirt=(36, 22, 13),
            dust=((172, 142, 108), 0.12), dust_speckle=0.0, rough=(0.85, 0.045), blotch=0.07)
ASH = dict(greying=0.55, cast=(208, 198, 178), cast_amount=0.55, dirt=(84, 70, 56),
           rough=(0.82, 0.045), blotch=0.09)


# Mean sRGB and L* deviation aim at the tiles these replace: the models multiply a
# tile by their own colours. Where the spread differs, the old one came from drawn
# outlines (more) or a nearly flat fill (less).
TILES = {
    "w1_timber": {
        "kind": wood, "size": 2048, "metres": 4.8, "down": -1, "mean": (89, 70, 58), "spread": 8.5,
        "pools": ["old", "old", "grey"], "boards": _boards(0.26, 2.4, contrast=1.15), "nails": 0.55,
        "checks": 2.6, "greying": 0.3, "cast": (112, 92, 74), "cast_amount": 0.3, "dirt": (26, 19, 14),
        "rough": (0.84, 0.045),
    },
    "w1_timber_beam": _beam(2048, 4.8, -1, (89, 70, 58), 8.0, grain="horizontal", greying=0.3,
                            cast=(112, 92, 74), cast_amount=0.3, dirt=(26, 19, 14), rough=(0.84, 0.045), blotch=0.1),
    "nb3_w2_timber_shoring": {
        "kind": wood, "size": 1024, "metres": 2.4, "down": 1, "grain": "horizontal",
        "mean": (194, 158, 117), "spread": 13.5,
        "pools": ["old", "rough", "rough"], "boards": _boards(0.235, 1.8, gap_m=0.01, gap_depth=0.02,
                                                             chamfer_m=0.009, warp_m=0.006,
                                                             wander_m=0.004, contrast=1.7, tone=0.2),
        "nails": 0.4, "nail_radius": 0.011, "checks": 7.0, "check_length": (0.06, 0.45),
        "check_width": (0.003, 0.012), "greying": 0.1, "cast": (196, 150, 102), "cast_amount": 0.45,
        "dirt": (58, 38, 24), "dust": ((206, 184, 152), 0.32), "rough": (0.85, 0.045),
        "grain_relief": 1.35, "blotch": 0.3, "seep": 0.65,
    },
    "w2_timber_beam": _beam(1024, 3.0, 1, (125, 85, 50), 9.0, grain="horizontal", **MINE),
    "w2_timber_post": _beam(1024, 3.0, 1, (125, 85, 50), 9.0, **MINE),
    "w3_ash_beam": _beam(1024, 3.0, 1, (201, 193, 176), 6.0, grain="horizontal", **ASH),
    "w3_ash_spar": _beam(1024, 3.0, 1, (199, 190, 171), 6.0, **ASH),
    "w3_ash_planks": {
        "kind": wood, "size": 1024, "metres": 3.2, "down": 1, "grain": "horizontal",
        "mean": (184, 174, 156), "spread": 9.0,
        "pools": ["old", "old", "grey"], "boards": _boards(0.22, 2.2, gap_m=0.012, gap_depth=0.008,
                                                          chamfer_m=0.006, contrast=1.2, tone=0.13),
        "nails": 0.6, "nail_radius": 0.008, "in_gap": 0.75, "checks": 2.2, "check_length": (0.05, 0.35),
        "greying": 0.5, "cast": (198, 186, 164), "cast_amount": 0.45, "dirt": (48, 40, 32),
        "seep": 0.35, "blotch": 0.2, "rough": (0.74, 0.06),
    },
    "nb3_w1_sluice_iron": {
        "kind": iron, "size": 2048, "metres": 4.6, "down": -1, "mean": (185, 162, 139), "spread": 7.0,
        "strakes": 3, "butts": (1, 1, 1), "rust": 4.6,
    },
    "nb3_w2_quarry_iron": {
        "kind": iron, "size": 1024, "metres": 2.2, "down": 1, "mean": (182, 169, 154), "spread": 7.0,
        "strakes": 2, "butts": (1, 0), "rust": 3.6,
    },
    "rusted-salvaged-plate": {
        "kind": iron, "size": 1024, "metres": 1.5, "down": 1, "mean": (196, 176, 148), "spread": 8.0,
        "strakes": 1, "butts": (1,), "patches": 1, "rust": 3.2, "tone": 0.13,
    },
    "rusted-salvaged-plate-worn": {
        "kind": iron, "size": 1024, "metres": 1.5, "down": 1, "mean": (181, 171, 152), "spread": 7.5,
        "strakes": 1, "butts": (0,), "rust": 2.8, "wear": 0.75,
    },
    "riveted-gyro-metal": {
        "kind": iron, "size": 1024, "metres": 1.2, "down": 1, "mean": (165, 174, 178), "spread": 6.0,
        "strakes": 1, "butts": (1,), "rust": 0.9, "rivet_radius": 0.013, "rivet_height": 0.009,
        "pitch": 0.072, "inset": 0.03, "lap_lift": 0.006, "rough": 0.42, "wear": 0.7,
        "mottle": 0.3, "scale": 0.4, "bare": (196, 200, 202),
    },
}

# The four whose colour map is a WebP beside the folder of the other maps.
WEBP = {"rusted-salvaged-plate", "rusted-salvaged-plate-worn", "riveted-gyro-metal",
        "workshop-enamel-painted"}


def outputs(out, name):
    if name in WEBP:
        stem = "nb3_" + name.replace("-", "_")
        return out / f"{name}.webp", out / "pbr" / f"{stem}_normal.png", out / "pbr" / f"{stem}_roughness.png"
    return tuple(out / "pbr" / f"{name}_{ch}.png" for ch in ("albedo", "normal", "roughness"))


def quantise(a):
    """Seven bits is past what block compression keeps, and the PNGs shrink by a fifth."""
    return (np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8) & 0xFE) | 1


def build_tile(name, cache, out, widths, scan_path, shrink=1):
    spec = TILES[name]
    canvas = Canvas(name, spec["size"] // shrink, spec["metres"], spec["down"])
    scans = Scans(cache, widths, scan_path)
    spec["kind"](canvas, scans, spec)
    albedo = match(canvas.alb, spec["mean"], spec.get("spread"))
    normal = canvas.normal(spec.get("detail", 1.0))
    albedo_path, normal_path, rough_path = outputs(Path(out), name)
    for path in (albedo_path, normal_path):
        path.parent.mkdir(parents=True, exist_ok=True)

    srgb = to_srgb(albedo)
    if albedo_path.suffix == ".webp":
        Image.fromarray(np.clip(srgb * 255 + 0.5, 0, 255).astype(np.uint8)).save(albedo_path, quality=92, method=6)
    else:
        Image.fromarray(quantise(srgb)).save(albedo_path, optimize=True)
    Image.fromarray(quantise(normal * 0.5 + 0.5)).save(normal_path, optimize=True)
    rough = Image.fromarray(quantise(canvas.rough))
    if canvas.n >= 2048:
        rough = rough.resize((canvas.n // 2, canvas.n // 2), Image.BOX)
    rough.save(rough_path, optimize=True)

    mean = srgb.reshape(-1, 3).mean(0) * 255
    L = lightness(albedo)
    rusted = getattr(canvas, "share_rusted", None)
    if rusted is not None:
        print(f"{name:28s} rust on {rusted:.0%} of the face")
    print(f"{name:28s} {canvas.n}px {spec['metres']}m mean=({mean[0]:.0f},{mean[1]:.0f},{mean[2]:.0f}) "
          f"L={L.mean():.1f} sd={L.std():.1f} rough={canvas.rough.mean():.2f}")
