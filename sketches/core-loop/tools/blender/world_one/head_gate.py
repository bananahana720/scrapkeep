"""World 1 Flume head gate frame & breakable stop-log board.

Pieces:
  - head_gate_frame.glb : 20 x 9 x 3 m heavy timber & iron sluice gate frame spanning the trough mouth,
                          with twin overhead hoists, threaded gate stems, and a bold iron hand wheel.
                          Origin on trough floor line (0, 0, 0). Budget: <= 4,000 tris, 2 draws.
  - head_gate_board.glb : 3 x 5 x 0.3 m timber stop-log board with iron end bindings.
                          Origin at center (0, 0, 0). Contains two separate child mesh nodes
                          `Half_L` and `Half_R` so one hit splits it cleanly in two halves!
                          Budget: <= 300 tris, 2 draws.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/head_gate.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
from _flume_common import Part, cbox, gcyl, gbeam  # noqa: E402
import common  # noqa: E402


def build_frame():
    fl.setup_flume_slots()
    root = common.empty("HeadGateFrame")
    timber = Part("GateTimber")
    iron = Part("GateIron")

    # Heavy sill beam spanning across the trough floor line (y=-0.35 -> seated cleanly!)
    cbox(timber, "timber", (20.2, 0.92, 2.40), (0.0, -0.25, 0.0), fl.C_TIMBER_WET, ch=0.04)
    # Twin massive outer frame piers rising to y=8.9 m (wide 20 m opening framing the trough mouth)
    for sx in (-1.0, 1.0):
        cbox(timber, "timber", (1.65, 9.25, 2.55), (sx * 9.15, 4.35, 0.0), fl.C_TIMBER_MID, ch=0.05)
        # Angled rear buttress struts bracing outer piers down to sill extensions
        gbeam(timber, "timber", (sx * 8.45, 5.85, -0.35), (sx * 7.20, 0.15, -1.25), 0.56, fl.C_TIMBER_WET)
        # Vertical iron channel guides inside piers for stop-log boards
        cbox(iron, "sluice_iron", (0.48, 8.20, 0.85), (sx * 8.22, 4.10, 0.0), fl.C_IRON_DK, ch=0.025)
        # Iron base anchor shoes & upper cap collar plates
        cbox(iron, "sluice_iron", (1.92, 0.72, 2.82), (sx * 9.15, 0.15, 0.0), fl.C_IRON_DK, ch=0.03)
        cbox(iron, "sluice_iron", (1.92, 0.65, 2.82), (sx * 9.15, 8.45, 0.0), fl.C_RUST, ch=0.03)

    # Massive double overhead crosshead beam at y=8.35 m spanning full 20 m
    cbox(timber, "timber", (20.4, 1.12, 2.38), (0.0, 8.35, 0.0), fl.C_TIMBER_DRY, ch=0.05)
    # Intermediate vertical mullion dividers guiding 6 stop-log boards (at x = -6, -3, 0, +3, +6)
    for mx in (-6.0, -3.0, 0.0, 3.0, 6.0):
        cbox(timber, "timber", (0.36, 8.10, 0.58), (mx, 4.15, 0.0), fl.C_TIMBER_MID, ch=0.02)
        cbox(iron, "sluice_iron", (0.46, 0.44, 0.78), (mx, 8.35, 0.0), fl.C_IRON_DK, ch=0.02)

    # Twin hoist gearboxes + vertical threaded gate screw stems + overhead bridge rail
    for sx in (-1.0, 1.0):
        cbox(iron, "sluice_iron", (1.35, 1.05, 1.42), (sx * 4.5, 9.35, 0.0), fl.C_IRON_DK, ch=0.03)
        gcyl(iron, "sluice_iron", 0.14, 0.14, 5.20, (sx * 4.5, 8.85, 0.0), fl.C_IRON_BRIGHT, segs=8)
    # Central iron hand-wheel hoist stand on top beam (taller so horizontal wheel axle emerges straight out of gearbox!)
    cbox(iron, "sluice_iron", (1.15, 1.92, 1.15), (0.0, 9.65, 0.0), fl.C_IRON_DK, ch=0.03)
    gcyl(iron, "sluice_iron", 0.14, 0.14, 1.90, (0.0, 10.25, 0.80), fl.C_IRON_BRIGHT, segs=8, rot=(math.pi * 0.5, 0.0, 0.0))
    # Big spoked hand wheel facing +Z at (0, 10.25, 1.55) — closed manifold octagonal-cross-section torus!
    wheel_r = 1.36
    tube_r = 0.135
    segs = 16
    tube_segs = 6
    rings = []
    for i in range(segs):
        a = 2.0 * math.pi * i / segs
        ca, sa = math.cos(a), math.sin(a)
        ring = []
        for j in range(tube_segs):
            b = 2.0 * math.pi * j / tube_segs
            cb, sb = math.cos(b), math.sin(b)
            rr = wheel_r + tube_r * cb
            wx = ca * rr
            wy = 10.25 + sa * rr
            wz = 1.55 + tube_r * sb
            ring.append(iron.bm.verts.new(fl.Vector(fl.g(wx, wy, wz))))
        rings.append(ring)
    wfaces = []
    for i in range(segs):
        r0 = rings[i]
        r1 = rings[(i + 1) % segs]
        for j in range(tube_segs):
            jn = (j + 1) % tube_segs
            wfaces.append(iron.bm.faces.new((r0[j], r1[j], r1[jn], r0[jn])))
    iron.paint(wfaces, "sluice_iron", fl.C_IRON_BRIGHT)
    for k in range(3):
        ak = math.pi * k / 3.0
        span = wheel_r - 0.04
        gbeam(iron, "sluice_iron",
              (-math.cos(ak) * span, 10.25 - math.sin(ak) * span, 1.55),
              (math.cos(ak) * span, 10.25 + math.sin(ak) * span, 1.55),
              0.10, fl.C_IRON_DK)
    # Hub cylinder anchoring wheel cleanly to axle
    gcyl(iron, "sluice_iron", 0.28, 0.28, 0.42, (0.0, 10.25, 1.55), fl.C_IRON_DK, segs=10, rot=(math.pi * 0.5, 0.0, 0.0))

    # Diagonal corner braces tying top beam into outer piers
    for sx in (-1.0, 1.0):
        gbeam(timber, "timber", (sx * 8.65, 5.95, 0.0), (sx * 6.55, 8.20, 0.0), 0.48, fl.C_TIMBER_MID)

    fl.finish_flume(timber, (0.0, 0.0, 0.0), parent=root, wet_y=3.2, crust=0.22)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=2.4, crust=0.05)
    fl.export_flume(root, "head_gate_frame", max_tris=4000, max_draws=2)


def _build_board_half(name, sign):
    p = Part(name)
    # Half width 1.48 m (small 0.04 m center crack seam hinting it breaks cleanly in two!)
    cx = sign * 0.75
    cbox(p, "trough_staves", (1.48, 4.96, 0.28), (cx, 0.0, 0.0), fl.C_TIMBER_WET if sign < 0 else fl.C_TIMBER_MID, ch=0.0)
    # Subtle raised outer cleat strap rails across top, middle, and bottom (unbeveled to stay well under 300 T)
    for sy in (-1.95, 0.0, 1.95):
        cbox(p, "trough_staves", (1.46, 0.28, 0.34), (cx, sy, 0.0), fl.C_TIMBER_DRY, ch=0.0)
    return p


def build_board():
    fl.setup_flume_slots()
    root = common.empty("HeadGateBoard")
    # Two distinct child mesh nodes: Half_L (x < 0) and Half_R (x > 0), 1 draw each (`trough_staves`) -> 2 draws total!
    half_l = _build_board_half("Half_L", -1.0)
    half_r = _build_board_half("Half_R", 1.0)
    fl.finish_flume(half_l, (0.0, 0.0, 0.0), parent=root, wet_y=0.5, crust=0.22)
    fl.finish_flume(half_r, (0.0, 0.0, 0.0), parent=root, wet_y=0.5, crust=0.22)
    fl.export_flume(root, "head_gate_board", max_tris=300, max_draws=2)


if __name__ == "__main__":
    build_frame()
    build_board()
