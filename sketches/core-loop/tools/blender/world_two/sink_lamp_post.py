"""World 2 Sinkhole piece #3: sink_lamp_post.glb, sink_lamp_post_false.glb, sink_lamp_post_stump.glb.

4.0 m tall crew lamp posts you can tell apart from 40 m once you know:
  - True  (`sink_lamp_post.glb`)       : straight timber post, proper curved iron hook arm,
                                         hanging vertical caged cap lamp, `Lamp` glass node.
  - False (`sink_lamp_post_false.glb`) : visibly leaning (~12 deg), crooked bare arm (no hook loop),
                                         skewed oversized lantern silhouette, `Lamp` glass node.
  - Stump (`sink_lamp_post_stump.glb`) : bent snapped stump (~1.6 m) + fallen dead shaft on ground y=0.

Origin: ground center (0, 0, 0).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/sink_lamp_post.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gcyl, gbeam, rod_g  # noqa: E402
import common  # noqa: E402


def build_true():
    w2.setup_w2_slots()
    root = common.empty("SinkLampPost")
    base = Part("Base")

    # Stout square ground base shoe + straight 4.0 m squared timber post
    cbox(base, "steel", (0.78, 0.22, 0.78), (0.0, 0.11, 0.0), w2.C_IRON_LT, ch=0.02)
    cbox(base, "timber", (0.34, 3.84, 0.34), (0.0, 2.08, 0.0), w2.C_TIMBER_DK, ch=0.02)
    # Brighter edge collar straps + painted safety yellow upper marker band
    for by in (1.45, 2.75, 3.82):
        cbox(base, "steel", (0.42, 0.16, 0.42), (0.0, by, 0.0), w2.C_IRON_LT, ch=0.015)
    cbox(base, "steel", (0.40, 0.36, 0.40), (0.0, 3.30, 0.0), w2.C_SAFETY_YELLOW, ch=0.015)

    # Proper straight-out horizontal iron arm + angled brace + vertical iron hook hanger
    gbeam(base, "steel", (0.0, 3.82, 0.0), (0.0, 3.82, 1.12), 0.11, w2.C_IRON_LT)
    gbeam(base, "steel", (0.0, 3.05, 0.16), (0.0, 3.80, 0.72), 0.08, w2.C_IRON_DK)
    # Hook drop & round cap-lamp reflector hood
    rod_g(base, "steel", (0.0, 3.82, 1.04), (0.0, 3.34, 1.04), 0.045, segs=6, color=w2.C_IRON_LT)
    gcyl(base, "steel", 0.36, 0.18, 0.18, (0.0, 3.28, 1.04), w2.C_IRON_LT, segs=12)
    # Thin bottom guard ring anchoring around glass
    gcyl(base, "steel", 0.24, 0.24, 0.07, (0.0, 2.86, 1.04), w2.C_IRON_DK, segs=10)
    for k in range(3):
        ang = 2.0 * math.pi * k / 3.0
        rod_g(base, "steel",
              (math.cos(ang) * 0.23, 3.22, 1.04 + math.sin(ang) * 0.23),
              (math.cos(ang) * 0.22, 2.86, 1.04 + math.sin(ang) * 0.22),
              0.025, segs=6, color=w2.C_IRON_LT)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=2.8)

    # Separate `Lamp` node so game code can extinguish it cleanly
    lamp = Part("Lamp")
    gcyl(lamp, "lamp", 0.19, 0.19, 0.36, (0.0, 3.05, 1.04), w2.C_SAFETY_YELLOW, segs=10)
    w2.finish_pivot(lamp, (0.0, 3.05, 1.04), parent=root, weather=False)

    w2.export_w2_camp(root, "sink_lamp_post", max_tris=2000, max_draws=3)


def build_false():
    """Leaning ~12 deg post, crooked arm without proper hook, odd tall faceted glass (`Lamp` node)."""
    w2.setup_w2_slots()
    root = common.empty("SinkLampPostFalse")
    base = Part("Base")

    cbox(base, "steel", (0.78, 0.22, 0.78), (0.0, 0.11, 0.0), w2.C_RUST, ch=0.02)
    # Visibly leaning squared post (top shifted ~0.82 m to +X -> unmistakably wrong at 40 m!)
    gbeam(base, "timber", (0.0, 0.16, 0.0), (0.82, 3.92, 0.18), 0.34, w2.C_TIMBER_DK)
    cbox(base, "steel", (0.42, 0.16, 0.42), (0.34, 1.65, 0.07), w2.C_RUST, ch=0.015)
    cbox(base, "steel", (0.42, 0.16, 0.42), (0.64, 3.05, 0.14), w2.C_IRON_DK, ch=0.015)
    # Crooked upward-bent stub arm (NO vertical hook loop!)
    gbeam(base, "steel", (0.78, 3.82, 0.18), (1.16, 4.18, 0.88), 0.10, w2.C_RUST)
    # Skewed collar ring sitting straight on crooked tip
    cbox(base, "steel", (0.44, 0.14, 0.44), (1.16, 4.14, 0.88), w2.C_SCORCH, ch=0.015)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=2.0)

    # Wrong glass shape: oversized slanted 4-sided diamond prism lamp (reads wrong next to round true lamps!)
    lamp = Part("Lamp")
    gcyl(lamp, "lamp", 0.28, 0.10, 0.78, (1.22, 3.74, 0.92), w2.C_SAFETY_YELLOW, segs=4, rot=(0.24, -0.18, 0.0))
    w2.finish_pivot(lamp, (1.22, 3.74, 0.92), parent=root, weather=False)

    w2.export_w2_camp(root, "sink_lamp_post_false", max_tris=2000, max_draws=3)


def build_stump():
    w2.setup_w2_slots()
    root = common.empty("SinkLampPostStump")
    timber = Part("Timber")
    steel = Part("Steel")

    cbox(steel, "steel", (0.78, 0.22, 0.78), (0.0, 0.11, 0.0), w2.C_IRON_LT, ch=0.02)
    # Bent snapped lower post leaning sharply at ground
    gbeam(timber, "timber", (0.0, 0.18, 0.0), (0.42, 1.58, 0.26), 0.34, w2.C_TIMBER_DK)
    # Fallen upper shaft lying flat on ground y=0 beside base
    cbox(timber, "timber", (2.35, 0.32, 0.32), (1.42, 0.16, 0.42), w2.C_TIMBER_DK, ch=0.02, rot=(0.0, 0.0, 0.22))
    # Broken dark reflector dome resting on ground at end of fallen shaft
    gcyl(steel, "steel", 0.34, 0.16, 0.18, (2.55, 0.18, 0.68), w2.C_SCORCH, segs=10)

    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.3)
    w2.export_w2_camp(root, "sink_lamp_post_stump", max_tris=1200, max_draws=2)


if __name__ == "__main__":
    build_true()
    build_false()
    build_stump()
