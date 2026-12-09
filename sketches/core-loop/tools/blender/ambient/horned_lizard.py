"""The Dig horned lizard (ambient life record, ambient_kinds.gd "horned_lizard"; NB3 Tier-1 earth-tone rebuild).

A broad flattened desert pancake-saucer reptile in sun-baked sandstone-ochre with flush cinnamon-sand dorsal bands,
warm parchment belly rim, four straight splayed stubby tripod legs with tiny clay toe nubs, a short tapered banded
tail, a broad rounded frog-like head crowned with a tiara of 7 chunky rounded terracotta-clay bead-horns plus 3 matching
flank fringe beads per side, and huge wide-set eyes ringed in bright parchment-cream sclera over a pale cream chin.
About 0.14 m tall to the crown, facing Godot -Z, origin on the ground.

Bones: root, body (fringe nubs, dorsal bands, belly), head (tiara crown nubs, eyes), throat (cream chin), tail,
leg_fl, leg_fr, leg_bl, leg_br.
Clips: idle (2.4 s), move (1.2 s: diagonal waddle), react (2.0 s: puff round then flatten; hold loop from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/horned_lizard.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
from _life import Critter, _B, _m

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
        life.ellipsoid("body", "nubs", (0.086 * s, 0.058, z), (r * 1.10, r * 0.88, r), rot=(0, 0, -14 * s), subsurf=0, u=7, v=4)
        life.ellipsoid("body", "nub_dark", (0.078 * s, 0.056, z), (r * 0.68, r * 0.70, r * 0.72), subsurf=0, u=6, v=3)

# Smooth tapered banded conical tail (flush painted bands, zero bumps!)
life.banded_tube("tail", ["body", "body_shade", "body"],
                 [(0, 0.042, 0.084), (0, 0.038, 0.114), (0, 0.034, 0.140), (0, 0.031, 0.160)],
                 [0.027, 0.021, 0.015, 0.0085], sides=9, subsurf=0, cap=0.9)

# Broad rounded frog-like head angled slightly up, smooth blended pale cream chin, big sclera-ringed eyes & 7-bead tiara
life.ellipsoid("head", "body", (0, 0.082, -0.094), (0.060, 0.044, 0.052), rot=(8, 0, 0), subsurf=1, u=10, v=6)
life.ellipsoid("throat", "cream", (0, 0.062, -0.112), (0.046, 0.024, 0.036), subsurf=0, u=9, v=5)
life.tube("head", "body_shade",
          [(-0.036, 0.076, -0.126), (0.0, 0.074, -0.141), (0.036, 0.076, -0.126)],
          [0.0022, 0.0025, 0.0022], sides=5, subsurf=0, cap=0.7)
for s in (-1, 1):
    # Prominent bright parchment-cream sclera dome behind glossy dark pupil + tiny catchlight
    life.ellipsoid("head", "cream", (0.038 * s, 0.098, -0.120), (0.021, 0.021, 0.015), subsurf=0, u=9, v=5)
    life.ellipsoid("head", "eye", (0.039 * s, 0.099, -0.128), (0.0145, 0.0155, 0.0115), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.044 * s, 0.105, -0.137), (0.0044, 0.0047, 0.0034), subsurf=0, u=5, v=3)

# Hero hook: tiara crown of 7 chunky rounded terracotta-clay bead-horns ringing the back of the head
CROWN = (
    (0.0, 0.126, -0.082, 0.0165),
    (0.026, 0.121, -0.081, 0.0150), (-0.026, 0.121, -0.081, 0.0150),
    (0.048, 0.110, -0.078, 0.0135), (-0.048, 0.110, -0.078, 0.0135),
    (0.062, 0.094, -0.074, 0.0115), (-0.062, 0.094, -0.074, 0.0115),
)
for x, y, z, r in CROWN:
    life.ellipsoid("head", "nubs", (x, y, z), (r, r * 1.15, r), rot=(-12, 0, 0), subsurf=0, u=7, v=5)
    life.ellipsoid("head", "nub_dark", (x * 0.92, y - r * 0.55, z), (r * 0.85, r * 0.55, r * 0.85), subsurf=0, u=6, v=3)

# 4 softly tapered splayed stubby tripod legs with rounded soft clay toes grounded cleanly at y = 0
LEGS = {"leg_fl": (-1, -0.050), "leg_fr": (1, -0.050), "leg_bl": (-1, 0.048), "leg_br": (1, 0.048)}
for bone, (s, z) in LEGS.items():
    zf = z - 0.009 * (1 if z < 0 else -1)
    life.capsule(bone, "body_shade", (0.068 * s, 0.036, z), (0.104 * s, 0.014, zf), 0.019, 0.013, subsurf=0, u=9, v=5)
    for dt, dz in ((-0.008, -0.009), (0.002, 0.0), (-0.007, 0.009)):
        life.ellipsoid(bone, "nub_dark", ((0.112 + dt) * s, 0.008, zf + dz), (0.0074, 0.0068, 0.0074), subsurf=0, u=7, v=4)

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.056, 0.0), "root"),
    ("head", (0, 0.07, -0.07), "body"),
    ("throat", (0, 0.065, -0.1), "head"),
    ("tail", (0, 0.04, 0.085), "body"),
    ("leg_fl", (-0.07, 0.045, -0.052), "root"),
    ("leg_fr", (0.07, 0.045, -0.052), "root"),
    ("leg_bl", (-0.07, 0.045, 0.050), "root"),
    ("leg_br", (0.07, 0.045, 0.050), "root"),
])

REST = {}

life.cycle("idle", 2.4, {
    "body": [(0, REST), (0.6, {"scale": (1.0, 1.04, 1.0)}), (1.2, REST), (1.8, {"scale": (1.0, 1.04, 1.0)})],
    "head": [(0, REST), (0.4, {"rot": (0, 18, 3)}), (0.8, {"rot": (2, 22, 3)}), (1.2, REST),
             (1.6, {"rot": (0, -18, -3)}), (2.0, {"rot": (2, -20, -3)})],
    "throat": [(0, REST), (0.3, {"scale": (1.18, 1.3, 1.18)}), (0.6, REST), (0.9, {"scale": (1.18, 1.3, 1.18)}),
               (1.2, REST), (1.5, {"scale": (1.18, 1.3, 1.18)}), (1.8, REST)],
    "tail": [(0, REST), (0.8, {"rot": (0, 8, 0)}), (1.6, {"rot": (0, -8, 0)})],
})

legs = {k: [] for k in LEGS}
body, head, tail = [], [], []
step = 0.2
for i in range(6):
    t = round(i * step, 4)
    a = 1 if i % 2 == 0 else -1
    legs["leg_fl"].append((t, {"rot": (38 * a, 0, 0), "loc": (0, 0.006 if a > 0 else 0.0, 0)}))
    legs["leg_br"].append((t, {"rot": (38 * a, 0, 0), "loc": (0, 0.006 if a > 0 else 0.0, 0)}))
    legs["leg_fr"].append((t, {"rot": (-38 * a, 0, 0), "loc": (0, 0.0 if a > 0 else 0.006, 0)}))
    legs["leg_bl"].append((t, {"rot": (-38 * a, 0, 0), "loc": (0, 0.0 if a > 0 else 0.006, 0)}))
    body.append((t, {"rot": (0, 7 * a, 5 * a), "loc": (0, 0.004 if i % 2 == 0 else 0.0, 0)}))
    head.append((t, {"rot": (0, -9 * a, -3 * a)}))
    tail.append((t, {"rot": (0, -14 * a, 0)}))
life.cycle("move", 1.2, {"body": body, "head": head, "tail": tail, **legs})

PUFF = {
    "body": {"scale": (1.25, 1.25, 1.25), "loc": (0, 0.012, 0)},
    "head": {"rot": (-8, 0, 0)},
    "throat": {"scale": (1.3, 1.5, 1.3)},
    "tail": {"rot": (-10, 0, 0)},
}
FLAT = {
    "body": {"scale": (1.18, 0.42, 1.12), "loc": (0, -0.03, 0)},
    "head": {"loc": (0, -0.03, 0.004), "rot": (-10, 0, 0)},
    "throat": {"scale": (0.9, 0.7, 0.9)},
    "tail": {"loc": (0, -0.018, 0), "rot": (12, 0, 0), "scale": (1, 0.6, 1)},
}
LEGFLAT = {"scale": (1.0, 0.3, 1.0), "loc": (0, -0.03, 0)}
LEGPUFF = {"loc": (0, 0.006, 0), "scale": (1.0, 1.1, 1.0)}
BREATH = {"body": {"scale": (1.2, 0.44, 1.14), "loc": (0, -0.03, 0)}}
react = {}
for bone in ("body", "head", "throat", "tail", "leg_fl", "leg_fr", "leg_bl", "leg_br"):
    flat = FLAT.get(bone, LEGFLAT)
    puff = PUFF.get(bone, LEGPUFF)
    react[bone] = [(0, REST), (0.3, puff), (0.45, puff), (0.8, flat), (1.4, BREATH.get(bone, flat)), (2.0, flat)]
life.oneshot("react", 2.0, react, loop_from=0.8)

life.finish()
