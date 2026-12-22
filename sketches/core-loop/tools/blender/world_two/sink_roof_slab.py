"""World 2 Sinkhole piece #2: sink_roof_slab.glb, sink_roof_slab_broken.glb, sink_roof_rim.glb.

Built from clustered hexagonal basalt columns:
  - `basalt_columns` on vertical column sides (tall fluted vertical ribs, zero level courses)
  - `basalt_hex` on tops, undersides, and broken ends (6-sided column ends, varied depth)
  - Stepped perimeter & hanging columns protruding 0.3..1.2 m so outlines read as natural broken rock.

File names, sizes, origins, and node names unchanged.
Budgets: <= 2,500 tris for slab & rim, <= 2,000 tris for broken chunks.
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, hn, g  # noqa: E402
import common  # noqa: E402


def _add_hex_column(part, cx, cz, radius, y0, y1, color_side=w2.C_ROCK_DK, color_cap=w2.C_ROCK, cap_slot="basalt_hex", side_slot="basalt_columns"):
    """Closed manifold 6-sided vertical basalt column with `basalt_columns` sides & `basalt_hex` ends."""
    bot = []
    top = []
    for k in range(6):
        a = math.pi * k / 3.0 + 0.08
        px = cx + math.cos(a) * radius
        pz = cz + math.sin(a) * radius
        bot.append(part.bm.verts.new(Vector(g(px, y0, pz))))
        top.append(part.bm.verts.new(Vector(g(px, y1, pz))))
    f_bot = part.bm.faces.new(tuple(reversed(bot)))
    f_top = part.bm.faces.new(tuple(top))
    part.paint([f_bot, f_top], cap_slot, color_cap)
    sides = []
    for k in range(6):
        kn = (k + 1) % 6
        sides.append(part.bm.faces.new((bot[k], bot[kn], top[kn], top[k])))
    part.paint(sides, side_slot, color_side)


def _add_chunk_prism(part, poly_xz, y0, y1, bevel_top=0.18, color_side=w2.C_ROCK_DK, color_cap=w2.C_ROCK, single_slot=None):
    """Closed manifold rock prism: vertical sides get basalt_columns, top/bottom get basalt_hex."""
    n = len(poly_xz)
    cx = sum(p[0] for p in poly_xz) / n
    cz = sum(p[1] for p in poly_xz) / n
    bot = [part.bm.verts.new(Vector(g(x, y0, z))) for (x, z) in poly_xz]
    top = []
    for i, (x, z) in enumerate(poly_xz):
        jt = (hn(i, int(cx * 3), int(cz * 5)) - 0.5) * bevel_top
        dx, dz = x - cx, z - cz
        s = 0.96
        top.append(part.bm.verts.new(Vector(g(cx + dx * s, y1 + jt, cz + dz * s))))
    f_bot = part.bm.faces.new(tuple(reversed(bot)))
    f_top = part.bm.faces.new(tuple(top))
    part.paint([f_bot, f_top], single_slot or "basalt_hex", color_cap)
    sides = []
    for i in range(n):
        j = (i + 1) % n
        sides.append(part.bm.faces.new((bot[i], bot[j], top[j], top[i])))
    part.paint(sides, single_slot or "basalt_columns", color_side)


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("SinkRoofSlab")
    rock = Part("Rock")
    steel = Part("Steel")

    # Core 14 x 3 x 10 m faceted slab (sides = basalt_columns, top/under = basalt_hex)
    poly = [
        (-6.7, -4.6), (-2.1, -4.8), (2.4, -4.7), (6.7, -4.4),
        (6.8, 0.2), (6.6, 4.5), (1.8, 4.8), (-2.6, 4.6),
        (-6.7, 4.5), (-6.8, -0.3),
    ]
    _add_chunk_prism(rock, poly, 0.0, 2.90, bevel_top=0.18)

    # Stepped perimeter hexagonal basalt columns sticking out & dropping 0.3..1.1 m unevenly!
    col_ring = [
        (-6.35, -4.25), (-4.25, -4.55), (-1.95, -4.65), (0.35, -4.55), (2.65, -4.55), (4.85, -4.45), (6.45, -4.00),
        (6.55, -1.75), (6.55, 0.65), (6.45, 2.95), (6.20, 4.35), (3.85, 4.55), (1.55, 4.65), (-0.85, 4.55),
        (-3.25, 4.45), (-5.55, 4.35), (-6.55, 2.35), (-6.60, 0.05), (-6.55, -2.15),
    ]
    for i, (cx, cz) in enumerate(col_ring):
        r = 0.56 + hn(i, 1, 13) * 0.28
        drop = 0.30 + hn(i, 3, 29) * 0.72
        rise = 0.15 + hn(i, 7, 37) * 0.48
        _add_hex_column(rock, cx, cz, r, 0.0, 2.90 + rise, w2.C_ROCK_DK if i % 2 == 0 else w2.C_ROCK, w2.C_ROCK)
        # Small hanging underside stub on alternating edge columns (kept >= y=0 so whole slab seats flat!)
        if i % 3 == 0:
            _add_hex_column(rock, cx * 0.78, cz * 0.74, r * 0.85, 0.0, 2.90 + drop * 0.5, w2.C_ROCK, w2.C_ROCK_DK)

    # Heavy bolted iron roof-tie straps on underside (y=0.06) & outer rim collars
    for sz in (-2.8, 0.0, 2.8):
        cbox(steel, "steel", (13.6, 0.22, 0.42), (0.0, 0.14, sz), w2.C_IRON_LT, ch=0.02)
        for sx in (-5.0, 0.0, 5.0):
            w2.hex_bolt(steel, "steel", (sx, 0.04, sz), (0, -1, 0), r=0.10, h=0.12, color=w2.C_IRON_LT)

    w2.finish_pivot(rock, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.4)
    w2.export_w2_camp(root, "sink_roof_slab", max_tris=2500, max_draws=3)


def build_broken():
    """Six separate interlocking basalt-hex chunk nodes (`Chunk_1..Chunk_6`)."""
    w2.setup_w2_slots()
    root = common.empty("SinkRoofSlabBroken")
    polys = [
        [(-6.8, -4.7), (-2.3, -4.8), (-1.9, -0.3), (-6.8, -0.1)],
        [(-2.0, -4.8), (2.4, -4.7), (2.1, 0.2), (-1.6, -0.2)],
        [(2.7, -4.7), (6.8, -4.5), (6.8, 0.4), (2.4, 0.1)],
        [(-6.8, 0.2), (-1.8, 0.0), (-2.4, 4.7), (-6.8, 4.6)],
        [(-1.5, 0.1), (2.1, 0.5), (1.9, 4.8), (-2.1, 4.7)],
        [(2.4, 0.4), (6.8, 0.7), (6.7, 4.6), (2.2, 4.8)],
    ]
    for i, poly in enumerate(polys):
        p = Part(f"Chunk_{i + 1}")
        cx = sum(pt[0] for pt in poly) / len(poly)
        cz = sum(pt[1] for pt in poly) / len(poly)
        col = w2.C_ROCK if i % 2 == 0 else w2.C_ROCK_DK
        _add_chunk_prism(p, poly, 0.0, 2.55 + (i % 3) * 0.20, bevel_top=0.22, color_side=col, color_cap=col, single_slot="basalt_hex")
        # Step two hex columns right off each broken chunk so debris reads as fallen basalt hexagons!
        for k in range(2):
            ang = i * 1.1 + k * 2.4
            ox = cx + math.cos(ang) * 0.95
            oz = cz + math.sin(ang) * 0.80
            h_top = 2.95 + hn(i, k, 19) * 0.55
            _add_hex_column(p, ox, oz, 0.62 + k * 0.12, 0.0, h_top, w2.C_ROCK_DK, w2.C_ROCK, cap_slot="basalt_hex", side_slot="basalt_hex")
        w2.finish_pivot(p, (cx, 0.0, cz), parent=root)
    w2.export_w2_camp(root, "sink_roof_slab_broken", max_tris=2000, max_draws=6)


def build_rim():
    """Torn basalt-column collar framing a 16 x 12 m skylight opening with hanging hex columns."""
    w2.setup_w2_slots()
    root = common.empty("SinkRoofRim")
    rock = Part("RimRock")
    steel = Part("RimSteel")

    segs = 18
    for i in range(segs):
        a0 = 2.0 * math.pi * i / segs
        a1 = 2.0 * math.pi * (i + 1) / segs
        oa0 = a0 - 0.03
        oa1 = a1 + 0.03
        irx, irz = 8.0, 6.0
        orx, orz = 11.7 + hn(i, 1, 7) * 1.5, 9.5 + hn(i, 2, 13) * 1.5
        jit0 = (hn(i, 3, 21) - 0.5) * 0.8
        jit1 = (hn(i + 1, 3, 21) - 0.5) * 0.8
        poly = [
            (math.cos(oa0) * (irx + jit0), math.sin(oa0) * (irz + jit0)),
            (math.cos(oa1) * (irx + jit1), math.sin(oa1) * (irz + jit1)),
            (math.cos(oa1) * orx, math.sin(oa1) * orz),
            (math.cos(oa0) * orx, math.sin(oa0) * orz),
        ]
        y_hi = 2.75 + hn(i, 4, 31) * 0.70
        _add_chunk_prism(rock, poly, 0.0, y_hi, bevel_top=0.22)

        # Hanging jagged basalt hex column stubs dropping 0.35..1.15 m below the torn skylight rim!
        am = (a0 + a1) * 0.5
        hx = math.cos(am) * (irx + 0.75)
        hz = math.sin(am) * (irz + 0.75)
        hang = 0.35 + hn(i, 5, 43) * 0.80
        _add_hex_column(rock, hx, hz, 0.58 + hn(i, 6, 51) * 0.24, -hang, y_hi + 0.25, w2.C_ROCK_DK, w2.C_ROCK)

        if i % 2 == 0:
            bx = math.cos(am) * (irx + 0.35)
            bz = math.sin(am) * (irz + 0.35)
            cbox(steel, "steel", (0.52, 0.18, 0.52), (bx, 0.16, bz), w2.C_RUST, ch=0.015)

    w2.finish_pivot(rock, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.3)
    w2.export_w2_camp(root, "sink_roof_rim", max_tris=2500, max_draws=3)


if __name__ == "__main__":
    build_whole()
    build_broken()
    build_rim()
