"""World 1 Flume open timber trestle legs: trough_legs_{12,24,48}.glb (+ _detail1.glb).

Two raking squared-trunk posts leaning outward 0.16 m per metre down from a 12 m wide top,
horizontal girts every 8 m, diagonal X-bracing in every bay, heavy mudsill beam at foot,
and iron gusset straps + bolts. Origin sits at TOP CENTRE (0, 0, 0) right under trough_cradle.

Budget (48 m): <= 6,000 tris, 2 draws (timber + sluice_iron).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/trough_legs.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
from _flume_common import Part, cbox, gbeam  # noqa: E402
import common  # noqa: E402

TOP_HALF_W = 6.0   # 12 m wide at top (under trough_cradle cap beam)
SPLAY = 0.16       # leans out 0.16 m per vertical metre!


def _build_leg_height(height):
    fl.setup_flume_slots()
    name = f"trough_legs_{height}"
    root = common.empty(f"TroughLegs{height}")

    timber = Part("LegsTimber")
    iron = Part("LegsIron")

    bot_half_w = TOP_HALF_W + height * SPLAY
    post_w = 0.72 if height >= 48 else (0.64 if height >= 24 else 0.56)

    # Twin raking square-trunk main posts (from y=0 down to y=-height)
    for sx in (-1.0, 1.0):
        gbeam(timber, "timber", (sx * TOP_HALF_W, 0.0, 0.0), (sx * bot_half_w, -height + 0.45, 0.0), post_w, fl.C_TIMBER_MID)
        # Top cap bearing shoe iron collar at y = -0.35
        cbox(iron, "sluice_iron", (post_w + 0.22, 0.44, post_w + 0.28), (sx * TOP_HALF_W, -0.24, 0.0), fl.C_IRON_DK, ch=0.02)
        # Base iron shoe anchoring into mudsill
        cbox(iron, "sluice_iron", (post_w + 0.28, 0.46, post_w + 0.34), (sx * bot_half_w, -height + 0.62, 0.0), fl.C_IRON_DK, ch=0.02)

    # Horizontal girts every 8 m down from top + crisp open diagonal X-bracing in every bay!
    levels = [0.0]
    y = -8.0
    while y > -height + 2.5:
        levels.append(y)
        y -= 8.0
    levels.append(-height + 0.65)

    for i in range(len(levels)):
        ly = levels[i]
        hw = TOP_HALF_W + abs(ly) * SPLAY
        if i > 0:
            # Double-bolted horizontal girt beam spanning between both posts
            cbox(timber, "timber", (hw * 2.0 + post_w * 0.4, 0.46, post_w * 0.96), (0.0, ly, 0.0), fl.C_TIMBER_WET if abs(ly) > height * 0.6 else fl.C_TIMBER_MID, ch=0.025)
            # Iron strap plates wrapping both post-girt intersections
            for sx in (-1.0, 1.0):
                cbox(iron, "sluice_iron", (post_w + 0.20, 0.62, post_w + 0.16), (sx * hw, ly, 0.0), fl.C_RUST if i % 2 == 0 else fl.C_IRON_DK, ch=0.015)

    for i in range(len(levels) - 1):
        y0, y1 = levels[i], levels[i + 1]
        hw0 = TOP_HALF_W + abs(y0) * SPLAY
        hw1 = TOP_HALF_W + abs(y1) * SPLAY
        # Offset X-braces slightly in Z so crossing beams never z-fight or share coincident edges
        gbeam(timber, "timber", (-hw0 + 0.15, y0 - 0.15, 0.16), (hw1 - 0.15, y1 + 0.15, 0.16), 0.30, fl.C_TIMBER_MID)
        gbeam(timber, "timber", (hw0 - 0.15, y0 - 0.15, -0.16), (-hw1 + 0.15, y1 + 0.15, -0.16), 0.30, fl.C_TIMBER_DRY if i < 2 else fl.C_TIMBER_WET)
        # Iron center crossing clamp bolt plate
        ym = (y0 + y1) * 0.5
        cbox(iron, "sluice_iron", (0.48, 0.48, 0.72), (0.0, ym, 0.0), fl.C_IRON_DK, ch=0.018)

    # Heavy mudsill beam sitting solidly across the foot at y = -height
    cbox(timber, "timber", (bot_half_w * 2.0 + 1.8, 0.68, 1.38), (0.0, -height + 0.34, 0.0), fl.C_TIMBER_WET, ch=0.04)

    fl.finish_flume(timber, (0.0, 0.0, 0.0), parent=root, wet_y=-height * 0.55, crust=0.35)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=-height * 0.55, crust=0.10)
    fl.export_flume(root, name, max_tris=6000, max_draws=2)

    # Matching _detail1 iron splice bolt heads & center crossing bolts
    fl.setup_flume_slots()
    droot = common.empty(f"TroughLegs{height}Detail1")
    di = Part("DetailIron")
    for i in range(1, len(levels)):
        ly = levels[i]
        hw = TOP_HALF_W + abs(ly) * SPLAY
        for sx in (-1.0, 1.0):
            fl.hex_bolt(di, "sluice_iron", (sx * hw, ly, (post_w * 0.5 + 0.06)), (0, 0, 1), r=0.07, h=0.08, color=fl.C_IRON_DK)
            fl.hex_bolt(di, "sluice_iron", (sx * hw, ly, -(post_w * 0.5 + 0.06)), (0, 0, -1), r=0.07, h=0.08, color=fl.C_IRON_DK)
    for i in range(len(levels) - 1):
        ym = (levels[i] + levels[i + 1]) * 0.5
        fl.hex_bolt(di, "sluice_iron", (0.0, ym, 0.36), (0, 0, 1), r=0.07, h=0.08, color=fl.C_IRON_BRIGHT)
        fl.hex_bolt(di, "sluice_iron", (0.0, ym, -0.36), (0, 0, -1), r=0.07, h=0.08, color=fl.C_IRON_BRIGHT)
    fl.finish_flume(di, (0.0, 0.0, 0.0), parent=droot, weather=False)
    fl.export_flume(droot, f"{name}_detail1", max_tris=1500, max_draws=1)


if __name__ == "__main__":
    for h in (12, 24, 48):
        _build_leg_height(h)
