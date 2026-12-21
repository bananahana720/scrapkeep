"""World 2 Pit breakable #6: Sump Pump Housing & Knock-Out Plug (3.0 x 3.0 x 3.0 m).

Exports (assets/models/world_two/):
  - pit_pump_housing.glb        (Base steel+timber + Plug node steel = 3 draws; 1.6 m round iron plug)
  - pit_pump_housing_broken.glb (steel + timber = 2 draws; gaping mouth + knocked-out plug lying in front)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/pit_pump_housing.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gcyl, ring_g, rod_g  # noqa: E402
import common  # noqa: E402

PLUG_CENTER = (0.0, 1.52, 1.40)


def _add_housing_body(part, open_mouth=False):
    # Low square-timber crib pad grounded flat on y=0.0
    for sx in (-1.05, 0.0, 1.05):
        cbox(part, "timber", (0.48, 0.34, 2.92), (sx, 0.17, 0.0), w2.C_TIMBER_DK, ch=0.03)
    # Heavy cast-iron sump pump housing box (2.75 x 2.30 x 2.65 m)
    cbox(part, "steel", (2.74, 2.28, 2.48), (0.0, 1.48, -0.06), w2.C_IRON_DK, ch=0.08)
    # Vertical reinforcing cast buttress ribs on sides
    for sx in (-1.0, 1.0):
        for sz in (-0.82, 0.0, 0.82):
            cbox(part, "steel", (0.18, 2.08, 0.22), (sx * 1.42, 1.48, sz - 0.06), w2.C_RUST, ch=0.02)
        # Side flanged discharge pipe stubs
        gcyl(part, "steel", 0.34, 0.34, 0.42, (sx * 1.54, 1.48, -0.45), w2.C_IRON, segs=12, rot=(0.0, math.pi * 0.5, 0.0))
        ring_g(part, "steel", 0.22, 0.44, 0.10, segs=12, at=(sx * 1.72, 1.48, -0.45), rot=(0.0, math.pi * 0.5, 0.0), color=w2.C_RUST_DK)
    # Top pressure dome cap & relief valve (reaches y = 2.98 m!)
    gcyl(part, "steel", 0.72, 0.58, 0.36, (0.0, 2.74, -0.10), w2.C_RUST_DK, segs=14)
    gcyl(part, "steel", 0.22, 0.22, 0.24, (0.0, 2.90, -0.10), w2.C_SAFETY_YELLOW, segs=8)
    # Heavy front circular flange bezel framing the 1.6 m plug seat (z = +1.28)
    ring_g(part, "steel", 0.80, 1.06, 0.30, segs=20, at=(0.0, 1.52, 1.28), rot=(math.pi * 0.5, 0.0, 0.0), color=w2.C_IRON)
    # Dark inner socket backing disc when blown open (real depth inside!)
    if open_mouth:
        gcyl(part, "steel", 0.80, 0.80, 0.16, (0.0, 1.52, 1.15), w2.C_SCORCH, segs=16, rot=(math.pi * 0.5, 0.0, 0.0))


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("PitPumpHousing")

    base = Part("Base")
    _add_housing_body(base, open_mouth=False)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=1.5)

    # Separate 1.6 m round iron knock-out Plug node (ram knocks it straight out along +Z!)
    plug = Part("Plug")
    gcyl(plug, "steel", 0.80, 0.78, 0.32, PLUG_CENTER, w2.C_IRON_LT, segs=20, rot=(math.pi * 0.5, 0.0, 0.0))
    # Cap-lamp yellow bullseye ring + stout cross-handle bar so players KNOW to ram it!
    ring_g(plug, "steel", 0.44, 0.62, 0.08, segs=16, at=(0.0, 1.52, 1.56), rot=(math.pi * 0.5, 0.0, 0.0), color=w2.C_SAFETY_YELLOW)
    cbox(plug, "steel", (0.98, 0.18, 0.18), (0.0, 1.52, 1.60), w2.C_RUST, ch=0.02)
    w2.finish_pivot(plug, PLUG_CENTER, parent=root, verdigris_y=1.5)

    print(f"AXIS pit_pump_housing Plug center={PLUG_CENTER} pop_dir_godot=(0.0, 0.0, 1.0)")
    w2.export_w2_camp(root, "pit_pump_housing", max_tris=8000, max_draws=6)


def build_broken():
    w2.setup_w2_slots()
    root = common.empty("PitPumpHousingBroken")
    body = Part("BrokenBody")
    _add_housing_body(body, open_mouth=True)
    # Blown-out 1.6 m round iron plug lying flat on the ground in front!
    gcyl(body, "steel", 0.80, 0.78, 0.28, (0.45, 0.14, 2.38), w2.C_IRON_LT, segs=18)
    ring_g(body, "steel", 0.44, 0.60, 0.07, segs=14, at=(0.45, 0.29, 2.38), color=w2.C_SAFETY_YELLOW)
    w2.finish_pivot(body, (0.0, 0.0, 0.0), parent=root, verdigris_y=1.5)
    w2.export_w2_camp(root, "pit_pump_housing_broken", max_tris=1500, max_draws=2)


if __name__ == "__main__":
    build_whole()
    build_broken()
