"""Crown breakable #1: crown_lacing_peg (1.2 x 2.5 x 1.2 m).

A fat tapered pale-ash peg driven at a slight angle through a cast-bronze canvas grommet,
with a taut tarred rope (`RopeTight`) or slack dropped rope (`RopeLoose`) — one shown at a time.
`_broken`: splintered short ash stump inside the torn grommet ring with a frayed rope stub.

Outputs:
  assets/models/world_three/crown_lacing_peg.glb
  assets/models/world_three/crown_lacing_peg_broken.glb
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
    root = common.empty("crown_lacing_peg")

    base = Part("Base")
    # Heavy cast-bronze canvas grommet plate seated flush on ground (canvas edge lies under it)
    ring_g(base, "cast_bronze", 0.34, 0.58, 0.16, segs=14, at=(0.0, 0.08, 0.0), color=w3.C_BRONZE_DK)
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        w3.hex_bolt(base, "cast_bronze", (math.cos(a) * 0.46, 0.16, math.sin(a) * 0.46), (0, 1, 0), r=0.055, h=0.04)
    # Fat tapered pale-ash peg leaning slightly backward (-Z) against the rope pull
    gbeam(base, "ash_spar", (0.0, 0.0, 0.10), (0.0, 2.38, -0.28), 0.44, w3.C_DECK)
    # Mallet-mushroomed top cap & bronze ferrule collar to prevent splitting
    gcyl(base, "cast_bronze", 0.26, 0.27, 0.20, segs=10, at=(0.0, 2.26, -0.26), rot=(-0.16, 0, 0), color=w3.C_BRONZE)
    gcyl(base, "ash_spar", 0.29, 0.23, 0.22, segs=10, at=(0.0, 2.42, -0.29), rot=(-0.16, 0, 0), color=w3.C_DECK_LT)
    # Heavy lashing wraps seated around the waist where the straining rope pulls
    w3.rope_coil(base, "tarred_rope", (0.0, 1.32, -0.10), r_major=0.25, r_tube=0.058, turns=3, axis="y", color=w3.C_ROPE_DK)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)

    # RopeTight: straining taut tarred hawser sweeping forward (+Z) / slightly up
    tight = Part("RopeTight")
    w3.rope_poly(tight, "tarred_rope", [(0.0, 1.35, -0.02), (0.0, 1.48, 0.56)], r=0.068, segs=7, color=w3.C_ROPE_LT)
    w3.finish_pivot(tight, (0.0, 1.35, -0.02), parent=root)

    # RopeLoose: slack fallen loop hanging limp down onto the deck
    loose = Part("RopeLoose")
    w3.rope_poly(loose, "tarred_rope", [(0.0, 1.28, -0.02), (0.06, 0.72, 0.22), (0.18, 0.14, 0.44), (0.02, 0.08, 0.58)], r=0.066, segs=7, color=w3.C_ROPE)
    w3.finish_pivot(loose, (0.0, 1.28, -0.02), parent=root)
    return root


def build_broken():
    w3.setup_w3_slots()
    root = common.empty("crown_lacing_peg_broken")
    base = Part("Base")
    ring_g(base, "cast_bronze", 0.34, 0.58, 0.14, segs=14, at=(0.0, 0.07, 0.0), color=w3.C_BRONZE_DK)
    # Jagged short splintered stump (keeps center <= 0.65 m)
    gbeam(base, "ash_spar", (0.0, 0.06, 0.08), (0.04, 0.62, -0.10), 0.40, w3.C_DECK_DK)
    gbeam(base, "ash_spar", (-0.09, 0.48, -0.05), (-0.12, 0.74, -0.12), 0.16, w3.C_DECK_LT)
    # Snapped stub of rope trailing off the grommet edge
    w3.rope_poly(base, "tarred_rope", [(0.08, 0.36, -0.02), (0.24, 0.14, 0.28), (0.42, 0.07, 0.46)], r=0.062, segs=6, color=w3.C_ROPE_DK)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build_whole(), "crown_lacing_peg", max_tris=4000, max_draws=8)
    w3.export_w3(build_broken(), "crown_lacing_peg_broken", is_remains=True, max_tris=1500, max_draws=6)


if __name__ == "__main__":
    main()
