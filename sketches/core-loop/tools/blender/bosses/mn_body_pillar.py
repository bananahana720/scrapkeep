"""Build mn_body.glb and mn_pillar.glb — The Mind's walking punch-clock counter, gauges, and pillar/seats.

Contract (mind-parts-list.md + warning-lamp.md):
  - mn_body.glb: 6.5 x 4.3 x 6.1 (z=2.04..6.36 in Blender), pivot (0,0,0) on floor.
    Card slot at Godot -Z (Blender +Y).
    Nodes: Counter, Roof, Slot, Gauges_0..3 (glass gauge ring hanging at z=1.2..2.2, r=2.3).
    Includes caged 1.2 m WarningLamp & WarningLamp2 (empty at glass middle, -Z toward blow, slot lamp_glass).
  - mn_pillar.glb: bell foot <= 1.1 m high (5.7 across), post <= 1.6 across between 1.2..6.4 up, rises to 22.
    4 folding iron theatre seats Seat_1..4 (Seat_1 at Godot -Z / Blender +Y), 2.9..4.0 out, <= 1.1 high.
    Nodes: Post, Seat_1..4, Bearing_whole, Bearing_torn.
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mind_parts_common as C


def build_body():
    C.clear_scene()
    # Counter (round Bundy time-clock enamel/iron drum from z=2.04..5.45, radius ~2.95)
    bm_c = bmesh.new()
    # Outer ribbed cast-iron frame ring & pressed cream enamel sheet panels (ref: time-clock-04.jpg, steam-boiler-03.jpg)
    C.add_cyl(bm_c, (0, 0, 3.74), 2.86, 2.86, 3.30, 32)
    C.add_cyl(bm_c, (0, 0, 2.18), 3.04, 2.92, 0.28, 32) # bottom flange rim
    C.add_cyl(bm_c, (0, 0, 5.26), 2.96, 3.08, 0.30, 32) # upper cornice
    # 8 vertical riveted iron pilasters around the drum
    for k in range(8):
        a = math.tau * k / 8.0 + math.pi / 8.0
        C.add_box(bm_c, (math.cos(a) * 2.90, math.sin(a) * 2.90, 3.74), (0.34, 0.26, 3.10), bevel=0.03, rot_euler=(0, 0, a))
        for rz in (2.55, 3.35, 4.15, 4.90):
            C.add_box(bm_c, (math.cos(a) * 3.05, math.sin(a) * 3.05, rz), (0.06, 0.06, 0.06), rot_euler=(0, 0, a))
    # Rear brass steam manifold & pipe loops
    for sx in (-1.2, 1.2):
        C.add_cyl(bm_c, (sx, -2.92, 3.65), 0.16, 0.16, 2.40, 10)
    counter = C.make_obj("Counter", bm_c, "mn_iron")

    # Roof ring (z=5.45..6.36, 6.5 across => R=3.25)
    bm_r = bmesh.new()
    C.add_cyl(bm_r, (0, 0, 5.88), 3.25, 3.12, 0.56, 32)
    C.add_cyl(bm_r, (0, 0, 6.24), 3.08, 2.75, 0.24, 32)
    # 12 brass cap bolts around roof rim
    for k in range(12):
        a = math.tau * k / 12.0
        C.add_cyl(bm_r, (math.cos(a) * 3.12, math.sin(a) * 3.12, 6.18), 0.09, 0.07, 0.14, 6)
    C.make_obj("Roof", bm_r, "mn_brass")

    # Card slot housing at Godot -Z (Blender +Y)
    bm_s = bmesh.new()
    C.add_box(bm_s, (0, 3.02, 3.82), (1.42, 0.42, 1.88), bevel=0.06)
    C.add_box(bm_s, (0, 3.24, 3.86), (0.86, 0.10, 0.14), bevel=0.01) # slot mouth lip
    C.add_cyl(bm_s, (0, 3.26, 3.22), 0.18, 0.18, 0.12, 14, rot_euler=(math.pi * 0.5, 0, 0)) # keyhole escutcheon
    C.make_obj("Slot", bm_s, "mn_enamel")

    # 4 glass gauge ring states (Gauges_0 whole .. Gauges_3 all broken; z=1.2..2.2, r=2.3)
    for state in range(4):
        parent = C.new_empty(f"Gauges_{state}")
        bm_frame = bmesh.new()
        bm_glass = bmesh.new()
        bm_dial = bmesh.new()
        for g_i in range(8):
            a = math.tau * g_i / 8.0
            gx, gy, gz = math.cos(a) * 2.30, math.sin(a) * 2.30, 1.72
            broken = g_i < state * 2 + (1 if state == 3 else 0)
            if state == 3:
                broken = True
            # Cast brass gauge housing bezel + connecting manifold pipe up into Counter
            C.add_cyl(bm_frame, (gx, gy, gz), 0.42, 0.42, 0.24, 14, rot_euler=(math.pi * 0.5, 0, a - math.pi * 0.5))
            C.add_cyl(bm_frame, (gx, gy, 2.02), 0.10, 0.10, 0.42, 8)
            if not broken:
                # Intact cream gauge dial + glass + warm glow + needle!
                C.add_cyl(bm_dial, (math.cos(a) * 2.40, math.sin(a) * 2.40, gz), 0.34, 0.34, 0.04, 12,
                          rot_euler=(math.pi * 0.5, 0, a - math.pi * 0.5))
                C.add_cyl(bm_glass, (math.cos(a) * 2.44, math.sin(a) * 2.44, gz), 0.35, 0.35, 0.04, 12,
                          rot_euler=(math.pi * 0.5, 0, a - math.pi * 0.5))
                # Needle bar across face
                C.add_box(bm_frame, (math.cos(a) * 2.46, math.sin(a) * 2.46, gz + 0.04), (0.04, 0.04, 0.24), rot_euler=(0, 0.45, a))
            else:
                # Broken empty bezel with jagged glass splinters around rim!
                for sp in range(3):
                    sa = math.tau * sp / 3.0 + 0.4
                    sx = gx + math.cos(sa) * 0.28 * (-math.sin(a))
                    sy = gy + math.cos(sa) * 0.28 * math.cos(a)
                    C.add_box(bm_glass, (sx, sy, gz + math.sin(sa) * 0.28), (0.14, 0.06, 0.05), rot_euler=(sa, 0.4, a))
        C.make_obj(f"Gauges_{state}_Frame", bm_frame, "mn_brass", parent=parent)
        C.make_obj(f"Gauges_{state}_Glass", bm_glass, "mn_glass", parent=parent)
        if len(bm_dial.verts) > 0:
            C.make_obj(f"Gauges_{state}_Dial", bm_dial, "mn_lamp_lit", parent=parent)
        else:
            bm_dial.free()

    # Two 1.2 m caged boss warning lamps on fixed body above root of attacking tools (warning-lamp.md)
    C.add_warning_lamp(counter, (0.0, 2.95, 5.75), name="WarningLamp", diameter=1.2, facing_godot_neg_z=True)
    C.add_warning_lamp(counter, (2.2, 1.95, 5.75), name="WarningLamp2", diameter=1.2, facing_godot_neg_z=True)

    C.export_glb("mn_body.glb", export_anims=False)


def build_pillar():
    C.clear_scene()
    # Post: bell foot <= 1.1 m high (5.7 across => R=2.85), post <= 1.6 across (R<=0.8) from z=1.2..6.4, rises to 22!
    bm_p = bmesh.new()
    C.add_cyl(bm_p, (0, 0, 0.24), 2.85, 2.45, 0.48, 32)
    C.add_cyl(bm_p, (0, 0, 0.76), 2.25, 1.12, 0.56, 32) # <= 1.04 m high total!
    # Turned cast-iron factory column shaft (diameter 1.48 => R=0.74 < 0.80 limit!)
    C.add_cyl(bm_p, (0, 0, 11.4), 0.74, 0.68, 21.2, 24)
    # Fluted ring collars above z=6.4 up to crown at 22
    for cz in (7.8, 11.8, 16.0, 20.4):
        C.add_cyl(bm_p, (0, 0, cz), 0.96, 0.96, 0.36, 20)
    # Top capital flange meeting the existing CrownFrame
    C.add_cyl(bm_p, (0, 0, 21.7), 1.02, 1.85, 0.65, 24)
    C.make_obj("Post", bm_p, "mn_iron")

    # Four folding iron theatre seats (Seat_1 at Godot -Z = Blender +Y), 2.9..4.0 from center, <= 1.1 high!
    for i in range(4):
        a = math.radians(i * 90.0) # 0 = +Y in Blender = -Z in Godot
        r = 3.42
        sx, sy = -math.sin(a) * r, math.cos(a) * r
        # Origin sits cleanly on the fold hinge at the floor (z=0)!
        bm_s = bmesh.new()
        # Twin pressed-iron cheek brackets
        for x_off in (-0.42, 0.42):
            C.add_box(bm_s, (x_off, 0.0, 0.44), (0.09, 0.52, 0.88), bevel=0.02)
        # Folding seat pan (<= 0.14 thick when folded down flat!)
        C.add_box(bm_s, (0.0, 0.16, 0.52), (0.86, 0.56, 0.10), bevel=0.02)
        # Backrest (total height 1.06 <= 1.10 m)
        C.add_box(bm_s, (0.0, -0.22, 0.84), (0.88, 0.10, 0.46), bevel=0.02, rot_euler=(-0.12, 0, 0))
        slot = "mn_leather" if i == 0 else "mn_iron" # one padded in patched leather per brief!
        C.make_obj(f"Seat_{i + 1}", bm_s, slot, loc=(sx, sy, 0.0), rot=(0.0, 0.0, a))

    # Bearing_whole (phases 1-3: clean crane slewing ring at z=6.35, rollers & bolt circle)
    bm_bw = bmesh.new()
    C.add_cyl(bm_bw, (0, 0, 6.38), 1.55, 1.55, 0.34, 28)
    for k in range(16):
        ka = math.tau * k / 16.0
        C.add_cyl(bm_bw, (math.cos(ka) * 1.42, math.sin(ka) * 1.42, 6.40), 0.11, 0.11, 0.42, 8)
    C.make_obj("Bearing_whole", bm_bw, "mn_brass")

    # Bearing_torn (phase 4: sheared bolts, oil-black bright ring where body turned, snapped cable stubs!)
    bm_bt = bmesh.new()
    C.add_cyl(bm_bt, (0, 0, 6.34), 1.48, 1.38, 0.24, 24)
    for k in range(9):
        ka = math.tau * k / 9.0 + 0.3
        C.add_box(bm_bt, (math.cos(ka) * 1.35, math.sin(ka) * 1.35, 6.50), (0.14, 0.14, 0.28), rot_euler=(0.4, 0.3 * k, ka))
    C.make_obj("Bearing_torn", bm_bt, "mn_oiled_iron")

    C.export_glb("mn_pillar.glb", export_anims=False)


def main():
    build_body()
    build_pillar()


if __name__ == "__main__":
    main()
