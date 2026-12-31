"""The Highdraft bighorn lamb (ambient life record, ambient_kinds.gd "bighorn_lamb").

A few weeks old: legs too long for the body, thick knees, small dark hooves, a short pale coat, a slim neck, ears as long
as the head is wide, and two dark horn buds instead of horns. About 0.70 m to the ear tips, facing Godot -Z, origin on
the ground.

Bones: root, body, neck, head, jaw, ear_l / ear_r, tail, and for each leg an upper and a lower bone (leg_fl, shin_fl, ...).
Clips: idle (3 s: chews, looks round, one ear turns, shifts its weight), move (1 s: one bound: off the hind legs, long in
the air, down on the front ones, the hind legs swing under), react (2 s: starts, skips straight up from four stiff legs,
lands and folds down flat; the hold from 0.8 s only breathes).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/bighorn_lamb.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from _life import Critter, tracks

life = Critter("bighorn_lamb")

# The barrel, the shoulder, the high round rump, and a pale belly and seat.
life.tube("body", "wool", [(0, 0.395, -0.145), (0, 0.388, -0.080), (0, 0.382, 0.010), (0, 0.392, 0.100), (0, 0.392, 0.165)],
          [0.070, 0.090, 0.093, 0.095, 0.070], sides=10, subsurf=1, cap=0.7)
life.ellipsoid("body", "wool_shade", (0, 0.350, 0.000), (0.074, 0.068, 0.150), subsurf=0, u=12, v=8)
life.ellipsoid("body", "cream", (0, 0.398, 0.200), (0.052, 0.058, 0.034), subsurf=0, u=12, v=8)
for s in (-1, 1):
    life.ellipsoid("body", "wool", (0.052 * s, 0.360, -0.115), (0.044, 0.078, 0.060), subsurf=0, u=12, v=8)
    life.ellipsoid("body", "wool", (0.054 * s, 0.362, 0.130), (0.050, 0.086, 0.076), rot=(-14, 0, 0), subsurf=0, u=12, v=8)

life.tube("neck", "wool", [(0, 0.375, -0.105), (0, 0.415, -0.150), (0, 0.475, -0.187), (0, 0.545, -0.210)], [0.060, 0.064, 0.050, 0.041], sides=12, subsurf=0, cap=0.6)
life.ellipsoid("neck", "wool_shade", (0, 0.425, -0.196), (0.030, 0.058, 0.026), rot=(-22, 0, 0), subsurf=0, u=12, v=8)

life.ellipsoid("head", "wool", (0, 0.568, -0.222), (0.051, 0.050, 0.060), subsurf=0, u=12, v=8)
life.ellipsoid("head", "face", (0, 0.545, -0.283), (0.032, 0.031, 0.052), rot=(16, 0, 0), subsurf=0, u=12, v=8)
life.ellipsoid("head", "cream", (0, 0.533, -0.318), (0.026, 0.022, 0.024), subsurf=0, u=12, v=8)
life.ellipsoid("head", "eye", (0, 0.541, -0.338), (0.013, 0.009, 0.008), subsurf=0)
life.ellipsoid("jaw", "cream", (0, 0.520, -0.292), (0.020, 0.013, 0.036), rot=(12, 0, 0), subsurf=0)
life.ellipsoid("head", "wool_shade", (0, 0.612, -0.226), (0.026, 0.017, 0.030), subsurf=0, u=12, v=8)
for s, ear in ((-1, "ear_l"), (1, "ear_r")):
    life.ellipsoid("head", "eye", (0.0415 * s, 0.572, -0.252), (0.0105, 0.0135, 0.0135), subsurf=0)
    life.capsule("head", "horn_groove", (0.021 * s, 0.606, -0.214), (0.026 * s, 0.640, -0.208), 0.0115, 0.0055, subsurf=0)
    life.ellipsoid(ear, "wool", (0.088 * s, 0.618, -0.196), (0.050, 0.025, 0.010), rot=(0, 18 * s, 32 * s), subsurf=0, u=12, v=8)
    life.ellipsoid(ear, "face_dark", (0.089 * s, 0.618, -0.2045), (0.036, 0.0155, 0.0045), rot=(0, 18 * s, 32 * s), subsurf=0)

life.tube("tail", "wool", [(0, 0.425, 0.205), (0, 0.395, 0.236), (0, 0.352, 0.243)], [0.017, 0.019, 0.010], sides=7, subsurf=0)

# hip or shoulder, knee or hock, ankle, hoof
FRONT = [(0.330, -0.118), (0.190, -0.124), (0.045, -0.118)]
HIND = [(0.330, 0.140), (0.196, 0.196), (0.045, 0.166)]
LEGS = {"fl": (-0.056, FRONT), "fr": (0.056, FRONT), "bl": (-0.060, HIND), "br": (0.060, HIND)}
bones = []
for leg, (x, (hip, knee, ankle)) in LEGS.items():
    thick = 0.030 if leg[0] == "f" else 0.034
    life.capsule("leg_" + leg, "wool", (x, *hip), (x, *knee), thick, 0.0185, subsurf=0, u=8)
    life.ellipsoid("leg_" + leg, "wool_shade", (x, *knee), (0.0215, 0.0245, 0.0225), subsurf=0, u=12, v=8)
    life.capsule("shin_" + leg, "wool", (x, *knee), (x, *ankle), 0.0165, 0.0135, subsurf=0, u=8)
    life.lathe("shin_" + leg, "hoof", (x, 0.0, ankle[1] - 0.006), [(0.022, 0.001), (0.023, 0.008), (0.0185, 0.034), (0.014, 0.042)], sides=8)
    bones += [("leg_" + leg, (x, *hip), "body"), ("shin_" + leg, (x, *knee), "leg_" + leg)]

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.36, 0.02), "root"),
    ("neck", (0, 0.405, -0.135), "body"),
    ("head", (0, 0.540, -0.205), "neck"),
    ("jaw", (0, 0.530, -0.262), "head"),
    ("ear_l", (-0.044, 0.592, -0.205), "head"),
    ("ear_r", (0.044, 0.592, -0.205), "head"),
    ("tail", (0, 0.420, 0.205), "body"),
] + bones)


def pose(y=0.0, pitch=0.0, roll=0.0, neck=0.0, head=0.0, look=0.0, jaw=0.0, ears=(0.0, 0.0), tail=0.0,
         front=(0.0, 0.0), hind=(0.0, 0.0), apart=0.0, breath=0.0, side=0.0):
    """front and hind: (hip, knee) in degrees, a plus swings the foot back; `apart` lets the right legs trail the left."""
    out = {
        "body": {"loc": (side, y, 0), "rot": (pitch, 0, roll), "scale": (1 + breath, 1 + breath * 0.6, 1)},
        "neck": {"rot": (neck, look * 0.45, 0)},
        "head": {"rot": (head, look * 0.55, 0)},
        "jaw": {"rot": (jaw, 0, 0)},
        "ear_l": {"rot": (0, ears[0], -ears[0] * 0.5)},
        "ear_r": {"rot": (0, -ears[1], ears[1] * 0.5)},
        "tail": {"rot": (tail, 0, 0)},
    }
    for leg in LEGS:
        hip, knee = front if leg[0] == "f" else hind
        lag = apart if leg[1] == "r" else 0.0
        out["leg_" + leg] = {"rot": (-hip - lag - pitch, 0, -roll)}
        out["shin_" + leg] = {"rot": (-knee, 0, 0)}
    return out


life.cycle("idle", 3.0, tracks([
    (0, pose()), (8, pose(jaw=-9, breath=0.008)), (15, pose(jaw=0, look=20, breath=0.015, side=0.003, roll=0.6)),
    (23, pose(jaw=-9, look=27, ears=(26, 0), breath=0.006, side=0.005, roll=1.0)), (27, pose(look=28, ears=(-6, 0), side=0.005, roll=1.0)),
    (38, pose(jaw=-9, look=26, neck=-2, breath=0.012, side=0.003, roll=0.6)), (46, pose(look=-6, neck=-7, head=-4, tail=-14, breath=0.015)),
    (50, pose(look=-16, neck=-8, head=-5, tail=12, ears=(0, 18), breath=0.010)), (54, pose(look=-20, neck=-7, head=-6, tail=-12, ears=(0, 4))),
    (66, pose(jaw=-8, look=-18, neck=-3, breath=0.012, side=-0.004, roll=-0.8)), (78, pose(jaw=0, look=-4, breath=0.006, side=-0.002, roll=-0.3)),
    (84, pose(jaw=-6, look=0)),
]))

life.cycle("move", 1.0, tracks([
    (0, pose(-0.050, 7, 0, 5, -8, ears=(8, 8), front=(-26, 74), hind=(-24, -34))),   # gathered over the hind legs
    (4, pose(0.030, 13, 0, -4, -8, ears=(26, 26), tail=-22, front=(-46, 88), hind=(26, 4), apart=5)),  # pushed off
    (9, pose(0.105, 3, 0, -8, 4, ears=(34, 34), tail=-30, front=(-40, 40), hind=(48, 0), apart=8)),  # long in the air
    (14, pose(0.090, -8, 0, 0, 10, ears=(16, 16), tail=-14, front=(-32, 4), hind=(40, 20), apart=6)),  # reaches down
    (18, pose(0.000, -11, 0, 9, 6, ears=(-10, -10), tail=4, front=(-4, 2), hind=(14, 56), apart=6)),  # front feet take it
    (23, pose(-0.022, -4, 0, 12, -2, ears=(-6, -6), tail=10, front=(26, 8), hind=(-30, 30), apart=4)),  # hind legs swing under
    (27, pose(-0.044, 3, 0, 8, -6, ears=(2, 2), tail=4, front=(6, 62), hind=(-34, -18), apart=2)),
]))

FLAT = dict(y=-0.215, neck=16, head=-6, ears=(38, 38), tail=8, front=(-78, 146), hind=(-62, -112))
life.oneshot("react", 2.0, tracks([
    (0, pose()), (3, pose(-0.030, 0, 0, -10, 6, ears=(-18, -18), front=(-10, 22), hind=(-12, -20))),
    (7, pose(0.110, 2, 0, -12, 2, ears=(20, 20), tail=-34, front=(3, 2), hind=(4, 2), apart=3)),
    (11, pose(0.085, -2, 0, -6, 4, ears=(30, 30), tail=-28, front=(-2, 3), hind=(-2, 2))),
    (15, pose(-0.050, 0, 0, 10, -4, ears=(4, 4), front=(-26, 52), hind=(-26, -42))),
    (21, pose(**FLAT)), (24, pose(**FLAT)), (42, pose(**{**FLAT, "breath": 0.03, "neck": 14})), (57, pose(**FLAT)), (60, pose(**FLAT)),
]), loop_from=0.8)
life.finish()
