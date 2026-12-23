"""Build mn_card_cabinet.glb, mn_card_cabinet_broken.glb, and mn_card.glb.

Contract (mind-parts-list.md):
  - Green enamelled sheet iron (NO wood!), 3.6 x 3.8 x 1.5, pivot bottom middle.
  - Both long sides (-Z and +Z => Blender +Y and -Y) carry 20 cards (5x4).
  - Whole nodes: Frame, Cards.
  - Broken nodes: Frame_bent (<= 0.4 high lying on floor), Door_L, Door_R.
  - Loose card: 0.7 x 0.05 x 1.0, pivot middle.
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mind_parts_common as C


def build_whole():
    C.clear_scene()
    bm = bmesh.new()
    # Heavy enameled sheet-iron body (3.2 x 1.2 x 3.35) + cornice cap (3.6 x 1.5) + plinth base (3.5 x 1.4)
    C.add_box(bm, (0, 0, 1.72), (3.20, 1.18, 3.24), bevel=0.07)
    C.add_box(bm, (0, 0, 3.48), (3.60, 1.50, 0.36), bevel=0.06) # cornice seated solidly into body top!
    C.add_box(bm, (0, 0, 0.14), (3.50, 1.40, 0.28), bevel=0.04) # plinth seated at z=0
    # Raised vertical & horizontal blue-grey painted iron pocket dividers on both long sides (+Y/-Y)
    for sgn in (-1.0, 1.0):
        for col in range(6):
            x = -1.50 + col * 0.60
            C.add_box(bm, (x, sgn * 0.61, 1.74), (0.06, 0.10, 2.76))
        for row in range(5):
            z = 0.42 + row * 0.68
            C.add_box(bm, (0.0, sgn * 0.61, z), (3.08, 0.09, 0.055))
    # Corner rivets on plinth and cornice (blue-grey iron cabinet, NO wood!)
    C.make_obj("Frame", bm, "mn_iron")

    bm_c = bmesh.new()
    for sgn in (-1.0, 1.0):
        for row in range(4):
            for col in range(5):
                x = -1.20 + col * 0.60
                z = 0.76 + row * 0.68
                C.add_box(bm_c, (x, sgn * 0.60, z), (0.42, 0.08, 0.50), bevel=0.01)
    C.make_obj("Cards", bm_c, "mn_enamel")
    C.export_glb("mn_card_cabinet.glb", export_anims=False)


def build_broken():
    C.clear_scene()
    # Bent collapsed frame strictly <= 0.40 m high!
    bm_f = bmesh.new()
    C.add_box(bm_f, (0.08, 0.0, 0.14), (3.45, 1.42, 0.22), bevel=0.04, rot_euler=(0.04, -0.02, 0.08))
    C.add_box(bm_f, (-0.55, 0.22, 0.24), (1.75, 0.85, 0.14), bevel=0.03, rot_euler=(0.06, 0.08, -0.14))
    C.make_obj("Frame_bent", bm_f, "mn_iron")

    # Loose doors lying nearly flat so the game throws them cleanly outward
    for name, loc, rot in (("Door_L", (-1.15, 0.18, 0.10), (math.pi * 0.5 - 0.06, 0.04, 0.26)),
                           ("Door_R", (1.20, -0.16, 0.10), (math.pi * 0.5 - 0.04, -0.05, -0.22))):
        bm_d = bmesh.new()
        C.add_box(bm_d, (0, 0, 0), (1.58, 0.10, 3.15), bevel=0.03)
        C.add_box(bm_d, (0, 0.06, 0), (1.38, 0.05, 2.85), bevel=0.02)
        C.make_obj(name, bm_d, "mn_iron", loc=loc, rot=rot)
    C.export_glb("mn_card_cabinet_broken.glb", export_anims=False)


def build_card():
    C.clear_scene()
    bm = bmesh.new()
    # Loose card measured: 0.7 x 0.05 x 1.0 (Godot X, Y, Z => Blender X, Z, Y)
    C.add_box(bm, (0, 0, 0), (0.70, 1.00, 0.05), bevel=0.01)
    C.make_obj("Card", bm, "mn_enamel")
    C.export_glb("mn_card.glb", export_anims=False)


def main():
    build_whole()
    build_broken()
    build_card()


if __name__ == "__main__":
    main()
