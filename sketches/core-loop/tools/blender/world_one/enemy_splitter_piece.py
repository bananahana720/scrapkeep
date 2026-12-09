"""Splitter piece: one torn-off riveted iron-oxide wedge pod with jagged fractured back bulkhead.

ENEMY-PRIORITY.md 4a: a ground-level ram pops the Splitter into three of these, 0.6 the
chaser's scale: a riveted oxide carapace wedge, front needle lance, jagged fractured torn-seam
back border frame, recessed interior bulkhead ribs, twin splayed front legs & rear stabilizer leg.

Godot metres (X,Y,Z) map to Blender (X,-Z,Y). It leads along Godot -Z like the chaser.
Collider core: radius 0.6, half height 0.9; floor at Y = -0.92.
Two meshes, two surfaces, opaque vertex colour:
  SplitterPieceBody  fleet_paint: riveted shell, jagged torn edges, legs, waist strap, lance snout.
  SplitterPieceGlow  requisition_tag: eye slit and jagged torn-seam back rim; lit at runtime.
Sockets: snout. Rig and clips (scurry, pop_in): kill_first_motion.piece.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
sys.path.insert(0, HERE)
import common
import polish
from common import Part
from splitter_pod import HALF, _bulge, _dir, g

common.reset()
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.8}
common.SLOTS["requisition_tag"] = {"vc": True, "rough": 0.4, "metal": 0.5}
polish.enable(detail=1, subsurf=0, bevel=0.0, sharp_angle=52.0, edge=0.0, ao_strength=0.48)
root = common.empty("SplitterPiece")

R = 0.75
FLOOR = -1.225 * R
BACK = 0.42
OXIDE = "9b513a"
OXIDE_HI = "b36846"
OXIDE_DARK = common.mix("oxide", "charcoal", 0.36)
CHAR = "charcoal"
IRON = common.mix("charcoal", "bone", 0.32)
BONE = "bone"
BRASS = "brass"

body = Part("SplitterPieceBody")
glow = Part("SplitterPieceGlow")
glow.bevel = 0.0
glow.subsurf = 0


def at(p):
    return Vector(g(p[0], p[1], p[2] + BACK))


def surf(lat, t, lift=0.0):
    a = t * HALF
    rr = R * _bulge(t) * (0.93 if lat > 40 else 1.0) + lift
    d = _dir(a, lat)
    return (d[0] * rr, d[1] * rr, d[2] * rr)


# Smooth riveted dome carapace with JAGGED torn-metal back perimeter (k=0 & k=LONS jagged in/out!)
LATS = [-74, -54, -32, -12, 8, 28, 48, 66]
LONS = 8
JAG_L = [0.00, 0.06, -0.05, 0.08, -0.04, 0.07, -0.05, 0.00]
JAG_R = [0.00, -0.05, 0.07, -0.04, 0.08, -0.05, 0.06, 0.00]

rows = []
for j, lat in enumerate(LATS):
    row = []
    for k in range(LONS + 1):
        t = -1.0 + 2.0 * k / LONS
        lift = 0.0
        if k == 0:
            t += JAG_L[j]
            lift = 0.015 * abs(JAG_L[j]) * 8.0
        elif k == LONS:
            t -= JAG_R[j]
            lift = 0.015 * abs(JAG_R[j]) * 8.0
        row.append(body.bm.verts.new(at(surf(lat, t, lift))))
    rows.append(row)
# Recessed dark-iron inner bulkhead spine pushed slightly forward (-0.06) so torn lips overhang dramatically!
spine_lo = body.bm.verts.new(at((0.0, -R * 0.94, -0.05)))
spine_hi = body.bm.verts.new(at((0.0, R * 0.90, -0.05)))
for j in range(len(rows) - 1):
    for k in range(LONS):
        f = body.bm.faces.new((rows[j][k], rows[j][k + 1], rows[j + 1][k + 1], rows[j + 1][k]))
        col = OXIDE_HI if (3 <= j <= 4 and 3 <= k <= 4) else (OXIDE_DARK if (j <= 1 or k in (0, LONS - 1)) else OXIDE)
        body.paint([f], "fleet_paint", col)
for k in range(LONS):
    body.paint([body.bm.faces.new((rows[0][k + 1], rows[0][k], spine_lo))], "fleet_paint", CHAR)
    body.paint([body.bm.faces.new((rows[-1][k], rows[-1][k + 1], spine_hi))], "fleet_paint", OXIDE_DARK)
for side, col_i in ((0, 0), (1, LONS)):
    wall = [spine_lo] + [rows[j][col_i] for j in range(len(rows))] + [spine_hi]
    face = body.bm.faces.new(wall if side else list(reversed(wall)))
    body.paint([face], "fleet_paint", CHAR)

out = Vector((0.0, 0.0, -1.0))
side_v = Vector((1.0, 0.0, 0.0))
up = Vector((0.0, 1.0, 0.0))

# Heavy bolted horizontal dark-iron waist girdle belt + riveted panel seam ribs + dome rivets
strap = [surf(-6, t, 0.036 * R) for t in (-0.90, -0.54, -0.18, 0.18, 0.54, 0.90)]
for a, b in zip(strap, strap[1:]):
    body.beam("fleet_paint", at(a), at(b), 0.105 * R, 0.17 * R, color=CHAR)
for st in (-0.46, 0.46):
    body.beam("fleet_paint", at(surf(-26, st, 0.018 * R)), at(surf(42, st, 0.018 * R)),
              0.070 * R, 0.052 * R, color=OXIDE_DARK)
for rt in (-0.72, -0.36, 0.0, 0.36, 0.72):
    rp = Vector(surf(-6, rt, 0.09 * R))
    rn = Vector(surf(-6, rt, 0.0)).normalized()
    body.rod("fleet_paint", at(rp - rn * 0.015), at(rp + rn * 0.022), 0.022, segs=4, color=IRON)
for rt in (-0.60, 0.0, 0.60):
    rp = Vector(surf(44, rt, 0.018 * R))
    rn = Vector(surf(44, rt, 0.0)).normalized()
    body.rod("fleet_paint", at(rp - rn * 0.015), at(rp + rn * 0.022), 0.021, segs=4, color=IRON)

# Dramatic multi-layer fractured dark-iron internal bulkhead (deep X-ribs, center hub flange, sheared fuse collar)
body.beam("fleet_paint", at((0.0, -0.54 * R, -0.02)), at((0.0, 0.60 * R, -0.02)), 0.095, 0.075, color=IRON)
body.cyl("fleet_paint", 0.12, 0.11, 0.08, segs=6, loc=at((0.0, 0.0, 0.00)), rot=(math.pi / 2, 0, 0), color=CHAR)
for sx in (-1, 1):
    # Bold fractured structural bulkhead cross-ribs & torn gusset teeth inside split cavity
    body.beam("fleet_paint", at((0.0, 0.06 * R, -0.01)), at((sx * 0.48 * R, 0.28 * R, -0.26 * R)),
              0.062, 0.052, color=IRON)
    body.beam("fleet_paint", at((0.0, -0.10 * R, -0.01)), at((sx * 0.50 * R, -0.34 * R, -0.26 * R)),
              0.062, 0.052, color=OXIDE_DARK)
    body.beam("fleet_paint", at((sx * 0.24 * R, -0.44 * R, -0.14 * R)), at((sx * 0.28 * R, 0.42 * R, -0.14 * R)),
              0.048, 0.048, color=CHAR)
body.cyl("fleet_paint", 0.09, 0.065, 0.14, segs=6, loc=g(0, R * 0.93 + 0.03, BACK), color=CHAR)
body.cyl("fleet_paint", 0.055, 0.042, 0.05, segs=6, loc=g(0, R * 0.93 + 0.11, BACK), color=IRON)
body.rod("fleet_paint", Vector(g(0, -0.40 * R, BACK + 0.04)), Vector(g(0, FLOOR + 0.05, BACK + 0.30)),
         0.070, segs=6, color=CHAR, r2=0.095)
body.cyl("fleet_paint", 0.12, 0.095, 0.08, segs=6, loc=g(0, FLOOR + 0.04, BACK + 0.30), color=IRON)
# Rear exhaust/fracture spur sticking out of torn bulkhead
body.rod("fleet_paint", Vector(g(0, -0.04, BACK - 0.04)), Vector(g(0, -0.08, BACK + 0.28)),
         0.068, segs=6, color=IRON, r2=0.034)

# Forward flanged lance snout (center c.z < -0.35, |c.x| < 0.15, |c.y| < 0.2 -> binds cleanly to Snout bone!)
base = Vector(surf(4, 0, -0.03 * R))
tip = base + out * (0.34 * R) + up * (-0.04 * R)
lance = at(tip)
lead = Vector(g(0.0, -0.04, -1.0))
body.rod("fleet_paint", at(base), lance, 0.155 * R, segs=6, color=CHAR, r2=0.062)
body.rod("fleet_paint", lance - lead * 0.06, lance + lead * 0.02, 0.088, segs=6, color=IRON)
body.rod("fleet_paint", lance + lead * 0.02, lance + lead * 0.18, 0.056, segs=6, color=CHAR, r2=0.045)
body.rod("fleet_paint", lance + lead * 0.18, lance + lead * 0.30, 0.048, segs=6, color=BONE, r2=0.008)

# Armored brow hood & glowing front horizontal eye slit
eye = Vector(surf(24, 0, 0.012 * R))
body.beam("fleet_paint", at(eye - side_v * 0.21 * R + up * 0.072 * R),
          at(eye + side_v * 0.21 * R + up * 0.072 * R), 0.060 * R, 0.070 * R, color=CHAR)
glow.beam("requisition_tag", at(eye - side_v * 0.18 * R), at(eye + side_v * 0.18 * R),
          0.078 * R, 0.105 * R, color=BRASS)

# Bold JAGGED glowing torn-seam border rim tracing the exact notched rear perimeter!
for side_idx, (t_base, jag) in enumerate(((-1.0, JAG_L), (1.0, JAG_R))):
    pts = []
    for j, lat in enumerate(LATS):
        t_val = t_base + jag[j] if t_base < 0 else t_base - jag[j]
        pts.append(surf(lat, t_val, 0.020 * R))
    for a, b in zip(pts, pts[1:]):
        glow.beam("requisition_tag", at(a), at(b), 0.074 * R, 0.064 * R, color=BRASS)
    glow.beam("requisition_tag", at(pts[-1]), at((0.0, R * 0.89, -0.02)), 0.068 * R, 0.056 * R, color=BRASS)
    glow.beam("requisition_tag", at(pts[0]), at((0.0, -R * 0.88, -0.02)), 0.068 * R, 0.056 * R, color=BRASS)

# Twin splayed articulated front crab legs (strictly c.y < -0.45 and |c.x| > 0.15 -> clean LegL/LegR bind!)
for lt in (-0.55, 0.55):
    hip = Vector(surf(-48, lt, -0.04 * R))
    d_out = Vector(_dir(lt * HALF, 0))
    knee = hip + d_out * (0.37 * R) + up * (-0.08 * R)
    ankle = Vector((knee.x, FLOOR + 0.08, knee.z))
    foot_c = Vector((ankle.x, FLOOR + 0.04, ankle.z))
    body.rod("fleet_paint", at(hip), at(knee), 0.098 * R, segs=6, color=CHAR, r2=0.082 * R)
    body.rod("fleet_paint", at(knee - up * 0.048), at(knee + up * 0.048), 0.115 * R, segs=6, color=IRON)
    body.rod("fleet_paint", at(knee), at(ankle), 0.078 * R, segs=6, color=CHAR, r2=0.065 * R)
    body.cyl("fleet_paint", 0.145 * R, 0.112 * R, 0.08, segs=6, loc=at(foot_c), color=CHAR)

bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
bmesh.ops.recalc_face_normals(glow.bm, faces=glow.bm.faces[:])
body_obj = body.to_object(parent=root)
glow_obj = glow.to_object(parent=root)
common.empty("snout", lance + lead * 0.30, parent=root)

bpy.context.view_layer.update()
points = [o.matrix_world @ v.co for o in (body_obj, glow_obj) for v in o.data.vertices]
radius = max(math.hypot(p.x, p.y) for p in points)
low = min(p.z for p in points)
high = max(p.z for p in points)
print("PIECE radius %.3f floor %.3f top %.3f tris %d" % (radius, low, high, common.tri_total(root)))
assert low >= FLOOR - 1e-4 and high <= 0.9 and radius <= 1.0
assert common.tri_total(root) <= 3100

opts = common.args()
path = opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_splitter_piece.glb")
import kill_first_motion
import kill_first_rig
rig = kill_first_motion.piece(root, body_obj, glow_obj, FLOOR)
stats = rig.export(path, draws=2)
assert stats["verts"] <= 1900 and stats["tris"] <= 3100
print(f"PIECE EXPORTED: {stats['verts']} V / {stats['tris']} T / {stats['draws']} D, "
      f"{stats['joints']} joints, clips {stats['clips']}")
if kill_first_rig.sheet_dir():
    kill_first_rig.contact_sheet("splitter_piece", rig, FLOOR, kill_first_rig.sheet_dir(), focus=(0, 0, -0.1), scale=2.6, shots=kill_first_motion.PIECE_SHOTS)

if opts["render"]:
    import kill_first_preview
    kill_first_preview.render("splitter_piece", root, opts["render"], FLOOR, focus=(0, 0, -0.1), scale=3.6, ball_x=-2.4)
