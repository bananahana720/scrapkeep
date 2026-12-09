import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import polish
from common import Part

common.reset()
polish.enable(detail=1, subsurf=1, bevel_angle=65.0, sharp_angle=65.0)
root = common.empty("Chaser")
p = Part("ChaserBody")
bm = p.bm

R_MAX, Z_MAX = 1.0, 1.5


def hull(part, slot, pts, color=None):
    """Convex hull of points: broad flat planes, few triangles."""
    b = part.bm
    verts = [b.verts.new(v) for v in pts]
    res = bmesh.ops.convex_hull(b, input=verts)
    faces = [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)]
    bmesh.ops.recalc_face_normals(b, faces=faces)
    return part.paint(faces, slot, color)


def rivet_row(part, slot, points, normal, r=0.026, h=0.022, segs=5):
    for pt in points:
        part.bolt(pt, normal, r=r, h=h, segs=segs, slot=slot)


# Main armored dieselpunk hull: broad faceted chassis + sloped ram prow + angled hood
hull(p, "fleet_paint", [
    (-0.56, -0.56, -1.04), (0.56, -0.56, -1.04), (-0.60, -0.60, 1.18), (0.60, -0.60, 1.18),
    (-0.82, 0.04, -1.22), (0.82, 0.04, -1.22), (-0.78, 0.08, 0.98), (0.78, 0.08, 0.98),
    (-0.42, 0.34, 0.28), (0.42, 0.34, 0.28), (-0.42, 0.34, -0.18), (0.42, 0.34, -0.18),
])
# Heavy pointed ram-wedge prow
hull(p, "fleet_paint", [
    (-0.74, 0.02, -1.40), (0.74, 0.02, -1.40), (0.0, 0.96, -1.38),
    (-0.62, 0.06, -0.16), (0.62, 0.06, -0.16), (0.0, 0.88, -0.84),
])
# Sloped armored brow hood over the visor slit
hull(p, "fleet_paint", [
    (-0.70, 0.02, 0.18), (0.70, 0.02, 0.18), (-0.60, 0.08, 1.00), (0.60, 0.08, 1.00),
    (0.0, 0.64, 0.22), (0.0, 0.52, 0.68),
])

# Recessed horizontal brass visor plate + armored bezel lip
hull(p, "requisition_tag", [
    (-0.36, 0.32, 0.31), (0.36, 0.32, 0.31), (-0.36, 0.32, 0.50), (0.36, 0.32, 0.50),
    (-0.31, 0.72, 0.33), (0.31, 0.72, 0.33), (-0.31, 0.72, 0.47), (0.31, 0.72, 0.47),
])

# Hard-surface bolted armor plates, ram bars, rear vents, brackets, and rivets (crisp unsubdivided craft)
with p.region(bevel=0.015, subsurf=0):
    # Symmetric bolted cheek shields on both flanks (slight scrapyard offset for grit)
    p.box("fleet_paint", (0.08, 0.54, 0.68), loc=(0.82, -0.06, 0.44), rot=(0.0, 0.05, 0.0))
    p.box("fleet_paint", (0.08, 0.54, 0.64), loc=(-0.82, -0.10, -0.22), rot=(0.0, -0.05, 0.0))
    p.box("fleet_paint", (0.07, 0.44, 0.46), loc=(-0.80, -0.06, 0.48), rot=(0.0, -0.04, 0.0))
    p.box("fleet_paint", (0.07, 0.44, 0.46), loc=(0.80, -0.12, -0.28), rot=(0.0, 0.04, 0.0))
    # Rear armored access hatch + beveled top deck crown plate
    p.box("fleet_paint", (0.68, 0.10, 0.64), loc=(0.0, -0.64, 0.16))
    p.box("fleet_paint", (0.88, 0.52, 0.08), loc=(0.0, -0.22, 1.06), rot=(0.18, 0.0, 0.0))
    # Central prow keel rib & brass brow frame (kept cleanly inside R_MAX=1.0)
    p.beam("fleet_paint", (0.0, 0.84, -0.84), (0.0, 0.90, -1.36), 0.10, 0.08)
    p.box("rubber", (0.82, 0.09, 0.07), loc=(0.0, 0.56, 0.52))
    p.box("rubber", (0.80, 0.09, 0.06), loc=(0.0, 0.56, 0.28))
    # Heavy horizontal dark-iron ram bumpers & rear roll-guard
    p.box("rubber", (1.64, 0.10, 0.12), loc=(0.0, -0.04, -0.80))
    p.box("rubber", (1.28, 0.10, 0.12), loc=(0.0, -0.58, 0.86))
    p.box("rubber", (1.14, 0.10, 0.10), loc=(0.0, 0.16, -1.12))
    p.box("rubber", (0.76, 0.09, 0.09), loc=(0.0, 0.50, -1.24))
    # Rear cooling louver slats inside the back hatch
    for lz in (-0.02, 0.14, 0.30):
        p.box("rubber", (0.50, 0.07, 0.06), loc=(0.0, -0.69, lz), rot=(0.24, 0.0, 0.0))
    # Side vertical bumper corner brackets & prow cheek tusks
    for s in (-1, 1):
        p.box("rubber", (0.10, 0.12, 0.92), loc=(s * 0.64, -0.58, 0.18))
        p.beam("rubber", (s * 0.72, 0.04, -0.78), (s * 0.44, 0.64, -1.16), 0.09, 0.09)
        p.box("requisition_tag", (0.08, 0.07, 0.22), loc=(s * 0.38, 0.52, 0.40))

with p.region(bevel=0.0, subsurf=0):
    # Rivet studs across rear hatch, side armor shields, prow seams, and bumper straps
    for s in (-1, 1):
        rivet_row(p, "rubber", [
            (s * 0.86, -0.24, 0.64), (s * 0.86, 0.14, 0.64),
            (s * 0.86, -0.24, 0.24), (s * 0.86, 0.14, 0.24),
            (s * 0.85, -0.24, -0.44), (s * 0.85, 0.08, -0.44),
        ], (s, 0.0, 0.0), r=0.025, h=0.022, segs=4)
        rivet_row(p, "rubber", [
            (s * 0.28, -0.69, 0.42), (s * 0.28, -0.69, -0.10),
            (s * 0.56, -0.64, 0.86),
        ], (0.0, -1.0, 0.0), r=0.025, h=0.022, segs=4)
        # Flush prow armor seam rivets seated directly on the sloped lower glacis
        rivet_row(p, "rubber", [
            (s * 0.30, 0.44, -0.78), (s * 0.42, 0.34, -1.16),
        ], (s * 0.35, 0.90, 0.25), r=0.026, h=0.024, segs=4)
    # Recessed visor hinge bolts in brass
    for sx in (-0.34, 0.0, 0.34):
        p.bolt((sx, 0.62, 0.52), (0.0, 0.8, 0.6), r=0.024, h=0.022, segs=4, slot="requisition_tag")

# Mechanical dorsal stabilizer crest fin (origin MUST stay (0.0, -0.40, 0.95) for windup flare)
fin_part = Part("ChaserFin")
fin_part.prism(
    "rubber",
    [(-0.14, 0.96), (-0.64, 0.92), (-0.74, 1.48), (-0.36, 1.48), (-0.20, 1.24)],
    0.15,
    matrix=Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))),
)
with fin_part.region(bevel=0.012, subsurf=0):
    # Base mounting shoe & twin side gusset brackets
    fin_part.box("rubber", (0.28, 0.56, 0.09), loc=(0.0, -0.40, 0.96))
    for s in (-1, 1):
        fin_part.box("rubber", (0.06, 0.34, 0.18), loc=(s * 0.11, -0.44, 1.06))
        fin_part.beam("rubber", (s * 0.09, -0.34, 1.00), (s * 0.07, -0.60, 1.42), 0.06, 0.06)
with fin_part.region(bevel=0.0, subsurf=0):
    for sy in (-0.54, -0.26):
        fin_part.cyl("rubber", 0.036, 0.036, 0.32, segs=6, loc=(0.0, sy, 0.98), rot=(0.0, math.pi / 2, 0.0))

# Articulated mechanical stride legs & forward cleated skid-claws
claw_part = Part("ChaserClaws")
claw_part.subsurf = 0
with claw_part.region(bevel=0.012, subsurf=0):
    for s in (-1, 1):
        # Broad cleated rear foot pad + twin toe prongs (kept well inside R_MAX=1.0)
        claw_part.box("rubber", (0.28, 0.32, 0.11), loc=(s * 0.48, -0.56, -1.43))
        claw_part.box("rubber", (0.11, 0.12, 0.09), loc=(s * 0.41, -0.68, -1.44))
        claw_part.box("rubber", (0.11, 0.12, 0.09), loc=(s * 0.54, -0.68, -1.44))
        claw_part.box("rubber", (0.19, 0.22, 0.09), loc=(s * 0.58, 0.50, -1.43))
with claw_part.region(bevel=0.0, subsurf=0):
    for s in (-1, 1):
        # Hip actuator drum + upper strut + knee knuckle + lower shin + damper piston
        claw_part.cyl("rubber", 0.16, 0.16, 0.22, segs=8, loc=(s * 0.52, -0.20, 0.06), rot=(0.0, math.pi / 2, 0.0))
        claw_part.rod("rubber", (s * 0.52, -0.20, 0.06), (s * 0.54, -0.44, -0.72), 0.125, segs=6, r2=0.11)
        claw_part.cyl("rubber", 0.14, 0.14, 0.20, segs=8, loc=(s * 0.54, -0.44, -0.72), rot=(0.0, math.pi / 2, 0.0))
        claw_part.rod("rubber", (s * 0.54, -0.44, -0.72), (s * 0.48, -0.56, -1.38), 0.11, segs=6, r2=0.095)
        claw_part.rod("rubber", (s * 0.40, -0.36, -0.06), (s * 0.42, -0.54, -0.96), 0.055, segs=5)
        # Forward articulated outrigger skid-claw + ankle knuckle
        claw_part.cyl("rubber", 0.11, 0.11, 0.16, segs=6, loc=(s * 0.74, 0.02, -1.18), rot=(0.0, math.pi / 2, 0.0))
        claw_part.rod("rubber", (s * 0.74, 0.02, -1.18), (s * 0.60, 0.46, -1.38), 0.09, segs=6, r2=0.075)

body = p.to_object(parent=root)
fin = fin_part.to_object(origin=(0.0, -0.40, 0.95), parent=root)
claws = claw_part.to_object(parent=root)
bpy.context.view_layer.update()

tri_count = common.tri_total(root)
points = [obj.matrix_world @ v.co for obj in (body, fin, claws) for v in obj.data.vertices]
radius = max(math.hypot(v.x, v.y) for v in points)
zmax = max(abs(v.z) for v in points)
surfaces = sum(len(obj.data.materials) for obj in (body, fin, claws))
print("TRIS", tri_count, "RADIUS", round(radius, 4), "ZMAX", round(zmax, 4),
      "SURFACES", surfaces)
if tri_count > 3400 or radius > R_MAX or zmax > Z_MAX or surfaces > 5:
    raise SystemExit("C10 limits exceeded")

opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_chaser.glb"))
