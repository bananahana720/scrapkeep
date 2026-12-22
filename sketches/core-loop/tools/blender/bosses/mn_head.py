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


def build_head():
    C.clear_scene()
    # Rear turret-clock works frame at origin (reaches +0.2 in Blender Y = -0.2 behind axle in Godot!)
    bm_frame = bmesh.new()
    C.add_box(bm_frame, (0, -1.65, 0), (4.6, 3.6, 3.4), bevel=0.14)
    # Cast side ribs & bearing bosses (turret-clock-00.jpg)
    for sx in (-2.35, 2.35):
        C.add_box(bm_frame, (sx, -1.65, 0), (0.34, 3.4, 3.6), bevel=0.04)
    # Brass axle drum connecting works to dial
    C.add_cyl(bm_frame, (0, -2.0, 0), 1.05, 1.05, 3.4, 24, rot_euler=(math.pi * 0.5, 0, 0))
    # Rear punch-clock slot & worn brass plate on back (+Y in Blender = -Z in Godot)
    C.add_box(bm_frame, (0, 0.16, -0.3), (1.8, 0.18, 1.2), bevel=0.03)
    C.make_obj("WorksFrame", bm_frame, "mn_iron")

    # Exposed brass gear wheels behind the dial (visible from back & sides!)
    bm_gears = bmesh.new()
    for gx, gy, gz, r in ((-1.3, -1.1, 0.8, 1.15), (1.4, -1.8, -0.5, 0.95), (0.0, -0.8, -1.1, 0.82)):
        C.add_toothed_arc(bm_gears, (gx, gy, gz), r * 0.72, r, 0.22, 0, math.tau * 0.99, 16, tooth_h=0.10, axis="X")
    C.make_obj("WorksGears", bm_gears, "mn_brass")

    # Dial (6.3 across => R=3.15, raised brass bezel + 12 raised hour bars + cream enamel face!)
    bm_dial = bmesh.new()
    C.add_cyl(bm_dial, (0, 0, 0), 3.15, 3.15, 0.36, 48, rot_euler=(math.pi * 0.5, 0, 0), mat_idx=0)
    # Outer brass rim collar
    C.add_toothed_arc(bm_dial, (0, -0.14, 0), 2.86, 3.22, 0.42, 0, math.tau, 32, tooth_h=0.0, axis="X", mat_idx=1) if False else None
    C.add_cyl(bm_dial, (0, -0.12, 0), 3.22, 3.18, 0.28, 48, rot_euler=(math.pi * 0.5, 0, 0), mat_idx=1)
    # 12 raised hour marks (dark oiled iron bars on cream enamel dial, double bar at XII for instant readability!)
    for h in range(12):
        ha = math.radians(h * 30.0)
        hx, hz = math.sin(ha) * 2.42, math.cos(ha) * 2.42
        w = 0.26 if h % 3 == 0 else 0.14
        if h == 0:
            for ox in (-0.18, 0.18):
                C.add_box(bm_dial, (ox, -0.22, 2.42), (0.14, 0.12, 0.62), mat_idx=2)
        else:
            C.add_box(bm_dial, (hx, -0.22, hz), (w, 0.12, 0.56), rot_euler=(0, ha, 0), mat_idx=2)
    # Recessed brass inner chapter ring separating center from hour marks
    for m_i in range(24):
        ma = math.tau * m_i / 24.0
        C.add_box(bm_dial, (math.sin(ma) * 1.98, -0.21, math.cos(ma) * 1.98), (0.06, 0.08, 0.16), rot_euler=(0, ma, 0), mat_idx=2)
    dial_obj = C.make_obj("Dial", bm_dial, loc=(0, DIAL_Y, 0))
    dial_obj.data.materials.append(C.mat("mn_enamel"))
    dial_obj.data.materials.append(C.mat("mn_brass"))
    dial_obj.data.materials.append(C.mat("mn_oiled_iron"))

    # Dial glass dome sitting just ahead of the hands
    bm_g = bmesh.new()
    C.add_cyl(bm_g, (0, -0.34, 0), 2.94, 2.94, 0.06, 36, rot_euler=(math.pi * 0.5, 0, 0))
    C.make_obj("Glass", bm_g, "mn_glass", parent=dial_obj)

    # Hour hand (pierced broad brass pointer, pivot at dial center!)
    bm_hh = bmesh.new()
    C.add_box(bm_hh, (0, -0.24, 0.72), (0.34, 0.09, 1.56), bevel=0.02)
    C.add_box(bm_hh, (0, -0.24, 1.62), (0.58, 0.09, 0.42), bevel=0.02, rot_euler=(0, math.pi * 0.25, 0))
    C.add_cyl(bm_hh, (0, -0.24, 0), 0.36, 0.36, 0.14, 14, rot_euler=(math.pi * 0.5, 0, 0))
    C.make_obj("Hour", bm_hh, "mn_oiled_iron", parent=dial_obj)

    # Minute hand (longer pierced lancet hand!)
    bm_mh = bmesh.new()
    C.add_box(bm_mh, (0, -0.30, 1.15), (0.20, 0.08, 2.48), bevel=0.015)
    C.add_box(bm_mh, (0, -0.30, 2.48), (0.34, 0.08, 0.34), bevel=0.015, rot_euler=(0, math.pi * 0.25, 0))
    C.add_cyl(bm_mh, (0, -0.30, 0), 0.26, 0.26, 0.16, 12, rot_euler=(math.pi * 0.5, 0, 0))
    C.make_obj("Minute", bm_mh, "mn_brass", parent=dial_obj)

    # 9 fanned arms (26 deg apart, Arm_5 straight up, blocks end 10.6 out, block 2.4 x 4.6 x 1.0)
    # Placed behind dial face (Blender Y = -1.75) so swinging arms never clip the dial!
    for i in range(9):
        n = i + 1
        ang = math.radians((i - 4) * 26.0) # 0 = straight up (+Z in Blender)
        arm_root = C.new_empty(f"Arm_{n}", loc=(0, DIAL_Y + 1.95, 0), rot=(0, ang, 0))

        bm_rail = bmesh.new()
        # Twin brass sliding rails reaching solidly from central drum (z=1.0) out into enamel block (z=6.2)
        for rx in (-0.42, 0.42):
            C.add_box(bm_rail, (rx, 0, 3.60), (0.26, 0.36, 5.20), bevel=0.025)
        # Enamel housing block (measured: 2.4 wide x 4.6 long x 1.0 deep, ending at z=10.6!)
        C.add_box(bm_rail, (0, 0, 8.30), (2.40, 1.00, 4.60), bevel=0.08, mat_idx=1)
        # Cast-iron frame border caps
        C.add_box(bm_rail, (0, 0, 10.52), (2.52, 1.12, 0.26), bevel=0.03, mat_idx=0)
        C.add_box(bm_rail, (0, 0, 6.08), (2.52, 1.12, 0.26), bevel=0.03, mat_idx=0)
        arm_obj = C.make_obj(f"Arm_{n}_Body", bm_rail, parent=arm_root)
        arm_obj.data.materials.append(C.mat("mn_brass"))
        arm_obj.data.materials.append(C.mat("mn_enamel"))

        # Lamp_n child on the front of the block (Blender -Y = Godot +Z, dimmable slot mn_lamp_lit!)
        bm_lamp = bmesh.new()
        C.add_box(bm_lamp, (0, -0.54, 8.30), (1.35, 0.14, 3.20), bevel=0.03)
        C.make_obj(f"Lamp_{n}", bm_lamp, "mn_lamp_lit", parent=arm_root)
        # Cast-iron frosted-glass mullion bars across each lamp panel (reads as lantern, not white card!)
        bm_mull = bmesh.new()
        C.add_box(bm_mull, (0, -0.61, 8.30), (1.42, 0.08, 0.10))
        C.add_box(bm_mull, (0, -0.61, 7.25), (1.42, 0.08, 0.08))
        C.add_box(bm_mull, (0, -0.61, 9.35), (1.42, 0.08, 0.08))
        C.add_box(bm_mull, (0, -0.61, 8.30), (0.09, 0.08, 3.24))
        C.make_obj(f"LampMullion_{n}", bm_mull, "mn_oiled_iron", parent=arm_root)

    C.export_glb("mn_head.glb", export_anims=False)


def main():
    build_head()


if __name__ == "__main__":
    main()
