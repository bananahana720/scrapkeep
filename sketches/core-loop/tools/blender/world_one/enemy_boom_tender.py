import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import common
import crew
import polish
from common import Part

common.reset()
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.7}
# edge=0.0 keeps neutral UV2.y=0.5 so BakeLook edge_lift preserves deep petrol/oxide/brass contrast in Vulkan
polish.enable(detail=1, subsurf=0, bevel=0.0, bevel_angle=45.0, sharp_angle=60.0, edge=0.0, ao_strength=0.45)
root = common.empty("BoomTender")

PETROL = "petrol"
WEAR = common.mix("petrol", "sandstone", 0.44)
DEEP = common.mix("petrol", "charcoal", 0.38)
SLATE = common.mix("petrol", "charcoal", 0.52)
CHAR = "charcoal"
DARK_IRON = common.mix("charcoal", "oxide", 0.16)
WORN = common.mix("charcoal", "bone", 0.26)
OXIDE = "oxide"
OXIDE_WEAR = common.mix("oxide", "sandstone", 0.28)
CABLE = common.mix("charcoal", "oxide", 0.14)
BRASS = "brass"
HAZ = "hazard"
HALF_PI = math.pi / 2

AXLE = Vector((0.0, -0.5, 1.5))
WOUND = 0.62
PIVOT = Vector((0.0, 1.40, 0.70))
LINE_Z = 0.85
FLOAT_LEN, FLOAT_R, GAP = 0.9, 0.3, 0.4
BOOM_START = 1.62
FLOATS = [BOOM_START + FLOAT_LEN / 2 + i * (FLOAT_LEN + GAP) for i in range(5)]
BUDGET = 10000


def lathe(part, slot, profile, centre, axis="y", segs=16, color=None):
    """Watertight solid of revolution: profile is [(offset along axis, radius)], radius 0 at closed ends."""
    c = Vector(centre)
    a = {"x": Vector((1, 0, 0)), "y": Vector((0, 1, 0)), "z": Vector((0, 0, 1))}[axis]
    u = Vector((0, 0, 1)) if axis != "z" else Vector((1, 0, 0))
    w = a.cross(u)
    rows = []
    for t, r in profile:
        if r <= 1e-6:
            rows.append([part.bm.verts.new(c + a * t)])
        else:
            rows.append([part.bm.verts.new(c + a * t + (u * math.cos(math.tau * k / segs)
                                                       + w * math.sin(math.tau * k / segs)) * r)
                         for k in range(segs)])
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


# ---------------------------------------------------------------------------
# 1. TENDER HULL (100% procedural watertight bolted/riveted dieselpunk crawler)
# Bounds contract: x in [-1.2, 1.2], y in [-1.6, 1.6], z min == 0.0, z max <= 2.3
# ---------------------------------------------------------------------------
hull = Part("TenderHull")

with hull.region(bevel=0.018, subsurf=0):
    # Main armored petrol-teal hull lower belly tub & upper deck body (with recessed center winch well!)
    hull.box("fleet_paint", (1.68, 2.86, 0.42), loc=(0.0, -0.02, 0.56), color=SLATE)
    # Left and right armored cheek sponsons (full height around the recessed central winch bay)
    for sx in (-1, 1):
        hull.box("fleet_paint", (0.46, 3.02, 0.72), loc=(sx * 0.90, -0.04, 1.00), color=PETROL)
        # Beveled top fender trim cap along each sponson
        hull.box("fleet_paint", (0.50, 3.06, 0.09), loc=(sx * 0.90, -0.04, 1.35), color=WEAR)
        # Recessed dark-iron fender mudguards over tracks
        hull.box("fleet_paint", (0.44, 2.84, 0.11), loc=(sx * 0.94, 0.0, 0.62), color=CHAR)
        # Three raised bolted side armor panels per flank (matches NB3 turnaround!)
        for py in (-0.98, 0.0, 0.98):
            hull.box("fleet_paint", (0.06, 0.84, 0.52), loc=(sx * 1.135, py, 0.98), color=PETROL)
        # Heavy side bumper rub-rail along bottom of hull flank
        hull.box("fleet_paint", (0.08, 3.04, 0.09), loc=(sx * 1.14, -0.04, 0.72), color=DARK_IRON)
        # Heavy winch axle pedestal side cheeks supporting the giant reel at AXLE = (0, -0.5, 1.5)
        hull.box("fleet_paint", (0.20, 0.86, 0.48), loc=(sx * 0.78, AXLE.y, 1.44), color=PETROL)
        hull.box("fleet_paint", (0.24, 0.46, 0.24), loc=(sx * 0.78, AXLE.y, 1.58), color=DARK_IRON)

    # Rear engine deck bulkhead (behind the winch well, y = -1.60..-1.12)
    hull.box("fleet_paint", (2.28, 0.48, 0.74), loc=(0.0, -1.36, 1.01), color=PETROL)
    hull.box("fleet_paint", (2.32, 0.52, 0.09), loc=(0.0, -1.36, 1.36), color=WEAR)
    # Recessed dark rear inspection louver bay + heavy rear bumper plate
    hull.box("fleet_paint", (1.28, 0.12, 0.46), loc=(0.0, -1.56, 0.98), color=DEEP)
    hull.box("fleet_paint", (2.30, 0.12, 0.14), loc=(0.0, -1.54, 0.68), color=CHAR)

    # Front prow armored deck (ahead of the winch well, y = 0.24..1.52) with center cable gully
    for sx in (-1, 1):
        hull.box("fleet_paint", (0.86, 1.24, 0.64), loc=(sx * 0.68, 0.88, 1.00), color=PETROL)
        hull.box("fleet_paint", (0.88, 1.26, 0.08), loc=(sx * 0.68, 0.88, 1.32), color=WEAR)
    # Recessed cable trough floor & front glacis bumper
    hull.box("fleet_paint", (0.64, 1.34, 0.28), loc=(0.0, 0.86, 0.72), color=DEEP)
    hull.box("fleet_paint", (2.24, 0.18, 0.34), loc=(0.0, 1.48, 0.82), color=PETROL)
    hull.box("fleet_paint", (2.28, 0.12, 0.13), loc=(0.0, 1.54, 0.66), color=CHAR)
    # Recessed winch bay floor pan
    hull.box("fleet_paint", (1.42, 1.48, 0.14), loc=(0.0, -0.44, 0.76), color=DEEP)

    # Front & rear heavy forged tow shackles / bumper hooks
    for sx in (-0.72, 0.72):
        hull.box("fleet_paint", (0.14, 0.12, 0.18), loc=(sx, 1.55, 0.86), color=CHAR)
        hull.box("fleet_paint", (0.14, 0.12, 0.18), loc=(sx, -1.56, 0.86), color=CHAR)

    # Rear-left diesel exhaust stack with flange base, heat-shield collar, and angled rain cap
    hull.cyl("fleet_paint", 0.16, 0.16, 0.09, segs=10, loc=(-0.90, -1.32, 1.42), color=DARK_IRON)
    hull.cyl("fleet_paint", 0.095, 0.095, 0.72, segs=10, loc=(-0.90, -1.32, 1.78), color=CHAR)
    hull.cyl("fleet_paint", 0.125, 0.125, 0.10, segs=10, loc=(-0.90, -1.32, 1.62), color=BRASS)
    hull.cyl("fleet_paint", 0.13, 0.10, 0.10, segs=10, loc=(-0.90, -1.32, 2.15), color=WORN)

    # Left & Right Heavy Articulated Caterpillar Track Assemblies (hull frame beveled, round wheels clean un-beveled)
    for sx in (-1, 1):
        tx = sx * 0.95
        # Track inner structural bogie frame beam
        hull.box("fleet_paint", (0.30, 2.26, 0.34), loc=(tx, 0.0, 0.29), color=CHAR)
        # Continuous armored track belt top & bottom runs (bottom face sits flush at z = 0.000!)
        hull.box("fleet_paint", (0.42, 2.34, 0.08), loc=(tx, 0.0, 0.04), color=CHAR)
        hull.box("fleet_paint", (0.42, 2.34, 0.07), loc=(tx, 0.0, 0.56), color=CHAR)
        # Angled front & rear track wrap plates
        for sy in (-1, 1):
            hull.box("fleet_paint", (0.42, 0.08, 0.44), loc=(tx, sy * 1.38, 0.30), color=CHAR)
            hull.box("fleet_paint", (0.42, 0.26, 0.08), loc=(tx, sy * 1.26, 0.11),
                     rot=(-sy * 0.48, 0, 0), color=CHAR)
            hull.box("fleet_paint", (0.42, 0.26, 0.08), loc=(tx, sy * 1.26, 0.50),
                     rot=(sy * 0.48, 0, 0), color=CHAR)

# Fine un-beveled mechanical fittings: track wheels, cleats, axle caps, deck bollards, rivets, fairlead cage & cable
with hull.region(bevel=0.0, subsurf=0):
    for sx in (-1, 1):
        tx = sx * 0.95
        # Front & rear track drive sprockets + four road wheels per track with brass axle hubs
        for sy in (-1.14, 1.14):
            hull.cyl("fleet_paint", 0.26, 0.26, 0.38, segs=12, loc=(tx, sy, 0.31), rot=(0, HALF_PI, 0), color=CHAR)
            hull.cyl("fleet_paint", 0.14, 0.14, 0.42, segs=10, loc=(tx, sy, 0.31), rot=(0, HALF_PI, 0), color=DARK_IRON)
            hull.cyl("fleet_paint", 0.07, 0.07, 0.45, segs=8, loc=(tx, sy, 0.31), rot=(0, HALF_PI, 0), color=BRASS)
        for ry in (-0.74, -0.25, 0.25, 0.74):
            hull.cyl("fleet_paint", 0.18, 0.18, 0.39, segs=10, loc=(tx, ry, 0.22), rot=(0, HALF_PI, 0), color=DARK_IRON)
            hull.cyl("fleet_paint", 0.065, 0.065, 0.43, segs=8, loc=(tx, ry, 0.22), rot=(0, HALF_PI, 0), color=BRASS)
        # Articulated caterpillar track grouser cleats (bottom & top)
        for k in range(11):
            cy = -1.10 + k * 0.22
            hull.box("fleet_paint", (0.45, 0.06, 0.04), loc=(tx, cy, 0.02), color=WORN)
            hull.box("fleet_paint", (0.45, 0.06, 0.04), loc=(tx, cy, 0.60), color=WORN)
        # Brass axle bearing hub caps on winch pedestals
        hull.cyl("fleet_paint", 0.14, 0.12, 0.06, segs=12, loc=(sx * 0.90, AXLE.y, AXLE.z),
                 rot=(0, HALF_PI, 0), color=BRASS)
        # Deck mooring bollards (fore & aft, left & right)
        for by in (1.20, -1.18):
            hull.cyl("fleet_paint", 0.055, 0.055, 0.12, segs=8, loc=(sx * 0.96, by, 1.44), color=BRASS)
            hull.cyl("fleet_paint", 0.085, 0.085, 0.028, segs=8, loc=(sx * 0.96, by, 1.51), color=BRASS)
        # Perimeter armor rivets along hull flanks and top deck rim
        for ry in (-1.28, -0.68, -0.28, 0.28, 0.68, 1.28):
            hull.paint(hull.bolt((sx * 1.16, ry, 1.22), (sx, 0, 0), r=0.022, h=0.018, segs=5, slot="fleet_paint"),
                       "fleet_paint", CHAR)
            hull.paint(hull.bolt((sx * 1.16, ry, 0.80), (sx, 0, 0), r=0.022, h=0.018, segs=5, slot="fleet_paint"),
                       "fleet_paint", CHAR)
        # Top deck access hatch & rivets on prow flanks
        hull.box("fleet_paint", (0.46, 0.56, 0.045), loc=(sx * 0.72, 0.88, 1.38), color=SLATE)

    # Rear engine louvers
    for lz in (0.86, 0.98, 1.10):
        hull.box("fleet_paint", (1.12, 0.05, 0.045), loc=(0.0, -1.58, lz), color=CHAR)

    # Hull number "22" & "HIRED" stencil badges (clean recessed/raised plaques, 100% manifold!)
    for sx in (-1, 1):
        hull.box("fleet_paint", (0.025, 0.54, 0.34), loc=(sx * 1.17, 0.30, 0.98), color=DEEP)
    crew.stencil(hull, "fleet_paint", "22", (1.185, 0.30, 0.98), (1, 0, 0), 0.30, "bone", depth=0.018, resolution=1)
    crew.stencil(hull, "fleet_paint", "22", (-1.185, 0.30, 0.98), (-1, 0, 0), 0.30, "bone", depth=0.018, resolution=1)

    # Cable feed from winch reel tangent down into front prow fairlead cage
    feed = Vector((0.0, 1.27, LINE_Z))
    d = AXLE - feed
    ang = math.atan2(d.z, d.y) - math.asin(WOUND / d.length)
    tangent = AXLE + Vector((0.0, math.sin(ang), -math.cos(ang))) * WOUND
    hull.rod("fleet_paint", tuple(tangent), tuple(feed), 0.032, segs=6, color=CABLE)
    clear = tangent.z + (feed.z - tangent.z) * (0.57 - tangent.y) / (feed.y - tangent.y)

    # Front prow fairlead roller housing (exact PIVOT & BOOM_START preserved!)
    p = PIVOT
    TOP = 1.34
    hull.cyl("fleet_paint", 0.20, 0.20, 0.05, segs=12, loc=(0, p.y, p.z + 0.025), color=BRASS)
    hull.cyl("fleet_paint", 0.16, 0.16, 0.03, segs=10, loc=(0, p.y, p.z + 0.065), color=CHAR)
    for sx in (-1, 1):
        hull.box("fleet_paint", (0.04, 0.32, TOP - p.z - 0.06), loc=(sx * 0.14, p.y, (TOP + p.z + 0.08) / 2), color=CHAR)
        hull.box("fleet_paint", (0.045, 0.33, 0.032), loc=(sx * 0.14, p.y, TOP), color=BRASS)
        for dz in (0.075, -0.075):
            hull.cyl("fleet_paint", 0.036, 0.036, 0.022, segs=8, loc=(sx * 0.165, p.y - 0.09, LINE_Z + dz),
                     rot=(0, HALF_PI, 0), color=BRASS)
        hull.cyl("fleet_paint", 0.036, 0.036, TOP - p.z - 0.10, segs=8,
                 loc=(sx * 0.072, p.y + 0.11, (TOP + p.z + 0.08) / 2), color=CHAR)
        hull.cyl("fleet_paint", 0.046, 0.046, 0.025, segs=8, loc=(sx * 0.072, p.y + 0.11, TOP - 0.02), color=BRASS)
    for dz in (0.075, -0.075):
        hull.cyl("fleet_paint", 0.036, 0.036, 0.24, segs=8, loc=(0, p.y - 0.09, LINE_Z + dz),
                 rot=(0, HALF_PI, 0), color=WORN)
    hull.box("fleet_paint", (0.32, 0.055, 0.038), loc=(0, p.y + 0.11, TOP), color=CHAR)
    hull.rod("fleet_paint", (0, p.y - 0.13, LINE_Z), (0, BOOM_START, LINE_Z), 0.032, segs=6, color=CABLE)

bmesh.ops.recalc_face_normals(hull.bm, faces=hull.bm.faces[:])
hull_obj = hull.to_object(parent=root)

# ---------------------------------------------------------------------------
# 2. TENDER REEL (massive gear-toothed copper/oxide cable winch, exact 1.60 m diam!)
# Pivot: AXLE = (0, -0.5, 1.5), slot: paint ONLY!
# ---------------------------------------------------------------------------
reel = Part("TenderReel")
reel.bevel = 0.0
with reel.region(bevel=0.0, subsurf=0):
    # Central wound dark-iron cable drum core + 8 raised cable coil wraps (reads ribbed & tactile!)
    reel.cyl("paint", 0.56, 0.56, 1.06, segs=18, loc=tuple(AXLE), rot=(0, HALF_PI, 0), color=CABLE)
    for k in range(8):
        cx = -0.42 + k * 0.12
        reel.ring("paint", 0.55, 0.625, 0.075, segs=18, loc=(cx, AXLE.y, AXLE.z),
                  rot=(0, HALF_PI, 0), color=CABLE if k % 2 == 0 else DARK_IRON)
    # Heavy axle shaft running through hub
    reel.cyl("paint", 0.14, 0.14, 1.48, segs=10, loc=tuple(AXLE), rot=(0, HALF_PI, 0), color=CHAR)

    # Twin spoked oxide/copper winch flanges with 20 machined gear teeth reaching exact radius 0.80 m!
    for sx in (-1, 1):
        fx = sx * 0.58
        # Solid inner web disk + raised outer rim ring
        reel.cyl("paint", 0.64, 0.64, 0.075, segs=20, loc=(fx, AXLE.y, AXLE.z), rot=(0, HALF_PI, 0), color=OXIDE)
        reel.ring("paint", 0.62, 0.745, 0.11, segs=20, loc=(fx, AXLE.y, AXLE.z), rot=(0, HALF_PI, 0), color=OXIDE_WEAR)
        # Hub collar & brass axle boss
        reel.cyl("paint", 0.25, 0.25, 0.14, segs=12, loc=(fx, AXLE.y, AXLE.z), rot=(0, HALF_PI, 0), color=DARK_IRON)
        reel.cyl("paint", 0.17, 0.15, 0.18, segs=10, loc=(fx + sx * 0.03, AXLE.y, AXLE.z),
                 rot=(0, HALF_PI, 0), color=BRASS)
        # Six structural radial reinforcing spokes + brass hub bolts on outer face
        for k in range(6):
            a = k * math.tau / 6.0
            ca, sa = math.cos(a), math.sin(a)
            reel.box("paint", (0.045, 0.44, 0.085),
                     loc=(fx + sx * 0.045, AXLE.y + 0.42 * ca, AXLE.z + 0.42 * sa),
                     rot=(-a, 0, 0), color=OXIDE_WEAR)
            reel.cyl("paint", 0.032, 0.032, 0.035, segs=6,
                     loc=(fx + sx * 0.075, AXLE.y + 0.50 * ca, AXLE.z + 0.50 * sa),
                     rot=(0, HALF_PI, 0), color=BRASS)
        # 20 machined gear teeth around the flange outer rim (r = 0.73..0.80 -> exact 1.60 m AABB!)
        for k in range(20):
            a = k * math.tau / 20.0
            ca, sa = math.cos(a), math.sin(a)
            reel.box("paint", (0.095, 0.072, 0.08),
                     loc=(fx, AXLE.y + 0.764 * ca, AXLE.z + 0.764 * sa),
                     rot=(-a, 0, 0), color=OXIDE)

reel_obj = reel.to_object(origin=tuple(AXLE), parent=root)

# ---------------------------------------------------------------------------
# 3. BOOM FLOAT (riveted oxide pontoon buoy with hazard band & brass signal beacon)
# Pivot: (0, FLOATS[0], LINE_Z) = (0, 2.07, 0.85), slot: paint ONLY!
# ---------------------------------------------------------------------------
L2 = FLOAT_LEN / 2
FLOAT_PROFILE = [
    (-L2, 0.0),
    (-L2 + 0.012, 0.10),
    (-L2 + 0.04, 0.19),
    (-L2 + 0.09, 0.26),
    (-L2 + 0.15, FLOAT_R),
    (L2 - 0.15, FLOAT_R),
    (L2 - 0.09, 0.26),
    (L2 - 0.04, 0.19),
    (L2 - 0.012, 0.10),
    (L2, 0.0),
]
f = Part("BoomFloat")
f.bevel = 0.0
c = Vector((0.0, FLOATS[0], LINE_Z))
with f.region(bevel=0.0, subsurf=0):
    lathe(f, "paint", FLOAT_PROFILE, c, segs=18, color=OXIDE)
    # Center hazard-orange warning band + twin dark-iron end reinforcement hoops
    f.ring("paint", FLOAT_R - 0.015, FLOAT_R + 0.018, 0.18, segs=18, loc=tuple(c), rot=(HALF_PI, 0, 0), color=HAZ)
    for dy in (-0.28, 0.28):
        f.ring("paint", FLOAT_R - 0.02, FLOAT_R + 0.012, 0.055, segs=18,
               loc=tuple(c + Vector((0, dy, 0))), rot=(HALF_PI, 0, 0), color=CHAR)
    # Brass top signal beacon housing & iron mounting collar
    f.cyl("paint", 0.075, 0.065, 0.04, segs=10, loc=tuple(c + Vector((0, 0, FLOAT_R + 0.015))), color=CHAR)
    f.cyl("paint", 0.055, 0.045, 0.055, segs=10, loc=tuple(c + Vector((0, 0, FLOAT_R + 0.05))), color=BRASS)
    f.uv("paint", 0.052, u=8, v=5, loc=tuple(c + Vector((0, 0, FLOAT_R + 0.10))), color=BRASS)
    # Front/rear clevis rings & cable stubs (reaching exact y = 2.72!)
    for sgn in (-1, 1):
        tip = c + Vector((0, sgn * (L2 + 0.03), 0))
        f.ring("paint", 0.026, 0.058, 0.028, segs=8, loc=tuple(tip), rot=(0, HALF_PI, 0), color=CHAR)
        f.rod("paint", tuple(tip), tuple(c + Vector((0, sgn * (L2 + GAP / 2), 0))), 0.028, segs=6, color=CABLE)
float_obj = f.to_object(origin=tuple(c), parent=root)

bpy.context.view_layer.update()
meshes = [hull_obj, reel_obj, float_obj]
tris = common.tri_total(root)
print("BOOM_TENDER", tris, "T", {o.name: common.tris(o) for o in meshes})
print("BOOM_TENDER cable clearance at gully mouth z %.3f, tangent %s" % (clear, tuple(round(v, 3) for v in tangent)))
if tris > BUDGET or "fleet_paint" not in [m.name for m in hull_obj.data.materials]:
    raise SystemExit("boom tender budget or slot contract broken")
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_boom_tender.glb"))
