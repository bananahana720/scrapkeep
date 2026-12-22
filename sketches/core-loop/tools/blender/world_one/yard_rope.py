"""World 1 Flume barge yard rope pieces:
  - yard_rope.glb      (0.55 thick x 4.0 long, <= 200 T, 1 D): straight tight rope running -Z from origin.
  - yard_rope_end.glb  (0.55 thick x 2.0 long, <= 300 T, 1 D): intact start at origin, strands sprung open like a brush.
  - yard_rope_heap.glb (5.0 x 0.9 x 4.0 m,     <= 700 T, 1 D): loose flat coiled loops a ball rolls over.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/yard_rope.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _yard_common as yc  # noqa: E402
from _yard_common import Part  # noqa: E402
import common  # noqa: E402


def build_straight():
    yc.setup_yard_slots()
    root = common.empty("yard_rope")
    p = Part("Rope")
    # Exact 0.55 m diameter (r = 0.275), 4.0 m long along -Z from z=0 to z=-4.0
    # v_tile_m = 2.0 -> exactly 2 full 3-strand tile repeats so ends meet identically even under 10% stretch!
    yc.rope_tube_uv(
        p, "mooring_rope",
        [(0.0, 0.0, 0.0), (0.0, 0.0, -4.0)],
        [0.275, 0.275],
        segs=12,
        color=yc.C_ROPE,
        v_tile_m=2.0,
        cap_ends=True,
    )
    yc.finish_yard(p, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)
    yc.export_yard(root, "yard_rope", max_tris=200, max_draws=1)


def build_end():
    yc.setup_yard_slots()
    root = common.empty("yard_rope_end")
    p = Part("RopeEnd")
    # Whole section from origin z=0 to z=-0.62
    yc.rope_tube_uv(
        p, "mooring_rope",
        [(0.0, 0.0, 0.0), (0.0, 0.0, -0.62)],
        [0.275, 0.265],
        segs=8,
        color=yc.C_ROPE,
        v_tile_m=2.0,
        cap_ends=True,
    )
    # 7 sprung-open brush strands fanning outward from the snap point to z=-2.0
    strands = [
        (0.0, 0.14, 0.55, 0.08),
        (0.95, 0.16, 0.44, 0.20),
        (1.85, 0.18, 0.52, -0.05),
        (2.85, 0.15, 0.38, -0.22),
        (3.85, 0.17, 0.50, -0.14),
        (4.75, 0.16, 0.46, 0.02),
        (5.55, 0.15, 0.35, 0.16),
    ]
    for idx, (ang, r0, spread, drop) in enumerate(strands):
        ca, sa = math.cos(ang), math.sin(ang)
        pts = [
            (ca * r0, sa * r0, -0.50),
            (ca * (r0 + spread * 0.42), sa * (r0 + spread * 0.42) + drop * 0.35, -1.18),
            (ca * (r0 + spread * 0.92), sa * (r0 + spread * 0.92) + drop * 0.85, -1.78 - (idx % 3) * 0.09),
        ]
        # Fade slightly paler/dustier at frayed tips
        col = yc.C_ROPE_LT if idx % 2 == 0 else yc.C_ROPE
        yc.rope_tube_uv(p, "mooring_rope", pts, [0.095, 0.068, 0.032], segs=5, color=col, v_tile_m=1.2, cap_ends=True)

    yc.finish_yard(p, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)
    yc.export_yard(root, "yard_rope_end", max_tris=300, max_draws=1)


def build_heap():
    yc.setup_yard_slots()
    root = common.empty("yard_rope_heap")
    p = Part("RopeHeap")
    # Flat overlapping loose figure-8 / coil resting on ground (r=0.23 -> height <= 0.88 m so ball rolls smoothly over!)
    # Single continuous flowing curve kept strictly <= 0.86 m tall and inside 5.0 x 4.0 m footprint.
    steps = 44
    pts = []
    for i in range(steps + 1):
        t = i / float(steps)
        # 2.35 loose elliptical figure-spiral turns expanding softly
        ang = t * math.tau * 2.35
        rx = 0.82 + 1.38 * t
        rz = 0.58 + 1.05 * t
        px = math.cos(ang) * rx + 0.14 * math.sin(t * math.tau * 3.0)
        pz = math.sin(ang) * rz + 0.10 * math.cos(t * math.tau * 2.0)
        # Gentle cross-over lift where the upper coil crosses the lower one (stays well under 0.9 m)
        py = 0.24 + 0.34 * max(0.0, math.sin(ang * 1.15 - 0.5)) * (1.0 - t * 0.55)
        if t < 0.08:
            py = 0.24
        if t > 0.88:
            py = max(0.24, py * (1.0 - (t - 0.88) / 0.12))
        pts.append((px, py, pz))
    yc.rope_tube_uv(p, "mooring_rope", pts, 0.23, segs=6, color=yc.C_ROPE, v_tile_m=1.6, cap_ends=True)
    yc.seat_on_ground(p, 0.0)
    yc.finish_yard(p, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)
    yc.export_yard(root, "yard_rope_heap", max_tris=700, max_draws=1)


if __name__ == "__main__":
    build_straight()
    build_end()
    build_heap()
