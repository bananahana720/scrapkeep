"""The Spillway dam swift (ambient life record, ambient_kinds.gd "dam_swift"; NB3 Tier-1 earth/slate rebuild).

An ultra-chubby spherical cliff-swallow in weathered steel-slate blue with a broad warm-cream breast bowl and circular
face medallion, two tiny pebble feet, two distinct twin-lobed driftwood-taupe forked tail tips with a clean center
V-notch, and layered swept crescent sickle wings (slate shoulder covert + protruding taupe primary blades) curving back
around the flanks. 0.22 m tall, facing Godot -Z, origin at the feet.

Bones: root, body (tail and pebble feet ride it), head (face medallion, beak, eyes), wing_l, wing_r (shoulder pivots).
Clips: idle (2.0 s), move (1.2 s: brisk crescent-wing flap), react (2.0 s: launch crouch; hold loop from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/dam_swift.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import os
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
import _life
from _life import Critter, _B, _m

life = Critter("dam_swift")

# Sleek continuous teardrop cliff-swallow body with flush painted upper slate saddle (zero stepped back hump!)
bp = life.part("body")
with bp.region(bevel=0, subsurf=0, detail=1):
    # rot=(90,0,0) aligns poles along Godot +-Y -> razor-smooth horizontal slate saddle ring!
    r = bmesh.ops.create_uvsphere(bp.bm, u_segments=20, v_segments=14, radius=1.0,
                                  matrix=_B @ _m((0, 0.102, 0.004), (90, 0, 0), (0.088, 0.090, 0.080)))
    bp.bm.verts.index_update()
    bp.bm.faces.index_update()
    faces = sorted({f for v in r["verts"] for f in v.link_faces}, key=lambda f: f.index)
    saddle = [f for f in faces if (f.calc_center_median().z - 0.102) / 0.080 > 0.36]
    bp.paint(faces, "critter", life.col("body"))
    bp.paint(saddle, "critter", life.col("body_shade"))
life.ellipsoid("body", "belly", (0, 0.064, -0.024), (0.068, 0.046, 0.062), rot=(-10, 0, 0), subsurf=0, u=10, v=6)
life.ellipsoid("body", "cream", (0, 0.096, -0.050), (0.063, 0.054, 0.044), rot=(-12, 0, 0), subsurf=0, u=12, v=6)

# Twin-lobed forked tail with crisp center V-notch + slate rump covert
life.ellipsoid("body", "body_shade", (0, 0.104, 0.082), (0.040, 0.026, 0.028), subsurf=0, u=8, v=5)
for s in (-1, 1):
    life.tube("body", "wing",
              [(0.016 * s, 0.104, 0.082), (0.032 * s, 0.106, 0.114), (0.042 * s, 0.108, 0.144)],
              [0.018, 0.015, 0.009], sides=7, subsurf=0, cap=0.95)
    life.ellipsoid("body", "wing_dark", (0.036 * s, 0.107, 0.130), (0.013, 0.009, 0.026),
                   rot=(0, 22 * s, 0), subsurf=0, u=7, v=4)

# Smooth round slate head with flush painted crown shading (zero rear-crown bump!), cream face medallion & tucked eyes
hp = life.part("head")
with hp.region(bevel=0, subsurf=0, detail=1):
    r = bmesh.ops.create_uvsphere(hp.bm, u_segments=18, v_segments=12, radius=1.0,
                                  matrix=_B @ _m((0, 0.174, -0.056), (90, 0, 0), (0.049, 0.047, 0.044)))
    hp.bm.verts.index_update()
    hp.bm.faces.index_update()
    faces = sorted({f for v in r["verts"] for f in v.link_faces}, key=lambda f: f.index)
    crown = [f for f in faces if (f.calc_center_median().z - 0.174) / 0.044 > 0.36]
    hp.paint(faces, "critter", life.col("body"))
    hp.paint(crown, "critter", life.col("body_shade"))
life.ellipsoid("head", "cream", (0, 0.165, -0.092), (0.030, 0.024, 0.016), subsurf=0, u=10, v=5)
life.ellipsoid("head", "wing_dark", (0, 0.170, -0.108), (0.013, 0.0095, 0.015), subsurf=0, u=8, v=5)
for s in (-1, 1):
    life.ellipsoid("head", "eye", (0.0275 * s, 0.180, -0.084), (0.0105, 0.0118, 0.0088), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.0305 * s, 0.183, -0.090), (0.0030, 0.0034, 0.0018), subsurf=0, u=5, v=3)

# Two tiny rounded pebble feet grounded cleanly at y = 0
for s in (-1, 1):
    life.ellipsoid("body", "wing_dark", (0.030 * s, 0.016, -0.010), (0.018, 0.015, 0.028), subsurf=0, u=8, v=5)
    life.ellipsoid("body", "eye", (0.030 * s, 0.010, -0.024), (0.014, 0.010, 0.016), subsurf=0, u=7, v=4)

# Hero hook: two-layer swept crescent sickle wings (upper steel-slate shoulder covert + lower protruding taupe primary blade)
COVERT_ARC = [
    (0.084, 0.128, -0.026), (0.096, 0.124, 0.008), (0.090, 0.118, 0.044), (0.070, 0.113, 0.076),
]
PRIMARY_ARC = [
    (0.086, 0.114, -0.020), (0.095, 0.110, 0.018), (0.088, 0.106, 0.056),
    (0.068, 0.104, 0.094), (0.046, 0.104, 0.122),
]
for s, bone in ((-1, "wing_l"), (1, "wing_r")):
    life.tube(bone, "body_shade", [(x * s, y, z) for x, y, z in COVERT_ARC],
              [0.022, 0.025, 0.021, 0.014], sides=7, subsurf=1, cap=0.9)
    life.banded_tube(bone, ["wing", "wing", "wing", "wing_dark"],
                     [(x * s, y, z) for x, y, z in PRIMARY_ARC],
                     [0.020, 0.023, 0.020, 0.015, 0.009], sides=7, subsurf=1, cap=1.0)

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.1, 0.0), "root"),
    ("head", (0, 0.155, -0.05), "body"),
    ("wing_l", (-0.08, 0.12, -0.03), "body"),
    ("wing_r", (0.08, 0.12, -0.03), "body"),
])

REST = {}


def wings(yaw, roll, tip=0):
    return {"wing_l": {"rot": (tip, -yaw, -roll)}, "wing_r": {"rot": (tip, yaw, roll)}}


life.cycle("idle", 2.0, {
    "body": [(0, REST), (0.5, {"scale": (1.02, 1.03, 1.02)}), (1.0, {"scale": (1, 1, 1), "rot": (-2, 0, 0)}),
             (1.5, {"scale": (1.02, 1.03, 1.02)})],
    "head": [(0, REST), (0.4, {"rot": (2, 22, 3)}), (0.8, {"rot": (0, 22, 3)}), (1.1, {"rot": (3, -18, -3)}),
             (1.5, {"rot": (0, -18, -3)}), (1.8, {"rot": (2, 4, 0)})],
    "wing_l": [(0, REST), (1.2, REST), (1.35, wings(14, 10)["wing_l"]), (1.55, wings(4, 3)["wing_l"]), (1.75, REST)],
    "wing_r": [(0, REST), (1.2, REST), (1.35, wings(14, 10)["wing_r"]), (1.55, wings(4, 3)["wing_r"]), (1.75, REST)],
})

w_up, w_down = wings(78, 38), wings(78, -26)
flap = {"wing_l": [], "wing_r": [], "body": [], "head": []}
for i in range(8):
    t = round(i * 0.15, 4)
    w = w_up if i % 2 == 0 else w_down
    flap["wing_l"].append((t, w["wing_l"]))
    flap["wing_r"].append((t, w["wing_r"]))
    flap["body"].append((t, {"loc": (0, 0.012 if i % 2 else 0.0, 0), "rot": (-12, 0, 0)}))
    flap["head"].append((t, {"rot": (8, 0, 0)}))
life.cycle("move", 1.2, flap)

SNAP = wings(82, 46)
CROUCH = {
    "body": {"loc": (0, -0.014, 0.004), "rot": (-14, 0, 0), "scale": (1.06, 0.88, 1.05)},
    "head": {"loc": (0, -0.004, 0), "rot": (10, 0, 0)},
    **wings(58, 38),
}
BREATH = {"body": {"loc": (0, -0.014, 0.004), "rot": (-14, 0, 0), "scale": (1.07, 0.9, 1.06)}}
react = {}
for bone in ("body", "head", "wing_l", "wing_r"):
    crouch = CROUCH[bone]
    if bone == "body":
        snap = {"scale": (0.96, 1.06, 0.96), "rot": (6, 0, 0)}
    elif bone == "head":
        snap = {"rot": (-12, 0, 0)}
    else:
        snap = SNAP[bone]
    react[bone] = [(0, REST), (0.18, snap), (0.55, crouch), (0.8, crouch), (1.4, BREATH.get(bone, crouch)), (2.0, crouch)]
life.oneshot("react", 2.0, react, loop_from=0.8)

if os.environ.get("DAM_SWIFT_POSE") and _life.args()["stills"]:
    clip, at = os.environ["DAM_SWIFT_POSE"].split(":")
    dest = _life.args()["stills"]
    sys.argv = [a for a in sys.argv if a not in ("--stills", dest)]
    life.finish()
    life.stills(dest, pose=(clip, float(at)))
else:
    life.finish()
