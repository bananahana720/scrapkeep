"""World 2 Pit breakable #7: Lamp Rack on a Stilt (6.0 m tall, 3 cap-lamps, reads at 120 m!).

Exports (assets/models/world_two/):
  - pit_lamp_rack.glb        (timber + steel + lamp = 3 draws; 6.0 m tall stilt with 3 lit cap-lamps)
  - pit_lamp_rack_broken.glb (timber + steel = 2 draws; snapped leaning stump + dead toppled head)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/pit_lamp_rack.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gcyl, gbeam, rod_g  # noqa: E402
import common  # noqa: E402


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("PitLampRack")

    base = Part("Base")
    # Heavy square-timber A-base sled on iron shoe so it reads stout from 120 m!
    cbox(base, "timber", (2.10, 0.28, 1.35), (0.0, 0.14, 0.0), w2.C_TIMBER_DK, ch=0.03)
    cbox(base, "steel", (0.76, 0.36, 0.76), (0.0, 0.40, 0.0), w2.C_IRON_DK, ch=0.025)
    # Tall square-timber stilt mast rising cleanly to y = 5.45 m
    cbox(base, "timber", (0.44, 5.15, 0.44), (0.0, 2.86, 0.0), w2.C_TIMBER, ch=0.03)
    # Diagonal A-frame knee props bracing the lower mast
    for sx in (-1.0, 1.0):
        gbeam(base, "timber", (sx * 0.92, 0.24, 0.0), (sx * 0.18, 2.05, 0.0), 0.22, w2.C_TIMBER_DK)
    # Iron mast collar straps + vertical conduit pipe
    for by in (1.95, 3.65, 5.05):
        cbox(base, "steel", (0.54, 0.18, 0.54), (0.0, by, 0.0), w2.C_RUST, ch=0.015)
    rod_g(base, "steel", (0.28, 0.40, 0.0), (0.28, 5.35, 0.0), 0.06, segs=6, color=w2.C_IRON_LT)
    # High-contrast yellow painted mast band for 120 m edge-of-drop readability
    cbox(base, "steel", (0.52, 0.68, 0.52), (0.0, 4.35, 0.0), w2.C_SAFETY_YELLOW, ch=0.015)

    # Wide steel crossarm lamp rack header & glare hood at y = 5.35..6.00 m
    cbox(base, "steel", (2.68, 0.24, 0.56), (0.0, 5.35, 0.0), w2.C_IRON_DK, ch=0.02)
    cbox(base, "steel", (2.82, 0.14, 0.96), (0.0, 5.92, 0.16), w2.C_RUST_DK, ch=0.02)
    for sx in (-1.0, 1.0):
        gbeam(base, "steel", (sx * 0.22, 4.65, 0.0), (sx * 1.15, 5.35, 0.0), 0.12, w2.C_IRON_DK)
    # Three oversized caged cap-lamp housings facing +Z (readable from 120 m!)
    for lx in (-0.96, 0.0, 0.96):
        gcyl(base, "steel", 0.36, 0.34, 0.36, (lx, 5.56, 0.08), w2.C_IRON_DK, segs=12, rot=(math.pi * 0.5, 0.0, 0.0))
        w2.add_caged_lamp_round(base, (lx, 5.56, 0.26), 0.30, 0.16, facing_z=True)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=5.3)

    lamp = Part("Lamp")
    for lx in (-0.96, 0.0, 0.96):
        w2.add_crowned_lamp(lamp, (lx, 5.56, 0.26), shape="cyl", r=0.28, depth=0.14)
    w2.finish_pivot(lamp, (0.0, 5.56, 0.26), parent=root, weather=False)

    w2.export_w2_camp(root, "pit_lamp_rack", max_tris=8000, max_draws=6)


def build_broken():
    w2.setup_w2_slots()
    root = common.empty("PitLampRackBroken")

    timber = Part("BrokenTimber")
    cbox(timber, "timber", (2.10, 0.28, 1.35), (0.0, 0.14, 0.0), w2.C_TIMBER_DK, ch=0.03)
    # Snapped lower mast stump upright at y = 0.28..2.28
    cbox(timber, "timber", (0.44, 2.02, 0.44), (0.0, 1.24, 0.0), w2.C_TIMBER, ch=0.025)
    # Fallen upper mast shaft resting flat on ground y=0 beside base
    cbox(timber, "timber", (2.95, 0.42, 0.42), (2.25, 0.21, 0.35), w2.C_TIMBER_DK, ch=0.025, rot=(0.0, 0.0, 0.18))
    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)

    steel = Part("BrokenSteel")
    cbox(steel, "steel", (0.76, 0.36, 0.76), (0.0, 0.40, 0.0), w2.C_IRON_DK, ch=0.025)
    # Shattered dark crossarm lamp rack head resting solidly on ground y=0 at end of fallen shaft
    cbox(steel, "steel", (2.52, 0.22, 0.56), (3.65, 0.11, 0.62), w2.C_RUST_DK, ch=0.02, rot=(0.0, 0.0, -0.78))
    for off in (-0.88, 0.0, 0.88):
        gcyl(steel, "steel", 0.30, 0.28, 0.32, (3.65 + off * 0.70, 0.22, 0.62 + off * 0.70), w2.C_SCORCH, segs=10)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.3)

    w2.export_w2_camp(root, "pit_lamp_rack_broken", max_tris=1500, max_draws=2)


if __name__ == "__main__":
    build_whole()
    build_broken()
