"""Generate seamless tileable 1024x1024 World 3 Highdraft PBR texture sets in Blender.

Writes albedo, tangent-space normal (OpenGL +Y up), and roughness PNGs to:
  sketches/core-loop/assets/textures/pbr/w3_{ash_spar,ash_beam,ash_planks,cast_bronze,tarred_rope}_{albedo,normal,roughness}.png

Grain orientation contract (for triplanar materials & future model-check L36):
  - w3_ash_spar:    grain along V (upright on vertical posts/masts)
  - w3_ash_beam:    grain along U (level on horizontal beams/levers/spars)
  - w3_ash_planks:  planks & grain along U (level on decks/ramps/pads)
  - w3_cast_bronze: isotropic (no panel lines, no rivet grid)
  - w3_tarred_rope: single thick 3-strand laid rope along V (wraps around U)

Deterministic, CPU-only, 2-thread friendly, zero downloads or paid services.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_three/highdraft_pbr_bake.py
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
W1_DIR = os.path.normpath(os.path.join(HERE, "..", "world_one"))
if W1_DIR not in sys.path:
    sys.path.insert(0, W1_DIR)
import powerhouse_pbr_bake as pb  # noqa: E402

SIZE = pb.SIZE
OUT_DIR = pb.OUT_DIR


def _ash_wood_field(u, v, seed=5001, peg_coords=((0.21, 0.27), (0.79, 0.63), (0.48, 0.87))):
    """Pale silvery weathered ash wood with long, fine straight grain strictly along V."""
    # Gentle non-periodic organic drift (small amplitude, zero mirror symmetry or camo blobs)
    warp_u = (pb.tile_fbm(u, v, 3, 2, 3, seed + 11) - 0.5) * 0.020
    warp_u += (pb.tile_fbm(u, v, 7, 3, 2, seed + 29) - 0.5) * 0.008
    uw = np.mod(u + warp_u, 1.0)

    # Tight, fine multi-scale straight fibrous ash grain (12x-28x stretched along V)
    g_broad = pb.tile_fbm(uw, v, 10, 2, 4, seed + 41, gain=0.56)
    g_streak = pb.tile_fbm(uw, v, 42, 3, 4, seed + 73, gain=0.58)
    g_fine = pb.tile_fbm(uw, v, 128, 6, 3, seed + 109, gain=0.56)
    g_pore = pb.tile_fbm(uw, v, 240, 14, 2, seed + 149, gain=0.52)
    g_micro = pb.tile_fbm(u, v, 320, 48, 2, seed + 173, gain=0.5)

    # Crisp fine latewood grain lines (thin natural parallel streaks, NOT fat sin blobs)
    # Using directional ridges of warped fBm keeps grain genuinely irregular and wood-like.
    fine_lines = np.clip((g_streak - 0.48) * 3.1, 0.0, 1.0)
    fine_lines = np.power(fine_lines, 1.35) * (0.40 + 0.60 * g_fine)
    pore_ticks = pb.smoothstep(0.64, 0.84, g_pore * 0.65 + g_micro * 0.35)
    dark_fiber = pb.smoothstep(0.68, 0.86, g_streak * 0.55 + g_fine * 0.45)

    # Broad subtle silvery-ash weather patina (soft tonal shift, zero hard bands)
    weather = pb.tile_fbm(u, v, 5, 3, 4, seed + 191, gain=0.55)
    silver_wash = pb.smoothstep(0.42, 0.78, weather) * 0.44
    # Very faint hand-hewn / weathered cross-chatter
    scuff = pb.tile_fbm(u, v, 4, 24, 2, seed + 227)
    scuff_hi = (scuff - 0.5) * 0.06

    # A few thin tapered seasoning checks strictly along V (never plank joints!)
    chk_u = pb.tile_fbm(uw, v, 68, 2, 3, seed + 269)
    chk_env = pb.tile_fbm(u, v, 5, 2, 2, seed + 307)
    checks = pb.smoothstep(0.79, 0.88, chk_u) * pb.smoothstep(0.50, 0.72, chk_env)

    # Subtle small driven ash wooden pegs (no heavy black rings, no metal/rust!)
    peg_body = np.zeros_like(u, dtype=np.float32)
    peg_rim = np.zeros_like(u, dtype=np.float32)
    peg_tex = pb.tile_fbm(u, v, 128, 128, 2, seed + 353)
    for px, py in peg_coords:
        dx = np.minimum(np.abs(u - px), 1.0 - np.abs(u - px))
        dy = np.minimum(np.abs(v - py), 1.0 - np.abs(v - py))
        dd = np.sqrt(dx * dx + dy * dy)
        body = 1.0 - pb.smoothstep(0.0075, 0.010, dd)
        rim = pb.smoothstep(0.0068, 0.009, dd) * (1.0 - pb.smoothstep(0.010, 0.0135, dd))
        peg_body = np.maximum(peg_body, body)
        peg_rim = np.maximum(peg_rim, rim)

    # Pale silvery weathered ash palette (warm cream-ash under cool silver weathering)
    c_pale = np.array([0.85, 0.82, 0.75], dtype=np.float32)
    c_mid = np.array([0.74, 0.70, 0.62], dtype=np.float32)
    c_silver = np.array([0.87, 0.87, 0.84], dtype=np.float32)
    c_grain = np.array([0.52, 0.47, 0.39], dtype=np.float32)
    c_pore = np.array([0.36, 0.32, 0.26], dtype=np.float32)
    c_check = np.array([0.19, 0.16, 0.13], dtype=np.float32)
    c_peg = np.array([0.60, 0.54, 0.45], dtype=np.float32)

    base = c_mid * (1.0 - g_broad[..., None]) + c_pale * g_broad[..., None]
    base = base * (1.0 - silver_wash[..., None]) + c_silver * silver_wash[..., None]
    base = np.clip(base + scuff_hi[..., None], 0.0, 1.0)
    col = base * (1.0 - fine_lines[..., None] * 0.38) + c_grain * (fine_lines[..., None] * 0.38)
    col = col * (1.0 - dark_fiber[..., None] * 0.28 - pore_ticks[..., None] * 0.18) + c_pore * (
        dark_fiber[..., None] * 0.28 + pore_ticks[..., None] * 0.18
    )
    # Tapered dark seasoning checks
    col = col * (1.0 - checks[..., None] * 0.86) + c_check * (checks[..., None] * 0.86)
    # Soft recessed wooden dowel pegs
    col = col * (1.0 - peg_rim[..., None] * 0.42)
    peg_col = c_peg * (0.86 + 0.24 * peg_tex[..., None])
    col = col * (1.0 - peg_body[..., None]) + peg_col * peg_body[..., None]

    height = (
        0.22 * g_broad
        + 0.16 * g_fine
        + 0.08 * scuff
        - 0.20 * fine_lines
        - 0.18 * pore_ticks
        - 0.85 * checks
        - 0.24 * peg_rim
        + 0.06 * peg_body
    )
    normal = pb.height_to_normal(height, strength=4.2)
    rough = 0.76 + 0.12 * (1.0 - g_broad) + 0.07 * silver_wash + 0.10 * checks + 0.04 * pore_ticks
    rough = np.clip(rough, 0.62, 0.96)
    return col, normal, rough


def bake_ash_spar(u, v):
    """Upright pale silvery ash spar/post (grain along V)."""
    return _ash_wood_field(u, v, seed=5113, peg_coords=((0.22, 0.26), (0.78, 0.61), (0.44, 0.88)))


def bake_ash_beam(u, v):
    """Level pale silvery ash beam/lever (grain along U) — evaluated transposed for crisp horizontal grain."""
    col_t, nrm_t, rgh_t = _ash_wood_field(v, u, seed=5477, peg_coords=((0.19, 0.34), (0.68, 0.72), (0.89, 0.21)))
    normal = np.stack([nrm_t[..., 1], nrm_t[..., 0], nrm_t[..., 2]], axis=-1)
    return col_t, normal, rgh_t


def bake_ash_planks(u, v):
    """Weathered pale ash deck planks side by side (length along U), tarred seams, small wooden pegs, footworn middle."""
    planks = 6
    pv = v * planks
    pi = np.floor(pv).astype(np.int64) % planks
    fv = pv - np.floor(pv)
    p_rand = pb.hash2(np.zeros_like(pi), pi, 6011)
    p_rand2 = pb.hash2(np.zeros_like(pi), pi, 6047)
    p_butt = np.mod(pb.hash2(np.zeros_like(pi), pi, 6089) * 0.74 + 0.13, 1.0)

    # Fine organic tarred caulking seam between planks (along V)
    jit_v = (pb.tile_fbm(u, v, 18, 36, 3, 6113) - 0.5) * 0.018
    dv = np.minimum(fv, 1.0 - fv) + jit_v
    tar_seam = 1.0 - pb.smoothstep(0.010, 0.026, dv)
    bevel_edge = 1.0 - pb.smoothstep(0.024, 0.075, dv)

    # Crisp thin staggered butt joint per plank
    du_butt = np.abs(np.mod(u - p_butt + 0.5, 1.0) - 0.5)
    jit_u = (pb.tile_fbm(u, v, 24, 18, 2, 6151) - 0.5) * 0.003
    butt_cut = (1.0 - pb.smoothstep(0.002, 0.0055, du_butt + jit_u)) * (1.0 - tar_seam)
    butt_edge = (1.0 - pb.smoothstep(0.005, 0.018, du_butt + jit_u)) * (1.0 - tar_seam)
    all_seam = np.clip(np.maximum(tar_seam, butt_cut), 0.0, 1.0)

    # Tight fibrous ash wood grain running strictly along U (per-plank offset!)
    u_off = np.mod(u + p_rand * 0.83, 1.0)
    warp_v = (pb.tile_fbm(u_off, v, 3, 14, 3, 6199) - 0.5) * 0.016
    vw = np.mod(v + warp_v, 1.0)
    g_broad = pb.tile_fbm(u_off, vw, 3, 16, 4, 6221, gain=0.56)
    g_streak = pb.tile_fbm(u_off, vw, 4, 48, 4, 6263, gain=0.58)
    g_fine = pb.tile_fbm(u_off, vw, 8, 128, 3, 6301, gain=0.56)
    g_pore = pb.tile_fbm(u_off, vw, 18, 224, 2, 6329, gain=0.52)

    fine_lines = np.power(np.clip((g_streak - 0.48) * 3.0, 0.0, 1.0), 1.35) * (0.42 + 0.58 * g_fine)
    pore_ticks = pb.smoothstep(0.64, 0.84, g_pore * 0.65 + g_fine * 0.35)

    # Hairline dry splits running along plank length
    crack_n = pb.tile_fbm(u_off, vw, 3, 64, 3, 6353)
    cracks = pb.smoothstep(0.80, 0.89, crack_n) * (1.0 - all_seam) * 0.55

    # Small subtle wooden dowel pegs paired on each side of butt joints & mid-plank joist
    peg_body = np.zeros_like(u, dtype=np.float32)
    peg_rim = np.zeros_like(u, dtype=np.float32)
    for du_p in (-0.018, 0.018, 0.48):
        dx = np.abs(np.mod(u - (p_butt + du_p) + 0.5, 1.0) - 0.5)
        for pv_p in (0.28, 0.72):
            dy = np.abs(fv - pv_p) / planks
            dd = np.sqrt(dx * dx + dy * dy)
            peg_body = np.maximum(peg_body, 1.0 - pb.smoothstep(0.0055, 0.0078, dd))
            peg_rim = np.maximum(peg_rim, pb.smoothstep(0.0048, 0.0068, dd) * (1.0 - pb.smoothstep(0.0075, 0.0105, dd)))

    # Clear footworn lighter & smoother center walking strip (v around 0.5)
    dist_mid = np.abs(v - 0.5) * 2.0
    scuff_n = pb.tile_fbm(u, v, 8, 8, 3, 6421)
    footworn = (1.0 - pb.smoothstep(0.14, 0.76, dist_mid + (scuff_n - 0.5) * 0.24)) * (1.0 - all_seam)

    c_pale = np.array([0.85, 0.81, 0.74], dtype=np.float32)
    c_mid = np.array([0.67, 0.62, 0.54], dtype=np.float32)
    c_warm = np.array([0.75, 0.68, 0.57], dtype=np.float32)
    c_grain = np.array([0.48, 0.43, 0.35], dtype=np.float32)
    c_pore = np.array([0.34, 0.30, 0.24], dtype=np.float32)
    c_worn = np.array([0.92, 0.90, 0.85], dtype=np.float32)
    c_tar = np.array([0.14, 0.12, 0.11], dtype=np.float32)
    c_peg = np.array([0.55, 0.48, 0.39], dtype=np.float32)

    board = c_mid * (1.0 - p_rand[..., None]) + c_pale * p_rand[..., None]
    board = board * (1.0 - p_rand2[..., None] * 0.28) + c_warm * (p_rand2[..., None] * 0.28)
    board *= (0.90 + 0.18 * g_broad[..., None])
    col = board * (1.0 - fine_lines[..., None] * 0.36) + c_grain * (fine_lines[..., None] * 0.36)
    col = col * (1.0 - pore_ticks[..., None] * 0.20) + c_pore * (pore_ticks[..., None] * 0.20)
    # Footworn pale buffed middle path
    col = col * (1.0 - footworn[..., None] * 0.42) + c_worn * (footworn[..., None] * 0.42)
    # Subtle bevel darkening & dark wood cracks
    col *= (1.0 - bevel_edge[..., None] * 0.20 - butt_edge[..., None] * 0.16)
    col *= (1.0 - cracks[..., None] * 0.68)
    # Subtle wooden pegs
    col *= (1.0 - peg_rim[..., None] * 0.40)
    col = col * (1.0 - peg_body[..., None]) + c_peg * peg_body[..., None]
    # Dark tarred caulking seams
    col = col * (1.0 - all_seam[..., None]) + c_tar * all_seam[..., None]

    height = (
        0.18 * g_broad
        + 0.12 * g_fine
        - 0.16 * fine_lines
        - 0.14 * pore_ticks
        - 0.32 * bevel_edge
        - 0.26 * butt_edge
        - 0.90 * all_seam
        - 0.55 * cracks
        - 0.22 * peg_rim
        + 0.06 * peg_body
    )
    normal = pb.height_to_normal(height, strength=4.6)
    rough = 0.78 + 0.10 * (1.0 - g_broad) - 0.22 * footworn + 0.14 * all_seam + 0.08 * cracks
    rough = np.clip(rough, 0.52, 0.96)
    return col, normal, rough


def _soft_peen_field(u, v, nx, ny, seed, radius=0.46):
    """Overlapping soft circular hammer peen dimples with ZERO polygonal Voronoi lines."""
    gx = u * nx
    gy = v * ny
    ix = np.floor(gx).astype(np.int64)
    iy = np.floor(gy).astype(np.int64)
    fx = gx - ix
    fy = gy - iy
    h = np.zeros_like(u, dtype=np.float32)
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            cx = (ix + ox) % nx
            cy = (iy + oy) % ny
            rx = pb.hash2(cx, cy, seed) * 0.78 + 0.11
            ry = pb.hash2(cx, cy, seed + 19) * 0.78 + 0.11
            rad = radius * (0.78 + 0.44 * pb.hash2(cx, cy, seed + 41))
            dx = (ox + rx) - fx
            dy = (oy + ry) - fy
            d2 = (dx * dx + dy * dy) / np.maximum(rad * rad, 1e-4)
            # Soft concave dish dent clamped smoothly at rim so dimples blend organically
            dent = np.maximum(0.0, 1.0 - d2)
            dent = dent * dent * (0.65 + 0.55 * pb.hash2(cx, cy, seed + 71))
            h -= dent
    return h


def bake_cast_bronze(u, v):
    """Plain cast aged hammered bronze: soft overlapping hammer marks, subtle green patina in lows, bright worn highs."""
    # Overlapping soft round peen marks (no polygon edges, no panel lines, no rivets!)
    peen_lg = _soft_peen_field(u, v, 8, 8, 7001, radius=0.62)
    peen_md = _soft_peen_field(u, v, 16, 16, 7121, radius=0.58)
    peen = peen_lg * 0.65 + peen_md * 0.35
    # Normalize smoothly into [0, 1] where 0 = deepest hammer low, 1 = raised worn lip
    p_lo, p_hi = float(np.percentile(peen, 3)), float(np.percentile(peen, 97))
    peen_n = np.clip((peen - p_lo) / max(p_hi - p_lo, 1e-4), 0.0, 1.0)

    sand = pb.tile_fbm(u, v, 40, 40, 3, 7211, gain=0.56)
    micro = pb.tile_fbm(u, v, 112, 112, 2, 7253, gain=0.54)
    broad_age = pb.tile_fbm(u, v, 4, 4, 4, 7307, gain=0.56)
    patina_n = pb.tile_fbm(u, v, 10, 10, 4, 7351, gain=0.58)
    pits = pb.smoothstep(0.75, 0.92, pb.tile_fbm(u, v, 72, 72, 2, 7411))

    # Height: broad hammered waviness + fine sand casting texture - tiny pits
    height = 0.56 * peen_n + 0.22 * broad_age + 0.14 * sand + 0.06 * micro - 0.18 * pits

    # Cohesive antique cast bronze: normal+roughness carry the hammer marks; subtle patina veiled into lows.
    low_place = np.clip((1.0 - peen_n) * 0.78 + pits * 0.40, 0.0, 1.0)
    verdigris = pb.smoothstep(0.50, 0.90, low_place * (0.48 + 0.85 * patina_n) + (1.0 - broad_age) * 0.16)
    worn = pb.smoothstep(0.62, 0.96, peen_n * 0.68 + broad_age * 0.36 + (sand - 0.5) * 0.14) * (1.0 - verdigris)

    c_bronze_dk = np.array([0.46, 0.35, 0.22], dtype=np.float32)
    c_bronze_mid = np.array([0.62, 0.48, 0.30], dtype=np.float32)
    c_bronze_warm = np.array([0.70, 0.55, 0.34], dtype=np.float32)
    c_bronze_hi = np.array([0.80, 0.66, 0.42], dtype=np.float32)
    c_verd_dk = np.array([0.30, 0.42, 0.36], dtype=np.float32)
    c_verd_lt = np.array([0.40, 0.52, 0.46], dtype=np.float32)

    base = c_bronze_dk * (1.0 - peen_n[..., None]) + c_bronze_mid * peen_n[..., None]
    base = base * (1.0 - broad_age[..., None] * 0.34) + c_bronze_warm * (broad_age[..., None] * 0.34)
    base *= (0.94 + 0.12 * sand[..., None] - 0.08 * pits[..., None])
    col = base * (1.0 - worn[..., None] * 0.44) + c_bronze_hi * (worn[..., None] * 0.44)
    v_col = c_verd_dk * (1.0 - patina_n[..., None]) + c_verd_lt * patina_n[..., None]
    col = col * (1.0 - verdigris[..., None] * 0.40) + v_col * (verdigris[..., None] * 0.40)

    normal = pb.height_to_normal(height, strength=2.2)
    rough = 0.52 + 0.06 * (1.0 - sand) - 0.07 * worn + 0.10 * verdigris + 0.04 * pits
    rough = np.clip(rough, 0.45, 0.65)
    return col, normal, rough


def bake_tarred_rope(u, v):
    """Single thick 3-strand helical laid hawser rope running along V, near-black with brown hemp strands."""
    warp = (pb.tile_fbm(u, v, 6, 6, 2, 8009) - 0.5) * 0.020
    t = 3.0 * u - 2.0 * v + warp
    s_frac = np.mod(t, 1.0)
    x_s = (s_frac - 0.5) * 2.0
    strand_cyl = np.sqrt(np.clip(1.0 - x_s * x_s, 0.0, 1.0))
    ao_cyl = np.power(np.clip(strand_cyl, 0.0, 1.0), 1.35)
    valley = 1.0 - pb.smoothstep(0.06, 0.30, strand_cyl)

    # Fine twisted hemp yarns flowing roughly WITH the strand (slightly steeper than t -> authentic laid rope)
    yarn_t = 10.0 * t + 3.0 * v + (pb.tile_fbm(u, v, 20, 20, 2, 8053) - 0.5) * 0.22
    yarn_f = np.abs(np.sin(yarn_t * math.pi))
    yarn_h = np.power(np.clip(yarn_f, 0.0, 1.0), 0.65)
    yarn_groove = 1.0 - pb.smoothstep(0.08, 0.32, yarn_f)

    fiber_n = pb.tile_fbm(u, v, 64, 40, 3, 8111, gain=0.58)
    tar_n = pb.tile_fbm(u, v, 8, 8, 3, 8161, gain=0.56)
    tar_patch = pb.smoothstep(0.38, 0.76, tar_n)

    c_tar_blk = np.array([0.04, 0.035, 0.03], dtype=np.float32)
    c_tar_brn = np.array([0.11, 0.08, 0.055], dtype=np.float32)
    c_hemp_dk = np.array([0.23, 0.16, 0.10], dtype=np.float32)
    c_hemp_hi = np.array([0.40, 0.28, 0.18], dtype=np.float32)

    lit = np.clip(ao_cyl * 0.78 + yarn_h * 0.18 + (fiber_n - 0.5) * 0.18, 0.0, 1.0)
    col = c_tar_brn * (1.0 - lit[..., None]) + c_hemp_dk * lit[..., None]
    hi_mask = pb.smoothstep(0.62, 0.94, ao_cyl * (0.72 + 0.45 * yarn_h) * (0.65 + 0.50 * (1.0 - tar_patch)))
    col = col * (1.0 - hi_mask[..., None] * 0.72) + c_hemp_hi * (hi_mask[..., None] * 0.72)
    col *= (1.0 - yarn_groove[..., None] * 0.34)
    col *= (1.0 - tar_patch[..., None] * 0.22)
    col = col * (1.0 - valley[..., None] * 0.95) + c_tar_blk * (valley[..., None] * 0.95)

    height = 0.76 * strand_cyl + 0.14 * yarn_h + 0.08 * fiber_n - 0.16 * valley - 0.06 * yarn_groove
    normal = pb.height_to_normal(height, strength=5.8)
    rough = 0.86 - 0.18 * tar_patch - 0.16 * valley + 0.08 * hi_mask
    rough = np.clip(rough, 0.56, 0.98)
    return col, normal, rough


RECIPES = [
    ("w3_ash_spar", bake_ash_spar),
    ("w3_ash_beam", bake_ash_beam),
    ("w3_ash_planks", bake_ash_planks),
    ("w3_cast_bronze", bake_cast_bronze),
    ("w3_tarred_rope", bake_tarred_rope),
]


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    u = (xx.astype(np.float32) + 0.5) / SIZE
    v = (yy.astype(np.float32) + 0.5) / SIZE
    for name, fn in RECIPES:
        albedo, normal, rough = fn(u, v)
        base = os.path.join(OUT_DIR, name)
        pb.save_raw_png(base + "_albedo.png", albedo)
        pb.save_raw_png(base + "_normal.png", normal)
        pb.save_raw_png(base + "_roughness.png", rough)
        su = float(np.mean(np.abs(albedo[:, 0] - albedo[:, -1])))
        sv = float(np.mean(np.abs(albedo[0, :] - albedo[-1, :])))
        print(f"BAKED {name} (1024x1024) wrap_diff u={su:.4f} v={sv:.4f} rgh=[{rough.min():.2f},{rough.max():.2f}]")


if __name__ == "__main__":
    main()
