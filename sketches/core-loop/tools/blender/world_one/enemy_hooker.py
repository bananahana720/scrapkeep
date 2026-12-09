import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import crew
import polish
from common import Part

common.reset()
# edge=0.0 keeps neutral UV2.y=0.5 so BakeLook edge_lift preserves deep oxide/iron contrast in Vulkan
polish.enable(detail=1, subsurf=0, bevel=0.0, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.45)
root = common.empty("Hooker")

GROUND = -1.1
POST_X = 0.9
HEAD_Z = 3.1
PIVOT = (POST_X, 0.0, HEAD_Z)
CHAR = "charcoal"
DARK_IRON = common.mix("charcoal", "oxide", 0.14)
IRON = common.mix("charcoal", "oxide", 0.24)
WORN = common.mix("charcoal", "bone", 0.15)
CABLE = common.mix("charcoal", "sandstone", 0.26)
HAZ = "hazard"
BRASS = "brass"
HALF_PI = math.pi / 2


def lathe_z(part, slot, profile, segs=24, color=None):
    """Watertight solid of revolution around Z: profile is [(z, r)] with r=0 at closed ends."""
    rows = []
    for z, r in profile:
        if r <= 1e-6:
            rows.append([part.bm.verts.new(Vector((0.0, 0.0, z)))])
        else:
            rows.append([
                part.bm.verts.new(Vector((r * math.cos(math.tau * k / segs), r * math.sin(math.tau * k / segs), z)))
                for k in range(segs)
            ])
    faces = []
    for r0, r1 in zip(rows, rows[1:]):
        for k in range(segs):
            j = (k + 1) % segs
            if len(r0) == 1:
                faces.append(part.bm.faces.new((r0[0], r1[j], r1[k])))
            elif len(r1) == 1:
                faces.append(part.bm.faces.new((r0[k], r0[j], r1[0])))
            else:
                faces.append(part.bm.faces.new((r0[k], r0[j], r1[j], r1[k])))
    bmesh.ops.recalc_face_normals(part.bm, faces=faces)
    return part.paint(faces, slot, color)


def profile_r(profile, z):
    """Piecewise-linear outer radius r(z) from sorted profile [(z, r)] (excluding r=0 caps)."""
    pts = [(pz, pr) for pz, pr in profile if pr > 0.0]
    if z <= pts[0][0]:
        return pts[0][1]
    if z >= pts[-1][0]:
        return pts[-1][1]
    for (z0, r0), (z1, r1) in zip(pts, pts[1:]):
        if z0 <= z <= z1:
            t = (z - z0) / max(z1 - z0, 1e-6)
            return r0 + (r1 - r0) * t
    return pts[-1][1]


def add_contoured_stave(part, profile, ang, half_w, embed, proud, z_lo, z_hi, color, centre_xy=(0.0, 0.0)):
    """Watertight 4-sided iron stave rib contoured tightly along profile r(z) with zero overhang."""
    cx, cy = centre_xy
    nx, ny = math.cos(ang), math.sin(ang)
    tx, ty = -ny, nx
    zs = [z_lo] + [pz for pz, pr in profile if pr > 0.0 and z_lo < pz < z_hi] + [z_hi]
    rings = []
    for z in zs:
        r = profile_r(profile, z)
        ri, ro = r - embed, r + proud
        rings.append([
            part.bm.verts.new(Vector((cx + nx * ri - tx * half_w, cy + ny * ri - ty * half_w, z))),
            part.bm.verts.new(Vector((cx + nx * ro - tx * half_w, cy + ny * ro - ty * half_w, z))),
            part.bm.verts.new(Vector((cx + nx * ro + tx * half_w, cy + ny * ro + ty * half_w, z))),
            part.bm.verts.new(Vector((cx + nx * ri + tx * half_w, cy + ny * ri + ty * half_w, z))),
        ])
    faces = [
        part.bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0])),
        part.bm.faces.new((rings[-1][0], rings[-1][1], rings[-1][2], rings[-1][3])),
    ]
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(4):
            kn = (k + 1) % 4
            faces.append(part.bm.faces.new((r0[k], r0[kn], r1[kn], r1[k])))
    bmesh.ops.recalc_face_normals(part.bm, faces=faces)
    return part.paint(faces, "paint", color)


b = Part("HookerBody")

# Single seamless curved coopered boiler-drum chassis (zero buried interior caps!)
BARREL_PROFILE = [
    (-1.05, 0.0),
    (-1.05, 0.62),
    (-0.98, 0.67),
    (-0.62, 0.74),
    (-0.18, 0.785),
    (0.18, 0.785),
    (0.62, 0.74),
    (0.98, 0.67),
    (1.06, 0.56),
    (1.06, 0.0),
]
with b.region(bevel=0.0, subsurf=0):
    lathe_z(b, "fleet_paint", BARREL_PROFILE, segs=20)
    # Heavy cast-iron base foot skirt & three riveted iron barrel hoops (hugging barrel profile)
    b.ring("paint", 0.60, 0.72, 0.11, segs=18, loc=(0, 0, GROUND + 0.055), color=CHAR)
    b.ring("paint", 0.72, 0.77, 0.08, segs=18, loc=(0, 0, -0.70), color=DARK_IRON)
    b.ring("paint", 0.76, 0.815, 0.11, segs=18, loc=(0, 0, 0.05), color=CHAR)
    b.ring("paint", 0.65, 0.71, 0.075, segs=18, loc=(0, 0, 0.94), color=DARK_IRON)
    # Profile-contoured vertical riveted armor stave ribs hugging barrel curve from lower to upper hoop
    for k in range(6):
        add_contoured_stave(b, BARREL_PROFILE, k * math.tau / 6.0, 0.026, 0.026, 0.020, -0.70, 0.94, DARK_IRON)
    # Compact beveled ground-contact anchor shoe directly beneath the crane mast (keeps flat-slope sink <= 0.08m!)
    b.cyl("paint", 0.34, 0.42, 0.065, segs=8, loc=(POST_X, 0, GROUND + 0.0325), color=CHAR)
    for cz, cr in ((-0.75, 0.23), (1.15, 0.20), (2.25, 0.175)):
        b.ring("paint", cr - 0.055, cr, 0.14, segs=12, loc=(POST_X, 0, cz), color=DARK_IRON)

# Authentic mooring-bollard head with bone line coils around neck
crew.bollard_head(b, (0, 0, 1.30), 0.38)

# Crisp hard-surface riveted dieselpunk trim, stepped mast, spoked cable winch, harpoon breech, anchor crown
with b.region(bevel=0.012, subsurf=0):
    # Beveled brass nameplate & iron frame on front (-Y)
    b.box("paint", (0.40, 0.06, 0.27), loc=(0, -0.77, 0.30), color=CHAR)
    b.box("paint", (0.32, 0.055, 0.20), loc=(0, -0.795, 0.30), color=BRASS)

    # Welded side bridge coupling boiler drum to crane mast
    b.box("paint", (0.44, 0.24, 0.18), loc=(0.64, 0.0, 0.84), color=DARK_IRON)
    b.box("paint", (0.42, 0.22, 0.16), loc=(0.64, 0.0, -0.52), color=DARK_IRON)

    # Vertical crane mast: stepped bolted flange atop the beveled ground shoe, tapered mast, gusset struts
    b.box("paint", (0.86, 0.86, 0.095), loc=(POST_X, 0, GROUND + 0.105), color=CHAR)
    b.box("paint", (0.56, 0.56, 0.09), loc=(POST_X, 0, GROUND + 0.185), color=DARK_IRON)
    b.cyl("paint", 0.20, 0.125, 4.16, segs=10, loc=(POST_X, 0, HEAD_Z - 2.08), color=CHAR)

    # Base gusset struts anchoring mast to baseplate (offset slightly so zero coincident edges)
    for sy in (-1, 1):
        b.rod("paint", (POST_X, sy * 0.36, GROUND + 0.15), (POST_X, sy * 0.10, GROUND + 1.46), 0.052, segs=6, color=DARK_IRON)
    b.rod("paint", (POST_X + 0.36, 0.0, GROUND + 0.15), (POST_X + 0.10, 0.0, GROUND + 1.42), 0.052, segs=6, color=DARK_IRON)

    # Side-mounted cable winch drum (single clean wound drum + spoked flanges + gear ring + crank)
    b.cyl("paint", 0.31, 0.31, 0.30, segs=14, loc=(POST_X, 0, 0.46), rot=(HALF_PI, 0, 0), color=CABLE)
    for sy in (-1, 1):
        b.ring("paint", 0.14, 0.43, 0.055, segs=14, loc=(POST_X, sy * 0.185, 0.46), rot=(HALF_PI, 0, 0), color=DARK_IRON)
        b.cyl("paint", 0.15, 0.15, 0.085, segs=10, loc=(POST_X, sy * 0.21, 0.46), rot=(HALF_PI, 0, 0), color=CHAR)
        for sp in range(4):
            a = sp * math.tau / 4.0
            b.box("paint", (0.28, 0.04, 0.05), loc=(POST_X + 0.24 * math.cos(a), sy * 0.185, 0.46 + 0.24 * math.sin(a)),
                  rot=(0, -a, 0), color=CHAR)
    # Winch hand-crank arm on +Y side
    b.box("paint", (0.26, 0.05, 0.07), loc=(POST_X + 0.10, 0.28, 0.46), color=BRASS)
    b.cyl("paint", 0.042, 0.042, 0.15, segs=6, loc=(POST_X + 0.21, 0.355, 0.46), rot=(HALF_PI, 0, 0), color=CHAR)

    # Top harpoon launcher cradle, side guide rails & breech housing
    for sx in (-1, 1):
        b.box("paint", (0.065, 1.02, 0.16), loc=(POST_X + sx * 0.145, -0.24, HEAD_Z - 0.15), color=DARK_IRON)
        b.box("paint", (0.095, 0.20, 0.12), loc=(POST_X + sx * 0.145, -0.66, HEAD_Z - 0.04), color=CHAR)
    b.box("paint", (0.42, 0.30, 0.28), loc=(POST_X, 0.06, HEAD_Z - 0.02), color=DARK_IRON)

    # Heavy horned mooring-anchor crown & rigging pulley ring (non-coincident rod joins -> 1.0000 manifold!)
    b.box("paint", (1.26, 0.15, 0.15), loc=(POST_X, 0, HEAD_Z + 0.42), color=CHAR)
    for sx in (-1, 1):
        b.rod("paint", (POST_X + sx * 0.05, 0, HEAD_Z + 0.04), (POST_X + sx * 0.56, 0, HEAD_Z + 0.40), 0.075, segs=6, color=CHAR)
        b.rod("paint", (POST_X + sx * 0.58, 0, HEAD_Z + 0.43), (POST_X + sx * 0.64, 0, HEAD_Z + 0.80), 0.072, segs=6,
              color=CHAR, r2=0.022)
        b.box("paint", (0.14, 0.19, 0.14), loc=(POST_X + sx * 0.56, 0, HEAD_Z + 0.42), color=DARK_IRON)
    b.ring("paint", 0.13, 0.23, 0.10, segs=12, loc=(POST_X, 0, HEAD_Z + 0.64), rot=(HALF_PI, 0, 0), color=DARK_IRON)
    b.cyl("paint", 0.05, 0.05, 0.21, segs=6, loc=(POST_X, 0, HEAD_Z + 0.46), rot=(HALF_PI, 0, 0), color=BRASS)

with b.region(bevel=0.0, subsurf=0):
    # Fine mechanical details: gear teeth around winch flanges, barrel hoop rivets, mast collar bolts, base bolts
    for k in range(12):
        ang = k * math.tau / 12.0
        nx, ny = math.cos(ang), math.sin(ang)
        b.paint(b.bolt((nx * 0.81, ny * 0.81, 0.05), (nx, ny, 0.0), r=0.022, h=0.02, segs=5, slot="paint"), "paint", CHAR)
        if k % 2 == 0:
            b.paint(b.bolt((nx * 0.765, ny * 0.765, -0.70), (nx, ny, 0.0), r=0.02, h=0.018, segs=5, slot="paint"), "paint", CHAR)
            b.paint(b.bolt((nx * 0.705, ny * 0.705, 0.94), (nx, ny, 0.0), r=0.02, h=0.018, segs=5, slot="paint"), "paint", CHAR)
    # Winch outer ratchet gear teeth (12 teeth per side!)
    for sy in (-1, 1):
        for k in range(12):
            ang = k * math.tau / 12.0
            b.box("paint", (0.045, 0.04, 0.05),
                  loc=(POST_X + 0.44 * math.cos(ang), sy * 0.185, 0.46 + 0.44 * math.sin(ang)),
                  rot=(0, -ang, 0), color=CHAR)
    # Baseplate anchor hex bolts & mast collar rivets
    for sx in (-0.33, 0.33):
        for sy in (-0.33, 0.33):
            b.paint(b.bolt((POST_X + sx, sy, GROUND + 0.152), (0, 0, 1), r=0.042, h=0.036, segs=6, slot="paint"), "paint", CHAR)
    for cz, cr in ((-0.75, 0.23), (1.15, 0.20), (2.25, 0.175)):
        for k in range(4):
            a = k * math.tau / 4.0
            b.paint(b.bolt((POST_X + cr * math.cos(a), cr * math.sin(a), cz),
                           (math.cos(a), math.sin(a), 0.0), r=0.018, h=0.018, segs=5, slot="paint"), "paint", CHAR)
    for sx in (-0.13, 0.13):
        for sz in (0.22, 0.38):
            b.paint(b.bolt((sx, -0.82, sz), (0, -1, 0), r=0.017, h=0.017, segs=5, slot="paint"), "paint", CHAR)
    crew.cast_number(b, "paint", "12", (0, -0.745, 0.62), (0, -1, 0), 0.24)
    crew.hired(b, "paint", (0, 0.76, -0.32), (0, 1, 0), 0.10)

body = b.to_object(parent=root)

# Barbed mechanical harpoon spear (rest Y strictly inside [-2.34, 0.64], reach <= 2.345)
pivot = common.empty("HookerHarpoon", PIVOT, root)
h = Part("HookerHarpoonMesh")
h.subsurf = 0
h.bevel = 0.008
px, py, pz = PIVOT
h.rod("paint", (px, py + 0.54, pz), (px, py - 1.70, pz), 0.072, segs=10, color=CHAR)
# Machined recoil barrel sleeve & collar stop rings along harpoon shaft
h.cyl("paint", 0.105, 0.105, 0.62, segs=10, loc=(px, py - 0.45, pz), rot=(HALF_PI, 0, 0), color=DARK_IRON)
for sy in (0.36, -0.10, -0.80, -1.52):
    h.ring("paint", 0.07, 0.12, 0.08, segs=10, loc=(px, py + sy, pz), rot=(HALF_PI, 0, 0), color=IRON)
# Sharp faceted harpoon arrowhead + socket collar + 4 swept-back barb fins
h.rod("paint", (px, py - 1.68, pz), (px, py - 2.335, pz), 0.20, segs=10, color=HAZ, r2=0.0)
h.cyl("paint", 0.16, 0.135, 0.14, segs=10, loc=(px, py - 1.68, pz), rot=(HALF_PI, 0, 0), color=DARK_IRON)
for roll in (0.0, HALF_PI):
    h.box("paint", (0.44, 0.24, 0.052), loc=(px, py - 1.84, pz), rot=(0, roll, 0), color=HAZ)
    h.box("paint", (0.32, 0.14, 0.068), loc=(px, py - 1.70, pz), rot=(0, roll, 0), color=DARK_IRON)
# Rear lanyard shackle eye & brass pin (max Y <= 0.64)
h.ring("paint", 0.06, 0.13, 0.08, segs=10, loc=(px, py + 0.57, pz), rot=(HALF_PI, 0, 0), color=IRON)
h.cyl("paint", 0.032, 0.032, 0.14, segs=6, loc=(px, py + 0.48, pz), rot=(0, HALF_PI, 0), color=BRASS)
harpoon = h.to_object(origin=PIVOT, parent=pivot)
bpy.context.view_layer.update()

tris = common.tri_total(root)
xs = [v.co.x for v in body.data.vertices]
ys = [v.co.y for v in body.data.vertices]
zs = [v.co.z for v in body.data.vertices]
hys = [v.co.y + PIVOT[1] for v in harpoon.data.vertices]
hzs = [v.co.z + PIVOT[2] for v in harpoon.data.vertices]
surfaces = len(body.data.materials) + len(harpoon.data.materials)
print("TRIS", tris, "SURFACES", surfaces, "BODY_X", round(min(xs), 3), round(max(xs), 3),
      "BODY_Y", round(min(ys), 3), round(max(ys), 3), "BODY_Z", round(min(zs), 3), round(max(zs), 3),
      "HARPOON_Y", round(min(hys), 3), round(max(hys), 3), "HARPOON_Z", round(min(hzs), 3), round(max(hzs), 3))
if tris > 6800 or surfaces > 3 or max(abs(x) for x in xs) > 1.6 or min(ys) < -1.0 or max(ys) > 1.0 \
        or min(zs) < GROUND - 0.001 or max(zs) > 4.0 or min(hys) < -2.5 or max(hys) > 0.8:
    raise SystemExit("C14 limits exceeded")

opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_hooker.glb"))
