"""The warning lamp of Gate Crane No. 14: a round lamp on a hoop over its mast.

blender -b --factory-startup --python-exit-code 1 -P crane_lamp.py
Built from the crew machines' kit, so it wears their paint and steel. Its origin is the crane's own (gate_crane.py), and
its glass is a surface of its own, lamp_glass: assets/shaders/beacon_glass.gdshader draws the bulb inside it.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "machines"))
import kit

# The axis of the lamp, over the mast. Foot and top of the glass: the ball looks up at it past the plate on the crane's crown.
AXIS_Y = -0.40
FOOT, TOP = 4.72, 5.46
GLASS_R = 0.42


def at(r, turn, z):
    a = math.radians(turn)
    return Vector((r * math.cos(a), AXIS_Y + r * math.sin(a), z))


bpy.ops.wm.read_factory_settings(use_empty=True)
machine = kit.Machine("crane_lamp")
p = machine.part("CraneLamp")

# Two hoops of pipe, from the sides of the counterweight out round the governor and the crown plate, and in again under the lamp.
for y in (-0.70, -0.10):
    for s in (-1, 1):
        p.tube([(s * 0.42, y, 2.93), (s * 0.98, y, 2.97), (s * 1.09, y, 3.12), (s * 1.09, y, 4.20), (s * 1.00, y, 4.36), (s * 0.26, y, 4.54)], 0.055, 8, "steel", steps=2)
        p.disc((s * 0.475, y, 2.93), (1, 0, 0), 0.12, 0.05, 10, "cast")
        p.disc((s * 1.09, y, 3.55), (0, 0, 1), 0.075, 0.09, 10, "brass")
for s in (-1, 1):
    p.beam((s * 1.09, -0.70, 3.95), (s * 1.09, -0.10, 3.95), 0.05, 0.05, "steel")

axis = Vector((0, AXIS_Y, 0))
# The housing: a cast foot, a cream bowl with a rolled rim, and the dark dish the glass stands in.
p.lathe([(4.46, 0), (4.46, 0.30), (4.50, 0.34), (4.56, 0.34)], axis, None, 20, "cast")
p.lathe([(4.52, 0.33), (4.56, 0.44), (4.64, 0.52), (4.72, 0.545), (4.755, 0.53), (4.755, 0.49)], axis, None, 24, "painted", "cream", smooth=50)
p.lathe([(4.755, 0.49), (FOOT, 0.47), (FOOT, 0.38)], axis, None, 24, "cast")
p.lens = True
p.lathe([(FOOT, GLASS_R), (5.20, GLASS_R), (5.33, 0.395), (5.42, 0.33), (TOP, 0.24)], axis, None, 24, "glass", smooth=80)
p.lens = False
# The lid keeps the rain out. It is small, so that the glass shows from every side and from above.
p.lathe([(5.42, 0.345), (5.42, 0.375), (5.47, 0.385), (5.55, 0.28), (5.60, 0.13), (5.66, 0.12), (5.69, 0.08), (5.69, 0)], axis, None, 20, "painted", "cream", smooth=50)
p.lathe([(5.46, 0.0), (5.42, 0.345)], axis, None, 20, "cast")
# The cage: four bars from the rim to the lid and one ring round them.
for k in range(4):
    turn = 45 + 90 * k
    p.tube([at(0.50, turn, 4.74), at(0.50, turn, 5.20), at(0.47, turn, 5.36), at(0.36, turn, 5.46)], 0.02, 6, "steel", steps=2)
p.tube([at(0.505, a, 5.02) for a in range(0, 360, 18)], 0.016, 5, "steel", close=True)
p.rivets([at(0.535, 22.5 + 45 * k, 4.69) for k in range(8)], (0, 0, 1), 0.022, "steel")
# Its cable runs down one leg.
p.tube([(0.20, AXIS_Y, 4.49), (0.62, -0.62, 4.40), (1.01, -0.62, 4.30), (1.02, -0.62, 3.20), (0.50, -0.56, 2.98)], 0.024, 6, "rubber", steps=3)

root = machine.build()
lamp = machine.objects["CraneLamp"]
lamp.parent = None
bpy.data.objects.remove(root)
bpy.ops.object.select_all(action="DESELECT")
lamp.select_set(True)
out = os.path.join(kit.SKETCH, "assets", "models", "rogues", "crane_lamp.glb")
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=False, export_animations=False,
                          export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="EXPORT", export_normals=True, export_yup=True, export_extras=False)
print("LAMP verts", len(lamp.data.vertices), "tris", len(lamp.data.polygons))
