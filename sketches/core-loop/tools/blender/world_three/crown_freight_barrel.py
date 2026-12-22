"""Crown breakable #6: crown_freight_barrel (2.0 x 2.0 x 2.6 m).

A tarred ash-stave water butt lying on its side with cast-bronze hoops, a wooden bung
cap, and tarred rope carrying handles at both ends. Whole object — rolls when hit.

Outputs:
  assets/models/world_three/crown_freight_barrel.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("crown_freight_barrel")
    base = Part("Base")

    # Bilged barrel lying horizontally along Z (2.0 wide x 2.0 high x 2.6 long)
    rx = (math.pi / 2, 0, 0)
    gcyl(base, "ash_beam", 0.84, 0.99, 0.65, segs=16, at=(0.0, 1.0, -0.92), rot=rx, color=w3.C_DECK_DK)
    gcyl(base, "ash_beam", 0.99, 0.99, 1.24, segs=16, at=(0.0, 1.0, 0.0), rot=rx, color=w3.C_DECK)
    gcyl(base, "ash_beam", 0.99, 0.84, 0.65, segs=16, at=(0.0, 1.0, 0.92), rot=rx, color=w3.C_DECK_DK)
    # Recessed wooden end heads with rim chimes
    for sz in (-1.0, 1.0):
        ring_g(base, "ash_planks", 0.72, 0.86, 0.14, segs=16, at=(0.0, 1.0, sz * 1.22), rot=rx, color=w3.C_DECK_DK)
        gcyl(base, "ash_planks", 0.74, 0.74, 0.10, segs=16, at=(0.0, 1.0, sz * 1.15), rot=rx, color=w3.C_DECK_LT)
        # Tarred rope carrying loop handle on each head
        w3.rope_poly(base, "tarred_rope", [
            (-0.32, 1.16, sz * 1.19),
            (-0.24, 0.86, sz * 1.32),
            (0.24, 0.86, sz * 1.32),
            (0.32, 1.16, sz * 1.19),
        ], r=0.055, segs=6, color=w3.C_ROPE_DK)
        w3.shackle(base, (-0.32, 1.16, sz * 1.19), s=0.65, slot="cast_bronze")
        w3.shackle(base, (0.32, 1.16, sz * 1.19), s=0.65, slot="cast_bronze")

    # Four cast-bronze barrel hoops tightening the staves
    for hz, rr in ((-1.05, 0.90), (-0.48, 1.01), (0.48, 1.01), (1.05, 0.90)):
        ring_g(base, "cast_bronze", rr - 0.05, rr + 0.03, 0.14, segs=18, at=(0.0, 1.0, hz), rot=rx, color=w3.C_BRONZE_DK)
    # Raised bung stopper cap at top mid-barrel
    gcyl(base, "cast_bronze", 0.14, 0.12, 0.12, segs=10, at=(0.0, 1.98, 0.0), color=w3.C_BRONZE)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build(), "crown_freight_barrel", max_tris=4000, max_draws=8)


if __name__ == "__main__":
    main()
