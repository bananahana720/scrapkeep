"""Brindle's foundry: fd_rail_bay.glb (8.0 x 1.2 x 1.6 m, bent to R=60 m).

One curved segment of the circular overhead rail on the Slag Bowl rim.
48 bays form the R=60 m ring (arc ~7.85 m, built to 8.00 m for crisp overlapping fishplates).
Pivot at the middle of its arc, ON TOP of the rail (x=0, y=0, z=0).
Curve center lies at (0, 0, -60) in Godot space; +Z faces radially outward toward the wall.

Budget: <= 900 tris, <= 2 draws (sluice_iron + penstock_iron).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/fd_rail_bay.py
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _foundry_common as fc  # noqa: E402
from _foundry_common import Part, cbox, gbox_rot, gbeam, g  # noqa: E402
import common  # noqa: E402

RAIL_R = 60.0
ARC_LEN = 8.00
HALF_ANG = (ARC_LEN * 0.5) / RAIL_R


def _sweep_curved_profile(p, slot, profile_rz_y, segs=6, color=fc.C_IRON):
    """Sweep closed 2D cross-section [(dr_from_60, y), ...] along R=60 m arc centered at (0, 0, -60)."""
    rings = []
    for i in range(segs + 1):
        a = -HALF_ANG + (2.0 * HALF_ANG) * (i / segs)
        sa, ca = math.sin(a), math.cos(a)
        ring = []
        for dr, y in profile_rz_y:
            rr = RAIL_R + dr
            gx = rr * sa
            gz = rr * ca - RAIL_R
            ring.append(p.bm.verts.new(Vector(g(gx, y, gz))))
        rings.append(ring)
    n_p = len(profile_rz_y)
    faces = []
    for i in range(segs):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(n_p):
            j2 = (j + 1) % n_p
            faces.append(p.bm.faces.new((r0[j], r1[j], r1[j2], r0[j2])))
    # Cap both arc ends cleanly
    faces.append(p.bm.faces.new(list(reversed(rings[0]))))
    faces.append(p.bm.faces.new(list(rings[-1])))
    return p.paint(faces, slot, color)


def build():
    fc.setup_foundry_slots()
    root = common.empty("fd_rail_bay")
    p = Part("RailBay")

    # Curved steel I-beam crane rail head (top right at y=0.0, wide base flange resting at y=-0.62)
    _sweep_curved_profile(p, "sluice_iron", [
        (-0.34, 0.00), (0.34, 0.00), (0.34, -0.14),
        (0.14, -0.20), (0.14, -0.46), (0.48, -0.50),
        (0.48, -0.62), (-0.48, -0.62), (-0.48, -0.50),
        (-0.14, -0.46), (-0.14, -0.20), (-0.34, -0.14),
    ], segs=6, color=fc.C_IRON_BRIGHT)

    # Heavy curved continuous outer box girder ledge beneath the rail (y=-0.62..-0.92)
    _sweep_curved_profile(p, "penstock_iron", [
        (-0.56, -0.62), (0.76, -0.62), (0.76, -0.92), (-0.56, -0.92),
    ], segs=6, color=fc.C_IRON_DK)

    # 3 heavy forged corbel wall brackets reaching down to y=-1.20 and out to z=+0.80
    for frac in (-0.82, 0.0, 0.82):
        a = frac * HALF_ANG
        sa, ca = math.sin(a), math.cos(a)
        bx = RAIL_R * sa
        bz = RAIL_R * ca - RAIL_R
        # Vertical saddle bracket gusset
        gbox_rot(p, "sluice_iron", (0.36, 0.62, 1.38), (bx + sa * 0.12, -0.89, bz + ca * 0.12), (0.0, a, 0.0), fc.C_IRON)
        # Angled knee brace underneath rail foot
        p.beam("penstock_iron",
               g(bx - sa * 0.42, -0.68, bz - ca * 0.42),
               g(bx + sa * 0.66, -1.16, bz + ca * 0.66),
               0.24, 0.20, color=fc.C_RUST if frac == 0.0 else fc.C_IRON_DK)

    # Bolted fishplate splice straps at both ends (x≈±3.9)
    for sa_end in (-HALF_ANG * 0.94, HALF_ANG * 0.94):
        sa, ca = math.sin(sa_end), math.cos(sa_end)
        ex, ez = RAIL_R * sa, RAIL_R * ca - RAIL_R
        gbox_rot(p, "sluice_iron", (0.42, 0.40, 0.50), (ex, -0.34, ez), (0.0, sa_end, 0.0), fc.C_RUST)

    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, rust_amt=0.20)
    fc.export_foundry(root, "fd_rail_bay", max_tris=900, max_draws=2)


if __name__ == "__main__":
    build()
