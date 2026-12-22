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


def build_frame_and_pit():
    # Recessed dark steel pit (1.6 m deep, 8.55 m long) + side bearing pedestals
    bm_pit = bmesh.new()
    # Floor & 4 walls of the recessed pit
    C.add_box(bm_pit, (0, 4.275, -1.58), (6.9, 8.65, 0.14))
    C.add_box(bm_pit, (-3.42, 4.275, -0.82), (0.18, 8.65, 1.56))
    C.add_box(bm_pit, (3.42, 4.275, -0.82), (0.18, 8.65, 1.56))
    C.add_box(bm_pit, (0, -0.05, -0.82), (6.9, 0.18, 1.56))
    C.add_box(bm_pit, (0, 8.55, -0.82), (6.9, 0.18, 1.56))
    # Cross-beams inside pit so looking down feels engineered
    for py in (2.0, 4.2, 6.4):
        C.add_box(bm_pit, (0, py, -1.42), (6.6, 0.24, 0.20))
    pit = C.make_obj("Pit", bm_pit, "mn_oiled_iron")

    bm_frame = bmesh.new()
    # Flush perimeter kerb frame (no lip over 2 cm!)
    C.add_box(bm_frame, (0, -0.14, -0.09), (7.1, 0.28, 0.20))
    C.add_box(bm_frame, (0, 8.68, -0.09), (7.1, 0.28, 0.20))
    for sgn in (-1.0, 1.0):
        C.add_box(bm_frame, (sgn * 3.44, 4.27, -0.09), (0.28, 8.85, 0.20))
        # Cast bearing housings for the quadrant wheel shaft (cleanly recessed beneath shut hatch!)
        C.add_box(bm_frame, (sgn * 2.55, 5.95, -1.16), (0.42, 0.90, 0.72), bevel=0.04)
        C.add_cyl(bm_frame, (sgn * 2.55, 5.95, -0.96), 0.26, 0.26, 0.48, 14, rot_euler=(0, math.pi * 0.5, 0))
    # Hinge pin knuckles along the entry edge (readable even when shut!)
    for hx in (-2.4, -0.8, 0.8, 2.4):
        C.add_cyl(bm_frame, (hx, 0.0, -0.04), 0.09, 0.09, 0.42, 10, rot_euler=(0, math.pi * 0.5, 0))
    # Main drive shaft spanning both quarter wheels
    C.add_cyl(bm_frame, (0.0, 5.95, -0.96), 0.14, 0.14, 5.5, 12, rot_euler=(0, math.pi * 0.5, 0))
    frame = C.make_obj("Frame", bm_frame, "mn_iron")
    return frame, pit


def build_slat_chain():
    parent = None
    slat_objs = []
    cum_z = 0.0
    for idx, (length, rel_ang) in enumerate(SLATS):
        n = idx + 1
        loc = (0.0, 0.0, 0.0) if idx == 0 else (0.0, SLATS[idx - 1][0], 0.0)
        bm = bmesh.new()
        # Riveted steel deck plate (top flush with local z = 0!)
        C.add_box(bm, (0.0, length * 0.5, -0.09), (TOP_W, length - 0.02, 0.18), bevel=0.02)
        # Underside longitudinal stiffener ribs (visible from 5 m looking up after a jump!)
        for rx in (-2.4, -0.8, 0.8, 2.4):
            C.add_box(bm, (rx, length * 0.5, -0.26), (0.18, length - 0.16, 0.20))
        # Hinge knuckles at the forward joint of each slat
        for hx in (-2.1, -0.7, 0.7, 2.1):
            C.add_cyl(bm, (hx, 0.02, -0.06), 0.075, 0.075, 0.34, 8, rot_euler=(0, math.pi * 0.5, 0))
        # Rivet rows across top outer edges (not in ball track middle)
        for sgn in (-1.0, 1.0):
            C.add_rivet_row(bm, (sgn * 2.95, 0.22, 0.0), (sgn * 2.95, length - 0.22, 0.0), (0, 0, 1), 3, radius=0.036, height=0.022)
        slat_obj = C.make_obj(f"Slat_{n}", bm, "mn_iron", parent=parent, loc=loc, rot=(rel_ang, 0.0, 0.0))
        slat_objs.append(slat_obj)

        # Estimate cumulative open height at this slat's middle for exact 45-degree cheek skirt!
        abs_ang = sum(a for _, a in SLATS[:idx + 1])
        h_start = cum_z
        h_end = cum_z + length * math.sin(abs_ang)
        h_mid = 0.5 * (h_start + h_end)
        cum_z = h_end

        # 45-degree flared side cheeks (Cheek_L_n, Cheek_R_n) child of slat
        for side_name, sgn in (("L", -1.0), ("R", 1.0)):
            bm_c = bmesh.new()
            flare = max(0.24, h_mid)
            # Sloped cheek quad from deck edge out 45 degrees down to floor level
            y0, y1 = 0.02, length - 0.02
            p00 = Vector((sgn * TOP_W * 0.5, y0, -0.02))
            p01 = Vector((sgn * TOP_W * 0.5, y1, -0.02))
            p10 = Vector((sgn * (TOP_W * 0.5 + max(0.18, h_start)), y0, -max(0.18, h_start) - 0.02))
            p11 = Vector((sgn * (TOP_W * 0.5 + max(0.18, h_end)), y1, -max(0.18, h_end) - 0.02))
            thick = Vector((-sgn * 0.12, 0, -0.08))
            v = [bm_c.verts.new(p) for p in (p00, p01, p11, p10, p00 + thick, p01 + thick, p11 + thick, p10 + thick)]
            for q in ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)):
                bm_c.faces.new([v[i] for i in q])
            C.add_rivet_row(bm_c, p00.lerp(p10, 0.22), p01.lerp(p11, 0.22), (sgn * 0.7, 0, 0.7), 3, radius=0.032, height=0.024)
            C.make_obj(f"Cheek_{side_name}_{n}", bm_c, "mn_iron", parent=slat_obj)

        # Brass guide chevron flush on top of each slat (Guide_1..4, slot mn_guide)
        bm_g = bmesh.new()
        ym = length * 0.52
        for sgn in (-1.0, 1.0):
            # Angled chevron pointing up the ramp (+Y in Blender = -Z in Godot)
            pts = [
                (0.0, ym + 0.42, 0.004),
                (sgn * 1.95, ym - 0.34, 0.004),
                (sgn * 1.95, ym - 0.74, 0.004),
                (0.0, ym + 0.02, 0.004),
            ]
            top = [bm_g.verts.new((x, y, z + 0.024)) for x, y, z in pts]
            bot = [bm_g.verts.new((x, y, z)) for x, y, z in pts]
            if sgn > 0:
                bm_g.faces.new(top)
                bm_g.faces.new(list(reversed(bot)))
            else:
                bm_g.faces.new(list(reversed(top)))
                bm_g.faces.new(bot)
            for i in range(4):
                j = (i + 1) % 4
                bm_g.faces.new((bot[i], bot[j], top[j], top[i]))
        C.make_obj(f"Guide_{n}", bm_g, "mn_guide", parent=slat_obj)

        parent = slat_obj
    return slat_objs


def build_drive():
    # Two toothed quarter wheels (r=1.22 m) recessed beneath shut hatch, rising cleanly when leaf opens!
    wheels = []
    for side_name, sgn in (("L", -1.0), ("R", 1.0)):
        bm_w = bmesh.new()
        C.add_toothed_arc(bm_w, (0, 0, 0), 0.92, 1.22, 0.24, math.radians(-10), math.radians(100), 11, tooth_h=0.12, axis="X")
        C.add_cyl(bm_w, (0, 0, 0), 0.30, 0.30, 0.34, 14, rot_euler=(0, math.pi * 0.5, 0))
        for sp_deg in (0, 45, 90):
            sa = math.radians(sp_deg)
            C.add_box(bm_w, (0, math.cos(sa) * 0.54, math.sin(sa) * 0.54), (0.18, 0.88, 0.16), rot_euler=(sa, 0, 0))
        C.add_cyl(bm_w, (0, 0, 0), 0.18, 0.18, 0.42, 12, rot_euler=(0, math.pi * 0.5, 0))
        w_obj = C.make_obj(f"Wheel_{side_name}", bm_w, "mn_brass", loc=(sgn * 2.2, 5.95, -0.96))
        wheels.append(w_obj)

    # Twin push rod connecting shaft/wheel up to underside of Slat_3 (tucks flat beneath shut hatch!)
    bm_r = bmesh.new()
    for sgn in (-1.0, 1.0):
        C.add_cyl(bm_r, (sgn * 1.65, 0.0, 0.72), 0.08, 0.08, 1.48, 10)
        C.add_box(bm_r, (sgn * 1.65, 0.0, 0.0), (0.22, 0.24, 0.24), bevel=0.02)
        C.add_box(bm_r, (sgn * 1.65, 0.0, 1.44), (0.22, 0.24, 0.24), bevel=0.02)
    rod = C.make_obj("Rod", bm_r, "mn_oiled_iron", loc=(0.0, 5.15, -0.96), rot=(-0.22, 0.0, 0.0))

    # Heavy cast counterweight block hanging at the back of the pit (sinks as leaf rises!)
    bm_cw = bmesh.new()
    C.add_box(bm_cw, (0.0, 0.0, 0.0), (4.8, 0.95, 0.62), bevel=0.05)
    for cx in (-1.8, -0.6, 0.6, 1.8):
        C.add_box(bm_cw, (cx, 0.0, 0.34), (0.22, 0.65, 0.14), bevel=0.02)
    cw = C.make_obj("Counterweight", bm_cw, "mn_iron", loc=(0.0, 7.65, -1.10))
    return wheels, rod, cw


def key_pose(obj, frame, loc=None, rot=None):
    if loc is not None:
        obj.location = loc
        obj.keyframe_insert(data_path="location", frame=frame)
    if rot is not None:
        obj.rotation_euler = rot
        obj.keyframe_insert(data_path="rotation_euler", frame=frame)


def make_clip(name, objs_actions):
    """Create a named Action on each animated object and push to its NLA track so glTF exports clean clips."""
    for obj, keyframes in objs_actions.items():
        if obj.animation_data is None:
            obj.animation_data_create()
        act = bpy.data.actions.new(name=f"{obj.name}_{name}")
        obj.animation_data.action = act
        for frame, loc, rot in keyframes:
            key_pose(obj, frame, loc=loc, rot=rot)
        track = obj.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, int(keyframes[0][0]), act)
        strip.name = name
        obj.animation_data.action = None


def build_animations(slats, wheels, rod, cw):
    # Note: open pose stays the REST pose (frame 0 exported default looks open and reads immediately!)
    open_rots = [a for _, a in SLATS]
    for clip_name, f_start, f_end, closed_a, closed_b in (
        ("open", 0, 15, False, False),
        ("shut", 0, 15, True, True),
        ("rise", 0, 48, True, False), # 1.6 s at 30 fps
    ):
        data = {}
        for i, s in enumerate(slats):
            ra = 0.0 if closed_a else open_rots[i]
            rb = 0.0 if closed_b else open_rots[i]
            if abs(ra - rb) < 1e-6:
                data[s] = [(f_start, None, (ra, 0.0, 0.0)), (f_end // 2, None, (ra + 0.0005, 0.0, 0.0)), (f_end, None, (rb, 0.0, 0.0))]
            else:
                data[s] = [(f_start, None, (ra, 0.0, 0.0)), (f_end, None, (rb, 0.0, 0.0))]
        for w in wheels:
            wa = -1.65 if closed_a else -0.45
            wb = -1.65 if closed_b else -0.45
            data[w] = [(f_start, None, (wa, 0.0, 0.0)), (f_end, None, (wb, 0.0, 0.0))]
        data[rod] = [
            (f_start, (0.0, 5.15, -1.05 if closed_a else -0.62), (-1.45 if closed_a else -0.22, 0.0, 0.0)),
            (f_end,   (0.0, 5.15, -1.05 if closed_b else -0.62), (-1.45 if closed_b else -0.22, 0.0, 0.0)),
        ]
        data[cw] = [
            (f_start, (0.0, 7.65, -0.60 if closed_a else -1.15), None),
            (f_end,   (0.0, 7.65, -0.60 if closed_b else -1.15), None),
        ]
        make_clip(clip_name, data)


def main():
    C.clear_scene()
    build_frame_and_pit()
    slats = build_slat_chain()
    wheels, rod, cw = build_drive()
    build_animations(slats, wheels, rod, cw)
    total_tris = sum(len(o.data.polygons) for o in bpy.context.scene.objects if o.type == "MESH")
    print(f"mn_ramp stats: {total_tris} polys/quads across {len(bpy.context.scene.objects)} objects")
    C.export_glb("mn_ramp.glb", export_anims=True)


if __name__ == "__main__":
    main()
