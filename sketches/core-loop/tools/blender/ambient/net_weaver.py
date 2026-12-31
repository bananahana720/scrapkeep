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
import bmesh
from mathutils import Vector
from _life import Critter, _B, _m, pair, tracks

life = Critter("net_weaver")

# Seated cross-legged oatmeal linen skirt base + chestnut-umber crossed shins & paws grounded at y = 0
life.ellipsoid("root", "smock", (0, 0.125, 0.0), (0.285, 0.125, 0.250), subsurf=0, u=12, v=6)
life.ellipsoid("root", "smock_shade", (0, 0.085, 0.025), (0.292, 0.075, 0.242), subsurf=0, u=12, v=5)
life.capsule("root", "rings", (0.205, 0.095, -0.01), (-0.11, 0.082, -0.235), 0.080, 0.068, subsurf=0, u=7, v=4)
life.capsule("root", "rings", (-0.205, 0.095, -0.01), (0.11, 0.088, -0.235), 0.080, 0.068, subsurf=0, u=7, v=4)
life.ellipsoid("root", "rings", (-0.155, 0.062, -0.268), (0.070, 0.056, 0.086), subsurf=0, u=8, v=5)
life.ellipsoid("root", "rings", (0.155, 0.066, -0.268), (0.070, 0.056, 0.086), subsurf=0, u=8, v=5)

# Soft grounded hemp-rope loops resting flat on the ground beside the crossed ankles (zero rigid chopsticks!)
for s in (-1, 1):
    coil = [
        (0.195 * s, 0.022, -0.235), (0.255 * s, 0.016, -0.205), (0.275 * s, 0.015, -0.145),
        (0.245 * s, 0.015, -0.095), (0.195 * s, 0.016, -0.115), (0.215 * s, 0.016, -0.175),
    ]
    life.tube("root", "net", coil, [0.013, 0.013, 0.012, 0.012, 0.011, 0.011], sides=6, subsurf=0, cap=0.8)

# Continuous pear-shaped wrapped oatmeal kimono torso with crisp horizontal sage waist sash (zero stair-step VCs, zero sash clip!)
bp = life.part("body")
KIMONO_PROF = [
    (0.246, 0.165), (0.258, 0.215), (0.250, 0.260), (0.250, 0.322), (0.244, 0.380),
    (0.228, 0.440), (0.200, 0.495), (0.165, 0.542), (0.126, 0.580),
]
SIDES = 24
with bp.region(bevel=0, subsurf=0, detail=1):
    mat = _B @ _m((0, 0.0, 0.0), (0, 0, 0), (1.03, 1.0, 0.94))
    rings = []
    for rad, yy in KIMONO_PROF:
        rings.append([bp.bm.verts.new(mat @ Vector((rad * math.cos(math.tau * j / SIDES), yy, rad * math.sin(math.tau * j / SIDES))))
                      for j in range(SIDES)])
    v_bot = bp.bm.verts.new(mat @ Vector((0, KIMONO_PROF[0][1], 0)))
    v_top = bp.bm.verts.new(mat @ Vector((0, KIMONO_PROF[-1][1], 0)))
    smock_f, sash_f, all_f = [], [], []
    for i in range(len(KIMONO_PROF) - 1):
        ymid = 0.5 * (KIMONO_PROF[i][1] + KIMONO_PROF[i + 1][1])
        for j in range(SIDES):
            k = (j + 1) % SIDES
            f = bp.bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
            all_f.append(f)
            if 0.255 <= ymid <= 0.325:
                sash_f.append(f)
            else:
                smock_f.append(f)
    for j in range(SIDES):
        k = (j + 1) % SIDES
        f0 = bp.bm.faces.new((v_bot, rings[0][k], rings[0][j]))
        f1 = bp.bm.faces.new((v_top, rings[-1][j], rings[-1][k]))
        all_f.extend((f0, f1))
        smock_f.extend((f0, f1))
    bmesh.ops.recalc_face_normals(bp.bm, faces=all_f)
    bp.paint(smock_f, "critter", life.col("smock"))
    bp.paint(sash_f, "critter", life.col("sash"))


def _kimono_pt(theta_deg, yy, dr=0.0):
    """Point on the smooth pear-shaped kimono front surface (theta_deg=0 at center -Z, + right, - left)."""
    rad = KIMONO_PROF[0][0]
    for i in range(len(KIMONO_PROF) - 1):
        r0, y0 = KIMONO_PROF[i]
        r1, y1 = KIMONO_PROF[i + 1]
        if y0 <= yy <= y1:
            t = (yy - y0) / max(1e-6, y1 - y0)
            rad = r0 + (r1 - r0) * t
            break
    a = math.radians(theta_deg)
    return Vector(((rad + dr) * 1.03 * math.sin(a), yy, -(rad + dr) * 0.94 * math.cos(a)))


def _add_flush_lapel(pts_ty, half_w=0.014, thick=0.006, col="smock_shade"):
    """Closed watertight flat curved cloth lapel strip hugging the exact kimono surface (zero Tetris stair-steps!)."""
    with bp.region(bevel=0, subsurf=0, detail=1):
        n = len(pts_ty)
        o0, o1, i0, i1 = [], [], [], []
        for idx, (th, yy) in enumerate(pts_ty):
            p = _kimono_pt(th, yy, 0.002)
            p_prev = _kimono_pt(*pts_ty[max(0, idx - 1)], 0.002)
            p_next = _kimono_pt(*pts_ty[min(n - 1, idx + 1)], 0.002)
            tang = (p_next - p_prev).normalized()
            nrm = Vector((p.x, 0.0, p.z)).normalized()
            side = tang.cross(nrm).normalized()
            o0.append(bp.bm.verts.new(_B @ (p - side * half_w + nrm * thick)))
            o1.append(bp.bm.verts.new(_B @ (p + side * half_w + nrm * thick)))
            i0.append(bp.bm.verts.new(_B @ (p - side * half_w - nrm * 0.004)))
            i1.append(bp.bm.verts.new(_B @ (p + side * half_w - nrm * 0.004)))
        fs = []
        for k in range(n - 1):
            fs.append(bp.bm.faces.new((o0[k], o1[k], o1[k + 1], o0[k + 1])))
            fs.append(bp.bm.faces.new((i0[k], i0[k + 1], i1[k + 1], i1[k])))
            fs.append(bp.bm.faces.new((o0[k], o0[k + 1], i0[k + 1], i0[k])))
            fs.append(bp.bm.faces.new((o1[k], i1[k], i1[k + 1], o1[k + 1])))
        fs.append(bp.bm.faces.new((o0[0], i0[0], i1[0], o1[0])))
        fs.append(bp.bm.faces.new((o0[-1], o1[-1], i1[-1], i0[-1])))
        bmesh.ops.recalc_face_normals(bp.bm, faces=fs)
        bp.paint(fs, "critter", life.col(col))


# Smooth diagonal Y-crossover kimono V-lapels flush on the oatmeal smock (zero blocky staircase or chin puff!)
_add_flush_lapel([(-24 + 46 * k / 7.0, 0.556 - 0.228 * k / 7.0) for k in range(8)], half_w=0.015, thick=0.0055)
_add_flush_lapel([(24 - 28 * k / 5.0, 0.556 - 0.125 * k / 5.0) for k in range(6)], half_w=0.014, thick=0.0050)

# Expressive ringtail head: tawny-taupe crown, smoothly blended cream cheeks (zero stray cheek lump!), masks & rounded-triangle ears
life.ellipsoid("head", "fur", (0, 0.708, -0.024), (0.205, 0.186, 0.192), subsurf=1, u=12, v=7)
life.ellipsoid("head", "cream", (0, 0.654, -0.170), (0.094, 0.066, 0.062), subsurf=0, u=10, v=5)
life.ellipsoid("head", "eye", (0, 0.664, -0.232), (0.034, 0.024, 0.022), subsurf=0, u=7, v=4)
for s in (-1, 1):
    life.ellipsoid("head", "cream", (0.142 * s, 0.652, -0.096), (0.072, 0.056, 0.064), rot=(0, -14 * s, -8 * s), subsurf=0, u=9, v=5)
    life.ellipsoid("head", "rings", (0.088 * s, 0.728, -0.160), (0.066, 0.062, 0.046), rot=(0, -14 * s, 10 * s), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "eye", (0.088 * s, 0.730, -0.194), (0.039, 0.046, 0.024), rot=(0, -10 * s, 0), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.078 * s, 0.748, -0.214), (0.013, 0.015, 0.006), subsurf=0, u=6, v=4)
    # Shorter, broader rounded-triangle ringtail ears matching NB3 (zero tall narrow pegs!)
    life.capsule("head", "fur", (0.118 * s, 0.822, -0.014), (0.150 * s, 0.876, -0.012),
                 0.074, 0.030, subsurf=1, u=8, v=5, squash=(0.95, 0.48))
    life.ellipsoid("head", "cream", (0.134 * s, 0.848, -0.039), (0.030, 0.034, 0.010), rot=(0, 14 * s, -22 * s), subsurf=0, u=8, v=5)

# Soft sloped kimono sleeves tucked cleanly inside back & shoulder silhouette + smooth concentric wrist cuffs
for s, bone in ((-1, "arm_l"), (1, "arm_r")):
    fore = "fore" + bone[3:]
    life.capsule(bone, "smock", (0.158 * s, 0.456, -0.048), (0.172 * s, 0.386, -0.160), 0.064, 0.060, subsurf=0, u=10, v=6)
    life.capsule(fore, "smock", (0.172 * s, 0.386, -0.160), (0.158 * s, 0.336, -0.262), 0.060, 0.056, subsurf=0, u=10, v=6)
    life.ellipsoid(fore, "smock_shade", (0.158 * s, 0.334, -0.265), (0.062, 0.058, 0.056), subsurf=0, u=9, v=5)
    life.ellipsoid(fore, "rings", (0.154 * s, 0.312, -0.308), (0.052, 0.044, 0.054), subsurf=0, u=8, v=5)

# Hero hook 2: soft curved woven hemp-rope hammock slung cleanly forward of the waist sash (4.5+ cm clear, ZERO green clip!)
np_ = life.part("net")
N_U, N_V = 12, 8
with np_.region(bevel=0, subsurf=0, detail=1):
    top_g, bot_g = [], []
    for i in range(N_U + 1):
        u = -1.0 + 2.0 * i / N_U
        col_t, col_b = [], []
        for j in range(N_V + 1):
            v = j / N_V
            x = u * (0.156 - 0.022 * v * v)
            sag = 0.070 * (1.0 - u * u) * (0.35 + 0.65 * math.sin(math.pi * v * 0.85))
            y = 0.296 - sag - 0.048 * v
            z = -0.315 - 0.140 * v + 0.020 * u * u
            thick = 0.014 * (1.0 - 0.25 * u * u)
            col_t.append(np_.bm.verts.new(_B @ Vector((x, y, z))))
            col_b.append(np_.bm.verts.new(_B @ Vector((x, y - thick, z))))
        top_g.append(col_t)
        bot_g.append(col_b)
    net_f, cord_f, all_f = [], [], []
    for i in range(N_U):
        for j in range(N_V):
            ft = np_.bm.faces.new((top_g[i][j], top_g[i + 1][j], top_g[i + 1][j + 1], top_g[i][j + 1]))
            fb = np_.bm.faces.new((bot_g[i][j], bot_g[i][j + 1], bot_g[i + 1][j + 1], bot_g[i + 1][j]))
            all_f.extend((ft, fb))
            if (i + j) % 2 == 0 or i in (0, N_U - 1) or j in (0, N_V - 1):
                cord_f.extend((ft, fb))
            else:
                net_f.extend((ft, fb))
    for i in range(N_U):
        f0 = np_.bm.faces.new((top_g[i][0], bot_g[i][0], bot_g[i + 1][0], top_g[i + 1][0]))
        f1 = np_.bm.faces.new((top_g[i][N_V], top_g[i + 1][N_V], bot_g[i + 1][N_V], bot_g[i][N_V]))
        all_f.extend((f0, f1))
        cord_f.extend((f0, f1))
    for j in range(N_V):
        fl = np_.bm.faces.new((top_g[0][j], top_g[0][j + 1], bot_g[0][j + 1], bot_g[0][j]))
        fr = np_.bm.faces.new((top_g[N_U][j], bot_g[N_U][j], bot_g[N_U][j + 1], top_g[N_U][j + 1]))
        all_f.extend((fl, fr))
        cord_f.extend((fl, fr))
    bmesh.ops.recalc_face_normals(np_.bm, faces=all_f)
    np_.paint(net_f, "critter", life.col("net"))
    np_.paint(cord_f, "critter", life.col("net_dark"))
# Soft curved braided front rim rope looping cleanly between both paws
rim_front = [(-0.152, 0.296, -0.312), (-0.108, 0.254, -0.390), (-0.052, 0.214, -0.440),
             (0.0, 0.200, -0.456), (0.052, 0.214, -0.440), (0.108, 0.254, -0.390), (0.152, 0.296, -0.312)]
life.tube("net", "net_dark", rim_front, [0.012, 0.013, 0.014, 0.014, 0.014, 0.013, 0.012], sides=6, subsurf=0, cap=0.7)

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
    ("arm_l", (-0.158, 0.456, -0.048), "body"),
    ("arm_r", (0.158, 0.456, -0.048), "body"),
    ("fore_l", (-0.172, 0.386, -0.160), "arm_l"),
    ("fore_r", (0.172, 0.386, -0.160), "arm_r"),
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



def pose(lean=0.0, sink=0.0, tilt=0.0, head=0.0, look=0.0, cock=0.0, breath=0.0, arm=0.0, out=0.0, bend=0.0, both=0.0, fold=0.0,
         net=(0.0, 0.0, 0.0), net_turn=0.0, tail=0.0, tip=0.0, flick=0.0):
    """arm, out and bend wave the right arm: shoulder up, elbow out, forearm up. both and fold lift the two arms over the head."""
    arms = pair("arm_l", "arm_r", pitch=both)
    arms["arm_r"] = {"rot": (both + arm, -out, 0)}
    return {
        "body": {"loc": (0, -sink, 0), "rot": (-lean, 0, tilt), "scale": (1, 1 + breath, 1)},
        "head": {"rot": (head, look, cock)},
        **arms,
        "fore_l": {"rot": (fold, 0, 0)},
        "fore_r": {"rot": (fold + bend, 0, 0)},
        "net": {"loc": net, "rot": (net_turn, 0, 0)},
        "tail": {"rot": (0, tail, 0)},
        "tail_tip": {"rot": (flick, tip, 0)},
    }


# Sees you: head first, then the shoulder, the elbow, and the hand last. The left hand keeps the net.
life.cycle("move", 1.8, tracks([
    (0, pose()), (4, pose(head=7, look=-5, tip=3)), (9, pose(head=8, look=-7, cock=-3, tilt=-2, arm=20, out=54, bend=36, tail=2, tip=8)),
    (15, pose(head=8, look=-7, cock=-6, tilt=-3, arm=34, out=78, bend=84, breath=0.015, tail=4, tip=2)),
    (20, pose(head=9, look=-6, cock=-2, tilt=-2, arm=36, out=80, bend=52, breath=0.02, tail=3, tip=-9)),
    (25, pose(head=8, look=-7, cock=-7, tilt=-4, arm=34, out=78, bend=94, breath=0.015, tail=1, tip=-3)),
    (30, pose(head=9, look=-6, cock=-3, tilt=-2, arm=36, out=80, bend=54, breath=0.02, tail=-2, tip=8)),
    (35, pose(head=7, look=-6, cock=-5, tilt=-3, arm=30, out=72, bend=84, breath=0.01, tail=-4, tip=10)),
    (40, pose(head=3, look=-3, cock=-1, tilt=-1, arm=8, out=30, bend=30, tail=-3, tip=0)), (43, pose(head=-3, arm=-3, bend=-4, tail=-1, tip=-5)),
    (48, pose(head=-1, tip=-3)),
]))

# Folds over the net, arms over the head, and the tail comes round in front.
CURL = dict(lean=38, sink=0.05, head=-26, both=96, fold=34, net=(0.0, 0.165, 0.085), net_turn=38, tail=40, tip=76)
life.oneshot("react", 2.0, tracks([
    (0, pose()), (3, pose(lean=-5, sink=-0.012, head=12, both=6, tail=-8, flick=-20)),
    (9, pose(lean=18, sink=0.02, head=-14, both=42, fold=14, net=(0.0, 0.08, 0.04), net_turn=18, tail=16, tip=30, flick=-6)),
    (17, pose(**{**CURL, "lean": 41, "tail": 43})), (24, pose(**CURL)), (42, pose(**{**CURL, "lean": 36.5, "breath": 0.02, "tip": 73})), (60, pose(**CURL)),
]), loop_from=0.8)

life.finish()
