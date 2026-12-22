"""World 2 Sinkhole piece #5: sink_crust_wall.glb, sink_crust_wall_plates.glb, sink_crust_wall_ring.glb.

10 x 8 x 1 m dried-lava basalt barrier built from real upright hexagonal pencil columns:
  - Columns 0.6..1.3 m wide, pushed in/out in Z by up to 0.35 m, tops ragged by up to 0.8 m.
  - Several columns snapped halfway with a hexagonal break (`basalt_hex` ends ONLY).
  - ALL vertical pencil sides use `basalt_columns` (zero hex-tile texture on wall fronts!).
  - Crooked central crack gap with daylight showing straight through + rubble chunks at the foot.
  - `sink_crust_wall_plates`: 7 column-bundle plates (`Plate_1..Plate_7`) split along column seams.
  - `sink_crust_wall_ring`: ragged perimeter column collar framing the breached opening.
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, hn, g  # noqa: E402
import common  # noqa: E402

C_ROCK_LT = (0.88, 0.87, 0.84)
C_ROCK_MID = (0.76, 0.75, 0.72)
C_ROCK_WARM = (0.82, 0.70, 0.60)
C_ROCK_SHADE = (0.64, 0.63, 0.61)


def _add_pencil(part, cx, cz, rx, rz, y0, y1, sides=6, yaw=0.0, top_tilt=(0.0, 0.0),
                side_col=C_ROCK_MID, cap_col=C_ROCK_LT, cap_slot="basalt_hex", side_slot="basalt_columns"):
    """Closed manifold upright polygonal basalt pencil column: vertical sides = basalt_columns, ends = basalt_hex."""
    bot = []
    top = []
    for k in range(sides):
        a = yaw + 2.0 * math.pi * k / sides
        dx = math.cos(a) * rx
        dz = math.sin(a) * rz
        ty = y1 + dx * top_tilt[0] + dz * top_tilt[1]
        bot.append(part.bm.verts.new(Vector(g(cx + dx, y0, cz + dz))))
        top.append(part.bm.verts.new(Vector(g(cx + dx, ty, cz + dz))))
    f_bot = part.bm.faces.new(tuple(reversed(bot)))
    f_top = part.bm.faces.new(tuple(top))
    part.paint([f_bot, f_top], cap_slot, cap_col)
    side_faces = []
    for k in range(sides):
        kn = (k + 1) % sides
        sf = part.bm.faces.new((bot[k], bot[kn], top[kn], top[k]))
        side_faces.append(sf)
    part.paint(side_faces, side_slot, side_col)


def _add_rubble_chunk(part, cx, cz, y0, scale=0.45, seed=1):
    """Small snapped hexagonal basalt stub lying at the foot of the wall."""
    rx = scale * (0.75 + 0.45 * hn(seed, 1, 7))
    rz = scale * (0.65 + 0.45 * hn(seed, 2, 11))
    h = scale * (0.55 + 0.70 * hn(seed, 3, 17))
    _add_pencil(
        part, cx, cz, rx, rz, y0, y0 + h,
        sides=6, yaw=hn(seed, 4, 23) * math.pi,
        top_tilt=((hn(seed, 5, 29) - 0.5) * 0.35, (hn(seed, 6, 31) - 0.5) * 0.35),
        side_col=C_ROCK_SHADE if seed % 2 == 0 else C_ROCK_WARM,
        cap_col=C_ROCK_LT,
    )


def _column_specs():
    """11 upright basalt pencils spanning x in [-4.9, +4.9], widths 0.6..1.3 m, grouped into 7 plates."""
    # (x_center, half_w, depth_z, z_offset, y_bot, y_top, plate_idx_0based, snapped_half)
    return [
        (-4.40, 0.55, 0.52, -0.22, 0.0, 7.85, 0, False),
        (-3.38, 0.48, 0.46, 0.28, 0.0, 7.25, 0, False),
        (-2.45, 0.52, 0.50, -0.16, 0.0, 7.95, 1, False),
        (-1.46, 0.46, 0.48, 0.32, 0.0, 4.15, 2, True),   # snapped mid-wall left of crack!
        (-1.46, 0.44, 0.46, 0.28, 4.95, 7.75, 2, False),  # upper hanging tooth above gap (crooked crack)
        (-0.52, 0.40, 0.44, -0.28, 0.0, 3.05, 3, True),   # thin cracked core bottom
        (-0.28, 0.38, 0.42, -0.24, 4.45, 7.15, 3, False), # overhanging thin top tooth leaving daylight gap!
        (0.62, 0.46, 0.46, 0.34, 0.0, 3.85, 4, True),     # snapped right of crack
        (0.70, 0.48, 0.48, 0.30, 4.75, 7.85, 4, False),
        (1.68, 0.54, 0.52, -0.26, 0.0, 7.60, 5, False),
        (2.68, 0.46, 0.48, 0.22, 0.0, 6.95, 5, False),
        (3.58, 0.50, 0.50, -0.18, 0.0, 7.90, 6, False),
        (4.46, 0.52, 0.52, 0.26, 0.0, 7.40, 6, False),
    ]


def _paint_col_color(i):
    return C_ROCK_WARM if i % 4 == 1 else (C_ROCK_SHADE if i % 3 == 0 else C_ROCK_MID)


def _export_rock_part(root, name, max_tris=1500, max_draws=2):
    w2.export_w2_camp(root, name, max_tris=max_tris, max_draws=max_draws)


def _finish_rock(part, origin, parent):
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    return part.to_object(origin=g(*origin), parent=parent)


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("SinkCrustWall")
    rock = Part("CrustRock")

    for i, (cx, hw, dz, zo, y0, y1, _pi, snapped) in enumerate(_column_specs()):
        # Push columns slightly into ground (y0=0) or upper lip, keeping real daylight gap around y=3.1..4.7!
        rx = hw * 1.08
        rz = dz * 1.06
        tilt = ((hn(i, 1, 13) - 0.5) * 0.28, (hn(i, 2, 17) - 0.5) * 0.22)
        if snapped:
            # Flat/slightly angled hexagonal snap face facing player sightline
            tilt = ((hn(i, 3, 29) - 0.5) * 0.16, -0.22)
        # Ground upper floating teeth on side overlap so L35 sees 0 loose pieces
        if y0 > 0.0:
            # Bridge thin side buttress column behind edge so piece stays mechanically attached
            side_x = -0.34 if cx < 0.0 else 0.34
            _add_pencil(rock, cx + side_x * 1.15, zo * 0.5, 0.22, 0.22, 0.0, y0 + 0.35,
                        sides=6, yaw=0.4, side_col=C_ROCK_SHADE, cap_col=C_ROCK_LT)
        _add_pencil(rock, cx, zo, rx, rz, y0, y1, sides=6,
                    yaw=0.14 + (i % 3) * 0.18, top_tilt=tilt,
                    side_col=_paint_col_color(i), cap_col=C_ROCK_LT)

    # Secondary back-row slender filler pencils closing outer flanks cleanly while preserving central daylight crack
    for j, (bx, bw, bz, by1) in enumerate([
        (-4.00, 0.42, -0.42, 7.65),
        (-2.90, 0.45, -0.38, 7.50),
        (-1.95, 0.40, -0.40, 6.20),
        (2.18, 0.44, -0.40, 7.45),
        (3.15, 0.42, -0.38, 7.55),
        (4.02, 0.44, -0.42, 7.70),
    ]):
        _add_pencil(rock, bx, bz, bw, 0.34, 0.0, by1, sides=6, yaw=0.52 + j * 0.21,
                    side_col=C_ROCK_SHADE, cap_col=C_ROCK_MID)

    # Rubble pile at the foot beneath the crooked crack telling player "this wall is weak here!"
    for k, (rx, rz, sc) in enumerate([
        (-1.35, 0.72, 0.52), (-0.72, 0.85, 0.62), (-0.18, 0.96, 0.55),
        (0.42, 0.88, 0.58), (0.98, 0.76, 0.48), (-0.45, -0.82, 0.50),
        (0.32, -0.78, 0.46), (-1.95, 0.66, 0.38), (1.58, 0.68, 0.40),
    ]):
        _add_rubble_chunk(rock, rx, rz, 0.0, scale=sc, seed=k + 1)

    _finish_rock(rock, (0.0, 0.0, 0.0), root)
    _export_rock_part(root, "sink_crust_wall", max_tris=1500, max_draws=2)


def build_plates():
    """Seven separate basalt-pencil bundle nodes (`Plate_1..Plate_7`) split along column seams."""
    w2.setup_w2_slots()
    root = common.empty("SinkCrustWallPlates")
    groups = [[] for _ in range(7)]
    for spec in _column_specs():
        groups[spec[6]].append(spec)

    for idx, specs in enumerate(groups):
        p = Part(f"Plate_{idx + 1}")
        xs = [s[0] for s in specs]
        ys = [(s[4] + s[5]) * 0.5 for s in specs]
        zs = [s[3] for s in specs]
        px = sum(xs) / len(xs)
        py = sum(ys) / len(ys)
        pz = sum(zs) / len(zs)
        for j, (cx, hw, dz, zo, y0, y1, _pi, snapped) in enumerate(specs):
            # Inside each plate, make sure stacked upper tooth touches lower segment or uses solid pencil
            if y0 > 0.0:
                y0_eff = 0.0
            else:
                y0_eff = y0
            tilt = ((hn(idx, j, 19) - 0.5) * 0.24, -0.18 if snapped else (hn(idx, j, 23) - 0.5) * 0.20)
            _add_pencil(
                p, cx, zo, hw * 1.06, dz * 1.04, y0_eff, y1,
                sides=6, yaw=0.18 + (idx + j) * 0.22, top_tilt=tilt,
                side_col=_paint_col_color(idx + j), cap_col=C_ROCK_LT,
            )
            # Add a slim companion pencil behind so each tumbled bundle reads like real basalt columns
            if j == 0:
                _add_pencil(
                    p, cx + (0.28 if cx < 0 else -0.28), zo - 0.34,
                    hw * 0.68, dz * 0.68, 0.0, max(2.8, y1 - 0.85),
                    sides=6, yaw=0.65 + idx * 0.2,
                    side_col=C_ROCK_SHADE, cap_col=C_ROCK_MID,
                )
        _finish_rock(p, (px, py, pz), root)
    _export_rock_part(root, "sink_crust_wall_plates", max_tris=1500, max_draws=14)


def build_ring():
    """Ragged perimeter basalt-column collar framing the breached 10 x 8 m opening."""
    w2.setup_w2_slots()
    root = common.empty("SinkCrustWallRing")
    rock = Part("RingRock")

    # Left & right tall flanking upright column clusters framing the breach
    for sx in (-1.0, 1.0):
        for i in range(3):
            cx = sx * (5.15 + i * 0.62)
            cz = (hn(i, int(sx * 7), 11) - 0.5) * 0.55
            y_top = 8.45 + hn(i, int(sx * 5), 17) * 0.85
            _add_pencil(rock, cx, cz, 0.48 + (i % 2) * 0.14, 0.50, 0.0, y_top,
                        sides=6, yaw=0.15 + i * 0.25, side_col=_paint_col_color(i + (0 if sx < 0 else 2)), cap_col=C_ROCK_LT)
        # Inner snapped jagged stubs clinging to left/right breach edge
        for k, (dy, h) in enumerate([(0.0, 2.2), (0.0, 1.15)]):
            cx = sx * (4.45 + k * 0.35)
            _add_pencil(rock, cx, (k - 0.5) * 0.35, 0.42, 0.44, dy, h, sides=6, yaw=0.35,
                        side_col=C_ROCK_WARM, cap_col=C_ROCK_LT)

    # Bottom threshold snapped hexagonal column stumps
    for i in range(9):
        cx = -4.0 + i * 1.0
        cz = (hn(i, 3, 29) - 0.5) * 0.48
        h = 0.42 + hn(i, 4, 31) * 0.68
        _add_pencil(rock, cx, cz, 0.46 + hn(i, 5, 37) * 0.18, 0.46, 0.0, h,
                    sides=6, yaw=i * 0.31, side_col=_paint_col_color(i), cap_col=C_ROCK_LT)

    # Top lintel columns with hanging broken ends framing top of opening
    for i in range(11):
        cx = -5.0 + i * 1.0
        cz = (hn(i, 6, 41) - 0.5) * 0.45
        y_bot = 7.25 - hn(i, 7, 43) * 0.95
        y_top = 8.85 + hn(i, 8, 47) * 0.55
        _add_pencil(rock, cx, cz, 0.56 + hn(i, 9, 53) * 0.16, 0.54, y_bot, y_top,
                    sides=6, yaw=0.22 + i * 0.19, side_col=_paint_col_color(i + 1), cap_col=C_ROCK_LT)

    _finish_rock(rock, (0.0, 0.0, 0.0), root)
    _export_rock_part(root, "sink_crust_wall_ring", max_tris=1500, max_draws=2)


if __name__ == "__main__":
    build_whole()
    build_plates()
    build_ring()
