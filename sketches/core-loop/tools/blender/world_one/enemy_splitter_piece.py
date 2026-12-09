"""Splitter piece: one torn-off riveted iron-oxide wedge pod running loose as a fuse chaser.

ENEMY-PRIORITY.md 4a: a ground-level ram pops the Splitter into three of these, 0.6 the
chaser's scale: a riveted oxide carapace wedge, front needle lance, glowing fractured torn-seam
back border frame, twin splayed front legs and rear stabilizer leg.

Godot metres (X,Y,Z) map to Blender (X,-Z,Y). It leads along Godot -Z like the chaser.
Collider core: radius 0.6, half height 0.9; floor at Y = -0.92.
Two meshes, two surfaces, opaque vertex colour:
  SplitterPieceBody  fleet_paint: riveted shell, legs, waist strap, lance snout, fractured back wall.
  SplitterPieceGlow  requisition_tag: eye slit and beveled torn-seam back rim; lit at runtime.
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
# subsurf=0 crisp beveled mechanical craft stays well inside <=1900 V / <=3100 T & zero washout!
polish.enable(detail=1, subsurf=0, bevel=0.0, sharp_angle=52.0, edge=0.0, ao_strength=0.48)
root = common.empty("SplitterPiece")

R = 0.75
FLOOR = -1.225 * R
BACK = 0.42
OXIDE = "9b513a"
OXIDE_HI = "b36846"
OXIDE_DARK = common.mix("oxide", "charcoal", 0.34)
CHAR = "charcoal"
IRON = common.mix("charcoal", "bone", 0.30)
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


# Smooth high-craft curved riveted dome wedge (9 lat rings x 8 lon strips -> rich rounded silhouette!)
LATS = [-76, -58, -38, -18, 2, 22, 42, 60, 76]
LONS = 8
rows = []
for lat in LATS:
    row = []
    for k in range(LONS + 1):
        t = -1.0 + 2.0 * k / LONS
        row.append(body.bm.verts.new(at(surf(lat, t))))
    rows.append(row)
spine_lo = body.bm.verts.new(at((0.0, -R * 0.98, 0.0)))
spine_hi = body.bm.verts.new(at((0.0, R * 0.93 * 0.98, 0.0)))
for j in range(len(rows) - 1):
    for k in range(LONS):
        f = body.bm.faces.new((rows[j][k], rows[j][k + 1], rows[j + 1][k + 1], rows[j + 1][k]))
        col = OXIDE_HI if (4 <= j <= 5 and 3 <= k <= 4) else (OXIDE_DARK if j <= 1 else OXIDE)
        body.paint([f], "fleet_paint", col)
for k in range(LONS):
    body.paint([body.bm.faces.new((rows[0][k + 1], rows[0][k], spine_lo))], "fleet_paint", CHAR)
    body.paint([body.bm.faces.new((rows[-1][k], rows[-1][k + 1], spine_hi))], "fleet_paint", OXIDE)
for side, col_i in ((0, 0), (1, LONS)):
    wall = [spine_lo] + [rows[j][col_i] for j in range(len(rows))] + [spine_hi]
    face = body.bm.faces.new(wall if side else list(reversed(wall)))
    body.paint([face], "fleet_paint", CHAR)

out = Vector((0.0, 0.0, -1.0))
side_v = Vector((1.0, 0.0, 0.0))
up = Vector((0.0, 1.0, 0.0))

# Heavy bolted horizontal dark-iron waist girdle belt + cheek seam ribs + dome rivets
strap = [surf(-6, t, 0.034 * R) for t in (-0.92, -0.56, -0.20, 0.20, 0.56, 0.92)]
for a, b in zip(strap, strap[1:]):
    body.beam("fleet_paint", at(a), at(b), 0.105 * R, 0.165 * R, color=CHAR)
for st in (-0.44, 0.44):
    body.beam("fleet_paint", at(surf(-22, st, 0.018 * R)), at(surf(38, st, 0.018 * R)),
              0.068 * R, 0.052 * R, color=OXIDE_DARK)
# Rivet studs across waist belt and upper dome carapace
for rt in (-0.75, -0.38, 0.0, 0.38, 0.75):
    rp = Vector(surf(-6, rt, 0.088 * R))
    rn = Vector(surf(-6, rt, 0.0)).normalized()
    body.rod("fleet_paint", at(rp - rn * 0.012), at(rp + rn * 0.022), 0.022, segs=4, color=IRON)
for rt in (-0.52, 0.52):
    rp = Vector(surf(44, rt, 0.018 * R))
    rn = Vector(surf(44, rt, 0.0)).normalized()
    body.rod("fleet_paint", at(rp - rn * 0.012), at(rp + rn * 0.020), 0.021, segs=4, color=CHAR)

# Detailed fractured torn dark-iron rear bulkhead (crisp structural cross-ribs, sheared boss, rear exhaust & skid!)
body.beam("fleet_paint", at((0.0, -0.52 * R, 0.02)), at((0.0, 0.58 * R, 0.02)), 0.085, 0.065, color=IRON)
for sx in (-1, 1):
    # Angled internal torn rib struts across each half of the split rear bulkhead (matches NB3 top-left/top-right!)
    body.beam("fleet_paint", at((0.0, 0.06 * R, 0.02)), at((sx * 0.44 * R, 0.24 * R, -0.24 * R)),
              0.055, 0.048, color=IRON)
    body.beam("fleet_paint", at((0.0, -0.14 * R, 0.02)), at((sx * 0.46 * R, -0.32 * R, -0.24 * R)),
              0.055, 0.048, color=OXIDE_DARK)
body.cyl("fleet_paint", 0.085, 0.062, 0.14, segs=6, loc=g(0, R * 0.93 + 0.03, BACK), color=CHAR)
body.cyl("fleet_paint", 0.052, 0.042, 0.05, segs=6, loc=g(0, R * 0.93 + 0.11, BACK), color=IRON)
body.rod("fleet_paint", Vector(g(0, -0.40 * R, BACK + 0.04)), Vector(g(0, FLOOR + 0.05, BACK + 0.30)),
         0.068, segs=6, color=CHAR, r2=0.095)
body.cyl("fleet_paint", 0.115, 0.092, 0.08, segs=6, loc=g(0, FLOOR + 0.04, BACK + 0.30), color=IRON)
# Short rear exhaust/fracture spur sticking out of torn bulkhead
body.rod("fleet_paint", Vector(g(0, -0.05, BACK - 0.02)), Vector(g(0, -0.08, BACK + 0.28)),
         0.064, segs=6, color=IRON, r2=0.034)

# Forward flanged lance snout (center c.z < -0.35, |c.x| < 0.15, |c.y| < 0.2 -> binds cleanly to Snout bone!)
base = Vector(surf(4, 0, -0.03 * R))
tip = base + out * (0.34 * R) + up * (-0.04 * R)
lance = at(tip)
lead = Vector(g(0.0, -0.04, -1.0))
body.rod("fleet_paint", at(base), lance, 0.15 * R, segs=6, color=CHAR, r2=0.06)
body.rod("fleet_paint", lance - lead * 0.06, lance + lead * 0.02, 0.082, segs=6, color=IRON)
body.rod("fleet_paint", lance + lead * 0.02, lance + lead * 0.18, 0.055, segs=6, color=CHAR, r2=0.045)
body.rod("fleet_paint", lance + lead * 0.18, lance + lead * 0.30, 0.048, segs=6, color=BONE, r2=0.008)

# Armored brow hood & glowing front horizontal eye slit
eye = Vector(surf(24, 0, 0.012 * R))
body.beam("fleet_paint", at(eye - side_v * 0.21 * R + up * 0.072 * R),
          at(eye + side_v * 0.21 * R + up * 0.072 * R), 0.058 * R, 0.068 * R, color=CHAR)
glow.beam("requisition_tag", at(eye - side_v * 0.18 * R), at(eye + side_v * 0.18 * R),
          0.078 * R, 0.105 * R, color=BRASS)

# Bold faceted glowing torn-seam border rim tracing the entire split rear perimeter (matches NB3 rear/3Q!)
for t_edge in (-1.0, 1.0):
    pts = [surf(lat, t_edge, 0.018 * R) for lat in (-68, -36, -4, 28, 60)]
    for a, b in zip(pts, pts[1:]):
        glow.beam("requisition_tag", at(a), at(b), 0.078 * R, 0.065 * R, color=BRASS)
    glow.beam("requisition_tag", at(pts[-1]), at((0.0, R * 0.90, 0.01)), 0.072 * R, 0.058 * R, color=BRASS)
    glow.beam("requisition_tag", at(pts[0]), at((0.0, -R * 0.88, 0.01)), 0.072 * R, 0.058 * R, color=BRASS)

# Twin splayed articulated front crab legs (strictly c.y < -0.45 and |c.x| > 0.15 -> clean LegL/LegR bind!)
for lt in (-0.55, 0.55):
    hip = Vector(surf(-48, lt, -0.04 * R))
    d_out = Vector(_dir(lt * HALF, 0))
    knee = hip + d_out * (0.37 * R) + up * (-0.08 * R)
    ankle = Vector((knee.x, FLOOR + 0.08, knee.z))
    foot_c = Vector((ankle.x, FLOOR + 0.04, ankle.z))
    body.rod("fleet_paint", at(hip), at(knee), 0.095 * R, segs=6, color=CHAR, r2=0.08 * R)
    body.rod("fleet_paint", at(knee - up * 0.045), at(knee + up * 0.045), 0.11 * R, segs=6, color=IRON)
    body.rod("fleet_paint", at(knee), at(ankle), 0.075 * R, segs=6, color=CHAR, r2=0.064 * R)
    body.cyl("fleet_paint", 0.14 * R, 0.108 * R, 0.08, segs=6, loc=at(foot_c), color=CHAR)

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
