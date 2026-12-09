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
# edge=0.0 keeps neutral UV2.y=0.5 so BakeLook edge_lift preserves deep oxide/iron/brass contrast in Vulkan
polish.enable(detail=1, subsurf=0, bevel=0.0, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.45)
root = common.empty("BolaThrower")

GROUND = -1.1
LOOP_Z = 2.2
RING_R, RING_TUBE = 0.74, 0.09
WEIGHT_R = 0.255
CHAR = "charcoal"
DARK_IRON = common.mix("charcoal", "oxide", 0.16)
IRON = common.mix("charcoal", "oxide", 0.28)
WORN = common.mix("charcoal", "bone", 0.20)
BRASS = "brass"
HALF_PI = math.pi / 2


def lathe_z(part, slot, profile, segs=20, color=None):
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


b = Part("BolaThrowerBody")

# Coopered riveted iron boiler-barrel torso (smooth lathed silhouette matching NB3 turnaround!)
BARREL_PROFILE = [
    (-1.05, 0.0),
    (-1.05, 0.56),
    (-0.96, 0.61),
    (-0.58, 0.68),
    (-0.14, 0.725),
    (0.16, 0.725),
    (0.56, 0.65),
    (0.84, 0.54),
    (0.90, 0.44),
    (0.90, 0.0),
]
with b.region(bevel=0.0, subsurf=0):
    lathe_z(b, "fleet_paint", BARREL_PROFILE, segs=16)
    # Cast-iron base foot skirt & three riveted barrel hoops hugging the coopered drum
    b.ring("paint", 0.54, 0.65, 0.10, segs=16, loc=(0, 0, GROUND + 0.05), color=CHAR)
    b.ring("paint", 0.65, 0.70, 0.075, segs=16, loc=(0, 0, -0.66), color=DARK_IRON)
    b.ring("paint", 0.70, 0.755, 0.11, segs=16, loc=(0, 0, 0.0), color=CHAR)
    b.ring("paint", 0.53, 0.58, 0.07, segs=16, loc=(0, 0, 0.78), color=DARK_IRON)
    # Profile-contoured vertical riveted armor stave ribs hugging the barrel curve (zero shoulder spikes!)
    for k in range(6):
        add_contoured_stave(b, BARREL_PROFILE, k * math.tau / 6.0, 0.022, 0.024, 0.018, -0.66, 0.78, DARK_IRON)

# Signal-lantern head: oxide neck collar below, exposed glowing bone glass lantern drum, 4 guard bars, vented cowl & bail
with b.region(bevel=0.0, subsurf=0):
    c = Vector((0.0, 0.0, 1.15))
    r = 0.36
    # Oxide neck pedestal stopping cleanly beneath the lower lantern bezel (z = 0.84..1.02)
    b.cyl("fleet_paint", r * 0.90, r * 0.80, 0.20, segs=14, loc=tuple(c + Vector((0, 0, -0.23))))
    # Exposed warm cream/bone lantern glass drum (r = 0.255, z = 1.01..1.31) visible across all 4 angles!
    b.cyl("paint", r * 0.71, r * 0.71, 0.30, segs=14, loc=tuple(c + Vector((0, 0, 0.01))), color="bone")
    b.ring("paint", r * 0.66, r * 0.86, 0.06, segs=14, loc=tuple(c + Vector((0, 0, -0.14))), color=CHAR)
    b.ring("paint", r * 0.66, r * 0.88, 0.06, segs=14, loc=tuple(c + Vector((0, 0, 0.16))), color=CHAR)
    b.cyl("paint", r * 1.02, r * 0.42, r * 0.46, segs=14, loc=tuple(c + Vector((0, 0, 0.25))), color=CHAR)
    b.cyl("paint", r * 0.46, r * 0.36, r * 0.22, segs=10, loc=tuple(c + Vector((0, 0, 0.35))), color=DARK_IRON)
    b.ring("paint", r * 0.18, r * 0.32, 0.075, segs=10, loc=tuple(c + Vector((0, 0, 0.45))),
           rot=(HALF_PI, 0, 0), color=CHAR)

with b.region(bevel=0.010, subsurf=0):
    # Four lantern guard mullions framing the exposed glowing glass window
    for a in (-2.35, -0.78, 0.78, 2.35):
        x, y = 0.29 * math.sin(a), -0.29 * math.cos(a)
        b.box("paint", (0.04, 0.04, 0.34), loc=(x, y, 1.16), rot=(0, 0, a), color=CHAR)

    # Front riveted brass nameplate + charcoal frame
    b.box("paint", (0.38, 0.055, 0.24), loc=(0, -0.715, 0.26), color=CHAR)
    b.box("paint", (0.31, 0.05, 0.18), loc=(0, -0.735, 0.26), color=BRASS)

    # Shoulder mounting pad on barrel right flank (tucked cleanly within r <= 0.77!)
    b.box("paint", (0.14, 0.24, 0.28), loc=(0.62, 0.0, 0.36), color=DARK_IRON)

with b.region(bevel=0.0, subsurf=0):
    # Articulated right-flank mechanical throwing arm routed strictly clear of the tilted runtime BolaLoop (SEAT_AXIS)
    b.cyl("paint", 0.125, 0.125, 0.17, segs=10, loc=(0.64, 0.0, 0.44), rot=(HALF_PI, 0, 0), color=CHAR)
    b.cyl("paint", 0.06, 0.06, 0.21, segs=8, loc=(0.64, 0.0, 0.44), rot=(HALF_PI, 0, 0), color=BRASS)
    # Lower throwing arm segment (shoulder -> compact elbow tucked below tilted BolaLoop sweep)
    b.rod("fleet_paint", (0.62, 0.0, 0.46), (0.42, 0.0, 0.98), 0.095, segs=10, r2=0.085)
    # Parallel hydraulic damper rod beside lower arm
    b.rod("paint", (0.52, 0.09, 0.36), (0.36, 0.08, 0.88), 0.036, segs=6, color=WORN)
    # Elbow hinge drum & brass pivot bolt
    b.cyl("paint", 0.125, 0.125, 0.20, segs=10, loc=(0.42, 0.0, 1.00), rot=(HALF_PI, 0, 0), color=CHAR)
    b.cyl("paint", 0.055, 0.055, 0.24, segs=8, loc=(0.42, 0.0, 1.00), rot=(HALF_PI, 0, 0), color=BRASS)
    # Upper arm rises steeply inside the open inner radius (r < 0.50) of the tilted BolaLoop so zero clipping occurs!
    b.rod("fleet_paint", (0.40, 0.0, 1.04), (0.06, 0.0, 1.78), 0.082, segs=10, r2=0.070)
    b.cyl("paint", 0.115, 0.095, 0.12, segs=10, loc=(0.18, 0.0, 1.52), rot=(0, -0.42, 0), color=DARK_IRON)
    # Central vertical rotor spindle hub centered neatly inside BolaLoop's open hole
    b.cyl("paint", 0.15, 0.135, 0.18, segs=12, loc=(0.04, 0.0, 1.88), color=CHAR)
    b.cyl("paint", 0.08, 0.08, 0.16, segs=10, loc=(0.04, 0.0, 2.02), color=WORN)

    # Rivet studs along the waist, lower, and upper iron hoops + brass nameplate bolts
    for k in range(12):
        ang = k * math.tau / 12.0
        nx, ny = math.cos(ang), math.sin(ang)
        b.paint(b.bolt((nx * 0.75, ny * 0.75, 0.0), (nx, ny, 0.0), r=0.02, h=0.018, segs=5, slot="paint"), "paint", CHAR)
        if k % 2 == 0:
            b.paint(b.bolt((nx * 0.695, ny * 0.695, -0.66), (nx, ny, 0.0), r=0.019, h=0.016, segs=5, slot="paint"), "paint", CHAR)
            b.paint(b.bolt((nx * 0.575, ny * 0.575, 0.78), (nx, ny, 0.0), r=0.018, h=0.016, segs=5, slot="paint"), "paint", CHAR)
    for sx in (-0.12, 0.12):
        for sz in (0.19, 0.33):
            b.paint(b.bolt((sx, -0.755, sz), (0, -1, 0), r=0.015, h=0.015, segs=5, slot="paint"), "paint", CHAR)
    crew.cast_number(b, "paint", "08", (0, -0.668, 0.56), (0, -1, 0), 0.19)
    crew.hired(b, "paint", (0, 0.705, -0.36), (0, 1, 0), 0.10)

body = b.to_object(parent=root)

# Sculpted spinning BolaLoop (class_accent, open r >= 0.62, weighted ends |x| up to 1.11 <= 1.12, |z| <= 0.255 < 0.30)
loop = Part("BolaLoop")
loop.subsurf = 0
loop.bevel = 0.0
# Main beveled octagonal cross-section ring (closed watertight torus via 24 segs x 8 cross-section profile)
RING_SEGS = 24
TUBE_SEGS = 8
ring_rows = []
for k in range(RING_SEGS):
    a = k * math.tau / RING_SEGS
    ca, sa = math.cos(a), math.sin(a)
    row = []
    for j in range(TUBE_SEGS):
        phi = j * math.tau / TUBE_SEGS + math.pi / 8.0
        rr = RING_R + RING_TUBE * math.cos(phi)
        zz = RING_TUBE * math.sin(phi)
        row.append(loop.bm.verts.new(Vector((rr * ca, rr * sa, zz))))
    ring_rows.append(row)
ring_faces = []
for k in range(RING_SEGS):
    r0 = ring_rows[k]
    r1 = ring_rows[(k + 1) % RING_SEGS]
    for j in range(TUBE_SEGS):
        jn = (j + 1) % TUBE_SEGS
        ring_faces.append(loop.bm.faces.new((r0[j], r1[j], r1[jn], r0[jn])))
bmesh.ops.recalc_face_normals(loop.bm, faces=ring_faces)
loop.paint(ring_faces, "class_accent")

# Four reinforcement clamp collars around ring + twin heavy bolted counterweight spheres at +-X
for a in (math.pi * 0.5, math.pi * 1.5):
    loop.cyl("class_accent", 0.115, 0.115, 0.14, segs=10,
             loc=(RING_R * math.cos(a), RING_R * math.sin(a), 0.0),
             rot=(0.0, HALF_PI, a))
for sx in (-1, 1):
    cx = sx * (RING_R + 0.11)
    loop.uv("class_accent", WEIGHT_R, u=14, v=8, loc=(cx, 0.0, 0.0))
    # Equatorial cast seam collar & socket neck joining counterweight to ring
    loop.ring("class_accent", WEIGHT_R - 0.03, WEIGHT_R + 0.012, 0.06, segs=14,
              loc=(cx, 0.0, 0.0), rot=(0.0, HALF_PI, 0.0))
    loop.cyl("class_accent", 0.135, 0.12, 0.14, segs=10,
             loc=(sx * (RING_R - 0.02), 0.0, 0.0), rot=(0.0, HALF_PI, 0.0))
bola = loop.to_object(origin=(0, 0, 0), parent=root)
bola.location = (0.0, 0.0, LOOP_Z)
bpy.context.view_layer.update()

tris = common.tri_total(root)
xs = [v.co.x for v in body.data.vertices]
ys = [v.co.y for v in body.data.vertices]
zs = [v.co.z for v in body.data.vertices]
reach = max(math.hypot(v.co.x, v.co.y) for v in body.data.vertices)
loop_reach = max(v.co.length for v in bola.data.vertices)
surfaces = len(body.data.materials) + len(bola.data.materials)
print("TRIS", tris, "SURFACES", surfaces, "BODY_R", round(reach, 3), "BODY_Z", round(min(zs), 3),
      round(max(zs), 3), "LOOP_REACH", round(loop_reach, 3))
if tris > 4200 or surfaces > 3 or reach > 0.8 or min(zs) < GROUND - 0.001 or max(zs) > 2.3 or loop_reach > 1.12:
    raise SystemExit("C13 limits exceeded")

opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_bola_thrower.glb"))
