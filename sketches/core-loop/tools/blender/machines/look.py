"""Quick pictures of a machine while it is being built. Never proof: proof is the game.

  blender -b -P look.py -- OUT [--kinds chaser,lobber] [--black 1] [--poses rest,windup] [--size 480] [--turn 35]

--engine cycles draws on the processor, for a computer without a graphics card.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
import tail_loader
import pourer
import powder_car
import toller
import world_one
import world_three
import world_two

ALL = {**world_one.ALL, **world_two.ALL, **world_three.ALL, **tail_loader.ALL, **toller.ALL, **pourer.ALL, **powder_car.ALL}
argv = sys.argv[sys.argv.index("--") + 1:]
out = argv[0]
opt = dict(zip([a[2:] for a in argv[1::2]], argv[2::2]))
os.makedirs(out, exist_ok=True)
SHOW = {"painted": (0.10, 0.17, 0.16), "steel": (0.55, 0.55, 0.53), "cast": (0.09, 0.09, 0.09), "rust": (0.20, 0.08, 0.04), "rubber": (0.03, 0.03, 0.03),
        "canvas": (0.45, 0.38, 0.27), "timber": (0.28, 0.20, 0.13), "brass": (0.55, 0.36, 0.12), "glass": (0.4, 0.05, 0.03), "rope": (0.35, 0.27, 0.17), "enamel": (0.7, 0.65, 0.5), "number": (0.65, 0.58, 0.42), "stone": (0.40, 0.25, 0.15)}
PAINT = {"petrol": (0.10, 0.20, 0.19), "red_lead": (0.33, 0.09, 0.05), "graphite": (0.06, 0.065, 0.07), "cream": (0.65, 0.58, 0.42), "ochre": (0.50, 0.28, 0.07), "slate": (0.17, 0.20, 0.23)}
black = opt.get("black") == "1"
size = int(opt.get("size", 480))
scale = float(opt.get("scale", 9.5))
for kind in opt.get("kinds", ",".join(ALL)).split(","):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = ALL[kind]()
    m.build(1, shade=not black)
    print("BUILT", kind, m.tri_count(), m.tri_count(0), flush=True)
    for p in m.parts.values():
        mesh = m.objects[p.name].data
        kinds = mesh.uv_layers["Kind"]
        col = mesh.color_attributes["Color"]
        table = {}
        for loop in mesh.loops:
            u, v = kinds.data[loop.index].uv
            table[loop.vertex_index] = (int(u * 16), int((1 - v) * 16))
        show = mesh.color_attributes.new("Show", "FLOAT_COLOR", "POINT")
        for i, (k, c) in table.items():
            base = PAINT[kit.PAINTS[c]] if kit.MATERIALS[k] in ("painted", "enamel") else SHOW[kit.MATERIALS[k]]
            w, sky, oil, _ = col.data[i].color
            edge = 0.55 * w
            show.data[i].color = (*[(b * (1 - edge) + 0.5 * edge) * sky * (1 - 0.6 * oil) for b in base], 1)
        mesh.color_attributes.active_color = show
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT" if black else "STUDIO"
    sc.display.shading.show_shadows = not black
    sc.display.shading.show_cavity = not black
    sc.display.shading.color_type = "SINGLE" if black else "VERTEX"
    sc.display.shading.single_color = (0, 0, 0)
    # The game draws the outside of a face only. So does this.
    sc.display.shading.show_backface_culling = True
    sc.display.render_aa = "16"
    sc.view_settings.view_transform = "Standard"
    sc.world = bpy.data.worlds.new("w")
    sc.render.film_transparent = True
    if opt.get("engine") == "cycles":
        sc.render.engine = "CYCLES"
        sc.cycles.samples = 24
        paint = bpy.data.materials["worn"]
        glass = bpy.data.materials["lamp_glass"]
        for mat in (paint, glass):
            mat.use_nodes = True
            nodes, links = mat.node_tree.nodes, mat.node_tree.links
            nodes.clear()
            skin = nodes.new("ShaderNodeEmission" if black else "ShaderNodeBsdfDiffuse")
            links.new(skin.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
            if black:
                skin.inputs[0].default_value = (0, 0, 0, 1)
            else:
                show = nodes.new("ShaderNodeVertexColor")
                show.layer_name = "Show"
                links.new(show.outputs[0], skin.inputs[0])
        sc.world.use_nodes = True
        sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.85, 1.0, 1)
        sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.7
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        sun.data.energy = 4.0
        sun.rotation_euler = (math.radians(50), 0, math.radians(200))
        sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = scale
    sc.render.resolution_x = sc.render.resolution_y = size
    for turn in opt.get("turn", "145").split(","):
        g = math.radians(float(turn))
        d = Vector((math.sin(g), -math.cos(g), float(opt.get("rise", 0.2)))).normalized()
        cam.location = Vector((0, float(opt.get("shift", 0)), scale * 0.42)) + d * 40
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        for pose in opt.get("poses", "rest").split(","):
            m.strike_pose(pose)
            sc.render.filepath = os.path.join(out, "%s-%s-%s.png" % (kind, pose, turn))
            bpy.ops.render.render(write_still=True)
