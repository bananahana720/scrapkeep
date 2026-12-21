"""Generate seamless tileable 1024x1024 World 1 PBR texture sets in Blender.

Writes albedo, tangent-space normal, and roughness PNGs to:
  sketches/core-loop/assets/textures/pbr/w1_{brick,window_glass,teal_paint}_{albedo,normal,roughness}.png

Deterministic, CPU-only, 2-thread friendly, zero downloads or paid services.
Uses exact periodic value/fBm noise mapped on the unit torus and Blender's image writer,
matching the grounded weathered look of nb3_w1_dam_concrete and nb3_w1_sluice_iron.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/powerhouse_pbr_bake.py
"""
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(SKETCH, "assets", "textures", "pbr")
SIZE = 1024


def hash2(ix, iy, seed):
    n = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + int(seed) * 2147483647) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n = n ^ (n >> 16)
    return n.astype(np.float32) / 4294967296.0


def tile_noise(u, v, px, py, seed):
    """Exact periodic value noise with integer periods (px, py) on [0, 1)^2."""
    x = u * px
    y = v * py
    ix0 = np.floor(x).astype(np.int64)
    iy0 = np.floor(y).astype(np.int64)
    fx = x - ix0
    fy = y - iy0
    sx = fx * fx * (3.0 - 2.0 * fx)
    sy = fy * fy * (3.0 - 2.0 * fy)
    ix0m = np.mod(ix0, px)
    iy0m = np.mod(iy0, py)
    ix1m = np.mod(ix0 + 1, px)
    iy1m = np.mod(iy0 + 1, py)
    c00 = hash2(ix0m, iy0m, seed)
    c10 = hash2(ix1m, iy0m, seed)
    c01 = hash2(ix0m, iy1m, seed)
    c11 = hash2(ix1m, iy1m, seed)
    return (c00 * (1.0 - sx) + c10 * sx) * (1.0 - sy) + (c01 * (1.0 - sx) + c11 * sx) * sy


def tile_fbm(u, v, base_px, base_py, octaves, seed, gain=0.5):
    val = np.zeros_like(u, dtype=np.float32)
    amp = 1.0
    norm = 0.0
    px, py = base_px, base_py
    for i in range(octaves):
        val += tile_noise(u, v, px, py, seed + i * 31) * amp
        norm += amp
        amp *= gain
        px *= 2
        py *= 2
    return val / max(norm, 1e-6)


def smoothstep(edge0, edge1, x):
    t = np.clip((x - edge0) / np.maximum(edge1 - edge0, 1e-6), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def height_to_normal(height, strength):
    """Wrap-around Sobel normal map (OpenGL +Y up, Godot hint_normal ready)."""
    h = height.astype(np.float32)
    tl = np.roll(np.roll(h, 1, axis=0), 1, axis=1)
    tc = np.roll(h, 1, axis=0)
    tr = np.roll(np.roll(h, 1, axis=0), -1, axis=1)
    ml = np.roll(h, 1, axis=1)
    mr = np.roll(h, -1, axis=1)
    bl = np.roll(np.roll(h, -1, axis=0), 1, axis=1)
    bc = np.roll(h, -1, axis=0)
    br = np.roll(np.roll(h, -1, axis=0), -1, axis=1)
    # Row 0 is bottom (v=0) when saved via Blender image.pixels, so +Y points toward higher row index.
    dx = (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl)
    dy = (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr)
    nx = -dx * strength
    ny = -dy * strength
    nz = np.ones_like(h)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    rgb = np.stack([(nx * inv) * 0.5 + 0.5, (ny * inv) * 0.5 + 0.5, (nz * inv) * 0.5 + 0.5], axis=-1)
    return np.clip(rgb, 0.0, 1.0)


def linear_to_srgb(x):
    x = np.clip(x, 0.0, 1.0)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1.0 / 2.4) - 0.055)


def save_png(path, rgb, colorspace="sRGB"):
    h, w = rgb.shape[:2]
    if rgb.ndim == 2:
        rgb = np.stack([rgb, rgb, rgb], axis=-1)
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(rgb, 0.0, 1.0)
    img = bpy.data.images.new(os.path.basename(path), width=w, height=h, alpha=False, float_buffer=False)
    img.colorspace_settings.name = colorspace
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    scene = bpy.context.scene
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "8"
    img.save_render(path, scene=scene) if colorspace == "sRGB" else img.save()
    bpy.data.images.remove(img)


def save_raw_png(path, rgb):
    """Save exact 0..1 values directly without color transform."""
    h, w = rgb.shape[:2]
    if rgb.ndim == 2:
        rgb = np.stack([rgb, rgb, rgb], axis=-1)
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(rgb, 0.0, 1.0)
    img = bpy.data.images.new(os.path.basename(path), width=w, height=h, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def bake_brick(u, v):
    """Running-bond industrial powerhouse brick: recessed sandy mortar, chipped edges, soot & efflorescence."""
    cols = 8
    rows = 24
    # Warp slightly so hand-laid courses aren't ruler-sterile.
    warp_u = (tile_fbm(u, v, 8, 8, 3, 101) - 0.5) * 0.004
    warp_v = (tile_fbm(u, v, 8, 8, 3, 137) - 0.5) * 0.003
    uw = np.mod(u + warp_u, 1.0)
    vw = np.mod(v + warp_v, 1.0)

    ry = vw * rows
    row_i = np.floor(ry).astype(np.int64) % rows
    fv = ry - np.floor(ry)

    # Running bond + subtle per-course offset jitter
    row_shift = (row_i % 2).astype(np.float32) * 0.5
    # Occasional English-bond header course every 6th course for real powerhouse masonry character!
    is_header_course = (row_i % 6) == 3
    cols_eff = np.where(is_header_course, cols * 2, cols).astype(np.float32)
    rx = uw * cols_eff + row_shift
    col_i = np.floor(rx).astype(np.int64) % cols_eff.astype(np.int64)
    fu = rx - np.floor(rx)

    # Deterministic per-brick variation
    b_rand = hash2(col_i, row_i, 211)
    b_rand2 = hash2(col_i, row_i, 307)
    b_rand3 = hash2(col_i, row_i, 419)

    # Mortar thickness (slightly wider on vertical head joints, ragged via noise)
    edge_chip = (tile_fbm(u, v, 32, 32, 4, 503) - 0.5) * 0.055
    mw_u = np.where(is_header_course, 0.068, 0.036)
    mw_v = 0.095
    du = np.minimum(fu, 1.0 - fu)
    dv = np.minimum(fv, 1.0 - fv)
    # Chamfered brick edge profile
    mask_u = smoothstep(mw_u - 0.015, mw_u + 0.032, du + edge_chip * 0.45)
    mask_v = smoothstep(mw_v - 0.025, mw_v + 0.055, dv + edge_chip)
    brick_mask = mask_u * mask_v

    # Corner spalling / small chipped corners
    corner_d = np.sqrt(np.maximum(0.0, 0.14 - du) ** 2 + np.maximum(0.0, 0.22 - dv) ** 2)
    chip_n = tile_fbm(u, v, 24, 24, 3, 613)
    spall = smoothstep(0.05, 0.14, corner_d * 1.4 + chip_n * 0.09)
    brick_mask = brick_mask * (1.0 - 0.35 * (b_rand3 > 0.78).astype(np.float32) * spall)

    # Surface grain + pitting + crisp spall specks
    coarse = tile_fbm(u, v, 12, 12, 4, 709)
    med = tile_fbm(u, v, 24, 24, 4, 761)
    fine = tile_fbm(u, v, 64, 64, 3, 811)
    pit = smoothstep(0.66, 0.80, tile_fbm(u, v, 48, 48, 3, 853))
    streaks = tile_fbm(u, v, 18, 3, 4, 907)
    efflor = smoothstep(0.64, 0.84, tile_fbm(u, v, 6, 6, 4, 991)) * smoothstep(0.32, 0.80, streaks)

    # Sunlit mid-tone brick palette so vertex colors (flood line, weathering) multiply cleanly without crushing dark.
    c_oxide = np.array([0.66, 0.42, 0.34], dtype=np.float32)
    c_clay = np.array([0.78, 0.56, 0.44], dtype=np.float32)
    c_buff = np.array([0.74, 0.63, 0.52], dtype=np.float32)
    c_clinker = np.array([0.40, 0.32, 0.29], dtype=np.float32)
    brick_base = (
        c_oxide[None, None, :] * (1.0 - b_rand[..., None])
        + c_clay[None, None, :] * b_rand[..., None]
    )
    buff_mix = smoothstep(0.62, 0.85, b_rand3)[..., None] * 0.45
    brick_base = brick_base * (1.0 - buff_mix) + c_buff[None, None, :] * buff_mix
    clinker_mix = smoothstep(0.78, 0.94, b_rand2)[..., None] * 0.68
    brick_col = brick_base * (1.0 - clinker_mix) + c_clinker[None, None, :] * clinker_mix
    brick_col *= (0.84 + coarse[..., None] * 0.24 + (med[..., None] - 0.5) * 0.14 + (fine[..., None] - 0.5) * 0.16)
    # Dark firing pits and subtle sunlit upper-edge highlight per brick
    brick_col *= (1.0 - pit[..., None] * 0.18)
    edge_hi = smoothstep(0.55, 0.92, fv) * smoothstep(0.10, 0.45, brick_mask) * 0.08
    brick_col += edge_hi[..., None]

    # Rainwater mineral drips running down brick courses
    soot_mask = smoothstep(0.52, 0.82, streaks)[..., None] * 0.22
    brick_col *= (1.0 - soot_mask)
    # Pale lime efflorescence blooms
    brick_col = brick_col * (1.0 - efflor[..., None] * 0.38) + np.array([0.86, 0.83, 0.77])[None, None, :] * (efflor[..., None] * 0.38)

    # Recessed pale sandy mortar (matches nb3_w1_dam_concrete tone)
    mortar_base = np.array([0.66, 0.63, 0.56], dtype=np.float32)
    mortar_col = mortar_base[None, None, :] * (0.76 + coarse[..., None] * 0.26 + fine[..., None] * 0.18)
    # Crisp dark crevice occlusion lip right along brick/mortar edge
    ao_lip = 0.58 + 0.42 * smoothstep(0.08, 0.58, brick_mask)

    albedo = mortar_col * (1.0 - brick_mask[..., None]) + brick_col * brick_mask[..., None]
    albedo *= ao_lip[..., None]

    # Crisp height for normal baking: mortar set deeply back, each brick gently crowned + proud variation + pits
    brick_depth = 0.82 + b_rand * 0.18 + (coarse - 0.5) * 0.08 + (fine - 0.5) * 0.10 - pit * 0.12
    height = 0.14 * fine + brick_mask * brick_depth
    normal = height_to_normal(height, strength=4.8)

    # Roughness: chalky rough mortar (0.94), fired clay bricks (0.78..0.92), slight satin clinker
    r_brick = 0.78 + 0.13 * coarse + 0.05 * pit - 0.08 * clinker_mix[..., 0] + 0.05 * efflor
    r_mortar = 0.94 + 0.04 * fine
    rough = np.clip(r_mortar * (1.0 - brick_mask) + r_brick * brick_mask, 0.62, 0.98)
    return albedo, normal, rough


def bake_window_glass(u, v):
    """Industrial wired safety glass: subtle green-blue tint, diamond wire mesh, dusty edges, rain streaks."""
    # Seamless diamond wire grid (exact integer periods)
    nw = 16
    p1 = np.abs(np.mod((u + v) * nw, 1.0) - 0.5)
    p2 = np.abs(np.mod((u - v) * nw, 1.0) - 0.5)
    wire_d = np.minimum(p1, p2)
    wire = 1.0 - smoothstep(0.014, 0.030, wire_d)

    # Subtle grime, vertical water-drop mineral trails & dusty buildup
    streaks = tile_fbm(u, v, 16, 2, 4, 1103)
    grime = tile_fbm(u, v, 6, 6, 4, 1217)
    fine = tile_fbm(u, v, 32, 32, 3, 1301)

    # Occasional fine hairline scratch / diagonal craze lines
    s1 = np.abs(np.mod((u * 2.0 + v * 3.0) + grime * 0.22, 1.0) - 0.5)
    craze = (1.0 - smoothstep(0.002, 0.005, s1)) * smoothstep(0.70, 0.88, tile_fbm(u, v, 4, 4, 2, 1409))

    # Brighter cool industrial bottle-green / slate glass with dust veils
    glass_clean = np.array([0.52, 0.64, 0.66], dtype=np.float32)
    dust_col = np.array([0.66, 0.62, 0.54], dtype=np.float32)
    wire_col = np.array([0.22, 0.25, 0.26], dtype=np.float32)
    dust_mask = smoothstep(0.46, 0.86, grime * 0.58 + streaks * 0.52) * 0.55
    wire_cross = (1.0 - smoothstep(0.014, 0.028, p1)) * (1.0 - smoothstep(0.014, 0.028, p2))

    albedo = glass_clean[None, None, :] * (0.88 + 0.22 * (1.0 - streaks[..., None]))
    albedo = albedo * (1.0 - dust_mask[..., None]) + dust_col[None, None, :] * dust_mask[..., None]
    # Subtle wire mesh embedded inside glass + bright twist glint at crossings
    albedo = albedo * (1.0 - wire[..., None] * 0.52) + wire_col[None, None, :] * (wire[..., None] * 0.52)
    albedo += wire_cross[..., None] * 0.10
    # Frosted scratch line
    albedo = albedo * (1.0 - craze[..., None] * 0.55) + np.array([0.90, 0.93, 0.94])[None, None, :] * (craze[..., None] * 0.55)

    # Subtle wavy rolled-glass ripple + faint wire depression
    ripple = tile_fbm(u, v, 4, 4, 3, 1511) * 0.55 + tile_fbm(u, v, 10, 10, 2, 1607) * 0.25
    height = ripple * 0.22 + wire * 0.12 - craze * 0.18 + fine * dust_mask * 0.08
    normal = height_to_normal(height, strength=1.8)

    # Roughness: glossy clean glass (0.10..0.18), dusty mineral patches (0.48..0.68), scratched craze (0.72)
    rough = 0.11 + 0.10 * ripple + 0.48 * dust_mask + 0.16 * wire + 0.45 * craze
    rough = np.clip(rough, 0.08, 0.85)
    return albedo, normal, rough


def bake_teal_paint(u, v):
    """Weathered painted teal steel plates: crisp seams, small dome rivets, sharp chipped primer & rust drips."""
    cols = 2
    rows = 4
    ry = v * rows
    ri = np.floor(ry).astype(np.int64) % rows
    shift = (ri % 2).astype(np.float32) * 0.5
    rx = u * cols + shift
    ci = np.floor(rx).astype(np.int64) % cols
    fu = rx - np.floor(rx)
    fv = ry - np.floor(ry)

    p_rand = hash2(ci, ri, 2003)
    du = np.minimum(fu, 1.0 - fu)
    dv = np.minimum(fv, 1.0 - fv)

    # Crisp thin recessed plate seam matching nb3_w1_sluice_iron
    seam_u = smoothstep(0.004, 0.011, du)
    seam_v = smoothstep(0.008, 0.022, dv)
    plate_mask = seam_u * seam_v
    edge_band = 1.0 - smoothstep(0.012, 0.055, np.minimum(du * 1.6, dv))

    # Crisp small raised dome rivets set cleanly INSIDE the plate margin + rust drip map below each rivet
    rivet = np.zeros_like(u, dtype=np.float32)
    rivet_ao = np.zeros_like(u, dtype=np.float32)
    rivet_drip = np.zeros_like(u, dtype=np.float32)
    for ry_pos in (0.14, 0.86):
        for k in range(8):
            rx_pos = (k + 0.5) / 8.0
            dd = np.sqrt(((fu - rx_pos) * 2.0) ** 2 + (fv - ry_pos) ** 2)
            rivet = np.maximum(rivet, 1.0 - smoothstep(0.018, 0.032, dd))
            rivet_ao = np.maximum(rivet_ao, 1.0 - smoothstep(0.024, 0.050, dd))
            dx = np.abs((fu - rx_pos) * 2.0)
            below = smoothstep(0.0, 0.04, ry_pos - fv) * (1.0 - smoothstep(0.04, 0.42, ry_pos - fv))
            rivet_drip = np.maximum(rivet_drip, below * (1.0 - smoothstep(0.010, 0.036, dx)))
    for rx_pos in (0.048, 0.952):
        for ry_pos in (0.38, 0.62):
            dd = np.sqrt(((fu - rx_pos) * 2.0) ** 2 + (fv - ry_pos) ** 2)
            rivet = np.maximum(rivet, 1.0 - smoothstep(0.018, 0.032, dd))
            rivet_ao = np.maximum(rivet_ao, 1.0 - smoothstep(0.024, 0.050, dd))

    coarse = tile_fbm(u, v, 8, 8, 4, 2111)
    fine = tile_fbm(u, v, 48, 48, 3, 2207)
    scratch_n = tile_fbm(u, v, 32, 32, 3, 2269)
    drip_n = tile_fbm(u, v, 24, 4, 4, 2311)

    # Sharp-edged chipped enamel flaking (high frequency threshold for crisp painted-chip edges!)
    chip_n = tile_fbm(u, v, 14, 14, 5, 2411)
    chip_fine = tile_fbm(u, v, 48, 48, 3, 2473)
    chip_score = chip_n * 0.72 + chip_fine * 0.28 + edge_band * 0.34 + rivet_ao * 0.14
    rust_mask = np.clip(
        smoothstep(0.60, 0.66, chip_score) * 0.90
        + rivet_drip * smoothstep(0.42, 0.78, drip_n) * 0.62
        + (1.0 - plate_mask) * 0.85,
        0.0,
        1.0,
    )
    # Fine steel scratches peeking through teal enamel
    sc = np.abs(np.mod(u * 6.0 - v * 2.0 + scratch_n * 0.18, 1.0) - 0.5)
    scratch = (1.0 - smoothstep(0.002, 0.007, sc)) * smoothstep(0.62, 0.82, coarse) * plate_mask
    bare_mask = np.clip(smoothstep(0.76, 0.82, chip_score) * plate_mask + scratch * 0.75, 0.0, 1.0)

    # Bright sunlit weathered teal enamel (multiplies cleanly with vertex colors!)
    teal_base = np.array([0.36, 0.56, 0.54], dtype=np.float32)
    teal_fade = np.array([0.48, 0.65, 0.61], dtype=np.float32)
    rust_col = np.array([0.52, 0.29, 0.18], dtype=np.float32)
    primer_col = np.array([0.62, 0.34, 0.23], dtype=np.float32)
    bare_col = np.array([0.66, 0.67, 0.65], dtype=np.float32)

    paint_col = teal_base[None, None, :] * (1.0 - p_rand[..., None] * 0.45) + teal_fade[None, None, :] * (p_rand[..., None] * 0.45)
    paint_col = paint_col * (0.88 + coarse[..., None] * 0.22 + (fine[..., None] - 0.5) * 0.10)
    # Subtle verdigris / chalky water run lines on teal paint
    chalk = smoothstep(0.64, 0.86, drip_n) * (1.0 - rust_mask) * 0.14
    paint_col = paint_col * (1.0 - chalk[..., None]) + np.array([0.74, 0.78, 0.74])[None, None, :] * chalk[..., None]

    # Sharp oxide-red primer ring right around paint chip boundary
    primer_ring = np.clip(smoothstep(0.20, 0.42, rust_mask) - smoothstep(0.42, 0.68, rust_mask), 0.0, 1.0)
    albedo = paint_col * (1.0 - rust_mask[..., None]) + rust_col[None, None, :] * rust_mask[..., None]
    albedo = albedo * (1.0 - primer_ring[..., None] * 0.60) + primer_col[None, None, :] * (primer_ring[..., None] * 0.60)
    albedo = albedo * (1.0 - bare_mask[..., None] * 0.78) + bare_col[None, None, :] * (bare_mask[..., None] * 0.78)

    # Crisp dark seam & soft rivet collar occlusion + subtle rivet top glint
    albedo *= (0.44 + 0.56 * plate_mask[..., None])
    albedo *= (1.0 - (rivet_ao - rivet)[..., None] * 0.28)
    albedo *= (0.94 + 0.14 * rivet[..., None])

    height = plate_mask * (0.45 + p_rand * 0.08) + rivet * 0.42 - rust_mask * 0.07 - scratch * 0.08 + fine * 0.05
    normal = height_to_normal(height, strength=4.6)

    rough = 0.46 + 0.20 * coarse + 0.34 * rust_mask - 0.28 * bare_mask - 0.08 * rivet
    rough = np.clip(rough, 0.26, 0.96)
    return albedo, normal, rough


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    u = (xx.astype(np.float32) + 0.5) / SIZE
    v = (yy.astype(np.float32) + 0.5) / SIZE

    for name, fn in (
        ("brick", bake_brick),
        ("window_glass", bake_window_glass),
        ("teal_paint", bake_teal_paint),
    ):
        albedo, normal, rough = fn(u, v)
        base = os.path.join(OUT_DIR, f"w1_{name}")
        save_raw_png(base + "_albedo.png", albedo)
        save_raw_png(base + "_normal.png", normal)
        save_raw_png(base + "_roughness.png", rough)
        # Verify exact edge seamlessness (max difference across wrap seam)
        seam_u = float(np.mean(np.abs(albedo[:, 0] - albedo[:, -1])))
        seam_v = float(np.mean(np.abs(albedo[0, :] - albedo[-1, :])))
        print(f"BAKED w1_{name} (1024x1024) wrap_diff u={seam_u:.4f} v={seam_v:.4f}")


if __name__ == "__main__":
    main()
