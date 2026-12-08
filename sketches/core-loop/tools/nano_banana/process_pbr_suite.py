#!/usr/bin/env python3
"""Post-process Nano Banana 3 raw PNGs into mathematically seamless 1024x1024 PBR maps.

Produces:
- Seamless albedo textures in sketches/core-loop/assets/textures/ (.webp) and
  sketches/core-loop/assets/textures/craft/ (.png)
- Seamless tangent-space normal maps (OpenGL +Y up) in sketches/core-loop/assets/textures/pbr/
- Calibrated roughness maps in sketches/core-loop/assets/textures/pbr/
- Registry fragment sketches/core-loop/assets/registry.d/nano_banana_pbr.json

Run with a Python that has Pillow + NumPy (e.g. ~/.local/share/hy3d-venv/bin/python):
    ~/.local/share/hy3d-venv/bin/python sketches/core-loop/tools/nano_banana/process_pbr_suite.py \
        --raw-dir <dir> --sketch sketches/core-loop
"""
from __future__ import annotations

import argparse
import colorsys
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

SIZE = 1024

SPECS = [
    {
        "id": "rusted-salvaged-plate",
        "out": "assets/textures/rusted-salvaged-plate.webp",
        "format": "WEBP",
        "normal": "assets/textures/pbr/nb3_rusted_salvaged_plate_normal.png",
        "roughness": "assets/textures/pbr/nb3_rusted_salvaged_plate_roughness.png",
        "normal_strength": 2.6,
        "rough_range": (0.44, 0.92),
        "target_luma": 0.72,
        "contrast": 1.12,
        "existing": True,
    },
    {
        "id": "rusted-salvaged-plate-worn",
        "out": "assets/textures/rusted-salvaged-plate-worn.webp",
        "format": "WEBP",
        "normal": "assets/textures/pbr/nb3_rusted_salvaged_plate_worn_normal.png",
        "roughness": "assets/textures/pbr/nb3_rusted_salvaged_plate_worn_roughness.png",
        "normal_strength": 2.9,
        "rough_range": (0.42, 0.95),
        "target_luma": 0.68,
        "contrast": 1.16,
        "existing": True,
    },
    {
        "id": "riveted-gyro-metal",
        "out": "assets/textures/riveted-gyro-metal.webp",
        "format": "WEBP",
        "normal": "assets/textures/pbr/nb3_riveted_gyro_metal_normal.png",
        "roughness": "assets/textures/pbr/nb3_riveted_gyro_metal_roughness.png",
        "normal_strength": 2.8,
        "rough_range": (0.28, 0.88),
        "target_luma": 0.68,
        "contrast": 1.15,
        "existing": True,
    },
    {
        "id": "ancient-enamel-ceramic",
        "out": "assets/textures/ancient-enamel-ceramic.webp",
        "format": "WEBP",
        "normal": "assets/textures/pbr/nb3_ancient_enamel_ceramic_normal.png",
        "roughness": "assets/textures/pbr/nb3_ancient_enamel_ceramic_roughness.png",
        "normal_strength": 2.3,
        "rough_range": (0.38, 0.90),
        "target_luma": 0.78,
        "contrast": 1.12,
        "existing": False,
        "loader": "src/presentation/hero_assets.gd (ancient_enamel)",
    },
    {
        "id": "pilot-illustrated-fabric",
        "out": "assets/textures/pilot-illustrated-fabric.webp",
        "format": "WEBP",
        "normal": "assets/textures/pbr/nb3_pilot_illustrated_fabric_normal.png",
        "roughness": None,
        "normal_strength": 1.5,
        "rough_range": (0.72, 0.94),
        "target_luma": 0.88,
        "contrast": 1.08,
        "existing": False,
        "loader": "src/presentation/hero_assets.gd (pilot)",
    },
    {
        "id": "workshop-enamel-painted",
        "out": "assets/textures/workshop-enamel-painted.webp",
        "format": "WEBP",
        "normal": "assets/textures/pbr/nb3_workshop_enamel_painted_normal.png",
        "roughness": "assets/textures/pbr/nb3_workshop_enamel_painted_roughness.png",
        "normal_strength": 2.1,
        "rough_range": (0.50, 0.90),
        "target_luma": 0.84,
        "contrast": 1.12,
        "existing": False,
        "loader": "assets/materials/dig_mechanical/enamel.tres (Camp Hub and Dig enamel)",
    },
    {
        "id": "sandstone-strata",
        "out": "assets/textures/sandstone-strata.webp",
        "format": "WEBP",
        "normal": "assets/textures/pbr/nb3_sandstone_strata_normal.png",
        "roughness": None,
        "normal_strength": 2.5,
        "rough_range": (0.80, 0.98),
        "target_luma": None,
        "contrast": 1.14,
        "existing": True,
    },
    {
        "id": "packed-sand-floor",
        "out": "assets/textures/packed-sand-floor.webp",
        "format": "WEBP",
        "normal": "assets/textures/pbr/nb3_packed_sand_floor_normal.png",
        "roughness": None,
        "normal_strength": 1.7,
        "rough_range": (0.84, 0.98),
        "target_luma": None,
        "contrast": 1.08,
        "sand_band": True,
        "existing": True,
    },
    {
        "id": "wet-spill-stone",
        "out": "assets/textures/wet-spill-stone.webp",
        "format": "WEBP",
        "normal": "assets/textures/pbr/nb3_wet_spill_stone_normal.png",
        "roughness": None,
        "normal_strength": 2.4,
        "rough_range": (0.68, 0.96),
        "target_luma": None,
        "contrast": 1.14,
        "existing": True,
    },
    {
        "id": "craft_oxidized_iron_detail",
        "out": "assets/textures/craft/oxidized_iron_detail.png",
        "format": "PNG",
        "normal": None,
        "roughness": None,
        "normal_strength": 0.0,
        "rough_range": (0.4, 0.9),
        "target_luma": None,
        "contrast": 1.14,
        "existing": True,
    },
    {
        "id": "craft_scorched_concrete_detail",
        "out": "assets/textures/craft/scorched_concrete_detail.png",
        "format": "PNG",
        "normal": None,
        "roughness": None,
        "normal_strength": 0.0,
        "rough_range": (0.7, 0.95),
        "target_luma": None,
        "contrast": 1.14,
        "existing": True,
    },
    {
        "id": "craft_combat_floor_apron_detail",
        "out": "assets/textures/craft/combat_floor_apron_detail.png",
        "format": "PNG",
        "normal": None,
        "roughness": None,
        "normal_strength": 0.0,
        "rough_range": (0.6, 0.92),
        "target_luma": None,
        "contrast": 1.06,
        "existing": True,
    },
]


def make_seamless(arr: np.ndarray, border_frac: float = 0.16) -> np.ndarray:
    """Enforce zero-seam periodic wrap-around using a smooth 2D cosine diamond blend
    with an offset half-tile copy (preserves sharp brushstrokes in the interior while
    eliminating any edge jump across the tile boundary)."""
    h, w = arr.shape[:2]
    # First equalize very-low-frequency lighting drift across edges using periodic mean removal.
    blur_img = Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(radius=w // 8)
    )
    low = np.asarray(blur_img, dtype=np.float32) / 255.0
    mean_col = low.mean(axis=(0, 1), keepdims=True)
    # Remove gentle global illumination gradient (55% strength so painterly macro variation survives).
    leveled = np.clip(arr - (low - mean_col) * 0.55, 0.0, 1.0)

    shifted = np.roll(np.roll(leveled, h // 2, axis=0), w // 2, axis=1)
    y = np.linspace(-1.0, 1.0, h, dtype=np.float32)[:, None]
    x = np.linspace(-1.0, 1.0, w, dtype=np.float32)[None, :]
    # Distance to nearest border in [0, 1] (0 at edge, 1 at center).
    dx = 1.0 - np.abs(x)
    dy = 1.0 - np.abs(y)
    dist = np.minimum(dx, dy)
    # Smooth cosine ramp over border_frac from tile edge.
    t = np.clip(dist / max(border_frac, 1e-4), 0.0, 1.0)
    weight = 0.5 - 0.5 * np.cos(math.pi * t)
    weight = weight[..., None]
    out = leveled * weight + shifted * (1.0 - weight)
    return np.clip(out, 0.0, 1.0)


def apply_contrast_and_luma(arr: np.ndarray, contrast: float, target_luma: float | None) -> np.ndarray:
    mean = arr.mean(axis=(0, 1), keepdims=True)
    out = np.clip((arr - mean) * contrast + mean, 0.0, 1.0)
    if target_luma is not None:
        cur_luma = float(np.mean(out[..., 0] * 0.299 + out[..., 1] * 0.587 + out[..., 2] * 0.114))
        if cur_luma > 0.05:
            scale = target_luma / cur_luma
            out = np.clip(out * scale, 0.0, 1.0)
    return out


def enforce_sand_band(arr: np.ndarray) -> tuple[np.ndarray, tuple[float, float, float]]:
    """Keep packed-sand-floor mean HSV cleanly inside material_slots_test.gd's sand band:
    h in (0.07, 0.14), s in (0.30, 0.65)."""
    mean_rgb = arr.mean(axis=(0, 1))
    h, s, v = colorsys.rgb_to_hsv(float(mean_rgb[0]), float(mean_rgb[1]), float(mean_rgb[2]))
    target_h = min(max(h, 0.092), 0.118)
    target_s = min(max(s, 0.38), 0.54)
    target_v = min(max(v, 0.62), 0.80)
    tr, tg, tb = colorsys.hsv_to_rgb(target_h, target_s, target_v)
    gain = np.array([tr, tg, tb], dtype=np.float32) / np.maximum(mean_rgb, 0.05)
    out = np.clip(arr * gain[None, None, :], 0.0, 1.0)
    # Re-check mean HSV after clamping.
    m2 = out.mean(axis=(0, 1))
    hsv2 = colorsys.rgb_to_hsv(float(m2[0]), float(m2[1]), float(m2[2]))
    return out, hsv2


def derive_normal_map(arr: np.ndarray, strength: float) -> Image.Image:
    """Multi-scale wrap-around Scharr tangent-space normal map (OpenGL +Y up)."""
    luma = (arr[..., 0] * 0.299 + arr[..., 1] * 0.587 + arr[..., 2] * 0.114).astype(np.float32)

    def scharr(field: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        tl = np.roll(np.roll(field, 1, axis=0), 1, axis=1)
        tc = np.roll(field, 1, axis=0)
        tr = np.roll(np.roll(field, 1, axis=0), -1, axis=1)
        ml = np.roll(field, 1, axis=1)
        mr = np.roll(field, -1, axis=1)
        bl = np.roll(np.roll(field, -1, axis=0), 1, axis=1)
        bc = np.roll(field, -1, axis=0)
        br = np.roll(np.roll(field, -1, axis=0), -1, axis=1)
        gx = (3.0 * tr + 10.0 * mr + 3.0 * br - 3.0 * tl - 10.0 * ml - 3.0 * bl) / 32.0
        gy = (3.0 * bl + 10.0 * bc + 3.0 * br - 3.0 * tl - 10.0 * tc - 3.0 * tr) / 32.0
        return gx, gy

    # Fine pass (pixel-sharp ink grooves & brush ridges) + medium pass (panel bevels & rock shelves).
    gx_fine, gy_fine = scharr(luma)
    med_img = Image.fromarray(np.clip(luma * 255.0, 0, 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(radius=2.2)
    )
    med = np.asarray(med_img, dtype=np.float32) / 255.0
    gx_med, gy_med = scharr(med)

    gx = (gx_fine * 0.55 + gx_med * 0.85) * strength
    gy = (gy_fine * 0.55 + gy_med * 0.85) * strength

    nx = -gx
    ny = gy  # OpenGL normal convention (+Y up in Godot)
    nz = np.ones_like(nx)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nx = nx * inv_len * 0.5 + 0.5
    ny = ny * inv_len * 0.5 + 0.5
    nz = nz * inv_len * 0.5 + 0.5
    rgb = np.stack([nx, ny, nz], axis=-1)
    return Image.fromarray(np.clip(rgb * 255.0, 0, 255).astype(np.uint8), mode="RGB")


def derive_roughness_map(arr: np.ndarray, rough_range: tuple[float, float]) -> Image.Image:
    """Darker inked crevices/rust become matte (hi roughness); bright scraped ridges/bevels
    become satin/glossy (lo roughness)."""
    luma = (arr[..., 0] * 0.299 + arr[..., 1] * 0.587 + arr[..., 2] * 0.114).astype(np.float32)
    p10 = float(np.percentile(luma, 10))
    p90 = float(np.percentile(luma, 90))
    span = max(p90 - p10, 0.08)
    norm = np.clip((luma - p10) / span, 0.0, 1.0)
    lo, hi = rough_range
    # Invert so low luma (crevices/grime) -> hi roughness, high luma (highlights/metal) -> lo roughness.
    rough = hi - norm * (hi - lo)
    return Image.fromarray(np.clip(rough * 255.0, 0, 255).astype(np.uint8), mode="L")


def seam_delta(arr: np.ndarray) -> float:
    """Mean absolute RGB difference across wrap-around horizontal & vertical tile borders."""
    h_diff = np.abs(arr[0] - arr[-1]).mean()
    v_diff = np.abs(arr[:, 0] - arr[:, -1]).mean()
    return float(max(h_diff, v_diff))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw-dir", required=True)
    ap.add_argument("--sketch", default="sketches/core-loop")
    args = ap.parse_args()

    raw_dir = Path(args.raw_dir)
    sketch = Path(args.sketch)
    reg_entries = []

    for spec in SPECS:
        tid = spec["id"]
        src = raw_dir / f"{tid}.png"
        if not src.exists():
            raise SystemExit(f"Missing raw texture: {src}")

        img = Image.open(src).convert("RGB").resize((SIZE, SIZE), Image.Resampling.LANCZOS)
        arr = np.asarray(img, dtype=np.float32) / 255.0
        arr = make_seamless(arr, border_frac=0.16)
        arr = apply_contrast_and_luma(arr, spec["contrast"], spec["target_luma"])
        extra_note = ""
        if spec.get("sand_band"):
            arr, hsv = enforce_sand_band(arr)
            extra_note = f" sand_hsv=({hsv[0]:.3f},{hsv[1]:.3f},{hsv[2]:.3f})"

        out_path = sketch / spec["out"]
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_img = Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8), mode="RGB")
        if spec["format"] == "WEBP":
            out_img.save(out_path, format="WEBP", quality=92, method=6)
        else:
            out_img.save(out_path, format="PNG", optimize=True)

        if not spec["existing"]:
            reg_entries.append({
                "id": out_path.name,
                "path": "res://" + spec["out"],
                "class": "texture",
                "ships": True,
                "loader": spec["loader"],
                "provenance": {
                    "recipe": "tools/nano_banana/generate_pbr_suite.py + process_pbr_suite.py",
                    "model": "gemini-nano-banana-3",
                },
            })

        norm_path_rel = spec.get("normal")
        if norm_path_rel:
            norm_path = sketch / norm_path_rel
            norm_path.parent.mkdir(parents=True, exist_ok=True)
            derive_normal_map(arr, spec["normal_strength"]).save(norm_path, format="PNG", optimize=True)
            reg_entries.append({
                "id": norm_path.name,
                "path": "res://" + norm_path_rel,
                "class": "texture",
                "ships": True,
                "loader": "src/core/palette.gd look_normal()",
                "provenance": {
                    "recipe": "tools/nano_banana/process_pbr_suite.py (derived from gemini-nano-banana-3 albedo)",
                    "model": "gemini-nano-banana-3",
                },
            })

        rough_path_rel = spec.get("roughness")
        if rough_path_rel:
            rough_path = sketch / rough_path_rel
            rough_path.parent.mkdir(parents=True, exist_ok=True)
            derive_roughness_map(arr, spec["rough_range"]).save(rough_path, format="PNG", optimize=True)
            reg_entries.append({
                "id": rough_path.name,
                "path": "res://" + rough_path_rel,
                "class": "texture",
                "ships": True,
                "loader": "src/core/palette.gd look_roughness()",
                "provenance": {
                    "recipe": "tools/nano_banana/process_pbr_suite.py (derived from gemini-nano-banana-3 albedo)",
                    "model": "gemini-nano-banana-3",
                },
            })

        print(f"PROCESSED {tid:32s} seam={seam_delta(arr):.4f}{extra_note}")

    reg_path = sketch / "assets/registry.d/nano_banana_pbr.json"
    reg_path.write_text(json.dumps({"assets": reg_entries}, indent=1) + "\n")
    print(f"WROTE {reg_path} ({len(reg_entries)} new textures)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
