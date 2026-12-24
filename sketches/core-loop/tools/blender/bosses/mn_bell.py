"""Build mn_bell.glb — Hour bell (1.5 m across) in iron yoke with hammer and clip `strike` (0.9 s).

Contract (READY.md from fight builder):
  - Bell 1.5 m across, in iron yoke with hammer.
  - Nodes: Yoke, Bell, Hammer + AnimationPlayer clip `strike` (0.9 s).
  - Bell turns on its hanging pin, Hammer on its own pin, local axis X for both.
  - -Z (Blender +Y) looks at the clock!
  - Clip `strike` (0.9 s = 27 frames at 30 fps): starts with hammer raised 50 deg,
    touches bell at EXACTLY 0.10 s (frame 3)!
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mind_parts_common as C


def build_bell():
    C.clear_scene()
    # Yoke (fixed hanging frame around bell pin at z=0, facing Godot -Z = Blender +Y)
    bm_y = bmesh.new()
    C.add_box(bm_y, (0, 0, 0.34), (1.95, 0.34, 0.24), bevel=0.03)
    for sx in (-0.90, 0.90):
        C.add_box(bm_y, (sx, 0, -0.05), (0.20, 0.28, 0.96), bevel=0.025)
    # Hammer bracket projecting forward toward clock (+Y in Blender)
    C.add_box(bm_y, (0, 0.56, 0.18), (0.26, 1.15, 0.18), bevel=0.02)
    C.add_cyl(bm_y, (0, 1.05, 0.08), 0.10, 0.10, 0.42, 10, rot_euler=(0, math.pi * 0.5, 0))
    yoke = C.make_obj("Yoke", bm_y, "mn_iron")

    # Bell (pivot at top pin z=0, hangs down 1.55 m, mouth 1.50 m across => R=0.75!)
    bm_b = bmesh.new()
    profile = [(0.16, -0.06), (0.24, -0.22), (0.34, -0.52), (0.44, -0.92), (0.60, -1.26), (0.75, -1.48), (0.78, -1.55)]
    segs = 24
    rings = []
    for r, z in profile:
        rings.append([bm_b.verts.new((math.cos(math.tau * i / segs) * r, math.sin(math.tau * i / segs) * r, z)) for i in range(segs)])
    for k in range(len(rings) - 1):
        for i in range(segs):
            j = (i + 1) % segs
            bm_b.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    # Top cap & hanging pin
    bm_b.faces.new(list(reversed(rings[0])))
    C.add_cyl(bm_b, (0, 0, -0.04), 0.10, 0.10, 0.55, 10, rot_euler=(0, math.pi * 0.5, 0))
    bell = C.make_obj("Bell", bm_b, "mn_brass", loc=(0, 0, 0))

    # Hammer (pivot on its pin at (0, 1.05, 0.08), X axis swings down onto bell waist at z=-1.0!)
    bm_h = bmesh.new()
    C.add_box(bm_h, (0, -0.22, -0.58), (0.12, 0.14, 1.18), bevel=0.015, rot_euler=(0.35, 0, 0))
    C.add_cyl(bm_h, (0, -0.46, -1.10), 0.18, 0.18, 0.36, 12, rot_euler=(math.pi * 0.5, 0, 0))
    hammer = C.make_obj("Hammer", bm_h, "mn_oiled_iron", loc=(0, 1.05, 0.08))

    # Clip `strike` (0.9 s = 27 frames @ 30 fps): starts hammer raised 50 deg, touches bell at EXACTLY 0.10 s (frame 3)!
    for obj, kfs in (
        (hammer, [
            (0,  math.radians(-50.0)), # raised 50 deg
            (3,  math.radians(0.0)),   # TOUCH AT 0.10 s!
            (8,  math.radians(-32.0)), # rebound
            (18, math.radians(-16.0)),
            (27, math.radians(-12.0)),
        ]),
        (bell, [
            (0,  0.0),
            (3,  0.0),
            (7,  math.radians(-18.0)), # swings away from clock blow
            (14, math.radians(12.0)),
            (21, math.radians(-6.0)),
            (27, 0.0),
        ]),
    ):
        obj.animation_data_create()
        act = bpy.data.actions.new(name=f"{obj.name}_strike")
        obj.animation_data.action = act
        for f, rx in kfs:
            obj.rotation_euler = (rx, 0.0, 0.0)
            obj.keyframe_insert(data_path="rotation_euler", frame=f)
        track = obj.animation_data.nla_tracks.new()
        track.name = "strike"
        strip = track.strips.new("strike", 0, act)
        strip.name = "strike"
        obj.animation_data.action = None

    C.export_glb("mn_bell.glb", export_anims=True)


def main():
    build_bell()


if __name__ == "__main__":
    main()
