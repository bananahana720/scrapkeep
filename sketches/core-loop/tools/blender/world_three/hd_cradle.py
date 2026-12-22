"""Highdraft kit piece: hd_cradle (28.0 m across X, 10.0 m high Y).

The Crown thrower: a wide sprung frame supporting an iron/bronze ball cradle on twin
curved laminated spring arcs, one big amber Lamp beacon, and an Arm node pivoted
exactly on its horizontal axle pin so it swings upward to launch the player.

Nodes:
  Base (deck + bronze sprung frame & landing chute)
  Arm (pivoted at horizontal throw axle (0.0, 2.85, 0.0), axis +X)
  Lamp (large crowned amber beacon above the forward frame arch)

Outputs:
  assets/models/world_three/hd_cradle.glb
  assets/models/world_three/hd_cradle_lod1.glb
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
    root = common.empty("hd_cradle")

    base = Part("Base")
    # Wide twin sprung wing frames spanning X = -14.0 .. +14.0 (28 m across!)
    for sx in (-1.0, 1.0):
        # Outer ground sled deck & anchor pad
        cbox(base, "deck", (9.2, 0.72, 6.4), (sx * 9.3, 0.36, 0.0), w3.C_DECK_DK, ch=0.06)
        # Tall outer spring-tower arch posts reaching up to y = 8.4 m
        gbeam(base, "deck", (sx * 13.0, 0.65, -2.1), (sx * 8.4, 8.2, -0.5), 0.72, w3.C_DECK)
        gbeam(base, "deck", (sx * 13.0, 0.65, 2.1), (sx * 8.4, 8.2, 0.5), 0.72, w3.C_DECK_LT)
        # Heavy angled knee-struts bracing the central axle bearings
        gbeam(base, "deck", (sx * 8.4, 8.2, 0.0), (sx * 4.4, 2.85, 0.0), 0.58, w3.C_DECK_DK)
        cbox(base, "bronze", (1.65, 2.45, 2.85), (sx * 4.2, 2.25, 0.0), w3.C_BRONZE_DK, ch=0.08)
        # Curved bronze leaf-spring arc underneath each wing tension arm
        ring_g(base, "bronze", 4.6, 5.25, 0.62, segs=16, at=(sx * 8.2, 0.85, 0.0),
               rot=(math.pi / 2, 0, 0), color=w3.C_BRONZE, arc=(0.0, math.pi * 0.75))
        # Tension cables anchoring wing tips to base
        w3.rope_poly(base, "rope", [(sx * 8.4, 8.15, 0.0), (sx * 13.2, 1.05, 0.0)], r=0.14, segs=6, color=w3.C_ROPE_DK)
    # Central flush roll-in deck apron beneath the cradle arm
    cbox(base, "deck", (9.4, 0.36, 7.6), (0.0, 0.18, 0.0), w3.C_DECK, ch=0.04)
    # Sweeping overhead rear gantry arch tying both spring towers together (y = 9.2 m)
    gbeam(base, "bronze", (-8.4, 8.2, 0.0), (0.0, 9.45, -1.65), 0.68, w3.C_BRONZE_DK)
    gbeam(base, "bronze", (8.4, 8.2, 0.0), (0.0, 9.45, -1.65), 0.68, w3.C_BRONZE_DK)
    # Sailcloth tension banner tied solidly to both rear gantry struts & arch apex
    w3.canvas_sheet(base, "canvas", (-6.2, 5.8, -1.75), (6.2, 5.8, -1.75), (6.2, 8.2, -1.45), (-6.2, 8.2, -1.45),
                    thick=0.22, sag=-0.22, nx=8, nz=3, stripe_v=1, stripe_col=w3.C_STRIPE)
    for sx in (-1.0, 1.0):
        gbeam(base, "bronze", (sx * 8.2, 8.1, -0.15), (sx * 6.0, 8.1, -1.45), 0.34, w3.C_BRONZE_DK)
        gbeam(base, "bronze", (sx * 6.0, 5.8, -1.75), (sx * 8.2, 5.8, -0.45), 0.28, w3.C_BRONZE_DK)
        gbeam(base, "bronze", (sx * 5.8, 8.1, -1.45), (sx * 2.4, 8.9, -1.55), 0.26, w3.C_BRONZE)

    # Big iconic amber thrower Lamp beacon right at the apex of the arch
    lamp_p = Part("Lamp")
    w3.add_caged_lamp_w3(base, lamp_p, (0.0, 9.35, -0.75), r=0.92, depth=0.62, facing_z=True, cage_slot="bronze")

    # Arm: pivoted EXACTLY at the central horizontal throw axle (0.0, 2.85, 0.0), axis +X!
    arm = Part("Arm")
    # Heavy bronze axle shaft spanning both bearings
    gcyl(arm, "bronze", 0.42, 0.42, 9.2, segs=12, at=(0.0, 2.85, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_BRONZE_DK)
    # Twin long curved thrower boom ribs holding the ball pocket forward (+Z)
    for sx in (-1.95, 1.95):
        gbeam(arm, "bronze", (sx, 2.85, 0.0), (sx, 1.65, 3.35), 0.42, w3.C_BRONZE)
        gbeam(arm, "bronze", (sx, 1.65, 3.35), (sx, 3.05, 5.25), 0.36, w3.C_BRONZE_LT)
        # Rear strut connecting counterweight directly into the axle shaft!
        gbeam(arm, "bronze", (sx * 0.72, 2.85, 0.0), (sx * 0.72, 3.45, -2.15), 0.38, w3.C_BRONZE)
    # Ribbed bronze cradle basket floor sized cleanly around a 2 m ball
    cbox(arm, "bronze", (4.15, 0.34, 3.25), (0.0, 1.38, 2.95), w3.C_BRONZE_DK, ch=0.05)
    for rz in (1.75, 2.95, 4.15):
        cbox(arm, "bronze", (4.25, 0.24, 0.32), (0.0, 1.62, rz), w3.C_BRONZE_LT, ch=0.03)
    # Rear counterweight arm behind axle
    cbox(arm, "bronze", (3.6, 0.95, 1.45), (0.0, 3.45, -2.15), w3.C_BRONZE_DK, ch=0.06)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(arm, (0.0, 2.85, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (0.0, 9.35, -0.75), parent=root, weather=False)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_cradle", max_tris=12000, max_draws=10)
    w3.make_lod1_copy(root, "hd_cradle", ratio=0.45, max_tris=5000, max_draws=10)


if __name__ == "__main__":
    main()
