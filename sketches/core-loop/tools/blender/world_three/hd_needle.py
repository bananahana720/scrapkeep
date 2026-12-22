"""Highdraft kit piece: hd_needle (3.0 m wide x 26.0 m high).

A lightning farm collector needle. Foot stays planted (`Base`); everything above the
clevis hinge pin sits under `Bend` (pivot at (0.0, 0.95, 0.0)) so it bends flat when
rammed. One `Lamp` material slot switches between dead and live lightning charge.

Outputs:
  assets/models/world_three/hd_needle.glb
  assets/models/world_three/hd_needle_lod1.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_needle")

    # Base: bolted octagonal bronze-and-ash footing + clevis hinge ears (never moves!)
    base = Part("Base")
    gcyl(base, "deck", 1.52, 1.32, 0.58, segs=8, at=(0.0, 0.29, 0.0), color=w3.C_DECK_DK)
    gcyl(base, "bronze", 1.05, 0.92, 0.36, segs=8, at=(0.0, 0.72, 0.0), color=w3.C_BRONZE_DK)
    for sx in (-0.42, 0.42):
        cbox(base, "bronze", (0.20, 0.78, 0.65), (sx, 0.98, 0.0), w3.C_BRONZE, ch=0.03)
    # Hinge pin bolt along X
    gcyl(base, "bronze", 0.14, 0.14, 1.15, segs=8, at=(0.0, 0.95, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_BRONZE_LT)

    # Bend: whole needle shaft above the clevis hinge (pivot EXACTLY at (0.0, 0.95, 0.0)!)
    bend = Part("Bend")
    # Heavy lower collar & tapered ribbed conductor mast rising to y = 26.0 m
    gcyl(bend, "bronze", 0.64, 0.44, 8.5, segs=10, at=(0.0, 5.20, 0.0), color=w3.C_BRONZE_DK)
    gcyl(bend, "bronze", 0.44, 0.28, 9.0, segs=10, at=(0.0, 13.85, 0.0), color=w3.C_BRONZE)
    gcyl(bend, "bronze", 0.28, 0.09, 7.6, segs=8, at=(0.0, 22.15, 0.0), color=w3.C_BRONZE_LT)
    # Stepped insulator collar rings catching storm glow
    for hy, rr in ((4.2, 0.78), (8.8, 0.68), (13.4, 0.58), (17.8, 0.48)):
        ring_g(bend, "bronze", rr * 0.55, rr, 0.34, segs=10, at=(0.0, hy, 0.0), color=w3.C_BRONZE_LT)
    # Corona collector ring tied solidly into the shaft with radial spoke bars + four lightning tines
    ring_g(bend, "bronze", 0.85, 1.12, 0.24, segs=12, at=(0.0, 22.6, 0.0), color=w3.C_BRONZE_LT)
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        gbeam(bend, "bronze", (0.0, 22.6, 0.0), (math.cos(a) * 1.0, 22.6, math.sin(a) * 1.0), 0.14, w3.C_BRONZE)
        gbeam(bend, "bronze", (math.cos(a) * 0.14, 21.8, math.sin(a) * 0.14),
              (math.cos(a) * 1.48, 24.4, math.sin(a) * 1.48), 0.14, w3.C_BRONZE_LT)
    # Short diagonal stay fins at foot
    for k in range(4):
        a = k * math.pi * 0.5
        gbeam(bend, "bronze", (math.cos(a) * 0.48, 1.25, math.sin(a) * 0.48),
              (math.cos(a) * 1.12, 3.65, math.sin(a) * 1.12), 0.10, w3.C_BRONZE_DK)

    # Lamp: live/dead switchable conductor bulb cage near crown + ring band (parented under Bend so it bends with it!)
    lamp_p = Part("Lamp")
    lamp_p.cyl("lamp", 0.36, 0.28, 1.25, segs=10, loc=w3.g(0.0, 23.85, 0.0))
    lamp_p.cyl("lamp", 0.54, 0.46, 0.45, segs=10, loc=w3.g(0.0, 22.6, 0.0))
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    bend_obj = w3.finish_pivot(bend, (0.0, 0.95, 0.0), parent=root)
    lamp_obj = w3.finish_pivot(lamp_p, (0.0, 0.95, 0.0), parent=bend_obj, weather=False)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_needle", max_tris=8000, max_draws=4)
    w3.make_lod1_copy(root, "hd_needle", ratio=0.45, max_tris=4000, max_draws=4)


if __name__ == "__main__":
    main()
