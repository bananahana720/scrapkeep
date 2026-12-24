"""Build mn_ramp.glb — The Mind's folding bascule-bridge ramp with visible quadrant gear drive.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 --python \
    sketches/core-loop/tools/blender/bosses/mn_ramp.py
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mind_parts_common as C

# Exact measured slat chain (Blender +Y = Godot -Z, hinge axis X, +rx lifts +Y toward +Z).
# Cumulative stations: (0,0), (2.005, 0.250), (4.010, 0.909), (6.006, 1.810), (8.004, 2.801)
SLATS = [
    (2.02, math.radians(7.1)),    # abs 7.1 deg -> y=2.005, z=0.250
    (2.11, math.radians(11.1)),   # abs 18.2 deg -> y=4.010, z=0.909
    (2.19, math.radians(6.1)),    # abs 24.3 deg -> y=6.006, z=1.810
    (2.23, math.radians(2.1)),    # abs 26.4 deg -> y=8.004, z=2.801
]
TOP_W = 6.4


def build_ramp_armature():
    """Rig with exact moving-node bone names so all 4 ramps batch to 4 draws each (22 -> 4)!"""
    arm_data = bpy.data.armatures.new("RampRig")
    arm_obj = bpy.data.objects.new("RampRig", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(name, head, tail, parent_name=None):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent_name:
            b.parent = eb[parent_name]
        return b

    add_bone("Frame", (0.0, 0.0, 0.0), (0.0, 0.0, 0.5))
    add_bone("Pit", (0.0, 4.275, -1.58), (0.0, 4.275, -1.08))

    # Build slat bone chain in REST = OPEN pose matching SLATS exact angles & stations!
    cur_pos = Vector((0.0, 0.0, 0.0))
    cum_ang = 0.0
    prev_name = None
    slat_world = []
    for idx, (length, rel_ang) in enumerate(SLATS):
        cum_ang += rel_ang
        dy = math.cos(cum_ang) * length
        dz = math.sin(cum_ang) * length
        tail = cur_pos + Vector((0.0, dy, dz))
        bname = f"Slat_{idx + 1}"
        # Keep local bone axes aligned cleanly so X-rotation pitches the slat!
        b = add_bone(bname, cur_pos, cur_pos + Vector((0.0, 0.5 * math.cos(cum_ang), 0.5 * math.sin(cum_ang))), prev_name)
        b.align_roll(Vector((0.0, -math.sin(cum_ang), math.cos(cum_ang))))
        slat_world.append((bname, cur_pos.copy(), cum_ang))
        cur_pos = tail
        prev_name = bname

    # Drive bones aligned to world axes so X rotation = pitch around world X!
    for side_name, sgn in (("L", -1.0), ("R", 1.0)):
        b = add_bone(f"Wheel_{side_name}", (sgn * 2.2, 5.95, -0.96), (sgn * 2.2, 6.45, -0.96))
        b.align_roll(Vector((0.0, 0.0, 1.0)))
    br = add_bone("Rod", (0.0, 5.95, -0.96), (0.0, 5.45, -0.96))
    br.align_roll(Vector((0.0, 0.0, 1.0)))
    bc = add_bone("Counterweight", (0.0, 7.65, -1.15), (0.0, 8.15, -1.15))
    bc.align_roll(Vector((0.0, 0.0, 1.0)))

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj, slat_world


def _add_to_rig(name, bm, slot_name, arm_obj, bone_name, loc=(0, 0, 0), rot=(0, 0, 0)):
    obj = C.make_obj(name, bm, slot_name, parent=arm_obj, loc=loc, rot=rot)
    vg = obj.vertex_groups.new(name=bone_name)
    vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    return obj


def _join_group(name, objs, arm_obj):
    if len(objs) == 1:
        objs[0].name = name
        return objs[0]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    j = bpy.context.view_layer.objects.active
    j.name = name
    j.data.name = name + "_mesh"
    j.parent = arm_obj
    return j


def build_ramp_meshes(arm_obj, slat_world):
    from mathutils import Euler, Matrix
    iron_objs = []
    oiled_objs = []
    brass_objs = []
    guide_objs = []

    # Pit (mn_oiled_iron)
    bm_pit = bmesh.new()
    C.add_box(bm_pit, (0, 4.275, -1.58), (6.9, 8.65, 0.14))
    C.add_box(bm_pit, (-3.42, 4.275, -0.82), (0.18, 8.65, 1.56))
    C.add_box(bm_pit, (3.42, 4.275, -0.82), (0.18, 8.65, 1.56))
    C.add_box(bm_pit, (0, -0.05, -0.82), (6.9, 0.18, 1.56))
    C.add_box(bm_pit, (0, 8.55, -0.82), (6.9, 0.18, 1.56))
    for py in (2.0, 4.2, 6.4):
        C.add_box(bm_pit, (0, py, -1.42), (6.6, 0.24, 0.20))
    oiled_objs.append(_add_to_rig("Pit", bm_pit, "mn_oiled_iron", arm_obj, "Pit"))

    # Frame (mn_iron)
    bm_frame = bmesh.new()
    C.add_box(bm_frame, (0, -0.14, -0.09), (7.1, 0.28, 0.20))
    C.add_box(bm_frame, (0, 8.68, -0.09), (7.1, 0.28, 0.20))
    for sgn in (-1.0, 1.0):
        C.add_box(bm_frame, (sgn * 3.44, 4.27, -0.09), (0.28, 8.85, 0.20))
        C.add_box(bm_frame, (sgn * 2.55, 5.95, -1.16), (0.42, 0.90, 0.72), bevel=0.04)
        C.add_cyl(bm_frame, (sgn * 2.55, 5.95, -0.96), 0.26, 0.26, 0.48, 14, rot_euler=(0, math.pi * 0.5, 0))
    for hx in (-2.4, -0.8, 0.8, 2.4):
        C.add_cyl(bm_frame, (hx, 0.0, -0.04), 0.09, 0.09, 0.42, 10, rot_euler=(0, math.pi * 0.5, 0))
    C.add_cyl(bm_frame, (0.0, 5.95, -0.96), 0.14, 0.14, 5.5, 12, rot_euler=(0, math.pi * 0.5, 0))
    iron_objs.append(_add_to_rig("Frame", bm_frame, "mn_iron", arm_obj, "Frame"))

    # 4 Slats with flared cheeks & brass chevrons, placed in exact world OPEN rest pose!
    cum_z = 0.0
    for idx, (length, rel_ang) in enumerate(SLATS):
        bname, origin, abs_ang = slat_world[idx]
        xform = Matrix.Translation(origin) @ Euler((abs_ang, 0.0, 0.0)).to_matrix().to_4x4()
        bm = bmesh.new()
        C.add_box(bm, (0.0, length * 0.5, -0.09), (TOP_W, length - 0.02, 0.18), bevel=0.02)
        for rx in (-2.4, -0.8, 0.8, 2.4):
            C.add_box(bm, (rx, length * 0.5, -0.26), (0.18, length - 0.16, 0.20))
        for hx in (-2.1, -0.7, 0.7, 2.1):
            C.add_cyl(bm, (hx, 0.02, -0.06), 0.075, 0.075, 0.34, 8, rot_euler=(0, math.pi * 0.5, 0))
        for sgn in (-1.0, 1.0):
            C.add_rivet_row(bm, (sgn * 2.95, 0.22, 0.0), (sgn * 2.95, length - 0.22, 0.0), (0, 0, 1), 3, radius=0.036, height=0.022)
        h_start = cum_z
        h_end = cum_z + length * math.sin(abs_ang)
        cum_z = h_end
        for sgn in (-1.0, 1.0):
            y0, y1 = 0.02, length - 0.02
            p00 = Vector((sgn * TOP_W * 0.5, y0, -0.02))
            p01 = Vector((sgn * TOP_W * 0.5, y1, -0.02))
            p10 = Vector((sgn * (TOP_W * 0.5 + max(0.18, h_start)), y0, -max(0.18, h_start) - 0.02))
            p11 = Vector((sgn * (TOP_W * 0.5 + max(0.18, h_end)), y1, -max(0.18, h_end) - 0.02))
            thick = Vector((-sgn * 0.12, 0, -0.08))
            v = [bm.verts.new(p) for p in (p00, p01, p11, p10, p00 + thick, p01 + thick, p11 + thick, p10 + thick)]
            for q in ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
                bm.faces.new([v[i] for i in q])
            C.add_rivet_row(bm, p00.lerp(p10, 0.22), p01.lerp(p11, 0.22), (sgn * 0.7, 0, 0.7), 3, radius=0.032, height=0.024)
        bmesh.ops.transform(bm, matrix=xform, verts=bm.verts)
        iron_objs.append(_add_to_rig(f"Slat_{idx + 1}", bm, "mn_iron", arm_obj, bname))

        bm_g = bmesh.new()
        ym = length * 0.52
        for sgn in (-1.0, 1.0):
            pts = [(0.0, ym + 0.42, 0.004), (sgn * 1.95, ym - 0.34, 0.004), (sgn * 1.95, ym - 0.74, 0.004), (0.0, ym + 0.02, 0.004)]
            top = [bm_g.verts.new((x, y, z + 0.024)) for x, y, z in pts]
            bot = [bm_g.verts.new((x, y, z)) for x, y, z in pts]
            bm_g.faces.new(top if sgn > 0 else list(reversed(top)))
            bm_g.faces.new(list(reversed(bot)) if sgn > 0 else bot)
            for i in range(4):
                j = (i + 1) % 4
                bm_g.faces.new((bot[i], bot[j], top[j], top[i]))
        bmesh.ops.transform(bm_g, matrix=xform, verts=bm_g.verts)
        guide_objs.append(_add_to_rig(f"Guide_{idx + 1}", bm_g, "mn_guide", arm_obj, bname))

    # Two toothed quarter wheels (mn_brass)
    for side_name, sgn in (("L", -1.0), ("R", 1.0)):
        bm_w = bmesh.new()
        C.add_toothed_arc(bm_w, (0, 0, 0), 0.92, 1.22, 0.24, math.radians(-10), math.radians(100), 11, tooth_h=0.12, axis="X")
        C.add_cyl(bm_w, (0, 0, 0), 0.30, 0.30, 0.34, 14, rot_euler=(0, math.pi * 0.5, 0))
        for sp_deg in (0, 45, 90):
            sa = math.radians(sp_deg)
            C.add_box(bm_w, (0, math.cos(sa) * 0.54, math.sin(sa) * 0.54), (0.18, 0.88, 0.16), rot_euler=(sa, 0, 0))
        C.add_cyl(bm_w, (0, 0, 0), 0.18, 0.18, 0.42, 12, rot_euler=(0, math.pi * 0.5, 0))
        bmesh.ops.transform(bm_w, matrix=Matrix.Translation((sgn * 2.2, 5.95, -0.96)), verts=bm_w.verts)
        brass_objs.append(_add_to_rig(f"Wheel_{side_name}", bm_w, "mn_brass", arm_obj, f"Wheel_{side_name}"))

    # Twin push rod spanning solidly from main shaft (5.95, -0.96) up into Slat_3 underside (~4.85, +1.05)!
    bm_r = bmesh.new()
    rod_dy, rod_dz = -1.10, 2.02
    rod_len = math.hypot(rod_dy, rod_dz)
    rod_pitch = math.atan2(-rod_dy, rod_dz) # tilt top toward -Y
    for sgn in (-1.0, 1.0):
        C.add_cyl(bm_r, (sgn * 1.65, rod_dy * 0.5, rod_dz * 0.5), 0.085, 0.085, rod_len + 0.14, 10,
                  rot_euler=(rod_pitch, 0.0, 0.0))
        C.add_box(bm_r, (sgn * 1.65, 0.0, 0.0), (0.24, 0.28, 0.28), bevel=0.02)
        C.add_box(bm_r, (sgn * 1.65, rod_dy, rod_dz), (0.24, 0.26, 0.26), bevel=0.02)
    bmesh.ops.transform(bm_r, matrix=Matrix.Translation((0.0, 5.95, -0.96)), verts=bm_r.verts)
    oiled_objs.append(_add_to_rig("Rod", bm_r, "mn_oiled_iron", arm_obj, "Rod"))

    # Counterweight (mn_iron)
    bm_cw = bmesh.new()
    C.add_box(bm_cw, (0.0, 0.0, 0.0), (4.8, 0.95, 0.62), bevel=0.05)
    for cx in (-1.8, -0.6, 0.6, 1.8):
        C.add_box(bm_cw, (cx, 0.0, 0.34), (0.22, 0.65, 0.14), bevel=0.02)
    bmesh.ops.transform(bm_cw, matrix=Matrix.Translation((0.0, 7.65, -1.15)), verts=bm_cw.verts)
    iron_objs.append(_add_to_rig("Counterweight", bm_cw, "mn_iron", arm_obj, "Counterweight"))

    _join_group("RampIron", iron_objs, arm_obj)
    _join_group("RampOiled", oiled_objs, arm_obj)
    _join_group("RampBrass", brass_objs, arm_obj)
    _join_group("RampGuide", guide_objs, arm_obj)


def build_animations(arm_obj):
    """Rest pose = OPEN (0 delta). Shut folds slats back to 0°!"""
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
    open_delta = [0.0, 0.0, 0.0, 0.0]
    shut_delta = [-a for _, a in SLATS]  # relative to open rest pose!

    def pose_at(frame, is_shut, eps=0.0):
        for i in range(4):
            pb = arm_obj.pose.bones[f"Slat_{i + 1}"]
            # Local bone Z points along the slat face normal; +X points right (hinge axis) or -X; check pitch sign:
            rx = (shut_delta[i] if is_shut else open_delta[i]) + eps
            pb.rotation_euler = (rx, 0.0, 0.0)
            pb.keyframe_insert(data_path="rotation_euler", frame=frame)
        for sn in ("Wheel_L", "Wheel_R"):
            pb = arm_obj.pose.bones[sn]
            pb.rotation_euler = (-1.20 if is_shut else 0.0, 0.0, 0.0)
            pb.keyframe_insert(data_path="rotation_euler", frame=frame)
        pb_r = arm_obj.pose.bones["Rod"]
        pb_r.location = (0.0, 0.0, 0.0)
        pb_r.rotation_euler = (-1.02 if is_shut else 0.0, 0.0, 0.0)
        pb_r.keyframe_insert(data_path="location", frame=frame)
        pb_r.keyframe_insert(data_path="rotation_euler", frame=frame)
        pb_cw = arm_obj.pose.bones["Counterweight"]
        pb_cw.location = (0.0, 0.0, 0.55 if is_shut else 0.0)
        pb_cw.keyframe_insert(data_path="location", frame=frame)

    for clip_name, f_end, closed_a, closed_b in (
        ("open", 15, False, False),
        ("shut", 15, True, True),
        ("rise", 48, True, False),
    ):
        act = bpy.data.actions.new(name=clip_name)
        arm_obj.animation_data.action = act
        pose_at(0, closed_a)
        if closed_a == closed_b:
            pose_at(f_end // 2, closed_a, eps=0.0005)
        pose_at(f_end, closed_b)
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = clip_name
        strip = track.strips.new(clip_name, 0, act)
        strip.name = clip_name
        arm_obj.animation_data.action = None


def main():
    C.clear_scene()
    arm_obj, slat_world = build_ramp_armature()
    build_ramp_meshes(arm_obj, slat_world)
    build_animations(arm_obj)
    total_tris = sum(len(o.data.polygons) for o in bpy.context.scene.objects if o.type == "MESH")
    print(f"mn_ramp stats: {total_tris} polys across {len(bpy.context.scene.objects)} objects (4 draws!)")
    C.export_glb("mn_ramp.glb", export_anims=True)


if __name__ == "__main__":
    main()
