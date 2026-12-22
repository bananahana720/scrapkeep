"""Story prop #5: round holes as parts (400..1,500 tris each)

Four real-size samples, each with ONE CLEAN 6 cm (r = 0.030 m) cylindrical through-hole
bored cleanly front-to-back so real sunlight or lamp light falls straight through:
  - `hole_board.glb`  — weathered timber plank section (0.44 x 0.28 x 0.036 m) with nail pins
  - `hole_tin.glb`    — corrugated tin sheet (0.40 x 0.34 x 0.008 m) with bright punched rim
  - `hole_canvas.glb` — stitched canvas swatch (0.42 x 0.36 x 0.007 m) with brass corner grommets
  - `hole_brick.glb`  — kiln-fired clay brick (0.28 x 0.14 x 0.075 m) with clean soft-punched bore

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/story/round_holes.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _story_common as sc  # noqa: E402

HOLE_R = 0.030  # EXACT 6 cm diameter clean round hole!
TEX_OAK = os.path.join(sc.TEX_DIR, "oak_wood.png")
TEX_TIN = os.path.join(sc.TEX_DIR, "tin_enamel.png")
TEX_CANVAS = os.path.join(sc.TEX_DIR, "story_canvas.png")
TEX_BRICK = os.path.join(sc.TEX_DIR, "story_brick.png")


def build_board():
    sc.reset()
    root = sc.make_root("hole_board")
    b = sc.Builder("hole_board_body", (0.0, 0.0, 0.0))
    b.plate_with_round_hole("wood_board", 0.44, 0.28, 0.036, hole_r=HOLE_R, hole_xy=(0.04, 0.02),
                            segs=40, wave_fn=lambda x, y: 0.002 * math.sin(y * 28.0), rim_slot="oak_dark",
                            rings=2, uv_scale=2.4)
    # Small corner nail heads on ends
    for sx in (-0.19, 0.19):
        for sy in (-0.10, 0.10):
            b.cyl("cast_iron", (sx, sy, 0.016), (sx, sy, 0.023), 0.006, 0.006, segs=8)
    b.to_object(parent=root, image_map={"wood_board": TEX_OAK, "oak_dark": TEX_OAK}, uv_scale=2.4)
    print(f"BUDGET hole_board near={sc.tri_count(root)} (400..1500)")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "hole_board.glb"))


def build_tin():
    sc.reset()
    root = sc.make_root("hole_tin")
    b = sc.Builder("hole_tin_body", (0.0, 0.0, 0.0))
    b.corrugated_sheet_with_hole("tin_enamel", 0.40, 0.34, 0.008, hole_r=HOLE_R, hole_xy=(-0.03, 0.02),
                                 amp=0.0065, freq=52.0, nx=18, ny=12, rim_slot="tin_bare", uv_scale=2.6)
    # Rolled steel hem strips along top & bottom edge
    b.cyl("tin_bare", (-0.20, 0.17, 0.0), (0.20, 0.17, 0.0), 0.010, 0.010, segs=8)
    b.cyl("tin_bare", (-0.20, -0.17, 0.0), (0.20, -0.17, 0.0), 0.010, 0.010, segs=8)
    b.to_object(parent=root, image_map={"tin_enamel": TEX_TIN}, uv_scale=2.6)
    print(f"BUDGET hole_tin near={sc.tri_count(root)} (400..1500)")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "hole_tin.glb"))


def build_canvas():
    sc.reset()
    root = sc.make_root("hole_canvas")
    b = sc.Builder("hole_canvas_body", (0.0, 0.0, 0.0))
    b.plate_with_round_hole("canvas_cloth", 0.42, 0.36, 0.007, hole_r=HOLE_R, hole_xy=(0.02, -0.02),
                            segs=32, wave_fn=lambda x, y: -0.012 * (1.0 - (x / 0.21) ** 2) * (1.0 - (y / 0.18) ** 2),
                            rim_slot="twine_string", rings=3, uv_scale=2.6)
    # Brass corner grommet rings
    for sx in (-0.18, 0.18):
        for sy in (-0.15, 0.15):
            b.cyl("brass_aged", (sx, sy, -0.006), (sx, sy, 0.007), 0.012, 0.012, segs=12)
    b.to_object(parent=root, image_map={"canvas_cloth": TEX_CANVAS}, uv_scale=2.6)
    print(f"BUDGET hole_canvas near={sc.tri_count(root)} (400..1500)")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "hole_canvas.glb"))


def build_brick():
    sc.reset()
    root = sc.make_root("hole_brick")
    b = sc.Builder("hole_brick_body", (0.0, 0.0, 0.0))
    b.plate_with_round_hole("clay_brick", 0.28, 0.14, 0.076, hole_r=HOLE_R, hole_xy=(0.0, 0.0),
                            segs=32, wave_fn=lambda x, y: 0.0018 * math.sin(x * 38.0 + y * 24.0),
                            rim_slot="clay_brick", rings=2, uv_scale=3.8)
    # Smooth continuous raised clay rim lip from punching while still soft
    lip_pts = [(math.cos(k * math.tau / 24.0) * 0.0335, math.sin(k * math.tau / 24.0) * 0.0335, 0.0385) for k in range(24)]
    b.swept_tube("clay_brick", lip_pts, radius=0.0042, segs=6, closed=True)
    b.to_object(parent=root, image_map={"clay_brick": TEX_BRICK}, uv_scale=3.8)
    print(f"BUDGET hole_brick near={sc.tri_count(root)} (400..1500)")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "hole_brick.glb"))


if __name__ == "__main__":
    build_board()
    build_tin()
    build_canvas()
    build_brick()
