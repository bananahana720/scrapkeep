"""The Highdraft canyon wren (ambient life record, ambient_kinds.gd "canyon_wren").

A plump canyon-ochre songbird with a crisp warm-cream throat/cheek bib and chest, subtle dark umber lore eye-stripes,
layered scalloped cinnamon-umber folded wings, a slender gracefully down-curved umber needle beak, bright espresso eyes
with catchlights, delicate taupe legs with spread perching toes, and a jaunty high-cocked (~58 deg) fan of bold broad
paddle-shaped overlapping canyon-umber tail feathers. 0.18 m tall, facing Godot -Z, origin at the feet.

Bones: root, body, head (beak, cheek bib, eyes), tail, feet, wing_l / wing_r (shoulder), hand_l / hand_r (wrist).
Clips: idle (2 s: hops its body, cocks head and tail), move (1.2 s: four quick beats, then a bound with the wings shut; legs
tucked, tail level), react (2 s: crouch, wings high, jump, first beat; from 0.8 s it flutters on the spot).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/canyon_wren.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from _life import Critter, pair, tracks

life = Critter("canyon_wren")

# Plump tear-drop canyon-ochre body with warm cinnamon underside and crisp warm-cream chest bib
life.ellipsoid("body", "body", (0, 0.076, 0.008), (0.051, 0.048, 0.058), rot=(-6, 0, 0), subsurf=1, u=10, v=6)
life.ellipsoid("body", "body_shade", (0, 0.056, 0.018), (0.042, 0.032, 0.046), rot=(8, 0, 0), subsurf=0, u=10, v=6)
life.ellipsoid("body", "cream", (0, 0.070, -0.028), (0.042, 0.042, 0.036), rot=(-12, 0, 0), subsurf=1, u=8, v=5)
# Soft rump covert tuft grounding the cocked tail fan base
life.ellipsoid("body", "body_shade", (0, 0.088, 0.052), (0.026, 0.020, 0.024), subsurf=0, u=7, v=4)

# Hero hook: jaunty high-cocked (~58 deg) fan of plump broad rounded paddle-shaped canyon-umber tail feathers
life.tube("tail", "body_shade", [(0, 0.086, 0.048), (0, 0.114, 0.068)], [0.022, 0.018], sides=6, subsurf=0)
for s, shade, y_off, z_off, rx, ry, yaw in (
    (-1.0, "wing", 0.136, 0.080, 0.0165, 0.042, 26),
    (-0.5, "tail", 0.143, 0.076, 0.0175, 0.046, 13),
    (0.0, "tail", 0.148, 0.074, 0.0185, 0.049, 0),
    (0.5, "tail", 0.143, 0.076, 0.0175, 0.046, -13),
    (1.0, "wing", 0.136, 0.080, 0.0165, 0.042, -26),
):
    life.ellipsoid("tail", shade, (0.022 * s, y_off, z_off), (rx, ry, 0.0080),
                   rot=(22, 0, yaw), subsurf=1, u=8, v=5)

# Sleek rounded head with higher warm-cream throat/cheek bib, dark lore eye-stripes, catchlit eyes & graceful needle beak
life.ellipsoid("head", "body", (0, 0.123, -0.034), (0.036, 0.033, 0.037), subsurf=1, u=8, v=5)
life.ellipsoid("head", "cream", (0, 0.111, -0.052), (0.031, 0.024, 0.022), subsurf=0, u=10, v=6)
life.tube("head", "tail",
          [(0, 0.125, -0.060), (0, 0.124, -0.080), (0, 0.119, -0.098), (0, 0.110, -0.113)],
          [0.0078, 0.0062, 0.0044, 0.0024], sides=6, subsurf=0, cap=1.0)
for s in (-1, 1):
    # Slim flush dark umber lore eye-stripe tucked strictly onto the head sphere (zero sticking-out temple bars!)
    life.tube("head", "tail",
              [(0.015 * s, 0.129, -0.062), (0.025 * s, 0.131, -0.048), (0.026 * s, 0.129, -0.032)],
              [0.0022, 0.0025, 0.0020], sides=5, subsurf=0, cap=0.7)
    life.ellipsoid("head", "eye", (0.025 * s, 0.131, -0.053), (0.0102, 0.0112, 0.009), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.030 * s, 0.135, -0.059), (0.0032, 0.0036, 0.0028), subsurf=0, u=6, v=4)

# Delicate taupe legs with ankle joints and splayed perching toes grounded cleanly at y = 0
for s in (-1, 1):
    x = 0.018 * s
    life.capsule("feet", "leg", (x, 0.036, 0.002), (x, 0.008, -0.006), 0.0052, 0.0044, subsurf=0, u=6, v=4)
    life.capsule("feet", "leg", (x, 0.006, -0.006), (x, 0.005, -0.026), 0.0038, 0.0030, subsurf=0, u=6, v=4)
    life.capsule("feet", "leg", (x, 0.006, -0.006), (x + 0.009 * s, 0.005, -0.022), 0.0034, 0.0026, subsurf=0, u=5, v=4)
    life.capsule("feet", "leg", (x, 0.006, -0.006), (x - 0.007 * s, 0.005, -0.022), 0.0034, 0.0026, subsurf=0, u=5, v=4)
    life.capsule("feet", "leg", (x, 0.006, -0.006), (x, 0.005, 0.008), 0.0036, 0.0028, subsurf=0, u=5, v=4)

# Short, broad, round-ended wings: a small bird that starts fast between rocks. Built spread.
W = 0.094
for s, arm, hand in ((-1, "wing_l", "hand_l"), (1, "wing_r", "hand_r")):
    life.blade(arm, ("body_shade", "wing", "cream"), [(x * s, W, a, b, t) for x, a, b, t in (
        (0.020, -0.034, 0.030, 0.014), (0.048, -0.038, 0.032, 0.013), (0.074, -0.038, 0.032, 0.010))], down=0.13)
    life.blade(hand, ("wing", "tail", "body"), [(x * s, W + 0.0005, a, b, t) for x, a, b, t in (
        (0.066, -0.0375, 0.032, 0.0105), (0.092, -0.036, 0.035, 0.008), (0.118, -0.029, 0.036, 0.006), (0.138, -0.017, 0.033, 0.004),
        (0.150, 0.000, 0.022, 0.002))], down=0.10)

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.074, 0.0), "root"),
    ("head", (0, 0.11, -0.03), "body"),
    ("tail", (0, 0.09, 0.05), "body"),
    ("feet", (0, 0.040, 0.002), "body"),
    ("wing_l", (-0.030, W, -0.016), "body"),
    ("wing_r", (0.030, W, -0.016), "body"),
    ("hand_l", (-0.070, W, -0.024), "wing_l"),
    ("hand_r", (0.070, W, -0.024), "wing_r"),
])


def shut(open_=0.0):
    """The wings lie along the flanks; open_ from 0 to 1 lets them off."""
    return {**pair("wing_l", "wing_r", pitch=0, yaw=66 - 30 * open_, roll=-46 + 60 * open_), **pair("hand_l", "hand_r", yaw=30, roll=8)}


def sits(low=0.0, look=0.0, tip=0.0, nod=0.0, tail=0.0, open_=0.0):
    """Stands; `low` in metres bends the legs, which stay on the ground."""
    return {
        "body": {"loc": (0, -low, 0), "rot": (-low * 500, 0, 0)},
        "head": {"rot": (nod + low * 350, look, tip)},
        "tail": {"rot": (tail, 0, 0)},
        "feet": {"loc": (0, low, 0), "rot": (low * 500, 0, 0), "scale": (1, 1, 1)},
        **shut(open_),
    }


life.cycle("idle", 2.0, tracks([
    (0, sits()), (5, sits(0.006, 0, 0, 2, -5)), (9, sits(0, 24, 8, 0, 4)), (14, sits(0.006, 26, 9, 4, -9)), (18, sits(0, 27, 8, -2, 0)),
    (28, sits(0.001, 26, -4, 0, 3)), (32, sits(0.002, -20, -9, 3, -4)), (38, sits(0.007, -24, -10, 0, -10, 0.12)), (42, sits(0, -25, -8, -5, 5)),
    (52, sits(0.001, -23, 0, 2, 1)),
]))

# One beat, as shares of its frames: (arm roll, arm yaw back, hand roll, hand yaw back, body lift, body pitch).
BEAT = [
    (0.00, 52, 2, 8, 6, 0.000, 2),
    (0.22, 26, -6, 14, 0, 0.003, 0),
    (0.44, -8, -9, 8, -2, 0.007, -2),
    (0.62, -36, -4, -10, 6, 0.009, -2),
    (0.80, -4, 16, -34, 42, 0.005, 2),
]


def flies(roll, yaw, hand_roll, hand_yaw, lift, pitch, hang=0.0):
    return {
        "body": {"rot": (pitch + hang * 0.7, 0, 0), "loc": (0, lift, 0)},
        "head": {"rot": (-pitch - hang * 0.6, 0, 0)},
        "tail": {"rot": (54 - hang * 0.6 - pitch * 2, 0, 0)},
        "feet": {"rot": (66 - hang, 0, 0), "loc": (0, 0.020 * (1 - hang / 66), 0.004)},
        **pair("wing_l", "wing_r", yaw=yaw, roll=roll),
        **pair("hand_l", "hand_r", yaw=hand_yaw, roll=hand_roll),
    }


def beats(first, count, frames, hang=0.0, deep=1.0):
    return [(first + (n + share) * frames, flies(roll * deep, yaw, hr, hy, lift, pitch, hang))
            for n in range(count) for share, roll, yaw, hr, hy, lift, pitch in BEAT]


def bound(lift, pitch):
    return {**flies(0, 0, 0, 0, lift, pitch), **shut()}


life.cycle("move", 1.2, tracks(beats(0, 4, 6.5) + [(26, flies(20, 24, -14, 30, 0.006, 2)), (29, bound(0.008, 0)), (32, bound(0.003, -5)), (34.5, flies(30, 30, -6, 30, 0.0, 0))]))

life.oneshot("react", 2.0, tracks([
    (0, sits()), (3, sits(0.014, 0, 0, 8, 12, 0.3)),
    (6, flies(66, 6, 8, 8, 0.010, 14, hang=40)), (9, flies(-44, -8, 0, 4, 0.045, 8, hang=24)),
] + beats(12, 8, 6, hang=26, deep=1.1) + [(60, flies(52 * 1.1, 2, 8, 6, 0.0, 2, hang=26))]), loop_from=0.8)
life.finish()
