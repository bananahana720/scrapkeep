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
    """Cool blue-grey volcanic basalt side: shallow horizontal cooling bands (10-30 cm) + cross-joints, NO wood streaks."""
    # Rippled horizontal cooling bands varying along V (~11 irregular bands per 2.4 m tile -> ~22 cm spacing!)
    w_v = (pb.tile_fbm(u, v, 4, 8, 3, 7103) - 0.5) * 0.032
    vw = np.mod(v + w_v, 1.0)
    band_low = 0.5 + 0.5 * np.sin(vw * math.tau * 9.0 + pb.tile_fbm(u, v, 3, 9, 2, 7121) * 1.8)
    band_hi = 0.5 + 0.5 * np.sin(vw * math.tau * 19.0 + pb.tile_fbm(u, v, 6, 16, 2, 7139) * 1.4)
    # Two clean occasional horizontal cross-joints where column cooled in steps
    cj = np.zeros_like(u, dtype=np.float32)
    for (jy, jw) in ((0.27, 0.011), (0.71, 0.009)):
        dy = np.minimum(np.abs(vw - jy), 1.0 - np.abs(vw - jy))
        cj = np.maximum(cj, 1.0 - pb.smoothstep(jw * 0.4, jw * 1.25, dy))
    # Subtle chipped lip highlight just above/below horizontal cross-joints
    lip = np.zeros_like(u, dtype=np.float32)
    for jy in (0.27, 0.71):
        dy = np.minimum(np.abs(vw - jy), 1.0 - np.abs(vw - jy))
        lip = np.maximum(lip, (1.0 - pb.smoothstep(0.011, 0.032, dy)) * (1.0 - cj))

    # Fine isotropic crystalline basalt grain & micro-vesicles (NO vertical streaks!)
    grain = pb.tile_fbm(u, v, 24, 24, 4, 7211, gain=0.58)
    fine = pb.tile_fbm(u, v, 64, 64, 3, 7247, gain=0.58)
    pits = pb.smoothstep(0.76, 0.88, pb.tile_fbm(u, v, 36, 36, 3, 7263))

    # Cool blue-grey basalt (renders ~(0.28, 0.29, 0.31) in Sinkhole shade, zero brown!)
    c_dark = np.array([0.40, 0.42, 0.47], dtype=np.float32)
    c_mid = np.array([0.52, 0.55, 0.60], dtype=np.float32)
    c_light = np.array([0.66, 0.69, 0.74], dtype=np.float32)
    c_joint = np.array([0.20, 0.22, 0.26], dtype=np.float32)
    c_rust = np.array([0.56, 0.39, 0.28], dtype=np.float32)

    tone = np.clip(grain * 0.48 + fine * 0.24 + band_low * 0.16 + band_hi * 0.12, 0.0, 1.0)
    alb = c_dark * (1.0 - tone[..., None]) + c_mid * tone[..., None]
    alb = alb * (1.0 - lip[..., None] * 0.32) + c_light * (lip[..., None] * 0.32)
    alb = alb * (1.0 - pits[..., None] * 0.22)
    # Thin rust run strictly along horizontal cross-joints (< 8% of surface!)
    rust_n = pb.tile_fbm(u, v, 10, 10, 3, 7297)
    rust_edge = np.clip(lip * pb.smoothstep(0.62, 0.86, rust_n) * 0.55, 0.0, 0.55)
    alb = alb * (1.0 - rust_edge[..., None]) + c_rust * rust_edge[..., None]
    alb = c_joint * cj[..., None] + alb * (1.0 - cj[..., None])
    alb = np.clip(alb, 0.18, 0.86)

    height = np.clip(
        0.38 + 0.18 * band_low + 0.12 * band_hi + 0.18 * grain + 0.10 * fine - pits * 0.24 - cj * 0.72,
        0.0,
        1.0,
    )
    normal = pb.height_to_normal(height, strength=5.8)
    rough = np.clip(0.80 + 0.14 * (1.0 - tone) + 0.06 * cj, 0.68, 0.96)
    return alb, normal, rough


def bake_basalt_hex(u, v):
    """Plain slightly dished cool-grey basalt column end (NO painted hex cracks inside 3D hex tops)."""
    grain = pb.tile_fbm(u, v, 18, 18, 4, 7417, gain=0.58)
    fine = pb.tile_fbm(u, v, 56, 56, 3, 7459, gain=0.58)
    # Subtle conchoidal dish variation (natural volcanic break face, zero tile seams!)
    dish = pb.tile_fbm(u, v, 3, 3, 3, 7481)
    pits = pb.smoothstep(0.76, 0.88, pb.tile_fbm(u, v, 32, 32, 3, 7499))

    c_dark = np.array([0.40, 0.42, 0.47], dtype=np.float32)
    c_mid = np.array([0.53, 0.56, 0.61], dtype=np.float32)
    c_hi = np.array([0.66, 0.69, 0.74], dtype=np.float32)
    c_rust = np.array([0.56, 0.40, 0.29], dtype=np.float32)

    tone = np.clip(grain * 0.46 + fine * 0.22 + dish * 0.32, 0.0, 1.0)
    alb = c_dark * (1.0 - tone[..., None]) + c_mid * tone[..., None]
    hi_m = pb.smoothstep(0.68, 0.90, dish * 0.65 + grain * 0.35) * 0.28
    alb = alb * (1.0 - hi_m[..., None]) + c_hi * hi_m[..., None]
    alb = alb * (1.0 - pits[..., None] * 0.20)
    # Tiny sparse rust specks (< 5% of surface)
    rust_m = pb.smoothstep(0.74, 0.90, pb.tile_fbm(u, v, 8, 8, 3, 7501)) * 0.32
    alb = alb * (1.0 - rust_m[..., None]) + c_rust * rust_m[..., None]
    alb = np.clip(alb, 0.18, 0.86)

    height = np.clip(0.36 + 0.34 * dish + 0.20 * grain + 0.10 * fine - pits * 0.24, 0.0, 1.0)
    normal = pb.height_to_normal(height, strength=4.8)
    rough = np.clip(0.80 + 0.14 * (1.0 - tone) + 0.06 * pits, 0.68, 0.96)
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
