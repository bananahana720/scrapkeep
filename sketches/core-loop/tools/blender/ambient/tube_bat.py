"""The Dig tube bat (ambient life record, ambient_kinds.gd "tube_bat").

A small bat that hangs head down from the origin (0, 0, 0) into -Y: narrow furry body, short snout, ears as long as the
head, and wings of skin between an arm and three long fingers. Hanging, arm and hand close round the body like a coat.
Built with the wings spread flat across X; about 0.20 m from the claws to the ear tips, 0.46 m across.

Bones: root (the grip), torso (carries everything), body, head, ear_l / ear_r, feet, wing_l / wing_r (shoulder to wrist),
hand_l / hand_r (wrist and fingers).
Clips: idle (3 s: hangs, breathes, sways, one ear turns), move (1.2 s: three beats; down wide and tight, up with the wrist
first and the hand folded), react (2 s: shivers, opens the coat, lets go head first, first deep beat; from 0.8 s it flutters).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/tube_bat.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from _life import Critter, pair, tracks

life = Critter("tube_bat")

life.tube("body", "body", [(0, -0.040, 0.002), (0, -0.064, 0.0), (0, -0.095, -0.002), (0, -0.122, -0.002)], [0.013, 0.023, 0.029, 0.021],
          sides=8, subsurf=1, cap=0.7)
life.ellipsoid("body", "body_shade", (0, -0.092, 0.009), (0.024, 0.038, 0.021), subsurf=1)
life.ellipsoid("body", "cream", (0, -0.100, -0.014), (0.018, 0.028, 0.0165), subsurf=1)
life.ellipsoid("head", "body", (0, -0.143, -0.007), (0.021, 0.021, 0.021), subsurf=1, u=10)
life.ellipsoid("head", "body_shade", (0, -0.148, -0.025), (0.011, 0.0095, 0.012), subsurf=0, u=10, v=7)
life.ellipsoid("head", "eye", (0, -0.149, -0.0365), (0.0055, 0.004, 0.0035), subsurf=0, u=6, v=4)
for s, ear in ((-1, "ear_l"), (1, "ear_r")):
    life.ellipsoid("head", "eye", (0.0125 * s, -0.142, -0.0225), (0.0045, 0.0045, 0.0045), subsurf=0)
    life.ellipsoid(ear, "wing_rib", (0.0165 * s, -0.176, -0.004), (0.0105, 0.022, 0.0055), rot=(0, 0, 17 * s), subsurf=0, u=10, v=7)
    life.ellipsoid(ear, "cream", (0.0165 * s, -0.175, -0.0085), (0.006, 0.0145, 0.003), rot=(0, 0, 17 * s), subsurf=0)
    life.capsule("feet", "wing_rib", (0.010 * s, -0.045, 0.002), (0.009 * s, -0.012, 0.001), 0.0055, 0.0035, subsurf=0)
    life.capsule("feet", "wing_rib", (0.009 * s, -0.008, 0.004), (0.009 * s, -0.003, -0.008), 0.0035, 0.0025, subsurf=0)

Z = 0.006
SHOULDER, WRIST = (0.018, -0.121), (0.092, -0.142)
TIPS = [(0.232, -0.112), (0.196, -0.052), (0.138, -0.030)]  # of the three fingers, front to back
HIP = (0.012, -0.040)


def sag(a, b, n, deep):
    """From a to b with the hem drawn in between, as skin hangs between two fingers."""
    mx, my = -(b[1] - a[1]), b[0] - a[0]
    return [(a[0] + (b[0] - a[0]) * i / n + mx * deep * math.sin(math.pi * i / n), a[1] + (b[1] - a[1]) * i / n + my * deep * math.sin(math.pi * i / n)) for i in range(n + 1)]


def fan(front, hem, s, rows=2):
    """Skin from a front edge to a hem with as many points."""
    return [[((f[0] + (h[0] - f[0]) * r / rows) * s, f[1] + (h[1] - f[1]) * r / rows, Z + 0.006 * math.sin(math.pi * r / rows))
             for f, h in zip(front, hem)] for r in range(rows + 1)]


for s, arm, hand in ((-1, "wing_l", "hand_l"), (1, "wing_r", "hand_r")):
    n = 6
    front = [(SHOULDER[0] + (WRIST[0] - SHOULDER[0]) * i / n, SHOULDER[1] + (WRIST[1] - SHOULDER[1]) * i / n) for i in range(n + 1)]
    life.skin(arm, "wing", fan(front, sag(HIP, TIPS[2], n, -0.17), s))
    life.capsule(arm, "wing_rib", (SHOULDER[0] * s, SHOULDER[1], Z), (WRIST[0] * s, WRIST[1], Z), 0.0060, 0.0042, subsurf=0)
    life.capsule(arm, "wing_rib", (WRIST[0] * s, WRIST[1], Z), (TIPS[2][0] * s, TIPS[2][1], Z), 0.0036, 0.0018, subsurf=0)
    hem = [(TIPS[2][0] + 0.0005, TIPS[2][1])] + sag(TIPS[2], TIPS[1], 5, -0.16)[1:-1] + sag(TIPS[1], TIPS[0], 5, -0.13)
    near = [(WRIST[0] + (h[0] - WRIST[0]) * 0.03, WRIST[1] + (h[1] - WRIST[1]) * 0.03) for h in hem]
    life.skin(hand, "wing", fan(near, hem, s))
    life.capsule(hand, "wing_rib", (WRIST[0] * s, WRIST[1], Z), (0.178 * s, -0.140, Z), 0.0042, 0.0030, subsurf=0)
    life.capsule(hand, "wing_rib", (0.178 * s, -0.140, Z), (TIPS[0][0] * s, TIPS[0][1], Z), 0.0030, 0.0014, subsurf=0)
    life.capsule(hand, "wing_rib", (WRIST[0] * s, WRIST[1], Z), (TIPS[1][0] * s, TIPS[1][1], Z), 0.0036, 0.0016, subsurf=0)
    life.capsule(hand, "wing_rib", (WRIST[0] * s, WRIST[1], Z), (0.098 * s, -0.163, Z - 0.004), 0.0036, 0.0014, subsurf=0)  # the thumb

life.rig([
    ("root", (0, 0, 0), None),
    ("torso", (0, 0, 0), "root"),
    ("body", (0, -0.095, 0), "torso"),
    ("head", (0, -0.125, -0.002), "body"),
    ("ear_l", (-0.012, -0.158, -0.005), "head"),
    ("ear_r", (0.012, -0.158, -0.005), "head"),
    ("feet", (0, -0.045, 0.002), "body"),
    ("wing_l", (-SHOULDER[0], SHOULDER[1], Z), "body"),
    ("wing_r", (SHOULDER[0], SHOULDER[1], Z), "body"),
    ("hand_l", (-WRIST[0], WRIST[1], Z), "wing_l"),
    ("hand_r", (WRIST[0], WRIST[1], Z), "wing_r"),
])


def coat(sway=0.0, breath=0.0, open_=0.0, nod=0.0, ear=0.0):
    """Hangs. The arms stand like posts beside the body and the hands close in front; open_ from 0 to 1 spreads them."""
    shut = 1.0 - open_
    # The skin gathers as the fingers close, so a shut wing is half as wide.
    arms = pair("wing_l", "wing_r", yaw=-60 * shut)
    for pose in arms.values():
        pose["scale"] = (1 - 0.62 * shut, 1, 1)
    hands = pair("hand_l", "hand_r", yaw=-128 * shut)
    for pose in hands.values():
        pose["scale"] = (1 - 0.60 * shut, 1, 1)
    return {
        "torso": {"rot": (0, 0, sway)},
        "body": {"scale": (1 + breath, 1, 1 + breath)},
        "head": {"rot": (nod, 0, 0)},
        "ear_l": {"rot": (0, 0, 0)}, "ear_r": {"rot": (0, 0, ear)},
        "feet": {"rot": (0, 0, 0)},
        **arms,
        **hands,
    }


life.cycle("idle", 3.0, tracks([
    (0, coat(0)), (15, coat(2.2, 0.03, 0, 2)), (30, coat(0.4, 0.0, 0, 0)), (36, coat(-1.0, 0.012, 0, 0, 16)), (40, coat(-1.6, 0.02, 0, 0, -7)),
    (45, coat(-2.2, 0.03, 0.05, -4)), (52, coat(-1.6, 0.015, 0.12, -6)), (60, coat(-0.8, 0.0, 0.03, -2)), (75, coat(1.0, 0.025, 0, 3)),
]))

# Flying, the head goes first: the hanging body is laid down flat. Its front then looks at the ground.
# (share, arm up, arm back, hand up, hand back, twist, body lift, pitch)
BEAT = [
    (0.00, 46, 2, 10, 4, 0, 0.000, 0),
    (0.18, 24, -6, 22, -2, 8, 0.004, -2),
    (0.38, -8, -9, 16, -4, 10, 0.011, -4),
    (0.55, -38, -2, -4, 4, 4, 0.015, -3),
    (0.68, -30, 14, -40, 40, -8, 0.011, 1),
    (0.84, 12, 20, -34, 56, -10, 0.003, 4),
]


def flies(up, back, hand_up, hand_back, twist, lift, pitch, ears=0.0, laid=1.0):
    def limb(left, right, raised, swept, turned):
        # Laid down, the wing's plane is X and Y: up is a turn about Y, back is a turn about Z.
        return {left: {"rot": (turned, raised, -swept)}, right: {"rot": (turned, -raised, swept)}}
    return {
        "torso": {"loc": (0, -0.095 + lift, 0), "rot": (0, 0, 0)},
        "body": {"rot": (90 * laid + pitch, 0, 180 * laid), "scale": (1, 1, 1), "loc": (0, 0.095, 0)},
        "head": {"rot": (-38 * laid - pitch, 0, 0)},
        "ear_l": {"rot": (0, 0, ears)}, "ear_r": {"rot": (0, 0, -ears)},
        "feet": {"rot": (14 * laid + pitch, 0, 0)},
        **limb("wing_l", "wing_r", up, back, twist),
        **limb("hand_l", "hand_r", hand_up, hand_back, 0),
    }


def beats(first, count, frames, deep=1.0):
    return [(first + (n + b[0]) * frames, flies(b[1] * deep, *b[2:], ears=6 if n % 2 else -4)) for n in range(count) for b in BEAT]


life.cycle("move", 1.2, tracks(beats(0, 3, 12)))

DROP = [
    (0, coat(0)), (2, coat(4, 0.05)), (4, coat(-4, 0.05)), (6, coat(3, 0.02, 0.1, -10, 12)), (10, coat(0, 0.0, 1.0, -18)),
    (15, {**flies(-46, -6, 0, 0, 4, 0.010, -6), "torso": {"loc": (0, -0.13, 0), "rot": (0, 0, 0)}}),
    (19, {**flies(6, 16, -30, 44, -8, 0.0, 6), "torso": {"loc": (0, -0.11, 0), "rot": (0, 0, 0)}}),
]
life.oneshot("react", 2.0, tracks(DROP + [(24 + f, p) for f, p in beats(0, 4, 9, 1.1)] + [(60, flies(46 * 1.1, *BEAT[0][2:], ears=-4))]), loop_from=0.8)
life.finish()
