"""Patch (hidden 7th pilot, line_splicer) — smooth multi-bone possum hacker pilot,
standardized facial morphs, UV2/AO bake, and 4 rigged meshes (Pilot, TailBase, TailTip, Tool).

Run headless:
  blender --background --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/pilot_patch.py [-- --no-shell --out DIR]
"""

import math
import os
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
OUT = ROOT / "artifacts/local/dress-preview/PPT"
MODEL = HERE.parents[1] / "assets/models/pilot_patch_anim.glb"

sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent))

import anim_rivet_drop as shared
import common
import palette_gd
import pilot_morphs
import polish
import rig_pilot as rig
from common import Part

BONE = palette_gd.HEX["SAND"]
COPPER = palette_gd.HEX["COPPER"]
CHARCOAL = palette_gd.HEX["CHARCOAL"]
VERDIGRIS = palette_gd.HEX["VERDIGRIS"]
STEEL = palette_gd.HEX["STEEL"]
BRASS = palette_gd.HEX["BRASS"]
AMBER = palette_gd.HEX["AMBER"]

POSSUM_FUR = "7e8488"
POSSUM_FACE = "e8e4da"
POSSUM_EAR = "2b2d30"
PATCH_PINK = "ea7fa0"
COLD_WHITE = "e8f0f2"

ALONG_X = (0.0, math.pi / 2.0, 0.0)
ALONG_Y = (math.pi / 2.0, 0.0, 0.0)

KEPT_CLIPS = {
    "drop_land": [1, 5, 10, 16, 22, 30, 38, 46],
    "big_cheer": [1, 7, 15, 24, 34, 42, 50, 58],
    "wince": [1, 4, 8, 12, 16],
    "slump": [1, 7, 15, 23, 31, 38, 44],
    "phew": [1, 5, 10, 15, 20, 26],
    "brace": [1, 4, 8, 12, 16, 20],
    "heave": [1, 5, 10, 15, 20, 25],
}


def _setup_slots():
    common.SLOTS["pilot"] = {"vc": True, "rough": 0.88, "metal": 0.0}
    common.SLOTS["paint"] = {"vc": True, "rough": 0.76, "metal": 0.0}
    common.SLOTS["hydraulic"] = {"vc": True, "rough": 0.36, "metal": 0.54}
    common.SLOTS["class_accent"] = {"color": PATCH_PINK, "emit": 0.65, "rough": 0.42}
    common.SLOTS["bare_metal"] = {"color": BONE, "lighten": 0.25, "metal": 0.6, "rough": 0.45}
    common.SLOTS["rubber"] = {"color": CHARCOAL, "rough": 0.95}
    common.SLOTS["copper"] = {"color": COPPER, "metal": 0.6, "rough": 0.4}


class PatchPart(Part):
    """Part wrapper recording primary bone name + rigid plate mask for smooth skinning."""

    def __init__(self, name):
        super().__init__(name)
        self.tags = []
        self.layer = self.bm.verts.layers.int.new("patch_bone")
        self.rigid = self.bm.verts.layers.int.new("patch_rigid")

    def tag(self, bone_name, fn, *args, rigid=False, **kwargs):
        if bone_name not in self.tags:
            self.tags.append(bone_name)
        idx = self.tags.index(bone_name) + 1
        before = set(self.bm.verts)
        faces = fn(*args, **kwargs)
        for v in set(self.bm.verts) - before:
            v[self.layer] = idx
            if rigid:
                v[self.rigid] = 1
        return faces


def _fitted_spec():
    fitted = {
        "head": (0.0, 0.03, 0.24),
        "snout": (0.0, 0.23, 0.20),
        "jaw": (0.0, 0.17, 0.14),
        "ear.L": (-0.18, 0.01, 0.38),
        "ear.R": (0.18, 0.01, 0.38),
        "goggles": (0.0, 0.16, 0.28),
        "crest": (0.0, -0.02, 0.42),
        "tail.01": (0.0, -0.16, -0.27),
        "tail.02": (0.0, -0.46, -0.20),
        "tool.R": (0.32, 0.40, 0.05),
    }
    return [(name, fitted.get(name, pos), parent) for name, pos, parent in rig.bone_spec("rivet", [])]


def _build_pilot_mesh():
    p = PatchPart("Pilot")

    # Torso & pelvis (chunky opossum body + verdigris hacker vest + belt/lanyard/badge)
    p.tag("pelvis", p.uv, "pilot", 0.22, u=12, v=8, loc=(0.0, -0.02, -0.18),
          scale=(1.06, 0.94, 0.85), color=POSSUM_FUR)
    p.tag("spine_01", p.uv, "pilot", 0.23, u=12, v=8, loc=(0.0, -0.01, -0.06),
          scale=(1.04, 0.92, 0.95), color=POSSUM_FUR)
    p.tag("spine_02", p.uv, "pilot", 0.21, u=12, v=8, loc=(0.0, 0.02, 0.03),
          scale=(1.00, 0.88, 0.82), color=VERDIGRIS)
    p.tag("neck", p.cyl, "pilot", 0.11, 0.10, 0.09, segs=10, loc=(0.0, 0.02, 0.12), color=POSSUM_FUR)

    # Vest belt & pockets (rigid plates on pelvis / spine_01)
    p.tag("pelvis", p.box, "pilot", (0.38, 0.32, 0.055), loc=(0.0, 0.01, -0.18),
          color=CHARCOAL, rigid=True)
    for sx in (-1.0, 1.0):
        p.tag("pelvis", p.box, "pilot", (0.08, 0.07, 0.09), loc=(sx * 0.19, 0.08, -0.17),
              color=COPPER, rigid=True)
        # Symmetric hind feet resting on cockpit floor
        p.tag("pelvis", p.uv, "pilot", 0.085, u=8, v=6, loc=(sx * 0.14, 0.18, -0.27),
              scale=(0.9, 1.3, 0.65), color=POSSUM_EAR, rigid=True)

    # Chest USB lanyard + glowing badge (rigid on spine_02)
    p.tag("spine_02", p.ring, "pilot", 0.095, 0.11, 0.022, segs=12, loc=(0.0, 0.04, 0.02),
          rot=(math.radians(52.0), 0.0, 0.0), color=PATCH_PINK, rigid=True)
    p.tag("spine_02", p.box, "pilot", (0.062, 0.024, 0.078), loc=(0.0, 0.19, -0.04),
          color=STEEL, rigid=True)
    for sx, col in ((-0.09, PATCH_PINK), (0.0, COLD_WHITE), (0.09, COPPER)):
        p.tag("spine_01", p.box, "pilot", (0.042, 0.032, 0.085), loc=(sx, 0.21, -0.05),
              rot=(math.radians(-14.0), 0.0, 0.0), color=col, rigid=True)

    # Opossum cranium, cream face, pointed snout, pink nose, and lower jaw
    p.tag("head", p.uv, "pilot", 0.21, u=16, v=12, loc=(0.0, 0.01, 0.24),
          scale=(1.08, 1.02, 0.95), color=POSSUM_FACE)
    p.tag("head", p.uv, "pilot", 0.19, u=12, v=10, loc=(0.0, -0.04, 0.27),
          scale=(1.02, 0.98, 0.88), color=POSSUM_FUR)
    p.tag("snout", p.cyl, "pilot", 0.11, 0.042, 0.19, segs=12, loc=(0.0, 0.20, 0.20),
          rot=(math.radians(-82.0), 0.0, 0.0), color=POSSUM_FACE)
    p.tag("snout", p.uv, "pilot", 0.044, u=8, v=6, loc=(0.0, 0.30, 0.19),
          scale=(1.1, 0.9, 0.85), color=PATCH_PINK)
    p.tag("jaw", p.cyl, "pilot", 0.075, 0.034, 0.14, segs=10, loc=(0.0, 0.16, 0.14),
          rot=(math.radians(-86.0), 0.0, 0.0), color=POSSUM_FACE)

    # Head fur crest
    p.tag("crest", p.uv, "pilot", 0.055, u=8, v=6, loc=(0.0, -0.02, 0.42),
          scale=(0.75, 1.35, 0.95), color=POSSUM_FUR)

    # Glossy bead eyes, round opossum ears, and forehead visor goggles (strictly L/R symmetric)
    for sx in (-1.0, 1.0):
        side = "L" if sx < 0.0 else "R"
        p.tag("head", p.uv, "pilot", 0.026, u=8, v=6, loc=(sx * 0.088, 0.19, 0.245),
              color=CHARCOAL)
        p.tag("ear." + side, p.cyl, "pilot", 0.102, 0.102, 0.038, segs=12,
              loc=(sx * 0.18, 0.01, 0.38),
              rot=(math.radians(78.0), sx * math.radians(24.0), 0.0), color=POSSUM_EAR)
        p.tag("ear." + side, p.cyl, "pilot", 0.070, 0.070, 0.042, segs=10,
              loc=(sx * 0.18, 0.02, 0.38),
              rot=(math.radians(78.0), sx * math.radians(24.0), 0.0), color=PATCH_PINK)

    # Oversized forehead splicer visor goggles (rigid on goggles bone)
    p.tag("goggles", p.box, "pilot", (0.34, 0.11, 0.092), loc=(0.0, 0.15, 0.295),
          color=CHARCOAL, rigid=True)
    p.tag("goggles", p.box, "class_accent", (0.28, 0.055, 0.058), loc=(0.0, 0.192, 0.295),
          rigid=True)
    p.tag("goggles", p.ring, "pilot", 0.182, 0.196, 0.028, segs=16,
          loc=(0.0, 0.005, 0.292), rot=(math.radians(8.0), 0.0, 0.0),
          color=COPPER, rigid=True)

    # Symmetric L/R arms reaching exact canonical yoke hands (±0.32, 0.40, 0.05)
    for sx, side in ((-1.0, "L"), (1.0, "R")):
        p.tag("shoulder." + side, p.uv, "pilot", 0.078, u=8, v=6,
              loc=(sx * 0.19, 0.01, 0.02), color=VERDIGRIS)
        p.tag("upper_arm." + side, p.rod, "pilot",
              (sx * 0.20, 0.02, 0.01), (sx * 0.32, 0.18, -0.02), 0.064, segs=8, color=VERDIGRIS)
        p.tag("lower_arm." + side, p.rod, "pilot",
              (sx * 0.32, 0.18, -0.02), (sx * 0.32, 0.35, 0.04), 0.055, segs=8, color=POSSUM_FUR)
        p.tag("hand." + side, p.uv, "pilot", 0.054, u=8, v=6,
              loc=(sx * 0.32, 0.40, 0.05), scale=(1.0, 1.15, 0.85), color=CHARCOAL)
        p.tag("curl." + side, p.uv, "pilot", 0.036, u=8, v=6,
              loc=(sx * 0.32, 0.44, 0.045), scale=(0.95, 1.0, 0.8),
              color=PATCH_PINK, rigid=True)

    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    polish._sharpen(p.bm) if hasattr(polish, "_sharpen") else None
    obj = p.to_object()

    # Assign initial primary vertex groups from patch_bone
    tags = obj.data.attributes["patch_bone"]
    for idx, name in enumerate(p.tags):
        verts = [v.index for v in obj.data.vertices if tags.data[v.index].value == idx + 1]
        if verts:
            obj.vertex_groups.new(name=name).add(verts, 1.0, "REPLACE")
    return obj


def _build_tail_meshes(arm):
    # TailBase: centered at X=0, from (0, -0.16, -0.27) up to (0, -0.46, -0.20) -> (0, -0.52, -0.06)
    tb = Part("TailBase")
    tb_pts = [
        (Vector((0.0, -0.16, -0.27)), 0.064),
        (Vector((0.0, -0.31, -0.26)), 0.054),
        (Vector((0.0, -0.46, -0.20)), 0.046),
        (Vector((0.0, -0.52, -0.06)), 0.040),
    ]
    for (a, ra), (b, rb) in zip(tb_pts, tb_pts[1:]):
        tb.rod("pilot", a, b, ra, segs=10, r2=rb, color=PATCH_PINK)
    for pt, r in tb_pts:
        tb.uv("pilot", r, u=8, v=6, loc=tuple(pt), color=PATCH_PINK)
    bmesh.ops.recalc_face_normals(tb.bm, faces=tb.bm.faces[:])
    tb_obj = tb.to_object()
    for name in ("pelvis", "tail.01", "tail.02"):
        tb_obj.vertex_groups.new(name=name)
    for v in tb_obj.data.vertices:
        y = v.co.y
        if y > -0.26:
            t = max(0.0, min(1.0, (-0.16 - y) / 0.10))
            tb_obj.vertex_groups["pelvis"].add([v.index], 1.0 - 0.65 * t, "REPLACE")
            tb_obj.vertex_groups["tail.01"].add([v.index], 0.65 * t, "REPLACE")
        elif y > -0.44:
            t = max(0.0, min(1.0, (-0.26 - y) / 0.18))
            tb_obj.vertex_groups["tail.01"].add([v.index], 1.0 - 0.30 * t, "REPLACE")
            tb_obj.vertex_groups["tail.02"].add([v.index], 0.30 * t, "REPLACE")
        else:
            tb_obj.vertex_groups["tail.01"].add([v.index], 0.35, "REPLACE")
            tb_obj.vertex_groups["tail.02"].add([v.index], 0.65, "REPLACE")
    tb_obj.parent = arm
    tb_obj.modifiers.new("Smooth skin", "ARMATURE").object = arm

    # TailTip: curling pink tip safely inside clearance (< 0.85 m from pelvis)
    tt = Part("TailTip")
    tt_pts = [
        (Vector((0.0, -0.52, -0.06)), 0.040),
        (Vector((0.0, -0.50, 0.10)), 0.032),
        (Vector((0.0, -0.40, 0.23)), 0.025),
        (Vector((0.0, -0.28, 0.25)), 0.018),
        (Vector((0.0, -0.22, 0.18)), 0.012),
    ]
    for (a, ra), (b, rb) in zip(tt_pts, tt_pts[1:]):
        tt.rod("pilot", a, b, ra, segs=10, r2=rb, color=PATCH_PINK)
    for pt, r in tt_pts[1:]:
        tt.uv("pilot", r, u=8, v=6, loc=tuple(pt), color=PATCH_PINK)
    bmesh.ops.recalc_face_normals(tt.bm, faces=tt.bm.faces[:])
    tt_obj = tt.to_object()
    for name in ("tail.01", "tail.02"):
        tt_obj.vertex_groups.new(name=name)
    for v in tt_obj.data.vertices:
        t = max(0.0, min(1.0, (v.co.z + 0.06) / 0.14))
        tt_obj.vertex_groups["tail.01"].add([v.index], 0.45 * (1.0 - t), "REPLACE")
        tt_obj.vertex_groups["tail.02"].add([v.index], 1.0 - 0.45 * (1.0 - t), "REPLACE")
    tt_obj.parent = arm
    tt_obj.modifiers.new("Smooth skin", "ARMATURE").object = arm
    return tb_obj, tt_obj


def _build_tool_mesh(arm):
    """Patch's stickered silver 2010 netbook + glowing terminal screen + copper splice probe (rigid on tool.R)."""
    tl = Part("Tool")
    # Netbook base deck & hinged screen cleanly anchored at right wrist/hand (0.355, 0.415, 0.095)
    tl.box("hydraulic", (0.125, 0.095, 0.016), loc=(0.355, 0.415, 0.095),
           rot=(0.0, 0.0, math.radians(-10.0)), color=STEEL)
    tl.box("hydraulic", (0.125, 0.016, 0.092), loc=(0.385, 0.455, 0.145),
           rot=(math.radians(-14.0), 0.0, math.radians(-10.0)), color=STEEL)
    tl.box("hydraulic", (0.100, 0.010, 0.068), loc=(0.382, 0.446, 0.145),
           rot=(math.radians(-14.0), 0.0, math.radians(-10.0)), color=PATCH_PINK)
    # Copper coaxial splice probe
    tl.rod("hydraulic", (0.355, 0.458, 0.098), (0.355, 0.518, 0.102), 0.010, segs=8, color=COPPER)
    bmesh.ops.recalc_face_normals(tl.bm, faces=tl.bm.faces[:])
    tl_obj = tl.to_object()
    tl_obj.vertex_groups.new(name="tool.R").add(list(range(len(tl_obj.data.vertices))), 1.0, "REPLACE")
    tl_obj.parent = arm
    tl_obj.modifiers.new("Rigid tool", "ARMATURE").object = arm
    return tl_obj


def _build_skeleton(pilot_obj):
    arm = bpy.data.objects.new("PatchRig", bpy.data.armatures.new("PatchSkeleton"))
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    spec = _fitted_spec()
    for name, position, parent in spec:
        bone = arm.data.edit_bones.new(name)
        bone.head = position
        bone.tail = Vector(position) + Vector((0.0, 0.08, 0.0))
        if parent:
            bone.parent = arm.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for bone in arm.data.bones:
        bone.inherit_scale = "FULL"
    for bone in arm.pose.bones:
        bone.rotation_mode = "XYZ"
    return arm, spec


def _rot(arm, name, xyz_deg):
    arm.pose.bones[name].rotation_euler = tuple(math.radians(a) for a in xyz_deg)


def _pose_kept(arm, clip, k):
    rig.clear_pose(arm)
    last = len(KEPT_CLIPS[clip]) - 1
    if k in (0, last):
        return
    if clip == "drop_land":
        if k == 1:
            arm.pose.bones["pelvis"].location = (0.0, 0.0, 0.03)
            _rot(arm, "spine_01", (6, 0, 0))
            _rot(arm, "head", (-5, 0, 0))
            _rot(arm, "ear.L", (10, 0, 0))
            _rot(arm, "ear.R", (10, 0, 0))
        elif k in (2, 3):
            z = -0.05 if k == 2 else -0.03
            arm.pose.bones["pelvis"].location = (0.0, 0.01, z)
            _rot(arm, "spine_01", (-10, 0, 0))
            _rot(arm, "spine_02", (-8, 0, 0))
            _rot(arm, "head", (8, 0, 0))
            _rot(arm, "tail.01", (-16, 0, 0))
            _rot(arm, "tail.02", (-18, 0, 0))
        elif k in (4, 5):
            arm.pose.bones["pelvis"].location = (0.0, 0.0, 0.015 if k == 4 else -0.005)
            _rot(arm, "spine_01", (4, 0, 0))
            _rot(arm, "head", (-3, 0, 0))
    elif clip == "big_cheer":
        if k == 1:
            arm.pose.bones["pelvis"].location = (0.0, 0.0, -0.02)
            _rot(arm, "spine_01", (-5, 0, 0))
        elif k in (2, 3, 4):
            arm.pose.bones["pelvis"].location = (0.0, 0.0, 0.03)
            _rot(arm, "spine_01", (5, 0, 0))
            _rot(arm, "spine_02", (6, 0, 0))
            _rot(arm, "head", (10, 0, 0))
            _rot(arm, "upper_arm.L", (14, 0, -10))
            _rot(arm, "upper_arm.R", (14, 0, 10))
            _rot(arm, "lower_arm.L", (12, 0, 0))
            _rot(arm, "lower_arm.R", (12, 0, 0))
            _rot(arm, "tool.R", (-10, 0, 0))
            _rot(arm, "tail.01", (18, 0, 0))
            _rot(arm, "tail.02", (20, 0, 0))
        elif k in (5, 6):
            arm.pose.bones["pelvis"].location = (0.0, 0.0, 0.01)
            _rot(arm, "spine_01", (2, 0, 0))
            _rot(arm, "head", (4, 0, 0))
    elif clip == "wince":
        if k in (1, 2):
            arm.pose.bones["pelvis"].location = (0.0, -0.015, -0.02)
            _rot(arm, "spine_01", (-6, 0, 0))
            _rot(arm, "head", (-8, 0, 8))
            _rot(arm, "ear.L", (16, 0, -10))
            _rot(arm, "ear.R", (16, 0, 10))
        elif k == 3:
            _rot(arm, "head", (-4, 0, 4))
    elif clip == "slump":
        if k in (1, 2, 3, 4):
            w = 0.6 if k in (1, 4) else 1.0
            arm.pose.bones["pelvis"].location = (0.0, 0.01 * w, -0.04 * w)
            _rot(arm, "spine_01", (-8 * w, 4 * w, 0))
            _rot(arm, "spine_02", (-8 * w, 4 * w, 0))
            _rot(arm, "head", (-12 * w, -6 * w, 6 * w))
            _rot(arm, "ear.L", (18 * w, 0, -8 * w))
            _rot(arm, "ear.R", (18 * w, 0, 8 * w))
            _rot(arm, "tail.01", (-12 * w, 0, 0))
        elif k == 5:
            _rot(arm, "spine_01", (-4, 0, 0))
            _rot(arm, "head", (-6, 0, 0))
    elif clip == "phew":
        if k in (1, 2):
            arm.pose.bones["pelvis"].location = (0.0, 0.0, 0.015)
            _rot(arm, "spine_01", (4, 0, 0))
            _rot(arm, "head", (6, 0, 0))
        elif k in (3, 4):
            arm.pose.bones["pelvis"].location = (0.0, 0.0, -0.025)
            _rot(arm, "spine_01", (-5, 0, 0))
            _rot(arm, "head", (-8, 0, 0))
            _rot(arm, "goggles", (4, 0, 0))
    elif clip == "brace":
        if k in (1, 2, 3):
            arm.pose.bones["pelvis"].location = (0.0, -0.02, -0.03)
            _rot(arm, "spine_01", (-9, 0, 0))
            _rot(arm, "spine_02", (-6, 0, 0))
            _rot(arm, "head", (-10, 0, 0))
            _rot(arm, "goggles", (-8, 0, 0))
        elif k == 4:
            _rot(arm, "spine_01", (-4, 0, 0))
            _rot(arm, "head", (-5, 0, 0))
    elif clip == "heave":
        if k == 1:
            _rot(arm, "spine_01", (-6, 0, 0))
            _rot(arm, "head", (-4, 0, 0))
        elif k in (2, 3):
            arm.pose.bones["pelvis"].location = (0.0, -0.02, 0.015)
            _rot(arm, "spine_01", (8, 0, 0))
            _rot(arm, "spine_02", (6, 0, 0))
            _rot(arm, "head", (6, 0, 0))
            _rot(arm, "tail.01", (14, 0, 0))
        elif k == 4:
            _rot(arm, "spine_01", (3, 0, 0))


def _bake_kept_actions(arm):
    arm.animation_data_create()
    actions = []
    for clip, frames in KEPT_CLIPS.items():
        act = bpy.data.actions.new(clip)
        act.use_fake_user = True
        arm.animation_data.action = act
        for k, frame in enumerate(frames):
            _pose_kept(arm, clip, k)
            for b in arm.pose.bones:
                b.keyframe_insert("location", frame=frame)
                b.keyframe_insert("rotation_euler", frame=frame)
                b.keyframe_insert("scale", frame=frame)
        actions.append(act)
    rig.clear_pose(arm)
    return actions


def build_pilot_patch(out_path, blend_path=None):
    common.reset()
    _setup_slots()
    polish.enable(detail=1, bevel=0.003, ao=True, ao_strength=0.28, ao_reach=0.22, edge=0.08)

    pilot_obj = _build_pilot_mesh()
    arm, _ = _build_skeleton(pilot_obj)
    pilot_obj.parent = arm
    pilot_obj.modifiers.new("Smooth skin", "ARMATURE").object = arm
    rig.apply_smooth_skinning(pilot_obj, arm, rigid_attr="patch_rigid", blend_radius=0.065, is_cannon=False)
    tail_base_obj, tail_tip_obj = _build_tail_meshes(arm)
    tool_obj = _build_tool_mesh(arm)
    meshes = [pilot_obj, tail_base_obj, tail_tip_obj, tool_obj]
    for m in meshes:
        rig.normalize_vertex_weights(m, max_influences=4)

    pilot_morphs.apply_pilot_morphs(pilot_obj, "patch", is_cannon=False)
    acts = _bake_kept_actions(arm)
    bpy.context.scene.render.fps = 30
    polish.bake(arm)

    if blend_path is not None:
        Path(blend_path).parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))

    arm.animation_data.action = acts[0]
    bpy.context.scene.frame_set(1)
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_anim_slide_to_zero=True,
        export_frame_range=False,
        export_force_sampling=True,
        export_def_bones=False,
        export_skins=True,
        export_yup=True,
        export_materials="EXPORT",
        export_cameras=False,
        export_lights=False,
        export_vertex_color="ACTIVE",
        **pilot_morphs.export_morph_gltf_kwargs(sparse=False),
    )
    common.canonical_indices(str(out_path), vertices=True)
    pilot_morphs.compact_glb_morphs(str(out_path))

    tris = sum(common.tris(m) for m in meshes)
    verts = sum(len(m.data.vertices) for m in meshes)
    draws = sum(len(m.data.materials) for m in meshes)
    print(f"PILOT_PATCH {tris:4d}T {verts:4d}V {draws}D meshes={len(meshes)}")
    assert tris <= 12000 and draws <= 5 and len(meshes) == 4
    return {"tris": tris, "verts": verts, "draws": draws, "meshes": len(meshes)}


def build_shell_patch(out_path):
    """Delegate to unified shell_patch.py + polish.bake()."""
    import shell_patch
    return shell_patch.build_all(os.path.dirname(os.path.abspath(out_path)))


def build_patch_husk_sticker(out_path):
    """Patch's hand-ownership overlay (pilots/patch.md §4): paw-print sticker over Fleet tag +
    trailing cut command cable + overhead punch-card timer badge."""
    common.reset()
    _setup_slots()
    polish.enable(detail=1, bevel=0.006, bevel_min=0.04, ao_strength=0.28, ao_reach=0.22, edge=0.10)
    root = common.empty("PatchHuskSticker")
    p = Part("PatchHuskStickerMesh")

    p.cyl("paint", 0.24, 0.24, 0.036, segs=12, loc=(0.0, 0.0, 0.24), rot=ALONG_Y, color=COLD_WHITE)
    p.cyl("class_accent", 0.085, 0.085, 0.046, segs=10, loc=(0.0, -0.005, 0.20), rot=ALONG_Y)
    for tx, tz in ((-0.10, 0.30), (-0.036, 0.34), (0.036, 0.34), (0.10, 0.30)):
        p.cyl("class_accent", 0.038, 0.038, 0.048, segs=8, loc=(tx, -0.006, tz), rot=ALONG_Y)

    pts = [
        Vector((0.0, 0.04, 0.24)),
        Vector((0.14, 0.22, 0.20)),
        Vector((0.06, 0.44, 0.12)),
        Vector((0.18, 0.66, 0.06)),
    ]
    for a_pt, b_pt in zip(pts, pts[1:]):
        p.rod("paint", a_pt, b_pt, 0.028, segs=6, color=CHARCOAL)
    for pt in pts[1:-1]:
        p.ico("paint", 0.030, subdiv=1, loc=tuple(pt), color=CHARCOAL)
    p.ico("class_accent", 0.052, subdiv=1, loc=tuple(pts[-1]))

    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    obj = p.to_object(parent=root)
    common.empty("SocketSticker", loc=(0.0, 0.0, 0.24), parent=root)

    tris = common.tris(obj)
    verts = len(obj.data.vertices)
    draws = len(obj.data.materials)
    print(f"PATCH_HUSK_STICKER {tris:4d}T {verts:4d}V {draws}D")
    assert tris <= 2000 and verts <= 4600 and draws <= 2
    common.export(root, out_path)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = common.args()
    models_root = Path(opts["out"]) if opts["out"] else Path(common.MODELS)
    no_shell = "--no-shell" in argv
    husk_only = "--husk-only" in argv
    if not husk_only:
        OUT.mkdir(parents=True, exist_ok=True)
        build_pilot_patch(
            models_root / "pilot_patch_anim.glb",
            blend_path=OUT / "pilot_patch-rig.blend",
        )
        if not no_shell:
            build_shell_patch(str(models_root / "world_one" / "shell_patch.glb"))
    if husk_only or "--with-husk" in argv:
        build_patch_husk_sticker(str(models_root / "world_one" / "patch_husk_sticker.glb"))


if __name__ == "__main__":
    main()
