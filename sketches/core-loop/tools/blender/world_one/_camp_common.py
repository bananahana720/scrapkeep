"""Shared helpers for World 1 enemy camp machine recipes (Blender).

Coordinate convention: Godot Y-up axes (+X right, +Y up, +Z front/outward),
mapped via g(x, y, z) = (x, -z, y) so glTF exports upright in Godot with ground at y = 0.

Contract for every camp_<enemy>.glb:
  - Base (1..2 draws: concrete / steel / timber) — never moves
  - Part_1 .. Part_N (4..6 parts, 1 draw each, pivot at OWN center of mass!)
  - Door (1 draw, pivot on hinge/top edge, opens toward +Z)
  - Lamp (1 draw, emissive material named `lamp`)
  - Empties: Mouth (at SPECS door pos), Smoke
  - Total budget: <= 16,000 tris, <= 10 draws (every surface counted!)

Contract for every camp_<enemy>_remains.glb:
  - <= prop budget (2,000 tris, 2 draws), height <= remains_height in SPECS.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import _ph_common as ph  # noqa: E402
from _ph_common import Part, cbox, gbox, gcyl, gbolt, gbeam, hn, mix3, mul3  # noqa: E402
import common  # noqa: E402

C_TIMBER = (0.94, 0.92, 0.88)
C_TIMBER_DK = (0.74, 0.72, 0.68)
C_SCORCH = (0.16, 0.14, 0.13)
C_LAMP = (0.85, 0.42, 0.09)
C_BRASS = (0.86, 0.68, 0.32)
C_OLD_PAINT = (0.48, 0.32, 0.22)     # rust brown: red is kept for what hurts
C_CABLE = (0.28, 0.28, 0.27)


def setup_camp_slots():
    ph.setup_slots()
    common.SLOTS["timber"] = {"vc": True, "rough": 0.88, "metal": 0.0}
    # Deep amber glass that keeps its warm colour in full Dam dawn sun without clipping white under ACES.
    common.SLOTS["lamp"] = {"color": "d96b18", "emit": 0.85, "rough": 0.22}
    common.SLOTS["scorch"] = {"vc": True, "rough": 0.96, "metal": 0.0}


def g(x, y, z):
    return ph.g(x, y, z)


def empty_g(name, at_g, parent=None):
    return common.empty(name, loc=g(*at_g), parent=parent)


def ring_g(p, slot, r_in, r_out, depth, segs=16, at=(0, 0, 0), rot=(0, 0, 0), color=None):
    return p.ring(slot, r_in, r_out, depth, segs=segs, loc=g(*at), rot=rot, color=color)


def center_of_mass_g(p):
    """Compute approximate center of mass of Part vertices in Godot coords."""
    if not p.bm.verts:
        return (0.0, 0.0, 0.0)
    acc = Vector((0.0, 0.0, 0.0))
    for v in p.bm.verts:
        acc += v.co
    acc /= float(len(p.bm.verts))
    # Convert Blender (x, -z, y) -> Godot (x, y, z)
    return (acc.x, acc.z, -acc.y)


def finish_part_com(p, parent=None, weather=True, tide=0.0):
    """Finish a flying breakaway Part_k with its node origin right at its own center of mass."""
    if weather:
        ph.paint_height_weather(p, tide=tide)
    com = center_of_mass_g(p)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*com), parent=parent)


def finish_pivot(p, pivot_g, parent=None, weather=True, tide=0.0):
    if weather:
        ph.paint_height_weather(p, tide=tide)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*pivot_g), parent=parent)


def merge_into(dst, src):
    """Merge geometry of src Part into dst Part (preserving slots & vertex colors)."""
    src.bm.verts.ensure_lookup_table()
    vmap = {v: dst.bm.verts.new(v.co) for v in src.bm.verts}
    for f in src.bm.faces:
        slot_name = src.slots[f.material_index]
        dst_idx = dst._slot(slot_name)
        nf = dst.bm.faces.new([vmap[v] for v in f.verts])
        nf.material_index = dst_idx
        for dloop, sloop in zip(nf.loops, f.loops):
            dloop[dst.col] = sloop[src.col]
    src.bm.free()


def add_lamp_cage_box(base, at_g, w, h, d):
    """Add an iron bulkhead hood/bezel and cross-wire cage on Base framing a recessed rectangular lamp lens."""
    cx, cy, cz = at_g
    # Deep flanged steel bezel collar around lens perimeter (sides + top hood + sill)
    cbox(base, "steel", (w + 0.18, 0.10, d + 0.18), (cx, cy + h * 0.5 + 0.04, cz + 0.06), ph.C_STEEL_DK, ch=0.015)
    cbox(base, "steel", (w + 0.16, 0.08, d + 0.12), (cx, cy - h * 0.5 - 0.03, cz + 0.03), ph.C_STEEL_DK, ch=0.012)
    for sx in (-1.0, 1.0):
        cbox(base, "steel", (0.09, h + 0.14, d + 0.12), (cx + sx * (w * 0.5 + 0.04), cy, cz + 0.03), ph.C_STEEL_DK, ch=0.012)
    # Protective vertical + horizontal iron cage bars in front of glass lens
    zf = cz + d * 0.5 + 0.055
    for bx in (-w * 0.28, 0.0, w * 0.28):
        gbeam(base, "steel", (cx + bx, cy - h * 0.5, zf), (cx + bx, cy + h * 0.5, zf), 0.04, ph.C_RUST_DK)
    gbeam(base, "steel", (cx - w * 0.5, cy, zf), (cx + w * 0.5, cy, zf), 0.04, ph.C_RUST_DK)


def add_lamp_cage_round(base, at_g, r, depth, rot=(math.pi / 2, 0.0, 0.0), facing_z=True):
    """Add an iron bezel ring and crossed wire guard bars framing a recessed round glass lens."""
    cx, cy, cz = at_g
    if facing_z:
        ring_g(base, "steel", r * 0.94, r * 1.18, depth + 0.10, segs=16, at=(cx, cy, cz + 0.04), rot=rot, color=ph.C_STEEL_DK)
        zf = cz + depth * 0.5 + 0.065
        for a in (0.0, math.pi * 0.5):
            dx, dy = math.cos(a) * r * 1.02, math.sin(a) * r * 1.02
            gbeam(base, "steel", (cx - dx, cy - dy, zf), (cx + dx, cy + dy, zf), 0.045, ph.C_RUST_DK)
        ring_g(base, "steel", r * 0.42, r * 0.50, 0.045, segs=12, at=(cx, cy, zf), rot=rot, color=ph.C_RUST_DK)
    else:
        # Vertical beacon cage (axis along Godot +Y, e.g. winch mast top)
        ring_g(base, "steel", r * 0.92, r * 1.18, 0.12, segs=12, at=(cx, cy - depth * 0.48, cz), color=ph.C_STEEL_DK)
        ring_g(base, "steel", r * 0.92, r * 1.14, 0.10, segs=12, at=(cx, cy + depth * 0.46, cz), color=ph.C_RUST_DK)
        for k in range(4):
            a = k * math.pi * 0.5 + math.pi * 0.25
            ox, oz = math.cos(a) * r * 1.04, math.sin(a) * r * 1.04
            gbeam(base, "steel", (cx + ox, cy - depth * 0.48, cz + oz), (cx + ox, cy + depth * 0.46, cz + oz), 0.045, ph.C_RUST_DK)


def make_lamp(parent, shape, at_g, size_args, name="Lamp"):
    p = Part(name)
    if shape == "cyl":
        r1, r2, h, segs, rot = size_args
        # Crowned convex lens depth (layered inner dome so light reads as thick glass, not flat paper!)
        p.cyl("lamp", r1, r2, h * 0.65, segs=segs, loc=g(*at_g), rot=rot)
        if abs(rot[0] - math.pi / 2) < 0.2:
            p.cyl("lamp", r1 * 0.78, r2 * 0.62, h * 0.45, segs=segs, loc=g(at_g[0], at_g[1], at_g[2] + h * 0.30), rot=rot)
        else:
            p.cyl("lamp", r1 * 0.85, r2 * 0.58, h * 0.45, segs=segs, loc=g(at_g[0], at_g[1] + h * 0.30, at_g[2]), rot=rot)
    elif shape == "box":
        sx, sy, sz, rot = size_args
        p.box("lamp", (sx, sz, sy), loc=g(*at_g), rot=rot)
        p.box("lamp", (sx * 0.82, sz * 0.75, sy * 0.78), loc=g(at_g[0], at_g[1], at_g[2] + sz * 0.38), rot=rot)
    elif shape == "ico":
        r, subdiv = size_args
        p.ico("lamp", r, subdiv=subdiv, loc=g(*at_g))
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*at_g), parent=parent)


def export_camp(root, name, is_remains=False, max_height=None):
    bpy.context.view_layer.update()
    tris = common.tri_total(root)
    verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    # Measure world height (Blender Z axis!)
    z_hi = -1e9
    for o in common.tree(root):
        if o.type != "MESH":
            continue
        for corner in o.bound_box:
            wc = o.matrix_world @ Vector(corner)
            z_hi = max(z_hi, wc.z)
    max_t = 2000 if is_remains else 16000
    max_d = 2 if is_remains else 10
    print(f"CAMP_BUDGET {name}: {tris} T / {verts} V / {draws} D / h={z_hi:.2f}m (cap {max_t} T / {max_d} D)")
    if tris > max_t or draws > max_d:
        raise SystemExit(f"{name} exceeded budget: {tris}>{max_t} or {draws}>{max_d}")
    if max_height is not None and z_hi > max_height + 0.02:
        raise SystemExit(f"{name} height {z_hi:.2f} exceeds remains_height {max_height:.2f}")
    dst = os.path.join(common.MODELS, "world_one", name + ".glb")
    common.export(root, dst)
    return dst
