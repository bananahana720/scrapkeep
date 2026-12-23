"""Crown breakable #5: crown_freight_bale (2.4 x 2.2 x 3.0 m).

A plump rolled sailcloth bale bound tightly with three tarred ropes and bronze cinch
buckles. Whole object — rolls smoothly down the terrace when hit.

Outputs:
  assets/models/world_three/crown_freight_bale.glb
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
    root = common.empty("crown_freight_bale")
    base = Part("Base")

    # Plump rolled bleached sailcloth cylinder lying horizontally along Z (2.4 wide x 2.2 high x 3.0 long)
    gcyl(base, "canvas", 1.04, 1.04, 2.96, segs=18, at=(0.0, 1.12, 0.0), rot=(math.pi / 2, 0, 0), color=w3.C_CANVAS)
    # Recessed woven madder end-stripes & spiralled end-cap layers on both ends
    for sz in (-1.0, 1.0):
        ring_g(base, "canvas", 0.92, 1.07, 0.24, segs=18, at=(0.0, 1.12, sz * 1.12), rot=(math.pi / 2, 0, 0), color=w3.C_HD_CANVAS_OCHRE)
        ring_g(base, "canvas", 0.56, 0.85, 0.08, segs=16, at=(0.0, 1.12, sz * 1.49), rot=(math.pi / 2, 0, 0), color=w3.C_CANVAS_DK)
        gcyl(base, "canvas", 0.42, 0.42, 0.12, segs=12, at=(0.0, 1.12, sz * 1.48), rot=(math.pi / 2, 0, 0), color=w3.C_CANVAS)

    # Three heavy tarred binding ropes cinched tightly around the bale + bronze buckles
    for bz in (-0.95, 0.0, 0.95):
        w3.rope_coil(base, "tarred_rope", (0.0, 1.12, bz), r_major=1.06, r_tube=0.064, turns=1, axis="z", color=w3.C_ROPE_DK)
        cbox(base, "cast_bronze", (0.20, 0.24, 0.14), (1.06, 1.12, bz), w3.C_BRONZE, ch=0.02)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build(), "crown_freight_bale", max_tris=4000, max_draws=6)


if __name__ == "__main__":
    main()
