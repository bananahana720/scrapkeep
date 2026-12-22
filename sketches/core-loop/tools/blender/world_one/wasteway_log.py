"""World 1 Flume barge yard: wasteway_log.glb (11.0 x 1.2 x 1.2 m, <= 500 T, 2 D).

One massive squared stop-log that dams a side channel:
  - Black and wet below, bleached silver-grey dry timber on top.
  - Forged iron lifting eye at each end.
  - Clumps of dark green river weed hanging from the damp lower flank.
  - Two separate nodes `Half_L` (x <= 0) and `Half_R` (x >= 0) meeting along a jagged
    splintered fracture seam at x = 0 so one impact splits it dramatically in two.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/wasteway_log.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
import _yard_common as yc  # noqa: E402
from _yard_common import Part, cbox, gcyl  # noqa: E402
import common  # noqa: E402


def _build_half(name, sign):
    p = Part(name)
    # Main squared timber body 5.20 m long per half (1.10 x 1.10 section, seated at y=0.0..1.10)
    cx = sign * 2.86
    cbox(p, "timber_beam", (5.20, 1.06, 1.06), (cx, 0.56, 0.0), fl.C_TIMBER_MID, ch=0.0)
    # Darker wet lower skirt band (black/wet bottom contrast!)
    cbox(p, "timber_beam", (5.16, 0.36, 1.10), (cx, 0.21, 0.0), (0.14, 0.13, 0.12), ch=0.0)

    # Interlocking jagged long timber splinters protruding across x=0 seam!
    splinters = [
        (0.28, 0.86, 0.24, 0.72, 0.24, 0.22),
        (0.36, 0.52, -0.26, 0.92, 0.26, 0.24),
        (0.24, 0.26, 0.22, 0.64, 0.22, 0.20),
        (0.42, 0.78, -0.32, 0.84, 0.20, 0.18),
        (0.20, 0.58, 0.38, 0.58, 0.22, 0.18),
    ]
    for idx, (ox, sy, sz, lx, hy, wz) in enumerate(splinters):
        px = sign * (0.28 - ox * 0.5 + (0.04 if idx % 2 else -0.04))
        cbox(p, "timber_beam", (lx, hy, wz), (px, sy, sz), fl.C_TIMBER_DRY if idx % 2 else fl.C_TIMBER_MID, ch=0.0)

    # Heavy forged iron end collar + upright lifting eye at outer end (x = +-5.30 m)
    ex = sign * 5.26
    cbox(p, "sluice_iron", (0.34, 1.14, 1.16), (ex, 0.57, 0.0), fl.C_IRON_DK, ch=0.0)
    # Lifting eye post & thick ring cap (y up to 1.20 exact!)
    cbox(p, "sluice_iron", (0.28, 0.26, 0.34), (ex - sign * 0.08, 1.08, 0.0), fl.C_IRON_BRIGHT, ch=0.0)
    gcyl(p, "sluice_iron", 0.18, 0.18, 0.16, (ex - sign * 0.08, 1.06, 0.0), fl.C_IRON_BRIGHT, segs=8, rot=(0, 0, math.pi * 0.5))

    # Hanging clumps of olive river weed bright enough to read against dark wet wood
    weed_xs = [sign * x for x in (1.25, 2.75, 4.10)]
    for wi, wx in enumerate(weed_xs):
        wz_side = 0.58 if (wi % 2 == 0) else -0.58
        cbox(p, "timber_beam", (0.58, 0.42, 0.10), (wx, 0.26, wz_side), (0.36, 0.54, 0.24), ch=0.0)
        cbox(p, "timber_beam", (0.34, 0.28, 0.12), (wx + sign * 0.18, 0.16, wz_side * 0.94), (0.28, 0.44, 0.18), ch=0.0)

    yc.seat_on_ground(p, 0.0)
    return p


def build():
    yc.setup_yard_slots()
    root = common.empty("wasteway_log")
    hl = _build_half("Half_L", -1.0)
    hr = _build_half("Half_R", 1.0)
    yc.finish_yard(hl, (0.0, 0.0, 0.0), parent=root, wet_y=0.45, crust=0.14, route_grain=False)
    yc.finish_yard(hr, (0.0, 0.0, 0.0), parent=root, wet_y=0.45, crust=0.14, route_grain=False)
    yc.export_yard(root, "wasteway_log", max_tris=500, max_draws=2)


if __name__ == "__main__":
    build()
