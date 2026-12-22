"""Highdraft kit piece: hd_bullwheel (14.0 m across x 9.0 m high).

The turnaround wheel at the end of a tram cable. `Spin` turns on its vertical +Y axle;
`Part_1..Part_4` are the four breakable housing quadrants framing the wheel.

Nodes:
  Base (braced pedestal tower & cable fairlead skids)
  Spin (12 m grooved spoked bullwheel, pivot at (0.0, 5.2, 0.0), axis +Y)
  Part_1..Part_4 (4 removable curved canvas-and-bronze housing quadrant guards)

Outputs:
  assets/models/world_three/hd_bullwheel.glb
  assets/models/world_three/hd_bullwheel_lod1.glb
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
    root = common.empty("hd_bullwheel")

    base = Part("Base")
    # Heavy octagonal pedestal base + four splayed ash buttresses
    gcyl(base, "deck", 3.9, 3.2, 0.95, segs=8, at=(0.0, 0.48, 0.0), color=w3.C_DECK_DK)
    gcyl(base, "deck", 1.35, 1.05, 5.4, segs=10, at=(0.0, 3.35, 0.0), color=w3.C_DECK)
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        gbeam(base, "deck", (math.cos(a) * 3.55, 0.85, math.sin(a) * 3.55),
              (math.cos(a) * 1.15, 4.45, math.sin(a) * 1.15), 0.46, w3.C_DECK_LT)
    # Upper bearing cap crown & guide finial reaching y = 8.95 m
    gcyl(base, "bronze", 1.25, 0.92, 1.35, segs=12, at=(0.0, 6.25, 0.0), color=w3.C_BRONZE_DK)
    gcyl(base, "bronze", 0.42, 0.25, 2.25, segs=8, at=(0.0, 7.85, 0.0), color=w3.C_BRONZE)
    # Cable lead-in guide brackets on outer rim
    for sx in (-1.0, 1.0):
        cbox(base, "deck", (0.72, 1.65, 2.4), (sx * 6.55, 5.2, 0.0), w3.C_DECK_DK, ch=0.04)
        w3.rope_poly(base, "rope", [(sx * 6.0, 5.2, -0.5), (sx * 6.55, 5.2, -4.5)], r=0.14, segs=6, color=w3.C_ROPE_DK)

    # Spin: giant 12.0 m spoked grooved bullwheel on vertical +Y axle
    spin = Part("Spin")
    w3.spoked_wheel(spin, "bronze", (0.0, 5.2, 0.0), axis="y", r_out=6.0, rim_w=0.68, rim_d=0.62,
                    spokes=8, hub_r=1.05, color=w3.C_BRONZE, rim_col=w3.C_BRONZE_LT)
    ring_g(spin, "bronze", 5.25, 5.85, 0.34, segs=24, at=(0.0, 5.52, 0.0), color=w3.C_BRONZE_DK)
    ring_g(spin, "bronze", 5.25, 5.85, 0.34, segs=24, at=(0.0, 4.88, 0.0), color=w3.C_BRONZE_DK)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(spin, (0.0, 5.2, 0.0), parent=root)

    # Four breakable curved housing quadrants framing the wheel rim (reveal turning wheel when knocked off!)
    for idx in range(4):
        q_part = Part(f"Part_{idx + 1}")
        a0 = idx * math.pi * 0.5 + 0.14
        a1 = (idx + 1) * math.pi * 0.5 - 0.14
        ring_g(q_part, "canvas", 6.18, 6.95, 1.55, segs=8, at=(0.0, 5.2, 0.0),
               color=w3.C_STRIPE if idx % 2 == 0 else w3.C_CANVAS, arc=(a0, a1))
        ring_g(q_part, "canvas", 5.65, 6.95, 0.34, segs=8, at=(0.0, 6.02, 0.0),
               color=w3.C_CANVAS_DK, arc=(a0, a1))
        amid = (a0 + a1) * 0.5
        gbeam(q_part, "cast_bronze", (math.cos(amid) * 6.50, 5.2, math.sin(amid) * 6.50),
              (math.cos(amid) * 6.50, 6.02, math.sin(amid) * 6.50), 0.32, w3.C_BRONZE_DK)
        w3.finish_part_com(q_part, parent=root)

    return root


def main():
    root = build()
    w3.export_w3(root, "hd_bullwheel", max_tris=12000, max_draws=14)
    w3.make_lod1_copy(root, "hd_bullwheel", ratio=0.68, max_tris=5000, max_draws=14)


if __name__ == "__main__":
    main()
