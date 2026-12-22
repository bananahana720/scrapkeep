"""Bake seamless tileable 1024x1024 `w1_concrete` and `w1_signal_orange` PBR sets.

- `w1_concrete`: poured board-formed dam/pier concrete with subtle horizontal lift seams,
  wood-form board grain marks, fine aggregate mottling, and hairline tie holes (zero brick/ashlar).
- `w1_signal_orange`: vivid painted signal-orange cloth/metal coating (no timber texture underneath),
  subtle brushed paint grain, slight sun fade & edge mottling for high 60 m readability.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_pbr_extras_bake.py
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import powerhouse_pbr_bake as pb  # noqa: E402

SIZE = pb.SIZE
OUT_DIR = pb.OUT_DIR


def bake_concrete(u, v):
    # Horizontal board-formed shuttering planks (8 boards per tile height)
    n_boards = 8
    bv = v * n_boards
    bi = np.floor(bv).astype(np.int64) % n_boards
    fb = bv - np.floor(bv)
    b_rand = pb.hash2(bi, np.zeros_like(bi), 5101)
    # Soft seam between horizontal formwork boards
    db = np.minimum(fb, 1.0 - fb)
    board_seam = pb.smoothstep(0.012, 0.045, db)

    # Stronger pour-lift line every tile (wraps cleanly at v=0)
    lift_d = np.minimum(v, 1.0 - v)
    lift_seam = pb.smoothstep(0.008, 0.026, lift_d)

    # Fine horizontal wood-form grain imprint + broad concrete aggregate mottling
    form_grain = pb.tile_fbm(u, v, 4, 48, 3, 5147, gain=0.52)
    agg_broad = pb.tile_fbm(u, v, 6, 6, 4, 5189, gain=0.55)
    agg_fine = pb.tile_fbm(u, v, 40, 40, 3, 5231, gain=0.58)
    drip_n = pb.tile_fbm(u, v, 18, 4, 3, 5279, gain=0.54)
    streaks = pb.smoothstep(0.58, 0.85, drip_n) * (1.0 - v * 0.4) * 0.14

    # Faint form-tie pin holes (2 per tile horizontally, spaced per lift)
    tie_dot = np.zeros_like(u, dtype=np.float32)
    for tx in (0.25, 0.75):
        for ty in (0.25, 0.75):
            dx = np.minimum(np.abs(u - tx), 1.0 - np.abs(u - tx))
            dy = np.minimum(np.abs(v - ty), 1.0 - np.abs(v - ty))
            dd = np.sqrt(dx * dx + dy * dy)
            tie_dot = np.maximum(tie_dot, 1.0 - pb.smoothstep(0.006, 0.012, dd))

    c_dk = np.array([0.52, 0.51, 0.48], dtype=np.float32)
    c_lt = np.array([0.74, 0.72, 0.67], dtype=np.float32)
    tone = np.clip(agg_broad * 0.52 + agg_fine * 0.28 + form_grain * 0.20, 0.0, 1.0)
    alb = c_dk * (1.0 - tone[..., None]) + c_lt * tone[..., None]
    alb *= (0.94 + 0.12 * b_rand[..., None])
    alb *= (0.80 + 0.20 * board_seam[..., None])
    alb *= (0.64 + 0.36 * lift_seam[..., None])
    alb *= (1.0 - streaks[..., None] - tie_dot[..., None] * 0.55)
    alb = np.clip(alb, 0.18, 0.92)

    height = 0.22 * agg_broad + 0.14 * agg_fine + 0.12 * form_grain - (1.0 - board_seam) * 0.26 - (1.0 - lift_seam) * 0.52 - tie_dot * 0.45
    normal = pb.height_to_normal(height, strength=3.6)
    rough = np.clip(0.84 + 0.12 * (1.0 - tone) + 0.06 * (1.0 - lift_seam), 0.72, 0.98)
    return alb, normal, rough


def bake_signal_orange(u, v):
    # Vivid industrial signal orange paint (reads immediately from 60+ m!)
    brush = pb.tile_fbm(u, v, 32, 6, 3, 6101, gain=0.52)
    mottle = pb.tile_fbm(u, v, 8, 8, 4, 6143, gain=0.54)
    c_deep = np.array([0.84, 0.24, 0.06], dtype=np.float32)
    c_hi = np.array([0.98, 0.44, 0.11], dtype=np.float32)
    t = np.clip(mottle * 0.65 + brush * 0.35, 0.0, 1.0)
    alb = c_deep * (1.0 - t[..., None]) + c_hi * t[..., None]
    alb = np.clip(alb, 0.0, 1.0)

    height = 0.18 * brush + 0.12 * mottle
    normal = pb.height_to_normal(height, strength=1.4)
    rough = np.clip(0.46 + 0.22 * (1.0 - t), 0.36, 0.74)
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
    save_set("w1_concrete", *bake_concrete(u, v))
    save_set("w1_signal_orange", *bake_signal_orange(u, v))


if __name__ == "__main__":
    main()
