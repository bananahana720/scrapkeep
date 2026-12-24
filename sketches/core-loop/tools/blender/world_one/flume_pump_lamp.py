"""Flume Warden Pump — Piece 3b: flume_pump_lamp.glb.

Exact measurements (Godot Y-up, back-centre pivot at (0, 0, 0), face +Z):
  - Reusable 1.35 x 0.72 x 0.32 caged W1 bulkhead lamp.
  - Hood (opaque iron hood & 3 cage bars, `hot_steel`) and Lens (unbaked emissive `lamp`)
    are separate nodes so the fight lights/climbs them from bottom to top.
  - Placed by fight builder at radius 1.25 on 4 faces (heights 6.8..18.95, or telescoped 15.95..19.46).

Two draw calls: Hood (`hot_steel`), Lens (`lamp`, unbaked).
Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_pump_lamp.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_pump_common as pc  # noqa: E402
from _flume_pump_common import Part, gbox_rot, hex_bolt, mix3  # noqa: E402
import common  # noqa: E402


def _add_hood(root):
    # Exact 1.35 (W) x 0.72 (H) x 0.32 (D along +Z) back-centre pivoted caged iron hood!
    p = Part("Hood")
    # Bolted back mounting flange plate (z = 0.00..0.06)
    back = gbox_rot(p, "hot_steel", (1.35, 0.72, 0.06), (0.0, 0.0, 0.03), (0, 0, 0), pc.C_PUMP_IRON_DK)
    pc.paint_faces(p, back, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f: pc.C_PUMP_IRON_DK)
    # 4 corner mounting bolts
    for sx in (-0.59, 0.59):
        for sy in (-0.28, 0.28):
            hex_bolt(p, "hot_steel", (sx, sy, 0.06), (0, 0, 1), r=0.04, h=0.04, color=pc.C_IRON_WORN)

    # Side walls & bottom lip housing the recessed lens
    for sx in (-0.59, 0.59):
        side = gbox_rot(p, "hot_steel", (0.10, 0.64, 0.24), (sx, -0.02, 0.16), (0, 0, 0), pc.C_PUMP_IRON)
        p.paint(side, "hot_steel", pc.C_PUMP_IRON)
    bot = gbox_rot(p, "hot_steel", (1.26, 0.08, 0.24), (0.0, -0.32, 0.16), (0, 0, 0), pc.C_PUMP_IRON_DK)
    p.paint(bot, "hot_steel", mix3(pc.C_PUMP_IRON_DK, pc.C_RUST, 0.25))

    # Sloped top rain/steam visor brow reaching exact z = +0.32!
    brow = gbox_rot(p, "hot_steel", (1.32, 0.09, 0.28), (0.0, 0.30, 0.18), (0.16, 0, 0), pc.C_PUMP_IRON_LT)
    p.paint(brow, "hot_steel", mix3(pc.C_PUMP_IRON_LT, pc.C_SOOT, 0.28))

    # Three heavy W1 protective iron cage bars across the front of the lens (z = 0.24..0.28)
    for bx in (-0.30, 0.0, 0.30):
        bar = gbox_rot(p, "hot_steel", (0.055, 0.62, 0.055), (bx, -0.01, 0.26), (0, 0, 0), pc.C_PUMP_IRON_DK)
        p.paint(bar, "hot_steel", mix3(pc.C_PUMP_IRON_DK, pc.C_IRON_WORN, 0.25))
    # Horizontal cross strap bar
    hbar = gbox_rot(p, "hot_steel", (1.20, 0.055, 0.055), (0.0, 0.0, 0.27), (0, 0, 0), pc.C_PUMP_IRON_DK)
    p.paint(hbar, "hot_steel", mix3(pc.C_PUMP_IRON_DK, pc.C_IRON_WORN, 0.25))

    return pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)


def _add_lens(root):
    # Separate unbaked emissive lens nestled behind the iron cage bars (1.08 x 0.50 x 0.14)
    p = Part("Lens")
    lens = gbox_rot(p, "lamp", (1.08, 0.50, 0.14), (0.0, -0.01, 0.13), (0, 0, 0), (1.0, 0.38, 0.10))
    p.paint(lens, "lamp", (1.0, 0.38, 0.10))
    return pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)


def build():
    pc.setup_pump_slots()
    root = common.empty("flume_pump_lamp")
    _add_hood(root)
    _add_lens(root)
    pc.export_pump(root, "flume_pump_lamp", max_tris=1200, max_draws=2)


if __name__ == "__main__":
    build()
