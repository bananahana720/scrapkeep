"""Islands breakable #6: isle_cage_rope (0.6 x 8.0 x 0.6 m).

The vertical tarred hawser that holds a hanging cage, worn thin in the middle.
Contains three mutually-exclusive nodes: `Taut` (intact thick rope with bronze thimbles),
`Frayed` (thinned ragged center with loose strands), and `Cut` (snapped apart top & bottom).

Outputs:
  assets/models/world_three/isle_cage_rope.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def _add_thimbles(p):
    for hy in (0.28, 7.72):
        ring_g(p, "cast_bronze", 0.14, 0.28, 0.22, segs=10, at=(0.0, hy, 0.0), rot=(math.pi / 2, 0, 0), color=w3.C_BRONZE)
        w3.rope_coil(p, "tarred_rope", (0.0, hy + (0.28 if hy < 1.0 else -0.28), 0.0),
                     r_major=0.19, r_tube=0.052, turns=2, axis="y", color=w3.C_ROPE_DK)


def build():
    w3.setup_w3_slots()
    root = common.empty("isle_cage_rope")

    # Taut: intact thick laid rope running straight from y=0.0 to y=8.0 m
    taut = Part("Taut")
    w3.rope_cyl_uv(taut, "tarred_rope", 0.16, 7.80, 10, (0.0, 4.0, 0.0), color=w3.C_ROPE)
    _add_thimbles(taut)
    w3.finish_pivot(taut, (0.0, 0.0, 0.0), parent=root)

    # Frayed: visibly thinned waist in the middle (y=3.2..4.8) with splayed broken outer strands!
    frayed = Part("Frayed")
    w3.rope_cyl_uv(frayed, "tarred_rope", 0.16, 3.30, 10, (0.0, 1.65, 0.0), color=w3.C_ROPE)
    w3.rope_cyl_uv(frayed, "tarred_rope", 0.075, 1.75, 8, (0.0, 4.00, 0.0), color=w3.C_ROPE_LT)
    w3.rope_cyl_uv(frayed, "tarred_rope", 0.16, 3.30, 10, (0.0, 6.35, 0.0), color=w3.C_ROPE)
    for k in range(5):
        a = k * math.tau / 5
        w3.rope_poly(frayed, "tarred_rope", [
            (math.cos(a) * 0.12, 4.82, math.sin(a) * 0.12),
            (math.cos(a) * 0.28, 4.18, math.sin(a) * 0.28),
        ], r=0.036, segs=5, color=w3.C_ROPE_LT)
    _add_thimbles(frayed)
    w3.finish_pivot(frayed, (0.0, 0.0, 0.0), parent=root)

    # Cut: parted cleanly in the middle with two curled snapped tails
    cut = Part("Cut")
    w3.rope_cyl_uv(cut, "tarred_rope", 0.16, 3.05, 10, (0.0, 1.52, 0.0), color=w3.C_ROPE_DK)
    w3.rope_cyl_uv(cut, "tarred_rope", 0.16, 2.85, 10, (0.0, 6.57, 0.0), color=w3.C_ROPE_DK)
    w3.rope_poly(cut, "tarred_rope", [(0.0, 3.05, 0.0), (0.14, 3.36, 0.08), (0.24, 3.44, -0.06)], r=0.09, segs=6, color=w3.C_ROPE_LT)
    w3.rope_poly(cut, "tarred_rope", [(0.0, 5.15, 0.0), (-0.16, 4.78, -0.08), (-0.22, 4.52, 0.12)], r=0.09, segs=6, color=w3.C_ROPE_LT)
    _add_thimbles(cut)
    w3.finish_pivot(cut, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build(), "isle_cage_rope", max_tris=3000, max_draws=8)


if __name__ == "__main__":
    main()
