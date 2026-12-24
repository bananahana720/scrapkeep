"""Flume Warden Pump — Piece 3a: flume_pump_whistle.glb.

Exact measurements (Godot Y-up, base pivot at (0, 0, 0) -> placed at (0, 20, 0) in world):
  - Whistle: Ø2.2 x 2.0 m high, flared mouth faces UP (+Y). Belongs to the same foundry as the bell.
  - Four visible open see-through steam notches around its neck (built as 4 solid curved pillars
    bridging the lower manifold ring to the flared upper bell mouth).
  - WhistleCap: separate top cap node, centre pivot at (0, 1.85, 0), lifts 0.4 m on the vent.

Two draw calls sharing one material (`hot_steel`).
Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_pump_whistle.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_pump_common as pc  # noqa: E402
from _flume_pump_common import (  # noqa: E402
    Part, g, gpipe_shell, gbox_rot, gcyl_rot, hex_bolt, mix3, smoothstep,
)
import common  # noqa: E402


def _add_whistle_body(root):
    p = Part("Whistle")

    # Lower bolted steam manifold flange seating onto the column's Ø2.4 top flange (R=1.34)
    base = gpipe_shell(p, "hot_steel", [
        (0.58, 0.00),
        (1.10, 0.00),   # exact Ø2.2 outer diameter!
        (1.10, 0.24),
        (0.96, 0.34),
        (0.96, 0.48),
        (0.62, 0.48),
        (0.58, 0.34),
    ], segs=32, color=pc.C_PUMP_IRON_DK)
    pc.paint_verts(p, base, "hot_steel", lambda gx, gy, gz, nx, ny, nz: (
        mix3(pc.C_PUMP_IRON_DK, pc.C_SOOT, 0.35 if gy > 0.34 else 0.15)
    ), smooth=True)
    for k in range(8):
        if k == 3:
            continue
        a = math.tau * k / 8.0
        hex_bolt(p, "hot_steel", (math.cos(a) * 1.00, 0.24, math.sin(a) * 1.00), (0, 1, 0),
                 r=0.06, h=0.07, color=pc.C_IRON_WORN if k % 2 else pc.C_RUST)

    # Four solid curved neck piers framing FOUR REAL OPEN STEAM NOTCHES at cardinal angles (0, 90, 180, 270)!
    for k in range(4):
        deg_c = k * 90.0 + 45.0  # piers on diagonals, notches wide open on cardinals!
        d0, d1 = deg_c - 22.0, deg_c + 22.0
        pier = gpipe_shell(p, "hot_steel", [
            (0.62, 0.44),
            (0.92, 0.44),
            (0.92, 1.02),
            (0.62, 1.02),
        ], segs=6, a0=math.radians(d0), a1=math.radians(d1), color=pc.C_PUMP_IRON)
        pc.paint_verts(p, pier, "hot_steel", lambda gx, gy, gz, nx, ny, nz: (
            mix3(pc.C_PUMP_IRON, pc.C_SOOT, 0.45 * smoothstep(0.55, 1.00, gy))
        ), smooth=False)

    # Flared bell-mouth upper chamber (exact Ø2.2 rim at Y=1.80, matches bell foundry rings!)
    mouth = gpipe_shell(p, "hot_steel", [
        (0.62, 0.98),
        (0.96, 0.98),
        (0.96, 1.12),   # neck cast ring
        (0.88, 1.24),
        (0.98, 1.48),
        (1.08, 1.66),
        (1.10, 1.82),   # exact Ø2.2 flared lip
        (1.02, 1.88),
        (0.90, 1.86),
        (0.84, 1.72),
        (0.72, 1.44),
        (0.62, 1.18),
    ], segs=32, color=pc.C_PUMP_IRON)
    pc.paint_verts(p, mouth, "hot_steel", lambda gx, gy, gz, nx, ny, nz: (
        mix3(pc.C_SOOT, pc.C_IRON_WORN, 0.25) if math.hypot(gx, gz) < 0.86 and gy > 1.35
        else (mix3(pc.C_PUMP_IRON_LT, pc.C_BRASS_DK, 0.22) if gy > 1.76
              else mix3(pc.C_PUMP_IRON, pc.C_SOOT, 0.32 * smoothstep(1.0, 1.7, gy)))
    ), smooth=True)

    # Internal dark bronze whistle divider plug (seated solid from y=0.0 into base manifold!)
    core_plug = gcyl_rot(p, "hot_steel", 0.34, 0.34, 1.28, (0.0, 0.64, 0.0), (0, 0, 0), pc.C_BRASS_DK, segs=12)
    p.paint(core_plug, "hot_steel", mix3(pc.C_BRASS_DK, pc.C_SOOT, 0.45))

    # 4 vertical cast stiffening ribs framing the flared mouth
    for k in range(4):
        a = math.radians(k * 90.0 + 45.0)
        ca, sa = math.cos(a), math.sin(a)
        rib = gbox_rot(p, "hot_steel", (0.14, 0.72, 0.16), (ca * 0.98, 1.40, sa * 0.98),
                       (0.0, -a, -0.18), pc.C_PUMP_IRON_LT)
        p.paint(rib, "hot_steel", mix3(pc.C_PUMP_IRON_LT, pc.C_SOOT, 0.25))

    return pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)


def _add_whistle_cap(root):
    # Separate domed pressure top cap, centre pivot at (0, 1.85, 0), lifts 0.4 m on the vent!
    p = Part("WhistleCap")
    cap = gpipe_shell(p, "hot_steel", [
        (0.06, 1.72),   # guide spindle bottom
        (0.24, 1.72),
        (0.24, 1.80),
        (0.92, 1.80),   # seating lip
        (1.06, 1.84),   # outer rim
        (1.04, 1.92),
        (0.76, 1.98),
        (0.42, 2.00),   # exact 2.0 m total whistle height!
        (0.06, 2.00),
    ], segs=28, color=pc.C_PUMP_IRON_DK)
    pc.paint_verts(p, cap, "hot_steel", lambda gx, gy, gz, nx, ny, nz: (
        pc.C_SOOT if ny < -0.25 else mix3(pc.C_PUMP_IRON_LT, pc.C_SOOT, 0.35)
    ), smooth=True)
    # 6 perimeter rivets on top lip
    for k in range(6):
        a = math.tau * k / 6.0
        hex_bolt(p, "hot_steel", (math.cos(a) * 0.84, 1.94, math.sin(a) * 0.84), (0, 1, 0),
                 r=0.055, h=0.05, color=pc.C_IRON_WORN)
    # Central bronze lift boss nut (no hooks!)
    boss = gcyl_rot(p, "hot_steel", 0.16, 0.14, 0.14, (0.0, 2.00, 0.0), (0, 0, 0), pc.C_BRASS_DK, segs=6)
    p.paint(boss, "hot_steel", pc.C_BRASS_DK)

    return pc.finish_pump(p, (0.0, 1.85, 0.0), parent=root)


def build():
    pc.setup_pump_slots()
    root = common.empty("flume_pump_whistle")
    _add_whistle_body(root)
    _add_whistle_cap(root)
    pc.export_pump(root, "flume_pump_whistle", max_tris=6000, max_draws=2)


if __name__ == "__main__":
    build()
