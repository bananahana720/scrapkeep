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
# edge=0.0 keeps neutral UV2.y=0.5 so BakeLook edge_lift preserves deep oxide/iron/brass contrast in Vulkan
polish.enable(detail=1, subsurf=1, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.45)
root = common.empty("Lobber")
p = Part("LobberBody")
bm = p.bm

HALF = 1.2
Z_BOTTOM, Z_TOP_BODY = -2.0, 5.0
BULB_Z, BULB_R = 2.6, 0.9
TUBE_LEN = 2.6
TILT = 0.35


def hull(part, slot, pts, color=None):
    """Convex hull of points: broad flat planes, few triangles."""
    b = part.bm
    verts = [b.verts.new(v) for v in pts]
    res = bmesh.ops.convex_hull(b, input=verts)
    faces = [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)]
    bmesh.ops.recalc_face_normals(b, faces=faces)
    return part.paint(faces, slot, color)


def frustum(z0, z1, w0, w1, d0, d1):
    return [(sx * w0, sy * d0, z0) for sx in (-1, 1) for sy in (-1, 1)] + \
           [(sx * w1, sy * d1, z1) for sx in (-1, 1) for sy in (-1, 1)]


# Main armored mortar carriage hull (keep fleet_paint as slot 0!)
hull(p, "fleet_paint", frustum(-1.28, -0.60, 0.96, 0.96, 1.06, 1.06))
hull(p, "fleet_paint", frustum(-0.60, 1.14, 0.86, 0.62, 0.86, 0.62))
hull(p, "fleet_paint", frustum(1.14, 1.44, 1.16, 1.16, 1.16, 1.16))
hull(p, "fleet_paint", frustum(1.44, 1.62, 0.94, 0.78, 0.94, 0.78))

# Crisp hard-surface hatches, armor plates, bustle box, frame straps, wheels, cradle struts & pressure manifold
with p.region(bevel=0.016, subsurf=0):
    # Front bolted service hatch + recessed dark-iron inspection frame + louvers + latch bar
    p.box("fleet_paint", (0.76, 0.12, 0.80), loc=(0.0, -0.76, 0.16))
    p.box("rubber", (0.58, 0.08, 0.60), loc=(0.0, -0.83, 0.16))
    p.box("fleet_paint", (0.44, 0.06, 0.46), loc=(0.0, -0.86, 0.16))
    p.box("rubber", (0.36, 0.07, 0.07), loc=(0.0, -0.90, 0.30))
    for lz in (0.04, 0.14):
        p.box("rubber", (0.32, 0.04, 0.04), loc=(0.0, -0.895, lz))
    # Rear ammunition/ballast bustle box with reinforced iron corner straps & latch
    p.box("fleet_paint", (0.98, 0.34, 0.94), loc=(0.0, 0.84, 0.12))
    p.box("rubber", (1.02, 0.10, 0.10), loc=(0.0, 0.98, 0.48))
    p.box("rubber", (1.02, 0.10, 0.10), loc=(0.0, 0.98, -0.24))
    p.box("rubber", (0.14, 0.08, 0.30), loc=(0.0, 1.02, 0.12))
    # Side bolted armor shields on both flanks
    p.box("fleet_paint", (0.08, 0.68, 0.76), loc=(0.80, 0.02, -0.14))
    p.box("fleet_paint", (0.08, 0.68, 0.72), loc=(-0.80, 0.02, -0.14))
    p.box("fleet_paint", (0.07, 0.50, 0.44), loc=(-0.72, -0.12, 0.56))
    p.box("fleet_paint", (0.07, 0.50, 0.44), loc=(0.72, -0.12, 0.56))
    # Horizontal iron belly bands & armored deck apron rails
    p.box("rubber", (1.76, 1.76, 0.13), loc=(0.0, 0.0, -0.10))
    p.box("rubber", (2.00, 2.04, 0.13), loc=(0.0, 0.0, -0.96))
    p.box("rubber", (1.42, 1.42, 0.12), loc=(0.0, 0.0, 0.72))
    p.box("rubber", (2.30, 2.30, 0.09), loc=(0.0, 0.0, 1.29))
    # Heavy wheeled undercarriage: wheels, outer rims, bolted hubcaps, axles, leaf-spring blocks
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.cyl("rubber", 0.49, 0.49, 0.28, segs=14, loc=(sx * 1.02, sy * 0.68, -1.50), rot=(0.0, math.pi / 2, 0.0))
            p.cyl("rubber", 0.36, 0.36, 0.31, segs=12, loc=(sx * 1.02, sy * 0.68, -1.50), rot=(0.0, math.pi / 2, 0.0))
            p.cyl("fleet_paint", 0.22, 0.18, 0.08, segs=8, loc=(sx * 1.13, sy * 0.68, -1.50), rot=(0.0, math.pi / 2, 0.0))
            p.box("rubber", (0.14, 0.24, 0.22), loc=(sx * 0.88, sy * 0.68, -1.28))
        p.rod("rubber", (sx * 0.96, -0.68, -1.50), (sx * 0.96, 0.68, -1.50), 0.10, segs=8)
        p.rod("rubber", (-0.98, sx * 0.68, -1.50), (0.98, sx * 0.68, -1.50), 0.09, segs=8)
    # Four corner cage stanchions with foot & deck brackets
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.rod("rubber", (sx * 0.98, sy * 1.00, -0.88), (sx * 0.98, sy * 0.96, 1.18), 0.08, segs=6)
            p.box("rubber", (0.20, 0.20, 0.12), loc=(sx * 0.98, sy * 0.96, 1.12))
            p.box("rubber", (0.20, 0.20, 0.12), loc=(sx * 0.98, sy * 1.00, -0.84))
    # Four diagonal cradle struts with mounting bases and curved clamping pads gripping the brass dome
    for sx in (-1, 1):
        for sy in (-1, 1):
            n = Vector((sx, sy, 0.0)).normalized()
            grip = Vector((0.0, 0.0, BULB_Z)) + Vector((n.x * 0.84, n.y * 0.84, -0.34))
            p.rod("rubber", (sx * 0.74, sy * 0.74, 1.54), tuple(grip), 0.095, segs=8, r2=0.07)
            p.box("rubber", (0.22, 0.22, 0.12), loc=(sx * 0.74, sy * 0.74, 1.56))
            p.box("rubber", (0.22, 0.22, 0.24), loc=tuple(grip), rot=(0.0, 0.0, math.atan2(n.y, n.x)))
    # Collar ring cradling the bottom of the brass dome
    p.ring("rubber", 0.56, 0.76, 0.16, segs=14, loc=(0.0, 0.0, 1.66))
    # Rear/side pressure feed manifold pipe & valve wheel (strictly inside HALF_XY <= 1.18)
    pipe_pts = [
        (0.0, 0.84, 1.50),
        (0.0, 0.96, 1.88),
        (0.0, 0.96, 2.42),
        (0.0, 0.78, 2.74),
    ]
    for a, b_pt in zip(pipe_pts, pipe_pts[1:]):
        p.rod("rubber", a, b_pt, 0.062, segs=6)
    for jp in pipe_pts[1:3]:
        p.cyl("fleet_paint", 0.095, 0.095, 0.09, segs=6, loc=jp, rot=(math.pi / 2, 0.0, 0.0))
    # Side valve handwheel mounted on the pressure pipe elbow
    p.ring("fleet_paint", 0.10, 0.145, 0.04, segs=8, loc=(0.13, 0.96, 2.16), rot=(0.0, math.pi / 2, 0.0))
    p.rod("rubber", (0.02, 0.96, 2.16), (0.15, 0.96, 2.16), 0.036, segs=5)

with p.region(bevel=0.0, subsurf=0):
    # Rivet studs along the deck apron, front hatch, rear bustle, side shields, and wheel hubs
    for sx in (-1, 1):
        for sy in (-0.82, -0.30, 0.30, 0.82):
            p.bolt((sx * 1.15, sy, 1.29), (sx, 0.0, 0.0), r=0.026, h=0.022, segs=5, slot="rubber")
            p.bolt((sy, sx * 1.15, 1.29), (0.0, sx, 0.0), r=0.026, h=0.022, segs=5, slot="rubber")
        for sz in (-0.16, 0.16, 0.48):
            p.bolt((sx * 0.32, -0.82, sz), (0.0, -1.0, 0.0), r=0.026, h=0.024, segs=5, slot="rubber")
            p.bolt((sx * 0.40, 1.01, sz), (0.0, 1.0, 0.0), r=0.026, h=0.024, segs=5, slot="rubber")
        for sy in (-0.22, 0.26):
            for sz in (-0.42, 0.14):
                p.bolt((sx * 0.84, sy, sz), (sx, 0.0, 0.0), r=0.024, h=0.022, segs=5, slot="rubber")
        for sy in (-0.68, 0.68):
            p.bolt((sx * 1.16, sy, -1.50), (sx, 0.0, 0.0), r=0.055, h=0.02, segs=6, slot="rubber")

# Flared heavy mortar barrel (exact origin/tilt preserved for windup + recoil math)
d = Vector((0.0, -math.sin(TILT), math.cos(TILT)))
c = Vector((0.0, 0.0, 3.6))
base, top = c - d * (TUBE_LEN / 2), c + d * (TUBE_LEN / 2)
tube = Part("LobberBarrel")
tube.subsurf = 0
tube.bevel = 0.015

# Outer tapered barrel body (stops slightly below muzzle lip so bore reads open)
tube.rod("rubber", tuple(base), tuple(top - d * 0.22), 0.60, segs=16, r2=0.45)
# Build a true thick-walled annular muzzle collar around the recessed bore (zmax <= 4.98)
muzzle_rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_euler()
tube.ring("rubber", 0.32, 0.51, 0.26, segs=16, loc=tuple(top - d * 0.20), rot=tuple(muzzle_rot))


def band(t, r_out, depth, slot="fleet_paint", segs=16):
    """A beveled reinforcement collar ring around the mortar barrel."""
    m, _ = common.aim(base + d * (TUBE_LEN * t - depth / 2), base + d * (TUBE_LEN * t + depth / 2))
    res = bmesh.ops.create_cone(tube.bm, cap_ends=True, cap_tris=False, segments=segs,
                                radius1=r_out, radius2=r_out, depth=depth, matrix=m)
    return tube.paint(tube._faces(res["verts"]), slot)


band(0.16, 0.68, 0.26, "fleet_paint", segs=16)
band(0.52, 0.61, 0.18, "fleet_paint", segs=16)
band(0.90, 0.54, 0.15, "fleet_paint", segs=16)

with tube.region(bevel=0.0, subsurf=0):
    # Twin recoil trunnion bosses on the lower breech collar + radial bolt studs around bands
    breech_mid = base + d * (TUBE_LEN * 0.16)
    for s in (-1, 1):
        tube.cyl("rubber", 0.14, 0.14, 0.24, segs=8, loc=(s * 0.68, breech_mid.y, breech_mid.z),
                 rot=(0.0, math.pi / 2, 0.0))
        tube.cyl("fleet_paint", 0.08, 0.08, 0.06, segs=6, loc=(s * 0.81, breech_mid.y, breech_mid.z),
                 rot=(0.0, math.pi / 2, 0.0))
    perp_x = Vector((1.0, 0.0, 0.0))
    perp_y = d.cross(perp_x).normalized()
    for t_b, r_b in ((0.16, 0.68), (0.52, 0.61)):
        ctr = base + d * (TUBE_LEN * t_b)
        for k in range(8):
            ang = k * math.tau / 8.0
            n_dir = perp_x * math.cos(ang) + perp_y * math.sin(ang)
            tube.bolt(tuple(ctr + n_dir * r_b), tuple(n_dir), r=0.034, h=0.028, segs=5, slot="rubber")

body = p.to_object(parent=root)
barrel = tube.to_object(origin=tuple(base), parent=root)

# Riveted pressurized spherical brass dome (LobberBulb, radius <= 0.895, single requisition_tag slot)
b = Part("LobberBulb")
b.subsurf = 0
b.bevel = 0.0
b.ico("requisition_tag", 0.84, subdiv=2, loc=(0.0, 0.0, BULB_Z))
# Equatorial riveted pressure seam belt + breech-aligned top flange + bottom collar (strictly <= 0.892 radius)
b.ring("requisition_tag", 0.80, 0.875, 0.12, segs=16, loc=(0.0, 0.0, BULB_Z))
b.ring("requisition_tag", 0.36, 0.46, 0.08, segs=12, loc=tuple(Vector((0.0, 0.0, BULB_Z)) + d * 0.68), rot=tuple(muzzle_rot))
b.ring("requisition_tag", 0.38, 0.48, 0.08, segs=12, loc=(0.0, 0.0, BULB_Z - 0.68))
for k in range(12):
    ang = k * math.tau / 12.0
    nx, ny = math.cos(ang), math.sin(ang)
    b.bolt((nx * 0.855, ny * 0.855, BULB_Z), (nx, ny, 0.0), r=0.028, h=0.022, segs=5, slot="requisition_tag")
bulb = b.to_object(origin=(0.0, 0.0, BULB_Z), parent=root)
bpy.context.view_layer.update()

tri_count = common.tri_total(root)
surfaces = len(body.data.materials) + len(barrel.data.materials) + len(bulb.data.materials)
assembly = [obj.matrix_world @ v.co for obj in (body, barrel) for v in obj.data.vertices]
half_x = max(abs(v.x) for v in assembly)
half_y = max(abs(v.y) for v in assembly)
zmin = min(v.z for v in assembly)
zmax = max(v.z for v in assembly)
bulb_r = max((v.co).length for v in bulb.data.vertices)
print("TRIS", tri_count, "SURFACES", surfaces, "HALF_XY", round(half_x, 4), round(half_y, 4),
      "Z", round(zmin, 4), round(zmax, 4), "BULB_R", round(bulb_r, 4))
if tri_count > 7100 or surfaces > 5 or half_x > HALF + 1e-4 or half_y > HALF + 1e-4 \
        or zmin < Z_BOTTOM - 1e-4 or zmax > Z_TOP_BODY + 1e-4 or bulb_r > BULB_R + 1e-4:
    raise SystemExit("C11 limits exceeded")

opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_lobber.glb"))
