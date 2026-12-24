"""The parts a pilot buys at the racks and carries on the ball, each its own object.

blender -b -P tools/blender/parts_made/parts_made.py -- [--only id,id] and any of
  --out DIR              part_<id>.glb (ball, one mesh per node) and part_<id>_rack.glb (the same object in one mesh, turned finer)
  --flat FILE            every part's triangles as drawn from the front, for outlines.py
  --look DIR --atlas DIR [--size PIXELS] pictures
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from shapes import PARTS  # noqa: E402

BALL_TRIS, RACK_TRIS, GROW_TRIS = 1500, 4000, 600
# Metres in the game for one unit of the drawings. A seat on the ring takes 0.37 wide, 0.37 high and 0.30 deep, and its
# rail lies 0.022 under the seat.
UNIT = 0.0158
WIDE, HIGH, DEEP, CLAMP = 0.3705, 0.3705, 0.301, -0.022


def make(name, fine, shaded=True):
    body = kit.Body(fine)
    PARTS[name](body)
    broken = body.broken_marks()
    made = body.finish(UNIT, shaded, fine)
    count, low, high = {}, [9.0] * 3, [-9.0] * 3
    for node, obj in made.items():
        obj.data.calc_loop_triangles()
        count[node] = len(obj.data.loop_triangles)
        for v in obj.data.vertices:
            for i in range(3):
                low[i], high[i] = min(low[i], v.co[i] + obj.location[i]), max(high[i], v.co[i] + obj.location[i])
    new = sum(n for node, n in count.items() if not node.startswith("Grow"))
    grown = max([n for node, n in count.items() if node.startswith("Grow")] or [0])
    faults = [word for word, bad in (
        ("TRIANGLES", new > (RACK_TRIS if fine else BALL_TRIS)), ("GROWTH TRIANGLES", grown > GROW_TRIS), ("WIDE", max(-low[0], high[0]) > WIDE / 2),
        ("HIGH", high[2] > HIGH), ("DEEP", max(-low[1], high[1]) > DEEP / 2), ("CLAMP", low[2] < CLAMP)) if bad] + broken
    print("MADE %-17s %s %4d triangles, growth %3d, x %.3f..%.3f y %.3f..%.3f z %.3f..%.3f %s" % (
        name, "rack" if fine else "ball", new, grown, low[0], high[0], low[1], high[1], low[2], high[2], "FAULT " + ", ".join(faults) if faults else ""))
    return made


def paint(atlas):
    mat = bpy.data.materials.new("made_part")
    mat.use_nodes = True
    tree = mat.node_tree
    skin = tree.nodes["Principled BSDF"]
    colour = tree.nodes.new("ShaderNodeVertexColor")
    colour.layer_name = "Color"

    def picture(kind):
        node = tree.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(os.path.join(atlas, "made_parts_%s.png" % kind), check_existing=True)
        if kind != "albedo":
            node.image.colorspace_settings.name = "Non-Color"
        return node.outputs["Color"]

    both = tree.nodes.new("ShaderNodeMix")
    both.data_type, both.blend_type = "RGBA", "MULTIPLY"
    both.inputs["Factor"].default_value = 1.0
    tree.links.new(colour.outputs["Color"], both.inputs[6])
    tree.links.new(picture("albedo"), both.inputs[7])
    tree.links.new(both.outputs[2], skin.inputs["Base Color"])
    split = tree.nodes.new("ShaderNodeSeparateColor")
    tree.links.new(picture("orm"), split.inputs["Color"])
    tree.links.new(split.outputs["Green"], skin.inputs["Roughness"])
    tree.links.new(split.outputs["Blue"], skin.inputs["Metallic"])
    relief = tree.nodes.new("ShaderNodeNormalMap")
    tree.links.new(picture("normal"), relief.inputs["Color"])
    tree.links.new(relief.outputs["Normal"], skin.inputs["Normal"])
    return mat


def export(made, path):
    for other in bpy.context.scene.objects:
        other.select_set(other in made.values())
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
                              export_materials="NONE", export_vertex_color="ACTIVE", export_tangents=False, export_animations=False)


def flat(names, path):
    out = {}
    for name in names:
        body = kit.Body(False)
        PARTS[name](body)
        nodes, metals = list(body.nodes), list(kit.METALS)
        body.bm.normal_update()
        out[name] = [[nodes[f[body.of_node]], kit.METALS[metals[f[body.metal]]][0], f.normal.dot(Vector((-0.35, -0.75, 0.55)).normalized()),
                      [[round(c, 3) for c in v.co] for v in f.verts]] for f in body.bm.faces]
    with open(path, "w") as file:
        json.dump(out, file)


def look(names, folder, atlas, size):
    """Four small pictures per part: the rack's from the front and the side, the ball's as new and fully grown."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24 if size > 300 else 10
    scene.cycles.use_denoising = True
    scene.render.threads_mode, scene.render.threads = "FIXED", 4
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.52, 0.60, 0.72, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle, sun.data.color = 3.6, 0.03, (1, 0.93, 0.82)
    sun.rotation_euler = (math.radians(48), 0, math.radians(-35))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 100
    scene.collection.objects.link(cam)
    scene.camera = cam
    metal = paint(atlas)
    front, side = (0.0, -1.55, 0.36), (0.95, -1.05, 0.70)
    for name in names:
        for fine, views in ((True, {"front": front, "side": side}), (False, {"new": side, "grown": side})):
            made = make(name, fine)
            for obj in made.values():
                obj.data.materials.append(metal)
            for view, eye in views.items():
                for node, obj in made.items():
                    obj.hide_render = view != "grown" and kit.later(node)
                cam.location = eye
                cam.rotation_euler = (Vector((0, 0, 0.17)) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
                scene.render.filepath = os.path.join(folder, "%s-%s.png" % (name, view))
                bpy.ops.render.render(write_still=True)
            for obj in made.values():
                bpy.data.objects.remove(obj)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    opts = dict(zip(argv[::2], argv[1::2]))
    names = opts["--only"].split(",") if "--only" in opts else list(PARTS)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "--flat" in opts:
        flat(names, opts["--flat"])
    if "--look" in opts:
        os.makedirs(opts["--look"], exist_ok=True)
        look(names, opts["--look"], opts["--atlas"], int(opts.get("--size", 440)))
    if "--out" in opts:
        os.makedirs(opts["--out"], exist_ok=True)
        for name in names:
            for fine in (False, True):
                made = make(name, fine)
                export(made, os.path.join(opts["--out"], "part_%s%s.glb" % (name, "_rack" if fine else "")))
                for obj in made.values():
                    bpy.data.objects.remove(obj)


main()
