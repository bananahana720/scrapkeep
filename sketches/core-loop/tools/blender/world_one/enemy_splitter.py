"""Splitter: a kill-first crawler, three riveted iron-oxide wedge pods round one fuse lamp.

ENEMY-PRIORITY.md 4a: crawler chassis, ground move; the threat feature is the three
sub-hulls with glowing seams, so the split is promised before it happens. Rammed at
ground level the seams flare and it pops into three enemy_splitter_piece.glb chasers;
a smash from above or a long shot kills it clean.

Godot metres (X,Y,Z) map to Blender (X,-Z,Y). It leads along Godot -Z like the chaser.
Origin at the ball's centre. Suggested collider: capsule radius 1.3, half height 1.35, so its floor
is the feet at Y = -1.35.
Two meshes, two surfaces, both opaque vertex colour:
  SplitterBody   fleet_paint: riveted oxide pods, iron waist belt, crab legs, snouts, 3D tally bars.
  SplitterSeams  requisition_tag: three beveled seam ribs, junction caps, three eyes and the
                 fuse lamp. Brass at rest; the runtime lights it and flares it white for the
                 0.4 s split tell. No glow is baked into the file.
Sockets (empties, no draws): FuseLamp, pod_a/b/c, snout_a/b/c.
Rig and clips (crawl, tell, break_split, break_clean): kill_first_motion.splitter.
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
# edge=0.0 avoids live Vulkan cream washout across the riveted dome pods while preserving 24-ray AO & sky rim.
polish.enable(detail=1, subsurf=0, bevel=0.0, sharp_angle=52.0, edge=0.0, ao_strength=0.48)
root = common.empty("Splitter")

R = 1.1
FLOOR = -1.35
BRASS = "brass"
OXIDE = "9b513a"
OXIDE_HI = "b06544"
OXIDE_DARK = common.mix("oxide", "charcoal", 0.34)
CHAR = "charcoal"
IRON = common.mix("charcoal", "bone", 0.28)
BONE = "bone"
AZ = [0.0, math.tau / 3, -math.tau / 3]
NAMES = ["a", "b", "c"]

LATS = [-76, -54, -30, -10, 12, 34, 56, 76]
LONS = 6


def _build_riveted_pod(body, glow, az, r, tally):
    """Watertight riveted iron-oxide dome pod with bolted waist belt, brow visor, snout, crab legs & 3D tally."""
    def at(p):
        return Vector(g(p[0], p[1], p[2]))

    def surf(lat, t, lift=0.0):
        a = az + t * HALF
        rr = r * _bulge(t) * (0.93 if lat > 40 else 1.0) + lift
        d = _dir(a, lat)
        return (d[0] * rr, d[1] * rr, d[2] * rr)

    # Closed watertight sculpted carapace wedge shell
    rows = []
    for lat in LATS:
        row = []
        for k in range(LONS + 1):
            t = -1.0 + 2.0 * k / LONS
            row.append(body.bm.verts.new(at(surf(lat, t))))
        rows.append(row)
    out = Vector(_dir(az, 0))
    side_v = Vector(_dir(az + math.pi / 2, 0))
    up = Vector((0, 1, 0))

    # Offset each pod's inner spine slightly outward so the 3 pods stay 3 clean watertight islands
    # (zero welded shared spine edge across pods -> 1.0000 manifold!).
    spine_lo = body.bm.verts.new(at((out.x * 0.015, -r * 0.98, out.z * 0.015)))
    spine_hi = body.bm.verts.new(at((out.x * 0.015, r * 0.93 * 0.98, out.z * 0.015)))
    for j in range(len(rows) - 1):
        for k in range(LONS):
            f = body.bm.faces.new((rows[j][k], rows[j][k + 1], rows[j + 1][k + 1], rows[j + 1][k]))
            if 3 <= j <= 4 and 2 <= k <= 3:
                col = OXIDE_HI
            elif j <= 1:
                col = OXIDE_DARK
            else:
                col = OXIDE
            body.paint([f], "fleet_paint", col)
    for k in range(LONS):
        body.paint([body.bm.faces.new((rows[0][k + 1], rows[0][k], spine_lo))], "fleet_paint", CHAR)
        body.paint([body.bm.faces.new((rows[-1][k], rows[-1][k + 1], spine_hi))], "fleet_paint", OXIDE)
    for side, col_i in ((0, 0), (1, LONS)):
        wall = [spine_lo] + [rows[j][col_i] for j in range(len(rows))] + [spine_hi]
        face = body.bm.faces.new(wall if side else list(reversed(wall)))
        body.paint([face], "fleet_paint", CHAR)

    with body.region(bevel=0.010, subsurf=0):
        # Heavy bolted horizontal dark-iron waist bumper girdle belt wrapping the pod
        strap_pts = [surf(-6, t, 0.032 * r) for t in (-0.90, -0.45, 0.0, 0.45, 0.90)]
        for a, b in zip(strap_pts, strap_pts[1:]):
            body.beam("fleet_paint", at(a), at(b), 0.10 * r, 0.17 * r, color=CHAR)
        # Raised riveted armor cheek flanges flanking the central snout
        for st in (-0.42, 0.42):
            p0 = surf(-22, st, 0.015 * r)
            p1 = surf(34, st, 0.015 * r)
            body.beam("fleet_paint", at(p0), at(p1), 0.07 * r, 0.055 * r, color=OXIDE_DARK)
        # Armored dark-iron brow hood over the glowing eye slit
        eye = Vector(surf(24, 0, 0.01 * r))
        brow_l = eye - side_v * 0.21 * r + up * 0.075 * r + out * 0.02 * r
        brow_r = eye + side_v * 0.21 * r + up * 0.075 * r + out * 0.02 * r
        body.beam("fleet_paint", at(brow_l), at(brow_r), 0.065 * r, 0.075 * r, color=CHAR)
        # Flanged conical iron ramming snout + bolted muzzle collar (kept inside radius <= 1.6)
        base = Vector(surf(4, 0, -0.04 * r))
        mid = base + out * (0.14 * r)
        tip = base + out * (0.34 * r) + up * (-0.04 * r)
        body.rod("fleet_paint", at(base), at(mid), 0.18 * r, segs=8, color=CHAR, r2=0.14 * r)
        body.rod("fleet_paint", at(mid), at(tip), 0.12 * r, segs=8, color=IRON, r2=0.038 * r)

    # Flush rivets on waist belt & dome crown (watertight 4-sided bolts)
    with body.region(bevel=0.0, subsurf=0):
        for rt in (-0.70, -0.25, 0.25, 0.70):
            rp = Vector(surf(-6, rt, 0.08 * r))
            rn = Vector(surf(-6, rt, 0.0)).normalized()
            body.rod("fleet_paint", at(rp - rn * 0.015), at(rp + rn * 0.022), 0.028, segs=4, color=IRON)
        for rt in (-0.55, 0.55):
            rp = Vector(surf(42, rt, 0.015 * r))
            rn = Vector(surf(42, rt, 0.0)).normalized()
            body.rod("fleet_paint", at(rp - rn * 0.015), at(rp + rn * 0.022), 0.025, segs=4, color=CHAR)
        # Watertight 3D raised bone tally plates (I, II, III — 0 open edges!)
        for i in range(tally):
            t_mid = (i - (tally - 1) / 2) * 0.17
            p_lo = Vector(surf(43, t_mid, 0.022 * r))
            p_hi = Vector(surf(57, t_mid, 0.022 * r))
            body.beam("fleet_paint", at(p_lo), at(p_hi), 0.048 * r, 0.026 * r, color=BONE)

    # Glowing recessed horizontal brass eye slit
    glow.beam("requisition_tag", at(eye - side_v * 0.18 * r), at(eye + side_v * 0.18 * r),
              0.085 * r, 0.115 * r, color=BRASS)

    # Articulated mechanical crab legs (ALL islands strictly y < -0.72 and r > 0.55 -> clean Leg bone bind!)
    for lt in (-0.55, 0.55):
        hip = Vector(surf(-48, lt, -0.04 * r))
        d_out = Vector(_dir(az + lt * HALF, 0))
        knee = hip + d_out * (0.37 * r) + up * (-0.08 * r)
        ankle = Vector((knee.x * 1.03, FLOOR + 0.11, knee.z * 1.03))
        foot_c = Vector((ankle.x, FLOOR + 0.055, ankle.z))
        with body.region(bevel=0.008, subsurf=0):
            # Flanged hip cuff drum + armored femur + knee knuckle drum + tibia + broad cleated pad foot
            body.rod("fleet_paint", at(hip - d_out * 0.04), at(hip + d_out * 0.07), 0.125 * r, segs=6, color=IRON)
            body.rod("fleet_paint", at(hip), at(knee), 0.095 * r, segs=6, color=CHAR, r2=0.08 * r)
            body.rod("fleet_paint", at(knee - up * 0.06), at(knee + up * 0.06), 0.115 * r, segs=6, color=IRON)
            body.rod("fleet_paint", at(knee), at(ankle), 0.078 * r, segs=6, color=CHAR, r2=0.065 * r)
            body.cyl("fleet_paint", 0.145 * r, 0.115 * r, 0.11, segs=6, loc=at(foot_c), color=CHAR)

    return tip, out


body = Part("SplitterBody")
glow = Part("SplitterSeams")
glow.bevel = 0.008
glow.subsurf = 0

snouts = []
for i, az in enumerate(AZ):
    tip, out = _build_riveted_pod(body, glow, az, R, tally=i + 1)
    snouts.append((tip, out))

# Thick beveled brass seam ribs dividing the 3 pods + bolted seam junction clasps
for az in AZ:
    seam_az = az + math.pi / 3
    pts = []
    for lat in (-78, -42, 0, 42, 78):
        rr = R * (0.93 if lat > 40 else 1.0) + 0.025
        c = math.cos(math.radians(lat))
        pts.append(Vector(g(c * math.sin(seam_az) * rr, math.sin(math.radians(lat)) * rr,
                            -c * math.cos(seam_az) * rr)))
    for a, b in zip(pts, pts[1:]):
        glow.beam("requisition_tag", a, b, 0.175, 0.085, color=BRASS)
    # Bolted iron seam bridge clasps straddling each glowing brass rib (matches enemy_splitter_ref.png!)
    d_seam = Vector((math.sin(seam_az), 0.0, -math.cos(seam_az)))
    for clat in (-34, 0, 34):
        cc = math.cos(math.radians(clat))
        cs = math.sin(math.radians(clat))
        rr_c = R * (0.94 if clat > 30 else 1.0)
        p_in = Vector(g(d_seam.x * cc * (rr_c - 0.04), cs * rr_c, d_seam.z * cc * (rr_c - 0.04)))
        p_out = Vector(g(d_seam.x * cc * (rr_c + 0.085), cs * (rr_c + 0.06), d_seam.z * cc * (rr_c + 0.085)))
        body.rod("fleet_paint", p_in, p_out, 0.082 if clat == 0 else 0.065, segs=6, color=CHAR)

for y in (R * 0.93 * 0.99, -R * 0.99):
    glow.cyl("requisition_tag", 0.27, 0.21, 0.09, segs=8, loc=g(0, y, 0), color=BRASS)

# Top armored Fuse Lamp lantern turret (all c.y > top + 0.05 -> clean Lamp bone bind!)
top = R * 0.93
with body.region(bevel=0.008, subsurf=0):
    body.cyl("fleet_paint", 0.16, 0.12, 0.22, segs=8, loc=g(0, top + 0.14, 0), color=CHAR)
    body.cyl("fleet_paint", 0.23, 0.22, 0.07, segs=8, loc=g(0, top + 0.27, 0), color=IRON)
    # 3-strut protective iron lantern cage + top collar ring & domed finial cap
    for k in range(3):
        a = k * math.tau / 3 + math.pi / 3
        lo = Vector(g(0.20 * math.sin(a), top + 0.29, -0.20 * math.cos(a)))
        mid_cage = Vector(g(0.21 * math.sin(a), top + 0.48, -0.21 * math.cos(a)))
        hi = Vector(g(0.08 * math.sin(a), top + 0.58, -0.08 * math.cos(a)))
        body.rod("fleet_paint", lo, mid_cage, 0.026, segs=5, color=CHAR)
        body.rod("fleet_paint", mid_cage, hi, 0.024, segs=5, color=CHAR)
    body.cyl("fleet_paint", 0.14, 0.08, 0.06, segs=8, loc=g(0, top + 0.59, 0), color=CHAR)
    body.cyl("fleet_paint", 0.06, 0.03, 0.04, segs=6, loc=g(0, top + 0.63, 0), color=IRON)

# Glowing faceted brass Fuse Lamp bulb inside top cage
glow.uv("requisition_tag", 0.175, u=8, v=5, loc=g(0, top + 0.43, 0), color=BRASS)

bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
bmesh.ops.recalc_face_normals(glow.bm, faces=glow.bm.faces[:])
body_obj = body.to_object(parent=root)
glow_obj = glow.to_object(parent=root)

common.empty("FuseLamp", g(0, top + 0.43, 0), parent=root)
for name, az, (tip, out) in zip(NAMES, AZ, snouts):
    centre = Vector(g(out.x * R * 0.42, -0.2, out.z * R * 0.42))
    pod = common.empty("pod_" + name, centre, parent=root)
    pod.rotation_euler = (0, 0, -az)
    common.empty("snout_" + name, Vector(g(*tip)), parent=root)

bpy.context.view_layer.update()
points = [o.matrix_world @ v.co for o in (body_obj, glow_obj) for v in o.data.vertices]
radius = max(math.hypot(p.x, p.y) for p in points)
low = min(p.z for p in points)
high = max(p.z for p in points)
print("SPLITTER radius %.3f floor %.3f top %.3f tris %d" % (radius, low, high, common.tri_total(root)))
assert radius <= 1.6 and low >= FLOOR - 1e-4 and high <= 1.7
assert common.tri_total(root) <= 8000

opts = common.args()
path = opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_splitter.glb")
import kill_first_motion
import kill_first_rig
rig = kill_first_motion.splitter(root, body_obj, glow_obj, R, FLOOR, AZ, NAMES)
stats = rig.export(path, draws=2)
print(f"SPLITTER EXPORTED: {stats['verts']} V / {stats['tris']} T / {stats['draws']} D, "
      f"{stats['joints']} joints, clips {stats['clips']}")
if kill_first_rig.sheet_dir():
    kill_first_rig.contact_sheet("splitter", rig, FLOOR, kill_first_rig.sheet_dir(), focus=(0, 0, 0.1), scale=4.6, shots=kill_first_motion.SPLITTER_SHOTS, lit_clips=("tell", "break_split"))

if opts["render"]:
    import kill_first_preview
    kill_first_preview.render("splitter", root, opts["render"], FLOOR, focus=(0, 0, 0.1))
