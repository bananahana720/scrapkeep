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
# subsurf=0 crisp hard-surface mechanical craft eliminates flank shading creases & forehead seam slits,
# while edge=0.0 bakes neutral UV2.y=0.5 (0.0% edge_lift washout in live Vulkan, full 24-ray AO & sky rim).
polish.enable(detail=1, subsurf=0, bevel=0.015, bevel_angle=45.0, sharp_angle=52.0, edge=0.0, ao_strength=0.48)
root = common.empty("Chaser")
p = Part("ChaserBody")
bm = p.bm

R_MAX, Z_MAX = 1.0, 1.5


def hull(part, slot, pts, color=None):
    """Convex hull of points: broad flat armored planes with crisp chamfered bevels."""
    b = part.bm
    verts = [b.verts.new(v) for v in pts]
    res = bmesh.ops.convex_hull(b, input=verts)
    faces = [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)]
    bmesh.ops.recalc_face_normals(b, faces=faces)
    return part.paint(faces, slot, color)


def plate_rivets(part, slot, cx, cy, cz, sx, sy, sz, face_axis, inset=0.075, r=0.023, h=0.016):
    """Place 4 flush rivets strictly inset inside a box plate's exact surface — zero floating/overhang."""
    ax, ay, az = face_axis
    hx, hy, hz = max(0.01, sx * 0.5 - inset), max(0.01, sy * 0.5 - inset), max(0.01, sz * 0.5 - inset)
    pts = []
    if abs(ax) > 0.5:
        px = cx + math.copysign(sx * 0.5, ax)
        for dy in (-hy, hy):
            for dz in (-hz, hz):
                pts.append((px, cy + dy, cz + dz))
    elif abs(ay) > 0.5:
        py = cy + math.copysign(sy * 0.5, ay)
        for dx in (-hx, hx):
            for dz in (-hz, hz):
                pts.append((cx + dx, py, cz + dz))
    else:
        pz = cz + math.copysign(sz * 0.5, az)
        for dx in (-hx, hx):
            for dy in (-hy, hy):
                pts.append((cx + dx, cy + dy, pz))
    n = Vector(face_axis).normalized()
    for pt in pts:
        v = Vector(pt)
        part.rod(slot, tuple(v - n * 0.024), tuple(v + n * h), r, segs=6)


# Main armored dieselpunk chassis + solidly merged sloped brow & pointed ram-wedge prow (zero forehead slit!)
hull(p, "fleet_paint", [
    (-0.58, -0.56, -1.04), (0.58, -0.56, -1.04), (-0.60, -0.58, 1.16), (0.60, -0.58, 1.16),
    (-0.76, 0.04, -1.20), (0.76, 0.04, -1.20), (-0.74, 0.08, 0.98), (0.74, 0.08, 0.98),
    (-0.56, 0.44, 0.62), (0.56, 0.44, 0.62), (-0.56, 0.44, -0.18), (0.56, 0.44, -0.18),
    (-0.46, 0.36, 1.02), (0.46, 0.36, 1.02),
])
# Heavy pointed ram-wedge lower prow (overlaps cleanly into chassis base)
hull(p, "fleet_paint", [
    (-0.72, 0.00, -1.38), (0.72, 0.00, -1.38), (0.0, 0.93, -1.36),
    (-0.62, 0.04, -0.10), (0.62, 0.04, -0.10), (0.0, 0.85, -0.82),
])
# Sloped armored upper brow cowl overlapping solidly onto main chassis (no slit!)
hull(p, "fleet_paint", [
    (-0.66, 0.00, 0.46), (0.66, 0.00, 0.46), (-0.58, 0.04, 1.04), (0.58, 0.04, 1.04),
    (-0.44, 0.56, 0.54), (0.44, 0.56, 0.54), (-0.36, 0.42, 0.92), (0.36, 0.42, 0.92),
])

# Hard-surface bolted armor plates, recessed dark sight housing + bolted brass visor, ram bars & grab rail
with p.region(bevel=0.014, subsurf=0):
    # Dark-iron visor housing shroud & recessed horizontal sight slit bar framing the brass faceplate
    p.box("rubber", (0.82, 0.18, 0.32), loc=(0.0, 0.48, 0.40))
    # Burnished recessed brass visor faceplate + horizontal dark-iron sight slit bar (matches NB3 front/3Q!)
    p.box("requisition_tag", (0.68, 0.10, 0.22), loc=(0.0, 0.54, 0.40))
    p.box("rubber", (0.56, 0.05, 0.055), loc=(0.0, 0.59, 0.40))
    # Armored forehead seam brow strap sealing upper hood to visor frame
    p.box("rubber", (0.94, 0.10, 0.075), loc=(0.0, 0.50, 0.57))
    p.box("rubber", (0.90, 0.10, 0.065), loc=(0.0, 0.50, 0.23))
    # Top riveted shoulder flange lugs + top crown deck plate
    p.box("fleet_paint", (0.90, 0.54, 0.09), loc=(0.0, -0.22, 1.08), rot=(0.14, 0.0, 0.0))
    for s in (-1, 1):
        p.box("rubber", (0.14, 0.22, 0.09), loc=(s * 0.50, -0.06, 1.06))
        p.box("rubber", (0.075, 0.18, 0.32), loc=(s * 0.42, 0.49, 0.40))

    # Crisp axis-aligned bolted flank armor cheek shields (zero tilt -> flush seated rivets, zero overhang!)
    FLANK_PLATES = [
        # (cx, cy, cz, sx, sy, sz, sign)
        (0.79, -0.06, 0.44, 0.11, 0.54, 0.64, 1.0),
        (-0.78, -0.06, 0.46, 0.09, 0.46, 0.52, -1.0),
        (-0.79, -0.10, -0.24, 0.10, 0.50, 0.58, -1.0),
        (0.78, -0.10, -0.26, 0.09, 0.44, 0.48, 1.0),
    ]
    for cx, cy, cz, sx, sy, sz, s in FLANK_PLATES:
        p.box("fleet_paint", (sx, sy, sz), loc=(cx, cy, cz))
        # Dark-iron horizontal strap clamping each cheek shield onto hull
        p.box("rubber", (sx + 0.02, sy + 0.04, 0.065), loc=(cx - s * 0.01, cy, cz))

    # Rear armored inspection hatch + recessed cooling louver slats + rear grab-rail roll-bar
    p.box("fleet_paint", (0.74, 0.11, 0.72), loc=(0.0, -0.62, 0.18))
    for lz in (-0.02, 0.15, 0.32):
        p.box("rubber", (0.50, 0.075, 0.055), loc=(0.0, -0.67, lz), rot=(0.24, 0.0, 0.0))
    # Rear grab-rail roll-bar (2 brackets + thick cross-bar below dorsal fin)
    p.box("rubber", (1.26, 0.09, 0.09), loc=(0.0, -0.67, 0.86))
    for s in (-1, 1):
        p.box("rubber", (0.10, 0.20, 0.10), loc=(s * 0.54, -0.58, 0.86))
        p.box("rubber", (0.095, 0.11, 0.94), loc=(s * 0.62, -0.56, 0.18))

    # Central prow keel spine + heavy horizontal iron ram bumpers + prow cheek skid-tusks
    p.beam("fleet_paint", (0.0, 0.82, -0.82), (0.0, 0.89, -1.34), 0.11, 0.09)
    p.box("rubber", (1.56, 0.10, 0.12), loc=(0.0, -0.04, -0.80))
    p.box("rubber", (1.10, 0.10, 0.10), loc=(0.0, 0.16, -1.12))
    p.box("rubber", (0.74, 0.09, 0.09), loc=(0.0, 0.50, -1.24))
    for s in (-1, 1):
        p.beam("rubber", (s * 0.70, 0.04, -0.78), (s * 0.42, 0.62, -1.16), 0.09, 0.09)

with p.region(bevel=0.0, subsurf=0):
    # Flush inset rivets seated strictly inside each cheek shield & rear hatch (0 floating bolts!)
    for cx, cy, cz, sx, sy, sz, s in FLANK_PLATES:
        plate_rivets(p, "rubber", cx, cy, cz, sx, sy, sz, (s, 0.0, 0.0), inset=0.085, r=0.023, h=0.015)
    plate_rivets(p, "rubber", 0.0, -0.62, 0.18, 0.74, 0.11, 0.72, (0.0, -1.0, 0.0), inset=0.085, r=0.023, h=0.015)
    # 4 flush brass bolts strictly inset inside the brass visor faceplate corners
    plate_rivets(p, "requisition_tag", 0.0, 0.54, 0.40, 0.68, 0.10, 0.22, (0.0, 1.0, 0.0), inset=0.055, r=0.020, h=0.014)
    # Flush prow glacis rivets embedded cleanly into the sloped prow face
    for s in (-1, 1):
        for pt in ((s * 0.28, 0.42, -0.78), (s * 0.38, 0.34, -1.14)):
            n = Vector((s * 0.35, 0.90, 0.25)).normalized()
            v = Vector(pt)
            p.rod("rubber", tuple(v - n * 0.03), tuple(v + n * 0.016), 0.024, segs=6)

# Mechanical dorsal stabilizer crest fin (origin MUST stay (0.0, -0.40, 0.95) for windup flare)
fin_part = Part("ChaserFin")
fin_part.prism(
    "rubber",
    [(-0.14, 0.96), (-0.64, 0.92), (-0.74, 1.48), (-0.36, 1.48), (-0.20, 1.24)],
    0.15,
    matrix=Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))),
)
with fin_part.region(bevel=0.012, subsurf=0):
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
        claw_part.box("rubber", (0.28, 0.32, 0.11), loc=(s * 0.48, -0.56, -1.43))
        claw_part.box("rubber", (0.11, 0.12, 0.09), loc=(s * 0.41, -0.68, -1.44))
        claw_part.box("rubber", (0.11, 0.12, 0.09), loc=(s * 0.54, -0.68, -1.44))
        claw_part.box("rubber", (0.20, 0.24, 0.09), loc=(s * 0.58, 0.50, -1.43))
with claw_part.region(bevel=0.0, subsurf=0):
    for s in (-1, 1):
        claw_part.cyl("rubber", 0.16, 0.16, 0.22, segs=8, loc=(s * 0.52, -0.20, 0.06), rot=(0.0, math.pi / 2, 0.0))
        claw_part.rod("rubber", (s * 0.52, -0.20, 0.06), (s * 0.54, -0.44, -0.72), 0.125, segs=6, r2=0.11)
        claw_part.cyl("rubber", 0.14, 0.14, 0.20, segs=8, loc=(s * 0.54, -0.44, -0.72), rot=(0.0, math.pi / 2, 0.0))
        claw_part.rod("rubber", (s * 0.54, -0.44, -0.72), (s * 0.48, -0.56, -1.38), 0.11, segs=6, r2=0.095)
        claw_part.rod("rubber", (s * 0.40, -0.36, -0.06), (s * 0.42, -0.54, -0.96), 0.055, segs=5)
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
