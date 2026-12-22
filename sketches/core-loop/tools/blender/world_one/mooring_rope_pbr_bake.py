"""Bake seamless tileable 512x512 pale dry 3-strand mooring rope PBR set for World 1 barge yard.

Writes:
  sketches/core-loop/assets/textures/pbr/w1_mooring_rope_{albedo,normal,roughness}.png

Contract:
  - 3-strand helical laid manila/hemp rope running along V (wraps seamlessly around U in [0, 1]).
  - Pale sun-bleached dry hemp against deep dark twist creases so tight mooring ropes pop at 60-150 m
    against dark redwood timber and rusted steel barges.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/mooring_rope_pbr_bake.py
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import powerhouse_pbr_bake as pb  # noqa: E402

SIZE = 512
OUT_DIR = pb.OUT_DIR


def bake_mooring_rope(u, v):
    # Subtle organic strand wander (periodic in both U and V!)
    warp = (pb.tile_fbm(u, v, 4, 4, 2, 9103) - 0.5) * 0.018
    # 3 helical strands making 2 full turns per V tile -> crisp steep diagonal lay matching real hawser
    t = 3.0 * u - 2.0 * v + warp
    s_frac = np.mod(t, 1.0)
    x_s = (s_frac - 0.5) * 2.0
    strand_cyl = np.sqrt(np.clip(1.0 - x_s * x_s, 0.0, 1.0))
    ao_cyl = np.power(np.clip(strand_cyl, 0.0, 1.0), 1.15)
    valley = 1.0 - pb.smoothstep(0.05, 0.28, strand_cyl)

    # Fine spun hemp yarns twisted inside each strand
    yarn_t = 9.0 * t + 3.0 * v + (pb.tile_fbm(u, v, 16, 16, 2, 9157) - 0.5) * 0.20
    yarn_f = np.abs(np.sin(yarn_t * math.pi))
    yarn_h = np.power(np.clip(yarn_f, 0.0, 1.0), 0.72)
    yarn_groove = 1.0 - pb.smoothstep(0.08, 0.30, yarn_f)

    fiber_n = pb.tile_fbm(u, v, 48, 32, 3, 9209, gain=0.56)
    bleach_n = pb.tile_fbm(u, v, 6, 4, 3, 9277, gain=0.52)
    salt_fade = pb.smoothstep(0.45, 0.85, bleach_n)

    # Pale dry sun-bleached manila/hemp palette (bright crown, crisp warm shadows in twist valleys)
    c_valley = np.array([0.22, 0.17, 0.11], dtype=np.float32)
    c_hemp_dk = np.array([0.52, 0.43, 0.29], dtype=np.float32)
    c_hemp_mid = np.array([0.74, 0.65, 0.48], dtype=np.float32)
    c_hemp_hi = np.array([0.89, 0.82, 0.66], dtype=np.float32)

    lit = np.clip(ao_cyl * 0.76 + yarn_h * 0.18 + (fiber_n - 0.5) * 0.14, 0.0, 1.0)
    col = c_hemp_dk * (1.0 - lit[..., None]) + c_hemp_mid * lit[..., None]
    hi_mask = pb.smoothstep(0.54, 0.92, ao_cyl * (0.76 + 0.38 * yarn_h) * (0.78 + 0.34 * salt_fade))
    col = col * (1.0 - hi_mask[..., None] * 0.74) + c_hemp_hi * (hi_mask[..., None] * 0.74)
    col *= (1.0 - yarn_groove[..., None] * 0.22)
    col = col * (1.0 - valley[..., None] * 0.88) + c_valley * (valley[..., None] * 0.88)
    col = np.clip(col, 0.08, 0.96)

    height = 0.78 * strand_cyl + 0.14 * yarn_h + 0.06 * fiber_n - 0.18 * valley - 0.06 * yarn_groove
    normal = pb.height_to_normal(height, strength=5.4)
    rough = np.clip(0.84 + 0.10 * (1.0 - hi_mask) + 0.06 * fiber_n - 0.05 * salt_fade, 0.72, 0.98)
    return col, normal, rough


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    u = (xx.astype(np.float32) + 0.5) / SIZE
    v = (yy.astype(np.float32) + 0.5) / SIZE
    alb, normal, rough = bake_mooring_rope(u, v)
    base = os.path.join(OUT_DIR, "w1_mooring_rope")
    pb.save_raw_png(base + "_albedo.png", alb)
    pb.save_raw_png(base + "_normal.png", normal)
    pb.save_raw_png(base + "_roughness.png", rough)
    su = float(np.mean(np.abs(alb[:, 0] - alb[:, -1])))
    sv = float(np.mean(np.abs(alb[0, :] - alb[-1, :])))
    print(f"BAKED w1_mooring_rope ({SIZE}x{SIZE}) wrap_diff u={su:.4f} v={sv:.4f}")


if __name__ == "__main__":
    main()
