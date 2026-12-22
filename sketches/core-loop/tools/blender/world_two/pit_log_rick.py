"""World 2 Pit breakable #5: Log Rick (5 logs matching camp_prop_crew_log) and Broken Stakes.

Exports (assets/models/world_two/):
  - pit_log_rick.glb        (timber + steel = 2 draws; 5 logs 0.55 x 3.6 m along X between twin stakes)
  - pit_log_rick_broken.glb (timber + steel = 2 draws; splayed broken stakes and snapped chain)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/pit_log_rick.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam  # noqa: E402
import common  # noqa: E402


def _add_prop_log_x(part, slot, center_g, length=3.60, radius=0.275, segs=10, color=w2.C_TIMBER):
    """Exact camp_prop_crew_log footprint (3.60 m along X, 0.55 m diameter) with heartwood end caps."""
    cx, cy, cz = center_g
    faces = part.cyl(slot, radius, radius, length, segs=segs, loc=w2.g(cx, cy, cz), rot=(0.0, math.pi * 0.5, 0.0), color=color)
    for f in faces:
        if abs(f.normal.x) > 0.85:
            part.paint([f], slot, w2.C_TIMBER_END)
    return faces


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("PitLogRick")

    base = Part("Base")
    # Heavy longitudinal ground skids resting flush on y=0
    for sx in (-1.35, 1.35):
        cbox(base, "timber", (0.38, 0.30, 3.20), (sx, 0.15, 0.0), w2.C_TIMBER_DK, ch=0.025)
    # Two pairs of stout vertical stakes holding the 5 logs from rolling forward/back
    for sx in (-1.35, 1.35):
        for sz in (-1.10, 1.10):
            cbox(base, "timber", (0.28, 2.35, 0.28), (sx, 1.25, sz), w2.C_TIMBER_DK, ch=0.025)
            cbox(base, "steel", (0.36, 0.22, 0.36), (sx, 0.38, sz), w2.C_IRON_DK, ch=0.015)
            cbox(base, "steel", (0.36, 0.18, 0.36), (sx, 2.15, sz), w2.C_RUST, ch=0.015)
        gbeam(base, "timber", (sx, 1.45, 1.15), (sx, 0.22, 1.65), 0.18, w2.C_TIMBER)
        gbeam(base, "timber", (sx, 1.45, -1.15), (sx, 0.22, -1.65), 0.18, w2.C_TIMBER)
    # Forged chains wrapping the top stakes over the 5-log stack
    w2.chain_sag(base, "steel", (-1.35, 2.15, 1.12), (1.35, 2.15, 1.12), sag=0.14, links=9, r=0.052)
    w2.chain_sag(base, "steel", (-1.35, 2.15, -1.12), (1.35, 2.15, -1.12), sag=0.14, links=9, r=0.052)
    w2.chain_sag(base, "steel", (-1.35, 2.12, 1.12), (-1.35, 2.12, -1.12), sag=0.20, links=8, r=0.048)
    w2.chain_sag(base, "steel", (1.35, 2.12, 1.12), (1.35, 2.12, -1.12), sag=0.20, links=8, r=0.048)

    # 5 stacked pit-prop logs (3 bottom row seated on skids, 2 top row nestled tightly on bottom row!)
    for i, (lz, ly, col) in enumerate((
        (-0.58, 0.54, w2.C_TIMBER),
        (0.00, 0.54, w2.C_TIMBER_DK),
        (0.58, 0.54, w2.C_TIMBER_LT),
        (-0.29, 0.99, w2.C_TIMBER_LT),
        (0.29, 0.99, w2.C_TIMBER),
    )):
        _add_prop_log_x(base, "timber", (0.0, ly, lz), length=3.60, radius=0.275, segs=10, color=col)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=1.2)
    w2.export_w2_camp(root, "pit_log_rick", max_tris=8000, max_draws=6)


def build_broken():
    w2.setup_w2_slots()
    root = common.empty("PitLogRickBroken")
    timber = Part("BrokenTimber")
    for sx in (-1.35, 1.35):
        cbox(timber, "timber", (0.38, 0.30, 3.20), (sx, 0.15, 0.0), w2.C_TIMBER_DK, ch=0.025)
        cbox(timber, "timber", (0.28, 1.15, 0.28), (sx, 0.65, -1.10), w2.C_TIMBER_DK, ch=0.02)
        cbox(timber, "timber", (0.28, 0.92, 0.28), (sx, 0.48, 1.10), w2.C_TIMBER, ch=0.02)
        # Snapped fallen upper stake pieces resting flat on ground y=0
        cbox(timber, "timber", (0.26, 0.26, 1.45), (sx + 0.38, 0.13, 1.68), w2.C_TIMBER_LT, ch=0.02, rot=(0.0, 0.0, sx * 0.28))
    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)

    steel = Part("BrokenSteel")
    for sx in (-1.35, 1.35):
        cbox(steel, "steel", (0.36, 0.22, 0.36), (sx, 0.38, -1.10), w2.C_IRON_DK, ch=0.015)
        cbox(steel, "steel", (0.36, 0.22, 0.36), (sx, 0.38, 1.10), w2.C_IRON_DK, ch=0.015)
    w2.chain_sag(steel, "steel", (-1.15, 0.05, 0.25), (1.15, 0.05, 0.85), sag=0.0, links=7, r=0.048)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.4)
    w2.export_w2_camp(root, "pit_log_rick_broken", max_tris=1500, max_draws=2)


if __name__ == "__main__":
    build_whole()
    build_broken()
