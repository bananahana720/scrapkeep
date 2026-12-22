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
    """Tall fluted vertical basalt columns with dark vertical joints & beveled facets (NO level courses)."""
    n_cols = 8
    # Slight wavering along height so joints look volcanic
    warp = (pb.tile_fbm(u, v, 8, 2, 3, 7103) - 0.5) * 0.014
    cu = np.mod(u + warp, 1.0) * n_cols
    ci = np.floor(cu).astype(np.int64) % n_cols
    fu = cu - np.floor(cu)

    c_rand = pb.hash2(ci, np.zeros_like(ci), 7127)
    c_warm = pb.hash2(ci, np.zeros_like(ci), 7159)
    # Vertical joint crevice between columns
    du = np.minimum(fu, 1.0 - fu)
    joint = pb.smoothstep(0.025, 0.095, du)
    # Secondary fluted hexagonal face ridge down middle of each column
    flute_pos = 0.34 + 0.32 * c_rand
    ridge_d = np.abs(fu - flute_pos)
    facet_shade = np.where(fu < flute_pos, 1.06, 0.86)  # one sunlit facet, one shaded facet!
    bevel_edge = 1.0 - pb.smoothstep(0.02, 0.075, ridge_d)

    # Fine vertical mineral striations & crisp stone pits (never horizontal strata lines!)
    striation = pb.tile_fbm(u, v, 48, 3, 4, 7211, gain=0.55)
    pit = pb.tile_fbm(u, v, 24, 16, 4, 7247, gain=0.58)
    # Subtle vertical ochre rust stain weeping down crevices
    rust_n = pb.tile_fbm(u, v, 16, 4, 3, 7297)
    rust_w = (1.0 - pb.smoothstep(0.02, 0.22, du)) * pb.smoothstep(0.45, 0.78, rust_n) * 0.45

    c_dark = np.array([0.16, 0.18, 0.21], dtype=np.float32)
    c_mid = np.array([0.38, 0.42, 0.47], dtype=np.float32)
    c_light = np.array([0.58, 0.62, 0.66], dtype=np.float32)
    c_ochre = np.array([0.62, 0.44, 0.30], dtype=np.float32)
    c_seam = np.array([0.08, 0.09, 0.11], dtype=np.float32)

    tone = np.clip(striation * 0.55 + pit * 0.45, 0.0, 1.0)
    alb = c_dark * (1.0 - tone[..., None]) + c_mid * tone[..., None]
    alb = alb * (0.88 + 0.24 * c_rand[..., None]) * facet_shade[..., None]
    # Crisp lighter highlight along facet ridge
    alb = alb * (1.0 - bevel_edge[..., None] * 0.28) + c_light * (bevel_edge[..., None] * 0.28)
    # Occasional warm weathered basalt face
    alb = alb * (1.0 - (c_warm > 0.62)[..., None] * 0.22) + c_ochre * ((c_warm > 0.62)[..., None] * 0.22)
    alb = alb * (1.0 - rust_w[..., None]) + c_ochre * rust_w[..., None]
    alb = c_seam * (1.0 - joint[..., None]) + alb * joint[..., None]
    alb = np.clip(alb, 0.06, 0.90)

    col_h = 0.25 * (c_rand - 0.5)
    ridge_h = (1.0 - np.abs(fu - flute_pos) * 1.4) * 0.32
    height = np.clip(0.35 + col_h + ridge_h + 0.18 * striation + 0.12 * pit - (1.0 - joint) * 0.72, 0.0, 1.0)
    normal = pb.height_to_normal(height, strength=6.5)
    rough = np.clip(0.76 + 0.18 * (1.0 - tone) + 0.08 * (1.0 - joint), 0.62, 0.98)
    return alb, normal, rough


def bake_basalt_hex(u, v):
    """6-sided basalt column ends (~0.6..1.2 m across), varied recess depth, crisp dark seams."""
    edge, cid, f1 = _hex_grid(u, v, cols=5, rows=6)
    # Warp edges slightly so stone breaks jaggedly instead of crisp vector polygons
    w_jit = (pb.tile_fbm(u, v, 32, 32, 3, 7331) - 0.5) * 0.012
    seam = pb.smoothstep(0.008, 0.026, edge + w_jit)
    rim_hi = (1.0 - pb.smoothstep(0.024, 0.048, edge + w_jit)) * seam

    c_depth = pb.hash2(cid, np.zeros_like(cid), 7351)  # each hex sits higher/deeper!
    c_warm = pb.hash2(cid, np.zeros_like(cid), 7393)
    gran = pb.tile_fbm(u, v, 28, 28, 4, 7417, gain=0.56)
    fine = pb.tile_fbm(u, v, 72, 72, 3, 7459, gain=0.58)
    tex = np.clip(gran * 0.62 + fine * 0.38, 0.0, 1.0)

    c_deep = np.array([0.16, 0.18, 0.22], dtype=np.float32)
    c_mid = np.array([0.36, 0.40, 0.45], dtype=np.float32)
    c_hi = np.array([0.62, 0.66, 0.70], dtype=np.float32)
    c_ochre = np.array([0.56, 0.42, 0.30], dtype=np.float32)
    c_crack = np.array([0.07, 0.08, 0.10], dtype=np.float32)

    # Strong step variation between neighboring hex column ends
    cell_shade = 0.62 + 0.58 * c_depth
    alb = (c_deep * (1.0 - tex[..., None]) + c_mid * tex[..., None]) * cell_shade[..., None]
    alb = alb * (1.0 - (c_warm > 0.68)[..., None] * 0.24) + (c_ochre * cell_shade[..., None]) * ((c_warm > 0.68)[..., None] * 0.24)
    # Crisp lighter beveled hex lip catching light
    alb = alb * (1.0 - rim_hi[..., None] * 0.42) + c_hi * (rim_hi[..., None] * 0.42)
    alb = c_crack * (1.0 - seam[..., None]) + alb * seam[..., None]
    alb = np.clip(alb, 0.06, 0.92)

    height = np.clip(0.32 + 0.38 * c_depth + 0.18 * tex - (1.0 - seam) * 0.78, 0.0, 1.0)
    normal = pb.height_to_normal(height, strength=7.2)
    rough = np.clip(0.76 + 0.18 * (1.0 - tex) + 0.08 * (1.0 - seam), 0.64, 0.98)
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
