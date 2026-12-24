"""Build mn_weight.glb and mn_weight_chain.glb — The Mind's driving drum weights & forged shackle/chain.

Contract (mind-parts-list.md):
  - mn_weight.glb: cylinder 2.4 across, 3.0 high, pivot at middle (0,0,0).
    Hook ring round waist: 3.24 outer, 2.7 inner (mn_guide, readable from 30 m).
    Nodes: Body, Ring, Shackle.
  - mn_weight_chain.glb: 0.4 x 3.6 x 0.4, 4 interlocking links repeating exactly, pivot at bottom middle.
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mind_parts_common as C


def build_weight():
    C.clear_scene()
    bm = bmesh.new()
    # Heavy cast iron drum weight (radius 1.2, height 3.0, chamfered top/bottom with dent bevels!)
    C.add_cyl(bm, (0, 0, 0), 1.20, 1.20, 2.64, 24)
    C.add_cyl(bm, (0, 0, 1.41), 1.20, 1.06, 0.18, 24)
    C.add_cyl(bm, (0, 0, -1.41), 1.06, 1.20, 0.18, 24)
    # Recessed cast ribs & top lifting lug boss
    for rz in (-0.85, 0.85):
        C.add_cyl(bm, (0, 0, rz), 1.24, 1.24, 0.18, 24)
    # Bottom wear/dent collar bands
    C.add_cyl(bm, (0, 0, -1.26), 1.22, 1.24, 0.14, 20)
    # Brass stamp plate facing Godot -Z (Blender +Y)
    C.add_box(bm, (0, 1.22, 0.45), (0.68, 0.08, 0.56), bevel=0.02)
    C.make_obj("Body", bm, "mn_iron")

    # Waist hook ring (measured: outer 3.24 => R=1.62, inner 2.70 => r=1.35) in mn_guide!
    bm_r = bmesh.new()
    segs = 32
    r_in, r_out, half_h = 1.35, 1.62, 0.16
    rings = []
    for i in range(segs):
        a = math.tau * i / segs
        ca, sa = math.cos(a), math.sin(a)
        rings.append((
            bm_r.verts.new((ca * r_in, sa * r_in, -half_h)),
            bm_r.verts.new((ca * r_out, sa * r_out, -half_h)),
            bm_r.verts.new((ca * r_out, sa * r_out, half_h)),
            bm_r.verts.new((ca * r_in, sa * r_in, half_h)),
        ))
    for i in range(segs):
        j = (i + 1) % segs
        for k in range(4):
            kn = (k + 1) % 4
            bm_r.faces.new((rings[i][k], rings[j][k], rings[j][kn], rings[i][kn]))
    # 4 iron gusset lugs joining ring to drum waist
    for k in range(4):
        a = math.tau * k / 4.0 + math.pi * 0.25
        C.add_box(bm_r, (math.cos(a) * 1.28, math.sin(a) * 1.28, 0.0), (0.26, 0.20, 0.24), rot_euler=(0, 0, a))
    C.make_obj("Ring", bm_r, "mn_guide")

    # Forged top crane shackle (ref: crane-hook-00.jpg) seated solidly into top z=1.50
    bm_s = bmesh.new()
    C.add_box(bm_s, (0, 0, 1.56), (0.64, 0.34, 0.30), bevel=0.03)
    C.add_toothed_arc(bm_s, (0, 0, 1.72), 0.20, 0.38, 0.24, 0.0, math.pi, 8, tooth_h=0.0, axis="X")
    C.add_cyl(bm_s, (0, 0, 1.72), 0.10, 0.10, 0.78, 10, rot_euler=(math.pi * 0.5, 0, 0))
    C.make_obj("Shackle", bm_s, "mn_oiled_iron")

    C.export_glb("mn_weight.glb", export_anims=False)


def build_chain():
    C.clear_scene()
    bm = bmesh.new()
    # 4 interlocking links spanning z = 0.0 .. 3.6 m (solidly fused ends, exact 0.9 m pitch!)
    for i in range(4):
        zc = 0.45 + i * 0.90
        rot_z = 0.0 if i % 2 == 0 else math.pi * 0.5
        link_w, r_tube = 0.14, 0.065
        for sgn in (-1.0, 1.0):
            px = sgn * link_w * math.cos(rot_z)
            py = sgn * link_w * math.sin(rot_z)
            C.add_cyl(bm, (px, py, zc), r_tube, r_tube, 0.88, 8)
            ez = zc + sgn * 0.40
            C.add_cyl(bm, (0, 0, ez), r_tube, r_tube, link_w * 2.5, 8,
                      rot_euler=(0, math.pi * 0.5, rot_z))
    C.make_obj("Chain", bm, "mn_oiled_iron")
    C.export_glb("mn_weight_chain.glb", export_anims=False)


def main():
    build_weight()
    build_chain()


if __name__ == "__main__":
    main()
