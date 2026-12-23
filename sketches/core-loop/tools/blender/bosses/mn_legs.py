"""Build mn_legs.glb — The Mind's three walking-dragline legs folded as brackets around the body.

Contract (mind-parts-list.md):
  - Three legs, 120 deg apart; Hip_1 at Godot -Z (= Blender +Y).
  - Hip 3.4 up, 2.3 from center; foot 1.4 across; feet stay within 3.2 of center!
  - Nodes: Hip_n > Thigh_n > Shin_n > Foot_n (n=1..3).
  - Clips: folded (bracket along body to 5.6), unfold (1.2s), walk (loop), sit (1.5s).
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mind_parts_common as C

HIP_R = 2.28
HIP_Z = 3.40


def build_legs_rig():
    arm_data = bpy.data.armatures.new("LegRig")
    arm_obj = bpy.data.objects.new("LegRig", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    for idx in range(3):
        n = idx + 1
        ang = math.radians(idx * 120.0)
        rot_z = Euler((0.0, 0.0, ang)).to_matrix()
        hip_p = Vector((-math.sin(ang) * HIP_R, math.cos(ang) * HIP_R, HIP_Z))
        knee_p = hip_p + rot_z @ Vector((0.0, 0.72, -1.96))
        ankle_p = knee_p + rot_z @ Vector((0.0, -0.20, -1.26))
        for bname, h, t, pname in (
            (f"Hip_{n}", hip_p, hip_p + rot_z @ Vector((0.0, 0.45, 0.0)), None),
            (f"Thigh_{n}", hip_p, hip_p + rot_z @ Vector((0.0, 0.45, 0.0)), f"Hip_{n}"),
            (f"Shin_{n}", knee_p, knee_p + rot_z @ Vector((0.0, 0.45, 0.0)), f"Thigh_{n}"),
            (f"Foot_{n}", ankle_p, ankle_p + rot_z @ Vector((0.0, 0.45, 0.0)), f"Shin_{n}"),
        ):
            b = eb.new(bname)
            b.head = h
            b.tail = t
            b.align_roll(Vector((0.0, 0.0, 1.0)))
            if pname:
                b.parent = eb[pname]
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def _add_leg_mesh(name, bm, slot_name, arm_obj, bone_name, xform):
    bmesh.ops.transform(bm, matrix=xform, verts=bm.verts)
    obj = C.make_obj(name, bm, slot_name, parent=arm_obj)
    vg = obj.vertex_groups.new(name=bone_name)
    vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    return obj


def _join_leg_group(name, objs, arm_obj):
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


def build_legs(arm_obj):
    iron_objs, oiled_objs, brass_objs = [], [], []
    for idx in range(3):
        n = idx + 1
        ang = math.radians(idx * 120.0)
        rot_z = Euler((0.0, 0.0, ang)).to_matrix()
        hip_p = Vector((-math.sin(ang) * HIP_R, math.cos(ang) * HIP_R, HIP_Z))
        knee_p = hip_p + rot_z @ Vector((0.0, 0.72, -1.96))
        ankle_p = knee_p + rot_z @ Vector((0.0, -0.20, -1.26))
        xf_h = Matrix.Translation(hip_p) @ rot_z.to_4x4()
        xf_k = Matrix.Translation(knee_p) @ rot_z.to_4x4()
        xf_a = Matrix.Translation(ankle_p) @ rot_z.to_4x4()

        bm_h = bmesh.new()
        C.add_cyl(bm_h, (0, 0, 0), 0.68, 0.68, 0.72, 16, rot_euler=(0, math.pi * 0.5, 0))
        C.add_cyl(bm_h, (0, 0, 0), 0.42, 0.42, 0.86, 12, rot_euler=(0, math.pi * 0.5, 0))
        for sgn in (-1.0, 1.0):
            C.add_rivet_row(bm_h, (sgn * 0.37, -0.45, 0.45), (sgn * 0.37, 0.45, 0.45), (sgn, 0, 0), 4, radius=0.045, height=0.06)
            C.add_rivet_row(bm_h, (sgn * 0.37, -0.45, -0.45), (sgn * 0.37, 0.45, -0.45), (sgn, 0, 0), 4, radius=0.045, height=0.06)
        iron_objs.append(_add_leg_mesh(f"Hip_{n}", bm_h, "mn_iron", arm_obj, f"Hip_{n}", xf_h))

        bm_t = bmesh.new()
        C.add_box(bm_t, (0, 0.38, -1.02), (0.48, 0.62, 2.04), bevel=0.04, rot_euler=(0.32, 0, 0))
        for sgn in (-1.0, 1.0):
            C.add_box(bm_t, (sgn * 0.26, 0.38, -1.02), (0.08, 0.40, 1.92), bevel=0.015, rot_euler=(0.32, 0, 0))
        C.add_cyl(bm_t, (0, 0.72, -1.96), 0.34, 0.34, 0.66, 12, rot_euler=(0, math.pi * 0.5, 0))
        iron_objs.append(_add_leg_mesh(f"Thigh_{n}", bm_t, "mn_iron", arm_obj, f"Thigh_{n}", xf_h))

        bm_s = bmesh.new()
        C.add_box(bm_s, (0, -0.10, -0.66), (0.36, 0.44, 1.32), bevel=0.03, rot_euler=(-0.16, 0, 0))
        C.add_cyl(bm_s, (0, 0.0, -0.02), 0.22, 0.22, 0.76, 10, rot_euler=(0, math.pi * 0.5, 0))
        C.add_cyl(bm_s, (0, -0.20, -1.26), 0.20, 0.20, 0.58, 10, rot_euler=(0, math.pi * 0.5, 0))
        C.add_cyl(bm_s, (0, 0.22, -0.62), 0.09, 0.09, 1.15, 10, rot_euler=(-0.16, 0, 0))
        oiled_objs.append(_add_leg_mesh(f"Shin_{n}", bm_s, "mn_oiled_iron", arm_obj, f"Shin_{n}", xf_k))

        bm_f = bmesh.new()
        C.add_box(bm_f, (0, 0.0, -0.10), (1.05, 1.40, 0.18), bevel=0.04)
        C.add_box(bm_f, (0, 0.0, 0.04), (0.68, 0.86, 0.14), bevel=0.03)
        for ty in (-0.48, 0.0, 0.48):
            C.add_box(bm_f, (0, ty, -0.18), (0.98, 0.16, 0.06), bevel=0.01)
        brass_objs.append(_add_leg_mesh(f"Foot_{n}", bm_f, "mn_brass", arm_obj, f"Foot_{n}", xf_a))

    _join_leg_group("LegsIron", iron_objs, arm_obj)
    _join_leg_group("LegsOiled", oiled_objs, arm_obj)
    _join_leg_group("LegsBrass", brass_objs, arm_obj)


def make_clip(arm_obj, name, data):
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
    act = bpy.data.actions.new(name=name)
    arm_obj.animation_data.action = act
    for bname, kfs in data.items():
        pb = arm_obj.pose.bones[bname]
        for frame, rot in kfs:
            pb.rotation_euler = (math.radians(rot[0]), math.radians(rot[1]), math.radians(rot[2]))
            pb.keyframe_insert(data_path="rotation_euler", frame=frame)
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 0, act)
    strip.name = name
    arm_obj.animation_data.action = None


def build_animations(arm_obj):
    stand = (0.0, 0.0, 0.0)
    fold_t, fold_s, fold_f = (165.0, 0.0, 0.0), (15.0, 0.0, 0.0), (-90.0, 0.0, 0.0)
    sit_t, sit_s, sit_f = (28.0, 0.0, 0.0), (-48.0, 0.0, 0.0), (20.0, 0.0, 0.0)

    for clip_name, f_end, ta, tb, sa, sb, fa, fb in (
        ("folded", 15, fold_t, fold_t, fold_s, fold_s, fold_f, fold_f),
        ("unfold", 36, fold_t, stand, fold_s, stand, fold_f, stand),
        ("sit",    45, stand, sit_t, stand, sit_s, stand, sit_f),
    ):
        d = {}
        for i in range(3):
            n = i + 1
            if ta == tb:
                d[f"Thigh_{n}"] = [(0, ta), (f_end // 2, (ta[0] + 0.05, ta[1], ta[2])), (f_end, tb)]
            else:
                d[f"Thigh_{n}"] = [(0, ta), (f_end, tb)]
            d[f"Shin_{n}"] = [(0, sa), (f_end, sb)]
            d[f"Foot_{n}"] = [(0, fa), (f_end, fb)]
        make_clip(arm_obj, clip_name, d)

    d_walk = {}
    for i in range(3):
        n = i + 1
        p = (i * 12) % 36
        d_walk[f"Thigh_{n}"] = sorted([
            (0, (0, 0, 0)), ((p + 6) % 36, (-18, 0, 0)),
            ((p + 18) % 36, (14, 0, 0)), (36, (0, 0, 0))
        ], key=lambda x: x[0])
        d_walk[f"Shin_{n}"] = sorted([
            (0, (0, 0, 0)), ((p + 6) % 36, (22, 0, 0)),
            ((p + 18) % 36, (-10, 0, 0)), (36, (0, 0, 0))
        ], key=lambda x: x[0])
        d_walk[f"Foot_{n}"] = [(0, (0, 0, 0)), (18, (-6, 0, 0)), (36, (0, 0, 0))]
    make_clip(arm_obj, "walk", d_walk)


def main():
    C.clear_scene()
    arm_obj = build_legs_rig()
    build_legs(arm_obj)
    build_animations(arm_obj)
    total = sum(len(o.data.polygons) for o in bpy.context.scene.objects if o.type == "MESH")
    print(f"mn_legs stats: {total} polys (3 draws!)")
    C.export_glb("mn_legs.glb", export_anims=True)


if __name__ == "__main__":
    main()
