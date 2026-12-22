"""Highdraft kit piece: hd_mast (35.0 m high).

A tall tapered pale-ash mast spar with laminated rope whipping collars, bolted bronze
mast cap and cross-trees, four taut tarred stays anchored with bronze shackles on timber
footing blocks, a small top pennant, and one caged amber Lamp beacon.

Outputs:
  assets/models/world_three/hd_mast.glb
  assets/models/world_three/hd_mast_lod1.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_mast")
    base = Part("Mast")

    # Stepped octagonal deck footing collar anchoring the mast base
    gcyl(base, "deck", 2.15, 1.75, 1.05, segs=8, at=(0.0, 0.52, 0.0), color=w3.C_DECK_DK)
    # Tapered pale-ash mast spar rising cleanly to y = 34.4 m (built in 3 banded segments)
    gcyl(base, "deck", 0.92, 0.72, 12.0, segs=12, at=(0.0, 6.80, 0.0), color=w3.C_DECK)
    gcyl(base, "deck", 0.72, 0.50, 12.0, segs=12, at=(0.0, 18.60, 0.0), color=w3.C_DECK_LT)
    gcyl(base, "deck", 0.50, 0.30, 10.0, segs=10, at=(0.0, 29.40, 0.0), color=w3.C_DECK)

    # Periodic rope whipping bands binding the spar
    for hy, rr in ((4.5, 0.88), (10.5, 0.78), (16.5, 0.67), (22.5, 0.56), (27.8, 0.48)):
        w3.rope_coil(base, "rope", (0.0, hy, 0.0), r_major=rr, r_tube=0.095, turns=2, axis="y", color=w3.C_ROPE_DK)

    # Cross-tree spreader bars at y = 24.5 m and cast bronze mast cap crown at y = 33.8 m
    cbox(base, "ash_beam", (7.6, 0.52, 0.58), (0.0, 24.5, 0.0), w3.C_DECK_DK, ch=0.04)
    cbox(base, "ash_beam", (0.58, 0.52, 7.6), (0.0, 24.5, 0.0), w3.C_DECK_DK, ch=0.04)
    gcyl(base, "cast_bronze", 0.68, 0.46, 1.35, segs=10, at=(0.0, 33.6, 0.0), color=w3.C_BRONZE_DK)
    gcyl(base, "cast_bronze", 0.20, 0.12, 1.15, segs=8, at=(0.0, 34.45, 0.0), color=w3.C_BRONZE_LT)

    # Four taut tarred guy stays sweeping from cross-tree/cap to cast bronze shackles on footing blocks
    stay_r = 7.4
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        fx, fz = math.cos(a) * stay_r, math.sin(a) * stay_r
        sx, sz = math.cos(a) * 3.1, math.sin(a) * 3.1
        cbox(base, "ash_planks", (1.20, 0.72, 1.20), (fx, 0.36, fz), w3.C_DECK_DK, ch=0.04)
        w3.shackle(base, (fx, 0.74, fz), rot=(0, -a, 0), s=1.45, slot="cast_bronze", color=w3.C_BRONZE)
        w3.rope_poly(base, "tarred_rope", [(fx, 0.32, fz), (sx, 24.5, sz), (math.cos(a) * 0.35, 33.1, math.sin(a) * 0.35)],
                     r=0.125, segs=6, color=w3.C_ROPE_DK)

    # Striped fluttering masthead pennant vane (gives instant Highdraft directionality from 300 m)
    w3.canvas_sheet(base, "canvas", (0.35, 31.2, 0.0), (5.85, 31.8, -0.55), (5.45, 33.1, -0.45), (0.35, 33.3, 0.0),
                    thick=0.14, sag=0.28, nx=6, nz=3, stripe_v=1, stripe_col=w3.C_STRIPE, sag_dir=(0, 0, 1))

    # Caged amber masthead Lamp beacon
    lamp_p = Part("Lamp")
    w3.add_caged_lamp_w3(base, lamp_p, (0.0, 33.75, 0.65), r=0.48, depth=0.34, facing_z=True, cage_slot="cast_bronze")

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (0.0, 33.75, 0.65), parent=root, weather=False)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_mast", max_tris=12000, max_draws=8)
    w3.make_lod1_copy(root, "hd_mast", ratio=0.45, max_tris=5000, max_draws=8)


if __name__ == "__main__":
    main()
