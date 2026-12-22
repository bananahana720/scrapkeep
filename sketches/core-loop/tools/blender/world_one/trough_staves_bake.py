"""Bake seamless tileable 1024x1024 `trough_staves` PBR texture set in Blender.

Eight uneven redwood planks per 3.5 m tile, running along V with fine fibrous grain,
seasoning splits, occasional newer warmer replacement staves, iron fastener weep,
and soft white mineral crust streaks. Writes BOTH dry silver and wet dark albedos
into assets/textures/pbr/ so a shader can blend smoothly across the waterline.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/trough_staves_bake.py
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


def bake_trough_staves(u, v):
    # Eight planks across U (representing 3.5 m -> ~0.44 m wide stave faces, slightly varied widths via jitter)
    n_planks = 8
    jitter_edge = (pb.tile_fbm(u, v, 8, 2, 2, 4001) - 0.5) * 0.012
    pu = np.mod(u + jitter_edge * 0.25, 1.0) * n_planks
    pi = np.floor(pu).astype(np.int64) % n_planks
    fu = pu - np.floor(pu)

    p_rand = pb.hash2(pi, np.zeros_like(pi), 4019)
    p_rand2 = pb.hash2(pi, np.zeros_like(pi), 4057)
    # 2 of the 8 staves are newer warmer replacement planks!
    is_new = ((pi == 2) | (pi == 6)).astype(np.float32)

    # Irregular staggered end butt joints along V (subtle hairline, never repeating ruler bars)
    v_off = np.mod(v + p_rand * 0.81, 1.0)
    butt_d = np.minimum(v_off, 1.0 - v_off)
    butt_jit = (pb.tile_fbm(u, v, 48, 8, 2, 4099) - 0.5) * 0.006
    butt_seam = pb.smoothstep(0.002, 0.009, butt_d + butt_jit)

    # Plank edge chamfer seam
    du = np.minimum(fu, 1.0 - fu)
    seam_jit = (pb.tile_fbm(u, v, 64, 16, 3, 4127) - 0.5) * 0.010
    seam = pb.smoothstep(0.010, 0.036, du + seam_jit) * butt_seam

    # Multi-scale wood grain stretched along V (long continuous plank fibers)
    g_broad = pb.tile_fbm(u, v, 24, 2, 4, 4159, gain=0.55)
    g_med = pb.tile_fbm(u, v, 64, 4, 4, 4211, gain=0.56)
    g_fine = pb.tile_fbm(u, v, 192, 12, 3, 4261, gain=0.54)
    grain = np.clip(g_broad * 0.36 + g_med * 0.34 + g_fine * 0.30, 0.0, 1.0)
    pore = pb.smoothstep(0.64, 0.88, g_fine * 0.72 + g_med * 0.28)

    # Seasoning splits & cracks on old staves (rare on newer replacement staves)
    split_n = pb.tile_fbm(u, v, 160, 3, 3, 4339)
    splits = pb.smoothstep(0.76, 0.88, split_n) * seam * (1.0 - is_new * 0.85)

    # Subtle white mineral lime crust along plank seams where leaks ran for 30 years
    crust_n = pb.tile_fbm(u, v, 24, 6, 4, 4391)
    edge_near = 1.0 - pb.smoothstep(0.02, 0.14, du)
    crust = pb.smoothstep(0.46, 0.78, crust_n * 0.75 + (1.0 - grain) * 0.25) * edge_near * (1.0 - is_new * 0.75) * 0.58

    # Soft iron nail stains paired near staggered butt joints (where staves are spiked)
    nail_dot = np.zeros_like(u, dtype=np.float32)
    rust_stain = np.zeros_like(u, dtype=np.float32)
    drip_n = pb.tile_fbm(u, v, 64, 6, 3, 4441)
    for k in range(n_planks):
        pr = float(pb.hash2(np.array([k], dtype=np.int64), np.array([0], dtype=np.int64), 4019)[0])
        # butt joint sits at v == (1 - pr * 0.81) % 1.0
        bj_v = (1.0 - pr * 0.81) % 1.0
        for d_off in (-0.032, 0.032):
            for u_off in (0.28, 0.72):
                bx = (k + u_off) / n_planks
                by = (bj_v + d_off) % 1.0
                dx = np.minimum(np.abs(u - bx), 1.0 - np.abs(u - bx))
                dy_raw = by - v
                dy = np.mod(dy_raw + 0.5, 1.0) - 0.5
                dd = np.sqrt(dx * dx + dy * dy)
                nail_dot = np.maximum(nail_dot, 1.0 - pb.smoothstep(0.0032, 0.0062, dd))
                tail = np.where((dy_raw >= 0.0) & (dy_raw < 0.14), (1.0 - dy_raw / 0.14), 0.0)
                tail_w = np.where(dy_raw < -0.86, (1.0 - (dy_raw + 1.0) / 0.14), 0.0)
                rust_stain = np.maximum(rust_stain, np.maximum(tail, tail_w) * (1.0 - pb.smoothstep(0.003, 0.015, dx)) * (0.40 + 0.60 * drip_n))

    # --- DRY SILVER ALBEDO (sun-bleached old redwood + warmer newer replacements) ---
    c_silver_dk = np.array([0.40, 0.39, 0.37], dtype=np.float32)
    c_silver_lt = np.array([0.62, 0.60, 0.56], dtype=np.float32)
    c_new_dk = np.array([0.46, 0.32, 0.22], dtype=np.float32)
    c_new_lt = np.array([0.66, 0.49, 0.34], dtype=np.float32)
    c_crust = np.array([0.84, 0.83, 0.78], dtype=np.float32)
    c_rust = np.array([0.48, 0.22, 0.12], dtype=np.float32)
    c_iron = np.array([0.20, 0.19, 0.18], dtype=np.float32)

    old_dry = c_silver_dk * (1.0 - grain[..., None]) + c_silver_lt * grain[..., None]
    new_dry = c_new_dk * (1.0 - grain[..., None]) + c_new_lt * grain[..., None]
    dry = old_dry * (1.0 - is_new[..., None]) + new_dry * is_new[..., None]
    dry *= (0.86 + 0.24 * p_rand2[..., None] - pore[..., None] * 0.20)
    dry *= (0.56 + 0.44 * seam[..., None])
    dry *= (1.0 - splits[..., None] * 0.68)
    dry = dry * (1.0 - crust[..., None]) + c_crust * crust[..., None]
    dry = dry * (1.0 - rust_stain[..., None] * 0.72) + c_rust * (rust_stain[..., None] * 0.72)
    dry = dry * (1.0 - nail_dot[..., None]) + c_iron * nail_dot[..., None]

    # --- WET DARK ALBEDO (soaked trough bottom/sides: darkened, richer warm brown, subtle green-algae seam) ---
    c_wet_dk = np.array([0.13, 0.10, 0.08], dtype=np.float32)
    c_wet_lt = np.array([0.28, 0.22, 0.17], dtype=np.float32)
    c_wet_new_dk = np.array([0.20, 0.13, 0.09], dtype=np.float32)
    c_wet_new_lt = np.array([0.36, 0.25, 0.16], dtype=np.float32)
    c_moss = np.array([0.16, 0.22, 0.14], dtype=np.float32)
    c_iron_wet = np.array([0.07, 0.06, 0.05], dtype=np.float32)

    old_wet = c_wet_dk * (1.0 - grain[..., None]) + c_wet_lt * grain[..., None]
    new_wet = c_wet_new_dk * (1.0 - grain[..., None]) + c_wet_new_lt * grain[..., None]
    wet = old_wet * (1.0 - is_new[..., None]) + new_wet * is_new[..., None]
    wet *= (0.85 + 0.22 * p_rand2[..., None] - pore[..., None] * 0.22)
    wet *= (0.50 + 0.50 * seam[..., None])
    wet *= (1.0 - splits[..., None] * 0.72)
    wet = wet * (1.0 - edge_near[..., None] * 0.28) + c_moss * (edge_near[..., None] * 0.28)
    wet = wet * (1.0 - crust[..., None] * 0.45) + c_crust * (crust[..., None] * 0.30)
    wet = wet * (1.0 - rust_stain[..., None] * 0.55) + (c_rust * 0.50) * (rust_stain[..., None] * 0.55)
    wet = wet * (1.0 - nail_dot[..., None]) + c_iron_wet * nail_dot[..., None]

    # Shared normal & roughness (planks sit slightly proud unevenly!)
    plank_h = 0.08 * (p_rand - 0.5)
    height = 0.28 * grain + plank_h - pore * 0.24 - (1.0 - seam) * 0.58 - splits * 0.62 - nail_dot * 0.35 + crust * 0.18
    normal = pb.height_to_normal(height, strength=4.8)
    rough = 0.74 + 0.18 * (1.0 - grain) + 0.10 * crust + 0.06 * splits - 0.30 * nail_dot
    rough = np.clip(rough, 0.34, 0.98)
    return dry, wet, normal, rough


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    u = (xx.astype(np.float32) + 0.5) / SIZE
    v = (yy.astype(np.float32) + 0.5) / SIZE
    dry, wet, normal, rough = bake_trough_staves(u, v)
    base = os.path.join(OUT_DIR, "w1_trough_staves")
    pb.save_raw_png(base + "_albedo.png", dry)
    pb.save_raw_png(base + "_wet_albedo.png", wet)
    pb.save_raw_png(base + "_normal.png", normal)
    pb.save_raw_png(base + "_roughness.png", rough)
    for tag, arr in (("dry", dry), ("wet", wet)):
        su = float(np.mean(np.abs(arr[:, 0] - arr[:, -1])))
        sv = float(np.mean(np.abs(arr[0, :] - arr[-1, :])))
        print(f"BAKED w1_trough_staves_{tag} (1024x1024) wrap_diff u={su:.4f} v={sv:.4f}")


if __name__ == "__main__":
    main()
