"""World 1 Flume barge yard breakable stores:
  - yard_crate.glb        (2.2 x 2.0 x 2.2 m, <= 500 T, 2 D: timber + mooring_rope)
  - yard_crate_broken.glb (<= 0.48 m high, <= 500 T, 1 D: timber)
  - yard_drum.glb         (1.7 x 2.3 x 1.7 m, <= 500 T, 2 D: sluice_iron + signal_orange)
  - yard_drum_broken.glb  (<= 0.48 m high, <= 500 T, 1 D: sluice_iron)
  - yard_drum_chunks.glb   (Hull <= 0.48 m high once open, Lid and Strip fly, <= 700 T, 3 D: sluice_iron)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/yard_stores.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
import _yard_common as yc  # noqa: E402
from _yard_common import Part, cbox, g, gcyl  # noqa: E402
import common  # noqa: E402

C_WARN = (0.94, 0.46, 0.14)
C_TAR = (0.09, 0.08, 0.08)


def build_crate():
    yc.setup_yard_slots()
    root = common.empty("yard_crate")
    p = Part("Crate")
    # Slatted timber crate 2.2 x 2.0 x 2.2 m seated on y=0.0, corner posts painted warm signal orange at tips ("smash me!")
    cbox(p, "timber", (2.06, 0.18, 2.06), (0.0, 0.09, 0.0), fl.C_TIMBER_WET, ch=0.0)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cbox(p, "timber", (0.24, 1.98, 0.24), (sx * 0.96, 0.99, sz * 0.96), fl.C_TIMBER_MID, ch=0.0)
            # Painted orange corner bump cap near top
            cbox(p, "timber", (0.28, 0.34, 0.28), (sx * 0.96, 1.81, sz * 0.96), C_WARN, ch=0.0)
    # Horizontal side slats with open gaps so player sees rope coiled inside (offset length avoids coplanar corner weld!)
    for sy in (0.42, 0.96, 1.50):
        col = C_WARN if sy == 0.96 else fl.C_TIMBER_DRY
        for sz in (-1, 1):
            cbox(p, "timber", (2.18, 0.34, 0.10), (0.0, sy, sz * 1.04), col, ch=0.0)
        for sx in (-1, 1):
            cbox(p, "timber", (0.10, 0.34, 1.94), (sx * 1.04, sy, 0.0), col, ch=0.0)
    # Pale coiled mooring rope mound seated firmly on crate floor (y=0.18) inside open slats
    yc.rope_helix_uv(p, "mooring_rope", (0.0, 0.0, 0.0), radius=0.58, y_start=0.32, y_end=1.64, turns=2.6, rope_r=0.20, segs_loop=8, segs_tube=5, color=yc.C_ROPE_LT)
    yc.seat_on_ground(p, 0.0)
    yc.finish_yard(p, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=True)
    yc.export_yard(root, "yard_crate", max_tris=500, max_draws=3)


def build_crate_broken():
    yc.setup_yard_slots()
    root = common.empty("yard_crate_broken")
    p = Part("CrateBroken")
    # Flat scattered plank splinters & corner chunks <= 0.45 m high, 1 draw (`timber`)
    cbox(p, "timber", (1.65, 0.12, 1.48), (0.0, 0.06, 0.0), fl.C_TIMBER_WET, ch=0.0)
    planks = [
        (0.55, 0.14, 0.92, 1.85, 0.09, 0.30, (0.04, 0.05, 0.32), fl.C_TIMBER_MID),
        (-0.88, 0.13, 0.65, 1.65, 0.09, 0.28, (-0.04, -0.04, -0.58), C_WARN),
        (0.18, 0.13, -1.05, 1.48, 0.09, 0.26, (0.03, 0.04, 1.15), fl.C_TIMBER_DRY),
        (-1.12, 0.15, -0.45, 0.95, 0.09, 0.26, (-0.05, 0.05, 0.72), fl.C_TIMBER_MID),
        (1.08, 0.12, -0.78, 1.24, 0.09, 0.28, (0.03, -0.04, -0.42), C_WARN),
        (-0.18, 0.18, 0.22, 0.88, 0.14, 0.16, (0.0, 0.04, 0.42), fl.C_TIMBER_WET),
    ]
    for px, py, pz, sx, sy, sz, rot, col in planks:
        cbox(p, "timber", (sx, sy, sz), (px, py, pz), col, rot=rot, ch=0.0)
    yc.seat_on_ground(p, 0.0)
    yc.finish_yard(p, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)
    yc.export_yard(root, "yard_crate_broken", max_tris=500, max_draws=1)


def build_drum():
    yc.setup_yard_slots()
    root = common.empty("yard_drum")
    p = Part("Drum")
    # Stout steel tar drum (diameter 1.70 m, height 2.30 m)
    gcyl(p, "sluice_iron", 0.78, 0.78, 2.28, (0.0, 1.14, 0.0), fl.C_IRON_DK, segs=16)
    # Three rolling chime ribs protruding cleanly to radius 0.85 m (width 1.70 exact!)
    for ry in (0.12, 0.86, 1.44, 2.18):
        gcyl(p, "sluice_iron", 0.85, 0.85, 0.14, (0.0, ry, 0.0), C_TAR if ry == 2.18 else fl.C_RUST, segs=16)
    # Vivid signal-orange middle hazard band ("smash me" readability at 30-60 m!)
    gcyl(p, "signal_orange", 0.805, 0.805, 0.56, (0.0, 1.15, 0.0), (1.0, 0.94, 0.88), segs=16)
    # Top bung caps & black tar drip skirt down one side
    gcyl(p, "sluice_iron", 0.14, 0.14, 0.08, (0.34, 2.28, 0.22), fl.C_IRON_BRIGHT, segs=8)
    gcyl(p, "sluice_iron", 0.10, 0.10, 0.07, (-0.36, 2.28, -0.18), C_TAR, segs=8)
    yc.seat_on_ground(p, 0.0)
    yc.finish_yard(p, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)
    yc.export_yard(root, "yard_drum", max_tris=500, max_draws=2)


def build_drum_broken():
    yc.setup_yard_slots()
    root = common.empty("yard_drum_broken")
    p = Part("DrumBroken")
    # Crushed flat steel drum resting under 0.45 m + black glossy tar spill puddle skirt
    gcyl(p, "sluice_iron", 1.55, 1.48, 0.08, (0.0, 0.04, 0.0), C_TAR, segs=14)
    gcyl(p, "sluice_iron", 0.86, 0.72, 0.28, (-0.12, 0.18, 0.08), fl.C_IRON_DK, segs=12, rot=(0.05, 0.04, 0.35))
    cbox(p, "sluice_iron", (1.28, 0.20, 0.96), (0.18, 0.22, -0.10), fl.C_RUST, rot=(0.06, -0.05, -0.45), ch=0.02)
    yc.seat_on_ground(p, 0.0)
    yc.finish_yard(p, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)
    yc.export_yard(root, "yard_drum_broken", max_tris=500, max_draws=1)


C_SOOT = (0.05, 0.045, 0.045)


def _sheet(p, grid, shade):
    """A strip of wall as one skin: `grid` is rows of Godot points, `shade(row, column)` its colour."""
    verts = [[p.bm.verts.new(g(*pt)) for pt in row] for row in grid]
    for r in range(len(grid) - 1):
        for c in range(len(grid[r]) - 1):
            face = p.bm.faces.new((verts[r][c], verts[r][c + 1], verts[r + 1][c + 1], verts[r + 1][c]))
            p.paint([face], "sluice_iron", shade(r, c))


def _wall_shade(row, rows):
    # Foot to rim: soot where the fire sat, the orange band in the middle, rust above it.
    along = row / float(rows)
    if along < 0.38:
        return C_SOOT
    if along < 0.62:
        return (0.62, 0.27, 0.09)
    return fl.C_RUST if along < 0.86 else C_TAR


def build_drum_chunks():
    """What a fuel drum leaves when it goes off: the wall splits at its seam and opens out, the lid and one torn strip fly."""
    yc.setup_yard_slots()
    root = common.empty("yard_drum_chunks")
    hull = Part("Hull")
    gcyl(hull, "sluice_iron", 0.85, 0.80, 0.12, (0.0, 0.06, 0.0), C_SOOT, segs=16)
    # The seam faces +Z. No two petals are the same length, and the gap where the strip tore out stays open.
    for middle, wide, reach, rise in ((52, 62, 1.0, 0.40), (118, 58, 0.72, 0.44), (196, 78, 0.92, 0.36), (300, 56, 0.60, 0.42)):
        a = math.radians(middle)
        out, side = (math.sin(a), math.cos(a)), (math.cos(a), -math.sin(a))
        half = 0.78 * math.radians(wide) * 0.5
        grid = []
        rows = 8
        for r in range(rows + 1):
            t = r / float(rows)
            far = 0.76 + 1.9 * reach * t
            up = 0.06 + rise * math.sin(math.pi * min(1.0, t * 1.12)) * (1.0 - 0.35 * t)
            row = []
            for c in range(5):
                u = c / 4.0 * 2.0 - 1.0
                # Torn edges wander, and the free end still keeps some of the drum's curl.
                torn = 1.0 + 0.10 * math.sin(r * 2.3 + middle + 3.0 * u)
                curl = 0.12 * t * u * u
                x = out[0] * (far - (0.16 * abs(u) + 0.10 * math.sin(c * 2.1 + middle)) * t) + side[0] * half * u * torn
                z = out[1] * (far - (0.16 * abs(u) + 0.10 * math.sin(c * 2.1 + middle)) * t) + side[1] * half * u * torn
                row.append((x, min(0.46, max(0.03, up + curl)), z))
            grid.append(row)
        _sheet(hull, grid, lambda r, c: _wall_shade(r, rows))
    yc.finish_yard(hull, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)

    lid = Part("Lid")
    # Blown from below, so it domes. The rolled rim stays round and the bung is still in.
    gcyl(lid, "sluice_iron", 0.80, 0.42, 0.16, (0.0, 2.27, 0.0), fl.C_IRON_DK, segs=16)
    gcyl(lid, "sluice_iron", 0.86, 0.86, 0.13, (0.0, 2.17, 0.0), C_TAR, segs=16)
    gcyl(lid, "sluice_iron", 0.14, 0.14, 0.10, (0.30, 2.38, 0.18), fl.C_IRON_BRIGHT, segs=8)
    yc.finish_yard(lid, (0.0, 2.2, 0.0), parent=root, weather=False, route_grain=False)

    strip = Part("Strip")
    # One torn piece of wall, still bent to the drum.
    grid = []
    for r in range(7):
        row = []
        for c in range(4):
            a = math.radians(222 + c * 13 + 4.0 * math.sin(r * 1.9 + c))
            row.append((0.80 * math.sin(a), 0.30 + r * 0.26 + 0.05 * math.sin(c * 2.7 + r), 0.80 * math.cos(a)))
        grid.append(row)
    _sheet(strip, grid, lambda r, c: _wall_shade(r + 1, 8))
    yc.finish_yard(strip, (-0.72, 1.1, -0.30), parent=root, weather=False, route_grain=False)
    yc.export_yard(root, "yard_drum_chunks", max_tris=700, max_draws=3)


if __name__ == "__main__":
    build_crate()
    build_crate_broken()
    build_drum()
    build_drum_broken()
    build_drum_chunks()
