"""The Spillway dam swift (ambient life record, ambient_kinds.gd "dam_swift").

A cliff swallow's colours on a swift's body: a cigar with no neck, a wide flat head, a short notched tail and two long
sickle wings whose arm is so short that the wing looks like one blade. Built as it flies, wings out, facing Godot -Z;
0.23 m long, 0.50 m across. Sitting, the body stands half upright and the wings lie along the back, their tips crossed
behind the tail.

Bones: root, body, head, tail, feet, wing_l / wing_r (shoulder), hand_l / hand_r (wrist).
Clips: idle (3 s: sits, looks about, settles its wings), move (2 s: four beats, then a glide; down is wide and slow, up is
short and folded), react (2 s: crouch, wings high, jump, first beat; from 0.8 s it flutters on the spot).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/dam_swift.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from _life import Critter, pair, tracks

life = Critter("dam_swift")
Y = 0.062

life.tube("body", "body", [(0, Y + 0.004, -0.050), (0, Y + 0.003, -0.022), (0, Y, 0.016), (0, Y + 0.002, 0.052), (0, Y + 0.005, 0.082)],
          [0.027, 0.032, 0.031, 0.022, 0.012], sides=10, subsurf=1, cap=0.7)
life.ellipsoid("body", "body_shade", (0, Y + 0.016, 0.004), (0.025, 0.020, 0.058), subsurf=1)
life.ellipsoid("body", "belly", (0, Y - 0.010, -0.004), (0.026, 0.025, 0.056), subsurf=1)
life.ellipsoid("body", "cream", (0, Y + 0.013, 0.062), (0.016, 0.014, 0.017), subsurf=1)  # the pale rump

life.ellipsoid("head", "body_shade", (0, Y + 0.008, -0.072), (0.027, 0.023, 0.029), subsurf=1, u=10)
life.ellipsoid("head", "cream", (0, Y - 0.003, -0.078), (0.022, 0.017, 0.024), subsurf=1)
life.capsule("head", "eye", (0, Y + 0.003, -0.092), (0, Y, -0.108), 0.0085, 0.002, subsurf=0, squash=(1.25, 0.7))
for s in (-1, 1):
    life.ellipsoid("head", "eye", (0.0225 * s, Y + 0.010, -0.083), (0.0055, 0.0068, 0.0075), subsurf=0)

for s in (-1, 1):
    life.tube("tail", "wing_dark", [(0.004 * s, Y + 0.005, 0.078), (0.011 * s, Y + 0.004, 0.104), (0.020 * s, Y + 0.003, 0.132)],
              [0.0095, 0.0085, 0.003], sides=6, subsurf=0)
    life.capsule("feet", "wing_dark", (0.013 * s, 0.036, 0.004), (0.014 * s, 0.010, -0.002), 0.0055, 0.004, subsurf=0)
    life.capsule("feet", "wing_dark", (0.014 * s, 0.005, 0.004), (0.015 * s, 0.005, -0.016), 0.005, 0.004, subsurf=0)

W = Y + 0.012
for s, arm, hand in ((-1, "wing_l", "hand_l"), (1, "wing_r", "hand_r")):
    life.blade(arm, ("body_shade", "wing", "belly"), [(x * s, W, a, b, t) for x, a, b, t in (
        (0.012, -0.034, 0.030, 0.012), (0.040, -0.040, 0.028, 0.011), (0.072, -0.041, 0.024, 0.009))], down=0.10)
    life.blade(hand, ("wing_dark", "wing", "belly"), [(x * s, W + 0.0005, a, b, t) for x, a, b, t in (
        (0.062, -0.0405, 0.025, 0.0095), (0.100, -0.037, 0.021, 0.0075), (0.140, -0.027, 0.022, 0.006), (0.180, -0.010, 0.027, 0.0045),
        (0.215, 0.012, 0.036, 0.003), (0.243, 0.038, 0.047, 0.0018))], down=0.08)

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, Y, 0), "root"),
    ("head", (0, Y + 0.004, -0.050), "body"),
    ("tail", (0, Y + 0.004, 0.076), "body"),
    ("feet", (0, 0.040, 0.004), "body"),
    ("wing_l", (-0.018, W, -0.008), "body"),
    ("wing_r", (0.018, W, -0.008), "body"),
    ("hand_l", (-0.068, W, -0.026), "wing_l"),
    ("hand_r", (0.068, W, -0.026), "wing_r"),
])

UP = 38.0


def sits(lift=0.0, look=0.0, nod=0.0, open_=0.0):
    """Half upright on the edge. open_ lets the wings off the back."""
    return {
        "body": {"rot": (UP, 0, 0), "loc": (0, 0.010 + lift, 0)},
        "head": {"rot": (-UP + 6 + nod, look, 0)},
        "tail": {"rot": (-8, 0, 0)},
        "feet": {"rot": (-UP, 0, 0), "loc": (0, -0.001 - lift, 0)},
        **pair("wing_l", "wing_r", yaw=44 - 24 * open_, roll=-30 + 44 * open_),
        **pair("hand_l", "hand_r", yaw=60 - 20 * open_, roll=0),
    }


life.cycle("idle", 3.0, tracks([
    (0, sits()), (12, sits(0.0015, 0, 2)), (16, sits(0.001, 34, 0)), (32, sits(0.0, 36, 3)), (36, sits(0.001, -8, -4)),
    (46, sits(0.0015, -10, 0)), (50, sits(0.0, -38, 2)), (62, sits(0.001, -36, 0)),
    (66, sits(0.002, -6, 6, 0.35)), (69, sits(0.0, 0, 8, 0.10)), (72, sits(0.002, 0, 4, 0.25)), (77, sits(0.0, 0, 0)),
]))

# One beat, as shares of its frames: (arm roll, arm yaw back, hand roll, hand yaw back, body lift, body pitch).
BEAT = [
    (0.00, 44, 0, 6, 6, 0.000, 1),
    (0.20, 22, -5, 14, 2, 0.003, 0),
    (0.42, -6, -7, 10, 0, 0.008, -2),
    (0.62, -34, -3, -12, 6, 0.010, -2),
    (0.74, -24, 6, -34, 34, 0.007, 1),
    (0.87, 14, 10, -30, 40, 0.002, 3),
]


def flies(roll, yaw, hand_roll, hand_yaw, lift, pitch, bank=0.0, hang=0.0):
    return {
        "body": {"rot": (pitch + hang * 0.6, 0, bank), "loc": (0, lift, 0)},
        "head": {"rot": (-pitch - hang * 0.5, 0, -bank * 0.6)},
        "tail": {"rot": (-pitch * 2 - hang * 0.4, 0, 0)},
        "feet": {"rot": (70 - hang, 0, 0), "loc": (0, 0.016 * (1 - hang / 70), 0.006)},
        **pair("wing_l", "wing_r", yaw=yaw, roll=roll),
        **pair("hand_l", "hand_r", yaw=hand_yaw, roll=hand_roll),
    }


def beats(first, count, frames, hang=0.0, deep=1.0):
    out = []
    for n in range(count):
        for share, roll, yaw, hr, hy, lift, pitch in BEAT:
            out.append((first + n * frames + share * frames, flies(roll * deep, yaw, hr, hy, lift, pitch, hang=hang)))
    return out


GLIDE = [
    (37, flies(9, 4, 1, 8, 0.003, 0)), (43, flies(5, 6, -4, 12, 0.001, -1, 5)), (50, flies(6, 5, -3, 11, 0.0, -1, 9)),
    (56, flies(8, 4, -1, 9, 0.001, 0, 3)),
]
life.cycle("move", 2.0, tracks(beats(0, 4, 8) + [(32, flies(40, 0, 6, 6, 0.000, 1))] + GLIDE))

JUMP = [
    (0, sits()),
    (2, {**sits(-0.006, 0, 8), **pair("wing_l", "wing_r", yaw=6, roll=20), **pair("hand_l", "hand_r", yaw=50, roll=0)}),
    (6, flies(66, 4, 8, 8, 0.012, 24, hang=40)),
    (9, flies(-46, -10, 4, 0, 0.050, 12, hang=20)),
    (12, flies(-10, 8, -34, 44, 0.046, 6, hang=20)),
]
life.oneshot("react", 2.0, tracks(JUMP + beats(15, 5, 9, hang=30, deep=1.15) + [(60, flies(44 * 1.15, 0, 6, 6, 0.0, 1, hang=30))]), loop_from=0.8)
life.finish()
