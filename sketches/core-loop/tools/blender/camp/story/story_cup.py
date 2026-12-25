"""Story prop #2: story_cup.glb (400..1,500 tris)

Real-size enamel mug (~10 cm dia x 11 cm tall), origin at bottom center (0, 0, 0):
  - Cream enamel body with slight taper, thick rolled dark iron rim
  - Small enamel chip on rim showing bare dark steel underneath
  - Sturdy ergonomic D-handle riveted smoothly to side (+X)
  - Separate node `tea`: thin glossy meniscus surface sitting slightly below rim so it
    can tremble independently without moving the mug!

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/story/story_cup.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _story_common as sc  # noqa: E402


def build():
    sc.reset()
    root = sc.make_root("story_cup")
    b = sc.Builder("cup_body", (0.0, 0.0, 0.0))

    # Hollow lathe profile: outer wall -> smooth rolled rim -> inner wall -> floor (36 segs, zero jagged lip!)
    prof = [
        (0.001, 0.000),
        (0.044, 0.000),
        (0.047, 0.006),
        (0.048, 0.048),
        (0.0495, 0.098),
        (0.0465, 0.104),
        (0.044, 0.050),
        (0.041, 0.009),
        (0.001, 0.008),
    ]
    b.lathe("enamel_cream", prof, segs=28, smooth=True, close_caps=False)
    # Smooth 28-segment rolled dark rim band seated cleanly over the upper lip (zero scallop!)
    import math as _m
    rim_pts = [(_m.cos(k * _m.tau / 28.0) * 0.0485, 0.1055, _m.sin(k * _m.tau / 28.0) * 0.0485) for k in range(28)]
    b.swept_tube("enamel_rim", rim_pts, radius=0.0046, segs=8, closed=True)
    # Flush subtle enamel chip on outer front rim (reveals bare steel without sticking out like a brick!)
    b.cyl("tin_bare", (-0.018, 0.1055, 0.0462), (-0.014, 0.1055, 0.0478), 0.0048, 0.0048, segs=8)
    # Smooth 11-point semicircular D-handle on +X side (ZERO twisted/pinched bottom bend!)
    handle_pts = []
    for i in range(11):
        t = i / 10.0
        ang = -math.pi * 0.48 + t * math.pi * 0.96
        hx = 0.044 + math.cos(ang) * 0.036
        hy = 0.056 + math.sin(ang) * 0.034
        handle_pts.append((hx, hy, 0.0))
    b.swept_tube("enamel_cream", handle_pts, radius=0.0068, segs=8)
    b.to_object(parent=root)

    # Separate node `tea`: glossy liquid meniscus sitting at y = 0.076 m (about 2/3 full)!
    tb = sc.Builder("tea", (0.0, 0.076, 0.0))
    tb.cyl("tea_liquid", (0.0, 0.073, 0.0), (0.0, 0.076, 0.0), 0.0435, 0.0438, segs=20, smooth=True)
    tb.to_object(parent=root)

    print(f"BUDGET story_cup near={sc.tri_count(root)} (400..1500)")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "story_cup.glb"), moving=("tea",))


if __name__ == "__main__":
    build()
