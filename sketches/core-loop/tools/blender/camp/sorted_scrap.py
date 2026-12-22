"""Camp Part A #27: pipe_length.glb, rail_length.glb, plate_stack.glb, sleeper_stack.glb (+ _lod1, _lod2)

Sorted salvage stacks beside the workshop (400..900 tris each):
  - `pipe_length`   (6.0 x 0.8 m)  flanged iron pipe with cradle chocks
  - `rail_length`   (6.0 x 0.25 m) forged railway rail with fishplate holes
  - `plate_stack`   (2.4 x 0.5 x 1.6 m) stacked riveted steel sheets on timber skids
  - `sleeper_stack` (2.6 x 1.2 x 1.8 m) stacked railway sleepers, slightly askew

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/sorted_scrap.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _camp_parts_a as ca  # noqa: E402


def build_pipe_length():
    ca.reset()
    root = ca.make_root("pipe_length")
    b = ca.Builder("pipe_body", (0.0, 0.0, 0.0))
    for sx in (-1.95, 1.95):
        b.box("camp_timber", (0.30, 0.28, 0.90), (sx, 0.04, 0.0), ch=0.015)
    b.cyl("camp_plate", (-2.95, 0.42, 0.0), (2.95, 0.42, 0.0), 0.28, 0.28, segs=16, smooth=True)
    for fx in (-2.95, 2.95):
        b.cyl("camp_iron", (fx - 0.06, 0.42, 0.0), (fx + 0.06, 0.42, 0.0), 0.39, 0.39, segs=16, smooth=True)
    b.cyl("camp_iron", (-0.08, 0.42, 0.0), (0.08, 0.42, 0.0), 0.31, 0.31, segs=14, smooth=True)
    b.auto_wear(seed=241)
    b.to_object(parent=root)
    ca.make_colonly("pipe_length", [((6.0, 0.78, 0.78), (0.0, 0.39, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export("pipe_length", root, near_cap=900, lod2_min_diag=0.25)


def build_rail_length():
    ca.reset()
    root = ca.make_root("rail_length")
    b = ca.Builder("rail_body", (0.0, 0.0, 0.0))
    pts = [
        (-0.12, 0.00), (0.12, 0.00), (0.12, 0.032), (0.042, 0.048),
        (0.034, 0.16), (0.082, 0.18), (0.082, 0.24), (-0.082, 0.24),
        (-0.082, 0.18), (-0.034, 0.16), (-0.042, 0.048), (-0.12, 0.032),
    ]
    b.prism_profile("camp_worn", pts, (-3.0, 0.0, 0.0), (3.0, 0.0, 0.0), up_hint_g=(0, 1, 0))
    b.box("camp_iron", (0.48, 0.14, 0.04), (2.72, 0.11, 0.045))
    b.box("camp_iron", (0.48, 0.14, 0.04), (-2.72, 0.11, -0.045))
    b.auto_wear(seed=251)
    b.to_object(parent=root)
    ca.make_colonly("rail_length", [((6.0, 0.26, 0.26), (0.0, 0.12, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export("rail_length", root, near_cap=600, lod2_min_diag=0.20)


def build_plate_stack():
    ca.reset()
    root = ca.make_root("plate_stack")
    b = ca.Builder("plate_stack_body", (0.0, 0.0, 0.0))
    for sx in (-0.85, 0.85):
        b.box("camp_timber", (0.22, 0.18, 1.56), (sx, 0.04, 0.0), ch=0.01)
    for i in range(5):
        ang = (ca.hn(17, i) - 0.5) * 0.08
        ox = (ca.hn(23, i) - 0.5) * 0.10
        oz = (ca.hn(29, i) - 0.5) * 0.08
        slot = "camp_iron" if i % 2 == 0 else "camp_plate"
        b.box(slot, (2.36 - i * 0.05, 0.068, 1.58 - i * 0.04), (ox, 0.16 + i * 0.068, oz), rot_g=(0.0, ang, 0.0), ch=0.008)
    b.auto_wear(seed=257)
    b.to_object(parent=root)
    ca.make_colonly("plate_stack", [((2.40, 0.52, 1.60), (0.0, 0.26, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export("plate_stack", root, near_cap=600, lod2_min_diag=0.22)


def build_sleeper_stack():
    ca.reset()
    root = ca.make_root("sleeper_stack")
    b = ca.Builder("sleeper_stack_body", (0.0, 0.0, 0.0))
    for layer in range(4):
        ly = 0.08 + layer * 0.28
        for k in range(3):
            if layer % 2 == 0:
                oz = -0.58 + k * 0.58
                b.box("camp_timber", (2.58, 0.29, 0.36), ((ca.hn(31, layer * 3 + k) - 0.5) * 0.12, ly, oz),
                      rot_g=(0.0, (ca.hn(37, layer + k) - 0.5) * 0.06, 0.0), ch=0.018)
            else:
                ox = -0.78 + k * 0.78
                b.box("camp_timber", (0.36, 0.29, 1.80), (ox, ly, (ca.hn(41, layer * 3 + k) - 0.5) * 0.10),
                      rot_g=(0.0, (ca.hn(43, layer + k) - 0.5) * 0.05, 0.0), ch=0.018)
    b.auto_wear(seed=263)
    b.to_object(parent=root)
    ca.make_colonly("sleeper_stack", [((2.60, 1.22, 1.82), (0.0, 0.58, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export("sleeper_stack", root, near_cap=900, lod2_min_diag=0.25)


if __name__ == "__main__":
    build_pipe_length()
    build_rail_length()
    build_plate_stack()
    build_sleeper_stack()
