"""World 1 Flume barge yard: yard_bollard.glb (2.4 x 3.0 x 2.4 m).

A stout mooring bollard cut from one trunk, iron cap and anchor shoe, heavy raking
timber strut behind it (+Z side, opposing rope pull on -Z), deep waist grooves worn
by rope, and four tight helical turns of pale mooring rope (`RopeTurns`, hideable).
Origin on ground (0, 0, 0). Empty `RopeOut` at (0.0, 2.20, -0.58) where tight rope leaves -Z.

Budget: <= 1,500 tris, 3 draws (timber + sluice_iron + mooring_rope).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/yard_bollard.py
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
import _yard_common as yc  # noqa: E402
from _yard_common import Part, cbox, gcyl, gbeam, g, hex_bolt  # noqa: E402
import common  # noqa: E402


def _add_grooved_trunk(part, slot, segs=12):
    """Lathed stout redwood trunk (y=0.14..2.84) with real deeply worn rope waist grooves."""
    profile = [
        (0.14, 0.62, fl.C_TIMBER_WET),
        (0.42, 0.60, fl.C_TIMBER_WET),
        (0.95, 0.57, fl.C_TIMBER_MID),
        (1.38, 0.56, fl.C_TIMBER_MID),
        (1.52, 0.50, fl.C_TIMBER_WET),   # worn groove start
        (1.74, 0.45, fl.C_TIMBER_WET),   # groove 1
        (1.88, 0.49, fl.C_TIMBER_MID),
        (2.04, 0.44, fl.C_TIMBER_WET),   # groove 2
        (2.18, 0.49, fl.C_TIMBER_MID),
        (2.34, 0.45, fl.C_TIMBER_WET),   # groove 3
        (2.50, 0.54, fl.C_TIMBER_MID),   # upper shoulder ridge
        (2.68, 0.53, fl.C_TIMBER_DRY),
        (2.84, 0.49, fl.C_TIMBER_DRY),
    ]
    rings = []
    for py, rr, _ in profile:
        ring = []
        for s in range(segs):
            a = math.tau * s / segs
            # Subtle organic trunk flattening so it reads as a hewn log, not a machined cylinder
            wob = 1.0 + 0.03 * math.sin(a * 3.0 + py * 1.4)
            ring.append(part.bm.verts.new(Vector(g(math.cos(a) * rr * wob, py, math.sin(a) * rr * wob))))
        rings.append(ring)

    for i in range(len(profile) - 1):
        r0, r1 = rings[i], rings[i + 1]
        col = profile[i][2]
        faces = [part.bm.faces.new((r0[s], r0[(s + 1) % segs], r1[(s + 1) % segs], r1[s])) for s in range(segs)]
        part.paint(faces, slot, col)
    fb = part.bm.faces.new(list(reversed(rings[0])))
    ft = part.bm.faces.new(list(rings[-1]))
    part.paint([fb], slot, fl.C_TIMBER_WET)
    part.paint([ft], slot, fl.C_TIMBER_DRY)


def build():
    yc.setup_yard_slots()
    root = common.empty("yard_bollard")

    # Timber & Iron share one clean Base mesh (2 draws: timber + sluice_iron)
    base = Part("Base")
    # Heavy bolted ground timber collar base? Keep foot tight within 2.4 x 2.4 footprint
    cbox(base, "sluice_iron", (1.68, 0.16, 2.28), (0.0, 0.08, 0.24), fl.C_IRON_DK, ch=0.025)
    # Four iron upright gusset anchor plates clamping trunk base
    for s in range(4):
        a = s * math.pi * 0.5 + math.pi * 0.25
        cbox(base, "sluice_iron", (0.28, 0.62, 0.14), (math.cos(a) * 0.56, 0.42, math.sin(a) * 0.56), fl.C_RUST, ch=0.02)
    # Anchor collar hoop around base of trunk
    gcyl(base, "sluice_iron", 0.66, 0.64, 0.26, (0.0, 0.27, 0.0), fl.C_IRON_DK, segs=12)

    # Single grooved redwood trunk
    _add_grooved_trunk(base, "timber", segs=12)

    # Heavy raking timber backstay strut (+Z side, pushing back against tight rope on -Z!)
    gbeam(base, "timber", (0.0, 2.38, 0.36), (0.0, 0.26, 1.05), 0.36, fl.C_TIMBER_MID)
    # Iron shoe clamping backstay heel to baseplate
    cbox(base, "sluice_iron", (0.56, 0.38, 0.56), (0.0, 0.22, 1.05), fl.C_IRON_DK, ch=0.02)
    # Iron saddle collar binding top of backstay to trunk
    gcyl(base, "sluice_iron", 0.58, 0.58, 0.16, (0.0, 2.46, 0.0), fl.C_IRON_DK, segs=12)

    # Domed forged iron cap sealing top grain of the trunk (y reaches exact 3.00 m!)
    gcyl(base, "sluice_iron", 0.58, 0.55, 0.14, (0.0, 2.86, 0.0), fl.C_IRON, segs=12)
    gcyl(base, "sluice_iron", 0.48, 0.22, 0.12, (0.0, 2.94, 0.0), fl.C_IRON_BRIGHT, segs=12)
    # Hex bolts pinning shoe & baseplate
    for bx in (-0.64, 0.64):
        for bz in (-0.68, 0.30, 1.12):
            hex_bolt(base, "sluice_iron", (bx, 0.16, bz), (0, 1, 0), r=0.055, h=0.07, color=fl.C_IRON_BRIGHT)
    # Use route_grain=False so the single trunk & raking strut stay on upright `timber` (2 draws on Base)
    yc.finish_yard(base, (0.0, 0.0, 0.0), parent=root, wet_y=0.95, crust=0.22, route_grain=False)

    # Separate hideable RopeTurns node: 4 tight helical turns of pale dry mooring rope
    rope = Part("RopeTurns")
    yc.rope_helix_uv(
        rope, "mooring_rope",
        center_g=(0.0, 0.0, 0.0),
        radius=0.63,
        y_start=1.56,
        y_end=2.34,
        turns=4.0,
        rope_r=0.145,
        segs_loop=12,
        segs_tube=6,
        color=yc.C_ROPE,
    )
    # Short tucked tail exiting the bottom turn against the trunk
    yc.rope_tube_uv(
        rope, "mooring_rope",
        [(0.63, 1.56, 0.0), (0.64, 1.24, 0.22), (0.58, 0.92, 0.34)],
        [0.14, 0.135, 0.11], segs=6, color=yc.C_ROPE_DK, v_tile_m=1.1,
    )
    yc.finish_yard(rope, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)

    # Empty `RopeOut` where the tight rope leaves the bollard (2.2 m up on -Z)
    rope_out = common.empty("RopeOut", parent=root)
    rope_out.location = Vector(g(0.0, 2.20, -0.58))

    yc.export_yard(root, "yard_bollard", max_tris=1500, max_draws=3)


if __name__ == "__main__":
    build()
