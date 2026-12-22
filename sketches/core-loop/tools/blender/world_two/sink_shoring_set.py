"""World 2 Sinkhole piece #4: sink_shoring_set.glb + sink_shoring_set_collapsed.glb.

8 x 7 x 1 m square timber tunnel frame (two posts, heavy cap beam, knee braces, iron corner
plates, and lagging boards over the roof & upper flanks). Eight stand in a row down the drift.
Collapsed: cracked V-dropped cap beam, splayed broken legs, fallen lagging boards lying low.

Origin: ground center (0, 0, 0).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/sink_shoring_set.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam  # noqa: E402
import common  # noqa: E402


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("SinkShoringSet")
    timber = Part("Timber")
    steel = Part("Steel")

    # Twin stout posts at x = ±3.6 m (height 6.1 m under heavy cap beam -> total exact 7.0 m!)
    for sx in (-1.0, 1.0):
        # Iron foot bearing shoe
        cbox(steel, "steel", (0.86, 0.24, 0.86), (sx * 3.60, 0.12, 0.0), w2.C_IRON_LT, ch=0.02)
        cbox(timber, "timber", (0.64, 5.95, 0.64), (sx * 3.60, 3.16, 0.0), w2.C_TIMBER_DK, ch=0.03)
        # Lighter corner knee brace tying post tightly up into cap beam
        gbeam(timber, "timber", (sx * 3.45, 4.45, 0.0), (sx * 1.95, 6.08, 0.0), 0.34, w2.C_TIMBER_LT)
        # Iron collar straps & upper gusset plate
        cbox(steel, "steel", (0.76, 0.26, 0.76), (sx * 3.60, 2.15, 0.0), w2.C_RUST, ch=0.015)
        cbox(steel, "steel", (0.82, 0.74, 0.78), (sx * 3.60, 6.22, 0.0), w2.C_IRON_LT, ch=0.02)
        # Side upper lagging boards protecting walls behind posts
        for ly in (4.2, 4.85, 5.5):
            cbox(timber, "timber", (0.14, 0.56, 0.96), (sx * 3.94, ly, 0.0), w2.C_TIMBER, ch=0.015)

    # Heavy horizontal cap beam spanning 8.0 m (y = 5.98..6.72)
    cbox(timber, "timber", (8.00, 0.74, 0.72), (0.0, 6.35, 0.0), w2.C_TIMBER_LT, ch=0.03)
    # Center iron splice clamp band on cap beam
    cbox(steel, "steel", (0.62, 0.86, 0.84), (0.0, 6.35, 0.0), w2.C_IRON_LT, ch=0.02)
    # Overhead lagging boards spanning across cap beam roof (y = 6.72..7.00 -> exact 7.0 m!)
    for i in range(5):
        lx = -3.1 + i * 1.55
        col = w2.C_TIMBER_END if i % 2 == 0 else w2.C_TIMBER
        cbox(timber, "timber", (1.42, 0.22, 0.98), (lx, 6.84, 0.0), col, ch=0.015)

    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=2.2)
    w2.export_w2_camp(root, "sink_shoring_set", max_tris=2200, max_draws=2)


def build_collapsed():
    w2.setup_w2_slots()
    root = common.empty("SinkShoringSetCollapsed")
    timber = Part("Timber")
    steel = Part("Steel")

    # Broken splayed leg stumps standing low on iron shoes
    for sx in (-1.0, 1.0):
        cbox(steel, "steel", (0.86, 0.24, 0.86), (sx * 3.60, 0.12, 0.0), w2.C_IRON_LT, ch=0.02)
        gbeam(timber, "timber", (sx * 3.60, 0.20, 0.0), (sx * 3.85, 2.35, sx * 0.22), 0.62, w2.C_TIMBER_DK)
    # Cracked cap beam dropped into a low V blocking tunnel edge (~2.5 m peak)
    gbeam(timber, "timber", (-3.85, 2.25, -0.22), (-0.15, 0.35, 0.18), 0.66, w2.C_TIMBER_LT)
    gbeam(timber, "timber", (3.85, 2.25, 0.22), (0.15, 0.35, -0.18), 0.66, w2.C_TIMBER)
    # Fallen iron splice collar near the center snap
    cbox(steel, "steel", (0.72, 0.62, 0.84), (0.0, 0.31, 0.0), w2.C_IRON_LT, ch=0.02)
    # Scattered lagging planks flat on ground y=0..0.24
    for i, (px, pz, yaw) in enumerate([(-2.0, -0.2, 0.18), (-0.4, 0.32, -0.12), (1.4, -0.25, 0.25), (2.5, 0.28, -0.30)]):
        cbox(timber, "timber", (1.45, 0.22, 0.92), (px, 0.11, pz), w2.C_TIMBER_END if i % 2 == 0 else w2.C_TIMBER_DK, ch=0.015, rot=(0.0, 0.0, yaw))

    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.4)
    w2.export_w2_camp(root, "sink_shoring_set_collapsed", max_tris=1500, max_draws=2)


if __name__ == "__main__":
    build_whole()
    build_collapsed()
