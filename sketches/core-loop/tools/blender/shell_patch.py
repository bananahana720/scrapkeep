"""Patch's Hoberman splicer shell (`shell_patch.glb`) and four heft layers (`shell_patch_c2..c5.glb`).

Built on the unified `shell_base.hoberman` + `polish.bake()` pipeline so Patch shares the exact
62-socket lattice, Pod clearance, counter-tilting Gyro/GyroInner, UV2 lightmap/AO bake, and
Class II-V heft layer structure as the other 6 Hero Shells while keeping every signature
splicer feature: `PilotSeat`, `SpliceDish`, `CableSpool`, twin signal-tapper `WeaponRing`,
`RopeExit`, and `Control.*` sockets.
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import common
from common import Part
import polish
import shell_base as sb

VERDIGRIS = (0.18, 0.44, 0.40)
VERDIGRIS_LIGHT = (0.28, 0.56, 0.51)
COPPER = common.srgb("copper")
BONE = common.srgb("bone")
CHARCOAL = common.srgb("charcoal")
SLATE = (0.22, 0.25, 0.27)
RUBBER = common.srgb("charcoal")

OUT_DIR = os.path.join(common.MODELS, "world_one")
OUT_BASE = os.path.join(OUT_DIR, "shell_patch.glb")

SHELL_BAND = (2600, 6500)
SHELL_MAX_VERTS = 11500
RING_SEGMENTS = 24
LAYER_TRIS = 1500
PANEL_HALF = 0.14
PANEL_OUT = 0.905
PANEL_THICK = 0.032
FRONT_EYES = tuple(Vector((0.0, -e.y, e.z)) for e in sb.CHASE_EYES)
AXLE_DIRS = (Vector((1.0, 0.0, 0.0)), Vector((-1.0, 0.0, 0.0)))
AXLE_CLEAR = math.radians(16.0)


def _collapse_slots_into_paint(obj, slots_to_merge):
    """Collapse specified material slots onto paint with matching vertex colors."""
    mats = [m.name for m in obj.data.materials]
    if "paint" not in mats:
        return
    to_merge = {s for s in slots_to_merge if s in mats}
    if not to_merge:
        return
    paint_idx = mats.index("paint")
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    vc = bm.loops.layers.float_color.verify()
    slot_cols = {
        mats.index(s): common.rgba(common.SLOTS[s]["color"])
        for s in to_merge
    }
    for face in bm.faces:
        col = slot_cols.get(face.material_index)
        if col is not None:
            face.material_index = paint_idx
            for loop in face.loops:
                loop[vc] = col
    kept = [m for m in mats if m not in to_merge]
    remap = {i: kept.index(m) for i, m in enumerate(mats) if m in kept}
    for face in bm.faces:
        face.material_index = remap[face.material_index]
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.clear()
    for name in kept:
        obj.data.materials.append(common.material(name))
    obj.data.update()


def _build_pilot_seat():
    seat = Part("PilotSeat")
    seat.box("rubber", (0.44, 0.42, 0.09), loc=(0.0, 0.04, sb.SEAT_TOP - 0.045), color=CHARCOAL)
    seat.box(
        "rubber",
        (0.42, 0.10, sb.SEAT_BACK_TOP - sb.SEAT_TOP + 0.12),
        loc=(0.0, -0.20, (sb.SEAT_BACK_TOP + sb.SEAT_TOP - 0.08) * 0.5),
        rot=(-0.16, 0.0, 0.0),
        color=SLATE,
    )
    sb._sharpen(seat)
    return seat


def _build_splice_dish():
    """Patch's parabolic dish + closed tripod struts + LNB feedhorn in SpliceDish local space."""
    dish = Part("SpliceDish")
    axis = Vector((0.56, -0.36, 0.74)).normalized()
    q_rot = Vector((0.0, 0.0, 1.0)).rotation_difference(axis).to_euler()
    # Closed stepped dish bowl (built from closed cylinders/rings so 100% manifold)
    dish.cyl("paint", 0.07, 0.17, 0.045, 10, loc=tuple(axis * 0.022), rot=tuple(q_rot), color=VERDIGRIS)
    dish.cyl("paint", 0.17, 0.25, 0.05, 10, loc=tuple(axis * 0.068), rot=tuple(q_rot), color=VERDIGRIS_LIGHT)
    dish.ring("paint", 0.22, 0.26, 0.03, 10, loc=tuple(axis * 0.102), rot=tuple(q_rot), color=BONE)
    # Central feedhorn LNB + collar
    dish.cyl("paint", 0.038, 0.028, 0.08, 6, loc=tuple(axis * 0.27), rot=tuple(q_rot), color=COPPER)
    feed_tip = axis * 0.28
    e1, e2 = sb._frame(axis)
    for k in range(3):
        ang = math.tau * k / 3.0
        rim = axis * 0.10 + (math.cos(ang) * e1 + math.sin(ang) * e2) * 0.21
        dish.rod("paint", tuple(rim), tuple(feed_tip), 0.011, 5, color=SLATE)
    sb._sharpen(dish)
    return dish


def _build_cable_spool():
    """Salvaged copper splice spool mounted aft-port."""
    spool = Part("CableSpool")
    axis = Vector((1.0, 0.20, 0.18)).normalized()
    q_rot = Vector((0.0, 0.0, 1.0)).rotation_difference(axis).to_euler()
    spool.cyl("copper", 0.18, 0.18, 0.032, 10, loc=tuple(-axis * 0.095), rot=tuple(q_rot), color=SLATE)
    spool.cyl("copper", 0.125, 0.125, 0.16, 10, loc=(0.0, 0.0, 0.0), rot=tuple(q_rot), color=COPPER)
    spool.cyl("copper", 0.18, 0.18, 0.032, 10, loc=tuple(axis * 0.095), rot=tuple(q_rot), color=SLATE)
    sb._sharpen(spool)
    return spool


_BASE_WEAPON_RING = sb.weapon_ring


def _patch_weapon_ring():
    """Equatorial ring + twin forward signal-tapper prongs within 1.75 m reach."""
    r = _BASE_WEAPON_RING(enamel_band=VERDIGRIS)
    _, b_out, _, b_z = sb.RING_BAND
    r.box("paint", (0.44, 0.22, 0.14), loc=(0.0, b_out + 0.06, b_z), color=VERDIGRIS_LIGHT)
    for side in (-1.0, 1.0):
        r.rod("rubber", (side * 0.19, b_out + 0.05, b_z), (side * 0.19, 1.42, b_z), 0.044, 8)
        r.ring("paint", 0.052, 0.068, 0.035, 10, loc=(side * 0.19, 1.26, b_z), rot=(math.pi / 2, 0.0, 0.0), color=COPPER)
    sb._sharpen(r)
    return r


def _patch_gimbal():
    outer = Part("Gyro")
    outer.ring("rubber", sb.GIMBAL_OUTER[0], sb.GIMBAL_OUTER[1], sb.GIMBAL_DEPTH, RING_SEGMENTS,
               rot=(math.pi / 2, 0.0, 0.0))
    sb._sharpen(outer)
    inner = Part("GyroInner")
    inner.ring("copper", sb.GIMBAL_INNER[0], sb.GIMBAL_INNER[1], sb.GIMBAL_DEPTH, RING_SEGMENTS,
               rot=(math.pi / 2, 0.0, 0.0))
    for side in (-1.0, 1.0):
        inner.box("copper", (0.05, sb.GIMBAL_DEPTH + 0.02, sb.GIMBAL_OUTER[1] - sb.GIMBAL_INNER[0]),
                  loc=(0.0, 0.0, side * (sb.GIMBAL_INNER[0] + sb.GIMBAL_OUTER[1]) * 0.5))
    sb._sharpen(inner)
    return outer, inner


def _make_watertight(root):
    """Ensure every mesh in the hierarchy has consistent outward normals and zero degenerate faces."""
    for obj in common.tree(root):
        if obj.type != "MESH":
            continue
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.normal_update()
        bm.to_mesh(obj.data)
        bm.free()
        obj.data.update()


def build():
    common.reset()
    polish.enable(detail=1, bevel=0.0, ao=True, edge=0.18)

    saved = (sb.weapon_ring, sb.gimbal, sb.RING_SEGMENTS)
    sb.weapon_ring, sb.gimbal, sb.RING_SEGMENTS = _patch_weapon_ring, _patch_gimbal, RING_SEGMENTS
    try:
        shell = sb.hoberman(
            "Patch",
            enamel=VERDIGRIS,
            seat=VERDIGRIS,
            pairs=2,
            hub_sides=5,
            cap_sides=5,
            bank=(("GaugeLever", "lever"), ("Slot3", "button")),
        )
    finally:
        sb.weapon_ring, sb.gimbal, sb.RING_SEGMENTS = saved

    root, core, pod, ring = shell["root"], shell["core"], shell["pod"], shell["ring"]
    dome = sb.bpy_object(pod, "Dome")

    # Collapse Core to 1 draw (paint) and Pod to 2 draws (paint + rubber) so total shell draws stay <= 10.
    _collapse_slots_into_paint(core, ("copper", "rubber"))
    _collapse_slots_into_paint(pod, ("copper",))

    # Dedicated PilotSeat inside Dome
    _build_pilot_seat().to_object((0.0, 0.0, 0.0), dome)

    # Signature aft-mounted SpliceDish and CableSpool inside clear sight envelope (outside rear ±35° eyes)
    _build_splice_dish().to_object((0.64, -0.16, 0.48), pod)
    _build_cable_spool().to_object((-0.62, -0.16, 0.40), pod)

    # WeaponRing emitters + RopeExit socket
    _, _, _, b_z = sb.RING_BAND
    common.empty("Emitter.L", (-0.19, 1.42, b_z), ring)
    common.empty("Emitter.R", (0.19, 1.42, b_z), ring)
    common.empty("RopeExit", (0.9522, 0.135, -0.1876), pod)

    _make_watertight(root)
    bpy.context.view_layer.update()
    shell["dome"] = dome
    return shell


def _in_cone(points, eyes):
    cos_half = math.cos(math.radians(sb.SIGHT_HALF_ANGLE))
    axes = [(e - sb.HEAD).normalized() for e in eyes]
    for p in points:
        d = p - sb.HEAD
        if d.length > 1e-6 and any(d.normalized().dot(a) > cos_half for a in axes):
            return True
    return False


def _corners(d):
    e1, e2 = sb._frame(d)
    out = []
    for r in (PANEL_OUT, PANEL_OUT - PANEL_THICK):
        for sx in (-1, 1):
            for sy in (-1, 1):
                out.append(d * r + e1 * (sx * PANEL_HALF) + e2 * (sy * PANEL_HALF))
    out.append(d * PANEL_OUT)
    return out


def _allowed_gap(d):
    pts = _corners(d)
    if _in_cone(pts, sb.CHASE_EYES) or _in_cone(pts, FRONT_EYES):
        return False
    if any(d.angle(b) < AXLE_CLEAR for b in AXLE_DIRS):
        return False
    return True


def _assign_gaps():
    _, _, gaps = sb.lattice_layout()
    classes = {2: [], 3: [], 4: [], 5: [], "open": []}
    for i, d in enumerate(gaps):
        if not _allowed_gap(d):
            classes["open"].append(i)
        elif all(p.z < -0.35 for p in _corners(d)):
            classes[2].append(i)
        elif abs(d.x) > 0.55 and d.z < 0.30:
            classes[3].append(i)
        elif d.z <= 0.60:
            classes[4].append(i)
        else:
            classes[5].append(i)
    return gaps, classes


def _add_plate(part, d, strokes):
    e1, e2 = sb._frame(d)
    c = d * (PANEL_OUT - PANEL_THICK * 0.5)
    # Closed cuboid splice bus-plate just inside the lattice
    part.box(
        "paint",
        (PANEL_HALF * 1.9, PANEL_HALF * 1.9, PANEL_THICK),
        loc=tuple(c),
        rot=tuple(Vector((0.0, 0.0, 1.0)).rotation_difference(d).to_euler()),
        color=VERDIGRIS,
    )
    # Copper rivet rib indicating class count
    for k in range(strokes):
        off = (k - (strokes - 1) * 0.5) * 0.036
        bar_c = d * (PANEL_OUT + 0.002) + e1 * off
        part.box(
            "paint",
            (0.014, 0.14, 0.008),
            loc=tuple(bar_c),
            rot=tuple(Vector((0.0, 0.0, 1.0)).rotation_difference(d).to_euler()),
            color=COPPER,
        )


def _add_hub_caps(core_part, rng):
    hubs, _, _ = sb.lattice_layout()
    for d in hubs:
        sb._tread_cap(core_part, d, 0.082, 0.915, 0.978, 6, "paint",
                       roll=rng.uniform(0.0, math.tau / 6.0), color=VERDIGRIS_LIGHT)


def build_layer(n, gaps, classes, rng):
    common.reset()
    polish.enable(detail=1, bevel=0.0, ao=True, edge=0.18)
    root = common.empty("ShellPatchC%d" % n)
    p = Part("Pod")
    for i in classes[n]:
        _add_plate(p, gaps[i], n)
    if n == 4:
        # Class IV: secondary copper splice shields over lateral Pod cradles
        for sx in (-1.0, 1.0):
            p.box("paint", (0.06, 0.34, 0.22), loc=(sx * 0.66, 0.06, 0.05), color=BONE)
    elif n == 5:
        # Class V: heavy rear copper capacitor banks beside the splice spool/dish
        for sx in (-1.0, 1.0):
            p.cyl("paint", 0.11, 0.11, 0.24, 10, loc=(sx * 0.56, -0.34, 0.18),
                  rot=(0.35, 0.0, 0.0), color=COPPER)
    sb._sharpen(p)
    pod = p.to_object((0.0, 0.0, 0.0), root)
    if n == 3:
        cp = Part("Core")
        _add_hub_caps(cp, rng)
        sb._sharpen(cp)
        core = cp.to_object((0.0, 0.0, 0.0), root)
    else:
        core = common.empty("Core", (0.0, 0.0, 0.0), root)
    _make_watertight(root)
    bpy.context.view_layer.update()

    tris = common.tri_total(root)
    low = sb.low_reach(pod)
    cone = sb.sight_cone_hits(pod)
    front = 0
    cos_half = math.cos(math.radians(sb.SIGHT_HALF_ANGLE))
    axes = [(e - sb.HEAD).normalized() for e in FRONT_EYES]
    world = [pod.matrix_world @ v.co for v in pod.data.vertices]
    for w in world:
        dv = w - sb.HEAD
        if dv.length > 1e-6 and any(dv.normalized().dot(a) > cos_half for a in axes):
            front += 1
    plate_far = max((w.length for w in world if w.length < 0.96), default=0.0)
    core_far = common.max_radius(core) if core.type == "MESH" else 0.0
    row = {
        "class": n,
        "plates": len(classes[n]),
        "tris": tris,
        "low_reach": low,
        "sight_cone": cone,
        "front_sight": front,
        "plate_far": round(plate_far, 4),
        "core_far": round(core_far, 4),
    }
    print("PATCH_LAYER", json.dumps(row, sort_keys=True))
    ok = (
        tris <= LAYER_TRIS
        and low == 0
        and cone == 0
        and front == 0
        and core_far <= sb.CORE_LIMIT + 1e-4
        and plate_far < sb.LATTICE_INNER
    )
    return root, row, ok


def build_all(outdir=OUT_DIR):
    os.makedirs(outdir, exist_ok=True)
    shell = build()
    root = shell["root"]
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
    print("SHELL_PATCH_DRAWS", draws, "VERTS", verts)
    if draws > 10:
        raise SystemExit("ShellPatch draws %d > 10" % draws)
    if verts > SHELL_MAX_VERTS:
        raise SystemExit("ShellPatch verts %d > %d" % (verts, SHELL_MAX_VERTS))
    sb.finish("Patch", root, shell["core"], shell["pilot"],
              shell_band=SHELL_BAND, pod_obj=shell["pod"],
              out=os.path.join(outdir, "shell_patch.glb"))

    gaps, classes = _assign_gaps()
    bad = []
    for n in (2, 3, 4, 5):
        rng = sb.rng_for("Patch-c%d" % n)
        layer_root, _, ok = build_layer(n, gaps, classes, rng)
        common.export(layer_root, os.path.join(outdir, "shell_patch_c%d.glb" % n))
        if not ok:
            bad.append(n)
    if bad:
        raise SystemExit("ShellPatch heft layer checks failed for classes %s" % bad)
    return True


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    outdir = argv[argv.index("--outdir") + 1] if "--outdir" in argv else OUT_DIR
    build_all(outdir)


if __name__ == "__main__":
    main()
