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
}


def board_cut(scans, canvas, board, width_px, length_px):
    """One piece of a scanned board, at most as long as the scan so nothing repeats in it."""
    rng = canvas.rng
    scan, a, b = board
    # Pixels per metre at which the scanned board comes out width_px wide, held near
    # true size so grain never turns into a different timber.
    real = (b - a) / 2048.0 * scans.widths[scan]
    fit = width_px / real
    # Stepped, so a tile resamples each scan a handful of times and not once a plank.
    step = np.clip(np.round(np.log(fit / canvas.ppm) / np.log(1.1)), -3, 4)
    data = scans.get(scan, canvas.ppm * float(1.1 ** step))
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


def board_strip(scans, canvas, pools, width, length, contrast, periodic=False, avoid=None):
    """A board `width` across and `length` along, spliced from random cuts when it is
    longer than a scan allows. `periodic` makes its two ends meet."""
    rng = canvas.rng
    overlap = max(2, int(canvas.px(0.14)))
    out, total = {}, np.zeros(length, np.float32)
    at, last = 0, avoid
    while at < length:
        pool = pools[int(rng.integers(len(pools)))]
        choices = BOARDS[pool]
        pick = int(rng.integers(len(choices)))
        if (pool, pick) == last:
            pick = (pick + 1) % len(choices)
        last = (pool, pick)
        longest = max(overlap * 2, int(canvas.px(scans.widths[choices[pick][0]] * 0.8)) - overlap)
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
               contrast=1.0, wander_m=0.0015):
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
    for x0, width in columns:
        start = int(rng.integers(n))
        lengths = split(rng, n, canvas.px(length_m), 0.35) if butt else [(0, n)]
        for y0, length in lengths:
            wide = width + 2 * blend
            strip, last = board_strip(scans, canvas, pools, wide, length, contrast,
                                      periodic=not butt, avoid=last)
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


def crack(canvas, mask, x, y, length, width, wander=0.6):
    """A check along the grain: a tapered slit that drifts a little sideways."""
    n, rng = canvas.n, canvas.rng
    steps = max(4, int(length))
    drift = np.cumsum(rng.standard_normal(steps)) * wander / np.sqrt(steps)
    drift += blur(rng.standard_normal((1, steps)).astype(np.float32), 1.5)[0] * 0.8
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


def checks(canvas, per_m2, length_m, width_m):
    mask = np.zeros((canvas.n, canvas.n), np.float32)
    rng = canvas.rng
    for _ in range(int(per_m2 * canvas.metres ** 2)):
        size = rng.random() ** 2
        crack(canvas, mask, rng.random() * canvas.n, rng.random() * canvas.n,
              canvas.px(length_m[0] + (length_m[1] - length_m[0]) * size),
              max(1.2, canvas.px(width_m[0] + (width_m[1] - width_m[0]) * size)))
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


def wood(canvas, scans, spec):
    """Boards, checks, nails and the dirt that settles in them."""
    across = spec.get("grain", "vertical") == "horizontal"
    n, rng = canvas.n, canvas.rng
    joint, ident, pieces = lay_boards(canvas, scans, spec["pools"], **spec["boards"])
    down = canvas.down

    split_mask = checks(canvas, spec.get("checks", 2.0), spec.get("check_length", (0.08, 0.5)),
                        spec.get("check_width", (0.002, 0.008)))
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

    alb = canvas.alb
    y = lum(alb)
    # Weathering: the sun greys the surface unevenly and leaves warmer wood in patches.
    grey_field = smooth(0.35, 0.7, canvas.noise(0.55, rough=1.4))
    grey = np.stack([y, y, y], -1) * np.array([1.02, 1.0, 0.97], np.float32)
    alb = lerp(alb, grey, np.clip(spec.get("greying", 0.35) + (grey_field - 0.5) * 0.6, 0, 1))
    alb = lerp(alb, srgb8(*spec["cast"]) * (y / max(y.mean(), 1e-4))[..., None], spec.get("cast_amount", 0.35))
    blotch = canvas.noise(0.35, rough=1.6)
    alb = alb * (1.0 + (blotch - 0.5) * spec.get("blotch", 0.3))[..., None]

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
        dust = smooth(0.42, 0.8, canvas.noise(0.3, rough=1.2)) * (0.6 + 0.4 * canvas.noise(0.015))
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

def plate_rows(canvas, spec):
    """Rows of plates with staggered joints, as (x, y, w, h) on the torus."""
    n, rng = canvas.n, canvas.rng
    rects = []
    offset = int(rng.integers(n))
    for y0, height in split(rng, n, canvas.px(spec["plate"][1]), spec.get("row_jitter", 0.2)):
        offset += int(n * rng.uniform(0.17, 0.33))
        for x0, width in split(rng, n, canvas.px(spec["plate"][0]), spec.get("plate_jitter", 0.3)):
            rects.append(((x0 + offset) % n, y0, width, height))
    return rects


def patches(canvas, spec, rects):
    """Smaller salvaged pieces lapped over the base plates."""
    n, rng = canvas.n, canvas.rng
    cells = spec.get("patch_cells", 3)
    cell = n / cells
    out = []
    for i in range(cells):
        for j in range(cells):
            if rng.random() > spec.get("patches", 0.0):
                continue
            w = int(cell * rng.uniform(0.4, 0.72))
            h = int(cell * rng.uniform(0.35, 0.66))
            x = int(i * cell + rng.uniform(0, cell - w))
            y = int(j * cell + rng.uniform(0, cell - h))
            out.append((x, y, w, h))
    return out


def iron(canvas, scans, spec):
    """Riveted plate: laps, seams and rivet heads are height; rust starts where water stands."""
    n, rng, down = canvas.n, canvas.rng, canvas.down
    steel_scan = scans.get(spec.get("steel", "rusty_metal_sheet"), canvas.ppm * spec.get("steel_fit", 1.0))
    rust_scan = scans.get("rust_coarse_01", canvas.ppm * 1.4)
    scale_scan = scans.get("rusty_metal_04", canvas.ppm * 1.25)

    steel = np.zeros((n, n, 3), np.float32)
    rust_tex = np.zeros((n, n, 3), np.float32)
    flake = np.zeros((n, n), np.float32)
    fine = np.zeros((n, n), np.float32)
    ident = np.zeros((n, n), np.int32)
    edge_d = np.zeros((n, n), np.float32)
    rects = plate_rows(canvas, spec)
    base_count = len(rects)
    rects += patches(canvas, spec, rects)
    lap = canvas.px(spec.get("lap", 0.025))
    drawn = []
    for index, (x0, y0, w, h) in enumerate(rects):
        patch = index >= base_count
        grow = 0 if patch else int(lap)
        gw, gh = w + grow, h + grow
        iy = (np.arange(gh) + y0) % n
        ix = (np.arange(gw) + x0) % n
        at = np.ix_(iy, ix)
        fx, fy = bool(rng.integers(2)), bool(rng.integers(2))
        for scan, target in ((steel_scan, "steel"), (rust_scan, "rust"), (scale_scan, "scale")):
            ox, oy = int(rng.integers(scan["size"])), int(rng.integers(scan["size"]))
            piece = crop(scan["alb"], ox, oy, gw, gh, fx, fy)
            if target == "steel":
                gain = 1.0 + spec.get("tone", 0.12) * (rng.random() * 2 - 1)
                y = lum(piece)
                neutral = np.stack([y, y, y], -1) * np.array(spec.get("steel_cast", (1.0, 1.0, 1.0)), np.float32)
                steel[at] = lerp(piece, neutral, spec.get("desaturate", 0.55)) * gain
                canvas.slope[at] = crop_slope(scan["slope"], ox, oy, gw, gh, fx, fy) * 0.35
                fine[at] = crop(scan["rough"], ox, oy, gw, gh, fx, fy)
            elif target == "rust":
                rust_tex[at] = piece
            else:
                flake[at] = lum(piece)
        x = np.arange(gw, dtype=np.float32)[None, :] + 0.5
        y = np.arange(gh, dtype=np.float32)[:, None] + 0.5
        d = np.minimum(np.minimum(x, gw - x), np.minimum(y, gh - y))
        level = (spec.get("patch_lift", 0.009) if patch else rng.uniform(0.0, spec.get("step", 0.006)))
        # A shallow belly or dish so a sheet never reads as a flat fill.
        belly = (rng.random() - 0.5) * 0.004 * np.sin(np.pi * x / gw) * np.sin(np.pi * y / gh)
        bevel = np.clip(d / max(1.0, canvas.px(0.008)), 0, 1)
        canvas.height[at] = level + belly - (1 - bevel) ** 2 * 0.005
        ident[at] = index
        edge_d[at] = d
        drawn.append((x0, y0, gw, gh, patch))

    boundary = ((ident != np.roll(ident, 1, 0)) | (ident != np.roll(ident, 1, 1))).astype(np.float32)
    seam_w = max(1.0, canvas.px(spec.get("seam", 0.006)))
    crevice = np.clip(blur(boundary, seam_w * 0.5) * seam_w * 1.6, 0, 1)
    canvas.height -= crevice * spec.get("seam_depth", 0.005)

    # Rivets: a row just inside every edge that is still on top.
    head = np.zeros((n, n), np.float32)
    crown = np.zeros((n, n), np.float32)
    collar = np.zeros((n, n), np.float32)
    rivets = []
    inset = canvas.px(spec.get("inset", 0.05))
    radius = spec.get("rivet_radius", 0.018)
    for index, (x0, y0, gw, gh, patch) in enumerate(drawn):
        pitch = canvas.px(spec.get("pitch", 0.13) * (1.5 if patch else 1.0))
        lines = []
        for edge in (spec.get("patch_edges", "tlbr") if patch else spec.get("edges", "tlbr")):
            horizontal = edge in "tb"
            run = gw if horizontal else gh
            count = max(2, int(round((run - 2 * inset) / pitch)) + 1)
            for k in range(count):
                along = inset + (run - 2 * inset) * k / (count - 1)
                offset = inset if edge in "tl" else (gh if edge == "b" else gw) - inset
                if horizontal:
                    lines.append((x0 + along, y0 + offset))
                else:
                    lines.append((x0 + offset, y0 + along))
        for cx, cy in lines:
            cx += rng.normal() * canvas.px(0.003)
            cy += rng.normal() * canvas.px(0.003)
            if ident[int(cy) % n, int(cx) % n] != index:
                continue
            if any(abs((cx - ox + n / 2) % n - n / 2) < canvas.px(radius * 2.2)
                   and abs((cy - oy + n / 2) % n - n / 2) < canvas.px(radius * 2.2) for ox, oy in rivets):
                continue
            rivets.append((cx, cy))
            at, cover, profile = dome(canvas, cx, cy, radius, spec.get("rivet_height", 0.012))
            head[at] = np.maximum(head[at], cover)
            crown[at] = np.maximum(crown[at], cover * smooth(0.72, 0.98, profile))
            ring, rcover, _ = dome(canvas, cx, cy, radius * 1.45, 0.0)
            collar[ring] = np.maximum(collar[ring], rcover)
    collar = np.clip(blur(collar, canvas.px(0.004)) - head, 0, 1)

    # Where rust takes hold: seams and rivet collars first, then blooms out in the open.
    near = np.clip(blur(boundary, canvas.px(0.018)) * canvas.px(0.018) * 2.0, 0, 1)
    patchy = canvas.noise(0.18, rough=1.3)
    grain = canvas.noise(0.02, rough=1.2)
    amount = spec.get("rust", 0.35)
    bloom = smooth(1.05 - amount, 1.3 - amount, canvas.noise(0.16, rough=1.4) * 0.6 + grain * 0.4)
    flaky = smooth(0.0, 0.6, 1.0 - flake / max(np.percentile(flake, 75), 1e-4))
    creep = min(1.0, 0.35 + amount * 2.0)
    rust = np.clip(near * smooth(0.36, 0.74, patchy * 0.55 + grain * 0.45) * 1.15 * creep
                   + collar * smooth(0.4, 0.75, canvas.noise(0.07)) * 0.9 * creep
                   + bloom * (0.5 + 0.5 * flaky) * 0.8
                   + flaky * smooth(0.45, 0.8, canvas.noise(0.3, rough=1.5)) * amount
                   + crevice * 0.8, 0, 1)

    runs = np.zeros((n, n), np.float32)
    for cx, cy in rivets:
        if rng.random() < spec.get("weeps", 0.3) * 1.5:
            stain(canvas, runs, cx + rng.normal() * canvas.px(0.005), cy + down * canvas.px(radius * 0.7),
                  canvas.px(0.06 + 0.45 * rng.random() ** 2), canvas.px(rng.uniform(0.016, 0.034)),
                  rng.uniform(0.7, 1.25))
    lower = np.nonzero((boundary > 0) & (np.roll(boundary, -down, 0) == 0))
    if lower[0].size:
        for i in rng.choice(lower[0].size, size=min(lower[0].size, int(spec.get("curtain", 22) * canvas.metres ** 2)),
                            replace=False):
            stain(canvas, runs, lower[1][i], lower[0][i], canvas.px(0.03 + 0.4 * rng.random() ** 2.5),
                  canvas.px(rng.uniform(0.008, 0.03)), rng.uniform(0.2, 0.7))
    runs = blur(runs, canvas.px(0.003)) * (0.45 + 1.1 * canvas.noise(0.02, stretch=(1.0, 6.0)))

    rust_y = lum(rust_tex)
    shade = np.clip(rust_y / max(rust_y.mean(), 1e-4), 0.4, 1.8)[..., None]
    brown = srgb8(*spec.get("rust_dark", (104, 68, 50))) * shade
    ochre = srgb8(*spec.get("rust_bright", (146, 96, 60))) * shade
    rust_colour = lerp(brown, ochre, smooth(0.45, 0.8, canvas.noise(0.05)) * 0.8)
    rust_colour = rust_colour * (0.82 + 0.36 * grain)[..., None]

    alb = steel
    # Old grime, broad and soft, so no two sheets are the same grey.
    alb = alb * (1.0 + (canvas.noise(0.45, rough=1.5) - 0.5) * spec.get("grime", 0.4))[..., None]
    # Mill scale: darker blue-brown islands where the old skin has not yet lifted.
    skin = smooth(0.55, 0.78, canvas.noise(0.2, rough=1.7))
    alb = lerp(alb, alb * np.array([0.7, 0.68, 0.68], np.float32), skin * spec.get("scale", 0.7))
    alb = alb * (0.93 + 0.14 * grain)[..., None]
    alb = lerp(alb, rust_colour, smooth(0.08, 0.9, rust) * 0.95)
    alb = lerp(alb, srgb8(*spec.get("run", (116, 68, 42))), np.clip(runs, 0, 0.85))

    # Bare metal shows on arrises, rivet crowns and where things have scraped past.
    arris = smooth(canvas.px(0.022), canvas.px(0.004), edge_d) * (1 - crevice)
    scrape = smooth(0.8, 0.95, canvas.noise(0.02, stretch=(7.0, 1.0), rough=0.6)) \
        * smooth(0.55, 0.8, canvas.noise(0.3))
    worn = np.clip((arris * smooth(0.45, 0.75, canvas.noise(0.06)) * 0.8
                    + crown * smooth(0.45, 0.8, canvas.noise(0.2)) * 0.25 + scrape * 0.2)
                   * (1 - smooth(0.3, 0.9, rust) * 0.7), 0, 1)
    bare = srgb8(*spec.get("bare", (168, 164, 156)))
    alb = lerp(alb, bare, worn * spec.get("wear", 0.45))

    # A head is the same old skin as its plate, rustier, with dirt packed round its foot.
    alb = lerp(alb, rust_colour, head * (0.2 + 0.5 * canvas.noise(0.09)))
    alb = alb * (1.0 - collar * 0.3)[..., None]

    canvas.height += smooth(0.3, 0.9, rust) * (flake - flake.mean()) * 0.0015 + rust * (grain - 0.5) * 0.0012
    canvas.alb = np.clip(alb, 0, 1) * canvas.occlusion(spec.get("occlusion", 0.6))[..., None]
    paint_rough = spec.get("rough", 0.55)
    rough = paint_rough + fine * 0.035
    rough = lerp(rough, 0.88 + (grain - 0.5) * 0.12, smooth(0.1, 0.8, np.maximum(rust, runs * 0.8)))
    rough = lerp(rough, 0.26 + (grain - 0.5) * 0.14, worn)
    canvas.rough = np.clip(rough + crevice * 0.2, 0.18, 0.96)


# --- tiles ------------------------------------------------------------------

def _boards(width, length, **more):
    return dict(width_m=width, length_m=length, **more)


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
    "w1_timber_beam": {
        "kind": wood, "size": 2048, "metres": 4.8, "down": -1, "grain": "horizontal",
        "mean": (89, 70, 58), "spread": 7.5,
        "pools": ["old", "rough", "grey"],
        "boards": _boards(0.3, 4.8, butt=False, seam_blend_m=0.05, tone=0.08, contrast=1.15),
        "checks": 3.0, "check_length": (0.1, 0.9), "greying": 0.3, "cast": (112, 92, 74),
        "cast_amount": 0.3, "dirt": (26, 19, 14), "rough": (0.84, 0.045),
    },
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
    "w2_timber_beam": {
        "kind": wood, "size": 1024, "metres": 3.0, "down": 1, "grain": "horizontal",
        "mean": (125, 85, 50), "spread": 8.0,
        "pools": ["rough", "rough", "old"],
        "boards": _boards(0.3, 3.0, butt=False, seam_blend_m=0.05, tone=0.08, contrast=1.3),
        "checks": 4.0, "check_length": (0.08, 0.7), "check_width": (0.003, 0.012),
        "greying": 0.05, "cast": (146, 98, 58), "cast_amount": 0.45, "dirt": (40, 25, 15),
        "dust": ((172, 142, 108), 0.3), "rough": (0.85, 0.045), "grain_relief": 1.2, "blotch": 0.18,
    },
    "w2_timber_post": {
        "kind": wood, "size": 1024, "metres": 3.0, "down": 1,
        "mean": (125, 85, 50), "spread": 8.0,
        "pools": ["rough", "rough", "old"],
        "boards": _boards(0.3, 3.0, butt=False, seam_blend_m=0.05, tone=0.08, contrast=1.3),
        "checks": 4.0, "check_length": (0.08, 0.7), "check_width": (0.003, 0.012),
        "greying": 0.05, "cast": (146, 98, 58), "cast_amount": 0.45, "dirt": (40, 25, 15),
        "dust": ((172, 142, 108), 0.3), "rough": (0.85, 0.045), "grain_relief": 1.2, "blotch": 0.18,
    },
    "w3_ash_beam": {
        "kind": wood, "size": 1024, "metres": 3.0, "down": 1, "grain": "horizontal",
        "mean": (201, 193, 176), "spread": 5.0,
        "pools": ["old", "old", "rough"],
        "boards": _boards(0.3, 3.0, butt=False, seam_blend_m=0.05, tone=0.05, contrast=0.85),
        "checks": 3.0, "check_length": (0.08, 0.6), "greying": 0.5, "cast": (208, 198, 178),
        "cast_amount": 0.55, "dirt": (96, 82, 66), "seep": 0.3, "blotch": 0.12, "rough": (0.82, 0.045),
    },
    "w3_ash_spar": {
        "kind": wood, "size": 1024, "metres": 3.0, "down": 1,
        "mean": (199, 190, 171), "spread": 5.0,
        "pools": ["old", "old", "rough"],
        "boards": _boards(0.24, 3.0, butt=False, seam_blend_m=0.05, tone=0.05, contrast=0.85),
        "checks": 3.0, "check_length": (0.08, 0.6), "greying": 0.5, "cast": (208, 198, 178),
        "cast_amount": 0.55, "dirt": (96, 82, 66), "seep": 0.3, "blotch": 0.12, "rough": (0.82, 0.045),
    },
    "w3_ash_planks": {
        "kind": wood, "size": 2048, "metres": 3.2, "down": 1, "grain": "horizontal",
        "mean": (184, 174, 156), "spread": 9.0,
        "pools": ["old", "old", "grey"], "boards": _boards(0.22, 2.2, gap_m=0.012, gap_depth=0.008,
                                                          chamfer_m=0.006, contrast=1.2, tone=0.13),
        "nails": 0.6, "nail_radius": 0.008, "in_gap": 0.75, "checks": 2.2, "check_length": (0.05, 0.35),
        "greying": 0.5, "cast": (198, 186, 164), "cast_amount": 0.45, "dirt": (48, 40, 32),
        "seep": 0.35, "blotch": 0.2, "rough": (0.74, 0.06),
    },
    "nb3_w1_sluice_iron": {
        "kind": iron, "size": 2048, "metres": 4.6, "down": -1, "mean": (185, 162, 139), "spread": 11.0,
        "plate": (1.15, 0.77), "rust": 0.34, "weeps": 0.3,
    },
    "nb3_w2_quarry_iron": {
        "kind": iron, "size": 2048, "metres": 2.2, "down": 1, "mean": (182, 169, 154), "spread": 11.0,
        "plate": (0.73, 0.55), "rust": 0.36, "weeps": 0.28, "pitch": 0.12, "inset": 0.045,
    },
    "rusted-salvaged-plate": {
        "kind": iron, "size": 1024, "metres": 1.5, "down": 1, "mean": (196, 176, 148), "spread": 12.0,
        "plate": (0.75, 0.5), "rust": 0.42, "weeps": 0.3, "patches": 0.75, "patch_cells": 3,
        "pitch": 0.11, "inset": 0.032, "rivet_radius": 0.016, "tone": 0.2, "lap": 0.018,
    },
    "rusted-salvaged-plate-worn": {
        "kind": iron, "size": 1024, "metres": 1.5, "down": 1, "mean": (181, 171, 152), "spread": 12.0,
        "plate": (0.75, 0.75), "rust": 0.33, "weeps": 0.25, "patches": 0.45, "patch_cells": 2,
        "pitch": 0.12, "inset": 0.035, "rivet_radius": 0.017, "wear": 0.75,
    },
    "riveted-gyro-metal": {
        "kind": iron, "size": 1024, "metres": 1.2, "down": 1, "mean": (165, 174, 178), "spread": 10.0,
        "plate": (0.6, 0.4), "rust": 0.14, "weeps": 0.12, "pitch": 0.09, "inset": 0.028,
        "rivet_radius": 0.013, "rivet_height": 0.008, "seam": 0.004, "seam_depth": 0.004,
        "steel_cast": (0.95, 1.0, 1.04), "desaturate": 0.95, "wear": 0.7, "rough": 0.42,
        "curtain": 10, "edges": "tlbr",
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
    print(f"{name:28s} {canvas.n}px {spec['metres']}m mean=({mean[0]:.0f},{mean[1]:.0f},{mean[2]:.0f}) "
          f"L={L.mean():.1f} sd={L.std():.1f} rough={canvas.rough.mean():.2f}")
