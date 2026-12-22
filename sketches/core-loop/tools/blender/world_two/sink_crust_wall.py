"""World 2 Sinkhole piece #5: sink_crust_wall.glb, sink_crust_wall_plates.glb, sink_crust_wall_ring.glb.

10 x 8 x 1 m thin dried-lava skin across a side tunnel. Light shines straight through cracks!
  - `sink_crust_wall.glb`        : whole cracked wall (base rock plates with narrow gaps between them).
  - `sink_crust_wall_plates.glb` : 7 separate named plate nodes (`Plate_1..Plate_7`) fitting the opening.
  - `sink_crust_wall_ring.glb`   : ragged jagged stone collar staying around the 10 x 8 m opening.

Origin: ground bottom center (0, 0, 0).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/sink_crust_wall.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, hn, g  # noqa: E402
import common  # noqa: E402


def _add_plate_xy(part, slot, poly_xy, z0, z1, color):
    """Closed manifold dried-lava basalt plate in Godot (x, y) extruded along Z in [z0, z1]."""
    n = len(poly_xy)
    cx = sum(p[0] for p in poly_xy) / n
    cy = sum(p[1] for p in poly_xy) / n
    back = [part.bm.verts.new(Vector(g(x, y, z0))) for (x, y) in poly_xy]
    front = []
    for i, (x, y) in enumerate(poly_xy):
        jz = (hn(i, int(cx * 3), int(cy * 5)) - 0.5) * 0.16
        front.append(part.bm.verts.new(Vector(g(x, y, z1 + jz))))
    faces = [
        part.bm.faces.new(tuple(reversed(back))),
        part.bm.faces.new(tuple(front)),
    ]
    for i in range(n):
        j = (i + 1) % n
        faces.append(part.bm.faces.new((back[i], back[j], front[j], front[i])))
    part.paint(faces, slot, color)
    return faces


# Seven irregular interlocking basalt crust plates across 10 x 8 m opening (with 0.18..0.24 m glowing cracks!)
_PLATES = [
    [(-4.85, 0.0), (-1.45, 0.0), (-1.15, 2.55), (-4.85, 2.85)],
    [(-1.20, 0.0), (1.95, 0.0), (1.75, 2.40), (-0.95, 2.75)],
    [(2.20, 0.0), (4.85, 0.0), (4.85, 3.05), (1.98, 2.55)],
    [(-4.85, 3.10), (-0.95, 2.98), (-0.45, 5.55), (-4.85, 5.30)],
    [(-0.70, 2.95), (2.25, 2.72), (2.05, 5.45), (-0.25, 5.75)],
    [(2.45, 3.22), (4.85, 3.28), (4.85, 7.80), (2.25, 5.65)],
    [(-4.85, 5.55), (2.05, 5.75), (2.00, 7.85), (-4.85, 7.85)],
]


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("SinkCrustWall")
    rock = Part("CrustRock")
    for i, poly in enumerate(_PLATES):
        col = w2.C_ROCK_DK if i % 2 == 0 else w2.C_ROCK
        _add_plate_xy(rock, "rock", poly, -0.45, 0.45, col)
    # Thin grounding stone lip bridging bottom threshold cleanly so zero floating upper plates for L35!
    # Also add vertical outer perimeter rim ribs bridging plates along left/right edges
    cbox(rock, "rock", (10.0, 0.34, 1.00), (0.0, 0.17, 0.0), w2.C_ROCK_DK, ch=0.03)
    for sx in (-1.0, 1.0):
        cbox(rock, "rock", (0.48, 8.0, 1.00), (sx * 4.86, 4.0, 0.0), w2.C_ROCK, ch=0.03)
    cbox(rock, "rock", (10.1, 0.48, 1.00), (0.0, 7.76, 0.0), w2.C_ROCK, ch=0.03)
    w2.finish_pivot(rock, (0.0, 0.0, 0.0), parent=root)
    w2.export_w2_camp(root, "sink_crust_wall", max_tris=1800, max_draws=1)


def build_plates():
    """Seven separate named plate nodes (`Plate_1..Plate_7`) fitting tightly across 10 x 8 m (0.02 m contact)."""
    tight_plates = [
        [(-4.85, 0.0), (-1.22, 0.0), (-0.98, 2.75), (-4.85, 3.00)],
        [(-1.20, 0.0), (2.18, 0.0), (1.98, 2.55), (-0.96, 2.78)],
        [(2.20, 0.0), (4.85, 0.0), (4.85, 3.25), (2.00, 2.58)],
        [(-4.85, 3.02), (-0.96, 2.80), (-0.48, 5.55), (-4.85, 5.45)],
        [(-0.72, 2.80), (2.22, 2.60), (2.08, 5.65), (-0.46, 5.58)],
        [(2.24, 2.62), (4.85, 3.27), (4.85, 7.80), (2.10, 5.68)],
        [(-4.85, 5.47), (2.08, 5.67), (2.08, 7.85), (-4.85, 7.85)],
    ]
    w2.setup_w2_slots()
    root = common.empty("SinkCrustWallPlates")
    for i, poly in enumerate(tight_plates):
        p = Part(f"Plate_{i + 1}")
        col = w2.C_ROCK if i % 2 == 0 else w2.C_ROCK_DK
        _add_plate_xy(p, "rock", poly, -0.42, 0.42, col)
        cx = sum(pt[0] for pt in poly) / len(poly)
        cy = sum(pt[1] for pt in poly) / len(poly)
        w2.finish_pivot(p, (cx, cy, 0.0), parent=root)
    w2.export_w2_camp(root, "sink_crust_wall_plates", max_tris=1800, max_draws=7)


def build_ring():
    """Ragged perimeter stone collar remaining around the breached 10 x 8 m opening."""
    w2.setup_w2_slots()
    root = common.empty("SinkCrustWallRing")
    rock = Part("RingRock")
    # Bottom threshold shards
    for i in range(6):
        x0 = -5.4 + i * 1.8
        _add_plate_xy(rock, "rock", [(x0, 0.0), (x0 + 1.9, 0.0), (x0 + 1.7, 0.65 + hn(i, 1, 7) * 0.55), (x0 + 0.2, 0.45 + hn(i, 2, 11) * 0.45)], -0.52, 0.52, w2.C_ROCK_DK)
    # Left & right jagged vertical teeth
    for sx in (-1.0, 1.0):
        for i in range(5):
            y0 = i * 1.6
            tooth = 0.75 + hn(i, int(sx * 5), 17) * 0.85
            if sx < 0:
                poly = [(-5.6, y0), (-5.0 + tooth, y0 + 0.35), (-5.0 + tooth * 0.7, y0 + 1.35), (-5.6, y0 + 1.75)]
            else:
                poly = [(5.6, y0), (5.6, y0 + 1.75), (5.0 - tooth * 0.7, y0 + 1.35), (5.0 - tooth, y0 + 0.35)]
            _add_plate_xy(rock, "rock", poly, -0.52, 0.52, w2.C_ROCK if i % 2 == 0 else w2.C_ROCK_DK)
    # Top jagged arch rim
    for i in range(6):
        x0 = -5.4 + i * 1.8
        dip = 0.55 + hn(i, 3, 29) * 0.85
        _add_plate_xy(rock, "rock", [(x0, 8.6), (x0 + 1.9, 8.6), (x0 + 1.7, 8.0 - dip), (x0 + 0.2, 8.0 - dip * 0.75)], -0.52, 0.52, w2.C_ROCK_DK)
    w2.finish_pivot(rock, (0.0, 0.0, 0.0), parent=root)
    w2.export_w2_camp(root, "sink_crust_wall_ring", max_tris=1500, max_draws=1)


if __name__ == "__main__":
    build_whole()
    build_plates()
    build_ring()
