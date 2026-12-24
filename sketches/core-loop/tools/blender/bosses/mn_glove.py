"""Build mn_glove.glb — The Mind's worn split-leather welding gauntlet on a brass wrist & jointed arm.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 --python \
    sketches/core-loop/tools/blender/bosses/mn_glove.py

Contract (mind-parts-list.md):
  - Size ~ 2.3 x 6.3 x 2.3 (palm 2.6-3.0 wide).
  - Pivot inside arm: arm bottom at -1.9, wrist at +1.0, fingertips at +4.4 (Godot Y = Blender Z).
  - Fingers point +Y (Blender +Z); palm looks -Z (Blender +Y).
  - Skeleton bones: Arm_1 > Arm_2 > Wrist > Palm, Finger_1..4_{a,b,c}, Thumb_{a,b}.
  - Separate meshes: Cuff, Tag, Sign (8-sided 2.6 across, 0.25 thick, bar across, center Godot (0, 1.7, -0.95)).
  - Clips: brace, slap_warn, slap, clang, knocked, limp, offer (1.1s open + 3s loop).
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mind_parts_common as C

# Bone rest layout (Blender coords: +Z up = Godot +Y, +Y forward = Godot -Z)
FINGER_SPECS = [
    # (name, base_x, base_y, base_z, len_a, len_b, len_c, rad)
    ("Finger_1", -0.82, -0.02, 2.35, 0.72, 0.56, 0.48, 0.25),
    ("Finger_2", -0.28,  0.00, 2.46, 0.80, 0.62, 0.52, 0.26),
    ("Finger_3",  0.28,  0.00, 2.43, 0.78, 0.60, 0.50, 0.26),
    ("Finger_4",  0.80, -0.03, 2.28, 0.66, 0.52, 0.44, 0.23),
]
THUMB_SPEC = (-1.18, 0.22, 1.48, 0.68, 0.58, 0.28)


def build_armature():
    arm_data = bpy.data.armatures.new("GloveRig")
    arm_obj = bpy.data.objects.new("GloveRig", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(name, head, tail, parent_name=None):
        b = eb.new(name)
        b.head = head
        b.tail = tail
        if parent_name:
            b.parent = eb[parent_name]
        return b

    add_bone("Arm_1", (0, 0, -1.90), (0, 0, -0.45))
    add_bone("Arm_2", (0, 0, -0.45), (0, 0, 1.00), "Arm_1")
    add_bone("Wrist", (0, 0, 1.00), (0, 0, 1.38), "Arm_2")
    add_bone("Palm",  (0, 0, 1.38), (0, 0, 2.42), "Wrist")

    for name, bx, by, bz, la, lb, lc, _ in FINGER_SPECS:
        add_bone(f"{name}_a", (bx, by, bz), (bx, by, bz + la), "Palm")
        add_bone(f"{name}_b", (bx, by, bz + la), (bx, by, bz + la + lb), f"{name}_a")
        add_bone(f"{name}_c", (bx, by, bz + la + lb), (bx, by, bz + la + lb + lc), f"{name}_b")

    tx, ty, tz, tla, tlb, _ = THUMB_SPEC
    add_bone("Thumb_a", (tx, ty, tz), (tx - 0.34, ty + 0.36, tz + tla * 0.72), "Palm")
    add_bone("Thumb_b", (tx - 0.34, ty + 0.36, tz + tla * 0.72),
             (tx - 0.56, ty + 0.58, tz + tla * 0.72 + tlb * 0.80), "Thumb_a")

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def add_weighted_obj(name, bm, slot_name, arm_obj, bone_name):
    obj = C.make_obj(name, bm, slot_name, parent=arm_obj)
    vg = obj.vertex_groups.new(name=bone_name)
    vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    return obj


def join_weighted(name, objs, arm_obj):
    """Merge same-material weighted meshes into one skinned mesh preserving all bone vertex groups."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    joined.data.name = name + "_mesh"
    joined.parent = arm_obj
    return joined


def build_glove_meshes(arm_obj):
    # Arm_1 (lower closed shaft down to z=-1.90 so end-of-fight lying pose is sealed!)
    bm_a1 = bmesh.new()
    C.add_cyl(bm_a1, (0, 0, -1.18), 0.58, 0.50, 1.45, 16)
    C.add_cyl(bm_a1, (0, 0, -1.86), 0.64, 0.58, 0.14, 16)  # sealed flanged end cap
    C.add_cyl(bm_a1, (0, 0, -0.46), 0.54, 0.54, 0.28, 16)  # joint collar
    add_weighted_obj("ArmLower", bm_a1, "mn_iron", arm_obj, "Arm_1")

    # Arm_2 (upper jointed shaft + brass elbow pin + flared wrist socket)
    bm_a2 = bmesh.new()
    C.add_cyl(bm_a2, (0, 0, 0.24), 0.44, 0.50, 1.38, 16)
    C.add_cyl(bm_a2, (0, 0, -0.45), 0.36, 0.36, 1.02, 12, rot_euler=(0, math.pi * 0.5, 0))
    add_weighted_obj("ArmUpper", bm_a2, "mn_oiled_iron", arm_obj, "Arm_2")

    # Brass ball-and-socket wrist joint
    bm_w = bmesh.new()
    res_s = bmesh.ops.create_uvsphere(bm_w, u_segments=20, v_segments=12, radius=0.66,
                                      matrix=Matrix.Translation((0, 0, 1.00)))
    for v in res_s["verts"]:
        for f in v.link_faces:
            f.smooth = True
    C.add_cyl(bm_w, (0, 0, 1.12), 0.72, 0.78, 0.22, 20)
    add_weighted_obj("WristJoint", bm_w, "mn_brass", arm_obj, "Wrist")

    # Separate flared leather gauntlet Cuff (welding-glove-00.jpg) + separate CuffBand + Tag
    bm_cuff = bmesh.new()
    C.add_cyl(bm_cuff, (0, 0, 0.52), 0.88, 0.68, 1.12, 16)
    # Raised outer cuff welt & two rows of leather stitching beads
    C.add_cyl(bm_cuff, (0, 0, -0.02), 0.92, 0.90, 0.12, 16)
    for k in range(12):
        a = TAU_k = math.tau * k / 12.0
        C.add_box(bm_cuff, (math.cos(a) * 0.88, math.sin(a) * 0.88, 0.14), (0.04, 0.04, 0.10), rot_euler=(0, 0, a))
        C.add_box(bm_cuff, (math.cos(a) * 0.76, math.sin(a) * 0.76, 0.80), (0.04, 0.04, 0.10), rot_euler=(0, 0, a))
    add_weighted_obj("Cuff", bm_cuff, "mn_leather", arm_obj, "Wrist")

    # Identification cuff band (4 gloves vary this slot)
    bm_band = bmesh.new()
    C.add_cyl(bm_band, (0, 0, 0.34), 0.85, 0.80, 0.22, 18)
    add_weighted_obj("CuffBand", bm_band, "mn_cuff_band", arm_obj, "Wrist")

    # Brass roster tag hanging on side of cuff
    bm_tag = bmesh.new()
    C.add_box(bm_tag, (0.86, 0.12, 0.58), (0.08, 0.38, 0.54), bevel=0.02)
    C.add_cyl(bm_tag, (0.84, 0.12, 0.82), 0.06, 0.06, 0.08, 8, rot_euler=(0, math.pi * 0.5, 0))
    add_weighted_obj("Tag", bm_tag, "mn_brass", arm_obj, "Wrist")

    # Palm (sculpted tapered gauntlet palm: broad across knuckles, tapering smoothly to wrist,
    # rounded thenar thumb mound, cupped front, sewn mend patch & stitched welt on back!)
    bm_p = bmesh.new()
    # Lower palm heel tapering from wrist (z=1.35, w=1.78) to broad knuckles (z=2.36, w=2.34)
    C.add_box(bm_p, (0.0, 0.0, 1.86), (2.22, 0.78, 1.18), bevel=0.34, segs=3)
    # Slightly domed rounded back-of-hand pad (-Y in Blender = +Z in Godot)
    C.add_box(bm_p, (0.0, -0.18, 1.94), (2.06, 0.56, 1.02), bevel=0.26, segs=3)
    # Rounded knuckle ridge across top of palm (soft silhouette, no brick corners!)
    C.add_box(bm_p, (0.0, -0.04, 2.34), (2.24, 0.70, 0.42), bevel=0.19, segs=3)
    # Fleshy thenar thumb-base muscle mound wrapping onto palm front
    bmesh.ops.create_uvsphere(bm_p, u_segments=14, v_segments=10, radius=0.46,
                              matrix=Matrix.Translation((-0.78, 0.14, 1.56)) @ Matrix.Diagonal((1.0, 0.85, 1.25, 1.0)))
    # Sewn leather mend patch on back (-Y in Blender = +Z in Godot) + double raised stitching
    C.add_box(bm_p, (0.34, -0.45, 1.88), (0.88, 0.07, 0.66), bevel=0.025)
    for sx in (-0.06, 0.74):
        for sz in (1.60, 1.78, 1.96, 2.14):
            C.add_box(bm_p, (sx, -0.50, sz), (0.07, 0.04, 0.06))
    for sx in (0.10, 0.34, 0.58):
        for sz in (1.58, 2.18):
            C.add_box(bm_p, (sx, -0.50, sz), (0.06, 0.04, 0.06))
    # Leather strap across the palm holding the Sign plate
    C.add_box(bm_p, (0.0, 0.44, 1.70), (2.08, 0.14, 0.32), bevel=0.04)
    # Softened pleated leather wrist crease folds
    C.add_cyl(bm_p, (0.0, 0.0, 1.32), 0.86, 0.78, 0.22, 18)
    C.add_cyl(bm_p, (0.0, 0.0, 1.20), 0.78, 0.84, 0.16, 18)
    for f in bm_p.faces:
        if len(f.verts) >= 4:
            f.smooth = True
    leather_parts = [add_weighted_obj("PalmMesh", bm_p, "mn_leather", arm_obj, "Palm")]

    # Four articulated fingers (3 phalanges each, tapered thick split leather)
    for fname, bx, by, bz, la, lb, lc, rad in FINGER_SPECS:
        for seg, (z0, length, r_scale) in zip(("a", "b", "c"), ((bz, la, 1.0), (bz + la, lb, 0.90), (bz + la + lb, lc, 0.78))):
            bm_f = bmesh.new()
            r0 = rad * r_scale
            r1 = rad * (r_scale - 0.10 if seg != "c" else 0.56)
            C.add_cyl(bm_f, (bx, by, z0 + length * 0.5), r0, r1, length * 1.08, 10)
            if seg == "c":
                bmesh.ops.create_uvsphere(bm_f, u_segments=10, v_segments=6, radius=r1,
                                          matrix=Matrix.Translation((bx, by, z0 + length)))
            else:
                # Subtle sewn knuckle band
                C.add_cyl(bm_f, (bx, by, z0 + length * 0.94), r1 * 1.06, r1 * 1.06, 0.08, 10)
            leather_parts.append(add_weighted_obj(f"{fname}_{seg}_mesh", bm_f, "mn_leather", arm_obj, f"{fname}_{seg}"))

    # Articulated thumb (2 segments)
    tx, ty, tz, tla, tlb, tr = THUMB_SPEC
    p0 = Vector((tx, ty, tz))
    p1 = Vector((tx - 0.34, ty + 0.36, tz + tla * 0.72))
    p2 = Vector((tx - 0.56, ty + 0.58, tz + tla * 0.72 + tlb * 0.80))
    for seg, a, b, r0, r1 in (("a", p0, p1, tr, tr * 0.86), ("b", p1, p2, tr * 0.86, tr * 0.62)):
        bm_t = bmesh.new()
        d = b - a
        q = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_euler()
        C.add_cyl(bm_t, (a + b) * 0.5, r0, r1, d.length * 1.08, 10, rot_euler=q)
        if seg == "b":
            bmesh.ops.create_uvsphere(bm_t, u_segments=10, v_segments=6, radius=r1, matrix=Matrix.Translation(b))
        leather_parts.append(add_weighted_obj(f"Thumb_{seg}_mesh", bm_t, "mn_leather", arm_obj, f"Thumb_{seg}"))

    # Batch Palm + all 14 finger/thumb segments into ONE skinned mesh (15 draws -> 1 draw!)
    join_weighted("PalmMesh", leather_parts, arm_obj)

    # Node `Sign` (measured: 8-sided heavy cast stop plate 2.6 across, 0.25 thick, 1 bar,
    # centered at Godot (0, 1.7, -0.95) = Blender (0, 0.95, 1.7), facing -Z = Blender +Y).
    # Two materials on Sign: mn_sign_plate (surface 0) and mn_sign_bar (surface 1).
    bm_sign = bmesh.new()
    # Heavy octagonal cast plate with rolled outer lip (diameter 2.6 => radius 1.3)
    C.add_cyl(bm_sign, (0.0, 0.95, 1.70), 1.30, 1.30, 0.22, 8,
              rot_euler=(math.pi * 0.5, math.pi / 8.0, 0.0), mat_idx=0)
    # Recessed inner bevel edge rim
    C.add_cyl(bm_sign, (0.0, 1.05, 1.70), 1.18, 1.24, 0.06, 8,
              rot_euler=(math.pi * 0.5, math.pi / 8.0, 0.0), mat_idx=0)
    # Central horizontal bar (slot 1: mn_sign_bar)
    C.add_box(bm_sign, (0.0, 1.08, 1.70), (1.76, 0.08, 0.44), bevel=0.02, mat_idx=1)
    # 4 corner mounting standoffs bolted solidly from leather palm strap into back of Sign plate
    for sx in (-0.65, 0.65):
        for sz in (1.56, 1.84):
            C.add_cyl(bm_sign, (sx, 0.66, sz), 0.07, 0.06, 0.48, 6, rot_euler=(math.pi * 0.5, 0, 0), mat_idx=0)
    sign_obj = C.make_obj("Sign", bm_sign, parent=arm_obj)
    sign_obj.data.materials.append(C.mat("mn_sign_plate"))
    sign_obj.data.materials.append(C.mat("mn_sign_bar"))
    vg = sign_obj.vertex_groups.new(name="Palm")
    vg.add(list(range(len(sign_obj.data.vertices))), 1.0, "REPLACE")
    mod = sign_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj


def pose_action(arm_obj, clip_name, poses):
    """poses: list of (frame, {bone_name: (rx_deg, ry_deg, rz_deg)}).
    Negative X rot curls fingers forward into palm (right-hand rule around +X: +Z rotates toward +Y!)."""
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    act = bpy.data.actions.new(name=clip_name)
    arm_obj.animation_data.action = act
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
    all_bones = [pb.name for pb in arm_obj.pose.bones]
    for frame, bone_rots in poses:
        for bname in all_bones:
            pb = arm_obj.pose.bones[bname]
            rx, ry, rz = bone_rots.get(bname, (0.0, 0.0, 0.0))
            pb.rotation_euler = (math.radians(rx), math.radians(ry), math.radians(rz))
            pb.keyframe_insert(data_path="rotation_euler", frame=frame)
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = clip_name
    strip = track.strips.new(clip_name, int(poses[0][0]), act)
    strip.name = clip_name
    arm_obj.animation_data.action = None


def finger_curl(a, b, c, thumb_a=12, thumb_b=18, spread=0.0):
    # Right-hand rule around +X: negative rx rotates upright +Z fingers forward into the palm (+Y)!
    d = {
        "Thumb_a": (-thumb_a, -18, 12),
        "Thumb_b": (-thumb_b, -10, 0),
    }
    for i, fname in enumerate(("Finger_1", "Finger_2", "Finger_3", "Finger_4")):
        sp = (i - 1.5) * spread
        d[f"{fname}_a"] = (-a, 0, sp)
        d[f"{fname}_b"] = (-b, 0, 0)
        d[f"{fname}_c"] = (-c, 0, 0)
    return d


def build_animations(arm_obj):
    # 1. brace (1.0 s loop: firm "stop" palm forward, subtle breathing flex)
    b0 = finger_curl(12, 10, 8, 8, 12, spread=2.0)
    b0.update({"Wrist": (6, 0, 0)})
    b1 = finger_curl(16, 13, 10, 10, 14, spread=1.5)
    b1.update({"Wrist": (8, 0, 0)})
    pose_action(arm_obj, "brace", [(0, b0), (15, b1), (30, b0)])

    # 2. slap_warn (0.6 s: draws back & up, fingers spread wide!)
    sw0 = finger_curl(12, 10, 8, 8, 10)
    sw1 = finger_curl(-14, -8, -4, -10, -6, spread=7.0)
    sw1.update({"Arm_2": (-18, 0, 0), "Wrist": (-22, 0, 0)})
    pose_action(arm_obj, "slap_warn", [(0, sw0), (18, sw1)])

    # 3. slap (0.25 s: snaps hard forward)
    sl1 = finger_curl(26, 22, 18, 16, 18, spread=1.0)
    sl1.update({"Arm_2": (24, 0, 0), "Wrist": (26, 0, 0)})
    pose_action(arm_obj, "slap", [(0, sw1), (6, sl1), (8, sl1)])

    # 4. clang (0.35 s: recoil shudder from blocked hit)
    cl0 = finger_curl(-18, 10, 12, -8, 12, spread=6.0)
    cl0.update({"Wrist": (-26, 8, 0), "Arm_2": (-12, 0, 0)})
    cl1 = finger_curl(18, 14, 12, 10, 14, spread=2.0)
    cl1.update({"Wrist": (10, -4, 0), "Arm_2": (4, 0, 0)})
    pose_action(arm_obj, "clang", [(0, b0), (3, cl0), (7, cl1), (11, b0)])

    # 5. knocked (0.8 s: goes slack)
    kn0 = finger_curl(14, 12, 10)
    kn1 = finger_curl(38, 42, 34, 24, 28, spread=-2.0)
    kn1.update({"Arm_2": (-28, 0, 6), "Wrist": (-32, 0, 8)})
    pose_action(arm_obj, "knocked", [(0, kn0), (14, kn1), (24, kn1)])

    # 6. limp (1.0 s loop: slack curled fingers resting)
    lm0 = finger_curl(42, 46, 38, 26, 32, spread=-2.0)
    lm0.update({"Wrist": (14, 0, 4)})
    lm1 = finger_curl(40, 44, 36, 24, 30, spread=-2.0)
    lm1.update({"Wrist": (12, 0, 4)})
    pose_action(arm_obj, "limp", [(0, lm0), (15, lm1), (30, lm0)])

    # 7. offer (4.1 s = 1.1 s opening finger by finger + 3.0 s gentle hesitant loop!)
    closed = finger_curl(58, 60, 48, 36, 34, spread=-1.5)
    closed.update({"Wrist": (-14, 0, 0)})
    # Sequential gentle uncurling into warm open palm (soft natural cup!)
    s1 = dict(closed); s1.update({"Wrist": (-8, 0, 0), "Finger_1_a": (-4, 0, -4), "Finger_1_b": (-6, 0, 0), "Finger_1_c": (-4, 0, 0)})
    s2 = dict(s1); s2.update({"Finger_2_a": (-2, 0, -1), "Finger_2_b": (-4, 0, 0), "Finger_2_c": (-2, 0, 0), "Thumb_a": (6, -24, 16), "Thumb_b": (4, -12, 0)})
    s3 = dict(s2); s3.update({"Finger_3_a": (-4, 0, 2), "Finger_3_b": (-6, 0, 0), "Finger_3_c": (-4, 0, 0)})
    open_palm = dict(s3); open_palm.update({"Wrist": (6, 0, 0), "Finger_4_a": (-6, 0, 5), "Finger_4_b": (-8, 0, 0), "Finger_4_c": (-6, 0, 0)})
    hesitate = dict(open_palm); hesitate.update({"Finger_4_a": (-18, 0, 2), "Finger_4_b": (-22, 0, 0), "Finger_4_c": (-16, 0, 0)})
    pose_action(arm_obj, "offer", [
        (0, closed), (10, s1), (18, s2), (26, s3), (33, open_palm),
        (60, hesitate), (86, open_palm), (123, open_palm),
    ])


def main():
    C.clear_scene()
    arm_obj = build_armature()
    build_glove_meshes(arm_obj)
    build_animations(arm_obj)
    total_polys = sum(len(o.data.polygons) for o in bpy.context.scene.objects if o.type == "MESH")
    print(f"mn_glove stats: {total_polys} polys across {len(bpy.context.scene.objects)} objects")
    C.export_glb("mn_glove.glb", export_anims=True)


if __name__ == "__main__":
    main()
