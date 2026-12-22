"""World 2 Sinkhole piece #5: sink_crust_wall.glb, sink_crust_wall_plates.glb, sink_crust_wall_ring.glb.

10 x 8 x 1 m thin dried-lava basalt skin built from hexagonal column ends & fluted sides:
  - `basalt_hex` on front/back broken faces (6-sided lava ends!)
  - `basalt_columns` on vertical outer frame sides & stepped protruding perimeter columns
  - Stepped hexagonal column teeth sticking out 0.3..1.1 m unevenly so nothing reads as brick masonry.

Budgets: <= 1,500 tris each.
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, hn, g  # noqa: E402
import common  # noqa: E402


def _add_plate_xy(part, poly_xy, z0, z1, color_face=w2.C_ROCK, color_side=w2.C_ROCK_DK, single_slot=None):
    """Closed manifold basalt crust plate: front/back get `basalt_hex`, rim gets `basalt_columns`."""
    n = len(poly_xy)
    cx = sum(p[0] for p in poly_xy) / n
    cy = sum(p[1] for p in poly_xy) / n
    back = [part.bm.verts.new(Vector(g(x, y, z0))) for (x, y) in poly_xy]
    front = []
    for i, (x, y) in enumerate(poly_xy):
        jz = (hn(i, int(cx * 3), int(cy * 5)) - 0.5) * 0.16
        front.append(part.bm.verts.new(Vector(g(x, y, z1 + jz))))
    f_b = part.bm.faces.new(tuple(reversed(back)))
    f_f = part.bm.faces.new(tuple(front))
    part.paint([f_b, f_f], single_slot or "basalt_hex", color_face)
    sides = []
    for i in range(n):
        j = (i + 1) % n
        sides.append(part.bm.faces.new((back[i], back[j], front[j], front[i])))
    part.paint(sides, single_slot or "basalt_columns", color_side)


def _add_hex_boss_z(part, cx, cy, r, z0, z1, color_face=w2.C_ROCK, color_side=w2.C_ROCK_DK, single_slot=None):
    """6-sided basalt column end projecting outward along Z for stepped organic silhouette."""
    back = []
    front = []
    for k in range(6):
        a = math.pi * k / 3.0 + 0.12
        px = cx + math.cos(a) * r
        py = cy + math.sin(a) * r
        back.append(part.bm.verts.new(Vector(g(px, py, z0))))
        front.append(part.bm.verts.new(Vector(g(px, py, z1))))
    f_b = part.bm.faces.new(tuple(reversed(back)))
    f_f = part.bm.faces.new(tuple(front))
    part.paint([f_b, f_f], single_slot or "basalt_hex", color_face)
    sides = [part.bm.faces.new((back[k], back[(k + 1) % 6], front[(k + 1) % 6], front[k])) for k in range(6)]
    part.paint(sides, single_slot or "basalt_columns", color_side)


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
        _add_plate_xy(rock, poly, -0.45, 0.45, col, w2.C_ROCK_DK)
        # Stepped protruding basalt hex bosses across each cracked plate!
        cx = sum(p[0] for p in poly) / len(poly)
        cy = sum(p[1] for p in poly) / len(poly)
        _add_hex_boss_z(rock, cx, cy, 0.56 + (i % 3) * 0.14, -0.48, 0.72 + (i % 2) * 0.24, w2.C_ROCK, w2.C_ROCK_DK)
    # Grounding stone frame bridging bottom & perimeter edges cleanly
    cbox(rock, "basalt_columns", (10.0, 0.34, 1.00), (0.0, 0.17, 0.0), w2.C_ROCK_DK, ch=0.03)
    for sx in (-1.0, 1.0):
        cbox(rock, "basalt_columns", (0.48, 8.0, 1.00), (sx * 4.86, 4.0, 0.0), w2.C_ROCK, ch=0.03)
    cbox(rock, "basalt_columns", (10.1, 0.48, 1.00), (0.0, 7.76, 0.0), w2.C_ROCK, ch=0.03)
    w2.finish_pivot(rock, (0.0, 0.0, 0.0), parent=root)
    w2.export_w2_camp(root, "sink_crust_wall", max_tris=1500, max_draws=2)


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
        _add_plate_xy(p, poly, -0.42, 0.42, col, w2.C_ROCK_DK, single_slot="basalt_hex")
        cx = sum(pt[0] for pt in poly) / len(poly)
        cy = sum(pt[1] for pt in poly) / len(poly)
        _add_hex_boss_z(p, cx, cy, 0.54 + (i % 2) * 0.14, -0.45, 0.68 + (i % 3) * 0.16, col, w2.C_ROCK_DK, single_slot="basalt_hex")
        w2.finish_pivot(p, (cx, cy, 0.0), parent=root)
    w2.export_w2_camp(root, "sink_crust_wall_plates", max_tris=1500, max_draws=7)


def build_ring():
    """Ragged perimeter basalt-column collar remaining around the breached 10 x 8 m opening."""
    w2.setup_w2_slots()
    root = common.empty("SinkCrustWallRing")
    rock = Part("RingRock")
    # Bottom threshold shards
    for i in range(6):
        x0 = -5.4 + i * 1.8
        _add_plate_xy(rock, [(x0, 0.0), (x0 + 1.9, 0.0), (x0 + 1.7, 0.65 + hn(i, 1, 7) * 0.55), (x0 + 0.2, 0.45 + hn(i, 2, 11) * 0.45)], -0.52, 0.52)
    # Left & right jagged vertical hex teeth sticking out 0.3..1.1 m!
    for sx in (-1.0, 1.0):
        for i in range(5):
            y0 = i * 1.6
            tooth = 0.75 + hn(i, int(sx * 5), 17) * 0.85
            if sx < 0:
                poly = [(-5.6, y0), (-5.0 + tooth, y0 + 0.35), (-5.0 + tooth * 0.7, y0 + 1.35), (-5.6, y0 + 1.75)]
            else:
                poly = [(5.6, y0), (5.6, y0 + 1.75), (5.0 - tooth * 0.7, y0 + 1.35), (5.0 - tooth, y0 + 0.35)]
            _add_plate_xy(rock, poly, -0.52, 0.52)
            _add_hex_boss_z(rock, sx * (4.9 - tooth * 0.35), y0 + 0.85, 0.42 + (i % 2) * 0.12, -0.54, 0.62 + hn(i, 8, 19) * 0.45)
    # Top jagged arch rim with hanging column ends
    for i in range(6):
        x0 = -5.4 + i * 1.8
        dip = 0.55 + hn(i, 3, 29) * 0.85
        _add_plate_xy(rock, [(x0, 8.6), (x0 + 1.9, 8.6), (x0 + 1.7, 8.0 - dip), (x0 + 0.2, 8.0 - dip * 0.75)], -0.52, 0.52)
    w2.finish_pivot(rock, (0.0, 0.0, 0.0), parent=root)
    w2.export_w2_camp(root, "sink_crust_wall_ring", max_tris=1500, max_draws=2)


if __name__ == "__main__":
    build_whole()
    build_plates()
    build_ring()
