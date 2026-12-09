"""The Spillway dusk quail (ambient life record, ambient_kinds.gd "dusk_quail"; NB3 Tier-1 earth-tone rebuild).

A plump upright-chested desert quail in warm dove-taupe and shaded umber feathers with a soft buff belly, crisp cream
throat bib and California-quail cheek/eyebrow arcs framing a dark umber face mask, layered scalloped folded wings, a
short tapered wedge tail, thin taupe legs with 3 splayed forward toes + rear hallux, and the signature forward-curling
teardrop comma-plume. 0.32 m tall to the plume crest, facing Godot -Z, origin on the ground.

Bones: root, body (tail and layered wings ride it), head (mask, face arcs, beak, eyes), plume (child of head), leg_l, leg_r.
Clips: idle (2.0 s: breathing, head bob and two pecks), move (1.2 s: brisk scurry), react (2.0 s: alert flick, crouch
and flatten, plume laid back; seamless hold loop from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/dusk_quail.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from _life import Critter

life = Critter("dusk_quail")

# Plump upright teardrop torso: warm dove-taupe core, shaded back saddle, buff belly & crisp cream throat bib
life.ellipsoid("body", "body", (0, 0.122, -0.004), (0.076, 0.074, 0.094), rot=(-10, 0, 0), subsurf=1, u=10, v=6)
life.ellipsoid("body", "body_shade", (0, 0.152, 0.018), (0.062, 0.044, 0.072), rot=(-14, 0, 0), subsurf=0, u=10, v=6)
life.ellipsoid("body", "belly", (0, 0.088, -0.022), (0.062, 0.048, 0.074), rot=(-14, 0, 0), subsurf=0, u=10, v=6)
life.ellipsoid("body", "cream", (0, 0.126, -0.068), (0.044, 0.042, 0.032), rot=(-18, 0, 0), subsurf=0, u=10, v=6)

# Clean single tapered wedge tail angled gently upward
life.tube("body", "body_shade", [(0, 0.124, 0.056), (0, 0.144, 0.112), (0, 0.164, 0.162)],
          [0.044, 0.028, 0.011], sides=8, subsurf=1, cap=0.85)

# Compact almond folded wings with 3 stepped scalloped feather tiers per flank
for s in (-1, 1):
    life.ellipsoid("body", "body_shade", (0.064 * s, 0.140, 0.002), (0.020, 0.036, 0.052),
                   rot=(6, -6 * s, 8 * s), subsurf=0, u=8, v=5)
    life.ellipsoid("body", "wing", (0.065 * s, 0.128, 0.024), (0.018, 0.034, 0.060),
                   rot=(10, -4 * s, 6 * s), subsurf=0, u=8, v=5)
    life.ellipsoid("body", "plume", (0.054 * s, 0.118, 0.054), (0.013, 0.020, 0.044),
                   rot=(14, -8 * s, 4 * s), subsurf=0, u=7, v=4)

# Head with California-quail dark face mask, curved cream eyebrow/cheek arcs, conical beak & catchlit espresso eyes
life.ellipsoid("head", "body", (0, 0.222, -0.068), (0.043, 0.042, 0.045), subsurf=1, u=8, v=5)
life.ellipsoid("head", "body_shade", (0, 0.242, -0.058), (0.034, 0.024, 0.036), subsurf=0, u=8, v=4)
life.ellipsoid("head", "plume", (0, 0.214, -0.098), (0.029, 0.025, 0.018), subsurf=0, u=8, v=5)
life.ellipsoid("head", "cream", (0, 0.194, -0.088), (0.032, 0.018, 0.022), subsurf=0, u=8, v=4)
for s in (-1, 1):
    # Flush slim cream eyebrow & under-eye cheek arcs hugging the head sphere (zero protruding bars!)
    life.tube("head", "cream", [(0.013 * s, 0.242, -0.098), (0.025 * s, 0.241, -0.088), (0.033 * s, 0.236, -0.075), (0.034 * s, 0.230, -0.062)],
              [0.0030, 0.0036, 0.0034, 0.0028], sides=5, subsurf=0, cap=0.8)
    life.tube("head", "cream", [(0.014 * s, 0.201, -0.100), (0.027 * s, 0.205, -0.090), (0.035 * s, 0.210, -0.076), (0.035 * s, 0.214, -0.062)],
              [0.0030, 0.0036, 0.0034, 0.0028], sides=5, subsurf=0, cap=0.8)
    # Expressive dark espresso eye with small cream catchlight
    life.ellipsoid("head", "eye", (0.029 * s, 0.226, -0.092), (0.011, 0.012, 0.0095), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.034 * s, 0.230, -0.099), (0.0034, 0.0038, 0.0028), subsurf=0, u=5, v=3)
life.tube("head", "plume", [(0, 0.216, -0.104), (0, 0.214, -0.122), (0, 0.208, -0.136)],
          [0.013, 0.009, 0.0038], sides=6, subsurf=0, cap=0.9)

# Hero hook: firm crown stalk sweeping gracefully forward into a plump teardrop comma-plume (no hairline base pinch!)
life.tube("plume", "plume",
          [(0, 0.245, -0.066), (0, 0.274, -0.064), (0, 0.298, -0.072), (0, 0.312, -0.090),
           (0, 0.308, -0.110), (0, 0.294, -0.121)],
          [0.0105, 0.0086, 0.0084, 0.0124, 0.0175, 0.0135], sides=7, subsurf=1, cap=0.95)

# Thin dark-taupe legs with feathered thigh cuffs + 3 splayed forward toes & rear hallux grounded at y = 0
for s, bone in ((-1, "leg_l"), (1, "leg_r")):
    x = 0.030 * s
    life.ellipsoid(bone, "belly", (x, 0.066, 0.004), (0.020, 0.018, 0.020), subsurf=0, u=7, v=4)
    life.capsule(bone, "leg", (x, 0.062, 0.004), (x, 0.009, -0.004), 0.0078, 0.0062, subsurf=0, u=6, v=4)
    life.capsule(bone, "leg", (x, 0.007, -0.004), (x, 0.006, -0.034), 0.0052, 0.0038, subsurf=0, u=6, v=4)
    life.capsule(bone, "leg", (x, 0.007, -0.004), (x + 0.014 * s, 0.006, -0.028), 0.0046, 0.0034, subsurf=0, u=5, v=4)
    life.capsule(bone, "leg", (x, 0.007, -0.004), (x - 0.011 * s, 0.006, -0.028), 0.0046, 0.0034, subsurf=0, u=5, v=4)
    life.capsule(bone, "leg", (x, 0.007, -0.004), (x, 0.006, 0.014), 0.0048, 0.0035, subsurf=0, u=5, v=4)

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.118, 0.0), "root"),
    ("head", (0, 0.2, -0.055), "body"),
    ("plume", (0, 0.252, -0.068), "head"),
    ("leg_l", (-0.030, 0.066, 0.004), "root"),
    ("leg_r", (0.030, 0.066, 0.004), "root"),
])

REST = {}

life.cycle("idle", 2.0, {
    "body": [(0, REST), (0.5, {"scale": (1, 1.025, 1)}), (1.0, {"rot": (-7, 0, 0), "scale": (1, 1.0, 1)}),
             (1.3, {"rot": (-3, 0, 0)}), (1.5, {"rot": (-7, 0, 0)}), (1.75, {"scale": (1, 1.02, 1)})],
    "head": [(0, REST), (0.3, {"rot": (10, 0, 0), "loc": (0, 0.004, 0.002)}), (0.6, {"rot": (6, 0, 4)}),
             (0.9, {"rot": (8, 0, 0)}), (1.0, {"rot": (-42, 0, 0), "loc": (0, -0.012, -0.012)}),
             (1.12, {"rot": (6, 0, 0)}), (1.3, {"rot": (-38, 0, 0), "loc": (0, -0.01, -0.01)}),
             (1.45, {"rot": (4, 0, -3)}), (1.7, {"rot": (2, 0, 0)})],
    "plume": [(0, REST), (0.5, {"rot": (-6, 0, 5)}), (1.0, {"rot": (14, 0, 0)}), (1.12, {"rot": (-10, 0, -4)}),
              (1.5, {"rot": (6, 0, 3)})],
})

half = 2 / 30.0
legs = {"leg_l": [], "leg_r": []}
body, head, plume = [], [], []
for i in range(18):
    t = round(i * half, 4)
    swing = 50 if i % 2 == 0 else -50
    legs["leg_l"].append((t, {"rot": (swing, 0, 0)}))
    legs["leg_r"].append((t, {"rot": (-swing, 0, 0)}))
    body.append((t, {"loc": (0, 0.012 if i % 2 == 0 else 0.0, 0), "rot": (-9, 0, 3 if i % 4 < 2 else -3)}))
    head.append((t, {"rot": (6 if i % 2 == 0 else -2, 0, 0)}))
    plume.append((t, {"rot": (18 + (5 if i % 2 == 0 else -3), 0, 0)}))
life.cycle("move", 1.2, {"body": body, "head": head, "plume": plume, **legs})

DUCK = {
    "body": {"loc": (0, -0.05, 0.004), "rot": (0, 0, 0), "scale": (1.16, 0.55, 1.1)},
    "head": {"loc": (0, -0.03, 0.02), "rot": (-18, 0, 0)},
    "plume": {"rot": (72, 0, 0), "loc": (0, 0, 0.004)},
    "leg_l": {"scale": (1, 0.4, 1), "loc": (0, -0.012, 0)},
    "leg_r": {"scale": (1, 0.4, 1), "loc": (0, -0.012, 0)},
}
BREATH = {"body": {"loc": (0, -0.05, 0.004), "rot": (0, 0, 0), "scale": (1.17, 0.575, 1.11)}}
react = {}
for bone in ("body", "head", "plume", "leg_l", "leg_r"):
    ducked = DUCK[bone]
    react[bone] = [(0, REST), (0.1, {"scale": (1, 1.06, 1)} if bone == "body" else
                                   ({"rot": (14, 0, 0)} if bone in ("head", "plume") else REST)),
                   (0.55, ducked), (0.8, ducked), (1.4, BREATH.get(bone, ducked)), (2.0, ducked)]
life.oneshot("react", 2.0, react, loop_from=0.8)

life.finish()
