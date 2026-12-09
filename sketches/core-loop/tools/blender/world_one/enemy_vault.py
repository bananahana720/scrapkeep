"""Static armored vault strongbox at its existing collider centre, with two independently tinted belts.

blender -b --factory-startup --python-exit-code 1 -P enemy_vault.py
Procedural bmesh; box-face UVs retain enemy.gd's existing rim-mask material.
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import polish
from common import Part

PETROL = common.mix("petrol", "charcoal", 0.16)
PETROL_DARK = common.mix("petrol", "charcoal", 0.44)
PETROL_CAP = common.mix("petrol", "bone", 0.06)
OXIDE = "944933"
CHAR = "1e2423"
IRON = common.mix("charcoal", "oxide", 0.24)
SLATE = "3f4b50"
WORN = common.mix("charcoal", "bone", 0.48)
BONE = common.mix("bone", "sandstone", 0.24)
BRASS = "brass"


def g(x, y, z):
    return (x, -z, y)


def chamfer_octagon(half_w, cut):
    return [
        (-half_w + cut, -half_w), (half_w - cut, -half_w),
        (half_w, -half_w + cut), (half_w, half_w - cut),
        (half_w - cut, half_w), (-half_w + cut, half_w),
        (-half_w, half_w - cut), (-half_w, -half_w + cut),
    ]


def closed_quad_belt(part, slot, outer_pts, inner_pts, y_center, height):
    """Closed watertight hollow belt built strictly from quads so every face takes exact rim-atlas UVs."""
    lo_z = y_center - height * 0.5
    hi_z = y_center + height * 0.5
    n = len(outer_pts)
    ob = [part.bm.verts.new(Vector(g(x, lo_z, z))) for x, z in outer_pts]
    ot = [part.bm.verts.new(Vector(g(x, hi_z, z))) for x, z in outer_pts]
    ib = [part.bm.verts.new(Vector(g(x, lo_z, z))) for x, z in inner_pts]
    it = [part.bm.verts.new(Vector(g(x, hi_z, z))) for x, z in inner_pts]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append(part.bm.faces.new((ob[i], ob[j], ot[j], ot[i])))
        faces.append(part.bm.faces.new((ib[j], ib[i], it[i], it[j])))
        faces.append(part.bm.faces.new((it[i], ot[i], ot[j], it[j])))
        faces.append(part.bm.faces.new((ob[i], ib[i], ib[j], ob[j])))
    return part.paint(faces, slot)


def build():
    common.reset()
    common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.78}
    common.SLOTS["part_state"] = {"color": "petrol", "metal": 0.6, "rough": 0.4}
    common.SLOTS["working_tool"] = {"color": "bone", "rough": 0.35}
    # Explicit chamfers + 24-ray AO with sharp_angle=72 (keeps live verts <=2500 and zero UV2 cream washout).
    polish.enable(detail=1, subsurf=0, bevel=0.0, sharp_angle=72.0, edge=0.0, ao_strength=0.45)
    root = common.empty("Vault")

    body = Part("VaultBody")
    body.bevel = 0.0
    body.subsurf = 0
    footprint = chamfer_octagon(1.44, 0.20)
    # Main octagonal petrol-teal safe hull + central dual-coffer horizontal rust-oxide divider belt
    body.prism("fleet_paint", footprint, 2.26, color=PETROL)
    body.prism("fleet_paint", chamfer_octagon(1.48, 0.20), 0.16,
               matrix=common.mtx(g(0, 0.0, 0)), color=OXIDE)
    # Heavy charcoal plinth base + beveled upper cap lid + recessed crown rim
    body.prism("fleet_paint", chamfer_octagon(1.48, 0.20), 0.16,
               matrix=common.mtx(g(0, -1.20, 0)), color=CHAR)
    body.prism("fleet_paint", chamfer_octagon(1.52, 0.22), 0.18,
               matrix=common.mtx(g(0, 1.15, 0)), color=PETROL_CAP)
    body.prism("fleet_paint", chamfer_octagon(1.36, 0.18), 0.09,
               matrix=common.mtx(g(0, 1.28, 0)), color=PETROL_DARK)

    # Four heavy corner vertical angle-iron reinforcement ribs, top lifting lugs & lid hex bolts
    for sx in (-1, 1):
        for sz in (-1, 1):
            body.box("fleet_paint", (0.14, 0.14, 2.26), loc=g(sx * 1.32, 0.0, sz * 1.32),
                     rot=(0, 0, math.pi * 0.25), color=SLATE)
            body.box("fleet_paint", (0.22, 0.22, 0.10), loc=g(sx * 1.12, 1.28, sz * 1.12), color=CHAR)
            body.cyl("fleet_paint", 0.070, 0.070, 0.06, segs=6, loc=g(sx * 1.12, 1.36, sz * 1.12), color=BRASS)
            body.box("fleet_paint", (0.18, 0.18, 0.08), loc=g(sx * 1.36, -1.22, sz * 1.36), color=IRON)

    # Recessed dark-petrol side armor panels & vertical iron seam straps on all 4 walls
    for side_rot, (px, pz), (nx, nz) in (
        (0.0, (0.0, 1.45), (0.0, 1.0)),
        (0.0, (0.0, -1.45), (0.0, -1.0)),
        (math.pi * 0.5, (1.45, 0.0), (1.0, 0.0)),
        (math.pi * 0.5, (-1.45, 0.0), (-1.0, 0.0)),
    ):
        body.box("fleet_paint", (1.88, 0.05, 1.66), loc=g(px, 0.0, pz), rot=(0, 0, side_rot), color=PETROL_DARK)
        for off in (-0.82, 0.82):
            bx = px + (off if side_rot == 0.0 else 0.0)
            bz = pz + (off if side_rot != 0.0 else 0.0)
            body.box("fleet_paint", (0.09, 0.07, 1.98), loc=g(bx, 0.0, bz), rot=(0, 0, side_rot), color=CHAR)
            body.box("fleet_paint", (0.12, 0.09, 0.10), loc=g(bx + nx * 0.015, 0.0, bz + nz * 0.015),
                     rot=(0, 0, side_rot), color=WORN)

    # Front (+Z Godot) riveted oxide hatch plaque, heavy safe-door vertical lock bar, hinge knuckles & bone handle
    body.box("fleet_paint", (0.82, 0.06, 0.54), loc=g(-0.46, -0.02, 1.48), color=OXIDE)
    body.box("fleet_paint", (0.88, 0.04, 0.60), loc=g(-0.46, -0.02, 1.465), color=CHAR)
    for ox in (-0.80, -0.12):
        for oy in (-0.22, 0.18):
            body.box("fleet_paint", (0.06, 0.05, 0.06), loc=g(ox, oy, 1.515), color=BRASS)
    body.box("fleet_paint", (0.16, 0.11, 1.26), loc=g(0.57, 0.12, 1.50), color=CHAR)
    body.box("fleet_paint", (0.48, 0.14, 0.16), loc=g(0.57, 0.16, 1.56), color=BONE)
    for hy in (-0.34, 0.58):
        body.box("fleet_paint", (0.26, 0.14, 0.15), loc=g(0.57, hy, 1.50), color=SLATE)
    # Rear (-Z Godot) bolted inspection plate & oxide latch
    body.box("fleet_paint", (0.76, 0.06, 0.48), loc=g(0.0, 0.0, -1.48), color=IRON)
    body.box("fleet_paint", (0.28, 0.10, 0.14), loc=g(0.0, 0.0, -1.52), color=OXIDE)

    # Top beacon lamp mast: balanced stout post, bolted oxide base flange, gallery plate, guard struts & petrol hood
    body.cyl("fleet_paint", 0.36, 0.28, 0.20, segs=10, loc=g(0, 1.38, 0), color=OXIDE)
    body.cyl("fleet_paint", 0.41, 0.41, 0.07, segs=10, loc=g(0, 1.30, 0), color=CHAR)
    body.cyl("fleet_paint", 0.20, 0.17, 1.32, segs=8, loc=g(0, 1.98, 0), color=CHAR)
    body.cyl("fleet_paint", 0.26, 0.26, 0.09, segs=8, loc=g(0, 1.92, 0), color=SLATE)
    body.cyl("fleet_paint", 0.68, 0.66, 0.10, segs=12, loc=g(0, 2.58, 0), color=CHAR)
    body.cyl("fleet_paint", 0.56, 0.62, 0.08, segs=12, loc=g(0, 2.66, 0), color=IRON)
    for k in range(4):
        a = math.radians(45 + 90 * k)
        rx, rz = 0.60 * math.cos(a), 0.60 * math.sin(a)
        body.rod("fleet_paint", g(rx, 2.64, rz), g(rx * 0.94, 3.60, rz * 0.94), 0.036, segs=4, color=CHAR)
    body.cyl("fleet_paint", 0.72, 0.42, 0.16, segs=12, loc=g(0, 3.64, 0), color=PETROL)
    body.cyl("fleet_paint", 0.42, 0.14, 0.09, segs=12, loc=g(0, 3.75, 0), color=PETROL_CAP)
    body.cyl("fleet_paint", 0.12, 0.04, 0.10, segs=8, loc=g(0, 3.83, 0), color=BRASS)

    bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
    body_obj = body.to_object(parent=root)

    # VaultPlating: two watertight octagonal armored steel strap belts + 8 flush mitered corner clasps.
    # Every face is strictly a quad mapped to one rim-atlas cell ((0,0),(1/3,0),(1/3,0.5),(0,0.5)) per asset test!
    plate = Part("VaultPlating")
    plate.bevel = 0
    plate.subsurf = 0
    belt_outer = chamfer_octagon(1.58, 0.22)
    belt_inner = chamfer_octagon(1.43, 0.19)
    for y in (-0.6, 0.6):
        closed_quad_belt(plate, "part_state", belt_outer, belt_inner, y, 0.36)
        for sx in (-1, 1):
            for sz in (-1, 1):
                plate.box("part_state", (0.17, 0.17, 0.40), loc=g(sx * 1.46, y, sz * 1.46),
                          rot=(0, 0, math.pi * 0.25))
    uv = plate.bm.loops.layers.uv.new("UVMap")
    for face in plate.bm.faces:
        for loop, point in zip(face.loops, ((0, 0), (1 / 3, 0), (1 / 3, 0.5), (0, 0.5))):
            loop[uv].uv = point
    bmesh.ops.recalc_face_normals(plate.bm, faces=plate.bm.faces[:])
    plate_obj = plate.to_object(parent=root)

    # VaultLamp: smooth glowing amber lantern globe seated cleanly between gallery & hood
    lamp = Part("VaultLamp")
    lamp.bevel = 0
    lamp.subsurf = 0
    lamp.uv("working_tool", 0.54, u=10, v=6, loc=g(0, 3.11, 0))
    bmesh.ops.recalc_face_normals(lamp.bm, faces=lamp.bm.faces[:])
    lamp_obj = lamp.to_object(parent=root)

    tris = common.tri_total(root)
    verts = sum(len(o.data.vertices) for o in (body_obj, plate_obj, lamp_obj))
    print("VAULT TRIS", tris, "VERTS", verts, "DRAWS", 3)
    if tris > 3600:
        raise SystemExit(f"vault exceeds enemy triangle budget: {tris}")
    return root


if __name__ == "__main__":
    root = build()
    path = common.args()["out"] or os.path.join(common.MODELS, "world_one", "enemy_vault.glb")
    common.export(root, path)
