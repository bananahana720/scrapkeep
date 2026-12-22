"""Bake four seamless 1024x1024 procedural PBR texture sets for World 2 (the Dig).

  - w2_basalt_columns : tall vertical fluted basalt columns with dark joints (NO level courses)
  - w2_basalt_hex     : 6-sided basalt column ends (0.6..1.2 m across), varied recess depth, crisp seams
  - w2_timber_post    : single long squared timber log with vertical grain, knots, checks, occasional bolt
  - w2_timber_beam    : exact 90-deg rotated twin with horizontal grain

All authored in painterly illustrated contrast matching NB3_W2_PBR style (dark inked joints,
cool blue-grey slate / warm ochre mineral flecks on stone, golden-amber oak with crisp checks).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/dig2_pbr_bake.py
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
W1_DIR = os.path.normpath(os.path.join(HERE, "..", "world_one"))
for _d in (HERE, W1_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)
import powerhouse_pbr_bake as pb  # noqa: E402

SIZE = pb.SIZE
OUT_DIR = pb.OUT_DIR


def _hex_grid(u, v, cols=4, rows=4):
    """Exact tileable hexagonal Voronoi distance (edge_dist, cell_id_u, cell_id_v)."""
    # Stretch to regular-ish hex lattice that tiles seamlessly in [0,1)^2
    # In axial/offset coords with even `rows`, odd rows shift by 0.5 cell width.
    edge = np.full_like(u, 10.0, dtype=np.float32)
    best_d = np.full_like(u, 10.0, dtype=np.float32)
    second_d = np.full_like(u, 10.0, dtype=np.float32)
    best_id = np.zeros_like(u, dtype=np.int64)
    # Use 6-period honeycomb points inside [0,1)
    pts_x = []
    pts_y = []
    for r in range(rows):
        off = 0.5 if (r % 2 == 1) else 0.0
        for c in range(cols):
            # Subtle natural basalt jitter so columns feel volcanic, not CAD-stamped
            jx = (float(pb.hash2(np.array([c], np.int64), np.array([r], np.int64), 7001)[0]) - 0.5) * 0.14
            jy = (float(pb.hash2(np.array([c], np.int64), np.array([r], np.int64), 7019)[0]) - 0.5) * 0.14
            pts_x.append(((c + off + 0.5 + jx) / cols) % 1.0)
            pts_y.append(((r + 0.5 + jy) / rows) % 1.0)
    # Compute Voronoi F1/F2 toroidally across all hex centers (only 16-36 points -> fast!)
    # Aspect scaling so hexagons are isotropic (rows=6, cols=6 -> slightly taller, good on 1:1)
    for idx, (px, py) in enumerate(zip(pts_x, pts_y)):
        dx = np.abs(u - px)
        dx = np.minimum(dx, 1.0 - dx)
        dy = np.abs(v - py)
        dy = np.minimum(dy, 1.0 - dy)
        d = np.sqrt(dx * dx + dy * dy)
        m1 = d < best_d
        second_d = np.where(m1, best_d, np.minimum(second_d, d))
        best_d = np.where(m1, d, best_d)
        best_id = np.where(m1, idx, best_id)
    edge = second_d - best_d
    return edge, best_id, best_d


def bake_basalt_columns(u, v):
    """Tall fluted vertical basalt columns in mid-grey with warm rust bloom (NO level courses)."""
    n_cols = 8
    warp = (pb.tile_fbm(u, v, 8, 2, 3, 7103) - 0.5) * 0.018
    cu = np.mod(u + warp, 1.0) * n_cols
    ci = np.floor(cu).astype(np.int64) % n_cols
    fu = cu - np.floor(cu)

    c_rand = pb.hash2(ci, np.zeros_like(ci), 7127)
    c_warm = pb.hash2(ci, np.zeros_like(ci), 7159)
    du = np.minimum(fu, 1.0 - fu)
    joint = pb.smoothstep(0.018, 0.072, du)
    flute_pos = 0.30 + 0.40 * c_rand
    ridge_d = np.abs(fu - flute_pos)
    facet_shade = np.where(fu < flute_pos, 1.08, 0.84)
    bevel_edge = 1.0 - pb.smoothstep(0.018, 0.072, ridge_d)

    striation = pb.tile_fbm(u, v, 44, 3, 4, 7211, gain=0.55)
    pit = pb.tile_fbm(u, v, 22, 14, 4, 7247, gain=0.56)
    rust_n = pb.tile_fbm(u, v, 10, 4, 3, 7297)
    rust_patch = pb.smoothstep(0.46, 0.78, rust_n) * 0.42
    rust_w = (1.0 - pb.smoothstep(0.02, 0.24, du)) * pb.smoothstep(0.38, 0.76, rust_n) * 0.55

    c_dark = np.array([0.40, 0.41, 0.44], dtype=np.float32)
    c_mid = np.array([0.60, 0.62, 0.65], dtype=np.float32)
    c_light = np.array([0.78, 0.79, 0.81], dtype=np.float32)
    c_ochre = np.array([0.74, 0.55, 0.40], dtype=np.float32)
    c_seam = np.array([0.20, 0.19, 0.21], dtype=np.float32)

    tone = np.clip(striation * 0.55 + pit * 0.45, 0.0, 1.0)
    alb = c_dark * (1.0 - tone[..., None]) + c_mid * tone[..., None]
    alb = alb * (0.86 + 0.26 * c_rand[..., None]) * facet_shade[..., None]
    alb = alb * (1.0 - bevel_edge[..., None] * 0.30) + c_light * (bevel_edge[..., None] * 0.30)
    warm_w = np.clip(((c_warm > 0.58).astype(np.float32) * 0.24) + rust_patch * 0.55 + rust_w, 0.0, 0.65)
    alb = alb * (1.0 - warm_w[..., None]) + c_ochre * warm_w[..., None]
    alb = c_seam * (1.0 - joint[..., None]) + alb * joint[..., None]
    alb = np.clip(alb, 0.16, 0.94)

    col_h = 0.26 * (c_rand - 0.5)
    ridge_h = (1.0 - np.abs(fu - flute_pos) * 1.4) * 0.34
    height = np.clip(0.35 + col_h + ridge_h + 0.18 * striation + 0.12 * pit - (1.0 - joint) * 0.72, 0.0, 1.0)
    normal = pb.height_to_normal(height, strength=6.8)
    rough = np.clip(0.74 + 0.18 * (1.0 - tone) + 0.08 * (1.0 - joint), 0.60, 0.96)
    return alb, normal, rough


def bake_basalt_hex(u, v):
    """6-sided basalt column ends (~0.6..1.2 m across), mid-grey with warm rust bloom & organic breaks."""
    edge, cid, f1 = _hex_grid(u, v, cols=4, rows=5)
    w_jit = (pb.tile_fbm(u, v, 24, 24, 4, 7331, gain=0.60) - 0.5) * 0.022
    seam = pb.smoothstep(0.008, 0.030, edge + w_jit)
    rim_hi = (1.0 - pb.smoothstep(0.026, 0.056, edge + w_jit)) * seam

    c_depth = pb.hash2(cid, np.zeros_like(cid), 7351)
    c_warm = pb.hash2(cid, np.zeros_like(cid), 7393)
    gran = pb.tile_fbm(u, v, 20, 20, 4, 7417, gain=0.58)
    fine = pb.tile_fbm(u, v, 56, 56, 3, 7459, gain=0.58)
    rust_n = pb.tile_fbm(u, v, 8, 8, 3, 7481)
    cross_n = pb.tile_fbm(u, v, 14, 14, 3, 7499)
    cross_crack = pb.smoothstep(0.78, 0.88, cross_n) * 0.45
    tex = np.clip(gran * 0.62 + fine * 0.38, 0.0, 1.0)

    c_deep = np.array([0.36, 0.37, 0.40], dtype=np.float32)
    c_mid = np.array([0.58, 0.60, 0.63], dtype=np.float32)
    c_hi = np.array([0.78, 0.79, 0.82], dtype=np.float32)
    c_ochre = np.array([0.72, 0.54, 0.39], dtype=np.float32)
    c_crack = np.array([0.19, 0.18, 0.20], dtype=np.float32)

    cell_shade = 0.76 + 0.38 * c_depth
    alb = (c_deep * (1.0 - tex[..., None]) + c_mid * tex[..., None]) * cell_shade[..., None]
    warm_w = np.clip((c_warm > 0.60).astype(np.float32) * 0.28 + pb.smoothstep(0.50, 0.80, rust_n) * 0.30, 0.0, 0.56)
    alb = alb * (1.0 - warm_w[..., None]) + (c_ochre * cell_shade[..., None]) * warm_w[..., None]
    alb = alb * (1.0 - rim_hi[..., None] * 0.36) + c_hi * (rim_hi[..., None] * 0.36)
    crack_m = np.clip((1.0 - seam) + cross_crack * 0.65, 0.0, 1.0)
    alb = c_crack * crack_m[..., None] + alb * (1.0 - crack_m[..., None])
    alb = np.clip(alb, 0.15, 0.94)

    height = np.clip(0.35 + 0.34 * c_depth + 0.18 * tex - (1.0 - seam) * 0.72 - cross_crack * 0.28, 0.0, 1.0)
    normal = pb.height_to_normal(height, strength=6.8)
    rough = np.clip(0.74 + 0.18 * (1.0 - tex) + 0.08 * crack_m, 0.60, 0.96)
    return alb, normal, rough


def bake_basalt_stone(u, v):
    """Natural fractured volcanic basalt rock with organic tilted beds & warm rust bloom (NO brick courses)."""
    warp_x = (pb.tile_fbm(u, v, 4, 4, 3, 7703) - 0.5) * 0.14
    warp_y = (pb.tile_fbm(u, v, 4, 4, 3, 7727) - 0.5) * 0.12
    uw = np.mod(u + warp_x, 1.0)
    vw = np.mod(v + warp_y, 1.0)

    broad = pb.tile_fbm(uw, vw, 4, 6, 4, 7753, gain=0.56)
    strata = pb.tile_fbm(uw, vw, 3, 12, 4, 7789, gain=0.54)
    crag = pb.tile_fbm(u, v, 14, 14, 4, 7817, gain=0.58)
    grit = pb.tile_fbm(u, v, 40, 40, 3, 7841, gain=0.56)
    rust_n = pb.tile_fbm(u, v, 6, 6, 3, 7873)

    fold1 = np.abs(pb.tile_fbm(uw, vw, 5, 7, 3, 7901) - 0.5)
    fold2 = np.abs(pb.tile_fbm(uw, vw, 8, 5, 3, 7927) - 0.5)
    crack = np.clip((1.0 - pb.smoothstep(0.015, 0.055, fold1)) + (1.0 - pb.smoothstep(0.012, 0.042, fold2)) * 0.75, 0.0, 1.0)

    tone = np.clip(broad * 0.36 + strata * 0.28 + crag * 0.24 + grit * 0.12, 0.0, 1.0)
    c_dk = np.array([0.36, 0.37, 0.40], dtype=np.float32)
    c_mid = np.array([0.56, 0.58, 0.61], dtype=np.float32)
    c_hi = np.array([0.76, 0.76, 0.78], dtype=np.float32)
    c_rust = np.array([0.72, 0.52, 0.37], dtype=np.float32)
    c_seam = np.array([0.19, 0.18, 0.20], dtype=np.float32)

    alb = c_dk * (1.0 - tone[..., None]) + c_mid * tone[..., None]
    hi_m = pb.smoothstep(0.68, 0.90, crag * 0.6 + strata * 0.4) * 0.38
    alb = alb * (1.0 - hi_m[..., None]) + c_hi * hi_m[..., None]
    rust_m = pb.smoothstep(0.45, 0.78, rust_n) * 0.46
    alb = alb * (1.0 - rust_m[..., None]) + c_rust * rust_m[..., None]
    alb = alb * (1.0 - crack[..., None] * 0.65) + c_seam * (crack[..., None] * 0.65)
    alb = np.clip(alb, 0.16, 0.94)

    height = np.clip(0.32 + 0.34 * strata + 0.22 * crag + 0.12 * grit - crack * 0.52, 0.0, 1.0)
    normal = pb.height_to_normal(height, strength=6.5)
    rough = np.clip(0.76 + 0.18 * (1.0 - tone) + 0.08 * crack, 0.62, 0.96)
    return alb, normal, rough


def bake_timber_post(u, v):
    """Single long squared log running VERTICALLY (along V): long grain, knots, checks, occasional bolt."""
    # Subtle concentric wood knots (tight crisp core + radial rings, not blurry ovals)
    k_warp = np.zeros_like(u, dtype=np.float32)
    knot_mask = np.zeros_like(u, dtype=np.float32)
    knot_ring = np.zeros_like(u, dtype=np.float32)
    for (kx, ky, kr) in ((0.28, 0.34, 0.030), (0.74, 0.76, 0.025)):
        dx = np.minimum(np.abs(u - kx), 1.0 - np.abs(u - kx))
        dy = np.minimum(np.abs(v - ky), 1.0 - np.abs(v - ky)) * 0.58
        d = np.sqrt(dx * dx + dy * dy)
        knot_mask = np.maximum(knot_mask, 1.0 - pb.smoothstep(kr * 0.55, kr * 0.90, d))
        knot_ring = np.maximum(knot_ring, (0.5 + 0.5 * np.cos(d / max(kr * 0.35, 1e-4) * math.tau)) * (1.0 - pb.smoothstep(kr * 0.4, kr * 1.4, d)))
        k_warp += np.sin((d / (kr * 4.5)) * math.pi) * np.exp(-d / (kr * 2.2)) * 0.045

    g_ring = 0.5 + 0.5 * np.sin((u + k_warp + pb.tile_fbm(u, v, 8, 2, 3, 7507) * 0.08) * math.tau * 9.0)
    g_broad = pb.tile_fbm(u, v, 20, 2, 4, 7541, gain=0.55)
    g_med = pb.tile_fbm(u, v, 56, 4, 4, 7583, gain=0.55)
    g_fine = pb.tile_fbm(u, v, 144, 8, 3, 7621, gain=0.56)
    grain = np.clip(g_broad * 0.30 + g_med * 0.30 + g_fine * 0.22 + g_ring * 0.18, 0.0, 1.0)

    # Crisp dark vertical seasoning checks (splits along grain)
    chk_n = pb.tile_fbm(u, v, 96, 2, 3, 7669)
    checks = pb.smoothstep(0.77, 0.88, chk_n) * (1.0 - knot_mask * 0.5)

    # Subtle weathered edge darkening near log corners (gives crisp squared-timber read!)
    du = np.minimum(u, 1.0 - u)
    edge_hi = 1.0 - pb.smoothstep(0.015, 0.065, du)

    # Two occasional embedded iron bolt heads with vertical rust weep
    bolt = np.zeros_like(u, dtype=np.float32)
    rust = np.zeros_like(u, dtype=np.float32)
    for (bx, by) in ((0.50, 0.18), (0.50, 0.68)):
        dx = np.minimum(np.abs(u - bx), 1.0 - np.abs(u - bx))
        dy_raw = by - v
        dy = np.mod(dy_raw + 0.5, 1.0) - 0.5
        dd = np.sqrt(dx * dx + dy * dy)
        bolt = np.maximum(bolt, 1.0 - pb.smoothstep(0.012, 0.018, dd))
        tail = np.where((dy_raw >= 0.0) & (dy_raw < 0.12), 1.0 - dy_raw / 0.12, 0.0)
        rust = np.maximum(rust, tail * (1.0 - pb.smoothstep(0.006, 0.024, dx)) * (0.45 + 0.55 * g_med))

    # Golden-amber seasoned pine/oak matching nb3_w2_timber_shoring warmth
    c_dk = np.array([0.36, 0.23, 0.13], dtype=np.float32)
    c_mid = np.array([0.62, 0.44, 0.26], dtype=np.float32)
    c_hi = np.array([0.78, 0.60, 0.38], dtype=np.float32)
    c_knot = np.array([0.24, 0.14, 0.08], dtype=np.float32)
    c_rust = np.array([0.46, 0.22, 0.12], dtype=np.float32)
    c_bolt = np.array([0.38, 0.39, 0.41], dtype=np.float32)

    alb = c_dk * (1.0 - grain[..., None]) + c_mid * grain[..., None]
    alb = alb * (1.0 - edge_hi[..., None] * 0.25) + c_hi * (edge_hi[..., None] * 0.25)
    alb = alb * (1.0 - checks[..., None] * 0.72)
    alb = alb * (1.0 - knot_ring[..., None] * 0.35)
    alb = alb * (1.0 - knot_mask[..., None] * 0.62) + c_knot * (knot_mask[..., None] * 0.62)
    alb = alb * (1.0 - rust[..., None] * 0.55) + c_rust * (rust[..., None] * 0.55)
    alb = alb * (1.0 - bolt[..., None]) + c_bolt * bolt[..., None]
    alb = np.clip(alb, 0.10, 0.92)

    height = np.clip(0.35 + 0.26 * grain - 0.55 * checks - 0.24 * knot_mask + 0.38 * bolt, 0.0, 1.0)
    normal = pb.height_to_normal(height, strength=4.6)
    rough = np.clip(0.76 + 0.18 * (1.0 - grain) + 0.08 * checks - 0.35 * bolt, 0.38, 0.96)
    return alb, normal, rough


def save_set(prefix, alb, normal, rough):
    base = os.path.join(OUT_DIR, prefix)
    pb.save_raw_png(base + "_albedo.png", alb)
    pb.save_raw_png(base + "_normal.png", normal)
    pb.save_raw_png(base + "_roughness.png", rough)
    su = float(np.mean(np.abs(alb[:, 0] - alb[:, -1])))
    sv = float(np.mean(np.abs(alb[0, :] - alb[-1, :])))
    print(f"BAKED {prefix} (1024x1024) wrap_diff u={su:.4f} v={sv:.4f}")


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    u = (xx.astype(np.float32) + 0.5) / SIZE
    v = (yy.astype(np.float32) + 0.5) / SIZE

    save_set("w2_basalt_columns", *bake_basalt_columns(u, v))
    save_set("w2_basalt_hex", *bake_basalt_hex(u, v))

    post_alb, post_nrm, post_rgh = bake_timber_post(u, v)
    save_set("w2_timber_post", post_alb, post_nrm, post_rgh)

    # Rotate 90 deg CCW for horizontal beam grain; flip X component of tangent normal cleanly!
    beam_alb = np.rot90(post_alb, k=1)
    beam_rgh = np.rot90(post_rgh, k=1)
    n_rot = np.rot90(post_nrm, k=1).copy()
    nx = n_rot[..., 0] - 0.5
    ny = n_rot[..., 1] - 0.5
    n_rot[..., 0] = np.clip(-ny + 0.5, 0.0, 1.0)
    n_rot[..., 1] = np.clip(nx + 0.5, 0.0, 1.0)
    save_set("w2_timber_beam", beam_alb, n_rot, beam_rgh)


if __name__ == "__main__":
    main()
