"""The warning lamps of the rogues: one lamp for all of them, each on brackets of its own.

A recipe makes a kit.Machine with one part, builds the brackets, calls head() and then export(). Origin and scale are the
rogue's own. The glass is a surface of its own, lamp_glass: assets/shaders/beacon_glass.gdshader draws the bulb inside it.
src/combat/rogue.gd is told where: the bulb BULB over the foot of the glass, on the axis of the lamp.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "machines"))
import kit

GLASS_R = 0.42
# How high the glass stands, and its bulb in it.
GLASS, BULB = 0.74, 0.38


def start(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    machine = kit.Machine(name)
    return machine, machine.part("RogueLamp")


def head(p, axis, foot):
    """The lamp itself, on the axis (x, y) with the foot of its glass at this height. It reaches 0.26 m below that."""
    middle = Vector((axis[0], axis[1], 0))

    def at(r, turn, z):
        a = math.radians(turn)
        return Vector((middle.x + r * math.cos(a), middle.y + r * math.sin(a), foot + z))

    def turned(profile, *look, **how):
        p.lathe([(foot + z, r) for z, r in profile], middle, None, *look, **how)

    # The housing: a cast foot, a cream bowl with a rolled rim, and the dark dish the glass stands in.
    turned([(-0.26, 0), (-0.26, 0.30), (-0.22, 0.34), (-0.16, 0.34)], 20, "cast")
    turned([(-0.20, 0.33), (-0.16, 0.44), (-0.08, 0.52), (0.0, 0.545), (0.035, 0.53), (0.035, 0.49)], 20, "painted", "cream", smooth=50)
    turned([(0.035, 0.49), (0.0, 0.47), (0.0, 0.38)], 20, "cast")
    p.lens = True
    turned([(0.0, GLASS_R), (0.48, GLASS_R), (0.61, 0.395), (0.70, 0.33), (GLASS, 0.24)], 24, "glass", smooth=80)
    p.lens = False
    # The lid keeps the rain out. It is small, so that the glass shows from every side and from above.
    turned([(0.70, 0.345), (0.70, 0.375), (0.75, 0.385), (0.83, 0.28), (0.88, 0.13), (0.94, 0.12), (0.97, 0.08), (0.97, 0)], 20, "painted", "cream", smooth=50)
    turned([(0.74, 0.0), (0.70, 0.345)], 20, "cast")
    # The cage: four bars from the rim to the lid and one ring round them.
    for k in range(4):
        turn = 45 + 90 * k
        p.tube([at(0.50, turn, 0.02), at(0.50, turn, 0.48), at(0.47, turn, 0.64), at(0.36, turn, 0.74)], 0.02, 4, "steel", steps=1)
    p.tube([at(0.505, a, 0.30) for a in range(0, 360, 24)], 0.016, 4, "steel", close=True)
    p.rivets([at(0.535, 22.5 + 45 * k, -0.03) for k in range(8)], (0, 0, 1), 0.022, "steel", segs=4)


def export(machine, name):
    root = machine.build()
    lamp = machine.objects["RogueLamp"]
    lamp.parent = None
    bpy.data.objects.remove(root)
    bpy.ops.object.select_all(action="DESELECT")
    lamp.select_set(True)
    out = os.path.join(kit.SKETCH, "assets", "models", "rogues", name + ".glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=False, export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="EXPORT", export_normals=True, export_yup=True, export_extras=False)
    print("LAMP", name, "verts", len(lamp.data.vertices), "tris", len(lamp.data.polygons))
