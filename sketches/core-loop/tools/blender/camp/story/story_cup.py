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

    # Hollow lathe profile: outer wall -> thick rolled rim -> inner wall -> floor!
    prof = [
        (0.001, 0.000),
        (0.044, 0.000),
        (0.047, 0.006),
        (0.048, 0.048),
        (0.050, 0.098),
        (0.054, 0.105),
        (0.052, 0.111),
        (0.047, 0.111),
        (0.045, 0.104),
        (0.044, 0.050),
        (0.041, 0.009),
        (0.001, 0.008),
    ]
    b.lathe("enamel_cream", prof, segs=24, smooth=True, close_caps=False)
    # Dark rolled rim band ring over lip (closed torus via swept_tube so winding is strictly outward!)
    import math as _m
    rim_pts = [(_m.cos(k * _m.tau / 28.0) * 0.0495, 0.1085, _m.sin(k * _m.tau / 28.0) * 0.0495) for k in range(28)]
    b.swept_tube("enamel_rim", rim_pts, radius=0.0052, segs=8, closed=True)
    # Tiny enamel chip patch on front-left rim revealing dark steel
    b.box("tin_bare", (0.014, 0.011, 0.008), (-0.022, 0.103, 0.046), rot_g=(0.0, 0.45, 0.0))
    # Sturdy D-handle on +X side
    b.swept_tube("enamel_cream", [
        (0.046, 0.088, 0.0), (0.072, 0.088, 0.0), (0.082, 0.070, 0.0),
        (0.080, 0.036, 0.0), (0.068, 0.022, 0.0), (0.045, 0.024, 0.0),
    ], radius=0.0075, segs=8)
    b.to_object(parent=root)

    # Separate node `tea`: glossy liquid meniscus sitting at y = 0.076 m (about 2/3 full)!
    tb = sc.Builder("tea", (0.0, 0.076, 0.0))
    tb.cyl("tea_liquid", (0.0, 0.073, 0.0), (0.0, 0.076, 0.0), 0.0435, 0.0438, segs=24, smooth=True)
    tb.to_object(parent=root)

    print(f"BUDGET story_cup near={sc.tri_count(root)} (400..1500)")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "story_cup.glb"))


if __name__ == "__main__":
    build()
