"""Camp Part A #25: generator.glb (+ _lod1, _lod2)

A single-cylinder salvage engine with flywheel on skids (2.4 x 1.7 x 1.4 m, <= 4,500 tris):
  - Two heavy bolted timber skids (buried -0.15 m) + steel bedplate
  - Cast-iron horizontal cylinder block with cooling water hopper & head bolts
  - Mounted brass-capped fuel tank, belt pulley, flanged exhaust pipe stub
  - Node `flywheel` (origin strictly on crankshaft axle!) with 6 spokes & thick rim
  - Node `rocker` (origin strictly on rocker pivot!) that ticks on top of head
  - Empties `smoke` (exhaust outlet) and `sound` (cylinder center)
  - Solid: `generator-colonly`

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/generator.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _camp_parts_a as ca  # noqa: E402


def build():
    ca.reset()
    root = ca.make_root("generator")
    b = ca.Builder("generator_body", (0.0, 0.0, 0.0))

    # Two heavy timber skids buried slightly (-0.12 m) + cross braces
    for sz in (-0.42, 0.42):
        b.box("camp_timber", (2.35, 0.28, 0.24), (0.0, 0.04, sz), ch=0.015)
    for cx in (-0.82, 0.0, 0.82):
        b.box("camp_timber", (0.20, 0.20, 0.72), (cx, 0.08, 0.0), ch=0.012)

    # Heavy cast steel bedplate + anchor bolts
    b.box("camp_iron", (1.92, 0.14, 1.06), (0.0, 0.25, 0.0), ch=0.015)
    for bx in (-0.84, 0.84):
        for bz in (-0.42, 0.42):
            b.hex_bolt("camp_worn", (bx, 0.32, bz), (0, 1, 0), r=0.026, h=0.032, washer_r=0.044)

    # Cast crankcase pedestals + main crankshaft bearings (axle at x=-0.38, y=0.72)
    ax, ay = -0.38, 0.72
    for sz in (-0.34, 0.34):
        b.box("camp_iron", (0.56, 0.44, 0.18), (ax, 0.52, sz), ch=0.018)
        b.cyl("camp_iron", (ax, ay, sz - 0.11), (ax, ay, sz + 0.11), 0.14, 0.14, segs=16, smooth=True)
        b.cyl("camp_brass", (ax, ay + 0.14, sz), (ax, ay + 0.22, sz), 0.036, 0.032, segs=10)
    # Continuous forged crankshaft running out to flywheel (+Z) and belt pulley (-Z)
    b.cyl("camp_worn", (ax, ay, -0.64), (ax, ay, 0.64), 0.072, 0.072, segs=16, smooth=True)
    # Belt pulley on -Z end
    b.cyl("camp_plate", (ax, ay, -0.66), (ax, ay, -0.46), 0.26, 0.26, segs=18, smooth=True)

    # Horizontal single cylinder + cooling hopper tank + bolted cylinder head
    b.cyl("camp_iron", (-0.12, ay, 0.0), (0.78, ay, 0.0), 0.28, 0.28, segs=18, smooth=True)
    b.box("camp_iron", (0.72, 0.54, 0.58), (0.34, 1.06, 0.0), ch=0.025)  # cooling water hopper
    b.cyl("camp_plate", (0.34, 1.33, 0.0), (0.34, 1.40, 0.0), 0.16, 0.14, segs=12)  # hopper filler rim
    # Bolted cylinder head + 6 head studs
    b.cyl("camp_iron", (0.78, ay, 0.0), (0.94, ay, 0.0), 0.34, 0.30, segs=18, smooth=True)
    for k in range(6):
        ang = k * math.tau / 6.0
        b.hex_bolt("camp_worn", (0.94, ay + math.sin(ang) * 0.24, math.cos(ang) * 0.24), (1, 0, 0), r=0.022, h=0.028, washer_r=0.036)

    # Small brass-capped cylindrical fuel tank perched on rear frame brackets
    b.cyl("camp_plate", (-0.98, 1.02, -0.26), (-0.42, 1.02, -0.26), 0.19, 0.19, segs=14, smooth=True)
    b.cyl("camp_brass", (-0.70, 1.20, -0.26), (-0.70, 1.27, -0.26), 0.048, 0.048, segs=10)
    for sx in (-0.90, -0.50):
        b.box("camp_iron", (0.06, 0.62, 0.08), (sx, 0.62, -0.26))

    # Flanged exhaust pipe rising from cylinder head + muffler can
    b.pipe_flanged("camp_plate", [(0.84, ay + 0.24, 0.14), (0.84, 1.48, 0.14), (0.98, 1.66, 0.14)], radius=0.055, flange_r=0.10, bolts=4)
    b.cyl("camp_iron", (0.84, 1.28, 0.14), (0.84, 1.50, 0.14), 0.11, 0.11, segs=12, smooth=True)

    b.auto_wear(seed=149, oil_pts_g=[((ax, ay, 0.0), 0.72), ((0.84, ay, 0.0), 0.55)])
    b.to_object(parent=root)

    # Movable node `flywheel`: origin strictly on crankshaft axle (-0.38, 0.72, 0.56)!
    fw_pos = (ax, ay, 0.56)
    fb = ca.Builder("flywheel", fw_pos)
    r_f = 0.54
    segs = 24
    for k in range(segs):
        a0 = k * math.tau / segs
        a1 = (k + 1) * math.tau / segs
        fb.cyl("camp_iron", (ax + math.cos(a0) * r_f, ay + math.sin(a0) * r_f, 0.56),
               (ax + math.cos(a1) * r_f, ay + math.sin(a1) * r_f, 0.56), 0.075, 0.075, segs=8, smooth=True)
    for k in range(6):
        ang = k * math.tau / 6.0
        fb.cyl("camp_iron", fw_pos, (ax + math.cos(ang) * r_f, ay + math.sin(ang) * r_f, 0.56), 0.036, 0.032, segs=6)
    fb.cyl("camp_worn", (ax, ay, 0.48), (ax, ay, 0.64), 0.13, 0.13, segs=16, smooth=True)
    fb.auto_wear(seed=151, oil_pts_g=[(fw_pos, 0.35)])
    fb.to_object(parent=root)

    # Movable node `rocker`: origin strictly on rocker pivot (0.94, 0.96, 0.0)!
    rp = (0.94, 0.96, 0.0)
    rb = ca.Builder("rocker", rp)
    rb.cyl("camp_iron", (0.94, 0.96, -0.07), (0.94, 0.96, 0.07), 0.045, 0.045, segs=10, smooth=True)
    rb.box("camp_worn", (0.34, 0.055, 0.055), (0.94, 0.98, 0.0), rot_g=(0.0, 0.0, -0.08), ch=0.008)
    rb.auto_wear(seed=157)
    rb.to_object(parent=root)

    # Exact empties
    ca.make_empty("smoke", (0.98, 1.70, 0.14), (0.4, 0.92, 0.0), parent=root)
    ca.make_empty("sound", (0.32, ay, 0.0), (0.0, 0.0, 1.0), parent=root)

    ca.make_colonly("generator", [((2.30, 1.45, 1.30), (0.0, 0.68, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export("generator", root, near_cap=4500, skip_decimate=("flywheel", "rocker"), lod2_min_diag=0.25)


if __name__ == "__main__":
    build()
