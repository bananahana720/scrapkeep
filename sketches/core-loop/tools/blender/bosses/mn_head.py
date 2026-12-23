"""Build mn_head.glb — The Mind's station-clock head, pierced hands, works, and 9 fanned arms.

Contract (mind-parts-list.md):
  - Dial 6.3 across (R=3.15), 21 across with arms fanned, 4.2 deep.
  - Pivot = the axle it turns on (NOT the dial!): works reach 0.2 behind it, dial front is 4.0 before it.
  - Faces Godot +Z (= Blender -Y). All other parts face -Z; this one does not!
  - Moving nodes: Dial, Glass, Hour, Minute (origin on dial middle, axis Z), Arm_1..Arm_9 (same origin)
    each with Lamp_1..Lamp_9 as child. Arms 26 deg apart, Arm_5 straight up, blocks end 10.6 out.
  - Block size 2.4 x 4.6 x 1.0.
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mind_parts_common as C

# Faces Godot +Z = Blender -Y!
DIAL_Y = -3.72


def _make_head_clip(clip_name, obj_kfs):
    for obj, kfs in obj_kfs.items():
        if obj.animation_data is None:
            obj.animation_data_create()
        act = bpy.data.actions.new(name=f"{obj.name}_{clip_name}")
        obj.animation_data.action = act
        for frame, loc, rot in kfs:
            if loc is not None:
                obj.location = loc
                obj.keyframe_insert(data_path="location", frame=frame)
            if rot is not None:
                obj.rotation_euler = rot
                obj.keyframe_insert(data_path="rotation_euler", frame=frame)
        track = obj.animation_data.nla_tracks.new()
        track.name = clip_name
        strip = track.strips.new(clip_name, int(kfs[0][0]), act)
        strip.name = clip_name
        obj.animation_data.action = None


def build_head():
    C.clear_scene()
    # Combat pivot hierarchy: LensRoot (tracks player ball) -> FamilyRecoil (kicks 0.4 m back on blow!) -> head assembly!
    lens_root = C.new_empty("LensRoot")
    recoil = C.new_empty("FamilyRecoil", parent=lens_root)

    # Rear turret-clock works frame at origin (reaches +0.2 in Blender Y = -0.2 behind axle in Godot!)
    bm_frame = bmesh.new()
    C.add_box(bm_frame, (0, -1.65, 0), (4.6, 3.6, 3.4), bevel=0.14)
    for sx in (-2.35, 2.35):
        C.add_box(bm_frame, (sx, -1.65, 0), (0.34, 3.4, 3.6), bevel=0.04)
    C.add_cyl(bm_frame, (0, -2.0, 0), 1.05, 1.05, 3.4, 24, rot_euler=(math.pi * 0.5, 0, 0))
    C.add_box(bm_frame, (0, 0.16, -0.3), (1.8, 0.18, 1.2), bevel=0.03)
    C.make_obj("WorksFrame", bm_frame, "mn_iron", parent=recoil)

    # Exposed brass gear wheels behind the dial (visible from back & sides!)
    bm_gears = bmesh.new()
    for gx, gy, gz, r in ((-1.3, -1.1, 0.8, 1.15), (1.4, -1.8, -0.5, 0.95), (0.0, -0.8, -1.1, 0.82)):
        C.add_toothed_arc(bm_gears, (gx, gy, gz), r * 0.72, r, 0.22, 0, math.tau * 0.99, 16, tooth_h=0.10, axis="X")
    C.make_obj("WorksGears", bm_gears, "mn_brass", parent=recoil)

    # Dial (6.3 across => R=3.15, HOLLOW raised yellow-brass bezel framing a bright CHALKY CREAM ENAMEL face!)
    bm_dial = bmesh.new()
    # Cream enamel dial disc (front face at y = -0.24, completely unobstructed!)
    C.add_cyl(bm_dial, (0, -0.06, 0), 3.04, 3.04, 0.36, 48, rot_euler=(math.pi * 0.5, 0, 0), mat_idx=0)
    # Hollow outer yellow-brass bezel ring (r_in=3.02, r_out=3.26, proud lip y=-0.30)
    b_segs = 48
    r_in, r_out, yb0, yb1 = 3.02, 3.26, 0.12, -0.30
    b_rings = []
    for i in range(b_segs):
        a = math.tau * i / b_segs
        ca, sa = math.cos(a), math.sin(a)
        b_rings.append((
            bm_dial.verts.new((ca * r_in, yb0, sa * r_in)),
            bm_dial.verts.new((ca * r_out, yb0, sa * r_out)),
            bm_dial.verts.new((ca * r_out, yb1, sa * r_out)),
            bm_dial.verts.new((ca * r_in, yb1, sa * r_in)),
        ))
    for i in range(b_segs):
        j = (i + 1) % b_segs
        for k in range(4):
            kn = (k + 1) % 4
            f = bm_dial.faces.new((b_rings[i][k], b_rings[j][k], b_rings[j][kn], b_rings[i][kn]))
            f.material_index = 1
    for h in range(12):
        ha = math.radians(h * 30.0)
        hx, hz = math.sin(ha) * 2.40, math.cos(ha) * 2.40
        w = 0.34 if h % 3 == 0 else 0.20
        if h == 0:
            for ox in (-0.22, 0.22):
                C.add_box(bm_dial, (ox, -0.26, 2.40), (0.18, 0.10, 0.68), mat_idx=2)
        else:
            C.add_box(bm_dial, (hx, -0.26, hz), (w, 0.10, 0.62), rot_euler=(0, ha, 0), mat_idx=2)
    for m_i in range(24):
        ma = math.tau * m_i / 24.0
        C.add_box(bm_dial, (math.sin(ma) * 1.94, -0.25, math.cos(ma) * 1.94), (0.09, 0.08, 0.22), rot_euler=(0, ma, 0), mat_idx=2)
    dial_obj = C.make_obj("Dial", bm_dial, parent=recoil, loc=(0, DIAL_Y, 0))
    dial_obj.data.materials.append(C.mat("mn_enamel"))
    dial_obj.data.materials.append(C.mat("mn_brass"))
    dial_obj.data.materials.append(C.mat("mn_oiled_iron"))

    # Dial glass dome (low opacity in MindSurfaces!)
    bm_g = bmesh.new()
    C.add_cyl(bm_g, (0, -0.43, 0), 2.98, 2.98, 0.03, 36, rot_euler=(math.pi * 0.5, 0, 0))
    C.make_obj("Glass", bm_g, "mn_glass", parent=dial_obj)

    # Hour & Minute hands (dark blued iron, 1/3 wider, proudly ahead of cream dial!)
    bm_hh = bmesh.new()
    C.add_box(bm_hh, (0, -0.31, 0.72), (0.46, 0.11, 1.56), bevel=0.02)
    C.add_box(bm_hh, (0, -0.31, 1.62), (0.78, 0.11, 0.56), bevel=0.02, rot_euler=(0, math.pi * 0.25, 0))
    C.add_cyl(bm_hh, (0, -0.31, 0), 0.44, 0.44, 0.16, 16, rot_euler=(math.pi * 0.5, 0, 0))
    hour_obj = C.make_obj("Hour", bm_hh, "mn_oiled_iron", parent=dial_obj)

    bm_mh = bmesh.new()
    C.add_box(bm_mh, (0, -0.38, 1.15), (0.28, 0.10, 2.48), bevel=0.015)
    C.add_box(bm_mh, (0, -0.38, 2.48), (0.46, 0.10, 0.46), bevel=0.015, rot_euler=(0, math.pi * 0.25, 0))
    C.add_cyl(bm_mh, (0, -0.38, 0), 0.30, 0.30, 0.18, 14, rot_euler=(math.pi * 0.5, 0, 0))
    min_obj = C.make_obj("Minute", bm_mh, "mn_oiled_iron", parent=dial_obj)

    # 9 fanned arms (parented to FamilyRecoil!)
    arms = []
    rest_angs = []
    for i in range(9):
        n = i + 1
        ang = math.radians((i - 4) * 26.0)
        rest_angs.append(ang)
        arm_root = C.new_empty(f"Arm_{n}", parent=recoil, loc=(0, DIAL_Y + 1.95, 0), rot=(0, ang, 0))
        arms.append(arm_root)

        bm_rail = bmesh.new()
        for rx in (-0.42, 0.42):
            C.add_box(bm_rail, (rx, 0, 3.60), (0.26, 0.36, 5.20), bevel=0.025, mat_idx=0)
        C.add_box(bm_rail, (0, 0, 8.30), (2.40, 1.00, 4.60), bevel=0.08, mat_idx=1)
        C.add_box(bm_rail, (0, 0, 10.52), (2.54, 1.14, 0.28), bevel=0.03, mat_idx=0)
        C.add_box(bm_rail, (0, 0, 6.08), (2.54, 1.14, 0.28), bevel=0.03, mat_idx=0)
        for sx in (-1.18, 1.18):
            C.add_box(bm_rail, (sx, -0.02, 8.30), (0.20, 1.12, 4.68), bevel=0.02, mat_idx=0)
        C.add_box(bm_rail, (0, -0.61, 8.30), (1.42, 0.08, 0.10), mat_idx=0)
        C.add_box(bm_rail, (0, -0.61, 7.25), (1.42, 0.08, 0.08), mat_idx=0)
        C.add_box(bm_rail, (0, -0.61, 9.35), (1.42, 0.08, 0.08), mat_idx=0)
        C.add_box(bm_rail, (0, -0.61, 8.30), (0.09, 0.08, 3.24), mat_idx=0)
        arm_obj = C.make_obj(f"Arm_{n}_Body", bm_rail, parent=arm_root)
        arm_obj.data.materials.append(C.mat("mn_iron"))
        arm_obj.data.materials.append(C.mat("mn_enamel"))

        # Unique material slot mn_lamp_n so the fight can turn individual fallen lamps dead (dark, cracked, zero glow)!
        lamp_slot_name = f"mn_lamp_{n}"
        C.SLOT_LOOKS.setdefault(lamp_slot_name, C.SLOT_LOOKS["mn_lamp_lit"])
        bm_lamp = bmesh.new()
        C.add_box(bm_lamp, (0, -0.54, 8.30), (1.35, 0.14, 3.20), bevel=0.03)
        C.make_obj(f"Lamp_{n}", bm_lamp, lamp_slot_name, parent=arm_root)

    # Recoil clips (exact durations from boss_mind_kit.glb: family_strike 0.20 s, recovery 0.40 s)
    # Head faces Godot +Z (Blender -Y), so kicking backward is Blender +Y (+0.40 m)!
    _make_head_clip("family_strike", {
        recoil: [(0, (0.0, 0.0, 0.0), None), (2, (0.0, 0.40, 0.0), None), (6, (0.0, 0.34, 0.0), None)]
    })
    _make_head_clip("recovery", {
        recoil: [(0, (0.0, 0.40, 0.0), None), (12, (0.0, 0.0, 0.0), None)]
    })

    # Three cumulative phase-break clips (1.00 s = 30f each, tearing 2-3 lamp arms loose per phase!)
    # Every fallen arm has its own unique pitch depth (rx spaced >=14 deg -> >=1.8 m Z gap!) AND yaw angle
    # so ZERO fallen arms or panels cut through each other, and the chest stays clear from front & 60 deg L/R!
    broken_p2 = {
        0: ( -6.0, -124.0,  4.0),  # Arm_1 outer left, frontmost plane
        8: ( -4.0,  124.0, -4.0),  # Arm_9 outer right, frontmost plane
        3: (-48.0,  -88.0, -4.0),  # Arm_4 swung far back left (4.4 m deeper than Arm_1!)
    }
    broken_p3 = dict(broken_p2)
    broken_p3.update({
        1: (-20.0, -114.0, -6.0),  # Arm_2 (2.0 m behind Arm_1, 2.6 m ahead of Arm_4)
        7: (-18.0,  114.0,  6.0),  # Arm_8 (2.0 m behind Arm_9)
        5: (-46.0,   88.0,  4.0),  # Arm_6 (3.4 m behind Arm_8)
    })
    broken_p4 = dict(broken_p3)
    broken_p4.update({
        2: (-34.0, -102.0,  5.0),  # Arm_3 (1.6 m behind Arm_2, 1.5 m ahead of Arm_4)
        6: (-32.0,  102.0, -5.0),  # Arm_7 (1.6 m behind Arm_8, 1.6 m ahead of Arm_6)
        4: (-22.0,  -26.0,  7.0),  # Arm_5 top lamp canted crooked
    })

    for cname, prev_map, next_map in (
        ("phase_break",   {},        broken_p2),
        ("phase_break_2", broken_p2, broken_p3),
        ("phase_break_3", broken_p3, broken_p4),
    ):
        d = {}
        for i, arm in enumerate(arms):
            rest = (0.0, rest_angs[i], 0.0)
            p_deg = prev_map.get(i)
            n_deg = next_map.get(i)
            r0 = tuple(math.radians(v) for v in p_deg) if p_deg else rest
            r1 = tuple(math.radians(v) for v in n_deg) if n_deg else rest
            if p_deg != n_deg and n_deg is not None:
                r_over = (r1[0] * 1.08, r1[1] + (0.10 if r1[1] > r0[1] else -0.10), r1[2])
                d[arm] = [(0, None, r0), (14, None, r_over), (22, None, r1), (30, None, r1)]
            else:
                d[arm] = [(0, None, r0), (15, None, (r0[0], r0[1] + 0.0004, r0[2])), (30, None, r1)]
        _make_head_clip(cname, d)

    # final_quiet (2.00 s = 60f): Hour & Minute fall straight down to 6:00; all 9 arms settle in staggered depth planes
    # (rx = -4 .. -58 deg, >=14 deg / >=1.5 m separation!) so zero panels intersect and chest stays clear from front & 60 deg!
    dq = {
        hour_obj: [
            (0, None, (0.0, 0.0, 0.0)),
            (28, None, (0.0, math.radians(192.0), 0.0)),
            (42, None, (0.0, math.radians(176.0), 0.0)),
            (60, None, (0.0, math.radians(180.0), 0.0)),
        ],
        min_obj: [
            (0, None, (0.0, 0.0, 0.0)),
            (22, None, (0.0, math.radians(-198.0), 0.0)),
            (38, None, (0.0, math.radians(-175.0), 0.0)),
            (60, None, (0.0, math.radians(-180.0), 0.0)),
        ],
    }
    quiet_targets = [
        ( -6.0, -124.0,  4.0),  # Arm_1
        (-20.0, -114.0, -6.0),  # Arm_2
        (-34.0, -102.0,  5.0),  # Arm_3
        (-48.0,  -88.0, -4.0),  # Arm_4
        (-58.0,   72.0,  8.0),  # Arm_5 (high back right, clears Arm_6 by 1.2 m+)
        (-46.0,   88.0,  4.0),  # Arm_6
        (-32.0,  102.0, -5.0),  # Arm_7
        (-18.0,  114.0,  6.0),  # Arm_8
        ( -4.0,  124.0, -4.0),  # Arm_9
    ]
    for i, arm in enumerate(arms):
        p_deg = broken_p4.get(i)
        r0 = tuple(math.radians(v) for v in p_deg) if p_deg else (0.0, rest_angs[i], 0.0)
        rx, ry, rz = (math.radians(v) for v in quiet_targets[i])
        dq[arm] = [(0, None, r0), (45, None, (rx * 1.04, ry, rz)), (60, None, (rx, ry, rz))]
    _make_head_clip("final_quiet", dq)

    C.export_glb("mn_head.glb", export_anims=True)


def main():
    build_head()


if __name__ == "__main__":
    main()
