"""Highdraft kit piece: hd_net_ring. A forged eye on a small plate, bolted to a deck board, that a net is tied to.

The plate lies on the board at y = 0, the eye leans over +z, the way the rope pulls. Lower than a hand is wide.

Outputs:
  assets/models/world_three/hd_net_ring.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_net_ring")
    base = Part("NetRing")
    cbox(base, "cast_bronze", (0.42, 0.03, 0.20), (0.0, 0.015, -0.06), w3.C_HD_IRON_DK, ch=0.008)
    for x in (-0.15, 0.15):
        w3.hex_bolt(base, "cast_bronze", (x, 0.03, -0.06), (0, 1, 0), r=0.032, color=w3.C_HD_IRON_HI)
    cbox(base, "cast_bronze", (0.12, 0.055, 0.09), (0.0, 0.045, -0.05), w3.C_HD_IRON, ch=0.012)
    w3.ring_g(base, "cast_bronze", 0.078, 0.122, 0.044, segs=14, at=(0.0, 0.062, 0.05), rot=(math.radians(-14.0), 0, 0), color=w3.C_HD_IRON_HI)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build(), "hd_net_ring", max_tris=600, max_draws=1)


if __name__ == "__main__":
    main()
