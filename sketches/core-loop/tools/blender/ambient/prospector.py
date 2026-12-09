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
from _life import Critter, _B, _m

life = Critter("prospector")

# Kneeling earthy-brown trousers, dark clawed hind feet, and a fluffy short ivory badger tail tucked between heels
life.ellipsoid("legs", "trousers", (0, 0.165, 0.055), (0.225, 0.155, 0.205), subsurf=1, u=9, v=5)
for s in (-1, 1):
    life.capsule("legs", "trousers", (0.135 * s, 0.082, -0.095), (0.132 * s, 0.072, 0.245), 0.078, 0.064, subsurf=0, u=8, v=5)
    life.ellipsoid("legs", "stripe", (0.132 * s, 0.044, 0.305), (0.062, 0.042, 0.076), subsurf=0, u=8, v=4)
life.ellipsoid("legs", "cream", (0, 0.135, 0.255), (0.055, 0.052, 0.065), rot=(-18, 0, 0), subsurf=0, u=8, v=5)

# Warm ochre-mustard flannel shirt torso, flush V-collar lapels, curved placket, chest pocket, snug belt & canvas back patches
life.ellipsoid("body", "shirt", (0, 0.505, 0.010), (0.272, 0.295, 0.252), subsurf=1, u=12, v=7)


def _torso_z(x, y, side=-1, inset=0.0):
    k = max(0.05, 1.0 - (x / 0.272) ** 2 - ((y - 0.505) / 0.295) ** 2)
    return 0.010 + side * (0.252 * math.sqrt(k) - inset)


# Snug oval waist belt matching exact torso cross-section at y = 0.335 (zero gap behind hip!) + brass/ochre buckle
life.ellipsoid("body", "hat_band", (0, 0.335, 0.010), (0.230, 0.028, 0.214), subsurf=0, u=16, v=6)
life.ellipsoid("body", "shirt", (0, 0.335, _torso_z(0, 0.335, -1, -0.008)), (0.032, 0.024, 0.012), subsurf=0, u=7, v=4)
# Curved flush button placket conforming strictly to the torso front curve + 3 tiny button dots
placket_ys = (0.680, 0.600, 0.515, 0.430, 0.355)
life.tube("body", "shirt_shade",
          [(0, y, _torso_z(0, y, -1, 0.004)) for y in placket_ys],
          [0.014, 0.015, 0.015, 0.014, 0.012], sides=6, subsurf=0, cap=0.7)
for by in (0.605, 0.515, 0.425):
    life.ellipsoid("body", "hat_band", (0, by, _torso_z(0, by, -1, -0.009)), (0.011, 0.011, 0.007), subsurf=0, u=6, v=4)
# Flush rounded chest pocket tucked tightly against left flannel breast
life.ellipsoid("body", "shirt_shade", (-0.112, 0.560, _torso_z(-0.112, 0.560, -1, 0.004)),
               (0.046, 0.044, 0.015), rot=(6, 24, 0), subsurf=0, u=8, v=5)
# Two flush stitched canvas back patches hugging the rear torso curvature
life.ellipsoid("body", "hat", (0.100, 0.560, _torso_z(0.100, 0.560, 1, 0.005)),
               (0.054, 0.048, 0.015), rot=(-10, 22, 0), subsurf=0, u=8, v=5)
life.ellipsoid("body", "shirt_shade", (-0.092, 0.440, _torso_z(-0.092, 0.440, 1, 0.005)),
               (0.048, 0.044, 0.015), rot=(8, -20, 0), subsurf=0, u=8, v=5)
# Soft flush V-collar lapels framing the warm-cream under-neck
for s in (-1, 1):
    life.ellipsoid("body", "shirt_shade", (0.072 * s, 0.708, _torso_z(0.072, 0.708, -1, 0.004)),
                   (0.048, 0.026, 0.036), rot=(-22, -22 * s, -18 * s), subsurf=0, u=8, v=5)
life.ellipsoid("body", "cream", (0, 0.714, _torso_z(0, 0.714, -1, 0.010)), (0.095, 0.042, 0.058), subsurf=0, u=8, v=4)

# Hero hook 1: high-contrast charcoal-umber and bright ivory striped badger head, tapered snout & white-tipped dark ears
HC, HR = Vector((0, 0.822, -0.082)), (0.178, 0.152, 0.194)
hp = life.part("head")
with hp.region(bevel=0, subsurf=1, detail=1):
    r = bmesh.ops.create_uvsphere(hp.bm, u_segments=14, v_segments=8, radius=1.0, matrix=_B @ _m(tuple(HC), (0, 0, 0), HR))
    hp.bm.verts.index_update()
    hp.bm.faces.index_update()
    faces = sorted({f for v in r["verts"] for f in v.link_faces}, key=lambda f: f.index)
    band = []
    for f in faces:
        c = f.calc_center_median()
        gx, gy = (c.x - HC.x) / HR[0], (c.z - HC.y) / HR[1]
        if 0.28 <= abs(gx) <= 0.74 and gy > -0.34:
            band.append(f)
    hp.paint(faces, "critter", life.col("cream"))
    hp.paint(band, "critter", life.col("stripe"))
life.ellipsoid("head", "cream", (0, 0.772, -0.252), (0.078, 0.062, 0.094), subsurf=0, u=9, v=5)
life.ellipsoid("head", "eye", (0, 0.788, -0.340), (0.032, 0.026, 0.024), subsurf=0, u=7, v=4)
for s in (-1, 1):
    life.ellipsoid("head", "eye", (0.090 * s, 0.828, -0.220), (0.025, 0.028, 0.020), subsurf=0, u=7, v=4)
    life.ellipsoid("head", "cream", (0.098 * s, 0.836, -0.236), (0.007, 0.008, 0.005), subsurf=0, u=5, v=3)
    # Small dark badger ears with crisp bright ivory tips nestled cleanly beneath the slouch hat brim
    life.ellipsoid("head", "stripe", (0.154 * s, 0.905, -0.045), (0.042, 0.044, 0.030), subsurf=0, u=7, v=4)
    life.ellipsoid("head", "cream", (0.162 * s, 0.928, -0.050), (0.022, 0.022, 0.017), subsurf=0, u=6, v=4)

# Hero hook 2: weathered taupe-umber wide-brim felt slouch hat seated cleanly over the skull (zero head poke-through!)
life.lathe("hat", "hat", (0, 0.946, -0.062),
           [(0.262, -0.012), (0.266, 0.006), (0.205, 0.016), (0.156, 0.018), (0.156, -0.014), (0.210, -0.014)],
           sides=16, rot=(10, 0, 2), subsurf=0, closed_loop=True)
life.lathe("hat", "hat", (0, 0.950, -0.062),
           [(0.168, 0.0), (0.166, 0.045), (0.146, 0.098), (0.108, 0.124), (0.058, 0.122)],
           sides=16, rot=(10, 0, 2), subsurf=0, closed_loop=False)
life.lathe("hat", "hat_band", (0, 0.970, -0.064),
           [(0.172, -0.014), (0.176, 0.0), (0.172, 0.015), (0.158, 0.014), (0.158, -0.014)],
           sides=16, rot=(10, 0, 2), subsurf=0, closed_loop=True)

# Flannel sleeves with plump rolled cuffs (clean radial clearance) + charcoal-umber forearms & paws holding pan
for s, bone in ((-1, "arm_l"), (1, "arm_r")):
    life.capsule(bone, "shirt", (0.255 * s, 0.65, -0.02), (0.222 * s, 0.515, -0.152), 0.086, 0.074, subsurf=0, u=8, v=5)
    life.ellipsoid(bone, "shirt_shade", (0.220 * s, 0.505, -0.162), (0.084, 0.064, 0.082), rot=(-32, 0, 10 * s), subsurf=0, u=9, v=5)
    life.capsule(bone, "stripe", (0.210 * s, 0.482, -0.184), (0.194 * s, 0.415, -0.298), 0.052, 0.046, subsurf=0, u=7, v=4)
    life.ellipsoid(bone, "stripe", (0.194 * s, 0.412, -0.312), (0.052, 0.044, 0.054), subsurf=0, u=8, v=4)

# Hero hook 3: lifted & tilted hollow concave galvanized pewter gold-panning dish with bright rim flange + warm ochre grit
life.lathe("pan", "pan", (0, 0.398, -0.325),
           [(0.118, -0.022), (0.194, -0.008), (0.226, 0.024), (0.236, 0.034),
            (0.214, 0.038), (0.196, 0.022), (0.184, 0.010), (0.120, -0.008), (0.085, -0.014), (0.085, -0.024)],
           sides=18, rot=(-16, 0, 0), subsurf=0, closed_loop=True)
life.lathe("pan", "pan_shade", (0, 0.400, -0.326),
           [(0.118, -0.009), (0.182, 0.009), (0.196, 0.022), (0.186, 0.022), (0.172, 0.005), (0.114, -0.013)],
           sides=18, rot=(-16, 0, 0), subsurf=0, closed_loop=True)
life.frustum("pan", "pan_shade", (0, 0.376, -0.319), (0, 0.390, -0.323), 0.122, 0.118, sides=14)
life.ellipsoid("pan", "shirt", (0, 0.396, -0.325), (0.122, 0.012, 0.122), rot=(-16, 0, 0), subsurf=0, u=12, v=4)

# Faceted rock-hammer lying flat on the ground neatly tucked beside right knee (stays comfortably inside Vulkan frame!)
life.frustum("root", "hat_band", (0.405, 0.026, 0.14), (0.385, 0.034, -0.27), 0.024, 0.020, sides=8)
life.box("root", "pan", (0.385, 0.042, -0.295), (0.135, 0.052, 0.056), subsurf=0)
life.frustum("root", "pan", (0.450, 0.042, -0.295), (0.502, 0.040, -0.300), 0.028, 0.007, sides=6)
life.frustum("root", "pan", (0.320, 0.042, -0.295), (0.285, 0.042, -0.295), 0.030, 0.026, sides=8)

life.rig([
    ("root", (0, 0, 0), None),
    ("legs", (0, 0, 0), "root"),
    ("body", (0, 0.22, 0), "root"),
    ("head", (0, 0.72, -0.04), "body"),
    ("hat", (0, 0.97, 0.0), "head"),
    ("arm_l", (-0.25, 0.65, -0.02), "body"),
    ("arm_r", (0.25, 0.65, -0.02), "body"),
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

LIFT = 51
life.cycle("move", 1.8, {
    "arm_l": [(0, REST), (0.4, {"rot": (LIFT, 0, 0)}), (0.9, {"rot": (LIFT, 0, 0)}), (1.2, REST)],
    "arm_r": [(0, REST), (0.4, {"rot": (LIFT, 0, 0)}), (0.9, {"rot": (LIFT, 0, 0)}), (1.2, REST)],
    "pan": [(0, REST), (0.4, {"loc": (0, 0.25, -0.09), "rot": (-12, 0, 0)}), (0.65, {"loc": (0.01, 0.25, -0.09), "rot": (-16, 0, 6)}),
            (0.9, {"loc": (0, 0.25, -0.09), "rot": (-12, 0, 0)}), (1.2, REST)],
    "head": [(0, REST), (0.4, {"rot": (-10, 0, 0), "loc": (0, -0.01, -0.01)}), (0.9, {"rot": (-8, 0, 5)}), (1.2, REST),
             (1.4, {"rot": (-16, 0, 0), "loc": (0, -0.012, -0.012)}), (1.6, {"rot": (4, 0, 0)})],
    "body": [(0, REST), (0.4, {"rot": (-4, 0, 0)}), (1.2, REST), (1.4, {"rot": (-3, 0, 0)}), (1.6, {"rot": (1, 0, 0)})],
    "hat": [(0, REST), (1.4, {"rot": (-6, 0, 0)}), (1.6, {"rot": (3, 0, 0)})],
})

DUCK = {
    "legs": {"scale": (1, 0.45, 1)},
    "body": {"loc": (0, -0.03, 0), "rot": (-80, 0, 0)},
    "head": {"rot": (45, 0, 0), "loc": (0, 0, 0)},
    "hat": {"rot": (-55, 0, 0), "loc": (0, -0.1, -0.12)},
    "arm_l": {"rot": (150, 0, 8)},
    "arm_r": {"rot": (150, 0, -8)},
    "pan": {"loc": (0, 0.0, -0.35), "rot": (0, 0, 0)},
}
STARTLE = {
    "legs": REST,
    "body": {"loc": (0, 0.06, 0.0), "rot": (6, 0, 0), "scale": (1, 1.05, 1)},
    "head": {"rot": (16, 0, 0)},
    "hat": {"rot": (12, 0, 0), "loc": (0, 0.05, 0)},
    "arm_l": {"rot": (70, 0, -12)},
    "arm_r": {"rot": (70, 0, 12)},
    "pan": {"loc": (0, 0.3, 0.0), "rot": (-25, 0, 0)},
}
BREATH = {"body": {"loc": (0, -0.02, 0), "rot": (-80, 0, 0)}}
react = {}
for bone, ducked in DUCK.items():
    react[bone] = [(0, REST), (0.15, STARTLE[bone]), (0.8, ducked), (1.4, BREATH.get(bone, ducked)), (2.0, ducked)]
life.oneshot("react", 2.0, react, loop_from=0.8)

life.finish()
