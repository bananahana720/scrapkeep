#!/usr/bin/env python3
"""Visual perception math, masks, depth/normal decoders, and prompt builders for Nano Banana 3 (R3).

Implements Scrapkeep's R3 Gemini Nano Banana 3 visual perception contract:
- Camera-space surface normals (+x right, +y up, +z toward viewer):
    encode: R = (1 - nx) / 2 * 255, G = (1 + ny) / 2 * 255, B = (1 + nz) / 2 * 255
    decode: v = (rgb / 255.0) * 2.0 - 1.0 -> normalize -> [-vx, vy, vz]
- Pure-black (#000000) distinct solid RGB segmentation / part-ID / semantic motion masks
  with chromatic clustering, anti-drift tolerance, and multi-seed consensus ensembling.
- RGB-to-metric linear depth decoding, discontinuity ("flying pixel") edge stripping,
  pinhole (u, v, Z) back-projection, and Sobel depth-vs-normal consistency verification.
- Prompt builders embedding explicit RGB legends, camera-space normal conventions,
  occlusion/transparent/reflective handling rules, and multi-pass refinement guardrails.
"""
from __future__ import annotations

import os
import pwd
import sys
from pathlib import Path
from typing import Iterable, Mapping, Sequence


def _find_scientific_python() -> Path | None:
    candidates: list[Path] = []
    for base in (
        Path.cwd() / ".venv",
        Path.home() / ".local/share/genai-venv",
        Path.home() / ".local/share/hy3d-venv",
    ):
        candidates.append(base / "bin/python")
    try:
        real_home = Path(pwd.getpwuid(os.getuid()).pw_dir)
        candidates.append(real_home / ".local/share/genai-venv/bin/python")
        candidates.append(real_home / ".local/share/hy3d-venv/bin/python")
    except KeyError:
        pass
    for cand in candidates:
        if cand.exists():
            return cand
    return None


def _ensure_deps() -> None:
    try:
        import numpy  # noqa: F401
        import PIL  # noqa: F401
    except ImportError:
        if __name__ == "__main__":
            py = _find_scientific_python()
            if py is not None and Path(sys.executable).resolve() != py.resolve():
                os.execv(str(py), [str(py), *sys.argv])
        raise


_ensure_deps()

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

RGBTuple = tuple[int, int, int]
NormalTuple = tuple[float, float, float]


# ---------------------------------------------------------------------------
# Camera-space Surface Normals (+x right, +y up, +z toward viewer)
# ---------------------------------------------------------------------------


def encode_normal(
    nx: float,
    ny: float,
    nz: float,
    *,
    as_uint8: bool = True,
    normalize_input: bool = True,
) -> tuple[int | float, int | float, int | float]:
    """Encode a camera-space surface normal (+x right, +y up, +z toward viewer) to RGB.

    Formula:
        R = (1 - nx) / 2 * 255
        G = (1 + ny) / 2 * 255
        B = (1 + nz) / 2 * 255
    """
    vec = np.array([nx, ny, nz], dtype=np.float64)
    norm = float(np.linalg.norm(vec))
    if norm <= 1e-8:
        return (0, 0, 0) if as_uint8 else (0.0, 0.0, 0.0)
    if normalize_input:
        vec = vec / norm
    r = (1.0 - float(vec[0])) * 0.5 * 255.0
    g = (1.0 + float(vec[1])) * 0.5 * 255.0
    b = (1.0 + float(vec[2])) * 0.5 * 255.0
    if as_uint8:
        return (
            int(np.clip(round(r), 0, 255)),
            int(np.clip(round(g), 0, 255)),
            int(np.clip(round(b), 0, 255)),
        )
    return (float(np.clip(r, 0.0, 255.0)), float(np.clip(g, 0.0, 255.0)), float(np.clip(b, 0.0, 255.0)))


def decode_normal(rgb: Sequence[float]) -> NormalTuple:
    """Decode an RGB normal pixel into camera-space (+x right, +y up, +z toward viewer).

    Formula:
        rgb -> v = (rgb / 255.0) * 2.0 - 1.0 -> normalize -> [-vx, vy, vz]
    Returns (0.0, 0.0, 0.0) for pure-black (#000000) background pixels.
    """
    if len(rgb) < 3:
        raise ValueError(f"Expected at least 3 RGB channels, got {len(rgb)}")
    arr = np.asarray(rgb[:3], dtype=np.float64)
    if float(np.max(arr)) <= 1.0 and float(np.sum(arr)) == 0.0:
        return (0.0, 0.0, 0.0)
    v = (arr / 255.0) * 2.0 - 1.0
    norm = float(np.linalg.norm(v))
    if norm <= 1e-8:
        return (0.0, 0.0, 0.0)
    v = v / norm
    return (float(-v[0]), float(v[1]), float(v[2]))


def encode_normal_map(normals: np.ndarray, valid_mask: np.ndarray | None = None, *, as_uint8: bool = True) -> np.ndarray:
    """Vectorized encoding of an (H, W, 3) camera-space normal map to RGB."""
    arr = np.asarray(normals, dtype=np.float64)
    if arr.ndim != 3 or arr.shape[2] != 3:
        raise ValueError(f"normals must have shape (H, W, 3), got {arr.shape}")
    norms = np.linalg.norm(arr, axis=-1, keepdims=True)
    safe = np.where(norms > 1e-8, arr / np.maximum(norms, 1e-8), 0.0)
    r = (1.0 - safe[..., 0]) * 0.5 * 255.0
    g = (1.0 + safe[..., 1]) * 0.5 * 255.0
    b = (1.0 + safe[..., 2]) * 0.5 * 255.0
    rgb = np.stack([r, g, b], axis=-1)
    zero_mask = norms[..., 0] <= 1e-8
    if valid_mask is not None:
        zero_mask = zero_mask | (~np.asarray(valid_mask, dtype=bool))
    rgb[zero_mask] = 0.0
    if as_uint8:
        return np.clip(np.rint(rgb), 0, 255).astype(np.uint8)
    return np.clip(rgb, 0.0, 255.0)


def decode_normal_map(rgb_image: np.ndarray, bg_threshold: int = 8) -> tuple[np.ndarray, np.ndarray]:
    """Vectorized decoding of an (H, W, 3) RGB normal image.

    Returns:
        normals: (H, W, 3) float64 camera-space normals (+x right, +y up, +z toward viewer)
        valid_mask: (H, W) bool mask excluding pure-black / near-black background pixels
    """
    arr = np.asarray(rgb_image, dtype=np.float64)
    if arr.ndim != 3 or arr.shape[2] < 3:
        raise ValueError(f"rgb_image must have shape (H, W, 3+), got {arr.shape}")
    rgb = arr[..., :3]
    valid_mask = np.max(rgb, axis=-1) > float(bg_threshold)
    v = (rgb / 255.0) * 2.0 - 1.0
    norms = np.linalg.norm(v, axis=-1, keepdims=True)
    valid_mask = valid_mask & (norms[..., 0] > 1e-8)
    unit = np.where(norms > 1e-8, v / np.maximum(norms, 1e-8), 0.0)
    normals = np.stack([-unit[..., 0], unit[..., 1], unit[..., 2]], axis=-1)
    normals[~valid_mask] = 0.0
    return normals, valid_mask


# ---------------------------------------------------------------------------
# 2D Segmentation / Part-ID / Semantic Motion Mask Extraction
# ---------------------------------------------------------------------------


def hex_to_rgb(hex_color: str) -> RGBTuple:
    s = hex_color.strip().lstrip("#")
    if len(s) != 6:
        raise ValueError(f"Expected 6-digit hex color, got {hex_color!r}")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))


def rgb_to_hex(rgb: Sequence[int]) -> str:
    return f"#{int(rgb[0]):02X}{int(rgb[1]):02X}{int(rgb[2]):02X}"


def _filter_small_components(mask: np.ndarray, min_pixels: int) -> np.ndarray:
    """Remove isolated speckle components smaller than min_pixels using pure-NumPy 4-neighbor BFS."""
    if min_pixels <= 1 or not np.any(mask):
        return mask
    h, w = mask.shape
    visited = np.zeros((h, w), dtype=bool)
    out = np.zeros((h, w), dtype=bool)
    ys, xs = np.nonzero(mask)
    for y0, x0 in zip(ys.tolist(), xs.tolist()):
        if visited[y0, x0]:
            continue
        stack = [(y0, x0)]
        visited[y0, x0] = True
        comp: list[tuple[int, int]] = []
        while stack:
            y, x = stack.pop()
            comp.append((y, x))
            if y > 0 and mask[y - 1, x] and not visited[y - 1, x]:
                visited[y - 1, x] = True
                stack.append((y - 1, x))
            if y + 1 < h and mask[y + 1, x] and not visited[y + 1, x]:
                visited[y + 1, x] = True
                stack.append((y + 1, x))
            if x > 0 and mask[y, x - 1] and not visited[y, x - 1]:
                visited[y, x - 1] = True
                stack.append((y, x - 1))
            if x + 1 < w and mask[y, x + 1] and not visited[y, x + 1]:
                visited[y, x + 1] = True
                stack.append((y, x + 1))
        if len(comp) >= min_pixels:
            for cy, cx in comp:
                out[cy, cx] = True
    return out


def extract_part_masks(
    image_rgb: np.ndarray,
    legend: Mapping[str, RGBTuple | str],
    *,
    tolerance: float = 42.0,
    bg_threshold: float = 18.0,
    min_component_pixels: int = 16,
    chroma_bias: float = 0.35,
) -> dict[str, np.ndarray]:
    """Extract deterministic per-part boolean masks from a flat-RGB-on-#000000 NB3 mask.

    Uses nearest chromatic + Euclidean RGB clustering against the explicit legend, suppresses
    pure-black (#000000) and faint-texture background pixels, rejects anti-aliased drift outside
    `tolerance`, and strips tiny speckle islands smaller than `min_component_pixels`.
    """
    arr = np.asarray(image_rgb, dtype=np.float64)
    if arr.ndim != 3 or arr.shape[2] < 3:
        raise ValueError(f"image_rgb must have shape (H, W, 3+), got {arr.shape}")
    rgb = arr[..., :3]
    h, w, _ = rgb.shape

    parsed: dict[str, np.ndarray] = {}
    for label, color in legend.items():
        tup = hex_to_rgb(color) if isinstance(color, str) else (int(color[0]), int(color[1]), int(color[2]))
        parsed[str(label)] = np.asarray(tup, dtype=np.float64)

    if not parsed:
        return {}

    labels = list(parsed.keys())
    centers = np.stack([parsed[k] for k in labels], axis=0)  # (K, 3)

    # Background pixels stay excluded if dark/neutral near #000000.
    fg = np.linalg.norm(rgb, axis=-1) > float(bg_threshold)
    # Also exclude pixels that are clearly closer to pure black than to any legend color.
    bg_dist = np.linalg.norm(rgb, axis=-1)

    flat_rgb = rgb.reshape(-1, 3)
    diff = flat_rgb[:, None, :] - centers[None, :, :]  # (N, K, 3)
    rgb_dist = np.linalg.norm(diff, axis=-1)  # (N, K)

    # Chromaticity distance reduces luminance drift sensitivity while keeping hue separation sharp.
    pix_sum = np.maximum(np.sum(flat_rgb, axis=-1, keepdims=True), 1.0)
    ctr_sum = np.maximum(np.sum(centers, axis=-1, keepdims=True), 1.0)
    pix_chrom = flat_rgb / pix_sum
    ctr_chrom = centers / ctr_sum
    chrom_dist = np.linalg.norm(pix_chrom[:, None, :] - ctr_chrom[None, :, :], axis=-1) * 255.0

    score = rgb_dist + chroma_bias * chrom_dist
    best_idx = np.argmin(score, axis=-1).reshape(h, w)
    best_rgb_dist = np.take_along_axis(rgb_dist, best_idx.reshape(-1, 1), axis=-1).reshape(h, w)

    valid = fg & (best_rgb_dist <= float(tolerance)) & (best_rgb_dist < bg_dist)

    masks: dict[str, np.ndarray] = {}
    for k_idx, label in enumerate(labels):
        raw = valid & (best_idx == k_idx)
        masks[label] = _filter_small_components(raw, min_component_pixels)
    return masks


def ensemble_part_masks(
    images: Sequence[np.ndarray],
    legend: Mapping[str, RGBTuple | str],
    *,
    tolerance: float = 42.0,
    bg_threshold: float = 18.0,
    min_component_pixels: int = 16,
    min_vote_ratio: float = 0.5,
) -> dict[str, np.ndarray]:
    """Combine multiple NB3 passes/seeds via per-pixel majority voting to reject color-legend drift."""
    if not images:
        raise ValueError("images must be non-empty")
    per_seed = [
        extract_part_masks(
            im,
            legend,
            tolerance=tolerance,
            bg_threshold=bg_threshold,
            min_component_pixels=min_component_pixels,
        )
        for im in images
    ]
    n = len(per_seed)
    needed = max(1, int(np.ceil(n * float(min_vote_ratio))))
    out: dict[str, np.ndarray] = {}
    for label in legend:
        votes = np.zeros_like(per_seed[0][label], dtype=np.int32)
        for seed_masks in per_seed:
            votes += seed_masks[label].astype(np.int32)
        out[label] = _filter_small_components(votes >= needed, min_component_pixels)
    return out


# ---------------------------------------------------------------------------
# Depth Map Decoding, Flying-Pixel Discontinuity Filtering & Sobel Normal Check
# ---------------------------------------------------------------------------


def decode_depth_linear(
    rgb_image: np.ndarray,
    near_m: float,
    far_m: float,
    *,
    near_is_bright: bool = True,
    channel_mode: str = "luma",
    bg_is_zero: bool = True,
) -> tuple[np.ndarray, np.ndarray]:
    """Decode an RGB depth map into metric depth (meters) in [near_m, far_m].

    Supports:
    - channel_mode="luma": Rec.709 luminance (or grayscale) normalized to [0, 1]
    - channel_mode="red": R channel normalized to [0, 1]
    - channel_mode="rgb24": 24-bit packed integer ((R<<16)|(G<<8)|B) / (2^24 - 1)
    """
    if far_m <= near_m:
        raise ValueError(f"far_m ({far_m}) must exceed near_m ({near_m})")
    arr = np.asarray(rgb_image, dtype=np.float64)
    if arr.ndim == 2:
        rgb = np.stack([arr, arr, arr], axis=-1)
    elif arr.ndim == 3 and arr.shape[2] >= 3:
        rgb = arr[..., :3]
    else:
        raise ValueError(f"Expected (H, W) or (H, W, 3+) image, got {arr.shape}")

    if channel_mode == "luma":
        norm = (0.2126 * rgb[..., 0] + 0.7152 * rgb[..., 1] + 0.0722 * rgb[..., 2]) / 255.0
    elif channel_mode == "red":
        norm = rgb[..., 0] / 255.0
    elif channel_mode == "rgb24":
        u8 = np.clip(np.rint(rgb), 0, 255).astype(np.uint64)
        packed = (u8[..., 0] << 16) | (u8[..., 1] << 8) | u8[..., 2]
        norm = packed.astype(np.float64) / float((1 << 24) - 1)
    else:
        raise ValueError(f"Unsupported channel_mode: {channel_mode!r}")

    norm = np.clip(norm, 0.0, 1.0)
    valid = np.max(rgb, axis=-1) > 0.0 if bg_is_zero else np.ones(rgb.shape[:2], dtype=bool)
    t = (1.0 - norm) if near_is_bright else norm
    depth_m = near_m + t * (far_m - near_m)
    depth_m = np.where(valid, depth_m, np.nan)
    return depth_m, valid


def filter_depth_discontinuities(
    depth_m: np.ndarray,
    *,
    rel_grad_threshold: float = 0.08,
    abs_grad_threshold_m: float | None = None,
    erode_pixels: int = 1,
) -> tuple[np.ndarray, np.ndarray]:
    """Strip anti-aliased 'flying pixels' along depth discontinuities.

    Computes 4-neighbor depth jumps; pixels whose relative jump |d_nbr - d| / max(d, eps)
    exceeds `rel_grad_threshold` (or absolute jump > `abs_grad_threshold_m`) are flagged
    as flying pixels, optionally dilated by `erode_pixels`, and masked to NaN.
    """
    z = np.asarray(depth_m, dtype=np.float64)
    if z.ndim != 2:
        raise ValueError(f"depth_m must be 2D, got {z.shape}")
    valid = np.isfinite(z) & (z > 0.0)
    jump = np.zeros_like(z, dtype=bool)

    for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        shifted = np.roll(z, shift=(dy, dx), axis=(0, 1))
        s_valid = np.roll(valid, shift=(dy, dx), axis=(0, 1))
        # Zero out wraparound edge
        if dy == -1:
            s_valid[-1, :] = False
        elif dy == 1:
            s_valid[0, :] = False
        if dx == -1:
            s_valid[:, -1] = False
        elif dx == 1:
            s_valid[:, 0] = False
        both = valid & s_valid
        diff = np.abs(z - shifted)
        rel = diff / np.maximum(np.minimum(z, shifted), 1e-6)
        bad = both & (rel > float(rel_grad_threshold))
        if abs_grad_threshold_m is not None:
            bad = bad | (both & (diff > float(abs_grad_threshold_m)))
        jump |= bad

    # Dilate discontinuity mask by `erode_pixels` to strip blended AA edge pixels.
    stripped = jump.copy()
    for _ in range(max(0, erode_pixels - 1)):
        grown = stripped.copy()
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            s = np.roll(stripped, shift=(dy, dx), axis=(0, 1))
            if dy == -1:
                s[-1, :] = False
            elif dy == 1:
                s[0, :] = False
            if dx == -1:
                s[:, -1] = False
            elif dx == 1:
                s[:, 0] = False
            grown |= s
        stripped = grown

    clean_mask = valid & (~stripped)
    clean_depth = np.where(clean_mask, z, np.nan)
    return clean_depth, clean_mask


def backproject_pinhole(
    depth_m: np.ndarray,
    fx: float,
    fy: float,
    cx: float | None = None,
    cy: float | None = None,
) -> np.ndarray:
    """Back-project metric depth Z(u, v) into camera-space 3D points (+x right, +y up, +z toward viewer)."""
    z = np.asarray(depth_m, dtype=np.float64)
    h, w = z.shape
    cx_val = (w - 1) * 0.5 if cx is None else float(cx)
    cy_val = (h - 1) * 0.5 if cy is None else float(cy)
    u = np.arange(w, dtype=np.float64)[None, :]
    v = np.arange(h, dtype=np.float64)[:, None]
    x = (u - cx_val) * z / float(fx)
    y = -(v - cy_val) * z / float(fy)
    cam_z = -z
    return np.stack([x, y, cam_z], axis=-1)


def _sobel_3x3(field: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Compute Sobel (df/du, df/dv) scaled by 1/8 so unit ramp f(u)=u has df/du == 1.0."""
    p = np.pad(field, ((1, 1), (1, 1)), mode="edge")
    df_du = (
        (p[:-2, 2:] + 2.0 * p[1:-1, 2:] + p[2:, 2:])
        - (p[:-2, :-2] + 2.0 * p[1:-1, :-2] + p[2:, :-2])
    ) / 8.0
    df_dv = (
        (p[2:, :-2] + 2.0 * p[2:, 1:-1] + p[2:, 2:])
        - (p[:-2, :-2] + 2.0 * p[:-2, 1:-1] + p[:-2, 2:])
    ) / 8.0
    return df_du, df_dv


def normals_from_depth(
    depth_m: np.ndarray,
    fx: float,
    fy: float,
    cx: float | None = None,
    cy: float | None = None,
    *,
    rel_grad_threshold: float = 0.08,
) -> tuple[np.ndarray, np.ndarray]:
    """Derive camera-space surface normals (+x right, +y up, +z toward viewer) via Sobel gradients."""
    clean_z, valid = filter_depth_discontinuities(depth_m, rel_grad_threshold=rel_grad_threshold)
    # Require full 3x3 valid stencil for clean Sobel gradients
    stencil_valid = valid.copy()
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dy == 0 and dx == 0:
                continue
            s = np.roll(valid, shift=(dy, dx), axis=(0, 1))
            if dy == -1:
                s[-1, :] = False
            elif dy == 1:
                s[0, :] = False
            if dx == -1:
                s[:, -1] = False
            elif dx == 1:
                s[:, 0] = False
            stencil_valid &= s

    filled = np.where(valid, clean_z, 0.0)
    pts = backproject_pinhole(filled, fx=fx, fy=fy, cx=cx, cy=cy)
    dpx_du, dpx_dv = _sobel_3x3(pts[..., 0])
    dpy_du, dpy_dv = _sobel_3x3(pts[..., 1])
    dpz_du, dpz_dv = _sobel_3x3(pts[..., 2])

    dp_du = np.stack([dpx_du, dpy_du, dpz_du], axis=-1)
    dp_dv = np.stack([dpx_dv, dpy_dv, dpz_dv], axis=-1)
    # In (+x right, +y up, +z toward viewer), dP/dv points down (-y) and dP/du points right (+x).
    # Their cross product dP/dv x dP/du points toward +z (toward viewer).
    raw_n = np.cross(dp_dv, dp_du)
    norms = np.linalg.norm(raw_n, axis=-1, keepdims=True)
    unit_n = np.where(norms > 1e-10, raw_n / np.maximum(norms, 1e-10), 0.0)
    unit_n[~stencil_valid] = 0.0
    stencil_valid &= norms[..., 0] > 1e-10
    return unit_n, stencil_valid


def check_depth_normal_consistency(
    depth_m: np.ndarray,
    normal_map: np.ndarray,
    fx: float,
    fy: float,
    *,
    cx: float | None = None,
    cy: float | None = None,
    valid_mask: np.ndarray | None = None,
    rel_grad_threshold: float = 0.08,
    max_mean_angle_deg: float = 20.0,
) -> dict[str, float | bool | int]:
    """Compare NB3-decoded camera-space normals against Sobel depth-derived normals."""
    depth_normals, depth_valid = normals_from_depth(
        depth_m, fx=fx, fy=fy, cx=cx, cy=cy, rel_grad_threshold=rel_grad_threshold
    )
    n_norms = np.linalg.norm(normal_map, axis=-1)
    mask = depth_valid & (n_norms > 1e-6)
    if valid_mask is not None:
        mask &= np.asarray(valid_mask, dtype=bool)
    count = int(np.count_nonzero(mask))
    if count == 0:
        return {
            "consistent": False,
            "sample_count": 0,
            "mean_cosine": 0.0,
            "mean_angle_deg": 180.0,
            "p95_angle_deg": 180.0,
            "flipped_ratio": 1.0,
        }
    n_unit = normal_map[mask] / n_norms[mask, None]
    d_unit = depth_normals[mask]
    dots = np.clip(np.sum(n_unit * d_unit, axis=-1), -1.0, 1.0)
    angles = np.degrees(np.arccos(dots))
    mean_cos = float(np.mean(dots))
    mean_ang = float(np.mean(angles))
    p95_ang = float(np.percentile(angles, 95))
    flipped = float(np.mean(dots < 0.0))
    return {
        "consistent": bool(mean_ang <= max_mean_angle_deg and flipped < 0.05),
        "sample_count": count,
        "mean_cosine": round(mean_cos, 6),
        "mean_angle_deg": round(mean_ang, 4),
        "p95_angle_deg": round(p95_ang, 4),
        "flipped_ratio": round(flipped, 6),
    }


# ---------------------------------------------------------------------------
# NB3 Perception Prompt Builders (RGB Legends, Occlusion/Glass Rules, Multi-Pass)
# ---------------------------------------------------------------------------

CAMERA_SPACE_NORMAL_CONTRACT = (
    "Camera-space surface normals using exact axis convention: +X right, +Y up, +Z toward viewer. "
    "Encode every opaque surface normal (nx, ny, nz) as R=(1-nx)/2*255, G=(1+ny)/2*255, B=(1+nz)/2*255 "
    "(so front-facing flat surfaces read ~128,128,255, +X right reads ~0,128,128, +Y up reads ~128,255,128). "
    "Render background outside all silhouettes as pure black (#000000)."
)

OCCLUSION_TRANSPARENT_REFLECTIVE_RULES = (
    "Occlusion, transparent, and reflective surface rules: "
    "(1) For transparent glass cockpit domes or goggle lenses, render the front outer glass shell in the reflection/glass pass "
    "and separately preserve the occluded interior pilot silhouette without blending background sky colors into the solid mask; "
    "(2) For brushed copper, steel armor, and cast ceramic specular highlights, encode true underlying geometric surface normals "
    "and flat part-ID colors — NEVER bake specular glare, rim light, or cast shadows into the normal or segmentation maps; "
    "(3) Mark self-occluded interior crevices cleanly as pure black (#000000) gaps rather than smudged gradients."
)

ANTI_DRIFT_GUARDRAILS = (
    "Strict flat-fill discipline: output ONLY solid unshaded flat RGB colors from the legend with ZERO gradients, "
    "ZERO texture grain, ZERO halftone, ZERO drop shadows, and ZERO text labels. Use crisp unfeathered edges "
    "so downstream chromatic clustering recovers exact per-part masks cleanly across multi-seed refinement."
)


def format_rgb_legend(legend: Mapping[str, RGBTuple | str]) -> str:
    parts: list[str] = ["Background=#000000 (pure black)"]
    for name, color in legend.items():
        hx = rgb_to_hex(hex_to_rgb(color) if isinstance(color, str) else color)
        parts.append(f"{name}={hx}")
    return "; ".join(parts)


def build_segmentation_prompt(
    subject: str,
    legend: Mapping[str, RGBTuple | str],
    *,
    mode: str = "part_id",
    include_occlusion_rules: bool = True,
) -> str:
    """Build an NB3 2D segmentation / part-ID / semantic-motion prompt with explicit RGB legend."""
    legend_str = format_rgb_legend(legend)
    mode_desc = {
        "part_id": "isolated 2D part-ID segmentation mask decomposing functional hardware components",
        "semantic_motion": "semantic motion-rigging mask separating rigid articulated plates from soft deformable zones",
        "visual_qa": "open-ended 2D visual QA segmentation map separating foreground silhouettes, telegraphs, and background",
    }.get(mode, "2D segmentation mask")
    clauses = [
        f"Generate a pixel-aligned {mode_desc} for {subject} matching the input view's exact silhouette, proportions, and camera angle.",
        f"Exact RGB color legend (MANDATORY, no substitutions): {legend_str}.",
        ANTI_DRIFT_GUARDRAILS,
    ]
    if include_occlusion_rules:
        clauses.append(OCCLUSION_TRANSPARENT_REFLECTIVE_RULES)
    return " ".join(clauses)


def build_depth_normal_prompt(
    subject: str,
    near_m: float,
    far_m: float,
    *,
    pass_kind: str = "normal",
) -> str:
    """Build an NB3 pixel-aligned camera-space normal or linear metric depth prompt."""
    if pass_kind == "normal":
        return " ".join(
            [
                f"Generate a pixel-aligned camera-space surface normal map for {subject} preserving exact silhouette and geometry.",
                CAMERA_SPACE_NORMAL_CONTRACT,
                OCCLUSION_TRANSPARENT_REFLECTIVE_RULES,
                "No text, no borders, no shading textures.",
            ]
        )
    if pass_kind == "depth":
        return " ".join(
            [
                f"Generate a pixel-aligned linear metric grayscale depth map for {subject} preserving exact silhouette and geometry.",
                f"Encode metric camera distance linearly over [{near_m:.2f} m, {far_m:.2f} m]: "
                "nearest surface white (#FFFFFF), farthest range dark gray, and out-of-silhouette background pure black (#000000).",
                "Keep object silhouettes razor-sharp without feathered halos or anti-aliased edge bleed ('flying pixels').",
                OCCLUSION_TRANSPARENT_REFLECTIVE_RULES,
                "No text, no borders, no perspective grid overlays.",
            ]
        )
    raise ValueError(f"pass_kind must be 'normal' or 'depth', got {pass_kind!r}")


def build_single_pass_decomposition_prompt(
    subject: str,
    part_legend: Mapping[str, RGBTuple | str],
    near_m: float,
    far_m: float,
) -> str:
    """Build a 2x2 single-pass cutout/depth/normal/semantic-motion decomposition sheet prompt."""
    legend_str = format_rgb_legend(part_legend)
    return " ".join(
        [
            f"Generate a 2x2 pixel-aligned decomposition sheet for {subject} preserving identical silhouette and framing across all four quadrants:",
            "Top-Left = clean isolated flat-lit cutout on pure black (#000000);",
            f"Top-Right = linear metric depth map over [{near_m:.2f} m, {far_m:.2f} m] (white=near, dark=far, #000000 background);",
            f"Bottom-Left = {CAMERA_SPACE_NORMAL_CONTRACT}",
            f"Bottom-Right = semantic part-ID and motion mask using exact RGB legend: {legend_str}.",
            OCCLUSION_TRANSPARENT_REFLECTIVE_RULES,
            ANTI_DRIFT_GUARDRAILS,
        ]
    )


def build_relight_prompt(
    subject: str,
    lighting_brief: str,
    *,
    preserve_geometry: bool = True,
) -> str:
    """Build a depth+normal-guided relighting/contrast study prompt for W1/W2/W3 lookdev."""
    clauses = [
        f"Relight {subject} using the pixel-aligned depth and camera-space normal structure.",
        lighting_brief.strip(),
    ]
    if preserve_geometry:
        clauses.append(
            "Preserve exact camera angle, landmarks, and structural silhouettes without inventing extra limbs or props."
        )
    clauses.append(
        "Strict color law: reserve HAZARD red-orange (#FF5A3C) for enemy telegraphs and forbid Foreman purple (hue 300-330) in terrain/sky."
    )
    return " ".join(clauses)


def load_rgb_image(path: str | Path) -> np.ndarray:
    """Load an image file as an (H, W, 3) uint8 NumPy array."""
    with Image.open(path) as im:
        return np.asarray(im.convert("RGB"), dtype=np.uint8)
