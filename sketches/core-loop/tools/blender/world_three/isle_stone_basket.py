"""Islands breakable #5: isle_stone_basket (3.0 x 3.4 x 3.0 m).

A big woven/slatted ash-wood basket of pale cloud stones hanging from a forged
cast-bronze suspension hook (`Hook`) over the deck's edge.
`_empty`: the basket tipped upside down on the deck with spilled cloud stones around it.

Outputs:
  assets/models/world_three/isle_stone_basket.glb
  assets/models/world_three/isle_stone_basket_empty.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def build_whole():
    w3.setup_w3_slots()
    root = common.empty("isle_stone_basket")

    base = Part("Base")
    # Stout slatted ash basket bound with cast-bronze hoops & heaped cloud stone mound
    w3.stone_basket(base, (0.0, 0.0, 0.0), r_top=1.42, r_bot=1.08, h=1.78, seed=41, slot="ash_spar", hoop_slot="cast_bronze")
    # Four tarred sling ropes converging upward to the forged bronze hook eye at y = 2.95 m
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        w3.rope_poly(base, "tarred_rope", [
            (math.cos(a) * 1.38, 1.62, math.sin(a) * 1.38),
            (math.cos(a) * 0.16, 2.90, math.sin(a) * 0.16),
        ], r=0.075, segs=6, color=w3.C_ROPE_DK)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)

    # Hook: heavy forged cast-bronze hanging hook pivoted cleanly at top ring (0, 3.05, 0)
    hook = Part("Hook")
    ring_g(hook, "cast_bronze", 0.16, 0.28, 0.12, segs=12, at=(0.0, 2.96, 0.0), rot=(math.pi / 2, 0, 0), color=w3.C_BRONZE)
    ring_g(hook, "cast_bronze", 0.14, 0.26, 0.12, segs=12, at=(0.0, 3.24, 0.0), rot=(math.pi / 2, 0, 0),
           color=w3.C_BRONZE_LT, arc=(-0.4, math.pi * 1.35))
    w3.finish_pivot(hook, (0.0, 3.05, 0.0), parent=root)
    return root


def build_empty():
    w3.setup_w3_slots()
    root = common.empty("isle_stone_basket_empty")
    base = Part("Base")
    # Inverted empty basket sitting rim-down on deck (y=0.0 .. 1.72 m)
    gcyl(base, "ash_planks", 1.06, 1.08, 0.14, segs=10, at=(0.0, 1.68, 0.0), color=w3.C_DECK_DK)
    for k in range(10):
        a = k * math.tau / 10
        gbeam(base, "ash_spar", (math.cos(a) * 1.38, 0.10, math.sin(a) * 1.38),
              (math.cos(a) * 1.04, 1.64, math.sin(a) * 1.04), 0.16, w3.C_DECK if k % 2 else w3.C_DECK_LT)
    for frac in (0.12, 0.50, 0.88):
        rr = 1.38 + (1.04 - 1.38) * frac
        ring_g(base, "cast_bronze", rr - 0.05, rr + 0.05, 0.10, segs=12, at=(0.0, 0.10 + 1.54 * frac, 0.0), color=w3.C_BRONZE_DK)
    # Three spilled angular cloud stones resting flush outside the rim
    for sx, sz, rr in ((1.62, 0.55, 0.28), (-1.55, -0.42, 0.24), (0.68, 1.55, 0.22)):
        gcyl(base, "canvas", rr * 1.1, rr * 0.72, rr * 1.15, segs=7, at=(sx, rr * 0.72, sz), rot=(0.14, 0.4, 0.10), color=w3.C_STONE)
    min_z = min(v.co.z for v in base.bm.verts)
    if min_z < 0.0:
        for v in base.bm.verts:
            v.co.z -= min_z
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build_whole(), "isle_stone_basket", max_tris=4000, max_draws=8)
    w3.export_w3(build_empty(), "isle_stone_basket_empty", is_remains=True, max_tris=2000, max_draws=6)


if __name__ == "__main__":
    main()
