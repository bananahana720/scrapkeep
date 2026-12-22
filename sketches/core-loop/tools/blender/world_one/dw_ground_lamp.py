"""Dam Warden piece #9: dw_ground_lamp.glb (4.8 x 0.12 x 2.4 m).

A directional warning lamp set flush into the yard floor: heavy chamfered cast-iron frame
and a double chevron of thick yellow glass pointing toward +Z. The 2 m ball rolls straight
over it at 40 m/s, so nothing protrudes above y = 0.12 m.

Pivot: bottom centre (0, 0, 0), y in [0.0, 0.12].
Nodes: Frame, Chevron.
Budget: <= 800 tris, <= 2 draws.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dw_ground_lamp.py
"""
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, g, hex_bolt_g  # noqa: E402
import common  # noqa: E402

WIDTH = 4.8
HEIGHT = 0.12
DEPTH = 2.4


def _add_chevron_bar(part, z_tip, half_w=1.82, arm_back=0.88, bar_d=0.46, y_bot=0.04, y_top=0.118):
    """Closed manifold thick V chevron pointing toward +Z, lying flush between y_bot and y_top."""
    # Outline in Godot (x, z) coordinates: 6-vertex bold directional arrow pointing +Z
    pts_xz = [
        (0.0, z_tip),                          # outer nose (+Z)
        (half_w, z_tip - arm_back),            # right outer wing
        (half_w, z_tip - arm_back - bar_d),    # right back corner
        (0.0, z_tip - bar_d),                  # inner notch (+Z)
        (-half_w, z_tip - arm_back - bar_d),   # left back corner
        (-half_w, z_tip - arm_back),           # left outer wing
    ]
    lo = [part.bm.verts.new(Vector(g(x, y_bot, z))) for x, z in pts_xz]
    hi = [part.bm.verts.new(Vector(g(x, y_top, z))) for x, z in pts_xz]
    # Note: top face normal must point +Y (Blender +Z). Check orientation of pts_xz in XY:
    faces = [
        part.bm.faces.new(hi),
        part.bm.faces.new(list(reversed(lo))),
    ]
    n = len(pts_xz)
    for i in range(n):
        j = (i + 1) % n
        faces.append(part.bm.faces.new((lo[i], lo[j], hi[j], hi[i])))
    part.paint(faces, "dw_lamp_glass", dw.C_YELLOW_LT)


def build():
    dw.setup_dw_slots()
    root = common.empty("dw_ground_lamp")
    frame = Part("Frame")
    chevron = Part("Chevron")

    # Flush cast-iron base tray (exact 4.8 x 2.4 m footprint, y in [0.0, 0.085])
    cbox(frame, "sluice_iron", (WIDTH, 0.085, DEPTH), (0.0, 0.0425, 0.0), dw.C_IRON_DK, ch=0.025)
    # Beveled top frame rails forming recessed iron pocket for the double glass chevron (max y = 0.12 m exact!)
    cbox(frame, "sluice_iron", (WIDTH, 0.045, 0.24), (0.0, 0.0975, DEPTH * 0.5 - 0.12), dw.C_IRON_BRIGHT, ch=0.015)
    cbox(frame, "sluice_iron", (WIDTH, 0.045, 0.24), (0.0, 0.0975, -DEPTH * 0.5 + 0.12), dw.C_IRON_BRIGHT, ch=0.015)
    for sx in (-1.0, 1.0):
        cbox(frame, "sluice_iron", (0.28, 0.045, DEPTH - 0.16), (sx * (WIDTH * 0.5 - 0.14), 0.0975, 0.0), dw.C_IRON_BRIGHT, ch=0.015)
    # Flush corner anchor studs (top y <= 0.118 so ball never catches!)
    for sx in (-2.16, 0.0, 2.16):
        for sz in (-1.04, 1.04):
            hex_bolt_g(frame, "sluice_iron", (sx, 0.102, sz), (0.0, 1.0, 0.0), r=0.06, h=0.03, color=dw.C_IRON_DK)

    # Double nested yellow glass chevrons pointing toward +Z (embedded solidly in tray y=[0.04, 0.118])
    _add_chevron_bar(chevron, z_tip=0.92, half_w=1.84, arm_back=0.80, bar_d=0.40, y_bot=0.04, y_top=0.118)
    _add_chevron_bar(chevron, z_tip=0.22, half_w=1.84, arm_back=0.80, bar_d=0.40, y_bot=0.04, y_top=0.118)

    dw.finish_dw(frame, (0.0, 0.0, 0.0), parent=root, rust_strength=0.22)
    dw.finish_dw(chevron, (0.0, 0.0, 0.0), parent=root, weather=False)

    dw.export_dw(root, "dw_ground_lamp", max_tris=800, max_draws=2)


if __name__ == "__main__":
    build()
