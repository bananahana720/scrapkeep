"""World 1 Flume barge yard breakable stores:
  - yard_crate.glb        (2.2 x 2.0 x 2.2 m, <= 500 T, 2 D: timber + mooring_rope)
  - yard_crate_broken.glb (<= 0.48 m high, <= 500 T, 1 D: timber)
  - yard_drum.glb         (1.7 x 2.3 x 1.7 m, <= 500 T, 2 D: sluice_iron + signal_orange)
  - yard_drum_broken.glb  (<= 0.48 m high, <= 500 T, 1 D: sluice_iron)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/yard_stores.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
import _yard_common as yc  # noqa: E402
from _yard_common import Part, cbox, gcyl  # noqa: E402
import common  # noqa: E402

C_WARN = (0.94, 0.46, 0.14)
C_TAR = (0.09, 0.08, 0.08)


def build_crate():
    yc.setup_yard_slots()
    root = common.empty("yard_crate")
    p = Part("Crate")
    # Slatted timber crate 2.2 x 2.0 x 2.2 m seated on y=0.0, corner posts painted warm signal orange at tips ("smash me!")
    cbox(p, "timber", (2.06, 0.18, 2.06), (0.0, 0.09, 0.0), fl.C_TIMBER_WET, ch=0.0)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cbox(p, "timber", (0.24, 1.98, 0.24), (sx * 0.96, 0.99, sz * 0.96), fl.C_TIMBER_MID, ch=0.0)
            # Painted orange corner bump cap near top
            cbox(p, "timber", (0.28, 0.34, 0.28), (sx * 0.96, 1.81, sz * 0.96), C_WARN, ch=0.0)
    # Horizontal side slats with open gaps so player sees rope coiled inside (offset length avoids coplanar corner weld!)
    for sy in (0.42, 0.96, 1.50):
        col = C_WARN if sy == 0.96 else fl.C_TIMBER_DRY
        for sz in (-1, 1):
            cbox(p, "timber", (2.18, 0.34, 0.10), (0.0, sy, sz * 1.04), col, ch=0.0)
        for sx in (-1, 1):
            cbox(p, "timber", (0.10, 0.34, 1.94), (sx * 1.04, sy, 0.0), col, ch=0.0)
    # Pale coiled mooring rope mound seated firmly on crate floor (y=0.18) inside open slats
    yc.rope_helix_uv(p, "mooring_rope", (0.0, 0.0, 0.0), radius=0.58, y_start=0.32, y_end=1.64, turns=2.6, rope_r=0.20, segs_loop=8, segs_tube=5, color=yc.C_ROPE_LT)
    yc.seat_on_ground(p, 0.0)
    yc.finish_yard(p, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=True)
    yc.export_yard(root, "yard_crate", max_tris=500, max_draws=3)


def build_crate_broken():
    yc.setup_yard_slots()
    root = common.empty("yard_crate_broken")
    p = Part("CrateBroken")
    # Flat scattered plank splinters & corner chunks <= 0.45 m high, 1 draw (`timber`)
    cbox(p, "timber", (1.65, 0.12, 1.48), (0.0, 0.06, 0.0), fl.C_TIMBER_WET, ch=0.0)
    planks = [
        (0.55, 0.14, 0.92, 1.85, 0.09, 0.30, (0.04, 0.05, 0.32), fl.C_TIMBER_MID),
        (-0.88, 0.13, 0.65, 1.65, 0.09, 0.28, (-0.04, -0.04, -0.58), C_WARN),
        (0.18, 0.13, -1.05, 1.48, 0.09, 0.26, (0.03, 0.04, 1.15), fl.C_TIMBER_DRY),
        (-1.12, 0.15, -0.45, 0.95, 0.09, 0.26, (-0.05, 0.05, 0.72), fl.C_TIMBER_MID),
        (1.08, 0.12, -0.78, 1.24, 0.09, 0.28, (0.03, -0.04, -0.42), C_WARN),
        (-0.18, 0.18, 0.22, 0.88, 0.14, 0.16, (0.0, 0.04, 0.42), fl.C_TIMBER_WET),
    ]
    for px, py, pz, sx, sy, sz, rot, col in planks:
        cbox(p, "timber", (sx, sy, sz), (px, py, pz), col, rot=rot, ch=0.0)
    yc.seat_on_ground(p, 0.0)
    yc.finish_yard(p, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)
    yc.export_yard(root, "yard_crate_broken", max_tris=500, max_draws=1)


def build_drum():
    yc.setup_yard_slots()
    root = common.empty("yard_drum")
    p = Part("Drum")
    # Stout steel tar drum (diameter 1.70 m, height 2.30 m)
    gcyl(p, "sluice_iron", 0.78, 0.78, 2.28, (0.0, 1.14, 0.0), fl.C_IRON_DK, segs=16)
    # Three rolling chime ribs protruding cleanly to radius 0.85 m (width 1.70 exact!)
    for ry in (0.12, 0.86, 1.44, 2.18):
        gcyl(p, "sluice_iron", 0.85, 0.85, 0.14, (0.0, ry, 0.0), C_TAR if ry == 2.18 else fl.C_OLD_PAINT, segs=16)
    # Vivid signal-orange middle hazard band ("smash me" readability at 30-60 m!)
    gcyl(p, "signal_orange", 0.805, 0.805, 0.56, (0.0, 1.15, 0.0), (1.0, 0.94, 0.88), segs=16)
    # Top bung caps & black tar drip skirt down one side
    gcyl(p, "sluice_iron", 0.14, 0.14, 0.08, (0.34, 2.28, 0.22), fl.C_IRON_BRIGHT, segs=8)
    gcyl(p, "sluice_iron", 0.10, 0.10, 0.07, (-0.36, 2.28, -0.18), C_TAR, segs=8)
    yc.seat_on_ground(p, 0.0)
    yc.finish_yard(p, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)
    yc.export_yard(root, "yard_drum", max_tris=500, max_draws=2)


def build_drum_broken():
    yc.setup_yard_slots()
    root = common.empty("yard_drum_broken")
    p = Part("DrumBroken")
    # Crushed flat steel drum resting under 0.45 m + black glossy tar spill puddle skirt
    gcyl(p, "sluice_iron", 1.55, 1.48, 0.08, (0.0, 0.04, 0.0), C_TAR, segs=14)
    gcyl(p, "sluice_iron", 0.86, 0.72, 0.28, (-0.12, 0.18, 0.08), fl.C_IRON_DK, segs=12, rot=(0.05, 0.04, 0.35))
    cbox(p, "sluice_iron", (1.28, 0.20, 0.96), (0.18, 0.22, -0.10), fl.C_RUST, rot=(0.06, -0.05, -0.45), ch=0.02)
    yc.seat_on_ground(p, 0.0)
    yc.finish_yard(p, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)
    yc.export_yard(root, "yard_drum_broken", max_tris=500, max_draws=1)


if __name__ == "__main__":
    build_crate()
    build_crate_broken()
    build_drum()
    build_drum_broken()
