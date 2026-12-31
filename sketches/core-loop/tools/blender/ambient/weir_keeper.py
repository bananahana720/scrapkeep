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
import bmesh
from mathutils import Vector
from _life import Critter, _B, _m, tracks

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
    life.capsule("root", "overalls", (0.105 * s, 0.340, -0.025), (0.132 * s, 0.300, -0.248), 0.082, 0.072, subsurf=0, u=8, v=5)
    life.capsule("root", "overalls", (0.132 * s, 0.296, -0.256), (0.128 * s, 0.088, -0.284), 0.070, 0.062, subsurf=0, u=8, v=5)
    life.ellipsoid("root", "overalls_dk", (0.128 * s, 0.095, -0.284), (0.072, 0.022, 0.072), subsurf=0, u=8, v=4)
    life.ellipsoid("root", "tail", (0.128 * s, 0.046, -0.336), (0.072, 0.046, 0.098), subsurf=0, u=8, v=5)

# Plump pear-shaped beaver torso with FULL-HEIGHT front AND rear stone-grey denim overalls bibs, flush pockets & zero hip lumps!
bp = life.part("body")
BODY_PROF = [
    (0.212, 0.295), (0.234, 0.345), (0.238, 0.405), (0.228, 0.465),
    (0.208, 0.525), (0.180, 0.580), (0.146, 0.625), (0.112, 0.658),
]
SIDES = 24
with bp.region(bevel=0, subsurf=0, detail=1):
    mat = _B @ _m((0, 0.0, 0.0), (0, 0, 0), (1.02, 1.0, 0.96))
    rings = []
    for rad, yy in BODY_PROF:
        rings.append([bp.bm.verts.new(mat @ Vector((rad * math.cos(math.tau * j / SIDES), yy, rad * math.sin(math.tau * j / SIDES))))
                      for j in range(SIDES)])
    v_bot = bp.bm.verts.new(mat @ Vector((0, BODY_PROF[0][1], 0)))
    v_top = bp.bm.verts.new(mat @ Vector((0, BODY_PROF[-1][1], 0)))
    fur_f, ov_f, ovd_f, all_f = [], [], [], []
    for i in range(len(BODY_PROF) - 1):
        ymid = 0.5 * (BODY_PROF[i][1] + BODY_PROF[i + 1][1])
        for j in range(SIDES):
            k = (j + 1) % SIDES
            f = bp.bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
            all_f.append(f)
            ang = math.degrees(math.atan2(math.sin(math.tau * (j + 0.5) / SIDES),
                                          math.cos(math.tau * (j + 0.5) / SIDES)))
            # Front = -90 deg, Back = +90 deg
            if ymid <= 0.468:
                # Subtle flush hip pocket shading on lower overalls sides (no bulky protruding lumps!)
                if (0.35 <= ymid <= 0.45) and ((-35 <= ang <= 25) or (ang >= 155) or (ang <= -145)):
                    ovd_f.append(f)
                else:
                    ov_f.append(f)
            elif ymid <= 0.605:
                # Full-height front bib (-135..-45) AND full-height rear overalls back bib (+45..+135)!
                if -112 <= ang <= -68 and 0.47 <= ymid <= 0.545:
                    ovd_f.append(f)  # flush rectangular chest bib pocket
                elif (-135 <= ang <= -45) or (45 <= ang <= 135):
                    ov_f.append(f)
                else:
                    fur_f.append(f)
            else:
                fur_f.append(f)
    for j in range(SIDES):
        k = (j + 1) % SIDES
        f0 = bp.bm.faces.new((v_bot, rings[0][k], rings[0][j]))
        f1 = bp.bm.faces.new((v_top, rings[-1][j], rings[-1][k]))
        all_f.extend((f0, f1))
        ov_f.append(f0)
        fur_f.append(f1)
    bmesh.ops.recalc_face_normals(bp.bm, faces=all_f)
    bp.paint(fur_f, "critter", life.col("fur"))
    bp.paint(ov_f, "critter", life.col("overalls"))
    bp.paint(ovd_f, "critter", life.col("overalls_dk"))

# Continuous broad over-the-shoulder denim straps connecting front bib smoothly to full-height rear bib + brass buttons
for s in (-1, 1):
    life.tube("body", "overalls_dk",
              [(0.080 * s, 0.568, -0.172), (0.084 * s, 0.625, -0.105), (0.084 * s, 0.648, 0.0),
               (0.084 * s, 0.625, 0.105), (0.080 * s, 0.568, 0.172)],
              [0.022, 0.022, 0.022, 0.022, 0.022], sides=6, subsurf=0, cap=0.7)
    life.ellipsoid("body", "hat", (0.080 * s, 0.565, -0.192), (0.014, 0.014, 0.008), subsurf=0, u=6, v=4)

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
    life.box("head", "cream", (0.014 * s, 0.638, -0.210), (0.021, 0.030, 0.014), rot=(-6, 0, 0), subsurf=1)
    life.ellipsoid("head", "eye", (0.086 * s, 0.748, -0.156), (0.025, 0.029, 0.017), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.094 * s, 0.757, -0.170), (0.0068, 0.0076, 0.0038), subsurf=0, u=5, v=3)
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

# Softly sloped tapered chestnut fur arms emerging smoothly from torso + poised fishing rod & hook well inside Vulkan frame!
life.capsule("arm_r", "fur", (0.155, 0.548, -0.010), (0.185, 0.438, -0.172), 0.068, 0.052, subsurf=1, u=8, v=5)
life.ellipsoid("arm_r", "tail", (0.182, 0.432, -0.196), (0.052, 0.046, 0.056), subsurf=0, u=8, v=5)
life.tube("rod", "tail",
          [(0.172, 0.440, -0.148), (0.232, 0.428, -0.275), (0.288, 0.412, -0.398), (0.332, 0.394, -0.502)],
          [0.015, 0.012, 0.009, 0.006], sides=6, subsurf=0, cap=0.8)
life.capsule("rod", "hat_band", (0.168, 0.442, -0.140), (0.198, 0.436, -0.205), 0.020, 0.017, subsurf=0, u=6, v=4)
life.tube("rod", "eye", [(0.332, 0.390, -0.502), (0.332, 0.212, -0.502)], [0.0040, 0.0040], sides=4, subsurf=0, cap=0.5)
life.tube("rod", "bucket",
          [(0.332, 0.214, -0.502), (0.332, 0.194, -0.502), (0.332, 0.190, -0.488), (0.332, 0.202, -0.482)],
          [0.0042, 0.0042, 0.0042, 0.0034], sides=4, subsurf=0, cap=0.7)

# The free arm has an elbow: it rests on the knee, waves and covers the head.
life.capsule("arm_l", "fur", (-0.160, 0.560, -0.010), (-0.238, 0.440, -0.045), 0.066, 0.052, subsurf=1, u=8, v=5)
life.capsule("fore_l", "fur", (-0.238, 0.440, -0.045), (-0.180, 0.405, -0.190), 0.052, 0.044, subsurf=1, u=8, v=5)
life.ellipsoid("fore_l", "tail", (-0.172, 0.402, -0.222), (0.054, 0.040, 0.060), subsurf=0, u=8, v=5)

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.35, 0.0), "root"),
    ("head", (0, 0.58, -0.02), "body"),
    ("hat", (0, 0.86, 0.0), "head"),
    ("tail", (0, 0.32, 0.2), "body"),
    ("arm_r", (0.2, 0.55, -0.02), "body"),
    ("rod", (0.17, 0.43, -0.18), "arm_r"),
    ("arm_l", (-0.165, 0.555, -0.012), "body"),
    ("fore_l", (-0.238, 0.440, -0.045), "arm_l"),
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



def pose(lean=0.0, sink=0.0, tilt=0.0, head=0.0, look=0.0, cock=0.0, lift=0.0, bend=0.0, sway=0.0, rod=0.0, rod_arm=0.0, tail=0.0,
         breath=0.0, hat=0.0, over=0.0):
    """lift raises the free arm out to the side, bend turns its forearm up, sway swings the forearm; over lays it on the hat."""
    return {
        "body": {"loc": (0, -sink, 0), "rot": (-lean, 0, tilt), "scale": (1, 1 + breath, 1)},
        "head": {"rot": (head, look, cock)},
        "hat": {"rot": (hat, 0, 0)},
        "arm_l": {"rot": (over * 0.3, 0, -lift)},
        "fore_l": {"rot": (0, bend, sway)},
        "arm_r": {"rot": (rod_arm, 0, 0)},
        "rod": {"rot": (rod, 0, 0)},
        "tail": {"rot": (tail, 0, 0)},
    }


# Sees you: eyes and head first, then the shoulder, the elbow, and the hand last. Up in 0.4 s, down in 0.25 s.
life.cycle("move", 1.8, tracks([
    (0, pose()), (4, pose(head=7, look=6, hat=-2, tail=-2)), (9, pose(head=8, look=8, cock=4, tilt=3, lift=62, bend=34, sway=-10, rod=3, hat=1, tail=2)),
    (15, pose(head=8, look=8, cock=6, tilt=4, lift=98, bend=84, sway=-14, rod=5, tail=6, breath=0.02)),
    (20, pose(head=9, look=7, cock=2, tilt=3, lift=102, bend=86, sway=20, rod=2, tail=0, breath=0.02)),
    (25, pose(head=8, look=8, cock=7, tilt=5, lift=98, bend=84, sway=-20, rod=4, tail=-5, breath=0.015)),
    (30, pose(head=9, look=7, cock=3, tilt=3, lift=102, bend=86, sway=18, rod=1, tail=2, breath=0.02)),
    (35, pose(head=7, look=7, cock=5, tilt=3, lift=94, bend=80, sway=-10, rod=2, tail=5, breath=0.01)),
    (40, pose(head=3, look=4, cock=2, tilt=1, lift=34, bend=30, sway=-4, rod=-2, tail=1)), (43, pose(head=-2, look=1, lift=-4, bend=-4, rod=1, hat=2)),
    (48, pose(head=-1, lift=1)),
]))

DUCKED = dict(lean=40, sink=0.03, head=-30, hat=-6, lift=118, bend=74, sway=52, over=20, rod_arm=-8, rod=46, tail=10)
life.oneshot("react", 2.0, tracks([
    (0, pose()), (3, pose(lean=-5, head=12, sink=-0.012, lift=10, rod=-8, tail=-14, hat=4)),
    (9, pose(lean=20, sink=0.014, head=-20, lift=60, bend=40, sway=10, rod_arm=-6, rod=24, tail=4, hat=-10)),
    (17, pose(**{**DUCKED, "lean": 43, "head": -32})), (24, pose(**DUCKED)), (42, pose(**{**DUCKED, "lean": 38.5, "breath": 0.02})), (60, pose(**DUCKED)),
]), loop_from=0.8)

life.finish()
