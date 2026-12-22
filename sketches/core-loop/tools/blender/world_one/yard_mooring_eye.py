"""World 1 Flume barge yard: yard_mooring_eye.glb (2.0 x 1.6 x 1.2 m).

Heavy bolted iron bow mooring plate & forged ring that the tight mooring rope ties to.
Origin on the plate's back (z = 0.0, centered in x and y), forged ring protruding toward -Z.
Budget: <= 500 tris, 1 draw (`sluice_iron`).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/yard_mooring_eye.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
import _yard_common as yc  # noqa: E402
from _yard_common import Part, cbox, g, hex_bolt  # noqa: E402
import common  # noqa: E402


def _add_ring_xz(part, slot, center_g, major_r, minor_r, segs=16, tube_segs=6, color=fl.C_IRON_BRIGHT):
    """Closed manifold horizontal torus lying flat in the XZ plane so the rope pulls forward along -Z."""
    cx, cy, cz = center_g
    rings = []
    for i in range(segs):
        a = math.tau * i / segs
        ca, sa = math.cos(a), math.sin(a)
        ring = []
        for j in range(tube_segs):
            b = math.tau * j / tube_segs
            cb, sb = math.cos(b), math.sin(b)
            rr = major_r + minor_r * cb
            px = cx + ca * rr
            py = cy + minor_r * sb
            pz = cz + sa * rr
            ring.append(part.bm.verts.new(Vector(g(px, py, pz))))
        rings.append(ring)
    faces = []
    for i in range(segs):
        r0 = rings[i]
        r1 = rings[(i + 1) % segs]
        for j in range(tube_segs):
            jn = (j + 1) % tube_segs
            faces.append(part.bm.faces.new((r0[j], r1[j], r1[jn], r0[jn])))
    part.paint(faces, slot, color)
    return faces


def build():
    yc.setup_yard_slots()
    root = common.empty("yard_mooring_eye")
    iron = Part("Eye")

    # Backing iron mounting plate flush on z = 0.0, extending outward to z = -0.20 (size 2.0 x 1.6)
    cbox(iron, "sluice_iron", (2.00, 1.56, 0.20), (0.0, 0.0, -0.10), fl.C_IRON_DK, ch=0.04)
    # Raised inner reinforcement boss plate
    cbox(iron, "sluice_iron", (1.28, 0.92, 0.14), (0.0, 0.0, -0.24), fl.C_RUST, ch=0.03)
    # Six forged hex bolts embedded flush on the front face (pointing -Z)
    for bx in (-0.74, 0.74):
        for by in (-0.52, 0.0, 0.52):
            hex_bolt(iron, "sluice_iron", (bx, by, -0.20), (0, 0, -1), r=0.08, h=0.10, color=fl.C_IRON_BRIGHT)
    # Twin heavy forged lug ears holding the mooring eye ring out from the plate
    for sy in (-0.28, 0.28):
        cbox(iron, "sluice_iron", (0.56, 0.20, 0.56), (0.0, sy, -0.44), fl.C_IRON_DK, ch=0.03)
    # Vertical forged retaining pin bridging the lug ears
    fl.gcyl(iron, "sluice_iron", 0.13, 0.13, 0.84, (0.0, 0.0, -0.52), fl.C_IRON_BRIGHT, segs=8)
    # Beefy horizontal forged mooring ring protruding cleanly to z = -1.20 m
    _add_ring_xz(iron, "sluice_iron", (0.0, 0.0, -0.78), major_r=0.33, minor_r=0.095, segs=14, tube_segs=6, color=fl.C_IRON_BRIGHT)

    yc.finish_yard(iron, (0.0, 0.0, 0.0), parent=root, weather=True, wet_y=-1.0, crust=0.05, route_grain=False)
    yc.export_yard(root, "yard_mooring_eye", max_tris=500, max_draws=1)


if __name__ == "__main__":
    build()
