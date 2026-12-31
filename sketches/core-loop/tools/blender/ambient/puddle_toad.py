"""The Spillway puddle toad (ambient life record, ambient_kinds.gd "puddle_toad").

A desert toad that sits: chest up on two bent front legs with the toes turned in, a round low back with warts in two rows, a
gland behind each eye, a mouth as wide as the head, a pale throat, and two long hind legs folded flat under the flanks.
0.24 m to the eye tops, facing Godot -Z, origin on the ground.

Bones: root, body, throat, eye_l / eye_r, and for each side arm_, hand_ (front) and leg_, shin_, foot_ (hind).
Clips: idle (2.4 s: the throat beats, one slow blink, a small turn), move (1.2 s: two hops of 0.48 m; while the feet are on
the ground the root goes back as fast as the toad travels, so a hop has a stand in it), react (2 s: starts, then presses
itself flat with the eyes drawn in; the hold from 0.8 s only breathes).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/puddle_toad.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from _life import Critter, tracks

life = Critter("puddle_toad")

SPINE = [(0.066, 0.120, 0.050), (0.092, 0.070, 0.082), (0.108, 0.000, 0.092), (0.132, -0.060, 0.076), (0.152, -0.100, 0.052)]
life.tube("body", "body", [(0, y, z) for y, z, _r in SPINE], [r for _y, _z, r in SPINE], sides=10, subsurf=1, cap=0.7)
life.ellipsoid("body", "belly", (0, 0.082, -0.010), (0.080, 0.066, 0.095), rot=(16, 0, 0), subsurf=0, u=14, v=8)


def on_back(along, turn):
    """A point on the skin: how far along the spine (0 rump, 1 neck), degrees from the top line."""
    f = along * (len(SPINE) - 1)
    i = min(int(f), len(SPINE) - 2)
    y, z, r = (SPINE[i][k] + (SPINE[i + 1][k] - SPINE[i][k]) * (f - i) for k in range(3))
    a = math.radians(turn)
    return (math.sin(a) * r, y + math.cos(a) * r * 0.94, z + math.cos(a) * r * 0.28)


for along, turn, size in ((0.18, 24, 0.013), (0.34, 20, 0.016), (0.50, 22, 0.015), (0.66, 20, 0.013), (0.26, 52, 0.014), (0.44, 54, 0.016), (0.60, 50, 0.012),
                          (0.36, 80, 0.012), (0.54, 78, 0.012)):
    for s in (-1, 1):
        life.ellipsoid("body", "spots" if size > 0.0135 else "spot_dark", on_back(along, turn * s), (size, size * 0.55, size * 1.1), rot=(12, 0, -turn * s), subsurf=0, u=7, v=4)

# The head: flat and wide, the jaw line, the pale throat.
life.ellipsoid("body", "body", (0, 0.160, -0.112), (0.080, 0.044, 0.066), rot=(-4, 0, 0), subsurf=0, u=14, v=8)
life.tube("body", "eye", [(-0.076, 0.157, -0.096), (-0.062, 0.146, -0.146), (-0.030, 0.143, -0.170), (0, 0.142, -0.177), (0.030, 0.143, -0.170), (0.062, 0.146, -0.146), (0.076, 0.157, -0.096)],
          [0.002, 0.0032, 0.0034, 0.0034, 0.0034, 0.0032, 0.002], sides=5, subsurf=0)
life.ellipsoid("throat", "cream", (0, 0.128, -0.112), (0.064, 0.036, 0.054), subsurf=0, u=14, v=8)
for s, eye in ((-1, "eye_l"), (1, "eye_r")):
    life.ellipsoid("body", "spots", (0.060 * s, 0.182, -0.050), (0.017, 0.013, 0.031), rot=(10, -14 * s, -24 * s), subsurf=0, u=10, v=6)
    life.ellipsoid("body", "eye", (0.014 * s, 0.170, -0.174), (0.004, 0.003, 0.003), subsurf=0, u=6, v=4)
    life.ellipsoid(eye, "body", (0.049 * s, 0.200, -0.105), (0.032, 0.040, 0.036), subsurf=0, u=10, v=6)
    life.ellipsoid(eye, "cream", (0.061 * s, 0.200, -0.118), (0.0225, 0.0225, 0.0245), subsurf=0, u=10, v=6)
    life.ellipsoid(eye, "eye", (0.066 * s, 0.200, -0.1235), (0.0200, 0.0150, 0.0215), subsurf=0, u=10, v=6)

# (x, height, z). Front: shoulder, elbow, wrist. Hind: hip, knee, ankle, ball of the foot.
ARM = [(0.066, 0.105, -0.058), (0.112, 0.066, -0.040), (0.098, 0.014, -0.082)]
LEG = [(0.058, 0.060, 0.098), (0.108, 0.066, 0.000), (0.112, 0.026, 0.092), (0.128, 0.010, 0.010)]
bones = []
for s, side in ((-1, "l"), (1, "r")):
    a, b, c = [(x * s, y, z) for x, y, z in ARM]
    life.capsule("arm_" + side, "body", a, b, 0.030, 0.022, subsurf=0, u=8, v=6)
    life.capsule("hand_" + side, "body_shade", b, c, 0.022, 0.014, subsurf=0, u=8, v=4)
    for dx, dz in ((-0.034, -0.016), (-0.022, -0.036), (0.000, -0.042), (0.020, -0.030)):
        life.capsule("hand_" + side, "body_shade", (c[0], 0.010, c[2]), (c[0] + dx * s, 0.006, c[2] + dz), 0.009, 0.006, subsurf=0, u=5, v=3)
    h, k, e, t = [(x * s, y, z) for x, y, z in LEG]
    life.capsule("leg_" + side, "body", h, k, 0.042, 0.030, subsurf=0, u=9, v=6)
    life.ellipsoid("leg_" + side, "spots", (0.128 * s, 0.076, 0.040), (0.012, 0.013, 0.018), rot=(0, 24 * s, -40 * s), subsurf=0, u=8, v=5)
    life.capsule("shin_" + side, "body_shade", k, e, 0.028, 0.017, subsurf=0, u=8, v=6)
    life.capsule("foot_" + side, "body_shade", (e[0], 0.016, e[2]), t, 0.016, 0.011, subsurf=0, u=8, v=4)
    for dx, dz in ((-0.014, -0.030), (0.004, -0.046), (0.024, -0.034)):
        life.capsule("foot_" + side, "body_shade", t, (t[0] + dx * s, 0.006, t[2] + dz), 0.009, 0.006, subsurf=0, u=5, v=3)
    bones += [("arm_" + side, a, "body"), ("hand_" + side, b, "arm_" + side),
              ("leg_" + side, h, "body"), ("shin_" + side, k, "leg_" + side), ("foot_" + side, e, "shin_" + side)]

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.070, 0.090), "root"),
    ("throat", (0, 0.140, -0.100), "body"),
    ("eye_l", (-0.049, 0.185, -0.105), "body"),
    ("eye_r", (0.049, 0.185, -0.105), "body"),
] + bones)


def pose(y=0.0, z=0.0, pitch=0.0, yaw=0.0, throat=0.0, blink=0.0, wide=0.0, arm=(0.0, 0.0), leg=(0.0, 0.0, 0.0), spread=0.0):
    """pitch: plus lifts the chest. arm: shoulder and elbow, plus swings forward. leg: how far thigh, shin and foot have turned
    in the world from the folded sit, minus opens to the back. The body's own pitch is taken out of both."""
    out = {
        "root": {"loc": (0, 0, z)},
        "body": {"loc": (0, y, 0), "rot": (pitch, yaw, 0), "scale": (1 + wide, 1 - wide * 0.8, 1 + wide * 0.4)},
        "throat": {"scale": (1 + throat * 0.4, 1 + throat, 1 + throat * 0.4)},
    }
    for s, side in ((-1, "l"), (1, "r")):
        out["eye_" + side] = {"loc": (0, -0.024 * blink, 0), "scale": (1, 1 - 0.45 * blink, 1)}
        out["arm_" + side] = {"rot": (arm[0] - pitch, 0, spread * s)}
        out["hand_" + side] = {"rot": (arm[1], 0, -spread * s)}
        out["leg_" + side] = {"rot": (leg[0] - pitch, 0, 0)}
        out["shin_" + side] = {"rot": (leg[1] - leg[0], 0, 0)}
        out["foot_" + side] = {"rot": (leg[2] - leg[1], 0, 0)}
    return out


life.cycle("idle", 2.4, tracks([
    (0, pose()), (6, pose(throat=0.22)), (11, pose()), (17, pose(throat=0.24, yaw=2)), (22, pose(yaw=5)), (28, pose(throat=0.2, yaw=6)),
    (33, pose(yaw=6, blink=0.1)), (37, pose(yaw=6, blink=1.0, throat=0.1)), (41, pose(yaw=5, blink=0.9)), (46, pose(yaw=3, throat=0.22)), (52, pose(yaw=1)),
    (59, pose(yaw=-1, throat=0.22, pitch=1)), (66, pose()),
]))

# Two hops a clip at 0.8 m a second. On the ground the root goes back with the ground, in the air it catches up.
HOP, SPEED, GROUND = 18, 0.8, 8


def drift(frame):
    f = (frame + GROUND / 2) % HOP
    lost = GROUND / 30 * SPEED
    return -lost / 2 + lost * f / GROUND if f <= GROUND else lost / 2 - lost * (f - GROUND) / (HOP - GROUND)


KEYS = [
    (0, dict(y=-0.008, pitch=-8, wide=0.05, blink=0.3, arm=(-4, 8), leg=(6, 0, 0), spread=36)),  # pressed down, ready
    (2, dict(y=0.070, pitch=10, arm=(-14, 12), leg=(-36, -18, -20))),  # the chest lifts first
    (3, dict(y=0.155, pitch=17, wide=-0.02, arm=(-28, 19), leg=(-72, -34, -64))),
    (4, dict(y=0.163, pitch=23, wide=-0.04, arm=(-42, 26), leg=(-122, -20, -104))),  # stretched from the toes
    (6, dict(y=0.166, pitch=18, wide=-0.05, blink=0.6, arm=(-72, 30), leg=(-138, 0, -150))),  # off the ground, straight behind
    (8, dict(y=0.187, pitch=5, wide=-0.03, blink=0.6, arm=(-34, 26), leg=(-90, -26, -112))),  # the top
    (10, dict(y=0.154, pitch=-9, arm=(24, 14), leg=(-34, -8, -30))),  # arms reach down, legs fold
    (12, dict(y=0.080, pitch=-16, arm=(34, 2), leg=(-10, 4, -10))),
    (14, dict(y=0.030, pitch=-14, wide=0.03, blink=0.3, arm=(12, -4), leg=(2, 4, -4), spread=14)),  # hands take it, feet come in behind them
    (16, dict(y=-0.008, pitch=-6, wide=0.07, blink=0.3, arm=(-2, 4), leg=(6, 0, 0), spread=36)),  # the belly gives
]
hops = [(HOP * n + at, pose(z=drift(at), **keys)) for n in range(2) for at, keys in KEYS]
life.cycle("move", 1.2, tracks(hops))

FLAT = dict(y=0.004, pitch=-17, wide=0.16, blink=1.0, arm=(20, 34), leg=(8, 0, 0), spread=30)
life.oneshot("react", 2.0, tracks([
    (0, pose()), (3, pose(y=0.020, pitch=7, throat=0.3, arm=(4, -6), leg=(-10, 4, 0))), (7, pose(y=0.012, pitch=4, throat=0.35, arm=(4, -4), leg=(-6, 2, 0))),
    (13, pose(**{**FLAT, "y": 0.002, "wide": 0.19})), (18, pose(**FLAT)), (24, pose(**FLAT)), (42, pose(**{**FLAT, "wide": 0.185})), (57, pose(**FLAT)), (60, pose(**FLAT)),
]), loop_from=0.8)

life.finish()
