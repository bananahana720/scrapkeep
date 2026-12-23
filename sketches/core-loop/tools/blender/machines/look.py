"""Quick pictures of a machine while it is being built. Never proof: proof is the game.

  blender -b -P look.py -- OUT [--kinds chaser,lobber] [--black] [--poses rest,windup] [--size 480] [--turn 35] [--ball 1] [--without BrutePlate1]
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
import world_one
import world_three
import world_two

ALL = {**world_one.ALL, **world_two.ALL, **world_three.ALL}
argv = sys.argv[sys.argv.index("--") + 1:]
out = argv[0]
opt = dict(zip([a[2:] for a in argv[1::2]], argv[2::2]))
os.makedirs(out, exist_ok=True)
SHOW = {"painted": (0.10, 0.17, 0.16), "steel": (0.55, 0.55, 0.53), "cast": (0.09, 0.09, 0.09), "rust": (0.20, 0.08, 0.04), "rubber": (0.03, 0.03, 0.03),
        "canvas": (0.45, 0.38, 0.27), "timber": (0.28, 0.20, 0.13), "brass": (0.55, 0.36, 0.12), "glass": (0.4, 0.05, 0.03), "rope": (0.35, 0.27, 0.17), "enamel": (0.7, 0.65, 0.5), "number": (0.65, 0.58, 0.42), "stone": (0.40, 0.25, 0.15),
        "silver": (0.36, 0.33, 0.28), "linen": (0.62, 0.55, 0.42), "granite": (0.42, 0.42, 0.41)}
PAINT = {"petrol": (0.10, 0.20, 0.19), "red_lead": (0.33, 0.09, 0.05), "graphite": (0.06, 0.065, 0.07), "cream": (0.65, 0.58, 0.42), "ochre": (0.50, 0.28, 0.07), "slate": (0.17, 0.20, 0.23), "indigo": (0.12, 0.21, 0.36)}
black = opt.get("black") == "1"
size = int(opt.get("size", 480))
scale = float(opt.get("scale", 9.5))
for kind in opt.get("kinds", ",".join(ALL)).split(","):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = ALL[kind]()
    m.build(1, shade=not black)
    print("BUILT", kind, m.tri_count(), m.tri_count(0), flush=True)
    lamps = []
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
        lamps += [(show, i) for i, (k, _) in table.items() if kit.MATERIALS[k] == "glass"]
    # The player's ball beside it: this big, in the machine's own metres.
    if "ball" in opt:
        r = float(opt["ball"])
        bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=r, location=(float(opt.get("ballx", 2.8)), 0.6, r))
        bpy.ops.object.shade_smooth()
        ball = bpy.context.object.data
        paint = ball.color_attributes.new("Show", "FLOAT_COLOR", "POINT")
        for i in range(len(ball.vertices)):
            paint.data[i].color = (0.80, 0.24, 0.03, 1)
    for name in filter(None, opt.get("without", "").split(",")):
        m.objects[name].hide_render = True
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
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = scale
    sc.render.resolution_x = sc.render.resolution_y = size
    for turn in opt.get("turn", "145").split(","):
        g = math.radians(float(turn))
        d = Vector((math.sin(g), -math.cos(g), float(opt.get("rise", 0.2)))).normalized()
        cam.location = Vector((0, float(opt.get("shift", 0)), scale * float(opt.get("middle", 0.42)))) + d * 40
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        for pose in opt.get("poses", "rest").split(","):
            m.strike_pose(pose)
            # Red while it warns, warm the rest of the time. What it throws is gone once it has thrown.
            for show, i in lamps:
                show.data[i].color = (1.0, 0.035, 0.014, 1) if pose in ("gather", "windup", "strike", "charge", "rush", "hurl", "hurled", "haul", "hauling") else (1.0, 0.76, 0.38, 1)
            if "Muzzle" in m.sockets and m.load:
                m.objects[m.load].hide_render = pose in ("strike", "spent")
            sc.render.filepath = os.path.join(out, "%s-%s-%s.png" % (kind, pose, turn))
            bpy.ops.render.render(write_still=True)
