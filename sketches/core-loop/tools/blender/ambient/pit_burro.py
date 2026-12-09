"""The Dig pit burro (ambient life record, ambient_kinds.gd "pit_burro"; NB3 Tier-1 earth-tone rebuild).

The miners left, their burros stayed. A compact stocky wooden-toy quarry donkey in dusty warm donkey-taupe with
distinct rounded barrel rump and chest-shoulder volumes, four thick vertical column legs ending in oversized wide
flat-bottomed dark umber hoof discs, a pale warm-cream muzzle oval with dark nose patch, mellow heavy-lidded eyes,
a stiff staggered bristly dorsal mane crest + forelock tuft, drooping tufted tail, and huge V-angled rabbit-long
cupped ears. 1.30 m tall at the ear tips, facing Godot -Z, origin on the ground.

Bones: root, body, head (muzzle, eyes, eyelids, mane), ear_l, ear_r, tail, leg_fl, leg_fr, leg_bl, leg_br.
Clips: idle (2.8 s: grazing head dip, ear flicks, tail swish), move (1.2 s: diagonal amble), react (2.0 s: alert hop,
turn rump and hunch; seamless hold loop from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/pit_burro.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
from mathutils import Matrix, Vector
from _life import Critter, _B

life = Critter("pit_burro")

D = -0.15

# Sculpted torso: distinct rounded barrel rump, sunlit dorsal saddle, stout chest-shoulder collar, pale cream belly
life.ellipsoid("body", "body", (0, 0.65 + D, 0.04), (0.28, 0.26, 0.36), subsurf=1, u=10, v=6)
life.ellipsoid("body", "body_light", (0, 0.77 + D, 0.02), (0.22, 0.14, 0.30), subsurf=0, u=10, v=5)
life.ellipsoid("body", "body", (0, 0.74 + D, -0.22), (0.24, 0.25, 0.24), rot=(-18, 0, 0), subsurf=1, u=10, v=6)
life.ellipsoid("body", "body_light", (0, 0.84 + D, -0.25), (0.18, 0.18, 0.20), rot=(-22, 0, 0), subsurf=0, u=8, v=5)
life.ellipsoid("body", "body_shade", (0, 0.56 + D, 0.02), (0.25, 0.16, 0.32), subsurf=0, u=10, v=5)
life.ellipsoid("body", "cream", (0, 0.49 + D, -0.04), (0.19, 0.095, 0.25), subsurf=0, u=8, v=5)

# Big soft head with warm-cream muzzle oval, crisp dark nose patch, mellow heavy-lidded eyes & bristly mane crest
life.ellipsoid("head", "body", (0, 0.93 + D, -0.43), (0.215, 0.195, 0.245), subsurf=1, u=10, v=6)
life.ellipsoid("head", "body_light", (0, 1.01 + D, -0.42), (0.155, 0.105, 0.185), subsurf=0, u=8, v=5)
life.ellipsoid("head", "cream", (0, 0.855 + D, -0.655), (0.132, 0.104, 0.108), subsurf=1, u=10, v=6)
life.ellipsoid("head", "eye", (0, 0.885 + D, -0.752), (0.056, 0.036, 0.030), subsurf=0, u=8, v=5)
for s in (-1, 1):
    # Mellow heavy-lidded patient donkey eyes with neatly tucked eyelids & warm catchlights
    life.ellipsoid("head", "eye", (0.166 * s, 0.962 + D, -0.525), (0.044, 0.038, 0.038), rot=(0, 0, 6 * s), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.194 * s, 0.966 + D, -0.547), (0.011, 0.012, 0.010), subsurf=0, u=5, v=3)
    life.ellipsoid("head", "body_shade", (0.164 * s, 0.986 + D, -0.522), (0.049, 0.022, 0.044), rot=(0, 0, 8 * s), subsurf=0, u=8, v=4)

# Stiff short bristly dorsal mane crest (staggered dark-umber tuft wedges + forelock tuft)
for y, z, r in ((1.10 + D, -0.49, 0.046), (1.12 + D, -0.42, 0.055), (1.10 + D, -0.34, 0.056), (1.05 + D, -0.26, 0.054)):
    life.ellipsoid("head", "mane", (0, y, z), (0.042, r * 1.15, r * 0.95), rot=(-18, 0, 0), subsurf=0, u=7, v=4)
for y, z, r in ((1.02 + D, -0.22, 0.054), (0.98 + D, -0.14, 0.050), (0.94 + D, -0.06, 0.044)):
    life.ellipsoid("body", "mane", (0, y, z), (0.040, r * 1.1, r * 0.95), rot=(-22, 0, 0), subsurf=0, u=7, v=4)

# Hero hook: single-mesh sculpted rabbit-long cupped donkey ears with flush recessed cream hollows & clean dark tips
# (zero ear-tip clipping blotches and zero protruding white inner-ear fins!)
for s, bone in ((-1, "ear_l"), (1, "ear_r")):
    ep = life.part(bone)
    a = Vector((0.105 * s, 1.00 + D, -0.40))
    b = Vector((0.268 * s, 1.258, -0.38))
    d = b - a
    half = d.length * 0.5
    aim = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
    xf = _B @ Matrix.Translation((a + b) * 0.5) @ aim
    with ep.region(bevel=0, subsurf=0, detail=1):
        r = bmesh.ops.create_uvsphere(ep.bm, u_segments=16, v_segments=12, radius=1.0, matrix=Matrix.Identity(4))
        local_pos = {}
        for v in r["verts"]:
            lx, ly, lz = v.co.x, v.co.y, v.co.z
            local_pos[v] = (lx, ly, lz)
            t = 0.5 * (lz + 1.0)  # 0 at base, 1 at tip
            rad = 0.088 * (1.0 - 0.24 * t)
            # Local +Y maps near Godot -Z (front of ear); gently recess the front cupped face inward!
            cup = 0.0
            if ly > 0.0 and -0.65 < lz < 0.55:
                cup = -0.012 * (1.0 - lx * lx) * (1.0 - ((lz + 0.05) / 0.65) ** 2)
            v.co = Vector((lx * rad * 0.88, ly * rad * 0.44 + cup, lz * (half + 0.055)))
        ep.bm.verts.index_update()
        ep.bm.faces.index_update()
        faces = sorted({f for v in r["verts"] for f in v.link_faces}, key=lambda f: f.index)
        bmesh.ops.transform(ep.bm, matrix=xf, verts=r["verts"])
        bmesh.ops.recalc_face_normals(ep.bm, faces=faces)
        body_f, cream_f, tip_f = [], [], []
        for f in faces:
            lz_avg = sum(local_pos[v][2] for v in f.verts) / len(f.verts)
            n = f.normal
            # In Blender coords, Godot -Z (front) is +Y!
            if lz_avg > 0.62:
                tip_f.append(f)
            elif n.y > 0.45 and -0.62 < lz_avg <= 0.58:
                cream_f.append(f)
            else:
                body_f.append(f)
        ep.paint(body_f, "critter", life.col("body"))
        ep.paint(cream_f, "critter", life.col("cream"))
        ep.paint(tip_f, "critter", life.col("hoof"))

# Four thick smooth column legs stepping cleanly into oversized flat-bottomed dark umber hoof discs (zero ankle Z-fight!)
legs = {"leg_fl": (-1, -0.20), "leg_fr": (1, -0.20), "leg_bl": (-1, 0.24), "leg_br": (1, 0.24)}
for bone, (s, z) in legs.items():
    x = 0.152 * s
    life.capsule(bone, "body", (x, 0.50 + D, z), (x, 0.088, z), 0.112, 0.094, subsurf=0, u=10, v=5)
    life.lathe(bone, "hoof", (x, 0.0, z - 0.008),
               [(0.128, 0.002), (0.132, 0.020), (0.122, 0.078), (0.108, 0.102)],
               sides=14, subsurf=0, closed_loop=False)

# Drooping tail ending in a flared dark umber teardrop brush tuft
life.tube("tail", "body_shade", [(0, 0.77 + D, 0.37), (0, 0.65 + D, 0.45), (0, 0.52 + D, 0.47)],
          [0.038, 0.030, 0.024], sides=7, subsurf=0, cap=0.8)
life.ellipsoid("tail", "mane", (0, 0.44 + D, 0.472), (0.056, 0.104, 0.056), subsurf=1, u=8, v=5)
life.ellipsoid("tail", "hoof", (0, 0.38 + D, 0.474), (0.036, 0.058, 0.036), subsurf=0, u=7, v=4)

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.66 + D, 0.02), "root"),
    ("head", (0, 0.88 + D, -0.32), "body"),
    ("ear_l", (-0.1, 1.0 + D, -0.4), "head"),
    ("ear_r", (0.1, 1.0 + D, -0.4), "head"),
    ("tail", (0, 0.78 + D, 0.38), "body"),
    ("leg_fl", (-0.152, 0.5 + D, -0.20), "root"),
    ("leg_fr", (0.152, 0.5 + D, -0.20), "root"),
    ("leg_bl", (-0.152, 0.5 + D, 0.24), "root"),
    ("leg_br", (0.152, 0.5 + D, 0.24), "root"),
])

REST = {}

life.cycle("idle", 2.8, {
    "body": [(0, REST), (0.7, {"scale": (1, 1.02, 1)}), (1.4, REST), (2.1, {"scale": (1, 1.02, 1)})],
    "head": [(0, REST), (0.4, {"rot": (-30, 0, 0), "loc": (0, -0.04, -0.03)}), (0.9, {"rot": (-34, 0, 3), "loc": (0, -0.05, -0.03)}),
             (1.5, {"rot": (4, 0, 0)}), (2.0, {"rot": (6, 0, -3)}), (2.4, {"rot": (2, 0, 0)})],
    "ear_l": [(0, REST), (0.5, {"rot": (-6, 0, -4)}), (1.5, REST), (1.7, {"rot": (14, 0, -12)}), (1.9, {"rot": (-4, 0, 3)}), (2.2, REST)],
    "ear_r": [(0, REST), (0.6, {"rot": (-5, 0, 4)}), (1.2, REST), (2.0, {"rot": (14, 0, 12)}), (2.2, {"rot": (-4, 0, -3)}), (2.5, REST)],
    "tail": [(0, REST), (0.5, {"rot": (0, 0, 16)}), (1.0, {"rot": (0, 0, -14)}), (1.5, {"rot": (0, 0, 14)}), (2.0, {"rot": (0, 0, -10)}), (2.4, {"rot": (0, 0, 6)})],
})

steps = 8
T = 1.2
tracks = {k: [] for k in ("body", "head", "ear_l", "ear_r", "tail", *legs)}
for i in range(steps):
    t = round(i * T / steps, 4)
    ph = math.tau * i / steps
    sw = 24 * math.sin(ph)
    tracks["leg_fl"].append((t, {"rot": (sw, 0, 0), "loc": (0, max(0.0, 0.03 * math.cos(ph)), 0)}))
    tracks["leg_br"].append((t, {"rot": (sw, 0, 0), "loc": (0, max(0.0, 0.03 * math.cos(ph)), 0)}))
    tracks["leg_fr"].append((t, {"rot": (-sw, 0, 0), "loc": (0, max(0.0, -0.03 * math.cos(ph)), 0)}))
    tracks["leg_bl"].append((t, {"rot": (-sw, 0, 0), "loc": (0, max(0.0, -0.03 * math.cos(ph)), 0)}))
    tracks["body"].append((t, {"loc": (0, 0.014 * math.cos(2 * ph), 0), "rot": (0, 0, 3 * math.sin(ph))}))
    tracks["head"].append((t, {"rot": (5 * math.cos(2 * ph + 0.6), 0, -2 * math.sin(ph))}))
    tracks["ear_l"].append((t, {"rot": (7 * math.sin(2 * ph), 0, -3)}))
    tracks["ear_r"].append((t, {"rot": (7 * math.sin(2 * ph + 1.0), 0, 3)}))
    tracks["tail"].append((t, {"rot": (0, 0, 12 * math.sin(ph + 1.0))}))
life.cycle("move", T, tracks)

FINAL = {
    "root": {"rot": (0, 165, 0)},
    "body": {"loc": (0, -0.03, 0), "rot": (6, 0, 0), "scale": (1.06, 0.94, 1.04)},
    "head": {"rot": (-26, 0, 0), "loc": (0, -0.03, 0.02)},
    "ear_l": {"rot": (38, 0, -14)},
    "ear_r": {"rot": (38, 0, 14)},
    "tail": {"rot": (-30, 0, 0)},
    **{b: {"scale": (1, 0.94, 1)} for b in legs},
}
BREATH = {"body": {"loc": (0, -0.03, 0), "rot": (6, 0, 0), "scale": (1.07, 0.95, 1.05)}}
UP = {"head": {"rot": (16, 0, 0), "loc": (0, 0.03, 0.0)}, "ear_l": {"rot": (-14, 0, -6)}, "ear_r": {"rot": (-14, 0, 6)},
      "tail": {"rot": (-40, 0, 0)}}
BACK = {"ear_l": {"rot": (36, 0, -12)}, "ear_r": {"rot": (36, 0, 12)}}
react = {}
for bone in ("root", "body", "head", "ear_l", "ear_r", "tail", *legs):
    fin = FINAL.get(bone, REST)
    hop = {"loc": (0, 0.14, 0), "rot": (0, 40, 0)} if bone == "root" else (
        {"rot": (-14, 0, 0)} if bone.startswith("leg_f") else ({"rot": (14, 0, 0)} if bone.startswith("leg_b") else None))
    land = {"loc": (0, 0, 0), "rot": (0, 85, 0)} if bone == "root" else None
    keys = [(0, REST), (0.12, UP.get(bone, REST))]
    keys.append((0.3, hop or UP.get(bone, BACK.get(bone, REST))))
    keys.append((0.45, land or BACK.get(bone, UP.get(bone, REST))))
    keys += [(0.8, fin), (1.4, BREATH.get(bone, fin)), (2.0, fin)]
    react[bone] = keys
life.oneshot("react", 2.0, react, loop_from=0.8)

life.finish()
