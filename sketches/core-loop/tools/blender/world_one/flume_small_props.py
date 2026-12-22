"""World 1 Flume small breakable props: boom_log.glb, rail_run.glb, siphon_board.glb.

Sizes & origins:
  - boom_log.glb     : 6 x 1 m chained drift log resting on ground (y_min = 0). Budget <= 600 tris, 2 draws.
  - rail_run.glb     : 10 x 1.2 m timber walkway handrail that bursts apart (origin on ground y=0). Budget <= 600 tris, 2 draws.
  - siphon_board.glb : 4 x 4 m leaking timber stop-board with iron corner brackets (origin at center (0,0,0)). Budget <= 600 tris, 2 draws.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_small_props.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
from _flume_common import Part, cbox, gcyl, gbeam  # noqa: E402
import common  # noqa: E402


def build_boom_log():
    fl.setup_flume_slots()
    root = common.empty("BoomLog")
    wood = Part("BoomWood")
    iron = Part("BoomIron")

    # 6.0 m long debarked driftwood log lying along X (r=0.48 m, collars r=0.52 -> centered at y=0.52 so y_min=0.00!)
    gcyl(wood, "timber", 0.48, 0.44, 6.0, (0.0, 0.52, 0.0), fl.C_TIMBER_WET, segs=12, rot=(0.0, math.pi * 0.5, 0.0))
    # Forged iron collar bands wrapping log ends + mid chain collar
    for lx in (-2.45, 0.0, 2.45):
        gcyl(iron, "sluice_iron", 0.52, 0.52, 0.24, (lx, 0.52, 0.0), fl.C_IRON_DK if lx == 0.0 else fl.C_RUST, segs=12, rot=(0.0, math.pi * 0.5, 0.0))
    # Heavy chain anchor eye loops protruding from both ends (solidly embedded!)
    for sx in (-1.0, 1.0):
        cbox(iron, "sluice_iron", (0.48, 0.26, 0.16), (sx * 3.05, 0.52, 0.0), fl.C_IRON_BRIGHT, ch=0.02)
        cbox(iron, "sluice_iron", (0.28, 0.44, 0.16), (sx * 2.75, 0.96, 0.0), fl.C_RUST, ch=0.02)

    fl.finish_flume(wood, (0.0, 0.0, 0.0), parent=root, wet_y=0.55, crust=0.18)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=0.45, crust=0.0)
    fl.export_flume(root, "boom_log", max_tris=600, max_draws=2)


def build_rail_run():
    fl.setup_flume_slots()
    root = common.empty("RailRun")
    wood = Part("RailWood")
    iron = Part("RailIron")

    # 10 m long x 1.2 m tall timber walkway guardrail along X (origin at ground center y=0)
    for px in (-4.8, -2.4, 0.0, 2.4, 4.8):
        cbox(wood, "timber", (0.20, 1.20, 0.20), (px, 0.60, 0.0), fl.C_TIMBER_MID, ch=0.0)
        # Iron anchor foot plate sitting flat on ground
        cbox(iron, "sluice_iron", (0.36, 0.08, 0.36), (px, 0.04, 0.0), fl.C_IRON_DK, ch=0.0)
    # Top cap rail, mid rail, and low kick toe-board
    cbox(wood, "timber", (10.0, 0.14, 0.22), (0.0, 1.18, 0.0), fl.C_TIMBER_DRY, ch=0.015)
    cbox(wood, "timber", (9.8, 0.12, 0.14), (0.0, 0.68, 0.0), fl.C_TIMBER_MID, ch=0.0)
    cbox(wood, "timber", (9.8, 0.20, 0.08), (0.0, 0.16, 0.08), fl.C_TIMBER_WET, ch=0.0)
    # Iron splice brackets at outer ends & center
    for px in (-4.8, 0.0, 4.8):
        cbox(iron, "sluice_iron", (0.28, 0.20, 0.26), (px, 1.12, 0.0), fl.C_RUST if px == 0.0 else fl.C_IRON_DK, ch=0.0)

    fl.finish_flume(wood, (0.0, 0.0, 0.0), parent=root, wet_y=0.35, crust=0.14)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=0.25, crust=0.0)
    fl.export_flume(root, "rail_run", max_tris=600, max_draws=2)


def build_siphon_board():
    fl.setup_flume_slots()
    root = common.empty("SiphonBoard")
    wood = Part("BoardWood")
    iron = Part("BoardIron")

    # 4.0 x 4.0 x 0.34 m timber leaking siphon board centered at (0, 0, 0)
    for i in range(6):
        py = -1.65 + i * 0.66
        col = fl.C_TIMBER_WET if i < 2 else (fl.C_TIMBER_DRY if i > 4 else fl.C_TIMBER_MID)
        cbox(wood, "trough_staves", (4.0, 0.62, 0.30), (0.0, py, 0.0), col, ch=0.0)
    # Heavy vertical timber battens locking planks together on both sides
    for bx in (-1.45, 0.0, 1.45):
        cbox(wood, "trough_staves", (0.34, 3.96, 0.42), (bx, 0.0, 0.0), fl.C_TIMBER_WET, ch=0.0)
    # Corner forged iron straps + top lift ring lugs
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            cbox(iron, "sluice_iron", (0.58, 0.58, 0.46), (sx * 1.66, sy * 1.66, 0.0), fl.C_IRON_DK if sy < 0 else fl.C_RUST, ch=0.0)
        cbox(iron, "sluice_iron", (0.28, 0.42, 0.16), (sx * 1.45, 2.08, 0.0), fl.C_IRON_BRIGHT, ch=0.0)

    fl.finish_flume(wood, (0.0, 0.0, 0.0), parent=root, wet_y=-0.2, crust=0.35)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=-0.2, crust=0.05)
    fl.export_flume(root, "siphon_board", max_tris=600, max_draws=2)


if __name__ == "__main__":
    build_boom_log()
    build_rail_run()
    build_siphon_board()
