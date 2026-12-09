"""The Highdraft bighorn lamb (ambient life record, ambient_kinds.gd "bighorn_lamb"; NB3 Tier-1 earth-tone rebuild).

A soft woolly warm-cream cloud of layered fleece puffs on four sturdy taupe legs with cloven stone hooves, a gentle taupe
muzzle, cupped floppy ears, a cream chest bib and tail tuft, and two thick gently ribbed curled stone-grey nub horns: the
silhouette hook, round-ended and non-threatening. Desaturated warm earth/sandstone/taupe gouache (ZERO purple/lavender,
ZERO HAZARD red, ZERO combat outlines). About 0.70 m tall to the horn tops, facing Godot -Z, origin on the ground.

Bones: root, body (wool, chest bib ride it), head (face, muzzle, eyes, horns, forelock), jaw (child of head), ear_l, ear_r
(children of head), tail (child of body), leg_fl, leg_fr, leg_bl, leg_br (leg and hoof).
Clips: idle (2.8 s), move (1.2 s), react (2.0 s; seamless hold loop from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/bighorn_lamb.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _life
from _life import Critter

# Approved NB3 Tier-1 neutral earth/sandstone/taupe gouache palette (ZERO purple/lavender, ZERO HAZARD red)
EARTH_PALETTE = {
    "wool": "e3d6bd",       # warm cream-ivory fleece
    "wool_shade": "cabaa0", # shaded warm oatmeal wool flanks/underside
    "cream": "f2eadb",      # bright warm ivory chest bib, tail tuft, eye highlight
    "face": "947d6a",       # warm desaturated taupe muzzle, ears, upper legs
    "face_dark": "786454",  # deeper taupe inner ears, muzzle tip, ankle fetlocks
    "horn": "a89d8e",       # weathered stone-grey ribbed curled horns
    "hoof": "5c5047",       # dark umber-slate rounded hooves
    "eye": "2a221d",        # warm dark espresso eyes & cleft nose
}


def _check_earth_palette(critter):
    """Assert every vertex colour uses EARTH_PALETTE, with zero purple/lavender and zero HAZARD red."""
    attr = critter.mesh.data.color_attributes["Color"]
    lin = {tuple(round(x, 3) for x in _life.common.rgba(h)[:3]): name for name, h in EARTH_PALETTE.items()}
    counts = {}
    total = 0
    for poly in critter.mesh.data.polygons:
        for li in poly.loop_indices:
            c = tuple(round(x, 3) for x in attr.data[li].color[:3])
            counts[lin.get(c, "?")] = counts.get(lin.get(c, "?"), 0) + 1
            total += 1
    assert "?" not in counts, "vertex colour not from EARTH_PALETTE: %s" % counts
    for name, hexs in EARTH_PALETTE.items():
        h, s, _v = _life.hsv(_life.hex_rgb(hexs))
        assert not (240.0 <= h <= 330.0 and s >= 0.12), "forbidden purple/lavender colour %s (%s)" % (name, hexs)
        assert not ((h < 14.0 or h > 345.0) and s >= 0.55), "forbidden HAZARD red colour %s (%s)" % (name, hexs)
    neutral = sum(n for name, n in counts.items() if _life.hsv(_life.hex_rgb(EARTH_PALETTE[name]))[1] < 0.18)
    return neutral / max(total, 1)


life = Critter("bighorn_lamb")
life.row["palette"] = dict(EARTH_PALETTE)
life.check_life = lambda: _check_earth_palette(life)

HY = 0.49
HZ = -0.20

# Layered woolly fleece cloud: warm ivory upper billows + shaded oatmeal underside/flanks + cream chest bib
life.ellipsoid("body", "wool", (0, 0.30, 0.02), (0.175, 0.148, 0.205), subsurf=0, u=14, v=9)
life.ellipsoid("body", "wool_shade", (0, 0.225, 0.02), (0.145, 0.085, 0.175), subsurf=0, u=12, v=7)
for s in (-1, 1):
    life.ellipsoid("body", "wool", (0.105 * s, 0.335, -0.085), (0.112, 0.105, 0.112), subsurf=0, u=10, v=7)
    life.ellipsoid("body", "wool", (0.105 * s, 0.315, 0.145), (0.112, 0.108, 0.115), subsurf=0, u=10, v=7)
    life.ellipsoid("body", "wool_shade", (0.125 * s, 0.255, 0.03), (0.082, 0.078, 0.115), subsurf=0, u=10, v=6)
life.ellipsoid("body", "wool", (0, 0.405, 0.015), (0.118, 0.078, 0.145), subsurf=0, u=10, v=7)
life.ellipsoid("body", "wool", (0, 0.382, -0.145), (0.105, 0.098, 0.088), subsurf=0, u=10, v=7)
life.ellipsoid("body", "wool", (0, 0.365, 0.165), (0.102, 0.092, 0.090), subsurf=0, u=10, v=7)
life.ellipsoid("body", "cream", (0, 0.260, -0.168), (0.068, 0.062, 0.044), subsurf=0, u=10, v=7)

# Gentle taupe head, tapered snout, expressive eyes with catchlight, woolly forelock, and ribbed curled horns
life.ellipsoid("head", "face", (0, HY, HZ), (0.094, 0.088, 0.102), subsurf=0, u=12, v=8)
life.ellipsoid("head", "face", (0, HY - 0.028, HZ - 0.076), (0.056, 0.046, 0.062), subsurf=0, u=10, v=7)
life.ellipsoid("head", "face_dark", (0, HY - 0.022, HZ - 0.120), (0.034, 0.026, 0.028), subsurf=0, u=8, v=6)
life.ellipsoid("head", "eye", (0, HY - 0.015, HZ - 0.142), (0.020, 0.014, 0.014), subsurf=0, u=8, v=6)
life.ellipsoid("jaw", "face_dark", (0, HY - 0.063, HZ - 0.070), (0.040, 0.025, 0.050), subsurf=0, u=10, v=6)
for s in (-1, 1):
    life.ellipsoid("head", "eye", (0.069 * s, HY + 0.018, HZ - 0.066), (0.025, 0.030, 0.019), subsurf=0, u=10, v=6)
    life.ellipsoid("head", "cream", (0.076 * s, HY + 0.028, HZ - 0.081), (0.0085, 0.0095, 0.006), subsurf=0, u=6, v=4)
    # Thick, gently ribbed, round-ended curled bighorn nub horns
    cx, cy = 0.124 * s, HY + 0.092
    pts, rad = [], []
    angles = [202, 174, 146, 118, 90, 62, 34, 6, -22, -50, -78, -106, -134]
    for i, a in enumerate(angles):
        r = 0.062 - 0.0028 * i
        pts.append((cx + r * math.cos(math.radians(a)) * s, cy + r * math.sin(math.radians(a)), HZ + 0.016 - 0.0040 * i))
        rib = 0.0026 if (i % 2 == 1 and 0 < i < len(angles) - 1) else 0.0
        rad.append(0.038 - 0.0011 * i + rib)
    life.tube("head", "horn", pts, rad, sides=8, subsurf=0, cap=0.9)

# Cupped drooping ears with darker inner hollow
for s, bone in ((-1, "ear_l"), (1, "ear_r")):
    life.ellipsoid(bone, "face", (0.114 * s, HY - 0.014, HZ + 0.036), (0.023, 0.062, 0.038), rot=(0, 0, -16 * s), subsurf=0, u=10, v=6)
    life.ellipsoid(bone, "face_dark", (0.106 * s, HY - 0.020, HZ + 0.024), (0.014, 0.044, 0.022), rot=(0, 0, -16 * s), subsurf=0, u=8, v=5)

# Fluffy woolly forelock crown tuft between the horn bases
life.ellipsoid("head", "wool", (0, HY + 0.086, HZ - 0.014), (0.064, 0.044, 0.066), subsurf=0, u=10, v=6)
life.ellipsoid("head", "cream", (0, HY + 0.098, HZ - 0.040), (0.042, 0.030, 0.042), subsurf=0, u=8, v=5)

# Fluffy bobbed cream tail tuft
life.ellipsoid("tail", "cream", (0, 0.315, 0.228), (0.042, 0.046, 0.038), subsurf=0, u=10, v=6)
life.ellipsoid("tail", "wool_shade", (0, 0.295, 0.214), (0.034, 0.032, 0.030), subsurf=0, u=8, v=5)

# Four sturdy taupe legs with wool shoulder cuffs, deeper taupe fetlocks, and dark rounded cloven hooves
LEGS = {"leg_fl": (-0.085, -0.10), "leg_fr": (0.085, -0.10), "leg_bl": (-0.095, 0.13), "leg_br": (0.095, 0.13)}
for bone, (x, z) in LEGS.items():
    life.ellipsoid(bone, "wool_shade", (x, 0.225, z), (0.058, 0.052, 0.060), subsurf=0, u=8, v=5)
    life.capsule(bone, "face", (x, 0.23, z), (x, 0.075, z), 0.046, 0.038, subsurf=0, u=8, v=6)
    life.capsule(bone, "face_dark", (x, 0.095, z), (x, 0.042, z), 0.039, 0.036, subsurf=0, u=8, v=5)
    life.ellipsoid(bone, "hoof", (x, 0.028, z - 0.008), (0.042, 0.029, 0.052), subsurf=0, u=10, v=6)

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.29, 0.02), "root"),
    ("head", (0, 0.46, -0.17), "body"),
    ("jaw", (0, HY - 0.05, HZ - 0.04), "head"),
    ("ear_l", (-0.09, HY + 0.03, HZ + 0.035), "head"),
    ("ear_r", (0.09, HY + 0.03, HZ + 0.035), "head"),
    ("tail", (0, 0.32, 0.2), "body"),
    ("leg_fl", (-0.085, 0.24, -0.1), "root"),
    ("leg_fr", (0.085, 0.24, -0.1), "root"),
    ("leg_bl", (-0.095, 0.24, 0.13), "root"),
    ("leg_br", (0.095, 0.24, 0.13), "root"),
])

REST = {}
LEGS_ = list(LEGS)
EARS = ("ear_l", "ear_r")

chew = []
for i in range(8):
    chew.append((i * 0.35, {"rot": (-13 if i % 2 else 0, 0, 0)}))
life.cycle("idle", 2.8, {
    "body": [(0, REST), (0.7, {"scale": (1.012, 1.02, 1.012), "loc": (0.004, 0, 0), "rot": (0, 0, 1.2)}),
             (1.4, {"loc": (0.007, -0.004, 0), "rot": (0, 0, 2.2)}),
             (2.1, {"scale": (1.012, 1.02, 1.012), "loc": (0.002, 0, 0), "rot": (0, 0, 0.8)})],
    "head": [(0, REST), (0.7, {"rot": (-3, 0, 1.5), "loc": (0, -0.003, 0)}), (1.4, {"rot": (1, 0, 3)}),
             (2.1, {"rot": (-3, 0, -1.5), "loc": (0, -0.003, 0)})],
    "jaw": chew,
    "ear_l": [(0, REST), (0.9, REST), (1.05, {"rot": (0, 0, -32)}), (1.2, {"rot": (0, 0, -4)}), (1.35, {"rot": (0, 0, -26)}),
              (1.6, REST), (2.1, {"rot": (0, 0, -3)})],
    "ear_r": [(0, REST), (0.7, {"rot": (0, 0, 3)}), (1.4, {"rot": (0, 0, 1)}), (2.1, {"rot": (0, 0, 4)})],
    "tail": [(0, REST), (0.7, {"rot": (0, 0, 6)}), (1.4, REST), (2.1, {"rot": (0, 0, -6)})],
    "leg_bl": [(0, REST), (1.4, {"scale": (1, 0.985, 1)})],
    "leg_br": [(0, REST), (0.7, {"scale": (1, 0.985, 1)}), (1.4, REST)],
})

UP = 0.075


def hop(t0):
    k = {"body": [], "head": [], "tail": [], "ear_l": [], "ear_r": []}
    for bone in LEGS_:
        k[bone] = []
    frames = [
        (0.0, -0.014, 0.0, 0.92, 4, {"f": (-10, 0.93), "b": (12, 0.93)}, 2),
        (0.14, UP * 0.7, UP * 0.7 + 0.025, 1.0, -7, {"f": (-24, 1.05), "b": (-34, 1.08)}, 6),
        (0.3, UP, UP + 0.03, 1.0, -1, {"f": (28, 0.78), "b": (-12, 0.78)}, 8),
        (0.45, UP * 0.55, UP * 0.55 + 0.012, 1.0, 6, {"f": (30, 0.95), "b": (22, 0.92)}, 4),
    ]
    for (t, by, ly, sy, pitch, legpose, ear) in frames:
        t = t0 + t
        k["body"].append((t, {"loc": (0, by, 0), "rot": (pitch, 0, 0), "scale": (1 + (1 - sy) * 0.4, sy if sy < 1 else 1.0, 1 + (1 - sy) * 0.4)}))
        k["head"].append((t, {"rot": (-pitch * 1.4, 0, 0)}))
        k["tail"].append((t, {"rot": (pitch * -2 + 8, 0, 0)}))
        k["ear_l"].append((t, {"rot": (0, 0, -ear * 2.5)}))
        k["ear_r"].append((t, {"rot": (0, 0, ear * 2.5)}))
        for bone in LEGS_:
            rot, sc = legpose["f" if bone.startswith("leg_f") else "b"]
            k[bone].append((t, {"loc": (0, ly, 0), "rot": (rot, 0, 0), "scale": (1, sc, 1)}))
    return k


a, b = hop(0.0), hop(0.6)
move = {bone: a[bone] + b[bone] for bone in a}
life.cycle("move", 1.2, move)

START = {
    "body": {"loc": (0, 0.014, 0), "rot": (-3, 0, 0), "scale": (0.98, 1.05, 0.98)},
    "head": {"rot": (24, 0, 0), "loc": (0, 0.012, 0.004)},
    "jaw": {"rot": (-4, 0, 0)},
    "ear_l": {"rot": (0, 0, 20)},
    "ear_r": {"rot": (0, 0, -20)},
    "tail": {"rot": (-18, 0, 0)},
    **{b: {"loc": (0, 0.014, 0), "scale": (1.0, 1.05, 1.0)} for b in LEGS_},
}
PRONK = {
    "body": {"loc": (0, 0.1, 0), "rot": (5, 0, 0), "scale": (0.98, 1.04, 0.98)},
    "head": {"rot": (14, 0, 0), "loc": (0, 0.01, 0)},
    "jaw": {"rot": (-6, 0, 0)},
    "ear_l": {"rot": (0, 0, 28)},
    "ear_r": {"rot": (0, 0, -28)},
    "tail": {"rot": (-26, 0, 0)},
    "leg_fl": {"loc": (0, 0.11, 0), "rot": (22, 0, 0), "scale": (1.0, 1.05, 1.0)},
    "leg_fr": {"loc": (0, 0.11, 0), "rot": (22, 0, 0), "scale": (1.0, 1.05, 1.0)},
    "leg_bl": {"loc": (0, 0.11, 0), "rot": (-18, 0, 0), "scale": (1.0, 1.05, 1.0)},
    "leg_br": {"loc": (0, 0.11, 0), "rot": (-18, 0, 0), "scale": (1.0, 1.05, 1.0)},
}
LAND = {
    "body": {"loc": (0, -0.045, 0), "rot": (-6, 0, 0), "scale": (1.08, 0.88, 1.06)},
    "head": {"rot": (8, 0, 0)},
    "jaw": REST,
    "ear_l": {"rot": (0, 0, 8)},
    "ear_r": {"rot": (0, 0, -8)},
    "tail": {"rot": (-8, 0, 0)},
    **{b: {"loc": (0, -0.045, 0), "scale": (1.04, 0.82, 1.04)} for b in LEGS_},
}
CROUCH = {
    "body": {"loc": (0, -0.08, 0), "rot": (-4, 0, 0), "scale": (1.12, 0.84, 1.08)},
    "head": {"rot": (14, 0, 0), "loc": (0, -0.012, -0.004)},
    "jaw": REST,
    "ear_l": {"rot": (0, 0, 14)},
    "ear_r": {"rot": (0, 0, -14)},
    "tail": {"rot": (-4, 0, 0)},
    **{b: {"loc": (0, -0.08, 0), "scale": (1.06, 0.67, 1.06)} for b in LEGS_},
}
BREATH = {
    "body": {"loc": (0, -0.08, 0), "rot": (-4, 0, 0), "scale": (1.125, 0.86, 1.085)},
    "head": {"rot": (16, 0, 0), "loc": (0, -0.012, -0.004)},
    "ear_l": {"rot": (0, 0, 17)},
    "ear_r": {"rot": (0, 0, -17)},
}
react = {}
for bone in CROUCH:
    react[bone] = [(0, REST), (0.18, START[bone]), (0.36, PRONK[bone]), (0.6, LAND[bone]), (0.8, CROUCH[bone]),
                   (1.4, BREATH.get(bone, CROUCH[bone])), (2.0, CROUCH[bone])]
life.oneshot("react", 2.0, react, loop_from=0.8)

life.finish()
