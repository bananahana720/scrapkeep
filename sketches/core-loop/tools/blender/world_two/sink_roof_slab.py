"""World 2 Sinkhole piece #2: sink_roof_slab.glb, sink_roof_slab_broken.glb, sink_roof_rim.glb.

Built strictly from clusters of real vertical hexagonal basalt columns running top-to-bottom:
  - `basalt_columns` on ALL vertical column sides (tall fluted vertical pencils, zero hex tiles on sides!)
  - `basalt_hex` ONLY on top and underside column ends (hexagonal cave ceiling!)
  - Underneath columns hang at varied lengths (0.3..1.15 m); zero straight box edges in the outline.

Budgets: <= 2,500 tris for slab & rim, <= 2,500 tris for broken chunks.
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, hn, g  # noqa: E402
import common  # noqa: E402

C_ROCK_LT = (0.88, 0.90, 0.94)
C_ROCK_MID = (0.76, 0.79, 0.84)
C_ROCK_WARM = (0.78, 0.80, 0.83)
C_ROCK_SHADE = (0.64, 0.67, 0.72)


def _add_hex_column(part, cx, cz, radius, y0, y1, yaw=0.08, side_col=C_ROCK_MID, cap_col=C_ROCK_LT,
                    cap_slot="basalt_hex", side_slot="basalt_columns", tilt=(0.0, 0.0)):
    """Closed manifold 6-sided vertical basalt column: vertical sides = basalt_columns, ends = basalt_hex."""
    bot = []
    top = []
    for k in range(6):
        a = yaw + math.pi * k / 3.0
        dx = math.cos(a) * radius
        dz = math.sin(a) * radius
        by = y0 + dx * tilt[0] * 0.5 + dz * tilt[1] * 0.5
        ty = y1 + dx * tilt[0] + dz * tilt[1]
        bot.append(part.bm.verts.new(Vector(g(cx + dx, by, cz + dz))))
        top.append(part.bm.verts.new(Vector(g(cx + dx, ty, cz + dz))))
    f_bot = part.bm.faces.new(tuple(reversed(bot)))
    f_top = part.bm.faces.new(tuple(top))
    part.paint([f_bot, f_top], cap_slot, cap_col)
    sides = []
    for k in range(6):
        kn = (k + 1) % 6
        sides.append(part.bm.faces.new((bot[k], bot[kn], top[kn], top[k])))
    part.paint(sides, side_slot, side_col)


def _col_color(idx):
    return C_ROCK_WARM if idx % 4 == 1 else (C_ROCK_SHADE if idx % 3 == 0 else C_ROCK_MID)


def _finish_rock(part, origin, parent):
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    return part.to_object(origin=g(*origin), parent=parent)


def _hex_centers_in_box(hx, hz, step_x=1.52, step_z=1.34):
    """Jittered hex lattice filling an elliptical/organic footprint (zero straight box edges!)."""
    pts = []
    rows = int(math.ceil(hz / step_z)) + 1
    cols = int(math.ceil(hx / step_x)) + 1
    idx = 0
    for r in range(-rows, rows + 1):
        off = step_x * 0.5 if (r % 2 != 0) else 0.0
        cz = r * step_z
        for c in range(-cols, cols + 1):
            cx = c * step_x + off
            # Organic rounded diamond/ellipse mask so perimeter steps naturally
            d = (cx / (hx + 0.35)) ** 2 + (cz / (hz + 0.35)) ** 2
            jitter_m = 0.88 + 0.24 * hn(c + 20, r + 20, 17)
            if d <= jitter_m:
                pts.append((cx, cz, idx))
                idx += 1
    return pts


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("SinkRoofSlab")
    rock = Part("Rock")
    steel = Part("Steel")

    pts = _hex_centers_in_box(6.8, 4.7, step_x=1.62, step_z=1.42)
    for (cx, cz, i) in pts:
        r = 0.94 + hn(i, 1, 13) * 0.22
        edge_t = min(1.0, math.hypot(cx / 6.8, cz / 4.7))
        # Underside hangs irregularly (keep bottom >= 0.0 so whole slab sits flat when dropped, rim hangs!)
        y_bot = 0.0 if edge_t < 0.72 else (0.18 + hn(i, 3, 29) * 0.78)
        y_top = 2.65 + hn(i, 7, 37) * 0.75
        _add_hex_column(
            rock, cx, cz, r, y_bot, y_top,
            yaw=0.05 + (i % 3) * 0.06,
            side_col=_col_color(i), cap_col=C_ROCK_LT,
            tilt=((hn(i, 2, 41) - 0.5) * 0.14, (hn(i, 4, 43) - 0.5) * 0.14),
        )

    # Heavy bolted iron roof-tie straps on underside & outer rim collars
    for sz in (-2.4, 0.0, 2.4):
        cbox(steel, "steel", (11.2, 0.24, 0.42), (0.0, 0.14, sz), w2.C_IRON_LT, ch=0.02)
        for sx in (-4.2, 0.0, 4.2):
            w2.hex_bolt(steel, "steel", (sx, 0.04, sz), (0, -1, 0), r=0.10, h=0.12, color=w2.C_IRON_LT)

    _finish_rock(rock, (0.0, 0.0, 0.0), root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.4)
    w2.export_w2_camp(root, "sink_roof_slab", max_tris=2500, max_draws=3)


def build_broken():
    """Six separate clustered hexagonal basalt column chunks (`Chunk_1..Chunk_6`)."""
    w2.setup_w2_slots()
    root = common.empty("SinkRoofSlabBroken")
    chunk_centers = [
        (-4.5, -2.2), (0.0, -2.4), (4.5, -2.0),
        (-4.4, 2.2), (0.1, 2.3), (4.5, 2.2),
    ]
    for i, (cx, cz) in enumerate(chunk_centers):
        p = Part(f"Chunk_{i + 1}")
        # Cluster 7 tightly packed vertical hexagonal columns per chunk: vertical sides = basalt_columns, ends = basalt_hex!
        offsets = [(0.0, 0.0, 1.08)]
        for k in range(6):
            a = k * (math.pi / 3.0) + i * 0.25
            dist = 1.48 + hn(i, k, 11) * 0.22
            offsets.append((math.cos(a) * dist, math.sin(a) * dist * 0.92, 0.84 + hn(i, k, 19) * 0.24))
        for k, (ox, oz, r) in enumerate(offsets):
            # The game lays a piece flat as a low heap (pit_props.gd CHUNK_FLAT): highest in its middle.
            h_top = 3.3 if k == 0 else 1.5 + hn(i, k, 29) * 0.45
            _add_hex_column(
                p, cx + ox, cz + oz, r, 0.0, h_top,
                yaw=0.10 + k * 0.08,
                side_col=_col_color(i + k), cap_col=C_ROCK_LT,
                tilt=((hn(i, k, 37) - 0.5) * 0.22, (hn(i, k, 41) - 0.5) * 0.22),
            )
        _finish_rock(p, (cx, 0.0, cz), root)
    w2.export_w2_camp(root, "sink_roof_slab_broken", max_tris=2500, max_draws=12)


def build_rim():
    """Torn basalt-column collar framing a 16 x 12 m skylight opening with hanging hex cave-ceiling columns."""
    w2.setup_w2_slots()
    root = common.empty("SinkRoofRim")
    rock = Part("RimRock")
    steel = Part("RimSteel")

    # Inner ring (hanging low like a real basalt cave ceiling!) + staggered outer ring
    for ring_idx, (irx, irz, count, r_min, r_max, hang_max) in enumerate([
        (8.6, 6.6, 30, 0.92, 1.24, 1.35),
        (10.5, 8.3, 34, 0.98, 1.32, 0.72),
    ]):
        for i in range(count):
            a = 2.0 * math.pi * (i + ring_idx * 0.5) / count
            rad_jit = (hn(i, ring_idx, 13) - 0.5) * 0.85
            hx = math.cos(a) * (irx + rad_jit)
            hz = math.sin(a) * (irz + rad_jit * 0.8)
            r = r_min + hn(i, ring_idx, 29) * (r_max - r_min)
            hang = 0.25 + hn(i, ring_idx, 43) * hang_max
            y_top = 2.55 + hn(i, ring_idx, 59) * 1.15
            _add_hex_column(
                rock, hx, hz, r, -hang, y_top,
                yaw=a + 0.12,
                side_col=_col_color(i + ring_idx * 2), cap_col=C_ROCK_LT,
                tilt=((hn(i, ring_idx, 67) - 0.5) * 0.08, (hn(i, ring_idx, 71) - 0.5) * 0.08),
            )
            if ring_idx == 0 and i % 3 == 0:
                bx = math.cos(a) * (irx + 0.1)
                bz = math.sin(a) * (irz + 0.1)
                cbox(steel, "steel", (0.58, 0.22, 0.58), (bx, 0.32, bz), w2.C_RUST, ch=0.015)

    _finish_rock(rock, (0.0, 0.0, 0.0), root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.3)
    w2.export_w2_camp(root, "sink_roof_rim", max_tris=2500, max_draws=3)


if __name__ == "__main__":
    build_whole()
    build_broken()
    build_rim()
