"""Highdraft kit piece: hd_deck_edge (20.0 m long x 3.0 m deep, tiles along X).

Timber raft deck edge:
- Weathered beveled planks with varied ends, including two visibly replaced boards in
  lighter new wood.
- Heavy fascia beam clamped with bolted dark-iron straps (hex bolts + rust wear).
- Cantilever cross-joists, diagonal knee-braces returning deck load back into the raft.
- Forged shackles carrying hanging tarred catenary festoons and upper edge lifeline.
- Human scale: deck cleats and safety toe-curb.

Outputs:
  assets/models/world_three/hd_deck_edge.glb
  assets/models/world_three/hd_deck_edge_lod1.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_deck_edge")
    base = Part("DeckEdge")

    # Top deck planks running along X (tiles cleanly -10..+10, flush at y = 0.0)
    # One or two planks visibly replaced in lighter newer wood!
    for i in range(6):
        pz = -1.15 + i * 0.44
        if i == 1:
            col = w3.C_HD_WOOD_NEW
        elif i == 4:
            col = w3.C_HD_WOOD_LT
        else:
            col = w3.C_HD_WOOD if i % 2 == 0 else w3.C_HD_WOOD_DK
        # Subtle worn end-trim split on middle plank
        if i == 3:
            cbox(base, "ash_planks", (11.2, 0.22, 0.39), (-4.38, -0.11, pz), col, ch=0.025)
            cbox(base, "ash_planks", (8.7, 0.22, 0.39), (5.63, -0.11, pz), w3.C_HD_WOOD_NEW, ch=0.025)
        else:
            cbox(base, "ash_planks", (20.0, 0.22, 0.39), (0.0, -0.11, pz), col, ch=0.025)

    # Chunky outer fascia curb & lower edge beam
    cbox(base, "ash_beam", (20.0, 0.72, 0.36), (0.0, -0.58, 1.30), w3.C_HD_WOOD_DK, ch=0.03)
    cbox(base, "ash_beam", (20.0, 0.28, 0.42), (0.0, -1.04, 1.24), w3.C_HD_WOOD, ch=0.025)

    # Cantilever cross-joists, diagonal knee-braces, bolted iron straps & hanging shackles
    for i in range(8):
        jx = -8.75 + i * 2.5
        cbox(base, "ash_beam", (0.34, 0.65, 2.75), (jx, -0.52, -0.05), w3.C_HD_WOOD_DK, ch=0.025)
        gbeam(base, "ash_beam", (jx, -2.05, -0.82), (jx, -0.95, 1.20), 0.26, w3.C_HD_WOOD)
        # Iron strap bolted to outer fascia every 2.5 m, forged shackle every 5 m
        cbox(base, "cast_bronze", (0.28, 0.84, 0.10), (jx, -0.56, 1.48), w3.C_HD_IRON, ch=0.015)
        w3.hex_bolt(base, "cast_bronze", (jx, -0.34, 1.54), (0, 0, 1), r=0.04, color=w3.C_HD_IRON_HI)
        w3.hex_bolt(base, "cast_bronze", (jx, -0.78, 1.54), (0, 0, 1), r=0.04, color=w3.C_HD_IRON_HI)
        if i % 2 == 0:
            w3.shackle(base, (jx, -1.06, 1.46), s=1.32, slot="cast_bronze", color=w3.C_HD_IRON_HI)

    # Hanging tarred catenary festoons beneath the deck edge
    anchors = [-10.0, -8.75, -3.75, 1.25, 6.25, 10.0]
    for a_x, b_x in zip(anchors[:-1], anchors[1:]):
        sag = 0.82 if (b_x - a_x) > 3.0 else 0.34
        w3.rope_sag(base, "tarred_rope", (a_x, -1.16, 1.44), (b_x, -1.16, 1.44), sag=sag, r=0.09, segs=6, steps=8, color=w3.C_HD_ROPE_DK)

    # Upper edge safety lifeline & small timber deck cleats (human scale!)
    w3.rope_poly(base, "tarred_rope", [(-10.0, -0.26, 1.52), (0.0, -0.26, 1.52), (10.0, -0.26, 1.52)], r=0.065, segs=5, color=w3.C_HD_ROPE_LT)
    for cx in (-6.0, 5.5):
        cbox(base, "cast_bronze", (0.58, 0.08, 0.14), (cx, 0.16, 1.20), w3.C_HD_IRON_HI, ch=0.015)
        cbox(base, "cast_bronze", (0.20, 0.14, 0.10), (cx, 0.07, 1.20), w3.C_HD_IRON_DK, ch=0.01)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_deck_edge", max_tris=12000, max_draws=4)
    w3.make_lod1_copy(root, "hd_deck_edge", ratio=0.42, max_tris=5000, max_draws=4)


if __name__ == "__main__":
    main()
