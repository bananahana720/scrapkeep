"""Islands breakable #8: isle_mooring_rope (1.5 m thick x 40.0 m long, tiles along Z).

The massive laid tarred hawser that holds a whole floating island in place.
Contains two mutually-exclusive nodes: `Taut` (intact 1.5 m thick laid hawser with bronze
whipping bands) and `Frayed` (thinned ragged center with parted outer strands).

Outputs:
  assets/models/world_three/isle_mooring_rope.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, ring_g  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("isle_mooring_rope")
    rx = (math.pi / 2, 0, 0)

    # Taut: massive 1.5 m diameter laid tarred hawser spanning z in [-20.0, +20.0] (tiles seamlessly!)
    taut = Part("Taut")
    w3.rope_cyl_uv(taut, "tarred_rope", 0.74, 40.0, 14, (0.0, 0.74, 0.0), rot=rx, color=w3.C_ROPE)
    for bz in (-14.0, 0.0, 14.0):
        ring_g(taut, "cast_bronze", 0.70, 0.80, 0.42, segs=16, at=(0.0, 0.74, bz), rot=rx, color=w3.C_BRONZE_DK)
    w3.finish_pivot(taut, (0.0, 0.0, 0.0), parent=root)

    # Frayed: visibly necked-down center section with splayed snapped hemp strands!
    frayed = Part("Frayed")
    w3.rope_cyl_uv(frayed, "tarred_rope", 0.74, 15.0, 14, (0.0, 0.74, -12.5), rot=rx, color=w3.C_ROPE)
    w3.rope_cyl_uv(frayed, "tarred_rope", 0.36, 10.2, 12, (0.0, 0.74, 0.0), rot=rx, color=w3.C_ROPE_LT)
    w3.rope_cyl_uv(frayed, "tarred_rope", 0.74, 15.0, 14, (0.0, 0.74, 12.5), rot=rx, color=w3.C_ROPE)
    for bz in (-14.0, 14.0):
        ring_g(frayed, "cast_bronze", 0.70, 0.80, 0.42, segs=16, at=(0.0, 0.74, bz), rot=rx, color=w3.C_BRONZE_DK)
    for k in range(6):
        a = k * math.tau / 6
        ca, sa = math.cos(a), math.sin(a)
        y0 = max(0.18, 0.74 + sa * 0.56)
        y1 = max(0.16, 0.74 + sa * 1.10)
        w3.rope_poly(frayed, "tarred_rope", [
            (ca * 0.56, y0, -4.8),
            (ca * 1.12, y1, -1.6),
        ], r=0.14, segs=6, color=w3.C_ROPE_LT)
        w3.rope_poly(frayed, "tarred_rope", [
            (ca * 0.56, y0, 4.8),
            (ca * 1.10, y1, 1.8),
        ], r=0.14, segs=6, color=w3.C_ROPE_LT)
    w3.finish_pivot(frayed, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build(), "isle_mooring_rope", max_tris=4000, max_draws=6)


if __name__ == "__main__":
    main()
