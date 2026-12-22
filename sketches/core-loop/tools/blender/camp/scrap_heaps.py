"""Camp Part A #26: scrap_heap_a.glb, scrap_heap_b.glb, scrap_heap_c.glb (+ _lod1, _lod2)

Unsorted salvage piles that rolled down the canyon (<= 7,000 tris each):
  - `scrap_heap_a` (6 x 2.2 x 4 m)
  - `scrap_heap_b` (4 x 1.4 x 3 m)
  - `scrap_heap_c` (9 x 3.2 x 5 m)
Each pile has three unmistakable big shapes (big flanged pipe, bent steel plate, spoked
wheel / turbine blade / coil spring), smaller bits tucked between, and LOW climbable
edges so the 2.1 m ball can roll right onto it!

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/scrap_heaps.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _camp_parts_a as ca  # noqa: E402


def _add_wheel(b, cx, cy, cz, r, rot_g):
    segs = 14
    for k in range(segs):
        a0 = k * math.tau / segs
        a1 = (k + 1) * math.tau / segs
        # Build flat wheel ring in XZ tilted slightly by rot_g[0]
        p0 = (cx + math.cos(a0) * r, cy + math.sin(a0) * r * math.sin(rot_g[0]), cz + math.sin(a0) * r * math.cos(rot_g[0]))
        p1 = (cx + math.cos(a1) * r, cy + math.sin(a1) * r * math.sin(rot_g[0]), cz + math.sin(a1) * r * math.cos(rot_g[0]))
        b.cyl("camp_iron", p0, p1, 0.08, 0.08, segs=6, smooth=True)
    for k in range(6):
        ang = k * math.tau / 6.0
        b.cyl("camp_plate", (cx, cy, cz),
              (cx + math.cos(ang) * r, cy + math.sin(ang) * r * math.sin(rot_g[0]), cz + math.sin(ang) * r * math.cos(rot_g[0])),
              0.042, 0.036, segs=5)
    b.cyl("camp_worn", (cx, cy - 0.10, cz), (cx, cy + 0.10, cz), 0.22, 0.22, segs=12, smooth=True)


def _add_flanged_pipe(b, a, c, r):
    b.cyl("camp_plate", a, c, r, r, segs=12, smooth=True)
    b.cyl("camp_iron", a, (a[0] * 0.92 + c[0] * 0.08, a[1] * 0.92 + c[1] * 0.08, a[2] * 0.92 + c[2] * 0.08), r * 1.38, r * 1.38, segs=12, smooth=True)
    b.cyl("camp_iron", c, (c[0] * 0.92 + a[0] * 0.08, c[1] * 0.92 + a[1] * 0.08, c[2] * 0.92 + a[2] * 0.08), r * 1.38, r * 1.38, segs=12, smooth=True)


def _add_mound_base(b, rx, h, rz, seed):
    # Low beveled polygonal skirt base reaching -0.25 m so ZERO gaps and smooth climbable edges!
    pts = []
    n = 12
    for k in range(n):
        ang = k * math.tau / n
        jr = 0.85 + 0.22 * ca.hn(seed, k)
        pts.append((math.cos(ang) * rx * jr, -0.15, math.sin(ang) * rz * jr))
    b.plate_poly("camp_plate", pts, thick=0.35, normal_g=(0, 1, 0))
    # Stepped low central humps
    b.cyl("camp_iron", (0.0, -0.15, 0.0), (0.0, h * 0.45, 0.0), min(rx, rz) * 0.72, min(rx, rz) * 0.42, segs=10)


def _build_heap(name, w, h, d, seed, kind):
    ca.reset()
    root = ca.make_root(name)
    b = ca.Builder(f"{name}_body", (0.0, 0.0, 0.0))
    rx, rz = w * 0.5, d * 0.5
    _add_mound_base(b, rx * 0.92, h, rz * 0.92, seed)

    if kind == "a":
        # 3 BIG shapes: flanged culvert pipe, propped bent steel plate, spoked mine wheel!
        _add_flanged_pipe(b, (-1.9, 0.42, -0.4), (1.3, 0.95, 0.7), 0.42)
        b.box("camp_plate", (2.8, 0.14, 1.9), (0.85, 0.82, -0.55), rot_g=(0.38, 0.25, -0.32), ch=0.02)
        _add_wheel(b, -0.85, 1.05, 0.65, 0.88, (0.58, 0.0, 0.0))
        # Curved leaf spring stack & small scraps tucked around (touching solidly!)
        for i in range(4):
            b.box("camp_worn", (1.4 - i * 0.18, 0.075, 0.18), (0.4, 0.24 + i * 0.055, 1.25), rot_g=(0.06, 0.45, 0.05), ch=0.008)
    elif kind == "b":
        # Smaller heap: half flange ring, coiled spring drum, bent plate!
        _add_flanged_pipe(b, (-1.35, 0.34, 0.25), (0.95, 0.62, -0.35), 0.32)
        b.box("camp_worn", (1.85, 0.10, 1.35), (0.45, 0.52, 0.45), rot_g=(-0.34, -0.22, 0.24), ch=0.015)
        b.cyl("camp_iron", (-0.55, 0.22, -0.65), (-0.15, 0.95, -0.45), 0.36, 0.36, segs=12, smooth=True)
        b.box("camp_iron", (1.4, 0.16, 0.22), (-0.85, 0.36, 0.85), rot_g=(0.2, 0.6, 0.18), ch=0.01)
    else:
        # Huge heap C (9 x 3.2 x 5 m): giant turbine blade, massive penstock pipe, big wheel + beams!
        _add_flanged_pipe(b, (-3.4, 0.62, -0.5), (1.8, 1.45, 0.9), 0.62)
        b.box("camp_worn", (4.2, 0.18, 1.15), (1.15, 1.85, -0.65), rot_g=(0.62, -0.35, 0.44), ch=0.03)  # turbine blade!
        _add_wheel(b, -1.65, 1.42, 0.92, 1.22, (0.45, 0.0, 0.0))
        b.i_beam("camp_iron", (-2.8, 0.25, 1.55), (2.4, 1.15, 1.05), h=0.34, w=0.26, web_t=0.04, flange_t=0.036)
        b.box("camp_plate", (3.1, 0.16, 2.2), (2.05, 0.95, 0.45), rot_g=(0.42, 0.35, -0.36), ch=0.02)

    # Small filler plates/beams tucked between the big shapes (always touching mound base!)
    n_bits = 7 if kind != "c" else 11
    for i in range(n_bits):
        ang = i * math.tau / n_bits + ca.hn(seed, i * 3) * 0.4
        rr = 0.35 + 0.42 * ca.hn(seed + 5, i)
        px, pz = math.cos(ang) * rx * rr, math.sin(ang) * rz * rr
        py = 0.18 + ca.hn(seed + 9, i) * h * 0.38
        slot = ("camp_iron", "camp_plate", "camp_worn")[i % 3]
        b.box(slot, (0.65 + ca.hn(seed, i) * 0.7, 0.12 + ca.hn(seed + 2, i) * 0.18, 0.28 + ca.hn(seed + 4, i) * 0.4),
              (px, py, pz), rot_g=(ca.hn(seed + 7, i) * 0.6 - 0.3, ang, ca.hn(seed + 11, i) * 0.6 - 0.3), ch=0.01)

    b.auto_wear(seed=seed)
    b.to_object(parent=root)
    # Climbable low mound proxy!
    ca.make_colonly(name, [((w * 0.85, h * 0.68, d * 0.85), (0.0, h * 0.30, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export(name, root, near_cap=7000, lod2_min_diag=0.35, lod2_ratio=0.30)


if __name__ == "__main__":
    _build_heap("scrap_heap_a", 6.0, 2.2, 4.0, 311, "a")
    _build_heap("scrap_heap_b", 4.0, 1.4, 3.0, 313, "b")
    _build_heap("scrap_heap_c", 9.0, 3.2, 5.0, 317, "c")
