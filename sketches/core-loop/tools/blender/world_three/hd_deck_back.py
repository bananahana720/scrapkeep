"""Highdraft kit piece: hd_deck_back. Two more boards behind an hd_deck_edge that lies round a hole.

Same place and axes as the edge piece: x along it, +z over the hole, the top of the boards at y = 0. They reach back to
where the boards over the hole's corners end (hd_deck_corner).

Outputs:
  assets/models/world_three/hd_deck_back.glb
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox  # noqa: E402
import common  # noqa: E402

FRONT = -1.40
BACK = -2.20
GAP = 0.05
THICK = 0.22


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_deck_back")
    base = Part("DeckBack")
    wide = (FRONT - BACK - GAP) / 2.0
    # No two joints lie side by side.
    for row, (joint, first, second) in enumerate(((3.4, w3.C_HD_WOOD_DK, w3.C_HD_WOOD), (-4.1, w3.C_HD_WOOD_LT, w3.C_HD_WOOD_DK))):
        z = FRONT - wide * 0.5 - row * (wide + GAP)
        for a, b, tone in ((-10.0, joint - 0.012, first), (joint + 0.012, 10.0, second)):
            cbox(base, "ash_planks", (b - a, THICK, wide), ((a + b) * 0.5, -THICK * 0.5, z), tone, ch=0.022)
    # Bearers, sunk into the deck.
    for i in range(8):
        cbox(base, "ash_planks", (0.24, 0.2, FRONT - BACK - 0.1), (-8.75 + i * 2.5, -THICK - 0.09, (FRONT + BACK) * 0.5), w3.C_HD_WOOD_DK, ch=0.02)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build(), "hd_deck_back", max_tris=1200, max_draws=1)


if __name__ == "__main__":
    main()
