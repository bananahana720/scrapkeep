"""The Spillway puddle toad (ambient life record, ambient_kinds.gd "puddle_toad"; NB3 Tier-1 earth-tone rebuild).

A squat river-stone toad in muted pond-sage/olive-ochre with a pale sand-cream throat and belly, a wide gentle smile
crease, three prominent raised mud-clay dorsal warts + flush mottled back spots, two double-tiered vertical periscope
eye turrets (fleshy lower collar torus + spherical dome + glossy catchlit eyes), chubby folded haunches, and splayed
toe pads. 0.24 m tall to the eye tops, facing Godot -Z, origin on the ground.

Bones: root, body (warts, spots, mouth), throat (cream pulse), eye_l, eye_r (collar, dome, pupil), leg_l, leg_r.
Clips: idle (2.4 s: throat pulse, slow blink, weight shift), move (1.2 s: soft hop), react (2.0 s: crouch & sink;
seamless hold loop from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/puddle_toad.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from _life import Critter

life = Critter("puddle_toad")

BY, RX, RY, RZ = 0.082, 0.104, 0.076, 0.106

# Squat river-stone dome body: pond-sage upper carapace, shaded lower haunch skirt, pale sand belly
life.ellipsoid("body", "body", (0, BY, 0), (RX, RY, RZ), subsurf=1, u=12, v=8)
life.ellipsoid("body", "body_shade", (0, 0.054, 0.012), (0.098, 0.044, 0.096), subsurf=0, u=12, v=6)
life.ellipsoid("body", "belly", (0, 0.032, -0.020), (0.080, 0.030, 0.084), subsurf=0, u=10, v=5)

# Delicate flush curved smile crease tucked neatly onto the front snout
life.tube("body", "eye",
          [(-0.058, 0.095, -0.078), (-0.030, 0.087, -0.098), (0.0, 0.084, -0.103),
           (0.030, 0.087, -0.098), (0.058, 0.095, -0.078)],
          [0.0024, 0.0030, 0.0032, 0.0030, 0.0024], sides=5, subsurf=0, cap=0.8)

# 3 prominent raised pebble-like dorsal warts breaking the back silhouette + 4 flush mottled back spots
for x, z, r, h, shade in (
    (0.0, 0.038, 0.025, 0.018, "spots"),
    (-0.048, 0.032, 0.023, 0.017, "spots"),
    (0.048, 0.032, 0.023, 0.017, "spots"),
    (-0.030, 0.070, 0.017, 0.011, "spot_dark"),
    (0.030, 0.070, 0.017, 0.011, "spot_dark"),
    (-0.068, 0.004, 0.016, 0.010, "spot_dark"),
    (0.068, 0.004, 0.016, 0.010, "spot_dark"),
):
    k = max(0.18, 1.0 - (x / RX) ** 2 - (z / RZ) ** 2)
    y = BY + RY * math.sqrt(k) - 0.003
    life.ellipsoid("body", shade, (x, y, z), (r, h, r * 1.05), subsurf=0, u=8, v=5)

# Smoothly blended pale sand-cream pulsing throat vocal sac
life.ellipsoid("throat", "cream", (0, 0.056, -0.072), (0.054, 0.030, 0.036), subsurf=1, u=9, v=5)

# Hero hook: two smooth vertical periscope eye turrets (merged bulbous lower collar + clean smooth pond-sage dome + glossy eyes)
for s, bone in ((-1, "eye_l"), (1, "eye_r")):
    ex, ez = 0.050 * s, -0.032
    life.ellipsoid(bone, "body_shade", (ex, 0.142, ez), (0.047, 0.034, 0.047), subsurf=1, u=8, v=5)
    life.ellipsoid(bone, "body", (ex, 0.184, ez), (0.044, 0.049, 0.044), subsurf=1, u=8, v=6)
    life.ellipsoid(bone, "eye", (0.055 * s, 0.188, -0.071), (0.022, 0.025, 0.014), subsurf=0, u=8, v=5)
    life.ellipsoid(bone, "cream", (0.062 * s, 0.197, -0.082), (0.0066, 0.0074, 0.0048), subsurf=0, u=6, v=4)

# Chubby folded hind haunches + soft olive-sage rounded pebble foot pads & blended toe nubs grounded cleanly at y = 0
for s, bone in ((-1, "leg_l"), (1, "leg_r")):
    life.ellipsoid(bone, "body_shade", (0.094 * s, 0.048, 0.036), (0.034, 0.040, 0.052),
                   rot=(0, 8 * s, 10 * s), subsurf=0, u=8, v=5)
    life.ellipsoid(bone, "spots", (0.094 * s, 0.034, 0.058), (0.024, 0.024, 0.036), subsurf=0, u=7, v=4)
    life.ellipsoid(bone, "body_shade", (0.074 * s, 0.016, -0.068), (0.034, 0.016, 0.038), subsurf=0, u=9, v=5)
    for dt in (-0.016, 0.0, 0.016):
        life.ellipsoid(bone, "body_shade", ((0.074 + dt * 0.65) * s, 0.011, -0.098 - (0.005 if dt == 0.0 else 0.0)),
                       (0.012, 0.010, 0.016), subsurf=0, u=7, v=4)

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, BY, 0), "root"),
    ("throat", (0, 0.058, -0.080), "root"),
    ("eye_l", (-0.052, 0.184, -0.032), "root"),
    ("eye_r", (0.052, 0.184, -0.032), "root"),
    ("leg_l", (-0.085, 0.04, 0.0), "root"),
    ("leg_r", (0.085, 0.04, 0.0), "root"),
])

REST = {}

life.cycle("idle", 2.4, {
    "body": [(0, REST), (0.6, {"scale": (1.0, 1.015, 1.0), "rot": (0, 0, 1.5)}), (1.2, {"loc": (0.002, 0, 0), "rot": (0, 0, 2.5)}),
             (1.8, {"scale": (1.0, 1.015, 1.0), "rot": (0, 0, 0.5)})],
    "throat": [(0, REST), (0.3, {"scale": (1.12, 1.25, 1.12)}), (0.6, REST), (1.2, {"scale": (1.12, 1.25, 1.12)}),
               (1.5, REST), (1.8, {"scale": (1.08, 1.15, 1.08)})],
    "eye_l": [(0, REST), (0.9, REST), (1.3, {"scale": (1.04, 0.2, 1.04), "loc": (0, -0.016, 0)}), (1.7, REST)],
    "eye_r": [(0, REST), (0.9, REST), (1.3, {"scale": (1.04, 0.2, 1.04), "loc": (0, -0.016, 0)}), (1.7, REST)],
    "leg_l": [(0, REST), (1.2, {"scale": (1.0, 0.97, 1.0)})],
    "leg_r": [(0, REST), (1.2, {"scale": (1.0, 0.97, 1.0)}), (1.8, REST)],
})

HOP = 0.07
life.cycle("move", 1.2, {
    "body": [(0, REST), (0.2, {"loc": (0, -0.012, 0), "scale": (1.08, 0.85, 1.06)}),
             (0.5, {"loc": (0, HOP, 0), "rot": (-6, 0, 0), "scale": (0.95, 1.1, 0.96)}),
             (0.8, {"loc": (0, 0.02, 0), "rot": (4, 0, 0)}),
             (0.95, {"loc": (0, -0.01, 0), "scale": (1.07, 0.88, 1.05)}), (1.1, {"scale": (1.01, 0.99, 1.01)})],
    "throat": [(0, REST), (0.2, {"loc": (0, -0.01, 0), "scale": (1.08, 0.9, 1.05)}),
               (0.5, {"loc": (0, HOP, 0), "scale": (0.95, 1.1, 0.95)}), (0.8, {"loc": (0, 0.02, 0)}),
               (0.95, {"loc": (0, -0.008, 0)})],
    "eye_l": [(0, REST), (0.2, {"loc": (0, -0.02, 0), "scale": (1.0, 0.9, 1.0)}), (0.5, {"loc": (0, HOP + 0.006, 0)}),
              (0.8, {"loc": (0, 0.022, 0)}), (0.95, {"loc": (0, -0.018, 0), "scale": (1.0, 0.9, 1.0)})],
    "eye_r": [(0, REST), (0.2, {"loc": (0, -0.02, 0), "scale": (1.0, 0.9, 1.0)}), (0.5, {"loc": (0, HOP + 0.006, 0)}),
              (0.8, {"loc": (0, 0.022, 0)}), (0.95, {"loc": (0, -0.018, 0), "scale": (1.0, 0.9, 1.0)})],
    "leg_l": [(0, REST), (0.2, {"scale": (1.0, 0.8, 1.0)}), (0.5, {"loc": (0, HOP - 0.03, 0.045), "rot": (-35, 0, 0), "scale": (0.95, 1.3, 1.0)}),
              (0.8, {"loc": (0, 0.0, 0.0), "scale": (1.0, 0.75, 1.0)}), (0.95, {"scale": (1.05, 0.85, 1.0)})],
    "leg_r": [(0, REST), (0.2, {"scale": (1.0, 0.8, 1.0)}), (0.5, {"loc": (0, HOP - 0.03, 0.045), "rot": (-35, 0, 0), "scale": (0.95, 1.3, 1.0)}),
              (0.8, {"loc": (0, 0.0, 0.0), "scale": (1.0, 0.75, 1.0)}), (0.95, {"scale": (1.05, 0.85, 1.0)})],
})

START = {
    "body": {"loc": (0, 0.012, 0), "scale": (0.96, 1.08, 0.96)},
    "throat": {"loc": (0, 0.012, 0), "scale": (1.15, 1.2, 1.15)},
    "eye_l": {"loc": (0, 0.016, 0), "scale": (1.12, 1.15, 1.12)},
    "eye_r": {"loc": (0, 0.016, 0), "scale": (1.12, 1.15, 1.12)},
    "leg_l": {"scale": (1.0, 1.1, 1.0)},
    "leg_r": {"scale": (1.0, 1.1, 1.0)},
}
CROUCH = {
    "body": {"loc": (0, -0.014, 0), "scale": (1.1, 0.8, 1.08)},
    "throat": {"loc": (0, -0.012, 0), "scale": (1.1, 0.85, 1.05)},
    "eye_l": {"loc": (0, -0.03, 0), "scale": (1.0, 0.9, 1.0)},
    "eye_r": {"loc": (0, -0.03, 0), "scale": (1.0, 0.9, 1.0)},
    "leg_l": {"scale": (1.05, 0.75, 1.0)},
    "leg_r": {"scale": (1.05, 0.75, 1.0)},
}
SINK = {
    "body": {"loc": (0, -0.046, 0), "scale": (1.2, 0.45, 1.15)},
    "throat": {"loc": (0, -0.04, 0), "scale": (1.2, 0.3, 1.1)},
    "eye_l": {"loc": (0, -0.1, 0.004), "scale": (1.08, 0.7, 1.08)},
    "eye_r": {"loc": (0, -0.1, 0.004), "scale": (1.08, 0.7, 1.08)},
    "leg_l": {"loc": (0.01, -0.01, 0), "scale": (1.15, 0.3, 1.1)},
    "leg_r": {"loc": (-0.01, -0.01, 0), "scale": (1.15, 0.3, 1.1)},
}
SETTLE = {
    "body": {"loc": (0, -0.047, 0), "scale": (1.21, 0.43, 1.16)},
    "throat": {"loc": (0, -0.041, 0), "scale": (1.22, 0.27, 1.12)},
    "eye_l": {"loc": (0, -0.104, 0.004), "scale": (1.08, 0.64, 1.08)},
    "eye_r": {"loc": (0, -0.104, 0.004), "scale": (1.08, 0.64, 1.08)},
}
react = {}
for bone in SINK:
    react[bone] = [(0, REST), (0.12, START[bone]), (0.3, CROUCH[bone]), (0.6, SINK[bone]), (0.8, SINK[bone]),
                   (1.4, SETTLE.get(bone, SINK[bone])), (2.0, SINK[bone])]
life.oneshot("react", 2.0, react, loop_from=0.8)

life.finish()
