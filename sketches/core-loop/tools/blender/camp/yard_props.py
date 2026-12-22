"""Camp Part A #28: drum_a, drum_b, crate_a (+ _broken), crate_b (+ _broken), jerrycan, bucket (+ _lod1, _lod2)

Used yard containers (300..700 tris each):
  - `drum_a`         (1.0 x 1.4 m) sealed oil drum with rolled ribs & bung caps
  - `drum_b`         (1.0 x 1.4 m) cut-open oil drum water butt (hollow top!)
  - `crate_a`        (1.6 x 1.2 x 1.2 m) nailed timber shipping crate, whole
  - `crate_a_broken` (1.6 x 1.2 x 1.2 m) smashed corner boards + loose slats
  - `crate_b`        (1.5 x 0.9 x 1.2 m) open-lid crate (lid off!)
  - `crate_b_broken` (1.5 x 0.9 x 1.2 m) broken open crate
  - `jerrycan`       (0.45 x 0.62 x 0.24 m) stamped steel fuel can with handle & spout
  - `bucket`         (0.55 x 0.60 x 0.55 m) galvanized bucket with wire bail

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/yard_props.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _camp_parts_a as ca  # noqa: E402


def build_drum(name, open_top=False):
    ca.reset()
    root = ca.make_root(name)
    b = ca.Builder(f"{name}_body", (0.0, 0.0, 0.0))
    b.cyl("camp_plate", (0.0, -0.02, 0.0), (0.0, 1.38, 0.0), 0.49, 0.49, segs=16, smooth=True)
    for ry in (0.04, 0.46, 0.92, 1.34):
        b.cyl("camp_iron", (0.0, ry - 0.04, 0.0), (0.0, ry + 0.04, 0.0), 0.52, 0.52, segs=18, smooth=True)
    if not open_top:
        b.cyl("camp_iron", (0.20, 1.38, 0.14), (0.20, 1.43, 0.14), 0.065, 0.065, segs=8)
        b.cyl("camp_iron", (-0.18, 1.38, -0.14), (-0.18, 1.42, -0.14), 0.040, 0.040, segs=8)
    else:
        # Dark recessed interior lip disc simulating cut-open water butt (<= 2 draws!)
        b.cyl("camp_iron", (0.0, 1.18, 0.0), (0.0, 1.36, 0.0), 0.45, 0.45, segs=16, smooth=True)
        b.cyl("camp_iron", (0.0, 1.34, 0.0), (0.0, 1.40, 0.0), 0.48, 0.44, segs=16, smooth=True)
    b.auto_wear(seed=271 if not open_top else 277)
    b.to_object(parent=root)
    ca.make_colonly(name, [((0.98, 1.40, 0.98), (0.0, 0.68, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export(name, root, near_cap=700, lod2_min_diag=0.22)


def build_crate(name, w, h, d, lid_off=False, broken=False):
    ca.reset()
    root = ca.make_root(name)
    b = ca.Builder(f"{name}_body", (0.0, 0.0, 0.0))
    hw, hd = w * 0.5, d * 0.5
    # Corner timber posts (merge wood into camp_plank so crate <= 2 draws!)
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            ang = 0.14 if (broken and sx > 0 and sz > 0) else 0.0
            b.box("camp_plank", (0.14, h, 0.14), (sx * (hw - 0.07), h * 0.5 - 0.02, sz * (hd - 0.07)), rot_g=(ang, 0.0, -ang), ch=0.008)
    # Horizontal side boards
    n_slats = 4
    sh = h / float(n_slats)
    for r in range(n_slats):
        ry = (r + 0.5) * sh - 0.02
        for sz in (-1.0, 1.0):
            if broken and sz > 0 and r >= 2:
                # Broken dangling plank
                b.box("camp_plank", (w * 0.65, sh - 0.025, 0.055), (-w * 0.18, ry - 0.06, sz * (hd - 0.02)), rot_g=(0.0, 0.0, -0.22), ch=0.0)
            else:
                b.box("camp_plank", (w, sh - 0.022, 0.055), (0.0, ry, sz * (hd - 0.02)), ch=0.0)
        for sx in (-1.0, 1.0):
            if broken and sx > 0 and r == n_slats - 1:
                continue
            b.box("camp_plank", (0.055, sh - 0.022, d - 0.04), (sx * (hw - 0.02), ry, 0.0), ch=0.0)
    # Floor deck
    b.box("camp_plank", (w - 0.08, 0.08, d - 0.08), (0.0, 0.04, 0.0))
    if not lid_off and not broken:
        b.box("camp_plank", (w + 0.04, 0.075, d + 0.04), (0.0, h + 0.015, 0.0), ch=0.008)
        b.box("camp_iron", (0.09, 0.04, d + 0.06), (-hw * 0.55, h + 0.04, 0.0))
        b.box("camp_iron", (0.09, 0.04, d + 0.06), (hw * 0.55, h + 0.04, 0.0))
    if broken:
        # Scattered broken board lying at front base
        b.box("camp_plank", (w * 0.72, 0.055, 0.24), (0.28, 0.03, hd + 0.34), rot_g=(0.0, 0.34, 0.0), ch=0.005)
    b.auto_wear(seed=281 if not broken else 283)
    b.to_object(parent=root)
    ca.make_colonly(name, [((w, h, d), (0.0, h * 0.5, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export(name, root, near_cap=650, lod2_min_diag=0.22)


def build_jerrycan():
    ca.reset()
    root = ca.make_root("jerrycan")
    b = ca.Builder("jerrycan_body", (0.0, 0.0, 0.0))
    b.box("camp_plate", (0.42, 0.54, 0.22), (0.0, 0.27, 0.0), ch=0.025)
    # Recessed X stamp rib
    b.box("camp_iron", (0.26, 0.035, 0.24), (0.0, 0.28, 0.0), rot_g=(0.0, 0.0, 0.65))
    b.box("camp_iron", (0.26, 0.035, 0.24), (0.0, 0.28, 0.0), rot_g=(0.0, 0.0, -0.65))
    # Top carrying handles + angled pouring spout
    for sz in (-0.065, 0.065):
        b.box("camp_iron", (0.28, 0.065, 0.032), (-0.04, 0.57, sz), ch=0.008)
    b.cyl("camp_worn", (0.14, 0.52, 0.0), (0.19, 0.63, 0.0), 0.040, 0.034, segs=8)
    b.auto_wear(seed=293)
    b.to_object(parent=root)
    ca.build_lods_and_export("jerrycan", root, near_cap=350, lod2_min_diag=0.10)


def build_bucket():
    ca.reset()
    root = ca.make_root("bucket")
    b = ca.Builder("bucket_body", (0.0, 0.0, 0.0))
    b.cyl("camp_worn", (0.0, 0.0, 0.0), (0.0, 0.52, 0.0), 0.20, 0.28, segs=14, smooth=True)
    b.cyl("camp_iron", (0.0, 0.49, 0.0), (0.0, 0.54, 0.0), 0.285, 0.292, segs=14, smooth=True)
    b.cyl("camp_iron", (0.0, 0.14, 0.0), (0.0, 0.18, 0.0), 0.228, 0.232, segs=14, smooth=True)
    b.swept_tube("camp_iron", [(-0.27, 0.50, 0.0), (-0.22, 0.72, 0.0), (0.0, 0.78, 0.0), (0.22, 0.72, 0.0), (0.27, 0.50, 0.0)],
                 radius=0.016, segs=6)
    b.auto_wear(seed=307)
    b.to_object(parent=root)
    ca.build_lods_and_export("bucket", root, near_cap=350, lod2_min_diag=0.10)


if __name__ == "__main__":
    build_drum("drum_a", open_top=False)
    build_drum("drum_b", open_top=True)
    build_crate("crate_a", 1.60, 1.20, 1.20, lid_off=False, broken=False)
    build_crate("crate_a_broken", 1.60, 1.20, 1.20, lid_off=True, broken=True)
    build_crate("crate_b", 1.50, 0.90, 1.20, lid_off=True, broken=False)
    build_crate("crate_b_broken", 1.50, 0.90, 1.20, lid_off=True, broken=True)
    build_jerrycan()
    build_bucket()
