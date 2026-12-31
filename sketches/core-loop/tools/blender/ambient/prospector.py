"""The Dig prospector (ambient life record, ambient_kinds.gd "prospector"; NB3 Tier-1 earth/slate rebuild).

A friendly stout old badger civilian kneeling on its heels at the runoff in a warm ochre-mustard flannel shirt (with
V-collar lapels, rolled cuffs, chest pocket & stitched canvas back patches), earthy brown trousers, weathered wide-brim
taupe felt slouch hat, crisp charcoal-umber and bright ivory badger head stripes, holding a real concave galvanized
pewter gold-panning dish with an ochre grit puddle level in both dark clawed paws, and a faceted rock-hammer lying flat
on the ground beside his right knee. About 1.00 m tall kneeling, facing Godot -Z, origin on the ground.

Bones: root (rock-hammer rides it), legs (kneeling trousers, hind paws, short ivory tail), body (flannel shirt, collar,
pocket, back patches), head (striped badger face, ears), hat (child of head), arm_l, arm_r, pan (children of body).
Clips: idle (2.5 s: swirls pan, hummed sway), move (1.8 s: lifts pan to peer & nods), react (2.0 s: flat on belly with
hat pulled down; seamless hold loop from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/prospector.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
from mathutils import Vector
from _life import Critter, _B, _m, pair, tracks

life = Critter("prospector")

# Kneeling earthy-brown trousers, dark clawed hind feet, and a fluffy short ivory badger tail tucked between heels
life.ellipsoid("legs", "trousers", (0, 0.165, 0.055), (0.225, 0.155, 0.205), subsurf=1, u=9, v=5)
for s in (-1, 1):
    life.capsule("legs", "trousers", (0.135 * s, 0.082, -0.095), (0.132 * s, 0.072, 0.245), 0.078, 0.064, subsurf=0, u=8, v=5)
    life.ellipsoid("legs", "stripe", (0.132 * s, 0.044, 0.305), (0.062, 0.042, 0.076), subsurf=0, u=8, v=4)
life.ellipsoid("legs", "cream", (0, 0.135, 0.255), (0.055, 0.052, 0.065), rot=(-18, 0, 0), subsurf=0, u=8, v=5)

# Continuous pear-shaped ochre-mustard flannel coat torso (closes snowman waist!) with flush painted placket, pocket & back patches
bp = life.part("body")
TUNIC_PROF = [
    (0.220, 0.220), (0.248, 0.258), (0.258, 0.305), (0.255, 0.355), (0.260, 0.420),
    (0.256, 0.490), (0.242, 0.560), (0.214, 0.625), (0.175, 0.680), (0.138, 0.722),
]
SIDES = 24
with bp.region(bevel=0, subsurf=0, detail=1):
    mat = _B @ _m((0, 0.0, 0.012), (0, 0, 0), (1.03, 1.0, 0.96))
    rings = []
    for rad, yy in TUNIC_PROF:
        rings.append([bp.bm.verts.new(mat @ Vector((rad * math.cos(math.tau * j / SIDES), yy, rad * math.sin(math.tau * j / SIDES))))
                      for j in range(SIDES)])
    v_bot = bp.bm.verts.new(mat @ Vector((0, TUNIC_PROF[0][1], 0)))
    v_top = bp.bm.verts.new(mat @ Vector((0, TUNIC_PROF[-1][1], 0)))
    shirt_f, shade_f, patch_f, belt_f, all_f = [], [], [], [], []
    for i in range(len(TUNIC_PROF) - 1):
        ymid = 0.5 * (TUNIC_PROF[i][1] + TUNIC_PROF[i + 1][1])
        for j in range(SIDES):
            k = (j + 1) % SIDES
            f = bp.bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
            all_f.append(f)
            ang = math.degrees(math.atan2(math.sin(math.tau * (j + 0.5) / SIDES),
                                          math.cos(math.tau * (j + 0.5) / SIDES)))
            # Godot -Z is ang = -90 deg, +Z (back) is ang = +90 deg, -X is +-180 deg, +X is 0 deg
            if 0.295 <= ymid <= 0.355:
                belt_f.append(f)
            elif -98 <= ang <= -82 and 0.36 <= ymid <= 0.70:
                shade_f.append(f)
            elif -148 <= ang <= -118 and 0.49 <= ymid <= 0.60:
                shade_f.append(f)
            elif 42 <= ang <= 78 and 0.49 <= ymid <= 0.61:
                patch_f.append(f)
            elif 102 <= ang <= 138 and 0.39 <= ymid <= 0.50:
                shade_f.append(f)
            else:
                shirt_f.append(f)
    for j in range(SIDES):
        k = (j + 1) % SIDES
        f0 = bp.bm.faces.new((v_bot, rings[0][k], rings[0][j]))
        f1 = bp.bm.faces.new((v_top, rings[-1][j], rings[-1][k]))
        all_f.extend((f0, f1))
        shirt_f.extend((f0, f1))
    bmesh.ops.recalc_face_normals(bp.bm, faces=all_f)
    bp.paint(shirt_f, "critter", life.col("shirt"))
    bp.paint(shade_f, "critter", life.col("shirt_shade"))
    bp.paint(patch_f, "critter", life.col("hat"))
    bp.paint(belt_f, "critter", life.col("hat_band"))

# Subtle flush belt buckle + 3 tiny front flannel buttons stopping well above the pan (zero halo, zero placket stab!)
life.ellipsoid("body", "shirt", (0, 0.325, -0.235), (0.028, 0.022, 0.010), subsurf=0, u=7, v=4)
for by, bz in ((0.615, -0.200), (0.530, -0.228), (0.445, -0.236)):
    life.ellipsoid("body", "hat_band", (0, by, bz), (0.010, 0.010, 0.007), subsurf=0, u=6, v=4)
# Cozy folded flannel collar wrapping cleanly around neck base (not a floating chin bean!)
life.lathe("body", "shirt_shade", (0, 0.718, -0.010),
           [(0.152, -0.018), (0.160, 0.002), (0.150, 0.024), (0.125, 0.020), (0.125, -0.016)],
           sides=16, rot=(8, 0, 0), subsurf=0, closed_loop=True)
life.ellipsoid("body", "cream", (0, 0.720, -0.105), (0.068, 0.032, 0.044), subsurf=0, u=8, v=4)

# Hero hook 1: razor-smooth charcoal-umber & bright ivory striped badger head (poles along +-X -> constant-X stripe rings!)
HC, HR = Vector((0, 0.822, -0.072)), (0.174, 0.148, 0.188)
hp = life.part("head")
with hp.region(bevel=0, subsurf=0, detail=1):
    # Rotate sphere 90 deg around Y so latitude rings lie on exact constant-X planes -> 100% smooth zero-stair-step stripes!
    r = bmesh.ops.create_uvsphere(hp.bm, u_segments=22, v_segments=16, radius=1.0,
                                  matrix=_B @ _m(tuple(HC), (0, 90, 0), (HR[2], HR[1], HR[0])))
    hp.bm.verts.index_update()
    hp.bm.faces.index_update()
    faces = sorted({f for v in r["verts"] for f in v.link_faces}, key=lambda f: f.index)
    band = []
    for f in faces:
        c = f.calc_center_median()
        gx, gy = (c.x - HC.x) / HR[0], (c.z - HC.y) / HR[1]
        if 0.25 <= abs(gx) <= 0.72 and gy > -0.34:
            band.append(f)
    hp.paint(faces, "critter", life.col("cream"))
    hp.paint(band, "critter", life.col("stripe"))
life.ellipsoid("head", "cream", (0, 0.774, -0.238), (0.076, 0.060, 0.092), subsurf=0, u=10, v=5)
life.ellipsoid("head", "eye", (0, 0.790, -0.324), (0.031, 0.025, 0.023), subsurf=0, u=7, v=4)
for s in (-1, 1):
    # Crisp glossy dark badger eyes + flush catchlights seated proudly on the dark face stripe
    life.ellipsoid("head", "eye", (0.088 * s, 0.832, -0.226), (0.025, 0.029, 0.020), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.095 * s, 0.840, -0.244), (0.0068, 0.0076, 0.0038), subsurf=0, u=6, v=4)
    # Clean solid dark badger ears nestled snugly below the brim (zero white ear-dot artifact!)
    life.ellipsoid("head", "stripe", (0.152 * s, 0.896, -0.038), (0.042, 0.044, 0.028), subsurf=0, u=8, v=5)

# Hero hook 2: weathered taupe-umber wide-brim felt slouch hat seated cleanly over the skull
life.lathe("hat", "hat", (0, 0.942, -0.052),
           [(0.262, -0.012), (0.266, 0.006), (0.205, 0.016), (0.156, 0.018), (0.156, -0.014), (0.210, -0.014)],
           sides=16, rot=(10, 0, 2), subsurf=0, closed_loop=True)
life.lathe("hat", "hat", (0, 0.946, -0.052),
           [(0.168, 0.0), (0.166, 0.045), (0.146, 0.098), (0.108, 0.124), (0.058, 0.122)],
           sides=16, rot=(10, 0, 2), subsurf=0, closed_loop=False)
life.lathe("hat", "hat_band", (0, 0.966, -0.054),
           [(0.172, -0.014), (0.176, 0.0), (0.172, 0.015), (0.158, 0.014), (0.158, -0.014)],
           sides=16, rot=(10, 0, 2), subsurf=0, closed_loop=True)

# Natural sloped flannel sleeves + clean cuffs + dark forearms gripping the OUTER rim of the gold pan (zero rim-impaling!)
for s, bone in ((-1, "arm_l"), (1, "arm_r")):
    life.capsule(bone, "shirt", (0.195 * s, 0.595, -0.012), (0.212 * s, 0.504, -0.146), 0.074, 0.066, subsurf=0, u=10, v=6)
    life.ellipsoid(bone, "shirt_shade", (0.214 * s, 0.498, -0.154), (0.074, 0.056, 0.072), rot=(-32, 0, 10 * s), subsurf=0, u=10, v=6)
    fore = "fore" + bone[3:]
    life.capsule(fore, "stripe", (0.220 * s, 0.478, -0.184), (0.238 * s, 0.420, -0.340), 0.048, 0.042, subsurf=0, u=8, v=5)
    life.ellipsoid(fore, "stripe", (0.242 * s, 0.418, -0.350), (0.046, 0.042, 0.050), subsurf=0, u=8, v=4)

# Hero hook 3: tilted hollow concave galvanized pewter gold-panning dish with subtle shallow ochre grit sprinkle
life.lathe("pan", "pan", (0, 0.402, -0.352),
           [(0.118, -0.022), (0.194, -0.008), (0.226, 0.024), (0.236, 0.034),
            (0.214, 0.038), (0.196, 0.022), (0.184, 0.010), (0.120, -0.008), (0.085, -0.014), (0.085, -0.024)],
           sides=18, rot=(-16, 0, 0), subsurf=0, closed_loop=True)
life.lathe("pan", "pan_shade", (0, 0.404, -0.353),
           [(0.118, -0.009), (0.182, 0.009), (0.196, 0.022), (0.186, 0.022), (0.172, 0.005), (0.114, -0.013)],
           sides=18, rot=(-16, 0, 0), subsurf=0, closed_loop=True)
life.frustum("pan", "pan_shade", (0, 0.380, -0.346), (0, 0.394, -0.350), 0.122, 0.118, sides=14)
life.ellipsoid("pan", "shirt", (0, 0.394, -0.350), (0.084, 0.006, 0.084), rot=(-16, 0, 0), subsurf=0, u=10, v=4)

# Faceted rock-hammer lying flat on the ground neatly tucked beside right knee (clean inside Vulkan frame)
life.frustum("root", "hat_band", (0.395, 0.026, 0.14), (0.375, 0.034, -0.27), 0.024, 0.020, sides=8)
life.box("root", "pan", (0.375, 0.042, -0.295), (0.130, 0.050, 0.054), subsurf=0)
life.frustum("root", "pan", (0.438, 0.042, -0.295), (0.488, 0.040, -0.300), 0.026, 0.007, sides=6)
life.frustum("root", "pan", (0.312, 0.042, -0.295), (0.280, 0.042, -0.295), 0.028, 0.024, sides=8)

life.rig([
    ("root", (0, 0, 0), None),
    ("legs", (0, 0, 0), "root"),
    ("body", (0, 0.22, 0), "root"),
    ("head", (0, 0.72, -0.04), "body"),
    ("hat", (0, 0.97, 0.0), "head"),
    ("arm_l", (-0.195, 0.600, -0.015), "body"),
    ("arm_r", (0.195, 0.600, -0.015), "body"),
    ("fore_l", (-0.216, 0.492, -0.165), "arm_l"),
    ("fore_r", (0.216, 0.492, -0.165), "arm_r"),
    ("pan", (0, 0.38, -0.305), "body"),
])

REST = {}

pan_keys, arm_l, arm_r = [], [], []
for i in range(10):
    t = round(i * 0.25, 4)
    a = math.tau * 2 * i / 10
    pan_keys.append((t, {"loc": (0.03 * math.sin(a), 0.004 * math.cos(2 * a), 0.03 * math.cos(a)), "rot": (3 * math.cos(a), 0, 4 * math.sin(a))}))
    arm_l.append((t, {"rot": (2 * math.cos(a), 0, 0)}))
    arm_r.append((t, {"rot": (-2 * math.cos(a), 0, 0)}))
life.cycle("idle", 2.5, {
    "body": [(0, REST), (0.625, {"rot": (0, 0, 2.5), "scale": (1, 1.02, 1)}), (1.25, {"rot": (-2, 0, 0)}),
             (1.875, {"rot": (0, 0, -2.5), "scale": (1, 1.02, 1)})],
    "head": [(0, REST), (0.5, {"rot": (6, 0, -3)}), (1.0, {"rot": (-7, 0, 0), "loc": (0, -0.006, -0.004)}),
             (1.5, {"rot": (5, 0, 3)}), (2.0, {"rot": (-6, 0, 0), "loc": (0, -0.005, -0.004)})],
    "hat": [(0, REST), (1.0, {"rot": (-4, 0, 3)}), (1.75, {"rot": (3, 0, -2)})],
    "pan": pan_keys, "arm_l": arm_l, "arm_r": arm_r,
})



def pose(lean=0.0, sink=0.0, tilt=0.0, head=0.0, look=0.0, cock=0.0, breath=0.0, hat=0.0, arm=0.0, out=0.0, bend=0.0, both=0.0,
         fold=0.0, pan=(0.0, 0.0, 0.0), turn=0.0, slant=0.0):
    """arm, out and bend wave the right arm: shoulder up, elbow out, forearm up. both lifts the two arms with the pan."""
    arms = pair("arm_l", "arm_r", pitch=both)
    arms["arm_r"] = {"rot": (both + arm, -out, 0)}
    return {
        "body": {"loc": (0, -sink, 0), "rot": (-lean, 0, tilt), "scale": (1, 1 + breath, 1)},
        "head": {"rot": (head, look, cock)},
        "hat": {"rot": (hat, 0, 0)},
        **arms,
        "fore_l": {"rot": (fold, 0, 0)},
        "fore_r": {"rot": (fold + bend, 0, 0)},
        "pan": {"loc": pan, "rot": (turn, 0, slant)},
        "legs": {"rot": (0, 0, 0)},
    }


# Sees you: head first, then the shoulder, the elbow, and the hand last. The left hand keeps the pan.
PAN = dict(pan=(0.0, -0.02, 0.01), turn=4, slant=4)
life.cycle("move", 1.8, tracks([
    (0, pose()), (4, pose(head=8, look=-5, hat=-2)), (9, pose(head=9, look=-7, cock=-3, tilt=-2, arm=14, out=52, bend=34, hat=1, **PAN)),
    (15, pose(head=8, look=-7, cock=-5, tilt=-3, arm=26, out=74, bend=82, breath=0.015, **PAN)),
    (20, pose(head=9, look=-6, cock=-2, tilt=-2, arm=28, out=76, bend=52, breath=0.02, **PAN)),
    (25, pose(head=8, look=-7, cock=-6, tilt=-4, arm=26, out=74, bend=92, breath=0.015, **PAN)),
    (30, pose(head=9, look=-6, cock=-3, tilt=-2, arm=28, out=76, bend=54, breath=0.02, **PAN)),
    (35, pose(head=7, look=-6, cock=-5, tilt=-3, arm=24, out=70, bend=84, breath=0.01, **PAN)),
    (40, pose(head=3, look=-3, cock=-1, tilt=-1, arm=6, out=30, bend=30, pan=(0.0, -0.01, 0.005), turn=2, slant=2)),
    (43, pose(head=-3, arm=-3, out=-2, bend=-3, hat=2)), (48, pose(head=-1)),
]))

# Takes cover under the pan: it goes up in front of the face and over the hat while the body folds over the knees.
COVER = dict(lean=52, sink=0.02, head=-14, both=122, fold=4, pan=(0.0, 0.775, 0.205), turn=172)
life.oneshot("react", 2.0, tracks([
    (0, pose()), (3, pose(lean=-5, sink=-0.012, head=12, hat=4, both=8, pan=(0.0, 0.05, 0.01), turn=8)),
    (8, pose(lean=8, head=-8, both=56, fold=6, pan=(0.0, 0.33, -0.07), turn=50)),
    (12, pose(lean=26, sink=0.01, head=-14, both=98, fold=6, pan=(0.0, 0.71, -0.02), turn=122)),
    (18, pose(**{**COVER, "lean": 56})), (24, pose(**COVER)), (42, pose(**{**COVER, "lean": 50.5, "breath": 0.02})), (60, pose(**COVER)),
]), loop_from=0.8)

life.finish()
