"""World 2 Sinkhole piece #2: sink_roof_slab.glb, sink_roof_slab_broken.glb, sink_roof_rim.glb.

  - sink_roof_slab.glb        : 14 x 3 x 10 m whole basalt cavern roof slab with iron roof-bolt straps.
                                Origin bottom center (0, 0, 0) (y in [0, 3]).
  - sink_roof_slab_broken.glb : 6 separate interlocking chunk nodes (`Chunk_1..Chunk_6`) forming the
                                exact 14 x 3 x 10 m slab footprint with crisp fracture lines.
                                Origin bottom center (0, 0, 0). (6 draws, 1 per node so code can burst!)
  - sink_roof_rim.glb         : Jagged torn rock ring leaving a 16 x 12 m skylight opening inside
                                (outer ~23 x 19 m, thickness ~3.2 m) with hanging bent roof bolts.
                                Origin at hole center bottom (0, 0, 0).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/sink_roof_slab.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam, hn, g  # noqa: E402
import common  # noqa: E402


def _add_chunk_prism(part, slot, poly_xz, y0, y1, bevel_top=0.18, color=w2.C_ROCK):
    """Closed manifold polygonal rock chunk prism in Godot (x, z) from y0..y1."""
    n = len(poly_xz)
    cx = sum(p[0] for p in poly_xz) / n
    cz = sum(p[1] for p in poly_xz) / n
    bot = [part.bm.verts.new(Vector(g(x, y0, z))) for (x, z) in poly_xz]
    top = []
    for i, (x, z) in enumerate(poly_xz):
        jt = (hn(i, int(cx * 3), int(cz * 5)) - 0.5) * bevel_top
        dx, dz = x - cx, z - cz
        s = 0.94
        top.append(part.bm.verts.new(Vector(g(cx + dx * s, y1 + jt, cz + dz * s))))
    faces = []
    # Bottom face & top face
    faces.append(part.bm.faces.new(tuple(reversed(bot))))
    faces.append(part.bm.faces.new(tuple(top)))
    # Side walls
    for i in range(n):
        j = (i + 1) % n
        faces.append(part.bm.faces.new((bot[i], bot[j], top[j], top[i])))
    part.paint(faces, slot, color)
    return faces


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("SinkRoofSlab")
    rock = Part("Rock")
    steel = Part("Steel")

    # Main 14 x 3 x 10 m slab with faceted chamfered rock perimeter
    poly = [
        (-6.9, -4.8), (-2.1, -5.0), (2.4, -4.9), (6.9, -4.6),
        (7.0, 0.2), (6.8, 4.7), (1.8, 5.0), (-2.6, 4.8),
        (-6.9, 4.7), (-7.0, -0.3),
    ]
    _add_chunk_prism(rock, "rock", poly, 0.0, 2.95, bevel_top=0.22, color=w2.C_ROCK_DK)
    # Slightly lighter top & bottom ledge ribs reading cleanly in low light
    cbox(rock, "rock", (13.4, 0.36, 9.4), (0.0, 0.22, 0.0), w2.C_ROCK, ch=0.04)
    # Heavy bolted iron roof-tie straps on underside (y=0.06) & outer rim collars
    for sz in (-2.8, 0.0, 2.8):
        cbox(steel, "steel", (14.08, 0.22, 0.42), (0.0, 0.14, sz), w2.C_IRON_LT, ch=0.02)
        for sx in (-5.0, 0.0, 5.0):
            w2.hex_bolt(steel, "steel", (sx, 0.04, sz), (0, -1, 0), r=0.10, h=0.12, color=w2.C_IRON_LT)

    w2.finish_pivot(rock, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.4)
    w2.export_w2_camp(root, "sink_roof_slab", max_tris=2000, max_draws=2)


def build_broken():
    """Six separate interlocking chunk nodes (`Chunk_1..Chunk_6`) matching exact 14 x 3 x 10 m footprint."""
    w2.setup_w2_slots()
    root = common.empty("SinkRoofSlabBroken")
    # 3x2 irregular Voronoi-like jigsaw split with subtle 0.18 m crack gap so seams read clearly!
    polys = [
        [(-6.9, -4.8), (-2.3, -4.9), (-1.9, -0.3), (-6.9, -0.1)],
        [(-2.0, -4.9), (2.4, -4.8), (2.1, 0.2), (-1.6, -0.2)],
        [(2.7, -4.8), (6.9, -4.6), (6.9, 0.4), (2.4, 0.1)],
        [(-6.9, 0.2), (-1.8, 0.0), (-2.4, 4.8), (-6.9, 4.7)],
        [(-1.5, 0.1), (2.1, 0.5), (1.9, 4.9), (-2.1, 4.8)],
        [(2.4, 0.4), (6.9, 0.7), (6.8, 4.7), (2.2, 4.9)],
    ]
    for i, poly in enumerate(polys):
        p = Part(f"Chunk_{i + 1}")
        col = w2.C_ROCK if i % 2 == 0 else w2.C_ROCK_DK
        _add_chunk_prism(p, "rock", poly, 0.0, 2.75 + (i % 3) * 0.15, bevel_top=0.22, color=col)
        cx = sum(pt[0] for pt in poly) / len(poly)
        cz = sum(pt[1] for pt in poly) / len(poly)
        w2.finish_pivot(p, (cx, 0.0, cz), parent=root)
    w2.export_w2_camp(root, "sink_roof_slab_broken", max_tris=2000, max_draws=6)


def build_rim():
    """Torn jagged basalt collar framing a 16 x 12 m skylight opening (outer ~24 x 20 m)."""
    w2.setup_w2_slots()
    root = common.empty("SinkRoofRim")
    rock = Part("RimRock")
    steel = Part("RimSteel")

    # 16 jagged interlocking wedge blocks ringing an elliptical/rect 16 x 12 m opening (rx=8.0, rz=6.0)
    segs = 16
    for i in range(segs):
        a0 = 2.0 * math.pi * i / segs
        a1 = 2.0 * math.pi * (i + 1) / segs
        # Slight overlap so ring has zero light leaks between stone wedges
        oa0 = a0 - 0.03
        oa1 = a1 + 0.03
        irx, irz = 8.0, 6.0
        orx, orz = 11.8 + hn(i, 1, 7) * 1.4, 9.6 + hn(i, 2, 13) * 1.4
        jit0 = (hn(i, 3, 21) - 0.5) * 0.9
        jit1 = (hn(i + 1, 3, 21) - 0.5) * 0.9
        poly = [
            (math.cos(oa0) * (irx + jit0), math.sin(oa0) * (irz + jit0)),
            (math.cos(oa1) * (irx + jit1), math.sin(oa1) * (irz + jit1)),
            (math.cos(oa1) * orx, math.sin(oa1) * orz),
            (math.cos(oa0) * orx, math.sin(oa0) * orz),
        ]
        # Stagger top & bottom slightly like torn rock layers
        y_hi = 2.85 + hn(i, 4, 31) * 0.65
        _add_chunk_prism(rock, "rock", poly, 0.0, y_hi, bevel_top=0.25, color=w2.C_ROCK if i % 2 == 0 else w2.C_ROCK_DK)
        # Hanging bent iron roof-bolt rods torn free along the inner skylight edge
        if i % 2 == 0:
            am = (a0 + a1) * 0.5
            bx = math.cos(am) * (irx + 0.35)
            bz = math.sin(am) * (irz + 0.35)
            gbeam(steel, "steel", (bx, 1.35, bz), (bx * 0.88, -0.55, bz * 0.88), 0.10, w2.C_IRON_LT)
            cbox(steel, "steel", (0.52, 0.18, 0.52), (bx, 0.16, bz), w2.C_RUST, ch=0.015)

    w2.finish_pivot(rock, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.3)
    w2.export_w2_camp(root, "sink_roof_rim", max_tris=2800, max_draws=2)


if __name__ == "__main__":
    build_whole()
    build_broken()
    build_rim()
