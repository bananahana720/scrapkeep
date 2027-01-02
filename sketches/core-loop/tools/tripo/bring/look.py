"""Last step before the engine: the bought mesh above, ours in the middle and its triangles below, from four sides, in even light."""
import math

import bpy
from mathutils import Matrix, Vector

from common import RECIPE, work

SIDES = (0, 60, 180, 270)
DOTS = 420


def _take(file, wire):
    bpy.ops.import_scene.gltf(filepath=work(file))
    new = [ob for ob in bpy.context.selected_objects if ob.type == "MESH"]
    if wire:
        mat = bpy.data.materials.new("wire")
        mat.use_nodes = True
        tree = mat.node_tree
        lines = tree.nodes.new("ShaderNodeWireframe")
        lines.use_pixel_size = True
        lines.inputs[0].default_value = 0.6
        mix = tree.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        tree.links.new(lines.outputs[0], mix.inputs["Factor"])
        mix.inputs["A"].default_value, mix.inputs["B"].default_value = (0.6, 0.6, 0.6, 1), (0.02, 0.02, 0.02, 1)
        tree.links.new(mix.outputs["Result"], tree.nodes["Principled BSDF"].inputs["Base Color"])
        for ob in new:
            ob.data.materials.clear()
            ob.data.materials.append(mat)
    return new


def _stand(obs, turn, size, at):
    """Copies, turned, as large as the others."""
    corners = [ob.matrix_world @ Vector(corner) for ob in obs for corner in ob.bound_box]
    low = Vector(min(corner[i] for corner in corners) for i in range(3))
    high = Vector(max(corner[i] for corner in corners) for i in range(3))
    grow = size / max(high - low)
    for ob in obs:
        new = bpy.data.objects.new(ob.name, ob.data)
        bpy.context.scene.collection.objects.link(new)
        new.matrix_world = Matrix.Translation(at) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Scale(grow, 4) @ Matrix.Translation(-(low + high) / 2) @ ob.matrix_world


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rows = [_take("raw.glb", False), _take("out.glb", False), _take("out.glb", True)]
for row, obs in enumerate(rows):
    # The bought one still faces its own way.
    for column, side in enumerate(SIDES):
        turn = math.radians(180 + side + (RECIPE.get("turn", 0) if row == 0 else 0))
        _stand(obs, turn, 1.0, Vector((column * 1.05, 0, -row * 1.05)))
for obs in rows:
    for ob in obs:
        ob.hide_render = True
world = scene.world = bpy.data.worlds.new("even")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.58, 0.62, 1)
for turn, power in (((0.9, 0, 0.6), 3.0), ((1.1, 0, -1.2), 1.0)):
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = power
    sun.rotation_euler = turn
    scene.collection.objects.link(sun)
eye = bpy.data.objects.new("eye", bpy.data.cameras.new("eye"))
eye.data.type = "ORTHO"
eye.data.ortho_scale = 4 * 1.05
eye.location = (1.5 * 1.05, -6, -1.05)
eye.rotation_euler = (math.pi / 2, 0, 0)
scene.collection.objects.link(eye)
scene.camera = eye
scene.render.engine = "CYCLES"
scene.cycles.samples = 12
scene.cycles.use_denoising = False
scene.cycles.max_bounces = 2
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x, scene.render.resolution_y = DOTS * 4, DOTS * 3
scene.render.image_settings.file_format = "JPEG"
scene.render.filepath = work("look.jpg")
bpy.ops.render.render(write_still=True)
