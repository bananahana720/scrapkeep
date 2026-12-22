"""Islands breakable #2: isle_rope_spool (3.0 x 3.0 x 2.0 m).

A big wooden rope spool half full of thick tarred laid hawser. Whole object — rolls
cleanly when rammed by the ball.

Outputs:
  assets/models/world_three/isle_rope_spool.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("isle_rope_spool")
    base = Part("Base")

    # Twin big spoked pale-ash flanges (3.0 m diameter, 2.0 m wide along X so it rolls along Z!)
    rx = (0, math.pi / 2, 0)
    for sx in (-0.90, 0.90):
        w3.spoked_wheel(base, "ash_beam", (sx, 1.50, 0.0), axis="x", r_out=1.50, rim_w=0.22, rim_d=0.18,
                        spokes=8, hub_r=0.34, color=w3.C_DECK_LT, rim_col=w3.C_BRONZE, rim_slot="cast_bronze")
        # Inner wooden flange cheek disk for solid side read
        ring_g(base, "ash_planks", 0.34, 1.32, 0.12, segs=18, at=(sx - (0.06 if sx > 0 else -0.06), 1.50, 0.0),
               rot=rx, color=w3.C_DECK)
    # Axle tube bore collar
    gcyl(base, "cast_bronze", 0.30, 0.30, 2.02, segs=12, at=(0.0, 1.50, 0.0), rot=rx, color=w3.C_BRONZE_DK)
    # Core half-full of thick tarred laid hemp hawser
    w3.rope_cyl_uv(base, "tarred_rope", 0.78, 1.72, 16, (0.0, 1.50, 0.0), rot=rx, color=w3.C_ROPE)
    w3.rope_coil(base, "tarred_rope", (0.0, 1.50, 0.0), r_major=0.88, r_tube=0.10, turns=6, axis="x", color=w3.C_ROPE_LT)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build(), "isle_rope_spool", max_tris=4000, max_draws=6)


if __name__ == "__main__":
    main()
