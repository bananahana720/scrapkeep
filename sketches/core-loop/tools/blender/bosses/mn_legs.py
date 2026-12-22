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


def build_legs():
    hips, thighs, shins, feet = [], [], [], []
    for idx in range(3):
        n = idx + 1
        ang = math.radians(idx * 120.0) # 0 = Blender +Y (Godot -Z)
        # Pivot Hip_n on the hip circle at z=3.40, local +Y pointing radially outward!
        hx, hy = -math.sin(ang) * HIP_R, math.cos(ang) * HIP_R
        bm_h = bmesh.new()
        # Pierced bolt-flanged walking dragline cam housing (ref: walking-dragline-03.jpg)
        C.add_cyl(bm_h, (0, 0, 0), 0.68, 0.68, 0.72, 16, rot_euler=(0, math.pi * 0.5, 0))
        C.add_cyl(bm_h, (0, 0, 0), 0.42, 0.42, 0.86, 12, rot_euler=(0, math.pi * 0.5, 0))
        # Outer bearing flange ring & bolt ring
        for sgn in (-1.0, 1.0):
            C.add_rivet_row(bm_h, (sgn * 0.37, -0.45, 0.45), (sgn * 0.37, 0.45, 0.45), (sgn, 0, 0), 4, radius=0.045, height=0.06)
            C.add_rivet_row(bm_h, (sgn * 0.37, -0.45, -0.45), (sgn * 0.37, 0.45, -0.45), (sgn, 0, 0), 4, radius=0.045, height=0.06)
        hip = C.make_obj(f"Hip_{n}", bm_h, "mn_iron", loc=(hx, hy, HIP_Z), rot=(0.0, 0.0, ang))
        hips.append(hip)

        # Thigh_n: heavy cast riveted truss beam (length 2.15 m, pivot at hip pin!)
        bm_t = bmesh.new()
        C.add_box(bm_t, (0, 0.38, -1.02), (0.48, 0.62, 2.04), bevel=0.04, rot_euler=(0.32, 0, 0))
        # Raised side gusset ribs + brass pivot boss at knee
        for sgn in (-1.0, 1.0):
            C.add_box(bm_t, (sgn * 0.26, 0.38, -1.02), (0.08, 0.40, 1.92), bevel=0.015, rot_euler=(0.32, 0, 0))
        C.add_cyl(bm_t, (0, 0.72, -1.96), 0.34, 0.34, 0.66, 12, rot_euler=(0, math.pi * 0.5, 0))
        thigh = C.make_obj(f"Thigh_{n}", bm_t, "mn_iron", parent=hip, loc=(0, 0, 0))
        thighs.append(thigh)

        # Shin_n: tapered lower hydraulic/cam leg (pivot at knee, reaches down to floor z=0!)
        bm_s = bmesh.new()
        C.add_box(bm_s, (0, -0.10, -0.66), (0.36, 0.44, 1.32), bevel=0.03, rot_euler=(-0.16, 0, 0))
        C.add_cyl(bm_s, (0, 0.0, -0.02), 0.22, 0.22, 0.76, 10, rot_euler=(0, math.pi * 0.5, 0))
        C.add_cyl(bm_s, (0, -0.20, -1.26), 0.20, 0.20, 0.58, 10, rot_euler=(0, math.pi * 0.5, 0))
        # Oiled hydraulic piston rod alongside shin
        C.add_cyl(bm_s, (0, 0.22, -0.62), 0.09, 0.09, 1.15, 10, rot_euler=(-0.16, 0, 0))
        shin = C.make_obj(f"Shin_{n}", bm_s, "mn_oiled_iron", parent=thigh, loc=(0, 0.72, -1.96))
        shins.append(shin)

        # Foot_n: wide heavy walking dragline shoe (1.4 m across, beveled steel tread pads!)
        bm_f = bmesh.new()
        C.add_box(bm_f, (0, 0.0, -0.10), (1.05, 1.40, 0.18), bevel=0.04)
        C.add_box(bm_f, (0, 0.0, 0.04), (0.68, 0.86, 0.14), bevel=0.03)
        for ty in (-0.48, 0.0, 0.48):
            C.add_box(bm_f, (0, ty, -0.18), (0.98, 0.16, 0.06), bevel=0.01)
        foot = C.make_obj(f"Foot_{n}", bm_f, "mn_brass", parent=shin, loc=(0, -0.20, -1.26))
        feet.append(foot)
    return hips, thighs, shins, feet


def make_clip(name, data):
    for obj, kfs in data.items():
        if obj.animation_data is None:
            obj.animation_data_create()
        act = bpy.data.actions.new(name=f"{obj.name}_{name}")
        obj.animation_data.action = act
        for frame, rot in kfs:
            obj.rotation_euler = (math.radians(rot[0]), math.radians(rot[1]), math.radians(rot[2]))
            obj.keyframe_insert(data_path="rotation_euler", frame=frame)
        track = obj.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, int(kfs[0][0]), act)
        strip.name = name
        obj.animation_data.action = None


def build_animations(hips, thighs, shins, feet):
    stand = (0.0, 0.0, 0.0)
    # folded: thighs flip up along body to ~5.6 m like structural brackets!
    fold_t, fold_s, fold_f = (165.0, 0.0, 0.0), (15.0, 0.0, 0.0), (-90.0, 0.0, 0.0)
    # sit: squats 0.7 m lower, splayed slightly
    sit_t, sit_s, sit_f = (28.0, 0.0, 0.0), (-48.0, 0.0, 0.0), (20.0, 0.0, 0.0)

    for clip_name, f_end, ta, tb, sa, sb, fa, fb in (
        ("folded", 15, fold_t, fold_t, fold_s, fold_s, fold_f, fold_f),
        ("unfold", 36, fold_t, stand, fold_s, stand, fold_f, stand),  # 1.2 s
        ("sit",    45, stand, sit_t, stand, sit_s, stand, sit_f),     # 1.5 s
    ):
        d = {}
        for i in range(3):
            if ta == tb:
                d[thighs[i]] = [(0, ta), (f_end // 2, (ta[0] + 0.05, ta[1], ta[2])), (f_end, tb)]
            else:
                d[thighs[i]] = [(0, ta), (f_end, tb)]
            d[shins[i]]  = [(0, sa), (f_end, sb)]
            d[feet[i]]   = [(0, fa), (f_end, fb)]
        make_clip(clip_name, d)

    # walk (1.2 s tripod limp loop: heavy, slow, a little unsure)
    d_walk = {}
    for i in range(3):
        p = (i * 12) % 36
        d_walk[thighs[i]] = [
            (0, (0, 0, 0)), ((p + 6) % 36, (-18, 0, 0)),
            ((p + 18) % 36, (14, 0, 0)), (36, (0, 0, 0))
        ]
        d_walk[thighs[i]].sort(key=lambda x: x[0])
        d_walk[shins[i]] = [
            (0, (0, 0, 0)), ((p + 6) % 36, (22, 0, 0)),
            ((p + 18) % 36, (-10, 0, 0)), (36, (0, 0, 0))
        ]
        d_walk[shins[i]].sort(key=lambda x: x[0])
        d_walk[feet[i]] = [(0, (0, 0, 0)), (18, (-6, 0, 0)), (36, (0, 0, 0))]
    make_clip("walk", d_walk)


def main():
    C.clear_scene()
    hips, thighs, shins, feet = build_legs()
    build_animations(hips, thighs, shins, feet)
    total = sum(len(o.data.polygons) for o in bpy.context.scene.objects if o.type == "MESH")
    print(f"mn_legs stats: {total} polys")
    C.export_glb("mn_legs.glb", export_anims=True)


if __name__ == "__main__":
    main()
