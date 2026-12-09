"""The dam-era weir-keeper (ambient life record, ambient_kinds.gd "weir_keeper"; NB3 Tier-1 earth/slate rebuild).

A pear-shaped storybook beaver civilian in weathered slate-grey canvas overalls and a wide flat-brimmed ochre straw
sunhat, seated squarely atop an inverted galvanized metal bucket (with rolled rims and resting curved wire bail + wood
grip on the ground), broad flat chestnut paddle tail extending behind, biscuit-cream muzzle cheeks with crisp ivory
buckteeth, and a slender wooden fishing rod held forward-right with taut line and tiny hook. About 1.05 m tall seated,
facing Godot -Z, origin at the bucket's ground contact.

Bones: root (bucket, legs), body (overalls, chest bib, straps, pockets), head (face, cheeks, teeth, ears, eyes),
hat (child of head), tail (child of body), arm_r (rod arm), rod (child of arm_r: wood rod, line and hook), arm_l.
Clips: idle (2.5 s), move (1.8 s: friendly wave greeting), react (2.0 s: duck & hunch behind bucket; hold from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/weir_keeper.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from _life import Critter

life = Critter("weir_keeper")

# Inverted galvanized pewter-zinc bucket: crisp tapered frustum + raised pewter rims + resting ground wire bail & wood grip
life.lathe("root", "bucket", (0, 0.0, 0),
           [(0.264, 0.008), (0.258, 0.032), (0.238, 0.145), (0.218, 0.264), (0.210, 0.280)],
           sides=16, subsurf=0, closed_loop=False)
life.lathe("root", "bucket_rim", (0, 0.016, 0),
           [(0.275, -0.011), (0.280, 0.004), (0.270, 0.016), (0.255, 0.004)],
           sides=16, subsurf=0, closed_loop=True)
life.lathe("root", "bucket_rim", (0, 0.276, 0),
           [(0.228, -0.009), (0.233, 0.006), (0.220, 0.014), (0.208, 0.002)],
           sides=16, subsurf=0, closed_loop=True)
# Resting curved pewter wire bail & wooden bucket grip lying cleanly on the ground around front-left rim
bail_pts = [(0.268 * math.cos(math.radians(a)), 0.015, 0.268 * math.sin(math.radians(a)))
            for a in (155, 180, 205, 228, 248)]
life.tube("root", "bucket_rim", bail_pts, [0.0085] * len(bail_pts), sides=5, subsurf=0, cap=0.7)
life.capsule("root", "tail", (-0.286, 0.018, -0.055), (-0.236, 0.018, -0.175), 0.018, 0.018, subsurf=0, u=6, v=4)

# Seated stone-grey denim overall legs routed cleanly OVER the front-top bucket lip (zero clipping into bucket wall!)
for s in (-1, 1):
    # Thigh resting cleanly above the bucket lid out to bent knee past the front rim
    life.capsule("root", "overalls", (0.105 * s, 0.340, -0.025), (0.132 * s, 0.300, -0.248), 0.082, 0.072, subsurf=0, u=8, v=5)
    # Shin dropping cleanly down in front of the bucket wall to cuffed denim hem + chestnut beaver hind foot
    life.capsule("root", "overalls", (0.132 * s, 0.296, -0.256), (0.128 * s, 0.088, -0.284), 0.070, 0.062, subsurf=0, u=8, v=5)
    life.ellipsoid("root", "overalls_dk", (0.128 * s, 0.095, -0.284), (0.072, 0.022, 0.072), subsurf=0, u=8, v=4)
    life.ellipsoid("root", "tail", (0.128 * s, 0.046, -0.336), (0.072, 0.046, 0.098), subsurf=0, u=8, v=5)

# Plump pear-shaped beaver torso: warm chestnut fur chest/back under neutral stone-grey denim overalls (zero Z-fighting!)
life.ellipsoid("body", "overalls", (0, 0.425, 0.004), (0.232, 0.145, 0.218), subsurf=1, u=12, v=7)
life.ellipsoid("body", "fur", (0, 0.538, -0.006), (0.172, 0.120, 0.158), subsurf=1, u=10, v=6)
# Clean curved denim bib + strictly offset pocket & brass buttons (no sharp coplanar box triangles!)
life.ellipsoid("body", "overalls", (0, 0.502, -0.140), (0.118, 0.088, 0.056), rot=(8, 0, 0), subsurf=0, u=10, v=6)
life.ellipsoid("body", "overalls_dk", (0, 0.484, -0.194), (0.054, 0.038, 0.014), rot=(8, 0, 0), subsurf=0, u=8, v=4)
for s in (-1, 1):
    # Hip pockets & smooth denim shoulder straps hugging the fur shoulders cleanly clear of the arms
    life.ellipsoid("body", "overalls_dk", (0.184 * s, 0.410, -0.078), (0.052, 0.056, 0.054), rot=(0, 26 * s, 0), subsurf=0, u=7, v=4)
    life.tube("body", "overalls_dk",
              [(0.076 * s, 0.608, -0.055), (0.082 * s, 0.588, -0.124), (0.078 * s, 0.535, -0.178)],
              [0.017, 0.017, 0.016], sides=6, subsurf=0, cap=0.7)
    life.tube("body", "overalls_dk",
              [(0.076 * s, 0.608, -0.055), (0.080 * s, 0.578, 0.082), (0.095 * s, 0.460, 0.172)],
              [0.017, 0.017, 0.016], sides=6, subsurf=0, cap=0.7)
    life.ellipsoid("body", "hat", (0.078 * s, 0.542, -0.194), (0.014, 0.014, 0.009), subsurf=0, u=6, v=4)

# Hero hook 1: broad flat oval chestnut paddle beaver tail jutting cleanly past the bucket rim (~20 deg down)
life.tube("tail", "tail", [(0, 0.305, 0.195), (0, 0.268, 0.285)], [0.068, 0.074], sides=8, subsurf=0, cap=0.6)
life.ellipsoid("tail", "tail", (0, 0.215, 0.405), (0.145, 0.030, 0.225), rot=(20, 0, 0), subsurf=1, u=10, v=5)
life.ellipsoid("tail", "eye", (0, 0.228, 0.425), (0.105, 0.014, 0.165), rot=(20, 0, 0), subsurf=0, u=8, v=4)

# Warm chestnut beaver head: smooth biscuit cheeks, cute compact ivory buckteeth, button nose, clean ears & catchlit eyes
life.ellipsoid("head", "fur", (0, 0.722, -0.016), (0.200, 0.168, 0.182), subsurf=1, u=12, v=7)
life.ellipsoid("head", "cheeks", (0, 0.676, -0.166), (0.088, 0.058, 0.058), subsurf=0, u=10, v=5)
life.ellipsoid("head", "eye", (0, 0.706, -0.222), (0.036, 0.025, 0.022), subsurf=0, u=8, v=5)
for s in (-1, 1):
    life.ellipsoid("head", "cheeks", (0.100 * s, 0.660, -0.122), (0.078, 0.064, 0.066), subsurf=0, u=9, v=5)
    # Compact rounded buckteeth tucked neatly beneath the nose (~45% smaller than Round 1!)
    life.box("head", "cream", (0.014 * s, 0.638, -0.210), (0.021, 0.030, 0.014), rot=(-6, 0, 0), subsurf=1)
    life.ellipsoid("head", "eye", (0.086 * s, 0.748, -0.156), (0.025, 0.029, 0.017), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.095 * s, 0.758, -0.171), (0.0075, 0.0085, 0.005), subsurf=0, u=5, v=3)
    # Clean non-overlapping ears (inner hollow strictly in front of outer shell -> zero star-clipping!)
    life.ellipsoid("head", "tail", (0.194 * s, 0.798, -0.002), (0.050, 0.052, 0.024), rot=(0, 20 * s, 0), subsurf=0, u=9, v=5)
    life.ellipsoid("head", "cheeks", (0.192 * s, 0.796, -0.025), (0.028, 0.030, 0.012), rot=(0, 20 * s, 0), subsurf=0, u=7, v=4)

# Hero hook 2: sculpted wide flat-brimmed ochre straw sunhat + tapered dome crown + dark woven hatband
life.lathe("hat", "hat", (0, 0.885, -0.010),
           [(0.315, -0.012), (0.318, 0.008), (0.245, 0.016), (0.168, 0.018), (0.168, -0.014), (0.250, -0.016)],
           sides=16, subsurf=0, closed_loop=True)
life.lathe("hat", "hat", (0, 0.892, -0.006),
           [(0.172, 0.0), (0.170, 0.045), (0.155, 0.108), (0.125, 0.145), (0.075, 0.160)],
           sides=14, subsurf=0, closed_loop=False)
life.lathe("hat", "hat_band", (0, 0.918, -0.006),
           [(0.178, -0.016), (0.181, 0.0), (0.178, 0.018), (0.165, 0.016), (0.165, -0.016)],
           sides=14, subsurf=0, closed_loop=True)

# Clean sleeveless chestnut fur arms (zero denim shoulder clipping!) + poised fishing rod staying 100% inside Vulkan frame
life.capsule("arm_r", "fur", (0.198, 0.548, -0.02), (0.178, 0.435, -0.175), 0.060, 0.052, subsurf=0, u=8, v=5)
life.ellipsoid("arm_r", "tail", (0.176, 0.430, -0.195), (0.054, 0.048, 0.056), subsurf=0, u=8, v=5)
life.tube("rod", "tail",
          [(0.168, 0.438, -0.145), (0.235, 0.405, -0.290), (0.296, 0.368, -0.428), (0.344, 0.330, -0.542)],
          [0.015, 0.012, 0.009, 0.006], sides=6, subsurf=0, cap=0.8)
life.capsule("rod", "hat_band", (0.165, 0.440, -0.138), (0.194, 0.425, -0.205), 0.020, 0.017, subsurf=0, u=6, v=4)
life.tube("rod", "eye", [(0.344, 0.326, -0.542), (0.344, 0.148, -0.542)], [0.0040, 0.0040], sides=4, subsurf=0, cap=0.5)
life.tube("rod", "bucket",
          [(0.344, 0.150, -0.542), (0.344, 0.130, -0.542), (0.344, 0.126, -0.528), (0.344, 0.138, -0.522)],
          [0.0042, 0.0042, 0.0042, 0.0034], sides=4, subsurf=0, cap=0.7)

life.capsule("arm_l", "fur", (-0.198, 0.548, -0.02), (-0.214, 0.442, -0.175), 0.060, 0.052, subsurf=0, u=8, v=5)
life.ellipsoid("arm_l", "tail", (-0.216, 0.438, -0.195), (0.056, 0.050, 0.058), subsurf=0, u=8, v=5)

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.35, 0.0), "root"),
    ("head", (0, 0.58, -0.02), "body"),
    ("hat", (0, 0.86, 0.0), "head"),
    ("tail", (0, 0.32, 0.2), "body"),
    ("arm_r", (0.2, 0.55, -0.02), "body"),
    ("rod", (0.17, 0.43, -0.18), "arm_r"),
    ("arm_l", (-0.2, 0.55, -0.02), "body"),
])

REST = {}

life.cycle("idle", 2.5, {
    "body": [(0, REST), (0.6, {"scale": (1, 1.025, 1)}), (1.25, REST), (1.85, {"scale": (1, 1.025, 1)})],
    "head": [(0, REST), (0.7, {"rot": (4, 0, 0)}), (1.2, {"rot": (9, 0, 9), "loc": (0, -0.006, 0)}),
             (1.8, {"rot": (10, 0, 9), "loc": (0, -0.006, 0)}), (2.2, {"rot": (3, 0, 2)})],
    "hat": [(0, REST), (1.2, {"rot": (3, 0, 0)}), (1.8, {"rot": (3, 0, 0)})],
    "rod": [(0, REST), (0.45, {"rot": (5, 0, 0)}), (0.9, {"rot": (-2, 0, 1)}), (1.5, {"rot": (6, 0, -1)}), (2.0, {"rot": (-1, 0, 0)})],
    "arm_r": [(0, REST), (0.6, {"rot": (2, 0, 0)}), (1.25, REST), (1.85, {"rot": (2, 0, 0)})],
    "tail": [(0, REST), (1.0, {"rot": (-4, 0, 0)}), (1.8, {"rot": (2, 0, 0)})],
})

UP = 75
life.cycle("move", 1.8, {
    "arm_l": [(0, REST), (0.35, {"rot": (UP, 0, 0)}), (0.6, {"rot": (UP, 0, 20)}), (0.85, {"rot": (UP, 0, -20)}),
              (1.1, {"rot": (UP, 0, 20)}), (1.35, {"rot": (UP, 0, -20)}), (1.5, {"rot": (UP, 0, 0)})],
    "body": [(0, REST), (0.6, {"rot": (0, 0, -3), "scale": (1, 1.02, 1)}), (1.2, {"rot": (0, 0, 3)})],
    "head": [(0, REST), (0.35, {"rot": (-5, 0, 6)}), (1.0, {"rot": (-3, 0, -5)}), (1.5, {"rot": (-4, 0, 4)})],
    "hat": [(0, REST), (0.6, {"rot": (0, 0, 4)}), (1.2, {"rot": (0, 0, -4)})],
    "rod": [(0, REST), (0.9, {"rot": (4, 0, 0)})],
    "tail": [(0, REST), (0.7, {"rot": (0, 0, 8)}), (1.1, {"rot": (0, 0, -8)})],
})

HUNCH = {
    "body": {"loc": (0, -0.1, 0.09), "rot": (-14, 0, 0), "scale": (1.05, 0.88, 1.05)},
    "head": {"loc": (0, -0.04, 0.0), "rot": (-24, 0, 0)},
    "hat": {"loc": (0, -0.1, -0.03), "rot": (-22, 0, 0)},
    "tail": {"loc": (0, 0, 0.02), "rot": (12, 0, 0)},
    "arm_r": {"rot": (-8, 0, 0), "loc": (0, 0, 0.03)},
    "rod": {"rot": (14, 0, 0)},
    "arm_l": {"rot": (-12, 0, 0), "loc": (0, 0, 0.03)},
}
BREATH = {"body": {"loc": (0, -0.1, 0.09), "rot": (-14, 0, 0), "scale": (1.06, 0.895, 1.06)}}
START = {
    "body": {"scale": (1, 1.05, 1), "loc": (0, 0.02, 0)},
    "head": {"rot": (10, 0, 0), "loc": (0, 0.02, 0)},
    "hat": {"loc": (0, 0.04, 0.01), "rot": (8, 0, 0)},
    "tail": {"rot": (-14, 0, 0)},
    "arm_r": {"rot": (6, 0, 0)},
    "rod": {"rot": (-10, 0, 0)},
    "arm_l": {"rot": (10, 0, 6)},
}
react = {}
for bone, ducked in HUNCH.items():
    react[bone] = [(0, REST), (0.12, START[bone]), (0.55, ducked), (0.8, ducked), (1.4, BREATH.get(bone, ducked)), (2.0, ducked)]
life.oneshot("react", 2.0, react, loop_from=0.8)

life.finish()
