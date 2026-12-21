"""Generate seamless tileable 1024x1024 World 1 redwood `timber` PBR texture set in Blender.

Old square-sawn redwood that has stood in water:
- Fine irregular fibrous grain running strictly one way (along V), zero sine-wave stripes or repeating knots
- Sun-bleached silver-grey weathered veil woven into warm aged redwood heartwood
- Hairline seasoning checks/splits at staggered ends
- Subtle iron bolt holes (only two, asymmetrically placed) with soft feathered rust weeping downward
- Top silver-grey bleach & low wet darkening are applied in W1_ARCH_SHADER_CODE (kind_id 14).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/timber_pbr_bake.py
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


def bake_timber(u, v):
    # Three wide rough-sawn heavy timbers (1024 -> ~340 px each) with subtle irregular seams
    planks = 3
    pu = u * planks
    pi = np.floor(pu).astype(np.int64) % planks
    fu = pu - np.floor(pu)
    p_rand = pb.hash2(pi, np.zeros_like(pi), 3011)
    p_rand2 = pb.hash2(pi, np.zeros_like(pi), 3089)

    # Organic ragged bevelled edge seam (never a thick black ruler line!)
    seam_jit = (pb.tile_fbm(u, v, 32, 8, 3, 3121) - 0.5) * 0.008
    du = np.minimum(fu, 1.0 - fu)
    seam = pb.smoothstep(0.002, 0.012, du + seam_jit)

    # High-detail multi-scale anisotropic wood grain running strictly along V (stretched 8x-14x vertically!)
    g_broad = pb.tile_fbm(u, v, 14, 2, 4, 3163, gain=0.55)
    g_med = pb.tile_fbm(u, v, 40, 4, 4, 3209, gain=0.58)
    g_fine = pb.tile_fbm(u, v, 128, 12, 3, 3271, gain=0.55)
    g_splint = pb.tile_fbm(u, v, 200, 16, 2, 3329, gain=0.5)
    # Fine subtle growth lines using heavily warped domain noise (zero repeating sine stripes or knots!)
    grain = np.clip(g_broad * 0.34 + g_med * 0.32 + g_fine * 0.22 + g_splint * 0.12, 0.0, 1.0)
    # Faint dark latewood pores/fibers
    pore = pb.smoothstep(0.62, 0.86, g_fine * 0.65 + g_splint * 0.35)

    # Natural weathered silver-grey patches along fibers (old wet-dry exposed redwood)
    weather = pb.tile_fbm(u, v, 10, 2, 4, 3391)
    silver_mask = pb.smoothstep(0.46, 0.80, weather * 0.72 + g_med * 0.28) * 0.52

    # Fine vertical seasoning checks / cracks tapering out from staggered plank ends
    butt_v = np.mod(v + p_rand * 0.73, 1.0)
    end_zone = np.maximum(1.0 - pb.smoothstep(0.0, 0.20, butt_v), pb.smoothstep(0.82, 1.0, butt_v))
    check_n = pb.tile_fbm(u, v, 96, 4, 3, 3449)
    checks = pb.smoothstep(0.70, 0.82, check_n) * end_zone * seam
    # Subtle faint horizontal end-check crease (no thick dark bar!)
    butt_d = np.minimum(butt_v, 1.0 - butt_v)
    butt_seam = pb.smoothstep(0.001, 0.0045, butt_d)

    # Two asymmetric small weathered iron bolt holes with soft downward rust weeping along fibers
    bolt_hole = np.zeros_like(u, dtype=np.float32)
    rust_weep = np.zeros_like(u, dtype=np.float32)
    drip_n = pb.tile_fbm(u, v, 48, 4, 3, 3541)
    for bx, by in ((0.18, 0.34), (0.81, 0.71)):
        dx = np.minimum(np.abs(u - bx), 1.0 - np.abs(u - bx))
        dy_raw = by - v
        dy = np.mod(dy_raw + 0.5, 1.0) - 0.5
        dd = np.sqrt(dx * dx + dy * dy)
        bolt_hole = np.maximum(bolt_hole, 1.0 - pb.smoothstep(0.006, 0.011, dd))
        below = pb.smoothstep(0.0, 0.015, dy_raw) * (1.0 - pb.smoothstep(0.025, 0.26, dy_raw))
        below_w = np.where(dy_raw < -0.5, pb.smoothstep(0.0, 0.015, dy_raw + 1.0) * (1.0 - pb.smoothstep(0.025, 0.26, dy_raw + 1.0)), 0.0)
        tail = np.maximum(below, below_w)
        side_f = 1.0 - pb.smoothstep(0.003, 0.022, dx)
        rust_weep = np.maximum(rust_weep, tail * side_f * (0.40 + 0.60 * drip_n))

    # Sunlit aged square-sawn redwood palette (bright mid-tone so vertex colors & shader tint cleanly)
    c_rw_dark = np.array([0.42, 0.27, 0.19], dtype=np.float32)
    c_rw_warm = np.array([0.62, 0.43, 0.31], dtype=np.float32)
    c_silver = np.array([0.62, 0.60, 0.56], dtype=np.float32)
    c_rust = np.array([0.52, 0.25, 0.14], dtype=np.float32)
    c_iron = np.array([0.22, 0.20, 0.19], dtype=np.float32)

    wood = c_rw_dark[None, None, :] * (1.0 - grain[..., None]) + c_rw_warm[None, None, :] * grain[..., None]
    wood *= (0.90 + 0.18 * p_rand2[..., None] - pore[..., None] * 0.16)
    wood = wood * (1.0 - silver_mask[..., None]) + c_silver[None, None, :] * silver_mask[..., None]

    # Subtle plank & end seams + dark seasoning checks
    wood *= (0.58 + 0.42 * seam[..., None])
    wood *= (0.74 + 0.26 * butt_seam[..., None])
    wood *= (1.0 - checks[..., None] * 0.68)

    # Rust weeping & iron bolt hole
    wood = wood * (1.0 - rust_weep[..., None] * 0.72) + c_rust[None, None, :] * (rust_weep[..., None] * 0.72)
    wood = wood * (1.0 - bolt_hole[..., None]) + c_iron[None, None, :] * bolt_hole[..., None]

    height = (
        0.26 * grain
        + 0.12 * g_splint
        - pore * 0.22
        - (1.0 - seam) * 0.55
        - (1.0 - butt_seam) * 0.28
        - checks * 0.62
        - bolt_hole * 0.32
    )
    normal = pb.height_to_normal(height, strength=4.5)
    rough = 0.76 + 0.16 * (1.0 - grain) + 0.08 * silver_mask + 0.08 * checks - 0.32 * bolt_hole
    rough = np.clip(rough, 0.40, 0.98)
    return wood, normal, rough


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    u = (xx.astype(np.float32) + 0.5) / SIZE
    v = (yy.astype(np.float32) + 0.5) / SIZE
    albedo, normal, rough = bake_timber(u, v)
    base = os.path.join(OUT_DIR, "w1_timber")
    pb.save_raw_png(base + "_albedo.png", albedo)
    pb.save_raw_png(base + "_normal.png", normal)
    pb.save_raw_png(base + "_roughness.png", rough)
    su = float(np.mean(np.abs(albedo[:, 0] - albedo[:, -1])))
    sv = float(np.mean(np.abs(albedo[0, :] - albedo[-1, :])))
    print(f"BAKED w1_timber (1024x1024) wrap_diff u={su:.4f} v={sv:.4f}")


if __name__ == "__main__":
    main()
