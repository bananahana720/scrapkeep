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
root = common.empty("MagTrapper")

GROUND = -1.1
PIVOT = (0.0, 1.95, -0.23)
CHAR = "charcoal"
DARK_IRON = common.mix("charcoal", "oxide", 0.16)
CART = common.mix("charcoal", "oxide", 0.28)
WORN = common.mix("charcoal", "bone", 0.20)
COIL = common.mix("oxide", "charcoal", 0.35)
HAZ = "hazard"
BRASS = "brass"
HALF_PI = math.pi / 2


def lathe_z(part, slot, profile, segs=18, color=None):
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


# ---------------------------------------------------------------------------
# 1. MAG TRAPPER BODY (riveted boiler operator + pressure-gauge head + spoked magnet wagon)
# Bounds contract: |x| <= 1.4, y in [-0.9, 3.2], z in [-1.1, 1.9]
# Slots: fleet_paint, paint ONLY!
# ---------------------------------------------------------------------------
b = Part("MagTrapperBody")

# Seamless coopered riveted boiler-barrel operator chassis (no buried interior caps!)
BARREL_PROFILE = [
    (-1.06, 0.0),
    (-1.06, 0.62),
    (-0.98, 0.67),
    (-0.56, 0.74),
    (-0.12, 0.79),
    (0.18, 0.79),
    (0.64, 0.73),
    (1.00, 0.65),
    (1.08, 0.54),
    (1.08, 0.0),
]
with b.region(bevel=0.0, subsurf=0):
    lathe_z(b, "fleet_paint", BARREL_PROFILE, segs=16)
    # Cast-iron base skirt & three riveted barrel hoops hugging the boiler
    b.ring("paint", 0.60, 0.70, 0.09, segs=16, loc=(0, 0, GROUND + 0.045), color=CHAR)
    b.ring("paint", 0.70, 0.75, 0.07, segs=16, loc=(0, 0, -0.66), color=DARK_IRON)
    b.ring("paint", 0.76, 0.815, 0.11, segs=16, loc=(0, 0, 0.08), color=CHAR)
    b.ring("paint", 0.635, 0.69, 0.07, segs=16, loc=(0, 0, 0.96), color=DARK_IRON)
    # Profile-contoured vertical riveted armor stave seams hugging the barrel curve (zero shoulder spikes!)
    for k in range(6):
        add_contoured_stave(b, BARREL_PROFILE, k * math.tau / 6.0, 0.023, 0.025, 0.018, -0.66, 0.96, DARK_IRON)

# Upgraded Rated-Load Pressure-Gauge Head (matches NB3 turnaround brass-bezel dial head, z_max <= 1.88!)
with b.region(bevel=0.0, subsurf=0):
    c = Vector((0.0, 0.0, 1.28))
    r = 0.38
    b.cyl("fleet_paint", r * 0.48, r * 0.56, r * 0.82, segs=10, loc=tuple(c + Vector((0, 0, -r * 0.56))))
    dial = c + Vector((0.0, 0.0, r * 0.44))
    # Heavy brass/iron gauge housing bezel & rear cap
    b.cyl("paint", r * 1.15, r * 1.15, r * 0.46, segs=16, loc=tuple(dial), rot=(HALF_PI, 0, 0), color=BRASS)
    b.ring("paint", r * 0.88, r * 1.16, r * 0.12, segs=16, loc=(dial.x, dial.y - r * 0.22, dial.z),
           rot=(HALF_PI, 0, 0), color=CHAR)
    # Recessed cream/bone dial face
    front = dial.y - r * 0.22
    b.cyl("paint", r * 0.90, r * 0.90, 0.04, segs=16, loc=(c.x, front - 0.01, dial.z),
          rot=(HALF_PI, 0, 0), color="bone")
    for a in (-1.1, -0.55, 0.0, 0.55, 1.1):
        tick = dial + Vector((r * 0.70 * math.sin(a), 0, r * 0.70 * math.cos(a)))
        b.box("paint", (0.036, 0.03, r * 0.20), loc=(tick.x, front - 0.03, tick.z), rot=(0, a, 0), color=CHAR)
    tip = dial + Vector((r * 0.64 * math.sin(1.2), 0, r * 0.64 * math.cos(1.2)))
    b.rod("paint", (dial.x, front - 0.035, dial.z), (tip.x, front - 0.035, tip.z), 0.032, segs=6, color=HAZ)
    b.cyl("paint", r * 0.16, r * 0.16, 0.055, segs=10, loc=(dial.x, front - 0.035, dial.z),
          rot=(HALF_PI, 0, 0), color=CHAR)

# Crisp hard-surface wagon bed, bolted frame rails, tow hitch yoke, vertical staves & nameplate
cy = PIVOT[1]
with b.region(bevel=0.012, subsurf=0):
    # Front riveted brass nameplate + dark iron frame
    b.box("paint", (0.38, 0.055, 0.24), loc=(0, -0.78, 0.28), color=CHAR)
    b.box("paint", (0.31, 0.05, 0.18), loc=(0, -0.80, 0.28), color=BRASS)

    # Heavy riveted flatbed magnet-disc wagon chassis (centered at y = cy = 1.95)
    b.box("paint", (2.18, 2.18, 0.14), loc=(0, cy, PIVOT[2] - 0.07), color=CART)
    b.box("paint", (2.22, 0.13, 0.30), loc=(0, cy - 1.03, PIVOT[2] + 0.08), color=DARK_IRON)
    b.box("paint", (2.22, 0.13, 0.30), loc=(0, cy + 1.03, PIVOT[2] + 0.08), color=DARK_IRON)
    for sx in (-1, 1):
        b.box("paint", (0.13, 2.02, 0.22), loc=(sx * 1.03, cy, PIVOT[2] + 0.04), color=WORN)
        # Corner iron bumper gussets on wagon bed
        for sy in (-1, 1):
            b.box("paint", (0.20, 0.20, 0.32), loc=(sx * 1.04, cy + sy * 1.02, PIVOT[2] + 0.08), color=CHAR)
    # Under-bed suspension bolster beam & A-frame tow hitch yoke coupling operator barrel to wagon
    b.box("paint", (1.96, 0.32, 0.20), loc=(0, cy, GROUND + 0.64), color=CHAR)
    b.box("paint", (0.26, 0.56, 0.16), loc=(0, 0.96, PIVOT[2] - 0.20), color=DARK_IRON)
    for sx in (-1, 1):
        b.beam("paint", (sx * 0.24, 0.72, PIVOT[2] - 0.18), (sx * 0.58, cy - 1.00, PIVOT[2] - 0.18),
               0.08, 0.09, color=CHAR)

# Spoked cast-iron wagon wheels, axle, rivets & cast crew marks
with b.region(bevel=0.0, subsurf=0):
    b.rod("paint", (-1.32, cy, GROUND + 0.56), (1.32, cy, GROUND + 0.56), 0.085, segs=10, color=WORN)
    for sx in (-1, 1):
        wx = sx * 1.22
        # Outer dark iron tire rim + recessed inner web + cast hub + brass axle cap (|x| <= 1.38 <= 1.40!)
        b.ring("paint", 0.42, 0.56, 0.24, segs=14, loc=(wx, cy, GROUND + 0.56), rot=(0, HALF_PI, 0), color=CHAR)
        b.cyl("paint", 0.44, 0.44, 0.08, segs=14, loc=(wx, cy, GROUND + 0.56), rot=(0, HALF_PI, 0), color=DARK_IRON)
        b.cyl("paint", 0.22, 0.22, 0.28, segs=10, loc=(wx, cy, GROUND + 0.56), rot=(0, HALF_PI, 0), color=WORN)
        b.cyl("paint", 0.11, 0.09, 0.32, segs=8, loc=(wx, cy, GROUND + 0.56), rot=(0, HALF_PI, 0), color=BRASS)
        # Six structural wheel spokes + outer rim bolts on each wagon wheel
        for k in range(6):
            a = k * math.tau / 6.0
            ca, sa = math.cos(a), math.sin(a)
            b.box("paint", (0.14, 0.30, 0.06),
                  loc=(wx, cy + 0.30 * ca, GROUND + 0.56 + 0.30 * sa), rot=(-a, 0, 0), color=CHAR)
            if k % 2 == 0:
                b.paint(b.bolt((wx + sx * 0.12, cy + 0.49 * ca, GROUND + 0.56 + 0.49 * sa),
                               (sx, 0, 0), r=0.022, h=0.018, segs=5, slot="paint"), "paint", WORN)
    # Rivets around boiler waist hoop & wagon side rails
    for k in range(8):
        a = k * math.tau / 8.0
        nx, ny = math.cos(a), math.sin(a)
        b.paint(b.bolt((nx * 0.81, ny * 0.81, 0.08), (nx, ny, 0), r=0.02, h=0.018, segs=5, slot="paint"), "paint", CHAR)
    for sx in (-1, 1):
        for ry in (-0.65, 0.0, 0.65):
            b.paint(b.bolt((sx * 1.10, cy + ry, PIVOT[2] + 0.04), (sx, 0, 0),
                           r=0.022, h=0.018, segs=5, slot="paint"), "paint", CHAR)
    crew.cast_number(b, "paint", "18", (0, -0.742, 0.64), (0, -1, 0), 0.25)
    crew.hired(b, "paint", (0, -0.765, -0.32), (0, -1, 0), 0.11)

body = b.to_object(parent=root)

# ---------------------------------------------------------------------------
# 2. MAGNETIC DISC STACK (MagDiscs bottom 2 + independent hoistable MagTopDisc)
# Exact pivots: MagStack at PIVOT, MagTopDisc at (0, 1.95, PIVOT[2] + 0.90)
# Slots per disc mesh: ["class_accent", "paint"]
# ---------------------------------------------------------------------------
stack_pivot = common.empty("MagStack", PIVOT, root)
s = Part("MagDiscs")
s.subsurf = 0
s.bevel = 0.0
top = Part("MagTopDisc")
top.subsurf = 0
top.bevel = 0.0
px, py, pz = PIVOT

for i, dz in enumerate((0.10, 0.50, 0.90)):
    tone = (CHAR, DARK_IRON, WORN)[i]
    disc = top if i == 2 else s
    cz = pz + dz
    # Sculpted watertight beveled electromagnetic disc casing (non-coincident tiers -> 0 non-manifold!)
    disc.cyl("paint", 0.99, 0.99, 0.20, segs=14, loc=(px, py, cz), color=tone)
    disc.ring("paint", 0.96, 1.05, 0.075, segs=14, loc=(px, py, cz), color=COIL)
    # Raised inner retaining flange collar around the hazard magnetic core
    disc.ring("paint", 0.51, 0.65, 0.23, segs=12, loc=(px, py, cz), color=CHAR)
    # Six bolted perimeter clamp lugs gripping each magnetic disc (matches NB3 turnaround!)
    for k in range(6):
        a = k * math.tau / 6.0 + (0.26 if i == 1 else 0.0)
        ca, sa = math.cos(a), math.sin(a)
        disc.box("paint", (0.16, 0.14, 0.22), loc=(px + 0.98 * ca, py + 0.98 * sa, cz),
                 rot=(0, 0, a), color=CHAR)
    # Glowing central hazard-orange electromagnetic core cylinder + stepped emitter cap
    disc.cyl("class_accent", 0.50, 0.46, 0.30, segs=14, loc=(px, py, cz), color=HAZ)
    disc.ring("class_accent", 0.26, 0.38, 0.33, segs=12, loc=(px, py, cz), color=HAZ)

# Ribbed iron electromagnetic spacer columns between lower discs
for dz in (0.30, 0.70):
    s.cyl("paint", 0.26, 0.26, 0.24, segs=10, loc=(px, py, pz + dz), color=CHAR)
    s.ring("paint", 0.25, 0.32, 0.07, segs=10, loc=(px, py, pz + dz), color=DARK_IRON)

discs = s.to_object(origin=PIVOT, parent=stack_pivot)
top_origin = (px, py, pz + 0.90)
top_disc = top.to_object(origin=top_origin, parent=stack_pivot)
bpy.context.view_layer.update()

tris = common.tri_total(root)
xs = [v.co.x for v in body.data.vertices]
ys = [v.co.y for v in body.data.vertices]
zs = [v.co.z for v in body.data.vertices]
surfaces = len(body.data.materials) + len(discs.data.materials) + len(top_disc.data.materials)
print("TRIS", tris, "SURFACES", surfaces, "BODY_X", round(min(xs), 3), round(max(xs), 3),
      "BODY_Y", round(min(ys), 3), round(max(ys), 3), "BODY_Z", round(min(zs), 3), round(max(zs), 3),
      "STACK_TOP", round(max(v.co.z + top_origin[2] for v in top_disc.data.vertices), 3))
if tris > 5200 or surfaces > 6 or max(abs(x) for x in xs) > 1.4 or min(ys) < -0.9 or max(ys) > 3.2 \
        or min(zs) < GROUND - 0.001 or max(zs) > 1.9:
    raise SystemExit("C12 limits exceeded")

opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_mag_trapper.glb"))
