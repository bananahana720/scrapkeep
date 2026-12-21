"""Powerhouse roof skylight glass panel family (4 x 0.3 x 4 m).

Nine panels tile the 12 x 12 m skylight opening above the turbine hall.
- ph_roof_glass.glb (prop, 2 draws: teal_paint + window_glass):
  Riveted teal steel skylight curb frame (4 x 0.3 x 4 m), central cross glazing rafters,
  corner gussets, putty gasket channels, and thick 4 cm wired glass sheet.
- ph_roof_glass_broken.glb (prop, 2 draws: teal_paint + window_glass):
  Same curb frame remaining in the roof slab with the central rafter snapped/bent DOWNWARD
  (-Y, the way a dropping ball goes) and jagged glass teeth clinging to the perimeter putty.
- ph_roof_glass_shards.glb (chunk, 6 draws: Shard_01..Shard_06):
  6 distinct angular thick wired-glass shards matching slice-powerhouse.md ("6 shards").

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/ph_roof_glass.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _ph_common as ph  # noqa: E402
from _ph_common import Part, cbox, gbox, gbeam, mix3  # noqa: E402
import common  # noqa: E402

W = 4.0
H = 0.30
D = 4.0
RIM = 0.22
GLASS_T = 0.04


def rust_curb(col, gx, gy, gz, nx, ny, nz):
    # Corner grime and rust collecting in low glazing curb gasket
    if abs(gx) > 1.5 and abs(gz) > 1.5:
        col = mix3(col, ph.C_RUST, 0.45)
    elif gy < 0.08:
        col = mix3(col, ph.C_RUST_DK, 0.25)
    return col


def _curb(frame):
    for sx in (-1.0, 1.0):
        cbox(frame, "teal_paint", (RIM, H, D), (sx * (W * 0.5 - RIM * 0.5), H * 0.5, 0.0), ph.C_TEAL, ch=0.02)
    for sz in (-1.0, 1.0):
        cbox(frame, "teal_paint", (W - 2 * RIM, H, RIM), (0.0, H * 0.5, sz * (D * 0.5 - RIM * 0.5)), ph.C_TEAL, ch=0.02)
    # Bolted corner gusset plates
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            gbox(frame, "teal_paint", (0.42, 0.04, 0.42), (sx * (W * 0.5 - 0.34), H - 0.01, sz * (D * 0.5 - 0.34)), ph.C_TEAL_DK)


def build_whole():
    ph.setup_slots()
    root = common.empty("RoofGlass")
    frame = Part("RoofGlassFrame")
    glass = Part("RoofGlassPane")

    _curb(frame)
    # Cross glazing rafters with putty fillet ledges
    cbox(frame, "teal_paint", (0.11, H * 0.72, D - 2 * RIM), (0.0, H * 0.45, 0.0), ph.C_TEAL_DK, ch=0.01)
    cbox(frame, "teal_paint", (W - 2 * RIM, H * 0.72, 0.11), (0.0, H * 0.45, 0.0), ph.C_TEAL_DK, ch=0.01)
    # Thick wired skylight glass spanning all four quadrants
    inner = W * 0.5 - RIM + 0.02
    for qx in (-1, 1):
        for qz in (-1, 1):
            gbox(glass, "window_glass", (inner - 0.04, GLASS_T, inner - 0.04),
                 (qx * (inner * 0.5 + 0.03), H * 0.62, qz * (inner * 0.5 + 0.03)), ph.C_GLASS)

    ph.paint_height_weather(frame, tide=0.0, stain_fn=rust_curb)
    ph.finish_part(frame, parent=root)
    ph.finish_part(glass, parent=root)
    ph.check_and_export(root, "ph_roof_glass", max_tris=2000, max_draws=2)


def build_broken():
    ph.setup_slots()
    root = common.empty("RoofGlassBroken")
    frame = Part("RoofGlassBrokenFrame")
    glass = Part("RoofGlassBrokenTeeth")

    _curb(frame)
    # Central rafters snapped downward (-Y) where the ball slammed through!
    gbeam(frame, "teal_paint", (-W * 0.5 + RIM, H * 0.45, 0.0), (-0.28, -0.58, 0.06), 0.10, ph.C_TEAL_DK, h=0.18)
    gbeam(frame, "teal_paint", (W * 0.5 - RIM, H * 0.45, 0.0), (0.34, -0.46, -0.05), 0.10, ph.C_TEAL_DK, h=0.18)
    gbeam(frame, "teal_paint", (0.0, H * 0.45, -D * 0.5 + RIM), (-0.04, -0.52, -0.32), 0.10, ph.C_TEAL_DK, h=0.18)
    gbeam(frame, "teal_paint", (0.0, H * 0.45, D * 0.5 - RIM), (0.05, -0.40, 0.36), 0.10, ph.C_TEAL_DK, h=0.18)

    # Jagged triangular glass teeth clinging to the four curb edges
    e = W * 0.5 - RIM
    teeth = [
        [(-e, -e), (-e + 0.9, -e), (-e + 0.35, -e + 0.62), (-e, -e + 0.78)],
        [(e, -e), (e, -e + 0.82), (e - 0.55, -e + 0.48), (e - 0.88, -e)],
        [(e, e), (e - 0.74, e), (e - 0.42, e - 0.65), (e, e - 0.56)],
        [(-e, e), (-e, e - 0.90), (-e + 0.62, e - 0.52), (-e + 0.82, e)],
    ]
    m = common.mtx(ph.g(0, H * 0.62, 0), (0, 0, 0))
    for pts in teeth:
        glass.prism("window_glass", pts, GLASS_T, matrix=m, color=ph.C_GLASS_EDGE, side_slot="window_glass", side_color=ph.C_GLASS)

    ph.paint_height_weather(frame, tide=0.0, stain_fn=rust_curb)
    ph.finish_part(frame, parent=root)
    ph.finish_part(glass, parent=root)
    ph.check_and_export(root, "ph_roof_glass_broken", max_tris=2000, max_draws=2)


def build_shards():
    """6 distinct angular thick wired-glass shards (one named node each)."""
    ph.setup_slots()
    root = common.empty("RoofGlassShards")
    polys = [
        [(-0.55, -0.35), (0.48, -0.42), (0.62, 0.25), (-0.18, 0.52)],
        [(-0.48, -0.45), (0.65, -0.18), (0.20, 0.55), (-0.52, 0.18)],
        [(-0.62, -0.22), (0.35, -0.58), (0.58, 0.32), (-0.28, 0.42)],
        [(-0.42, -0.52), (0.52, -0.32), (0.42, 0.48), (-0.58, 0.22)],
        [(-0.58, -0.32), (0.28, -0.50), (0.66, 0.12), (-0.08, 0.56)],
        [(-0.45, -0.38), (0.60, -0.35), (0.32, 0.52), (-0.52, 0.36)],
    ]
    for i, pts in enumerate(polys):
        p = Part(f"Shard_{i + 1:02d}")
        p.prism("window_glass", pts, GLASS_T, matrix=common.mtx(ph.g(0, 0, 0), (0, 0, 0)),
                color=ph.C_GLASS, side_slot="window_glass", side_color=ph.C_GLASS_EDGE)
        obj = ph.finish_part(p, origin_g=(0, 0, 0), parent=root)
        gx = (i % 3 - 1.0) * 1.6
        gz = (i // 3 - 0.5) * 1.6
        obj.location = ph.g(gx, 0.04, gz)
    ph.check_and_export(root, "ph_roof_glass_shards", max_tris=6000, max_draws=23)


if __name__ == "__main__":
    build_whole()
    build_broken()
    build_shards()
