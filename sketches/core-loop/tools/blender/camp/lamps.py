"""Camp Parts A #22-24: work_lamp.glb, lamp_pole.glb, bulb.glb (+ _lod1, _lod2)

- `work_lamp` (1.0 x 1.2 x 1.0 m, <= 900 tris): flood lamp of the dam with a wire cage,
  yoke stand, and one dented reflector side. Empty `light`, own material `glass`.
- `lamp_pole` (0.4 x 6.2 x 0.4 m, <= 500 tris): steel drill rod set in an oil drum
  filled with concrete (buried -0.3 m). Empties `cable_a`, `cable_b`.
- `bulb` (0.28 x 0.42 x 0.28 m, <= 220 tris): hanging string bulb with socket and
  dented tin hat. Own material `glass`.

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/lamps.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _camp_parts_a as ca  # noqa: E402


def build_work_lamp():
    ca.reset()
    root = ca.make_root("work_lamp")
    b = ca.Builder("work_lamp_body", (0.0, 0.0, 0.0))

    # Ground base plate + yoke tripod legs (total ~1.0 x 1.2 x 1.0 m)
    b.cyl("camp_iron", (0.0, -0.04, 0.0), (0.0, 0.06, 0.0), 0.36, 0.32, segs=12, smooth=True)
    b.cyl("camp_iron", (0.0, 0.06, 0.0), (0.0, 0.52, 0.0), 0.055, 0.050, segs=10, smooth=True)
    # U-yoke cradling flood lamp housing
    b.box("camp_iron", (0.64, 0.055, 0.06), (0.0, 0.52, 0.0), ch=0.008)
    for sx in (-1.0, 1.0):
        b.box("camp_iron", (0.05, 0.42, 0.06), (sx * 0.30, 0.72, 0.0), ch=0.006)
        b.cyl("camp_worn", (sx * 0.34, 0.88, 0.0), (sx * 0.25, 0.88, 0.0), 0.045, 0.045, segs=8)
    # Cylindrical-conical flood lamp housing aiming slightly forward (+Z) and slightly dented on +X side!
    b.cyl("camp_plate", (0.0, 0.88, -0.26), (0.0, 0.88, 0.16), 0.18, 0.31, segs=14, smooth=True)
    b.box("camp_iron", (0.14, 0.20, 0.22), (0.20, 0.90, 0.04), rot_g=(0.0, -0.18, 0.14), ch=0.01)  # dent patch
    # Front rim collar + wire cage arcs across lens
    b.cyl("camp_iron", (0.0, 0.88, 0.15), (0.0, 0.88, 0.22), 0.33, 0.33, segs=14, smooth=True)
    for ang_deg in (0.0, 90.0):
        ang = math.radians(ang_deg)
        ux, uy = math.cos(ang), math.sin(ang)
        pts = [(ux * 0.30, 0.88 + uy * 0.30, 0.19),
               (ux * 0.18, 0.88 + uy * 0.18, 0.30),
               (-ux * 0.18, 0.88 - uy * 0.18, 0.30),
               (-ux * 0.30, 0.88 - uy * 0.30, 0.19)]
        b.swept_tube("camp_worn", pts, radius=0.016, segs=5)
    # Own material `glass` lens
    b.cyl("glass", (0.0, 0.88, 0.16), (0.0, 0.88, 0.19), 0.28, 0.28, segs=14, smooth=True)

    b.auto_wear(seed=201, skip_slots=("glass",))
    b.to_object(parent=root)
    ca.make_empty("light", (0.0, 0.88, 0.26), (0.0, -0.10, 0.99), parent=root)
    ca.make_colonly("work_lamp", [((0.72, 1.15, 0.72), (0.0, 0.56, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export("work_lamp", root, near_cap=900, lod2_min_diag=0.22)


def build_lamp_pole():
    ca.reset()
    root = ca.make_root("lamp_pole")
    b = ca.Builder("lamp_pole_body", (0.0, 0.0, 0.0))

    # Oil drum filled with concrete (buried -0.30 m)
    b.cyl("camp_plate", (0.0, -0.30, 0.0), (0.0, 0.86, 0.0), 0.30, 0.30, segs=14, smooth=True)
    for ry in (0.18, 0.52):
        b.cyl("camp_iron", (0.0, ry, 0.0), (0.0, ry + 0.04, 0.0), 0.315, 0.315, segs=14, smooth=True)
    b.cyl("camp_concrete", (0.0, 0.82, 0.0), (0.0, 0.89, 0.0), 0.285, 0.285, segs=12, smooth=True)
    # Clamped steel drill rod rising to 6.2 m with flanged collar coupler at 3.1 m & top T-hook
    b.cyl("camp_iron", (0.0, 0.0, 0.0), (0.0, 6.20, 0.0), 0.075, 0.058, segs=10, smooth=True)
    b.cyl("camp_worn", (0.0, 3.02, 0.0), (0.0, 3.22, 0.0), 0.115, 0.115, segs=10, smooth=True)
    b.box("camp_iron", (0.48, 0.07, 0.07), (0.0, 5.95, 0.0), ch=0.006)
    b.cyl("camp_worn", (-0.20, 5.82, 0.0), (-0.20, 5.98, 0.0), 0.032, 0.032, segs=6)
    b.cyl("camp_worn", (0.20, 5.82, 0.0), (0.20, 5.98, 0.0), 0.032, 0.032, segs=6)

    b.auto_wear(seed=211)
    b.to_object(parent=root)
    ca.make_empty("cable_a", (-0.20, 5.84, 0.0), (-1.0, 0.0, 0.0), parent=root)
    ca.make_empty("cable_b", (0.20, 5.84, 0.0), (1.0, 0.0, 0.0), parent=root)
    ca.make_colonly("lamp_pole", [((0.62, 1.20, 0.62), (0.0, 0.30, 0.0), (0, 0, 0)), ((0.26, 5.40, 0.26), (0.0, 3.50, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export("lamp_pole", root, near_cap=500, lod2_min_diag=0.22)


def build_bulb():
    ca.reset()
    root = ca.make_root("bulb")
    b = ca.Builder("bulb_body", (0.0, 0.0, 0.0))

    # Origin at top wire hanger (hangs downward to y = -0.42 m!)
    b.cyl("camp_iron", (0.0, 0.0, 0.0), (0.0, -0.09, 0.0), 0.048, 0.056, segs=10, smooth=True)
    # Small dented tin shade hat (merge into camp_iron so bulb <= 2 draws!)
    b.cyl("camp_iron", (0.0, -0.08, 0.0), (0.0, -0.17, 0.0), 0.056, 0.145, segs=12, smooth=True)
    # Glass bulb pear
    b.cyl("glass", (0.0, -0.16, 0.0), (0.0, -0.26, 0.0), 0.045, 0.085, segs=10, smooth=True)
    b.cyl("glass", (0.0, -0.26, 0.0), (0.0, -0.35, 0.0), 0.085, 0.072, segs=10, smooth=True)
    b.cyl("glass", (0.0, -0.35, 0.0), (0.0, -0.41, 0.0), 0.072, 0.025, segs=10, smooth=True)

    b.auto_wear(seed=223, skip_slots=("glass",))
    b.to_object(parent=root)
    ca.build_lods_and_export("bulb", root, near_cap=220, lod2_min_diag=0.05)


if __name__ == "__main__":
    build_work_lamp()
    build_lamp_pole()
    build_bulb()
