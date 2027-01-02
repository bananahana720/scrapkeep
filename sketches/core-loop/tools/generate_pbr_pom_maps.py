#!/usr/bin/env python3
"""Deterministic 1024x1024 toroidal-seamless PBR + POM texture pack generator.

Generates 5 industrial and geological PBR+POM archetypes in assets/textures/pbr/:
  - pom_salvage_riveted_plate_{albedo,normal,ormh}.png
  - pom_board_poured_concrete_{albedo,normal,ormh}.png
  - pom_canyon_sandstone_strata_{albedo,normal,ormh}.png
  - pom_kiln_industrial_brick_{albedo,normal,ormh}.png
  - pom_quarry_cobble_paving_{albedo,normal,ormh}.png

Channel packing:
  *_albedo.png : RGB sRGB weathered mid-tone diffuse (no baked hard shadows)
  *_normal.png : RGB OpenGL tangent-space normal (+X right, +Y up / -V, +Z out)
  *_ormh.png   : RGBA linear (R=Horizon Cavity AO, G=Roughness, B=Metallic, A=Height 1..255)

Height is packed into 1..255 (never 0) so Godot's fix_alpha_border pass never
corrupts RGB channels in deep crevices while keeping 99.6% full depth precision.

Usage:
  python3 sketches/core-loop/tools/generate_pbr_pom_maps.py
  python3 sketches/core-loop/tools/generate_pbr_pom_maps.py --only kiln_industrial_brick
  python3 sketches/core-loop/tools/generate_pbr_pom_maps.py --contact-sheet /tmp/pom_sheet.png
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path
import sys
import time
import zlib

import numpy as np
from PIL import Image


DEFAULT_SIZE = 1024
SEAM_MEAN_LIMIT = 2.0
SEAM_PEAK_LIMIT = 12.0
HEIGHT_STD_MIN = 0.16


@dataclass(frozen=True)
class ArchetypeSpec:
    name: str
    tile_metres: float
    pom_depth: float
    normal_gain: float
    is_metallic: bool
    description: str


ARCHETYPES: tuple[ArchetypeSpec, ...] = (
    ArchetypeSpec(
        name="salvage_riveted_plate",
        tile_metres=2.0,
        pom_depth=0.042,
        normal_gain=0.78,
        is_metallic=True,
        description="Overlapping riveted steel plates, countersunk hex bolts, tread lugs, chipped paint.",
    ),
    ArchetypeSpec(
        name="board_poured_concrete",
        tile_metres=2.4,
        pom_depth=0.044,
        normal_gain=0.78,
        is_metallic=False,
        description="Board-formed hydro concrete with lift seams, conical tie-bolt cones, spalled aggregate.",
    ),
    ArchetypeSpec(
        name="canyon_sandstone_strata",
        tile_metres=2.6,
        pom_depth=0.056,
        normal_gain=0.76,
        is_metallic=False,
        description="Cleft sedimentary sandstone shelves, stepped fractures, wind-pitted tafoni, canyon dust.",
    ),
    ArchetypeSpec(
        name="kiln_industrial_brick",
        tile_metres=2.2,
        pom_depth=0.048,
        normal_gain=0.78,
        is_metallic=False,
        description="Running-bond weathered kiln brickwork, deep raked lime mortar, chipped arrises, soot.",
    ),
    ArchetypeSpec(
        name="quarry_cobble_paving",
        tile_metres=2.2,
        pom_depth=0.054,
        normal_gain=0.76,
        is_metallic=False,
        description="Hand-knapped coursed quarry stone cobbles, deep sandy interstices, polished traffic crowns.",
    ),
)


# ---------------------------------------------------------------------------
# Color & periodic field helpers (100% toroidal-seamless on [0, N) x [0, N))
# ---------------------------------------------------------------------------


def make_rng(tag: str) -> np.random.Generator:
    seed = zlib.crc32(f"scrapkeep_pom_v2:{tag}".encode("utf-8")) & 0xFFFFFFFF
    return np.random.default_rng(seed)


def to_linear(srgb: np.ndarray) -> np.ndarray:
    c = np.clip(np.asarray(srgb, dtype=np.float32), 0.0, 1.0)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(np.float32)


def to_srgb(linear: np.ndarray) -> np.ndarray:
    c = np.clip(np.asarray(linear, dtype=np.float32), 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1.0 / 2.4) - 0.055).astype(np.float32)


def rgb8(r: float, g: float, b: float) -> np.ndarray:
    return to_linear(np.array([r, g, b], dtype=np.float32) / 255.0)


def smoothstep(edge0: float, edge1: float, x: np.ndarray | float) -> np.ndarray:
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return (t * t * (3.0 - 2.0 * t)).astype(np.float32)


def lerp(a: np.ndarray, b: np.ndarray, t: np.ndarray | float) -> np.ndarray:
    t_arr = np.asarray(t, dtype=np.float32)
    if (np.ndim(a) == 3 or np.ndim(b) == 3) and t_arr.ndim == 2:
        t_arr = t_arr[..., None]
    elif np.ndim(a) == 1 and np.ndim(b) == 1 and t_arr.ndim == 2:
        t_arr = t_arr[..., None]
    return (a + (b - a) * t_arr).astype(np.float32)


def mix_rgb(base: np.ndarray, colour_srgb8: tuple[float, float, float], weight: np.ndarray | float) -> np.ndarray:
    return lerp(base, rgb8(*colour_srgb8), np.clip(weight, 0.0, 1.0))


def uv_grid(n: int) -> tuple[np.ndarray, np.ndarray]:
    coords = (np.arange(n, dtype=np.float32) + 0.5) / float(n)
    return coords[None, :], coords[:, None]


def border_calm(n: int, width_px: float = 18.0) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """C2 smooth weights that are 0 at the 1px wrap boundary and 1 everywhere inside.

    Used strictly on high-frequency wobble/chipping/pitting masks so macro geometry
    crosses tile edges perpendicularly with bounded 1-pixel gradient (no edge cliffs).
    """
    idx = np.arange(n, dtype=np.float32)
    dist_1d = np.minimum(idx + 0.5, float(n) - 0.5 - idx)
    wx = smoothstep(4.0, width_px, dist_1d)[None, :]
    wy = smoothstep(4.0, width_px, dist_1d)[:, None]
    return wx, wy, (wx * wy).astype(np.float32)


def periodic_blur(field: np.ndarray, sigma_x: float, sigma_y: float | None = None) -> np.ndarray:
    sy = sigma_x if sigma_y is None else sigma_y
    if sigma_x <= 0.25 and sy <= 0.25:
        return field.astype(np.float32, copy=False)
    h, w = field.shape
    fy = np.fft.fftfreq(h).astype(np.float32)[:, None]
    fx = np.fft.rfftfreq(w).astype(np.float32)[None, :]
    gauss = np.exp(-2.0 * (np.pi ** 2) * ((fx * sigma_x) ** 2 + (fy * sy) ** 2))
    return np.fft.irfft2(np.fft.rfft2(field) * gauss, s=(h, w)).astype(np.float32)


def periodic_noise(
    rng: np.random.Generator,
    n: int,
    cell_px: float,
    stretch: tuple[float, float] = (1.0, 1.0),
    rough: float = 1.15,
    min_wavelength_px: float = 3.6,
) -> np.ndarray:
    """Periodic band-limited fractal noise in [0, 1] with smooth wrap derivatives."""
    white = rng.standard_normal((n, n)).astype(np.float32)
    fy = np.fft.fftfreq(n).astype(np.float32)[:, None] * float(stretch[1])
    fx = np.fft.rfftfreq(n).astype(np.float32)[None, :] * float(stretch[0])
    freq = np.sqrt(fx * fx + fy * fy)
    f0 = 1.0 / max(float(cell_px), 1.5)
    amp = np.power(1.0 + (freq / f0) ** 2, -(1.0 + 0.55 * float(rough)))
    if min_wavelength_px > 0.0:
        f_hi = np.sqrt(
            (np.fft.rfftfreq(n).astype(np.float32)[None, :]) ** 2
            + (np.fft.fftfreq(n).astype(np.float32)[:, None]) ** 2
        )
        sigma_hi = 0.42 * float(min_wavelength_px)
        amp = amp * np.exp(-2.0 * (np.pi * sigma_hi * f_hi) ** 2)
    amp[0, 0] = 0.0
    out = np.fft.irfft2(np.fft.rfft2(white) * amp, s=(n, n)).astype(np.float32)
    std = float(out.std()) + 1e-8
    out = (out - float(out.mean())) / std
    return np.clip(0.5 + out * 0.22, 0.0, 1.0).astype(np.float32)


def periodic_drip_field(
    n: int,
    sources_uv: list[tuple[float, float, float, float, float]],
    streak_noise: np.ndarray,
) -> np.ndarray:
    """Periodic downward mineral/rust/soot drip streaks from (u0, v0, len_px, wid_px, strength)."""
    acc = np.zeros((n, n), dtype=np.float32)
    for u0, v0, length_px, width_px, strength in sources_uv:
        cx = u0 * n
        cy = v0 * n
        half_w = max(4.0, width_px * 2.5)
        x0 = int(np.floor(cx - half_w))
        x1 = int(np.ceil(cx + half_w))
        y0 = int(np.floor(cy))
        y1 = int(np.ceil(cy + length_px))
        ix = np.arange(x0, x1 + 1, dtype=np.int32)
        iy = np.arange(y0, y1 + 1, dtype=np.int32)
        dx = (ix[None, :].astype(np.float32) - cx) / max(width_px, 1.0)
        dy = (iy[:, None].astype(np.float32) - cy) / max(length_px, 1.0)
        taper = np.clip(1.0 - dy, 0.0, 1.0) ** 1.35 * smoothstep(0.0, 0.06, dy)
        spread = 0.65 + 0.55 * dy
        profile = np.exp(-0.5 * (dx / spread) ** 2) * taper * strength
        np.add.at(acc, (iy[:, None] % n, ix[None, :] % n), profile)
    acc = periodic_blur(acc, 2.2, 3.2) * (0.45 + 0.80 * streak_noise)
    return np.clip(acc, 0.0, 1.0).astype(np.float32)


def normalize_height(h: np.ndarray, low_pct: float = 0.0, high_pct: float = 100.0) -> np.ndarray:
    """Stretch height cleanly to [0, 1] without hard clipping kinks."""
    lo = float(h.min()) if low_pct <= 0.0 else float(np.percentile(h, low_pct))
    hi = float(h.max()) if high_pct >= 100.0 else float(np.percentile(h, high_pct))
    span = max(hi - lo, 1e-6)
    return np.clip((h - lo) / span, 0.0, 1.0).astype(np.float32)


def compute_horizon_cavity_ao(height: np.ndarray, pom_depth: float, strength: float = 0.88) -> np.ndarray:
    """Multi-radius 8-direction horizon-based AO + Gaussian cavity AO from heightfield."""
    n = height.shape[0]
    h_scale = float(pom_depth) * float(n)
    dirs = (
        (1, 0), (-1, 0), (0, 1), (0, -1),
        (1, 1), (-1, 1), (1, -1), (-1, -1),
    )
    radii = (2, 5, 11, 22, 42)
    occ_sum = np.zeros_like(height, dtype=np.float32)
    for dx, dy in dirs:
        step_len = float(np.hypot(dx, dy))
        max_slope = np.zeros_like(height, dtype=np.float32)
        for r in radii:
            shifted = np.roll(np.roll(height, -dy * r, axis=0), -dx * r, axis=1)
            dh = (shifted - height) * h_scale
            dist = float(r) * step_len
            slope = np.maximum(dh / dist, 0.0)
            atten = 1.0 / (1.0 + 0.015 * dist)
            max_slope = np.maximum(max_slope, slope * atten)
        occ_sum += max_slope / np.sqrt(1.0 + max_slope * max_slope)

    horizon_occ = occ_sum / float(len(dirs))
    cavity = (
        0.48 * np.clip((periodic_blur(height, 3.5) - height) * 3.0, 0.0, 1.0)
        + 0.34 * np.clip((periodic_blur(height, 10.5) - height) * 2.4, 0.0, 1.0)
        + 0.18 * np.clip((periodic_blur(height, 26.0) - height) * 1.8, 0.0, 1.0)
    )
    combined = np.clip(0.76 * horizon_occ * 1.26 + 0.34 * cavity, 0.0, 1.0)
    ao = periodic_blur(1.0 - strength * combined, 0.65)
    return np.clip(ao, 0.14, 1.0).astype(np.float32)


def height_to_normal_gl(
    height_macro: np.ndarray,
    height_micro: np.ndarray,
    pom_depth: float,
    normal_gain: float = 0.78,
    micro_gain: float = 0.85,
) -> np.ndarray:
    """OpenGL tangent-space normal (+X right, +Y up / -V, +Z out) via periodic Scharr gradient."""
    n = height_macro.shape[0]
    h_smooth = periodic_blur(height_macro, 0.75)

    def scharr_grad(f: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        tl = np.roll(np.roll(f, 1, axis=0), 1, axis=1)
        tc = np.roll(f, 1, axis=0)
        tr = np.roll(np.roll(f, 1, axis=0), -1, axis=1)
        ml = np.roll(f, 1, axis=1)
        mr = np.roll(f, -1, axis=1)
        bl = np.roll(np.roll(f, -1, axis=0), 1, axis=1)
        bc = np.roll(f, -1, axis=0)
        br = np.roll(np.roll(f, -1, axis=0), -1, axis=1)
        # +gx = dh/dx (right), +gy = dh/dy (image-down = +V)
        gx = (3.0 * (tr - tl) + 10.0 * (mr - ml) + 3.0 * (br - bl)) / 32.0
        gy = (3.0 * (bl - tl) + 10.0 * (bc - tc) + 3.0 * (br - tr)) / 32.0
        return gx, gy

    gx_m, gy_m = scharr_grad(h_smooth)
    gx_f, gy_f = scharr_grad(periodic_blur(height_micro, 0.85))

    macro_scale = float(pom_depth) * float(n) * float(normal_gain)
    micro_scale = float(pom_depth) * float(n) * float(micro_gain)

    # OpenGL tangent space: nx = -dh/du, ny = +dh/dv (+G points toward -V / image-up)
    sx = -(gx_m * macro_scale + gx_f * micro_scale)
    sy = +(gy_m * macro_scale + gy_f * micro_scale)

    mag = np.sqrt(sx * sx + sy * sy)
    max_slope = 3.0
    compress = np.where(mag > max_slope, max_slope / (mag + 1e-8), 1.0)
    sx = sx * compress
    sy = sy * compress
    sz = np.ones_like(sx, dtype=np.float32)

    inv_len = 1.0 / np.sqrt(sx * sx + sy * sy + sz * sz)
    normal = np.stack([sx * inv_len, sy * inv_len, sz * inv_len], axis=-1)
    return np.clip(normal * 0.5 + 0.5, 0.0, 1.0).astype(np.float32)


# ---------------------------------------------------------------------------
# L78 Color safety check (matches scripts/signal-red.mjs & colour-keeps.mjs)
# ---------------------------------------------------------------------------


def check_l78_srgb(srgb01: np.ndarray) -> tuple[float, float]:
    """Return (% signal-red pixels, % OKLab-amber pixels) matching repo lint thresholds."""
    r = srgb01[..., 0]
    g = srgb01[..., 1]
    b = srgb01[..., 2]
    high = np.maximum(np.maximum(r, g), b)
    low = np.minimum(np.minimum(r, g), b)
    spread = high - low
    valid = (high == r) & (spread > 1e-6)
    hue_hsv = np.where(valid, 60.0 * (g - b) / np.maximum(spread, 1e-6), 999.0)
    red_mask = (
        valid
        & (hue_hsv >= -10.0)
        & (hue_hsv <= 14.0)
        & (spread / np.maximum(high, 1e-6) >= 0.65)
        & (high >= 0.6)
        & (high <= 1.0)
    )

    lin = to_linear(srgb01)
    x, y, z = lin[..., 0], lin[..., 1], lin[..., 2]
    l_ = np.cbrt(0.4122214708 * x + 0.5363325363 * y + 0.0514459929 * z)
    m_ = np.cbrt(0.2119034982 * x + 0.6806995451 * y + 0.1073969566 * z)
    s_ = np.cbrt(0.0883024619 * x + 0.2817188376 * y + 0.6299787005 * z)
    light = 0.2104542553 * l_ + 0.793617785 * m_ - 0.0040720468 * s_
    a_ok = 1.9779984951 * l_ - 2.428592205 * m_ + 0.4505937099 * s_
    b_ok = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.808675766 * s_
    hue_ok = np.degrees(np.arctan2(b_ok, a_ok))
    chroma = np.hypot(a_ok, b_ok)
    amber_mask = (
        (hue_ok >= 58.0)
        & (hue_ok <= 80.0)
        & (chroma >= 0.125)
        & (light >= 0.72)
        & (light <= 0.86)
    )
    return float(red_mask.mean() * 100.0), float(amber_mask.mean() * 100.0)


# ---------------------------------------------------------------------------
# Archetype 1: salvage_riveted_plate
# ---------------------------------------------------------------------------


def build_salvage_riveted_plate(spec: ArchetypeSpec, n: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    rng = make_rng(spec.name)
    u, v = uv_grid(n)
    wx, wy, wxy = border_calm(n, 22.0)

    # 2x2 staggered heavy riveted hull plates (phase-shifted so x=0, y=0 never touch a seam)
    rows, cols = 2, 2
    pv = (v * rows + 0.5) % float(rows)
    row_idx = np.floor(pv).astype(np.int32)
    pu = (u * cols + 0.25 + (row_idx % 2) * 0.5) % float(cols)
    col_idx = np.floor(pu).astype(np.int32)
    plate_id = row_idx * cols + col_idx

    lx = np.mod(pu, 1.0)
    ly = np.mod(pv, 1.0)
    dx_px = np.minimum(lx, 1.0 - lx) * (n / float(cols))
    dy_px = np.minimum(ly, 1.0 - ly) * (n / float(rows))
    edge_px = np.minimum(dx_px, dy_px)

    # Deep recessed chamfered weld/lap channels between plates
    seam_bottom = 0.05
    plate_mask = smoothstep(5.5, 17.5, edge_px)
    bevel_lip = smoothstep(9.0, 17.5, edge_px) * (1.0 - smoothstep(17.5, 29.0, edge_px))

    # Subtle weld-bead ripple along inner edge of seam channel
    weld_rip = np.sin(2.0 * np.pi * (u + v) * 56.0) * 0.5 + 0.5
    weld_bead = smoothstep(1.5, 6.5, edge_px) * (1.0 - smoothstep(6.5, 11.5, edge_px)) * (0.03 + 0.025 * weld_rip)

    # Stepped salvage plate elevations + broad oil-can sheet warping + hammered dents
    plate_elev = np.array([0.64, 0.71, 0.69, 0.63], dtype=np.float32)[plate_id]
    oil_can = (periodic_noise(rng, n, 240.0, rough=1.35) - 0.5) * 0.05
    dents = smoothstep(0.66, 0.88, periodic_noise(rng, n, 110.0, rough=1.25)) * 0.042 * wxy

    # Raised perimeter riveted flange straps framing each plate
    strap_outer = smoothstep(14.0, 22.0, edge_px)
    strap_inner = 1.0 - smoothstep(54.0, 65.0, edge_px)
    strap_mask = strap_outer * strap_inner
    strap_h = strap_mask * 0.092

    # Subtle recessed industrial checker-plate anti-slip double-bar tread lugs in center bay
    bay_mask = smoothstep(68.0, 82.0, edge_px)
    tread_u = u * 18.0
    tread_v = v * 18.0
    tu_i = np.floor(tread_u).astype(np.int32)
    tv_i = np.floor(tread_v).astype(np.int32)
    tu_f = np.mod(tread_u, 1.0) - 0.5
    tv_f = np.mod(tread_v, 1.0) - 0.5
    orient = (tu_i + tv_i) % 2
    p_along = np.where(orient == 0, (tu_f + tv_f) * 0.7071, (tu_f - tv_f) * 0.7071)
    p_across = np.where(orient == 0, (tu_f - tv_f) * 0.7071, (tu_f + tv_f) * 0.7071)
    # Pair of crisp slender diamond-plate bars per cell
    d_bar1 = np.hypot(np.maximum(np.abs(p_along) - 0.20, 0.0), np.abs(p_across - 0.11) * 3.0)
    d_bar2 = np.hypot(np.maximum(np.abs(p_along) - 0.20, 0.0), np.abs(p_across + 0.11) * 3.0)
    loz_d = np.minimum(d_bar1, d_bar2)
    tread_bar = (1.0 - smoothstep(0.08, 0.20, loz_d)) * bay_mask
    tread_crown = (1.0 - smoothstep(0.03, 0.11, loz_d)) * bay_mask
    wear_zone = smoothstep(0.42, 0.78, periodic_noise(rng, n, 260.0, rough=1.35))
    tread_h = tread_bar * (0.095 - 0.028 * wear_zone)

    # Raised domed rivets along flange straps (periodic coordinates)
    rivet_h = np.zeros((n, n), dtype=np.float32)
    rivet_mask = np.zeros((n, n), dtype=np.float32)
    rivet_collar = np.zeros((n, n), dtype=np.float32)
    drip_sources: list[tuple[float, float, float, float, float]] = []

    strap_off = 38.0 / float(n)
    x_positions_h = np.linspace(0.075, 0.925, 12, dtype=np.float32)
    for seam_v in (0.25, 0.75):
        for sign_v in (-1.0, 1.0):
            ry = (seam_v + sign_v * strap_off) % 1.0
            for rx in x_positions_h:
                row_here = int(np.floor(((ry * rows) + 0.5) % rows))
                v_seams = (0.375, 0.875) if row_here == 0 else (0.125, 0.625)
                if min(min(abs(rx - vs), 1.0 - abs(rx - vs)) for vs in v_seams) < 0.058:
                    continue
                drip_sources.append((float(rx), float(ry), rng.uniform(50.0, 125.0), rng.uniform(4.5, 9.0), 0.52))

    vert_specs = [
        (0.375, (0.055, 0.12, 0.18, 0.82, 0.88, 0.945)),
        (0.875, (0.055, 0.12, 0.18, 0.82, 0.88, 0.945)),
        (0.125, (0.33, 0.40, 0.465, 0.535, 0.60, 0.67)),
        (0.625, (0.33, 0.40, 0.465, 0.535, 0.60, 0.67)),
    ]
    for seam_u, ys in vert_specs:
        for sign_u in (-1.0, 1.0):
            rx = (seam_u + sign_u * strap_off) % 1.0
            for ry in ys:
                drip_sources.append((float(rx), float(ry), rng.uniform(40.0, 95.0), rng.uniform(4.0, 7.5), 0.42))

    rivet_r = 9.5
    for rx, ry, _, _, _ in drip_sources:
        cx = rx * n
        cy = ry * n
        rad = int(np.ceil(rivet_r + 7.0))
        ix = np.arange(int(np.floor(cx)) - rad, int(np.ceil(cx)) + rad + 1, dtype=np.int32)
        iy = np.arange(int(np.floor(cy)) - rad, int(np.ceil(cy)) + rad + 1, dtype=np.int32)
        dx = ix[None, :].astype(np.float32) - cx
        dy = iy[:, None].astype(np.float32) - cy
        dist = np.hypot(dx, dy)
        dome = np.sqrt(np.clip(1.0 - (dist / rivet_r) ** 2, 0.0, 1.0))
        groove = np.exp(-((dist - (rivet_r + 1.9)) / 2.0) ** 2) * 0.045
        cap = smoothstep(rivet_r + 0.8, rivet_r - 2.0, dist)
        my = iy[:, None] % n
        mx = ix[None, :] % n
        rivet_h[my, mx] = np.maximum(rivet_h[my, mx], dome * 0.22 - groove)
        rivet_mask[my, mx] = np.maximum(rivet_mask[my, mx], cap)
        rivet_collar[my, mx] = np.maximum(
            rivet_collar[my, mx],
            np.exp(-((dist - (rivet_r + 3.2)) / 4.2) ** 2),
        )

    # Recessed countersunk inspection bolt wells (deep POM cavities with raised hex heads)
    bolt_wells = [
        (0.24, 0.12), (0.74, 0.12),
        (0.24, 0.88), (0.74, 0.88),
        (0.37, 0.37), (0.87, 0.37),
        (0.37, 0.63), (0.87, 0.63),
    ]
    well_delta = np.zeros((n, n), dtype=np.float32)
    bolt_metal = np.zeros((n, n), dtype=np.float32)
    well_cavity = np.zeros((n, n), dtype=np.float32)
    for bx, by in bolt_wells:
        cx = bx * n
        cy = by * n
        rad = 34
        ix = np.arange(int(np.floor(cx)) - rad, int(np.ceil(cx)) + rad + 1, dtype=np.int32)
        iy = np.arange(int(np.floor(cy)) - rad, int(np.ceil(cy)) + rad + 1, dtype=np.int32)
        dx = ix[None, :].astype(np.float32) - cx
        dy = iy[:, None].astype(np.float32) - cy
        dist = np.hypot(dx, dy)
        bore = 1.0 - smoothstep(13.5, 24.0, dist)
        ang = np.arctan2(dy, dx) + 0.28
        hex_r = np.maximum(
            np.abs(np.cos(ang)) * dist,
            np.maximum(
                np.abs(np.cos(ang - np.pi / 3.0)) * dist,
                np.abs(np.cos(ang + np.pi / 3.0)) * dist,
            ),
        )
        hex_head = 1.0 - smoothstep(7.2, 9.8, hex_r)
        socket = 1.0 - smoothstep(2.5, 4.2, dist)
        delta = -bore * 0.58 + hex_head * 0.38 - socket * 0.14
        my = iy[:, None] % n
        mx = ix[None, :] % n
        well_delta[my, mx] = np.minimum(well_delta[my, mx], delta)
        bolt_metal[my, mx] = np.maximum(bolt_metal[my, mx], hex_head)
        well_cavity[my, mx] = np.maximum(well_cavity[my, mx], bore * (1.0 - hex_head))
        drip_sources.append((bx, by + 0.018, rng.uniform(70.0, 145.0), rng.uniform(6.5, 12.0), 0.72))

    # Brushed mill grain + sparse corrosion pits + mechanical scrape scratches
    mill_grain = periodic_noise(rng, n, 20.0, stretch=(3.2, 0.85), rough=1.1, min_wavelength_px=4.0) - 0.5
    pitting = smoothstep(0.74, 0.90, periodic_noise(rng, n, 28.0, rough=1.15, min_wavelength_px=4.5)) * wxy
    scratches = np.zeros((n, n), dtype=np.float32)
    for _ in range(70):
        sx0 = rng.uniform(40.0, n - 40.0)
        sy0 = rng.uniform(40.0, n - 40.0)
        ang = rng.uniform(-np.pi, np.pi)
        slen = int(rng.uniform(28.0, 130.0))
        t_k = np.arange(slen, dtype=np.float32)
        px_i = (sx0 + t_k * np.cos(ang)).astype(np.int32) % n
        py_i = (sy0 + t_k * np.sin(ang)).astype(np.int32) % n
        w_prof = np.sin(np.pi * t_k / max(float(slen), 1.0)) * rng.uniform(0.45, 0.95)
        np.maximum.at(scratches, (py_i, px_i), w_prof)
    scratches = periodic_blur(scratches, 1.35) * wxy

    # Assemble macro continuous height
    base_deck = lerp(seam_bottom, plate_elev + oil_can - dents, plate_mask)
    h_raw = (
        base_deck
        + weld_bead
        + strap_h * plate_mask
        + tread_h * (1.0 - smoothstep(0.05, 0.25, -well_delta))
        + rivet_h
        + well_delta
        - scratches * 0.015 * plate_mask
        - pitting * 0.014 * plate_mask
    )
    height = normalize_height(h_raw, 0.05, 99.95)
    h_micro = (mill_grain * 0.008 - scratches * 0.010 - pitting * 0.009).astype(np.float32)

    # Organic chipped industrial paint revealing bright scraped steel on proud edges/rivets/treads
    chip_noise = (
        0.52 * periodic_noise(rng, n, 85.0, rough=1.25, min_wavelength_px=5.5)
        + 0.30 * periodic_noise(rng, n, 30.0, rough=1.15, min_wavelength_px=5.5)
        + 0.18 * periodic_noise(rng, n, 200.0, rough=1.35)
    )
    proud_wear = np.clip(
        rivet_mask * 0.88
        + tread_bar * (0.62 + 0.32 * wear_zone)
        + tread_crown * 0.35
        + bevel_lip * 0.78
        + strap_mask * 0.34
        + bolt_metal * 0.96
        + scratches * 0.92,
        0.0,
        1.0,
    )
    # Soften paint chip edge slightly so metallic transition stays clean across mip levels & seams
    bare_raw = smoothstep(0.47, 0.64, chip_noise * 0.68 + proud_wear * 0.74) * plate_mask
    bare_steel = np.clip(np.maximum(periodic_blur(bare_raw, 1.2) * (0.20 + 0.80 * wxy), np.maximum(bolt_metal * 0.95, rivet_mask * 0.86)), 0.0, 1.0)

    primer_halo = np.clip(periodic_blur(bare_steel, 3.6) * 2.1, 0.0, 1.0) * (1.0 - bare_steel) * plate_mask

    # Muted dark iron-oxide rust in seams, rivet collars, bolt wells, and patchy blisters
    rust_noise = (
        0.62 * periodic_noise(rng, n, 72.0, rough=1.25, min_wavelength_px=5.0)
        + 0.38 * periodic_noise(rng, n, 24.0, rough=1.1, min_wavelength_px=4.5)
    )
    rust_mask = np.clip(
        (1.0 - plate_mask) * 0.85
        + rivet_collar * (0.48 + 0.52 * rust_noise)
        + well_cavity * 0.80
        + smoothstep(0.64, 0.80, rust_noise) * (1.0 - bare_steel * 0.75) * 0.58 * (0.35 + 0.65 * wxy),
        0.0,
        1.0,
    )

    streak_n = periodic_noise(rng, n, 28.0, stretch=(1.0, 4.8), rough=1.15)
    drips = periodic_drip_field(n, drip_sources, streak_n)

    # Albedo (linear RGB) — weathered industrial slate-blue-teal paint + bare steel + dark umber rust
    plate_tints = np.stack([
        rgb8(88, 108, 112),
        rgb8(98, 115, 118),
        rgb8(82, 102, 108),
        rgb8(93, 111, 112),
    ], axis=0)
    alb = plate_tints[plate_id]
    broad_mottle = periodic_noise(rng, n, 220.0, rough=1.35) - 0.5
    fine_mottle = periodic_noise(rng, n, 36.0, rough=1.15) - 0.5
    alb = alb * (1.0 + broad_mottle * 0.22 + fine_mottle * 0.12 + mill_grain * 0.08)[..., None]

    # Sun-chalked paint patches & faint oil sheen blotches
    chalk = smoothstep(0.50, 0.82, periodic_noise(rng, n, 165.0, rough=1.35))
    alb = mix_rgb(alb, (128, 140, 140), chalk * 0.34)
    alb = mix_rgb(alb, (134, 122, 110), primer_halo * 0.58)

    # Bare cold-rolled steel on worn crowns, bolts, lips, scratches
    steel_col = lerp(
        rgb8(158, 164, 170),
        rgb8(192, 196, 200),
        np.clip(0.45 + mill_grain * 1.1 + proud_wear * 0.35, 0.0, 1.0),
    )
    alb = lerp(alb, steel_col, bare_steel * 0.94)

    # Muted iron-oxide rust (dark low-chroma umber: 0% signal-red, 0% OKLab amber)
    rust_col = lerp(rgb8(90, 66, 52), rgb8(120, 84, 62), rust_noise)
    alb = lerp(alb, rust_col, rust_mask * 0.84)
    alb = mix_rgb(alb, (66, 60, 54), drips * 0.56)
    alb = mix_rgb(alb, (72, 68, 62), (1.0 - plate_mask) * 0.54)

    # ORMH
    ao = compute_horizon_cavity_ao(height, spec.pom_depth, strength=0.86)

    paint_rough = 0.58 + chalk * 0.16 + fine_mottle * 0.08
    steel_rough = 0.24 + (1.0 - proud_wear) * 0.11 + np.abs(mill_grain) * 0.08
    rough = lerp(paint_rough, steel_rough, bare_steel)
    rough = lerp(rough, 0.86 + fine_mottle * 0.06, np.clip(rust_mask + drips * 0.45, 0.0, 1.0))
    rough = lerp(rough, 0.92, (1.0 - plate_mask) * 0.80)
    rough = np.clip(rough, 0.21, 0.96).astype(np.float32)

    metallic = np.full((n, n), 0.10, dtype=np.float32) - chalk * 0.04
    metallic = lerp(metallic, 0.90 + proud_wear * 0.05, bare_steel)
    metallic = lerp(metallic, 0.02, np.clip(rust_mask * 1.15 + drips * 0.50 + (1.0 - plate_mask), 0.0, 1.0))
    metallic = np.clip(metallic, 0.0, 0.96).astype(np.float32)

    normal = height_to_normal_gl(height, h_micro, spec.pom_depth, spec.normal_gain, micro_gain=0.85)
    ormh = np.stack([ao, rough, metallic, height], axis=-1)
    return to_srgb(alb), normal, ormh


# ---------------------------------------------------------------------------
# Archetype 2: board_poured_concrete
# ---------------------------------------------------------------------------


def build_board_poured_concrete(spec: ArchetypeSpec, n: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    rng = make_rng(spec.name)
    u, v = uv_grid(n)
    wx, _, wxy = border_calm(n, 22.0)

    # 8 horizontal formwork board courses (128px per board), shifted +0.5 board so y=0 is mid-board
    boards = 8
    bv = (v * boards + 0.5) % float(boards)
    board_idx = np.floor(bv).astype(np.int32)
    ly = np.mod(bv, 1.0)
    dy_px = np.minimum(ly, 1.0 - ly) * (n / float(boards))

    # 2 major chamfered pour-lift expansion grooves at bv = 2.0 and bv = 6.0
    dist_lift_a = np.minimum(np.abs(bv - 2.0), float(boards) - np.abs(bv - 2.0)) * (n / float(boards))
    dist_lift_b = np.minimum(np.abs(bv - 6.0), float(boards) - np.abs(bv - 6.0)) * (n / float(boards))
    lift_px = np.minimum(dist_lift_a, dist_lift_b)

    seam_wobble = (periodic_noise(rng, n, 58.0, rough=1.25) - 0.5) * 3.4 * wx
    lift_groove = 1.0 - smoothstep(4.5, 17.5, lift_px + seam_wobble)
    board_groove = (1.0 - smoothstep(1.5, 8.0, dy_px + seam_wobble * 0.55)) * (1.0 - lift_groove)

    # Staggered vertical shuttering board butt-joints (kept >= 150px from x=0)
    vert_joints = np.array([0.22, 0.68, 0.41, 0.83, 0.29, 0.74, 0.52, 0.16], dtype=np.float32)
    vj_u = vert_joints[board_idx]
    dv_u = np.abs(u - vj_u)
    dv_u = np.minimum(dv_u, 1.0 - dv_u) * float(n)
    vert_groove = 1.0 - smoothstep(1.8, 7.5, dv_u + seam_wobble * 0.5)

    # Per-board pour-depth step + pronounced horizontal timber shuttering wood-grain imprint
    _, wy, wxy = border_calm(n, 24.0)
    board_step = rng.uniform(-0.046, 0.046, size=boards).astype(np.float32)[board_idx]
    wood_grain = (periodic_noise(rng, n, 30.0, stretch=(2.6, 0.38), rough=1.15, min_wavelength_px=6.5) - 0.5) * (0.35 + 0.65 * wy)
    wood_fine = (periodic_noise(rng, n, 14.0, stretch=(2.8, 0.45), rough=1.1, min_wavelength_px=6.5) - 0.5) * wxy
    board_phase = (rng.uniform(0.0, 1.0, size=boards).astype(np.float32)[board_idx] * 2.0 - 1.0) * 0.6
    plank_wave = np.sin((ly * 3.4 + board_phase + wood_grain * 1.45) * np.pi) * 0.020 * (0.30 + 0.70 * wy)

    # Subtle elliptical timber knot imprints transferred from shuttering boards
    knot_imprint = np.zeros((n, n), dtype=np.float32)
    for kx, ky, krx, kry in (
        (0.32, 0.31, 24.0, 10.0),
        (0.76, 0.44, 28.0, 11.0),
        (0.19, 0.81, 22.0, 9.0),
        (0.61, 0.94, 26.0, 10.0),
    ):
        dx_k = ((u - kx + 0.5) % 1.0 - 0.5) * float(n) / krx
        dy_k = ((v - ky + 0.5) % 1.0 - 0.5) * float(n) / kry
        r_k = np.hypot(dx_k, dy_k)
        knot_imprint += np.exp(-1.5 * r_k * r_k) * np.cos(r_k * 4.5) * 0.018

    # Deep conical recessed form-tie bolt pockets (8 deep cones across 2 lift bands)
    tie_holes = [
        (0.14, 0.125), (0.39, 0.125), (0.64, 0.125), (0.89, 0.125),
        (0.14, 0.625), (0.39, 0.625), (0.64, 0.625), (0.89, 0.625),
    ]
    tie_depth = np.zeros((n, n), dtype=np.float32)
    tie_plug = np.zeros((n, n), dtype=np.float32)
    tie_ring = np.zeros((n, n), dtype=np.float32)
    drip_sources: list[tuple[float, float, float, float, float]] = []
    for tx, ty in tie_holes:
        cx = tx * n
        cy = ty * n
        rad = 36
        ix = np.arange(int(np.floor(cx)) - rad, int(np.ceil(cx)) + rad + 1, dtype=np.int32)
        iy = np.arange(int(np.floor(cy)) - rad, int(np.ceil(cy)) + rad + 1, dtype=np.int32)
        dx = ix[None, :].astype(np.float32) - cx
        dy = iy[:, None].astype(np.float32) - cy
        dist = np.hypot(dx, dy)
        cone = 1.0 - smoothstep(10.5, 25.5, dist)
        deep_bore = 1.0 - smoothstep(5.5, 12.0, dist)
        plug = 1.0 - smoothstep(3.8, 6.0, dist)
        lip = np.exp(-((dist - 24.0) / 4.0) ** 2)
        my = iy[:, None] % n
        mx = ix[None, :] % n
        tie_depth[my, mx] = np.maximum(tie_depth[my, mx], cone * 0.56 + deep_bore * 0.25 - plug * 0.08)
        tie_plug[my, mx] = np.maximum(tie_plug[my, mx], plug)
        tie_ring[my, mx] = np.maximum(tie_ring[my, mx], lip)
        drip_sources.append((tx, ty + 0.015, rng.uniform(115.0, 235.0), rng.uniform(9.5, 19.0), 0.78))

    for lift_v in (2.0, 6.0):
        vy_norm = ((lift_v - 0.5) / float(boards)) % 1.0
        for _ in range(10):
            drip_sources.append((
                float(rng.uniform(0.06, 0.94)),
                float(vy_norm),
                rng.uniform(65.0, 185.0),
                rng.uniform(8.5, 20.0),
                0.46,
            ))

    # Spalled concrete edge erosion exposing rough pebble aggregate along lift joints & tie lips
    spall_noise = (
        0.55 * periodic_noise(rng, n, 46.0, rough=1.25, min_wavelength_px=5.5)
        + 0.45 * periodic_noise(rng, n, 20.0, rough=1.15, min_wavelength_px=5.5)
    )
    near_seam = np.maximum(1.0 - smoothstep(11.0, 42.0, lift_px), tie_ring * 0.88)
    spall_mask = smoothstep(0.60, 0.77, spall_noise * 0.85 + near_seam * 0.46) * wxy
    aggregate = periodic_noise(rng, n, 12.0, rough=1.0, min_wavelength_px=5.2)

    # Sparse realistic air-pocket bugholes clustered in patches
    bughole_cluster = smoothstep(0.56, 0.82, periodic_noise(rng, n, 150.0, rough=1.3))
    bughole_n = periodic_noise(rng, n, 14.0, rough=1.05, min_wavelength_px=5.5)
    bugholes = smoothstep(0.79, 0.90, bughole_n) * bughole_cluster * (1.0 - lift_groove) * wxy

    # Subtle meandering shrinkage cracks
    crack_field = periodic_noise(rng, n, 150.0, stretch=(1.35, 0.75), rough=1.3)
    crack_mask = smoothstep(0.60, 0.82, periodic_noise(rng, n, 240.0, rough=1.35))
    cracks = np.exp(-((crack_field - 0.5) / 0.014) ** 2) * crack_mask * (1.0 - lift_groove) * wxy

    broad = periodic_noise(rng, n, 260.0, rough=1.35) - 0.5
    cement_grain = (periodic_noise(rng, n, 12.0, rough=1.05, min_wavelength_px=5.5) - 0.5) * (0.25 + 0.75 * wxy)
    fine_grit = (periodic_noise(rng, n, 4.5, rough=0.9, min_wavelength_px=2.8) - 0.5) * (0.15 + 0.85 * wxy)

    h_raw = (
        0.81
        + board_step
        + broad * 0.065
        + plank_wave
        + knot_imprint
        + wood_grain * 0.036
        - lift_groove * 0.68
        - board_groove * 0.24
        - vert_groove * 0.20
        - tie_depth
        - spall_mask * (0.22 - aggregate * 0.095)
        - bugholes * 0.075
        - cracks * 0.11
    )
    height = normalize_height(h_raw, 0.08, 99.92)
    h_micro = (
        wood_fine * 0.010
        + cement_grain * 0.008
        + fine_grit * 0.0055
        + spall_mask * (aggregate - 0.5) * 0.018
    ).astype(np.float32)

    # Albedo (weathered hydro-dam concrete warm-cool mid-tones, 0% L78)
    board_colors = np.stack([
        rgb8(148, 143, 132), rgb8(138, 136, 128), rgb8(154, 148, 135), rgb8(141, 138, 130),
        rgb8(150, 145, 136), rgb8(135, 134, 128), rgb8(156, 149, 136), rgb8(140, 138, 130),
    ], axis=0)
    alb = board_colors[board_idx]
    alb = alb * (1.0 + broad * 0.17 + wood_grain * 0.13 + knot_imprint * 2.6 + cement_grain * 0.10 + fine_grit * 0.09)[..., None]

    # Pale alkaline efflorescence blooms near pour seams
    efflor = smoothstep(0.58, 0.84, periodic_noise(rng, n, 120.0, rough=1.3)) * (0.35 + 0.65 * near_seam)
    alb = mix_rgb(alb, (186, 180, 168), efflor * 0.44)

    # Exposed coarse gravel aggregate inside spalled concrete pockets
    agg_col = lerp(rgb8(112, 108, 100), rgb8(166, 154, 134), aggregate)
    alb = lerp(alb, agg_col, spall_mask * 0.82)

    # Vertical mineral / rainwater streaks
    streak_n = periodic_noise(rng, n, 28.0, stretch=(1.0, 4.5), rough=1.15)
    drips = periodic_drip_field(n, drip_sources, streak_n)
    alb = mix_rgb(alb, (92, 86, 76), drips * 0.58)
    alb = mix_rgb(alb, (90, 74, 62), tie_plug * 0.78)
    alb = mix_rgb(alb, (104, 98, 88), np.clip(lift_groove * 0.62 + board_groove * 0.35 + tie_depth * 0.55 + cracks * 0.50, 0.0, 0.72))

    # ORMH
    ao = compute_horizon_cavity_ao(height, spec.pom_depth, strength=0.88)

    # Rich troweled-laitance vs rough-aggregate & powdery-joint roughness contrast
    trowel_sheen = smoothstep(0.50, 0.82, periodic_noise(rng, n, 190.0, rough=1.35))
    rough = 0.68 - trowel_sheen * 0.16 + broad * 0.08 + cement_grain * 0.06 - drips * 0.10
    rough = lerp(rough, 0.90, np.clip(spall_mask * 0.85 + lift_groove * 0.90 + tie_depth * 0.85 + cracks * 0.80, 0.0, 1.0))
    rough = lerp(rough, 0.84, efflor * 0.55)
    rough = np.clip(rough, 0.44, 0.96).astype(np.float32)

    metallic = np.zeros((n, n), dtype=np.float32)
    normal = height_to_normal_gl(height, h_micro, spec.pom_depth, spec.normal_gain, micro_gain=0.85)
    ormh = np.stack([ao, rough, metallic, height], axis=-1)
    return to_srgb(alb), normal, ormh


# ---------------------------------------------------------------------------
# Archetype 3: canyon_sandstone_strata
# ---------------------------------------------------------------------------


def build_canyon_sandstone_strata(spec: ArchetypeSpec, n: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    rng = make_rng(spec.name)
    u, v = uv_grid(n)
    wx, wy, wxy = border_calm(n, 24.0)

    # Asymmetric multi-harmonic stratigraphic wave whose d/du == 0 at u=0 (pure cosines + calmed warp)
    # Prevents horizontal overhanging ledges from crossing x=0 at a steep diagonal angle
    wave_u = (
        0.018 * np.cos(2.0 * np.pi * u)
        - 0.011 * np.cos(4.0 * np.pi * u)
        + 0.006 * np.cos(6.0 * np.pi * u)
        + (periodic_noise(rng, n, 230.0, stretch=(0.65, 1.4), rough=1.35) - 0.5) * 0.045 * wx
    )
    s = np.mod(v + wave_u, 1.0)

    # 6 geological strata of deliberately varied thicknesses (heroic cap-rock + thin shale bands)
    # Keeps y=0 calmly inside a broad solid cap-rock shelf (far from clefts at 0.13 and 0.89)
    cleft_centers = (0.13, 0.27, 0.48, 0.61, 0.78, 0.90)
    cleft_widths = (0.044, 0.028, 0.056, 0.032, 0.048, 0.028)
    cleft_depths = (0.68, 0.42, 0.78, 0.48, 0.66, 0.40)

    cleft_erode = np.zeros((n, n), dtype=np.float32)
    ledge_lip = np.zeros((n, n), dtype=np.float32)
    cleft_wobble = (periodic_noise(rng, n, 58.0, stretch=(0.65, 1.5), rough=1.25) - 0.5) * 0.026 * wx

    for c0, cw, cd in zip(cleft_centers, cleft_widths, cleft_depths):
        ds = (s + cleft_wobble - c0 + 0.5) % 1.0 - 0.5
        # Asymmetric canyon bedding: steeper overhanging upper shelf, gentler talus slope below
        asym = np.where(ds < 0.0, np.abs(ds) / (cw * 0.76), np.abs(ds) / (cw * 1.38))
        cleft = (1.0 - smoothstep(0.18, 1.0, asym)) * cd
        cleft_erode = np.maximum(cleft_erode, cleft)
        lip = np.exp(-((ds + cw * 0.92) / (cw * 0.50)) ** 2)
        ledge_lip = np.maximum(ledge_lip, lip)

    stratum_id = np.zeros((n, n), dtype=np.int32)
    for idx, c0 in enumerate(cleft_centers):
        stratum_id = np.where(s >= c0, idx + 1, stratum_id)
    stratum_id = stratum_id % len(cleft_centers)

    # Cross-bedded laminar sedimentary ripples (calmed vertically near y=0 so TB seam stays silky)
    cross_tilt = (periodic_noise(rng, n, 180.0, rough=1.35) - 0.5) * 0.08 * wx
    laminae = (
        0.55 * np.sin(2.0 * np.pi * (s + cross_tilt) * 18.0)
        + 0.30 * np.sin(2.0 * np.pi * (s - cross_tilt * 0.6) * 34.0 - 0.8)
        + 0.15 * np.sin(2.0 * np.pi * s * 56.0 + 1.4)
    ) * 0.026 * (0.25 + 0.75 * wy)

    # Stepped angular vertical/diagonal tectonic fractures breaking strata into blocky canyon slabs
    fracture_depth = np.zeros((n, n), dtype=np.float32)
    slab_offset = np.zeros((n, n), dtype=np.float32)
    fracture_wobble = (periodic_noise(rng, n, 64.0, stretch=(1.5, 0.7), rough=1.25) - 0.5) * 0.028 * wxy
    stratum_joints = [
        (0.18, 0.49, 0.81),
        (0.28, 0.63, 0.88),
        (0.14, 0.39, 0.72),
        (0.23, 0.56, 0.85),
        (0.19, 0.52, 0.77),
        (0.31, 0.67, 0.89),
    ]
    for st_i, joints in enumerate(stratum_joints):
        in_st = (stratum_id == st_i).astype(np.float32)
        in_st_soft = periodic_blur(in_st, 3.5)
        u_w = u + fracture_wobble
        min_du = np.ones((n, n), dtype=np.float32)
        slab_idx = np.zeros((n, n), dtype=np.int32)
        for j_idx, ju in enumerate(joints):
            du = np.abs(u_w - ju)
            min_du = np.minimum(min_du, du)
            slab_idx = np.where(u_w >= ju, j_idx + 1, slab_idx)
        crk = (1.0 - smoothstep(0.005, 0.024, min_du)) * in_st_soft * 0.42
        fracture_depth = np.maximum(fracture_depth, crk)
        # Stepped slab depth protrusion (0 on outermost slabs so x=0 matches x=1023 identically)
        offsets = np.array([0.0, 0.055, -0.048, 0.0], dtype=np.float32)
        slab_offset += offsets[slab_idx] * in_st_soft

    # Natural fractured angular rock relief + pocketed wind-scoured tafoni erosion
    rock_macro = periodic_noise(rng, n, 125.0, stretch=(1.45, 0.72), rough=1.3) - 0.5
    rock_med = periodic_noise(rng, n, 40.0, stretch=(1.35, 0.80), rough=1.2, min_wavelength_px=5.0) - 0.5
    rock_ridge = (1.0 - np.abs(periodic_noise(rng, n, 65.0, stretch=(1.25, 0.85), rough=1.25) * 2.0 - 1.0)) * 0.055
    tafoni_zone = smoothstep(0.55, 0.80, periodic_noise(rng, n, 160.0, rough=1.3))
    tafoni = smoothstep(0.70, 0.88, periodic_noise(rng, n, 26.0, rough=1.1, min_wavelength_px=5.0)) * tafoni_zone * (1.0 - cleft_erode * 0.65) * wxy
    quartz_grain = periodic_noise(rng, n, 10.5, rough=1.0, min_wavelength_px=4.6) - 0.5
    sand_spark = (periodic_noise(rng, n, 4.5, rough=0.88, min_wavelength_px=2.8) - 0.5) * (0.15 + 0.85 * wxy)

    bed_heights = np.array([0.85, 0.77, 0.88, 0.74, 0.83, 0.79], dtype=np.float32)[stratum_id]
    h_raw = (
        bed_heights
        + slab_offset
        + rock_macro * 0.14
        + rock_med * 0.065
        + rock_ridge * (0.4 + 0.6 * wxy)
        + laminae * (1.0 - cleft_erode * 0.55)
        - cleft_erode
        - fracture_depth
        - tafoni * 0.10
    )
    height = normalize_height(h_raw, 0.10, 99.90)
    h_micro = (laminae * 0.16 + quartz_grain * 0.011 + sand_spark * 0.0065 + rock_med * 0.011).astype(np.float32)

    # Geological canyon sandstone palette (weathered arid mid-tones, 0% signal-red / OKLab amber)
    strata_palette = np.stack([
        rgb8(164, 134, 106),  # warm buff cap sandstone
        rgb8(144, 108, 88),   # muted desert terracotta-taupe
        rgb8(176, 154, 128),  # pale sun-bleached sandstone
        rgb8(134, 104, 86),   # weathered rose-umber bed
        rgb8(156, 130, 106),  # warm tan siltstone
        rgb8(140, 120, 102),  # dusty ochre-grey rock
    ], axis=0)
    alb_base = strata_palette[stratum_id]
    alb = np.stack([periodic_blur(alb_base[..., c], 4.5) for c in range(3)], axis=-1)

    stripe = np.sin(2.0 * np.pi * (s + cross_tilt * 0.5) * 16.0 + rock_med * 1.8) * 0.5 + 0.5
    alb = lerp(alb * 0.90, alb * 1.10, stripe)
    alb = alb * (1.0 + rock_macro * 0.15 + quartz_grain * 0.12 + sand_spark * 0.11)[..., None]

    dust_mask = np.clip(cleft_erode * 0.85 + fracture_depth * 0.72 + (1.0 - height) * 0.32, 0.0, 1.0)
    shale_mask = smoothstep(0.32, 0.65, cleft_erode)
    alb = mix_rgb(alb, (108, 94, 82), shale_mask * 0.58)
    alb = mix_rgb(alb, (176, 160, 138), smoothstep(0.45, 0.85, dust_mask) * (1.0 - shale_mask * 0.50) * 0.48)

    # Manganese desert varnish vertical patina over proud cap-rock shelves
    varnish_n = periodic_noise(rng, n, 42.0, stretch=(1.0, 4.5), rough=1.25)
    varnish = smoothstep(0.56, 0.84, varnish_n) * smoothstep(0.55, 0.88, height)
    alb = mix_rgb(alb, (90, 78, 68), varnish * 0.44)

    # ORMH
    ao = compute_horizon_cavity_ao(height, spec.pom_depth, strength=0.88)

    rough = 0.78 + rock_med * 0.08 + quartz_grain * 0.05
    rough = lerp(rough, 0.42, np.clip(varnish * 0.78 + ledge_lip * 0.48, 0.0, 1.0))
    rough = lerp(rough, 0.93, np.clip(dust_mask * 0.85 + tafoni * 0.65, 0.0, 1.0))
    rough = np.clip(rough, 0.36, 0.96).astype(np.float32)

    metallic = np.zeros((n, n), dtype=np.float32)
    normal = height_to_normal_gl(height, h_micro, spec.pom_depth, spec.normal_gain, micro_gain=0.85)
    ormh = np.stack([ao, rough, metallic, height], axis=-1)
    return to_srgb(alb), normal, ormh


# ---------------------------------------------------------------------------
# Archetype 4: kiln_industrial_brick
# ---------------------------------------------------------------------------


def build_kiln_industrial_brick(spec: ArchetypeSpec, n: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    rng = make_rng(spec.name)
    u, v = uv_grid(n)
    wx, wy, wxy = border_calm(n, 22.0)

    # 16 courses x 8 bricks across (128x64 px per brick module)
    # Phase shift (+0.25 brick, +0.5 course) keeps x=0 and y=0 cleanly inside brick interiors
    courses, across = 16, 8
    brick_w_px = n / float(across)
    course_h_px = n / float(courses)

    # Hand-laid course wobble calmed strictly at perpendicular border crossings
    wobble_x = (periodic_noise(rng, n, 95.0, rough=1.3) - 0.5) * 4.2 * wy
    wobble_y = (periodic_noise(rng, n, 115.0, rough=1.3) - 0.5) * 3.4 * wx

    fy = (v * courses + 0.5 + wobble_y / course_h_px) % float(courses)
    row = np.floor(fy).astype(np.int32)
    fx = (u * across + 0.25 + (row % 2) * 0.5 + wobble_x / brick_w_px) % float(across)
    col = np.floor(fx).astype(np.int32)
    brick_id = row * across + col
    total = courses * across

    lx = np.mod(fx, 1.0)
    ly = np.mod(fy, 1.0)
    dx_px = np.minimum(lx, 1.0 - lx) * brick_w_px
    dy_px = np.minimum(ly, 1.0 - ly) * course_h_px
    corner_dist = np.hypot(np.maximum(14.0 - dx_px, 0.0), np.maximum(12.0 - dy_px, 0.0))

    # Organic chipped / spalled brick edges (calmed smoothly within 22px of seam crossings)
    chip_fine = (periodic_noise(rng, n, 22.0, rough=1.2, min_wavelength_px=4.8) - 0.5) * 4.8 * wxy
    spall_chunks = smoothstep(0.65, 0.84, periodic_noise(rng, n, 42.0, rough=1.25)) * 8.2 * wxy
    edge_px = np.minimum(dx_px, dy_px) - 5.0 + chip_fine - spall_chunks * (0.45 + 0.55 * smoothstep(2.0, 12.0, corner_dist))

    # Crisp bevel rising from deep raked mortar to proud brick face
    brick_face = smoothstep(0.0, 8.2, edge_px)
    chipped_rim = (
        smoothstep(-1.5, 4.5, edge_px)
        * (1.0 - smoothstep(4.5, 11.5, edge_px))
        * smoothstep(0.28, 0.80, spall_chunks / 8.2)
    )

    # Per-brick physical depth protrusion & individual planar tilt
    b_protrude = rng.uniform(-0.075, 0.075, size=total).astype(np.float32)[brick_id]
    b_tilt_x = rng.uniform(-0.035, 0.035, size=total).astype(np.float32)[brick_id]
    b_tilt_y = rng.uniform(-0.042, 0.042, size=total).astype(np.float32)[brick_id]
    b_tilt = (lx - 0.5) * b_tilt_x * wx + (ly - 0.5) * b_tilt_y * wy

    # Fired clay face texture: extrusion ripples, sparse kiln pits, coarse sand grain
    clay_lump = periodic_noise(rng, n, 38.0, rough=1.25, min_wavelength_px=4.8) - 0.5
    clay_pits = smoothstep(0.75, 0.90, periodic_noise(rng, n, 14.0, rough=1.05, min_wavelength_px=4.8)) * wxy
    clay_grain = periodic_noise(rng, n, 10.0, rough=1.0, min_wavelength_px=4.6) - 0.5

    # Concave weathered raked mortar profile
    mortar_sand = periodic_noise(rng, n, 10.5, rough=1.0, min_wavelength_px=4.6) - 0.5
    mortar_base = 0.13 + 0.06 * smoothstep(0.0, 5.5, np.minimum(dx_px, dy_px)) + mortar_sand * 0.035 * wxy

    brick_top = 0.84 + b_protrude + b_tilt + clay_lump * 0.052 - clay_pits * 0.038
    h_raw = lerp(mortar_base, brick_top, brick_face)
    height = normalize_height(h_raw, 0.08, 99.92)
    h_micro = (
        brick_face * (clay_grain * 0.010 - clay_pits * 0.010)
        + (1.0 - brick_face) * mortar_sand * 0.014
    ).astype(np.float32)

    # Multi-fired kiln clay palette (weathered industrial terracotta/umber/buff, 0% L78)
    clay_swatches = np.stack([
        rgb8(142, 98, 80),
        rgb8(154, 112, 88),
        rgb8(128, 90, 76),
        rgb8(162, 126, 102),
        rgb8(136, 102, 88),
    ], axis=0)
    b_kind = rng.integers(len(clay_swatches), size=total)
    b_col = clay_swatches[b_kind].copy()
    fired = rng.random(total)
    is_clinker = fired < 0.09
    is_pale = fired > 0.92
    b_col[is_clinker] = rgb8(86, 72, 66)
    b_col[is_pale] = rgb8(176, 148, 124)
    b_col *= (1.0 + 0.10 * (rng.random(total).astype(np.float32) * 2.0 - 1.0))[:, None]

    alb_brick = b_col[brick_id]
    kiln_blush = periodic_noise(rng, n, 48.0, rough=1.25) - 0.5
    # Subtle smoky kiln firing halo around outer brick edges
    edge_smoke = (1.0 - smoothstep(6.0, 18.0, np.minimum(dx_px, dy_px))) * smoothstep(0.45, 0.85, periodic_noise(rng, n, 120.0, rough=1.3))
    alb_brick = alb_brick * (1.0 + kiln_blush * 0.22 + clay_grain * 0.14 - edge_smoke * 0.14)[..., None]
    alb_brick = lerp(alb_brick, alb_brick * 1.18 + 0.015, chipped_rim * 0.68)
    alb_brick = mix_rgb(alb_brick, (76, 62, 54), clay_pits * 0.50)

    mortar_mottle = periodic_noise(rng, n, 145.0, rough=1.3) - 0.5
    alb_mortar = np.ones((n, n, 3), dtype=np.float32) * rgb8(152, 142, 128)
    alb_mortar = alb_mortar * (1.0 + mortar_sand * 0.22 + mortar_mottle * 0.16)[..., None]

    alb = lerp(alb_mortar, alb_brick, brick_face)
    broad = periodic_noise(rng, n, 240.0, rough=1.35) - 0.5
    alb = alb * (1.0 + broad * 0.12)[..., None]

    # Pale alkaline salt efflorescence blooms + vertical soot streaks
    efflor = (
        smoothstep(0.64, 0.86, periodic_noise(rng, n, 135.0, rough=1.35))
        * smoothstep(0.35, 0.72, periodic_noise(rng, n, 26.0, rough=1.1))
    )
    alb = mix_rgb(alb, (192, 182, 168), efflor * 0.44)

    soot_sources = [
        (
            float(rng.uniform(0.06, 0.94)),
            float(rng.integers(courses) / float(courses)),
            rng.uniform(75.0, 215.0),
            rng.uniform(12.0, 28.0),
            rng.uniform(0.35, 0.68),
        )
        for _ in range(18)
    ]
    streak_n = periodic_noise(rng, n, 28.0, stretch=(1.0, 4.2), rough=1.15)
    soot_runs = periodic_drip_field(n, soot_sources, streak_n)
    alb = mix_rgb(alb, (74, 62, 54), soot_runs * 0.52)

    # ORMH
    ao = compute_horizon_cavity_ao(height, spec.pom_depth, strength=0.88)

    clinker_map = is_clinker.astype(np.float32)[brick_id]
    brick_rough = 0.78 + clay_grain * 0.07 - clinker_map * 0.36 + chipped_rim * 0.08
    mortar_rough = 0.91 + mortar_sand * 0.05
    rough = lerp(mortar_rough, brick_rough, brick_face)
    rough = lerp(rough, 0.88, efflor * 0.45)
    rough = np.clip(rough, 0.34, 0.96).astype(np.float32)

    metallic = np.zeros((n, n), dtype=np.float32)
    normal = height_to_normal_gl(height, h_micro, spec.pom_depth, spec.normal_gain, micro_gain=0.85)
    ormh = np.stack([ao, rough, metallic, height], axis=-1)
    return to_srgb(alb), normal, ormh


# ---------------------------------------------------------------------------
# Archetype 5: quarry_cobble_paving (hand-knapped coursed irregular quarry blocks)
# ---------------------------------------------------------------------------


def build_quarry_cobble_paving(spec: ArchetypeSpec, n: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    rng = make_rng(spec.name)
    u, v = uv_grid(n)
    wx, wy, wxy = border_calm(n, 24.0)

    # 10 irregular-height courses of hand-cut rectangular/trapezoidal quarry cobbles & flagstones
    # Course boundaries sit strictly away from y=0 (course 0 wraps cleanly across y=0)
    num_rows = 10
    raw_row_h = rng.uniform(0.84, 1.18, size=num_rows).astype(np.float32)
    row_h = raw_row_h / raw_row_h.sum()
    row_edges_y = np.concatenate([[0.0], np.cumsum(row_h)])

    # Organic gentle course undulation (calmed at x=0 so horizontal joints cross x=0 cleanly)
    course_wave = (periodic_noise(rng, n, 110.0, stretch=(0.8, 1.3), rough=1.3) - 0.5) * (10.0 / float(n)) * wx
    # Shift v by half of course 0 so y=0 runs through the solid middle of course 0
    v_shift = float(row_h[0] * 0.5)
    vs = np.mod(v + v_shift + course_wave, 1.0)

    row_idx = np.clip(np.searchsorted(row_edges_y, vs, side="right") - 1, 0, num_rows - 1).astype(np.int32)
    r_y0 = row_edges_y[row_idx]
    r_h = row_h[row_idx]
    ly = np.clip((vs - r_y0) / np.maximum(r_h, 1e-6), 0.0, 1.0)
    dy_px = np.minimum(ly, 1.0 - ly) * r_h * float(n)

    # Variable-width quarried stone blocks per course (5 to 7 stones per course, staggered,
    # with every vertical joint kept cleanly clear of x=0!)
    stone_id = np.zeros((n, n), dtype=np.int32)
    dx_px = np.zeros((n, n), dtype=np.float32)
    lx = np.zeros((n, n), dtype=np.float32)
    stone_w_px = np.zeros((n, n), dtype=np.float32)

    # Gentle vertical joint organic wander (calmed at y=0 so vertical joints cross y=0 cleanly)
    joint_wave = (periodic_noise(rng, n, 95.0, stretch=(1.3, 0.8), rough=1.3) - 0.5) * (9.0 / float(n)) * wy
    us_base = np.mod(u + joint_wave, 1.0)

    running_id = 0
    for r in range(num_rows):
        n_stones = int(rng.choice([6, 7, 7, 8]))
        raw_w = rng.uniform(0.70, 1.38, size=n_stones).astype(np.float32)
        ws = raw_w / raw_w.sum()
        # Shift each row so stone 0 straddles u=0 cleanly (nearest vertical joint >= ~45px from x=0)
        shift_u = float(ws[0] * (0.45 + 0.10 * ((r % 2) * 2 - 1)))
        edges_u = np.concatenate([[0.0], np.cumsum(ws)])
        mask_r = row_idx == r
        u_r = np.mod(us_base[mask_r] + shift_u, 1.0)
        col_r = np.clip(np.searchsorted(edges_u, u_r, side="right") - 1, 0, n_stones - 1).astype(np.int32)
        c_x0 = edges_u[col_r]
        c_w = ws[col_r]
        lx_r = np.clip((u_r - c_x0) / np.maximum(c_w, 1e-6), 0.0, 1.0)
        dx_r = np.minimum(lx_r, 1.0 - lx_r) * c_w * float(n)

        stone_id[mask_r] = running_id + col_r
        dx_px[mask_r] = dx_r
        lx[mask_r] = lx_r
        stone_w_px[mask_r] = c_w * float(n)
        running_id += n_stones

    total_stones = running_id

    # Exact rounded-corner hand-knapped block SDF (realistic dressed quarry setts, zero corner pinch!)
    corner_r = 15.0
    cx_inset = np.maximum(corner_r - dx_px, 0.0)
    cy_inset = np.maximum(corner_r - dy_px, 0.0)
    in_corner = (dx_px < corner_r) & (dy_px < corner_r)
    sdf_px = np.where(in_corner, corner_r - np.hypot(cx_inset, cy_inset), np.minimum(dx_px, dy_px))

    # Organic hand-knapped rock fracture chipping along stone borders (calmed smoothly near wrap edges)
    knap_macro = (periodic_noise(rng, n, 32.0, rough=1.25, min_wavelength_px=5.5) - 0.5) * 6.4 * wxy
    knap_fine = (periodic_noise(rng, n, 15.0, rough=1.1, min_wavelength_px=5.5) - 0.5) * 3.0 * wxy
    edge_adj = sdf_px - 5.4 + knap_macro + knap_fine

    # Deep sandy-grit interstices rising steeply through hand-knapped bevels onto stone crowns
    stone_mask = smoothstep(0.0, 8.5, edge_adj)
    bevel_profile = smoothstep(0.0, 20.0, edge_adj)
    crown_mask = smoothstep(13.0, 28.0, edge_adj)

    # Per-stone physical elevation, 2D planar tilt, and convex traffic-worn pillow dome
    s_elev = rng.uniform(-0.085, 0.075, size=total_stones).astype(np.float32)[stone_id]
    s_tx = rng.uniform(-0.055, 0.055, size=total_stones).astype(np.float32)[stone_id]
    s_ty = rng.uniform(-0.055, 0.055, size=total_stones).astype(np.float32)[stone_id]
    rx_c = (lx - 0.5) * 2.0
    ry_c = (ly - 0.5) * 2.0
    s_tilt = rx_c * s_tx * wx + ry_c * s_ty * wy
    dome = np.clip(1.0 - 0.24 * (rx_c * rx_c + ry_c * ry_c), 0.52, 1.0) * 0.13

    # Cleaved quarry stone face facets + fine granite grain + packed interstice sand & tiny pebbles
    cleave = (periodic_noise(rng, n, 44.0, stretch=(1.35, 0.80), rough=1.25, min_wavelength_px=5.5) - 0.5) * 0.068 * (0.35 + 0.65 * wxy)
    mineral_grain = (periodic_noise(rng, n, 12.0, rough=1.05, min_wavelength_px=5.5) - 0.5) * (0.30 + 0.70 * wxy)
    granite_micro = (periodic_noise(rng, n, 4.5, rough=0.88, min_wavelength_px=2.8) - 0.5) * (0.15 + 0.85 * wxy)
    grit_raw = periodic_noise(rng, n, 12.5, rough=1.05, min_wavelength_px=5.5)
    grit = 0.5 + (grit_raw - 0.5) * (0.30 + 0.70 * wxy)
    pebbles = smoothstep(0.70, 0.88, periodic_noise(rng, n, 14.0, rough=1.05, min_wavelength_px=5.5)) * 0.065 * wxy
    joint_floor = 0.07 + grit * 0.055 + pebbles

    stone_top = 0.74 + s_elev + s_tilt + dome + cleave * (0.40 + 0.60 * bevel_profile)
    stone_sculpt = lerp(joint_floor, stone_top, np.power(stone_mask, 0.80) * (0.70 + 0.30 * bevel_profile))

    # Occasional fine hairline fracture inside individual flagstones
    f_field = periodic_noise(rng, n, 105.0, rough=1.25)
    f_gate = smoothstep(0.64, 0.84, periodic_noise(rng, n, 190.0, rough=1.35))
    hairline = np.exp(-((f_field - 0.5) / 0.012) ** 2) * f_gate * crown_mask * wxy * 0.085

    h_raw = stone_sculpt - hairline
    height = normalize_height(h_raw)
    h_micro = (
        stone_mask * (mineral_grain * 0.010 + granite_micro * 0.006 + cleave * 0.09)
        + (1.0 - stone_mask) * ((grit - 0.5) * 0.012 + granite_micro * 0.008 + pebbles * 0.14)
    ).astype(np.float32)

    # Natural weathered quarry stone palette (cool granite, limestone, basalt, dusty sandstone)
    rock_swatches = np.stack([
        rgb8(116, 120, 124),  # cool slate granite
        rgb8(146, 138, 126),  # warm weathered limestone
        rgb8(102, 106, 110),  # blue-grey basalt sett
        rgb8(152, 140, 122),  # dusty sandstone block
        rgb8(132, 124, 112),  # iron-grey quarry stone
        rgb8(124, 124, 118),  # neutral granite grey
    ], axis=0)
    s_kind = rng.integers(len(rock_swatches), size=total_stones)
    s_col = rock_swatches[s_kind] * (1.0 + 0.10 * (rng.random(total_stones).astype(np.float32) * 2.0 - 1.0))[:, None]
    alb_stone = s_col[stone_id]

    # Crystalline quartz/mica mineral speckles & subtle pale calcite mineral veins
    speck_hi = smoothstep(0.74, 0.89, periodic_noise(rng, n, 11.5, rough=1.05, min_wavelength_px=5.5)) * (0.25 + 0.75 * wxy)
    speck_lo = smoothstep(0.76, 0.90, periodic_noise(rng, n, 12.0, rough=1.05, min_wavelength_px=5.5)) * (0.25 + 0.75 * wxy)
    alb_stone = alb_stone * (1.0 + cleave * 1.45 + mineral_grain * 0.14)[..., None]
    alb_stone = mix_rgb(alb_stone, (190, 186, 176), speck_hi * 0.28)
    alb_stone = mix_rgb(alb_stone, (72, 74, 76), speck_lo * 0.28)

    vein_field = periodic_noise(rng, n, 120.0, stretch=(1.4, 0.8), rough=1.25)
    vein_gate = (rng.random(total_stones) < 0.28).astype(np.float32)[stone_id]
    vein = np.exp(-((vein_field - 0.5) / 0.018) ** 2) * vein_gate * stone_mask * wxy
    alb_stone = mix_rgb(alb_stone, (186, 180, 168), vein * 0.44)

    # Traffic-burnished stone crowns subtly cleaner & cooler; warm sandy grit in deep interstices
    alb_stone = lerp(alb_stone, alb_stone * 1.08 + 0.01, crown_mask * 0.46)

    sand_mottle = periodic_noise(rng, n, 125.0, rough=1.3) - 0.5
    alb_sand = lerp(rgb8(136, 124, 104), rgb8(164, 150, 126), grit) * (1.0 + sand_mottle * 0.16)[..., None]
    alb_sand = mix_rgb(alb_sand, (116, 110, 102), np.clip(pebbles * 5.0, 0.0, 0.7))

    alb = lerp(alb_sand, alb_stone, stone_mask)
    flank_dust = (1.0 - smoothstep(0.24, 0.64, height)) * stone_mask
    alb = mix_rgb(alb, (156, 144, 124), flank_dust * 0.34)
    alb = mix_rgb(alb, (86, 82, 76), np.clip(hairline * 5.5, 0.0, 0.65))

    # ORMH
    ao = compute_horizon_cavity_ao(height, spec.pom_depth, strength=0.90)

    # Dramatic wear roughness contrast:
    # Traffic-burnished stone crowns ~0.24-0.38 vs knapped flanks ~0.58-0.74 vs dusty sand joints ~0.90-0.96
    crown_polish = smoothstep(0.50, 0.88, crown_mask * (0.68 + 0.52 * periodic_noise(rng, n, 155.0, rough=1.3)))
    stone_rough = lerp(0.68, 0.27, crown_polish) + mineral_grain * 0.06 + flank_dust * 0.18
    sand_rough = 0.91 + (grit - 0.5) * 0.05
    rough = lerp(sand_rough, stone_rough, stone_mask)
    rough = np.clip(rough, 0.23, 0.96).astype(np.float32)

    metallic = np.zeros((n, n), dtype=np.float32)
    normal = height_to_normal_gl(height, h_micro, spec.pom_depth, spec.normal_gain, micro_gain=0.85)
    ormh = np.stack([ao, rough, metallic, height], axis=-1)
    return to_srgb(alb), normal, ormh


BUILDERS = {
    "salvage_riveted_plate": build_salvage_riveted_plate,
    "board_poured_concrete": build_board_poured_concrete,
    "canyon_sandstone_strata": build_canyon_sandstone_strata,
    "kiln_industrial_brick": build_kiln_industrial_brick,
    "quarry_cobble_paving": build_quarry_cobble_paving,
}


# ---------------------------------------------------------------------------
# Encoding, Verification, and Contact-Sheet Rendering
# ---------------------------------------------------------------------------


def encode_u8(arr: np.ndarray) -> np.ndarray:
    return np.clip(np.round(arr * 255.0), 0, 255).astype(np.uint8)


def encode_ormh_u8(ormh: np.ndarray) -> np.ndarray:
    out = np.empty(ormh.shape, dtype=np.uint8)
    out[..., 0] = encode_u8(ormh[..., 0])
    out[..., 1] = encode_u8(ormh[..., 1])
    out[..., 2] = encode_u8(ormh[..., 2])
    # Pack height into 1..255 so Godot fix_alpha_border never modifies RGB in deep crevices
    out[..., 3] = np.clip(np.round(np.clip(ormh[..., 3], 0.0, 1.0) * 254.0 + 1.0), 1, 255).astype(np.uint8)
    return out


def measure_seam_diff(img_u8: np.ndarray) -> dict[str, dict[str, float]]:
    """Measure outermost left/right and top/bottom edge differences (both raw & alpha-premult)."""
    f = img_u8.astype(np.float64)
    metrics: dict[str, dict[str, float]] = {}
    for label, pair in (
        ("lr", (f[:, 0, :], f[:, -1, :])),
        ("tb", (f[0, :, :], f[-1, :, :])),
    ):
        diff = np.abs(pair[0] - pair[1])
        metrics[label] = {"mean": float(diff.mean()), "peak": float(diff.max())}
    if img_u8.shape[2] == 4:
        pm = f.copy()
        pm[..., :3] *= pm[..., 3:4] / 255.0
        for label, pair in (
            ("lr_pm", (pm[:, 0, :], pm[:, -1, :])),
            ("tb_pm", (pm[0, :, :], pm[-1, :, :])),
        ):
            diff = np.abs(pair[0] - pair[1])
            metrics[label] = {"mean": float(diff.mean()), "peak": float(diff.max())}
    return metrics


def verify_pack(
    spec: ArchetypeSpec,
    alb_u8: np.ndarray,
    nrm_u8: np.ndarray,
    ormh_u8: np.ndarray,
) -> dict[str, object]:
    errors: list[str] = []
    maps = {"albedo": alb_u8, "normal": nrm_u8, "ormh": ormh_u8}
    seam_stats: dict[str, dict[str, dict[str, float]]] = {}

    for kind, arr in maps.items():
        seams = measure_seam_diff(arr)
        seam_stats[kind] = seams
        for edge_name, stats in seams.items():
            if stats["mean"] >= SEAM_MEAN_LIMIT or stats["peak"] >= SEAM_PEAK_LIMIT:
                errors.append(
                    f"{spec.name}_{kind} {edge_name} seam mean={stats['mean']:.3f} peak={stats['peak']:.1f} "
                    f"(limit mean<{SEAM_MEAN_LIMIT}, peak<{SEAM_PEAK_LIMIT})"
                )

    h01 = (ormh_u8[..., 3].astype(np.float32) - 1.0) / 254.0
    h_std = float(h01.std())
    h_min = int(ormh_u8[..., 3].min())
    h_max = int(ormh_u8[..., 3].max())
    if h_std < HEIGHT_STD_MIN:
        errors.append(f"{spec.name} height std={h_std:.4f} < {HEIGHT_STD_MIN}")
    if h_min > 3 or h_max < 252:
        errors.append(f"{spec.name} height range [{h_min}, {h_max}] not full-range [1..255]")

    ao01 = ormh_u8[..., 0].astype(np.float32) / 255.0
    r01 = ormh_u8[..., 1].astype(np.float32) / 255.0
    m01 = ormh_u8[..., 2].astype(np.float32) / 255.0
    nz = (nrm_u8[..., 2].astype(np.float32) / 255.0) * 2.0 - 1.0

    if float(nz.min()) <= 0.05 or float(nz.mean()) < 0.70:
        errors.append(f"{spec.name} normal Z sanity failed (min={nz.min():.3f}, mean={nz.mean():.3f})")

    if spec.is_metallic:
        if float(np.percentile(m01, 95)) < 0.80:
            errors.append(f"{spec.name} metallic p95={np.percentile(m01, 95):.3f} < 0.80")
    else:
        if int(ormh_u8[..., 2].max()) != 0:
            errors.append(f"{spec.name} non-metal has metallic max={ormh_u8[..., 2].max()}")

    red_pct, amber_pct = check_l78_srgb(alb_u8.astype(np.float32) / 255.0)
    if red_pct > 0.0 or amber_pct > 0.0:
        errors.append(f"{spec.name} albedo hits L78 signal colors (red={red_pct:.4f}%, amber={amber_pct:.4f}%)")

    return {
        "name": spec.name,
        "seams": seam_stats,
        "height_std": h_std,
        "height_range": (h_min, h_max),
        "ao_range": (float(ao01.min()), float(ao01.max())),
        "rough_range": (float(r01.min()), float(r01.max())),
        "metal_range": (float(m01.min()), float(m01.max())),
        "normal_z_mean": float(nz.mean()),
        "l78_pct": (red_pct, amber_pct),
        "errors": errors,
    }


def render_preview_shaded(alb_u8: np.ndarray, nrm_u8: np.ndarray, ormh_u8: np.ndarray) -> np.ndarray:
    """Quick directional Blinn-Phong + AO preview for visual QA contact sheet."""
    alb = to_linear(alb_u8.astype(np.float32) / 255.0)
    nrm = (nrm_u8.astype(np.float32) / 255.0) * 2.0 - 1.0
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True) + 1e-8
    ao = ormh_u8[..., 0:1].astype(np.float32) / 255.0
    rough = np.clip(ormh_u8[..., 1:2].astype(np.float32) / 255.0, 0.12, 1.0)
    metal = ormh_u8[..., 2:3].astype(np.float32) / 255.0

    # Key sun from upper-left-front (OpenGL tangent space: +X right, +Y up, +Z out)
    l_dir = np.array([-0.48, 0.58, 0.66], dtype=np.float32)
    l_dir /= np.linalg.norm(l_dir)
    v_dir = np.array([0.0, -0.35, 0.937], dtype=np.float32)
    h_dir = l_dir + v_dir
    h_dir /= np.linalg.norm(h_dir)

    ndotl = np.clip(np.sum(nrm * l_dir, axis=-1, keepdims=True), 0.0, 1.0)
    ndoth = np.clip(np.sum(nrm * h_dir, axis=-1, keepdims=True), 0.0, 1.0)
    shininess = np.clip(2.0 / (rough ** 4) - 2.0, 2.0, 256.0)
    f0 = lerp(np.array([0.04, 0.04, 0.04], dtype=np.float32), alb, metal)
    spec_lobe = ((shininess + 2.0) / 24.0) * np.power(ndoth, shininess) * ndotl * f0
    diff = alb * (1.0 - metal) * (0.28 * ao + 1.05 * ndotl * (0.35 + 0.65 * ao))
    lit = diff + spec_lobe * (0.4 + 0.6 * ao)
    mapped = lit / (lit + 0.72) * 1.45
    return encode_u8(to_srgb(mapped))


def build_contact_sheet(
    rows: list[tuple[str, np.ndarray, np.ndarray, np.ndarray]],
    out_path: Path,
    thumb: int = 256,
) -> None:
    """Save 7-column QA sheet: 2x2 Shaded, Albedo, Normal, AO, Roughness, Metallic, Height."""
    cols = 7
    sheet = Image.new("RGB", (cols * thumb, len(rows) * thumb), (24, 24, 28))
    for r_idx, (_, alb, nrm, ormh) in enumerate(rows):
        shaded = render_preview_shaded(alb, nrm, ormh)

        def tile2(arr: np.ndarray) -> Image.Image:
            half = thumb // 2
            im = Image.fromarray(arr).resize((half, half), Image.Resampling.LANCZOS)
            tiled = Image.new("RGB", (thumb, thumb))
            for ty in (0, half):
                for tx in (0, half):
                    tiled.paste(im, (tx, ty))
            return tiled

        def gray(ch: np.ndarray) -> Image.Image:
            return Image.fromarray(ch, mode="L").convert("RGB").resize((thumb, thumb), Image.Resampling.LANCZOS)

        panels = [
            tile2(shaded),
            Image.fromarray(alb).resize((thumb, thumb), Image.Resampling.LANCZOS),
            Image.fromarray(nrm).resize((thumb, thumb), Image.Resampling.LANCZOS),
            gray(ormh[..., 0]),
            gray(ormh[..., 1]),
            gray(ormh[..., 2]),
            gray(ormh[..., 3]),
        ]
        for c_idx, panel in enumerate(panels):
            sheet.paste(panel, (c_idx * thumb, r_idx * thumb))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path, optimize=True)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate deterministic 1024x1024 PBR+POM texture pack.")
    parser.add_argument(
        "--out",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "assets/textures/pbr",
        help="Output directory for generated PNGs.",
    )
    parser.add_argument("--size", type=int, default=DEFAULT_SIZE, help="Square texture resolution (default 1024).")
    parser.add_argument("--only", nargs="*", default=None, help="Optional subset of archetype names.")
    parser.add_argument("--contact-sheet", type=Path, default=None, help="Optional QA contact sheet output path.")
    args = parser.parse_args(argv)

    specs = ARCHETYPES
    if args.only:
        wanted = set(args.only)
        unknown = wanted - {s.name for s in ARCHETYPES}
        if unknown:
            print(f"ERROR: unknown archetype(s): {', '.join(sorted(unknown))}", file=sys.stderr)
            return 2
        specs = tuple(s for s in ARCHETYPES if s.name in wanted)

    args.out.mkdir(parents=True, exist_ok=True)
    t_start = time.monotonic()
    all_errors: list[str] = []
    sheet_rows: list[tuple[str, np.ndarray, np.ndarray, np.ndarray]] = []

    for spec in specs:
        t0 = time.monotonic()
        alb_f, nrm_f, ormh_f = BUILDERS[spec.name](spec, args.size)
        alb_u8 = encode_u8(alb_f)
        nrm_u8 = encode_u8(nrm_f)
        ormh_u8 = encode_ormh_u8(ormh_f)

        report = verify_pack(spec, alb_u8, nrm_u8, ormh_u8)
        all_errors.extend(report["errors"])

        prefix = args.out / f"pom_{spec.name}"
        p_alb = Path(f"{prefix}_albedo.png")
        p_nrm = Path(f"{prefix}_normal.png")
        p_ormh = Path(f"{prefix}_ormh.png")

        Image.fromarray(alb_u8, mode="RGB").save(p_alb, compress_level=6)
        Image.fromarray(nrm_u8, mode="RGB").save(p_nrm, compress_level=6)
        Image.fromarray(ormh_u8, mode="RGBA").save(p_ormh, compress_level=6)

        dt = time.monotonic() - t0
        seams = report["seams"]
        worst_mean = max(s["mean"] for m in seams.values() for s in m.values())
        worst_peak = max(s["peak"] for m in seams.values() for s in m.values())
        kb_tot = (p_alb.stat().st_size + p_nrm.stat().st_size + p_ormh.stat().st_size) / 1024.0
        print(
            f"{spec.name:24s} {dt:4.2f}s | h_std={report['height_std']:.3f} "
            f"h=[{report['height_range'][0]},{report['height_range'][1]}] "
            f"ao=[{report['ao_range'][0]:.2f},{report['ao_range'][1]:.2f}] "
            f"rough=[{report['rough_range'][0]:.2f},{report['rough_range'][1]:.2f}] "
            f"metal=[{report['metal_range'][0]:.2f},{report['metal_range'][1]:.2f}] "
            f"seam_max(mean={worst_mean:.3f},peak={worst_peak:.1f}) "
            f"l78={report['l78_pct'][0]:.2f}%/{report['l78_pct'][1]:.2f}% "
            f"size={kb_tot:.0f}KiB"
        )
        sheet_rows.append((spec.name, alb_u8, nrm_u8, ormh_u8))

    if args.contact_sheet is not None:
        build_contact_sheet(sheet_rows, args.contact_sheet)
        print(f"Contact sheet written: {args.contact_sheet}")

    elapsed = time.monotonic() - t_start
    if all_errors:
        print(f"VERIFICATION FAILED ({len(all_errors)} issue(s)) in {elapsed:.2f}s:", file=sys.stderr)
        for err in all_errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print(f"VERIFICATION PASS: {len(specs) * 3} maps ({args.size}x{args.size}) generated in {elapsed:.2f}s.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
