"""Camp Part A #30: tool_wall.glb (+ _lod1, _lod2)

Wire frame hanging on the wagon with real tools (3.6 x 2.6 x 0.3 m, <= 3,000 tris):
  - Welded angle-iron perimeter frame + cross-wire grid + rear mounting cleats
  - Open-end & box spanners (graduated sizes hanging on steel pegs)
  - Ball-peen / claw hammer, handsaw, pry bar, coil of hose/cable
  - Chain hoist block with hanging chain loop & forged hook
  - Old steel welding mask with recessed dark visor slit

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/tool_wall.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _camp_parts_a as ca  # noqa: E402


def _add_spanner(b, x, y_top, length, head_w):
    # Steel shaft hanging from peg + forged open-end jaw at top + ring box at bottom (seated close to wire grid!)
    b.cyl("camp_iron", (x, y_top + 0.02, -0.02), (x, y_top + 0.02, 0.075), 0.018, 0.018, segs=6)  # peg
    b.box("camp_worn", (head_w * 0.42, length, 0.048), (x, y_top - length * 0.5, 0.028), ch=0.004)
    # C-jaw top collar (two prongs)
    b.box("camp_worn", (head_w, 0.045, 0.046), (x, y_top - 0.01, 0.048), ch=0.004)
    for sx in (-1.0, 1.0):
        b.box("camp_worn", (head_w * 0.28, 0.075, 0.046), (x + sx * head_w * 0.36, y_top + 0.035, 0.048), ch=0.004)
    # Lower ring end
    b.cyl("camp_worn", (x, y_top - length, 0.028), (x, y_top - length, 0.072), head_w * 0.52, head_w * 0.52, segs=10)


def build():
    ca.reset()
    root = ca.make_root("tool_wall")
    b = ca.Builder("tool_wall_body", (0.0, 0.0, 0.0))

    # Origin at bottom-center (0, 0, 0), hanging in XY plane, front faces +Z (3.6 x 2.6 x 0.3 m).
    w, h = 3.60, 2.60
    hw = w * 0.5
    # Heavy welded angle-iron perimeter frame + rear stand-off wall mounting cleats
    b.angle_iron("camp_iron", (-hw, 0.08, 0.0), (hw, 0.08, 0.0), leg_w=0.09, thick=0.018)
    b.angle_iron("camp_iron", (-hw, h, 0.0), (hw, h, 0.0), leg_w=0.09, thick=0.018, rot_deg=180)
    b.angle_iron("camp_iron", (-hw, 0.08, 0.0), (-hw, h, 0.0), leg_w=0.09, thick=0.018)
    b.angle_iron("camp_iron", (hw, 0.08, 0.0), (hw, h, 0.0), leg_w=0.09, thick=0.018, rot_deg=180)
    for mx in (-1.35, 1.35):
        for my in (0.45, 2.25):
            b.box("camp_plate", (0.14, 0.14, 0.14), (mx, my, -0.07), ch=0.006)
    # Welded steel mesh wire grid bars (vertical + horizontal)
    for i in range(1, 9):
        gx = -hw + i * (w / 9.0)
        b.cyl("camp_iron", (gx, 0.08, 0.0), (gx, h, 0.0), 0.016, 0.016, segs=5)
    for j in range(1, 6):
        gy = 0.08 + j * ((h - 0.08) / 6.0)
        b.cyl("camp_iron", (-hw, gy, 0.0), (hw, gy, 0.0), 0.016, 0.016, segs=5)

    # Graduated spanners hanging on left-center (x = -1.45..-0.55)
    for idx, (sx, slen, sw) in enumerate(((-1.42, 0.72, 0.13), (-1.18, 0.62, 0.11), (-0.96, 0.52, 0.095), (-0.76, 0.44, 0.085), (-0.56, 0.38, 0.075))):
        _add_spanner(b, sx, 2.18, slen, sw)

    # Heavy hammer (x = -1.22, y = 1.15)
    b.cyl("camp_iron", (-1.22, 1.18, -0.01), (-1.22, 1.18, 0.11), 0.016, 0.016, segs=6)
    b.box("camp_timber", (0.065, 0.68, 0.048), (-1.22, 0.84, 0.09), rot_g=(0.0, 0.0, 0.03), ch=0.008)
    b.box("camp_iron", (0.28, 0.095, 0.085), (-1.22, 1.18, 0.09), ch=0.01)
    b.cyl("camp_worn", (-1.38, 1.18, 0.09), (-1.34, 1.18, 0.09), 0.048, 0.042, segs=8)

    # Handsaw hanging horizontally-tilted (x = -0.25..+0.48, y = 1.05)
    b.box("camp_worn", (0.86, 0.18, 0.024), (-0.08, 0.92, 0.08), rot_g=(0.0, 0.0, -0.08), ch=0.003)
    b.box("camp_timber", (0.22, 0.24, 0.055), (-0.56, 0.98, 0.08), rot_g=(0.0, 0.0, -0.08), ch=0.01)

    # Pry bar (vertical diagonal bar at x = +0.56, seated close to wire frame!)
    b.box("camp_iron", (0.05, 1.28, 0.055), (0.58, 1.12, 0.046), rot_g=(0.0, 0.0, 0.06), ch=0.006)
    b.box("camp_worn", (0.12, 0.05, 0.06), (0.54, 0.48, 0.065), rot_g=(0.35, 0.0, 0.06), ch=0.004)

    # Chain hoist block (x = +1.08, y = 2.02) with chain loop & forged hook!
    b.cyl("camp_plate", (1.08, 2.02, 0.02), (1.08, 2.02, 0.22), 0.22, 0.22, segs=12, smooth=True)
    b.cyl("camp_iron", (1.08, 2.02, 0.20), (1.08, 2.02, 0.26), 0.14, 0.14, segs=10)
    b.swept_tube("camp_iron", [
        (0.95, 1.88, 0.12), (0.94, 1.12, 0.12), (1.08, 0.72, 0.12), (1.22, 1.12, 0.12), (1.21, 1.88, 0.12)
    ], radius=0.026, segs=6)
    b.swept_tube("camp_worn", [
        (1.08, 2.22, 0.12), (1.08, 2.38, 0.12), (1.16, 2.42, 0.12), (1.18, 2.32, 0.12)
    ], radius=0.022, segs=6)

    # Old steel welding mask hanging top-center (x = 0.0, y = 2.02)
    b.box("camp_iron", (0.38, 0.48, 0.20), (0.0, 1.98, 0.12), rot_g=(0.08, 0.0, 0.04), ch=0.03)
    b.box("camp_plate", (0.26, 0.12, 0.06), (0.0, 2.04, 0.21), ch=0.008)  # recessed visor frame
    b.box("camp_worn", (0.20, 0.06, 0.04), (0.0, 2.04, 0.23))  # dark lens slot strip

    b.auto_wear(seed=97, oil_pts_g=[((1.08, 1.95, 0.12), 0.55)])
    b.to_object(parent=root)
    ca.make_colonly("tool_wall", [((3.60, 2.60, 0.30), (0.0, 1.30, 0.08), (0, 0, 0))], parent=root)
    ca.build_lods_and_export("tool_wall", root, near_cap=3000, lod2_min_diag=0.22)


if __name__ == "__main__":
    build()
