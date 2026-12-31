"""The Spillway dusk quail (ambient life record, ambient_kinds.gd "dusk_quail").

A plump upright-chested desert quail in warm dove-taupe and shaded umber feathers with a soft buff belly, crisp cream
throat bib and California-quail cheek/eyebrow arcs framing a dark umber face mask, layered scalloped folded wings, a
short tapered wedge tail, thin taupe legs with 3 splayed forward toes + rear hallux, and the signature forward-curling
teardrop comma-plume. 0.32 m tall to the plume crest, facing Godot -Z, origin on the ground.

Bones: root, body (tail and layered wings ride it), head (mask, face arcs, beak, eyes), plume (child of head), and for each
side leg_ (down to the heel), shin_ and toes_.
Clips: idle (2.0 s: breathing, two pecks at the ground), move (1.2 s: four strides of 0.48 m, a run low on bent legs; the
body stays level and the head holds still), react (2.0 s: stretches up to look, then sits down on its folded legs with the
neck drawn in; the hold from 0.8 s only breathes).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/dusk_quail.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
from _life import Critter, _B, _m, tracks

life = Critter("dusk_quail")

# Plump upright teardrop torso + continuous plump neck bridging seamlessly into head (zero decapitated air gap!)
life.ellipsoid("body", "body", (0, 0.122, -0.004), (0.076, 0.074, 0.094), rot=(-10, 0, 0), subsurf=1, u=10, v=6)
life.ellipsoid("body", "body_shade", (0, 0.148, 0.016), (0.062, 0.042, 0.072), rot=(-14, 0, 0), subsurf=0, u=10, v=6)
life.ellipsoid("body", "belly", (0, 0.088, -0.022), (0.062, 0.048, 0.074), rot=(-14, 0, 0), subsurf=0, u=10, v=6)
life.ellipsoid("body", "cream", (0, 0.130, -0.066), (0.046, 0.044, 0.036), rot=(-18, 0, 0), subsurf=0, u=10, v=6)
# Continuous plump dove-taupe neck + cream throat bridge connecting torso smoothly into head from every angle
life.tube("body", "body", [(0, 0.132, -0.028), (0, 0.166, -0.048), (0, 0.198, -0.058)],
          [0.056, 0.044, 0.036], sides=10, subsurf=0, cap=0.8)
life.tube("body", "cream", [(0, 0.138, -0.066), (0, 0.168, -0.074), (0, 0.190, -0.074)],
          [0.034, 0.028, 0.022], sides=8, subsurf=0, cap=0.7)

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

# Smooth sculpted head with flush painted crown, dark mask & cream brow/cheek band (zero stepped cap or pasted twigs!)
HC, HR = (0, 0.212, -0.060), (0.044, 0.042, 0.046)
hp = life.part("head")
with hp.region(bevel=0, subsurf=0, detail=1):
    # rot=(90,0,0) puts poles along Godot +-Y -> razor-smooth horizontal crown & cream brow rings (zero eye notch!)
    r = bmesh.ops.create_uvsphere(hp.bm, u_segments=20, v_segments=14, radius=1.0,
                                  matrix=_B @ _m(HC, (90, 0, 0), (HR[0], HR[2], HR[1])))
    hp.bm.verts.index_update()
    hp.bm.faces.index_update()
    faces = sorted({f for v in r["verts"] for f in v.link_faces}, key=lambda f: f.index)
    crown, mask, cream_arc = [], [], []
    for f in faces:
        c = f.calc_center_median()
        gx = (c.x - HC[0]) / HR[0]
        gy = (c.z - HC[1]) / HR[1]
        gz = (-c.y - HC[2]) / HR[2]
        if gy > 0.42:
            crown.append(f)
        elif gz < -0.35 and -0.45 <= gy <= 0.25 and abs(gx) < 0.72:
            mask.append(f)
        elif gz < -0.10 and ((0.25 < gy <= 0.44 and abs(gx) > 0.22) or (-0.62 <= gy < -0.35)):
            cream_arc.append(f)
    hp.paint(faces, "critter", life.col("body"))
    hp.paint(crown, "critter", life.col("body_shade"))
    hp.paint(mask, "critter", life.col("plume"))
    hp.paint(cream_arc, "critter", life.col("cream"))
for s in (-1, 1):
    # Expressive dark espresso eye with small flush cream catchlight
    life.ellipsoid("head", "eye", (0.029 * s, 0.217, -0.085), (0.011, 0.012, 0.009), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.034 * s, 0.220, -0.091), (0.0032, 0.0036, 0.0020), subsurf=0, u=5, v=3)
life.tube("head", "plume", [(0, 0.207, -0.098), (0, 0.205, -0.116), (0, 0.199, -0.130)],
          [0.0125, 0.0088, 0.0036], sides=6, subsurf=0, cap=0.9)

# Hero hook: firm crown stalk sweeping gracefully forward into a plump teardrop comma-plume
life.tube("plume", "plume",
          [(0, 0.236, -0.058), (0, 0.268, -0.056), (0, 0.294, -0.065), (0, 0.309, -0.084),
           (0, 0.305, -0.104), (0, 0.290, -0.115)],
          [0.0120, 0.0102, 0.0094, 0.0124, 0.0172, 0.0132], sides=7, subsurf=1, cap=0.95)

# The body stands this much higher than it was modelled: a quail shows its legs.
LIFT = 0.020
for bone in ("body", "head", "plume"):
    bm = life.part(bone).bm
    bmesh.ops.translate(bm, verts=bm.verts[:], vec=(0, 0, LIFT))

# Legs: a feathered drumstick back to the heel, a thin shank forward to the toes. (height, z) of hip, heel, toe joint
HIP, HEEL, TOE = (0.112, 0.000), (0.060, 0.026), (0.010, 0.000)
bones = []
for s, side in ((-1, "l"), (1, "r")):
    x = 0.030 * s
    life.capsule("leg_" + side, "belly", (x, 0.102, 0.005), (x, 0.071, 0.0205), 0.024, 0.0115, subsurf=0, u=8, v=5)
    life.capsule("leg_" + side, "leg", (x, 0.074, 0.019), (x, *HEEL), 0.0082, 0.0070, subsurf=0, u=6, v=4)
    life.capsule("shin_" + side, "leg", (x, *HEEL), (x, *TOE), 0.0070, 0.0058, subsurf=0, u=6, v=4)
    for dx, dz, r in ((0, -0.038, 0.0050), (0.018, -0.030, 0.0045), (-0.015, -0.030, 0.0045), (0, 0.016, 0.0045)):
        life.capsule("toes_" + side, "leg", (x, 0.007, 0), (x + dx * s, 0.005, dz), r, r * 0.72, subsurf=0, u=5, v=3)
    bones += [("leg_" + side, (x, *HIP), "body"), ("shin_" + side, (x, *HEEL), "leg_" + side), ("toes_" + side, (x, *TOE), "shin_" + side)]

PIVOT = (0.118 + LIFT, 0.0)
life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, *PIVOT), "root"),
    ("head", (0, 0.2 + LIFT, -0.055), "body"),
    ("plume", (0, 0.252 + LIFT, -0.068), "head"),
] + bones)


def turned(v, deg):
    a = math.radians(deg)
    return (v[0] * math.cos(a) - v[1] * math.sin(a), v[0] * math.sin(a) + v[1] * math.cos(a))


def turn_of(rest, now):
    return (math.degrees(math.atan2(now[1], now[0]) - math.atan2(rest[1], rest[0])) + 180) % 360 - 180


def reach(side, y, pitch, up, along, toe):
    """The turns of one leg that put the toe joint `up` over and `along` behind its standing place, under a body that has
    moved by y and pitch. toe: how far the toes hang down."""
    hip = turned((HIP[0] - PIVOT[0], HIP[1] - PIVOT[1]), pitch)
    hip = (hip[0] + PIVOT[0] + y, hip[1] + PIVOT[1])
    upper, lower = (HEEL[0] - HIP[0], HEEL[1] - HIP[1]), (TOE[0] - HEEL[0], TOE[1] - HEEL[1])
    a, b = math.hypot(*upper), math.hypot(*lower)
    to = (TOE[0] + up - hip[0], TOE[1] + along - hip[1])
    far = math.hypot(*to)
    d = min(max(far, abs(a - b) + 1e-4), (a + b) * 0.9995)
    dy, dz = to[0] / far, to[1] / far
    on = (a * a - b * b + d * d) / (2 * d)
    off = math.sqrt(max(a * a - on * on, 0.0))  # the heel bends back
    heel = (dy * on + dz * off, dz * on - dy * off)
    first, second = turn_of(upper, heel), turn_of(lower, (dy * d - heel[0], dz * d - heel[1]))
    return {"leg_" + side: {"rot": (first - pitch, 0, 0)}, "shin_" + side: {"rot": (second - first, 0, 0)},
            "toes_" + side: {"rot": (-second - toe, 0, 0)}}


def pose(y=0.0, pitch=0.0, yaw=0.0, roll=0.0, neck=(0.0, 0.0), nod=0.0, look=0.0, plume=0.0, breath=0.0, left=(0.0, 0.0, 0.0), right=(0.0, 0.0, 0.0)):
    """neck: how far the head goes up and back. nod: plus lifts the beak. left, right: up, along, toe of each foot."""
    return {
        "body": {"loc": (0, y, 0), "rot": (pitch, yaw, roll), "scale": (1 + breath, 1 + breath, 1)},
        "head": {"loc": (0, neck[0], neck[1]), "rot": (nod - pitch, look - yaw, -roll)},
        "plume": {"rot": (plume, 0, 0)},
        **reach("l", y, pitch, *left), **reach("r", y, pitch, *right),
    }


life.cycle("idle", 2.0, tracks([
    (0, pose()), (8, pose(nod=6, look=14, breath=0.015, plume=-4)), (15, pose(nod=4, look=18, plume=2)), (22, pose(pitch=-6, nod=-6, look=4, plume=4)),
    (27, pose(y=-0.036, pitch=-54, neck=(-0.002, -0.020), nod=-78, plume=20)), (30, pose(y=-0.026, pitch=-44, neck=(0, -0.010), nod=-56, plume=-4)),
    (33, pose(y=-0.037, pitch=-55, neck=(-0.002, -0.021), nod=-80, plume=20)), (40, pose(pitch=-8, nod=2, look=-6, plume=-10)),
    (46, pose(nod=8, look=-16, breath=0.012, plume=6)), (54, pose(nod=3, look=-12, plume=-2)),
]))

# Four strides a clip at 1.6 m a second: nine poses for each, so no joint has to jump. A foot stands for a quarter of its
# stride, goes back as fast as the quail runs, and lands BACK behind the farthest it could reach, or the leg would snap straight.
STRIDES, STRIDE, DUTY, BACK, LOW = 4, 0.48, 0.26, 0.02, 0.022


def step(phase):
    p = phase % 1.0
    half = STRIDE * DUTY / 2
    if p < DUTY:
        off = max(0.0, (p / DUTY - 0.6) / 0.4)
        return (0.021 * off * off, BACK - half + STRIDE * p, 32 * off * off)
    q = (p - DUTY) / (1 - DUTY)
    ease = q * q * (3 - 2 * q)
    return (0.021 * (1 - q) ** 2 + 0.040 * math.sin(math.pi * q ** 0.75), BACK + half - 2 * half * ease, 32 * (1 - ease) + 24 * math.sin(math.pi * q) * (1 - q))


frames = []
for i in range(36):
    f = i / 36 * STRIDES
    bob = math.cos(2 * math.tau * (f - DUTY / 2))
    frames.append((i, pose(y=-LOW - 0.004 * bob, pitch=-9, yaw=3 * math.sin(math.tau * f), roll=3 * math.cos(math.tau * (f - DUTY / 2)), neck=(0.004 * bob, -0.004), nod=-2,
                           plume=14 + 5 * math.cos(2 * math.tau * (f - 0.3)), left=step(f), right=step(f + 0.5))))
life.cycle("move", 1.2, tracks(frames))

SIT = dict(y=-0.056, pitch=4, neck=(-0.026, 0.016), nod=-4, plume=58)
life.oneshot("react", 2.0, tracks([
    (0, pose()), (4, pose(y=0.004, pitch=8, neck=(0.012, 0), nod=8, look=10, plume=-12)), (8, pose(y=0.003, pitch=8, neck=(0.012, 0), nod=6, look=-14, plume=-6)),
    (15, pose(**{**SIT, "y": -0.060, "plume": 66})), (20, pose(**SIT)), (24, pose(**SIT)), (42, pose(**{**SIT, "breath": 0.03})), (57, pose(**SIT)), (60, pose(**SIT)),
]), loop_from=0.8)

life.finish()
