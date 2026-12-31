"""The Dig horned lizard (ambient life record, ambient_kinds.gd "horned_lizard").

A broad flattened desert pancake-saucer reptile in sun-baked sandstone-ochre with flush cinnamon-sand dorsal bands,
warm parchment belly rim, four straight splayed stubby tripod legs with tiny clay toe nubs, a short tapered banded
tail, a broad rounded frog-like head with seven clay-coloured horns pointing back plus 3 matching
flank spines per side, and huge wide-set eyes ringed in bright parchment-cream sclera over a pale cream chin.
About 0.14 m tall to the crown, facing Godot -Z, origin on the ground.

Bones: root, body (flank spines, dorsal bands, belly), head (horns, eyes), throat (cream chin), tail, tip,
and for each leg an upper and a lower bone (leg_fl, shin_fl, ...).
Clips: idle (2.4 s), move (1.2 s: five steps; the legs sweep flat, out to the side, two opposite ones together, and the
body and tail bend the other way), react (2.0 s: puffs up on stiff legs, then presses itself flat; hold from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/horned_lizard.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
from _life import Critter, _B, _m, tracks

life = Critter("horned_lizard")

# Broad smooth domed desert pancake-saucer carapace with FLUSH painted cinnamon-sand dorsal bands (zero armadillo ribs!)
bp = life.part("body")
with bp.region(bevel=0, subsurf=1, detail=1):
    r = bmesh.ops.create_uvsphere(bp.bm, u_segments=12, v_segments=8, radius=1.0,
                                  matrix=_B @ _m((0, 0.056, 0.0), (0, 0, 0), (0.092, 0.044, 0.098)))
    bp.bm.verts.index_update()
    bp.bm.faces.index_update()
    faces = sorted({f for v in r["verts"] for f in v.link_faces}, key=lambda f: f.index)
    bands = []
    for f in faces:
        c = f.calc_center_median()
        # Blender space: x=Godot x, y=-Godot z, z=Godot y
        gz, gy = -c.y, (c.z - 0.056) / 0.044
        if gy > 0.15 and ((-0.046 <= gz <= -0.020) or (0.002 <= gz <= 0.026) or (0.046 <= gz <= 0.068)):
            bands.append(f)
    bp.paint(faces, "critter", life.col("body"))
    bp.paint(bands, "critter", life.col("body_shade"))
life.ellipsoid("body", "belly", (0, 0.032, -0.004), (0.076, 0.026, 0.084), subsurf=0, u=10, v=5)
# 3 bold terracotta-clay flank fringe bead-horns protruding along each side of the saucer body
for i, z in enumerate((-0.036, 0.006, 0.046)):
    for s in (-1, 1):
        r = 0.015 - 0.0015 * i
        life.capsule("body", "nubs", (0.080 * s, 0.056, z), (0.108 * s, 0.060, z + 0.012), r * 0.80, 0.0025, subsurf=0, u=7, v=4)
        life.ellipsoid("body", "nub_dark", (0.078 * s, 0.056, z), (r * 0.68, r * 0.70, r * 0.72), subsurf=0, u=6, v=3)

# The tail in two parts, so that its end can trail.
life.banded_tube("tail", ["body", "body_shade", "body"],
                 [(0, 0.042, 0.080), (0, 0.037, 0.108), (0, 0.032, 0.130), (0, 0.028, 0.148)],
                 [0.030, 0.023, 0.018, 0.0140], sides=9, subsurf=0, cap=0.9)
life.banded_tube("tip", ["body_shade", "body", "body_shade"],
                 [(0, 0.028, 0.146), (0, 0.023, 0.168), (0, 0.018, 0.190), (0, 0.014, 0.212)],
                 [0.0140, 0.0110, 0.0080, 0.0040], sides=9, subsurf=0, cap=0.9)

# Broad rounded frog-like head angled slightly up, smooth blended pale cream chin, big sclera-ringed eyes & 7-bead tiara
life.ellipsoid("head", "body", (0, 0.082, -0.094), (0.060, 0.044, 0.052), rot=(8, 0, 0), subsurf=1, u=10, v=6)
life.ellipsoid("throat", "cream", (0, 0.062, -0.112), (0.046, 0.024, 0.036), subsurf=0, u=9, v=5)
life.tube("head", "body_shade",
          [(-0.036, 0.076, -0.126), (0.0, 0.074, -0.141), (0.036, 0.076, -0.126)],
          [0.0022, 0.0025, 0.0022], sides=5, subsurf=0, cap=0.7)
for s in (-1, 1):
    # Prominent bright parchment-cream sclera dome behind glossy dark pupil + tiny catchlight
    life.ellipsoid("head", "cream", (0.038 * s, 0.098, -0.120), (0.0185, 0.0185, 0.0135), subsurf=0, u=9, v=5)
    life.ellipsoid("head", "eye", (0.039 * s, 0.099, -0.128), (0.0145, 0.0155, 0.0115), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.044 * s, 0.105, -0.137), (0.0044, 0.0047, 0.0034), subsurf=0, u=5, v=3)

# Seven horns round the back of the head, pointing back and out
CROWN = (
    (0.0, 0.122, -0.080, 0.0140),
    (0.026, 0.117, -0.079, 0.0140), (-0.026, 0.117, -0.079, 0.0140),
    (0.048, 0.106, -0.076, 0.0130), (-0.048, 0.106, -0.076, 0.0130),
    (0.062, 0.094, -0.074, 0.0115), (-0.062, 0.094, -0.074, 0.0115),
)
for x, y, z, r in CROWN:
    out = 0.55 * x / 0.062
    tip = (x + 0.030 * out, y - 0.002 + 0.010 * (1 - abs(out)), z + 0.040 - 0.012 * abs(out))
    life.capsule("head", "nub_dark", (x * 0.92, y - 0.010, z - 0.004), (x, y - 0.004, z + 0.008), r * 0.98, r * 0.80, subsurf=0, u=8, v=4)
    life.capsule("head", "nubs", (x, y - 0.004, z + 0.008), tip, r * 0.78, 0.0022, subsurf=0, u=8, v=4)

# Four legs out to the side: a thick upper leg, flat out, and a lower leg down to five toes.
FRONT = [(0.060, 0.048, -0.056), (0.106, 0.043, -0.052), (0.122, 0.010, -0.064)]
HIND = [(0.058, 0.046, 0.058), (0.110, 0.042, 0.052), (0.122, 0.010, 0.068)]
LEGS = {"fl": (-1, FRONT), "fr": (1, FRONT), "bl": (-1, HIND), "br": (1, HIND)}
bones = []
for leg, (s, joints) in LEGS.items():
    hip, knee, foot = [(x * s, y, z) for x, y, z in joints]
    life.capsule("leg_" + leg, "body", hip, knee, 0.021, 0.0145, subsurf=0, u=8, v=5)
    life.capsule("shin_" + leg, "body_shade", knee, foot, 0.0135, 0.0095, subsurf=0, u=8, v=5)
    for turn in (-62, -24, 14, 54):
        a = math.radians(turn)
        life.capsule("shin_" + leg, "nub_dark", foot, (foot[0] + 0.024 * math.cos(a) * s, 0.0045, foot[2] - 0.004 + 0.024 * math.sin(a)), 0.0062, 0.0040, subsurf=0, u=5, v=3)
    bones += [("leg_" + leg, hip, "body"), ("shin_" + leg, knee, "leg_" + leg)]

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.050, 0.0), "root"),
    ("head", (0, 0.07, -0.07), "body"),
    ("throat", (0, 0.065, -0.1), "head"),
    ("tail", (0, 0.04, 0.085), "body"),
    ("tip", (0, 0.028, 0.146), "tail"),
] + bones)


def pose(y=0.0, pitch=0.0, yaw=0.0, roll=0.0, head=(0.0, 0.0, 0.0), throat=0.0, tail=(0.0, 0.0), puff=0.0, legs=None):
    """head: pitch, yaw, tilt. tail: the root's turn and the end's. puff: plus rounds the body, minus flattens it. legs: leg ->
    (sweep: plus sends the foot forward, lift of the upper leg, how far the lower leg opens outward), in the world."""
    out = {
        "body": {"loc": (0, y, 0), "rot": (pitch, yaw, roll), "scale": (1 + 0.5 * abs(puff), 1 + puff, 1 + 0.3 * abs(puff))},
        "head": {"rot": (head[0] - pitch * 0.6, head[1], head[2] - roll)},
        "throat": {"scale": (1 + throat * 0.5, 1 + throat, 1 + throat * 0.5)},
        "tail": {"rot": (-pitch * 0.8, tail[0], -roll)},
        "tip": {"rot": (0, tail[1], 0)},
    }
    for leg, (s, _joints) in LEGS.items():
        sweep, lift, open_ = (legs or {}).get(leg, (0.0, 0.0, 0.0))
        out["leg_" + leg] = {"rot": (-pitch, sweep * s - yaw, lift * s - roll)}
        out["shin_" + leg] = {"rot": (0, 0, (open_ - lift) * s)}
    return out


life.cycle("idle", 2.4, tracks([
    (0, pose()), (5, pose(throat=0.28, puff=0.02)), (10, pose(head=(0, 14, 2), tail=(3, 5))), (14, pose(head=(2, 20, 4), throat=0.28, puff=0.02, tail=(5, 10))),
    (24, pose(head=(3, 21, 4), tail=(6, 12))), (29, pose(head=(0, 12, 2), throat=0.28, puff=0.02, tail=(3, 8))), (36, pose(head=(0, -6, -1), tail=(-2, -2))),
    (41, pose(head=(4, -18, -3), throat=0.28, puff=0.02, tail=(-5, -9))), (52, pose(head=(5, -20, -3), tail=(-6, -12))), (58, pose(head=(1, -10, -1), throat=0.2, tail=(-3, -7))),
    (66, pose(tail=(0, -2))),
]))

# Five strides a clip. Opposite legs go together; a foot stands for half the stride and goes back evenly.
STRIDES, SWEEP = 5, 34


def step(phase):
    p = phase % 1.0
    if p < 0.5:
        return (SWEEP * (1 - 4 * p), 0.0, 0.0)
    q = (p - 0.5) * 2
    return (-SWEEP * math.cos(math.pi * q), 26 * math.sin(math.pi * q), 30 * math.sin(math.pi * q))


frames = []
for i in range(36):
    f = i / 36 * STRIDES
    a, b = step(f), step(f + 0.5)
    bend = math.cos(math.tau * f)
    late = math.cos(math.tau * (f - 0.16))
    later = math.cos(math.tau * (f - 0.32))
    frames.append((i, pose(y=0.004 + 0.002 * math.cos(2 * math.tau * f), yaw=-8 * bend, roll=2.5 * bend, head=(0, 7 * bend, 0),
                           tail=(13 * late, 17 * later), legs={"fl": a, "br": a, "fr": b, "bl": b})))
life.cycle("move", 1.2, tracks(frames))

STIFF = {leg: (0, -12, 6) for leg in LEGS}
WIDE = {leg: (10 if leg[0] == "f" else -14, 6, 40) for leg in LEGS}
FLAT = dict(y=-0.022, puff=-0.38, head=(-8, 0, 0), throat=-0.2, tail=(0, 0), legs=WIDE)
life.oneshot("react", 2.0, tracks([
    (0, pose()), (4, pose(y=0.016, puff=0.10, head=(8, 0, 0), throat=0.2, legs=STIFF)), (9, pose(y=0.020, pitch=2, puff=0.24, head=(12, 0, 0), throat=0.3, tail=(6, 10), legs=STIFF)),
    (14, pose(y=0.019, pitch=2, puff=0.22, head=(12, 0, 0), throat=0.28, tail=(-6, -10), legs=STIFF)), (20, pose(**{**FLAT, "y": -0.025})), (24, pose(**FLAT)),
    (42, pose(**{**FLAT, "puff": -0.34})), (57, pose(**FLAT)), (60, pose(**FLAT)),
]), loop_from=0.8)

life.finish()
