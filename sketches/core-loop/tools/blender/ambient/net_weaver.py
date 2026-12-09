"""The Highdraft net-weaver (ambient life record, ambient_kinds.gd "net_weaver"; NB3 Tier-1 earth-tone rebuild).

A chubby cross-legged seated ringtail civilian wearing a wrapped weathered-oatmeal linen kimono smock cinched 360 deg
with a desaturated dusty-sage waist sash, holding a woven hemp-rope fishing-net hammock across its lap with trailing
cords draping onto the floor left and right. Wide fluffy cream cheek tufts, crisp chestnut-umber ringtail eye masks,
pointed cream-trimmed ears, and a massive plush S-curved striped ringtail sweeping right and curling upright with crisp
alternating chestnut-umber and warm-ivory bands. About 0.95 m tall seated, facing Godot -Z, origin at the ground.

Bones: root (seated robe base, crossed legs, trailing net loops), body (kimono torso, lapels, sage sash), head (face,
cheek tufts, eye masks, ears), arm_l, arm_r, net (woven lap net), tail (child of root), tail_tip (child of tail).
Clips: idle (2.5 s: weaving paws, head bob, tail sway), move (1.8 s: friendly wave greeting), react (2.0 s: curled into
a ball wrapped in its own tail; seamless hold loop from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/net_weaver.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from mathutils import Vector
from _life import Critter

life = Critter("net_weaver")

# Seated cross-legged oatmeal linen skirt base + chestnut-umber crossed shins & paws grounded at y = 0
life.ellipsoid("root", "smock", (0, 0.125, 0.0), (0.285, 0.125, 0.250), subsurf=0, u=12, v=6)
life.ellipsoid("root", "smock_shade", (0, 0.085, 0.025), (0.292, 0.075, 0.242), subsurf=0, u=12, v=5)
life.capsule("root", "rings", (0.205, 0.095, -0.01), (-0.11, 0.082, -0.235), 0.080, 0.068, subsurf=0, u=7, v=4)
life.capsule("root", "rings", (-0.205, 0.095, -0.01), (0.11, 0.088, -0.235), 0.080, 0.068, subsurf=0, u=7, v=4)
life.ellipsoid("root", "rings", (-0.155, 0.062, -0.268), (0.070, 0.056, 0.086), subsurf=0, u=8, v=5)
life.ellipsoid("root", "rings", (0.155, 0.066, -0.268), (0.070, 0.056, 0.086), subsurf=0, u=8, v=5)

# Grounded soft coiled hemp-rope loops draping naturally from the lap net onto the ground beside both knees
for s in (-1, 1):
    life.tube("root", "net",
              [(0.155 * s, 0.215, -0.255), (0.220 * s, 0.110, -0.235), (0.270 * s, 0.024, -0.210),
               (0.305 * s, 0.018, -0.145), (0.275 * s, 0.018, -0.095), (0.220 * s, 0.022, -0.125)],
              [0.015, 0.014, 0.014, 0.013, 0.013, 0.012], sides=6, subsurf=0, cap=0.8)
    life.tube("root", "net_dark",
              [(0.135 * s, 0.195, -0.275), (0.205 * s, 0.088, -0.268), (0.260 * s, 0.018, -0.242),
               (0.285 * s, 0.016, -0.185)],
              [0.012, 0.012, 0.011, 0.010], sides=5, subsurf=0, cap=0.8)

# Wrapped linen kimono torso with slim flush V-wrap chest lapels, warm ivory collar & 360-deg dusty sage waist sash
life.ellipsoid("body", "smock", (0, 0.368, 0.0), (0.268, 0.248, 0.246), subsurf=1, u=12, v=7)


def _smock_z(x, y, inset=0.005):
    k = max(0.05, 1.0 - (x / 0.268) ** 2 - ((y - 0.368) / 0.248) ** 2)
    return -(0.246 * math.sqrt(k) - inset)


life.ellipsoid("body", "cream", (0, 0.562, _smock_z(0, 0.562, 0.015)), (0.098, 0.048, 0.068), subsurf=0, u=8, v=4)
# Slim flush V-wrap kimono lapels hugging the exact torso curvature (zero floating chest planks!)
lapel_l = [(-0.088, 0.568), (-0.042, 0.515), (0.004, 0.458), (0.050, 0.398), (0.090, 0.340)]
lapel_r = [(0.088, 0.568), (0.055, 0.525), (0.020, 0.482), (-0.014, 0.440)]
life.tube("body", "smock_shade", [(x, y, _smock_z(x, y, 0.005)) for x, y in lapel_l],
          [0.014, 0.015, 0.015, 0.014, 0.013], sides=6, subsurf=0, cap=0.7)
life.tube("body", "smock_shade", [(x, y, _smock_z(x, y, 0.005)) for x, y in lapel_r],
          [0.014, 0.014, 0.014, 0.012], sides=6, subsurf=0, cap=0.7)
# 360-degree cinched dusty sage waist sash ring + tied front knot & hanging sash tails
life.lathe("body", "sash", (0, 0.282, 0.0),
           [(0.282, -0.044), (0.292, 0.0), (0.282, 0.044), (0.248, 0.036), (0.248, -0.036)],
           sides=16, subsurf=0, closed_loop=True)
life.ellipsoid("body", "sash_dark", (0, 0.286, -0.270), (0.070, 0.052, 0.046), subsurf=0, u=8, v=5)
for s in (-1, 1):
    life.ellipsoid("body", "sash_dark", (0.056 * s, 0.232, -0.278), (0.036, 0.076, 0.028), rot=(0, 0, -16 * s), subsurf=0, u=7, v=4)

# Expressive ringtail head: tawny-taupe crown, smoothly blended cream cheek tufts, eye masks & plush rounded ringtail ears
life.ellipsoid("head", "fur", (0, 0.722, -0.026), (0.205, 0.188, 0.194), subsurf=1, u=12, v=7)
life.ellipsoid("head", "cream", (0, 0.668, -0.172), (0.094, 0.068, 0.062), subsurf=0, u=10, v=5)
life.ellipsoid("head", "eye", (0, 0.678, -0.234), (0.034, 0.024, 0.022), subsurf=0, u=7, v=4)
for s in (-1, 1):
    # Soft integrated warm-ivory cheek tufts blended snugly into the ringtail head
    life.ellipsoid("head", "cream", (0.148 * s, 0.664, -0.096), (0.076, 0.058, 0.066), rot=(0, -14 * s, -10 * s), subsurf=0, u=9, v=5)
    life.ellipsoid("head", "fur", (0.156 * s, 0.708, -0.074), (0.062, 0.048, 0.056), subsurf=0, u=8, v=4)
    # Crisp dark chestnut-umber ringtail eye mask surrounding large glossy catchlit espresso eyes
    life.ellipsoid("head", "rings", (0.088 * s, 0.742, -0.162), (0.066, 0.062, 0.046), rot=(0, -14 * s, 10 * s), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "eye", (0.088 * s, 0.744, -0.196), (0.039, 0.046, 0.025), rot=(0, -10 * s, 0), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.077 * s, 0.763, -0.218), (0.014, 0.016, 0.009), subsurf=0, u=6, v=4)
    # Cute plush rounded ringtail ears (no lynx-spike caps!) with warm-ivory inner hollows
    life.capsule("head", "fur", (0.118 * s, 0.848, -0.015), (0.162 * s, 0.928, -0.012),
                 0.068, 0.048, subsurf=1, u=8, v=5, squash=(0.95, 0.56))
    life.ellipsoid("head", "cream", (0.140 * s, 0.888, -0.038), (0.034, 0.048, 0.013), rot=(0, 14 * s, -22 * s), subsurf=0, u=8, v=5)

# Kimono-sleeved arms with draped cuffs & chestnut-umber weaving paws
for s, bone in ((-1, "arm_l"), (1, "arm_r")):
    life.capsule(bone, "smock", (0.245 * s, 0.520, -0.02), (0.175 * s, 0.340, -0.20), 0.086, 0.074, subsurf=0, u=8, v=5)
    life.ellipsoid(bone, "smock_shade", (0.188 * s, 0.355, -0.185), (0.086, 0.055, 0.082), rot=(-32, 0, 12 * s), subsurf=0, u=7, v=4)
    life.ellipsoid(bone, "rings", (0.155 * s, 0.312, -0.252), (0.058, 0.048, 0.060), subsurf=0, u=8, v=5)

# Hero hook 2: soft curved woven hemp-rope hammock draped across the lap (delicate sagging diamond mesh, zero wagon wheel!)
NC = Vector((0, 0.240, -0.305))
life.ellipsoid("net", "net", tuple(NC), (0.156, 0.046, 0.130), rot=(-12, 0, 0), subsurf=1, u=12, v=6)
# Soft sagging braided rim rope draping from left paw across front lap up to right paw
rim_front = [(-0.152, 0.298, -0.258), (-0.105, 0.254, -0.355), (-0.045, 0.232, -0.415),
             (0.0, 0.226, -0.428), (0.045, 0.232, -0.415), (0.105, 0.254, -0.355), (0.152, 0.298, -0.258)]
rim_back = [(-0.148, 0.294, -0.245), (-0.075, 0.278, -0.228), (0.0, 0.272, -0.222),
            (0.075, 0.278, -0.228), (0.148, 0.294, -0.245)]
life.tube("net", "net_dark", rim_front, [0.013, 0.014, 0.015, 0.015, 0.015, 0.014, 0.013], sides=6, subsurf=0, cap=0.7)
life.tube("net", "net_dark", rim_back, [0.011, 0.012, 0.012, 0.012, 0.011], sides=5, subsurf=0, cap=0.7)
# Curved parallel diagonal diamond-mesh cords conforming smoothly over the hammock drape
for sign in (-1, 1):
    for offset in (-0.062, 0.0, 0.062):
        pts = []
        for t in (-0.11, -0.055, 0.0, 0.055, 0.11):
            px = t * 0.82 + offset * 0.65
            pz = sign * t * 0.65 - offset * 0.52
            if (px / 0.152) ** 2 + (pz / 0.126) ** 2 > 0.94:
                continue
            k = max(0.05, 1.0 - (px / 0.156) ** 2 - (pz / 0.130) ** 2)
            py = NC.y + 0.044 * math.sqrt(k) - 0.014 * (pz / 0.130) + 0.002
            pts.append((NC.x + px, py, NC.z + pz))
        if len(pts) >= 2:
            life.tube("net", "net_dark", pts, [0.0072] * len(pts), sides=5, subsurf=0, cap=0.6)

# Hero hook 3: massive plush S-curved ringtail sweeping right & curling upright with smooth banded umber/ivory rings
TAIL = [(0.12, 0.16, 0.22), (0.24, 0.15, 0.27), (0.38, 0.14, 0.24), (0.50, 0.13, 0.14), (0.55, 0.13, 0.0),
        (0.54, 0.13, -0.14), (0.48, 0.14, -0.27), (0.40, 0.15, -0.37)]
TR = [0.072, 0.092, 0.106, 0.116, 0.116, 0.110, 0.100, 0.092]
TIP = [(0.40, 0.15, -0.37), (0.47, 0.19, -0.46), (0.53, 0.28, -0.50), (0.54, 0.40, -0.48), (0.50, 0.50, -0.43), (0.45, 0.56, -0.38)]
TIPR = [0.092, 0.092, 0.086, 0.078, 0.065, 0.046]


def dense(points, radii, n):
    out, rr = [], []
    P = [Vector(q) for q in points]
    for i in range(len(P) - 1):
        p0, p1, p2, p3 = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
        for k in range(n):
            t = k / n
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
            rr.append(radii[i] + (radii[i + 1] - radii[i]) * t)
    out.append(P[-1])
    rr.append(radii[-1])
    return [tuple(q) for q in out], rr


tp, tr = dense(TAIL, TR, 2)
t_cols = ["rings" if (i // 2) % 2 == 0 else "smock" for i in range(len(tp) - 1)]
life.banded_tube("tail", t_cols, tp, tr, sides=10, subsurf=0, cap=0.9)

ip, ir = dense(TIP, TIPR, 2)
start = len(tp) - 1
tip_cols = ["rings" if ((i + start) // 2) % 2 == 0 else "smock" for i in range(len(ip) - 1)]
tip_cols[-1] = "rings"
life.banded_tube("tail_tip", tip_cols, ip, ir, sides=10, subsurf=0, cap=0.9)

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.2, 0.0), "root"),
    ("head", (0, 0.56, -0.02), "body"),
    ("arm_l", (-0.24, 0.5, -0.02), "body"),
    ("arm_r", (0.24, 0.5, -0.02), "body"),
    ("net", (0, 0.24, -0.31), "body"),
    ("tail", (0.12, 0.16, 0.22), "root"),
    ("tail_tip", (0.4, 0.15, -0.37), "tail"),
])

REST = {}

life.cycle("idle", 2.5, {
    "body": [(0, REST), (0.6, {"scale": (1, 1.025, 1)}), (1.25, REST), (1.85, {"scale": (1, 1.025, 1)})],
    "head": [(0, REST), (0.5, {"rot": (6, 0, 0)}), (1.0, {"rot": (2, 0, 4), "loc": (0, -0.004, 0)}),
             (1.5, {"rot": (7, 0, -3)}), (2.0, {"rot": (3, 0, 1)})],
    "arm_l": [(0, REST), (0.3, {"rot": (7, 0, 0), "loc": (0, 0.006, -0.01)}), (0.6, {"rot": (-3, 0, 2)}),
              (1.25, {"rot": (6, 0, 0), "loc": (0, 0.006, -0.01)}), (1.55, {"rot": (-3, 0, -2)}), (1.9, REST)],
    "arm_r": [(0, REST), (0.45, {"rot": (-4, 0, 0)}), (0.8, {"rot": (7, 0, -2), "loc": (0, 0.006, -0.01)}),
              (1.5, {"rot": (-4, 0, 2)}), (1.85, {"rot": (7, 0, 0), "loc": (0, 0.006, -0.01)}), (2.2, REST)],
    "net": [(0, REST), (0.6, {"rot": (2, 0, 3)}), (1.25, {"rot": (-1, 0, -3)}), (1.85, {"rot": (2, 0, 2)})],
    "tail": [(0, REST), (0.8, {"rot": (0, 7, 0)}), (1.6, {"rot": (0, -5, 0)})],
    "tail_tip": [(0, REST), (0.6, {"rot": (0, 10, 4)}), (1.3, {"rot": (0, -12, -4)}), (1.9, {"rot": (0, 6, 2)})],
})

UP = -150
life.cycle("move", 1.8, {
    "arm_r": [(0, REST), (0.35, {"rot": (UP, 0, 0), "loc": (0, 0.0, 0)}), (0.6, {"rot": (UP, 0, 22)}), (0.85, {"rot": (UP, 0, -12)}),
              (1.1, {"rot": (UP, 0, 22)}), (1.35, {"rot": (UP, 0, -12)}), (1.55, {"rot": (UP * 0.6, 0, 0)})],
    "arm_l": [(0, REST), (0.7, {"rot": (6, 0, 0)}), (1.2, {"rot": (-3, 0, 0)})],
    "body": [(0, REST), (0.6, {"rot": (0, 0, -3), "scale": (1, 1.02, 1)}), (1.2, {"rot": (0, 0, 3)})],
    "head": [(0, REST), (0.35, {"rot": (-6, 0, 7)}), (1.0, {"rot": (-3, 0, -6)}), (1.5, {"rot": (-5, 0, 5)})],
    "net": [(0, REST), (0.7, {"rot": (3, 0, 2)}), (1.2, {"rot": (-2, 0, -2)})],
    "tail": [(0, REST), (0.7, {"rot": (0, 5, 0)}), (1.2, {"rot": (0, -4, 0)})],
    "tail_tip": [(0, REST), (0.3, {"rot": (-8, 0, 0)}), (0.55, {"rot": (-8, 0, 18)}), (0.8, {"rot": (-8, 0, -18)}),
                 (1.05, {"rot": (-8, 0, 18)}), (1.3, {"rot": (-8, 0, -18)}), (1.55, {"rot": (-4, 0, 0)})],
})

CURL = {
    "body": {"loc": (0, -0.07, 0.0), "rot": (-34, 0, 0), "scale": (1.1, 0.88, 1.1)},
    "head": {"loc": (0, -0.02, -0.03), "rot": (-38, 0, 0)},
    "arm_l": {"loc": (0.03, -0.02, -0.02), "rot": (-10, 0, 14)},
    "arm_r": {"loc": (-0.03, -0.02, -0.02), "rot": (-10, 0, -14)},
    "net": {"loc": (0, -0.06, 0.0), "rot": (-20, 0, 0), "scale": 0.8},
    "tail": {"rot": (0, 40, 0)},
    "tail_tip": {"rot": (0, 80, 0)},
}
BREATH = {"body": {"loc": (0, -0.07, 0.0), "rot": (-34, 0, 0), "scale": (1.12, 0.9, 1.12)}}
START = {
    "body": {"scale": (1, 1.05, 1), "loc": (0, 0.02, 0)},
    "head": {"rot": (10, 0, 0), "loc": (0, 0.02, 0)},
    "arm_l": {"rot": (-30, 0, 6)},
    "arm_r": {"rot": (-30, 0, -6)},
    "net": {"rot": (-6, 0, 0)},
    "tail": {"rot": (0, -8, 0)},
    "tail_tip": {"rot": (-30, 0, 0)},
}
react = {}
for bone, curled in CURL.items():
    react[bone] = [(0, REST), (0.12, START[bone]), (0.55, curled), (0.8, curled), (1.4, BREATH.get(bone, curled)), (2.0, curled)]
life.oneshot("react", 2.0, react, loop_from=0.8)

life.finish()
