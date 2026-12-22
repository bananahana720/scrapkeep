"""Render black-shape silhouettes of the 5 World 2 camp machines side by side at 30 m.

Uses Blender Cycles CPU (2 threads) with an unlit flat dark silhouette shader against a
bright pale sky so every negative space, arm, screw, saw tooth, flywheel spoke, and roof
eave reads ruthlessly before final polish. Also puts a 2 m ball stand-in beside the row.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/render_silhouettes.py -- \
      --out artifacts/local/dig-machines/silhouettes_30m.png
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
MODELS = os.path.join(SKETCH, "assets", "models", "world_two")

NAMES = [
    "camp_burrower",
    "camp_prop_crew",
    "camp_drill_crew",
    "camp_pit_jaw",
    "camp_lamp_swarm",
]


def parse_out():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = os.path.join(SKETCH, "artifacts", "local", "dig-machines", "silhouettes_30m.png")
    for i in range(len(argv) - 1):
        if argv[i] == "--out":
            out = argv[i + 1]
    return out


def make_flat(name, rgb):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (*rgb, 1.0)
    em.inputs["Strength"].default_value = 1.0
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return mat


def main():
    out_path = parse_out()
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 8
    scene.cycles.use_denoising = False
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 720
    scene.view_settings.view_transform = "Standard"

    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.94, 0.92, 0.87, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    scene.world = world

    black = make_flat("Silhouette", (0.04, 0.04, 0.05))
    ground_mat = make_flat("Ground", (0.80, 0.78, 0.74))

    # Row spacing: 2 m ball stand-in at left + 5 machines along X, turned 38 deg so front + side profiles both read!
    xs = [-19.0, -9.5, 0.0, 9.5, 19.0]
    for name, x in zip(NAMES, xs):
        path = os.path.join(MODELS, name + ".glb")
        if not os.path.exists(path):
            print("MISSING", path)
            continue
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        added = [o for o in bpy.data.objects if o not in before]
        roots = [o for o in added if o.parent is None]
        for r in roots:
            r.rotation_mode = "XYZ"
            r.location.x += x
            # Turn around Blender Z so side features (screw, drill arms, spoked flywheel, open cabin, saw) read clearly!
            r.rotation_euler.z = math.radians(-38.0)
        for o in added:
            if o.type == "MESH":
                o.data.materials.clear()
                o.data.materials.append(black)

    # 2 m ball stand-in for scale on the far left
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, segments=16, ring_count=12, location=(-25.0, 0.0, 1.0))
    ball = bpy.context.active_object
    ball.data.materials.append(black)

    bpy.ops.mesh.primitive_plane_add(size=220.0, location=(0.0, 0.0, 0.0))
    gnd = bpy.context.active_object
    gnd.data.materials.append(ground_mat)

    # Pull back slightly so all 5 + 2 m ball fit comfortably with margin at 30 m equivalent perspective
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 24.0
    cam = bpy.data.objects.new("Cam", cam_data)
    cam.location = Vector((-2.0, -34.0, 4.6))
    cam.rotation_euler = (Vector((-2.0, 0.0, 2.8)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam

    scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)
    print("SILHOUETTE", out_path)


if __name__ == "__main__":
    main()
