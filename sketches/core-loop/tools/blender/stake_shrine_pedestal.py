"""Hydraulic shrine pedestal for stake_devices.gd ("blood_shrine"), inspired by Hero #2 in
assets/concepts/salvage_heroes_sheet.jpg.

blender --background --python tools/blender/stake_shrine_pedestal.py -- [--out-dir DIR] [--preview DIR]

stake_shrine_pedestal.glb: origin at base center (0,0,0), Godot +Y up, Godot +Z front (Blender -Y).
Fits the 1.6 x 2.4 x 1.6 collider footprint:
  - Stepped chamfered steel cruciform base (y = 0.0 .. 0.42 m, ~2.12 m span)
  - Four sloped corner buttresses framing a recessed front glass core window (y = 0.42 .. 1.98 m)
  - Riveted brow band & iron-oxide spoked handwheel valve on the right cheek (+X)
  - Recessed louver vent on the left cheek (-X)
  - Flat top collar deck at y = 2.40 m (socket_basin) framed by twin ribbed pneumatic pistons at the back
    so the shrine's floating tool sits visibly centered between them (display_tool at y = 2.71 m).

Two material slots (2 draws):
  - shrine_metal: vertex-coloured weathered steel/iron/brass/oxide (rough 0.42, metal 0.72)
  - shrine_glow: emissive core chamber & top pool insert (warm hazard-amber/orange for blood_shrine)
"""
import argparse
import contextlib
import hashlib
import json
import math
import os
import sys

import bmesh
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import common
import grapple_rigs as gr
import polish
from grapple_rigs import X, Y, Z, Rig, frame
from mathutils import Vector

common.SLOTS.setdefault("shrine_metal", {"vc": True, "rough": 0.42, "metal": 0.72})
common.SLOTS.setdefault("shrine_glow", {"color": "ff6e3a", "emit": 2.4, "rough": 0.25})

CAP = {"tris": 4000, "verts": 8900, "draws": 2}

STEEL = common.mix("bone", "petrol", 0.38)
STEEL_LIGHT = common.mix("bone", gr.STEEL, 0.45)
STEEL_DARK = common.mix("charcoal", gr.STEEL, 0.32)
IRON = common.mix("charcoal", gr.STEEL, 0.18)
OXIDE = "oxide"
COPPER = "copper"
BRASS = common.mix("brass", "copper", 0.20)
PETROL = common.mix("petrol", "charcoal", 0.15)


class Kit(Rig):
    @contextlib.contextmanager
    def using(self, slot):
        prev, self.slot = self.slot, slot
        try:
            yield
        finally:
            self.slot = prev


def bolt(k, at, normal, r=0.032, h=0.032, color=BRASS):
    n = Vector(normal).normalized()
    at = Vector(at)
    k.cyl(at - n * h * 0.25, at + n * h, r, 6, color)


def build_base(k):
    with k.using("shrine_metal"):
        # Stepped octagonal plinth + heavy cruciform pads
        k.lathe(
            frame((0, 0, 0), Z),
            [(0.0, 1.08), (0.14, 1.08), (0.20, 0.98), (0.34, 0.94), (0.40, 0.86)],
            8,
            [IRON, STEEL_DARK, STEEL, STEEL_DARK],
        )
        for q in range(4):
            ang = q * math.pi / 2
            d = Vector((math.cos(ang), math.sin(ang), 0))
            t = Z.cross(d)
            k.obox(d * 0.86 + Vector((0, 0, 0.17)), (d, t, Z), (0.48, 0.72, 0.34), STEEL_DARK)
            k.obox(d * 0.94 + Vector((0, 0, 0.06)), (d, t, Z), (0.56, 0.82, 0.12), IRON)


def build_body(k):
    with k.using("shrine_metal"):
        # Central armored block (recessed slightly so buttresses pop)
        k.box((0, 0, 1.24), (1.38, 1.32, 1.68), PETROL)
        # Beveled upper shoulder cap deck + dark iron mounting pad
        k.box((0, 0, 2.22), (1.58, 1.48, 0.30), STEEL)
        k.box((0, 0, 2.40), (1.30, 1.22, 0.08), IRON)
        # Raised iron collar framing the recessed top glow pool
        k.part.ring("shrine_metal", 0.34, 0.48, 0.12, 10, loc=(0, 0, 2.45), color=STEEL_DARK)
        # Stepped shoulder louver ramps on left/right front cheeks
        for sx in (-1, 1):
            k.box((sx * 0.50, -0.44, 2.42), (0.34, 0.34, 0.09), STEEL_LIGHT)
        # Four sloped corner buttresses (sharp-edged machined armor slabs)
        for sx in (-1, 1):
            for sy in (-1, 1):
                a = Vector((sx * 0.84, sy * 0.80, 0.32))
                b = Vector((sx * 0.64, sy * 0.60, 2.16))
                k.beam(a, b, 0.28, 0.26, STEEL, up=Vector((sx, -sy, 0)))
                # Heavy iron foot shoe at base of each buttress
                k.box((sx * 0.84, sy * 0.80, 0.38), (0.40, 0.38, 0.22), STEEL_DARK)
                # Diagonal cap bracket at shoulder
                k.box((sx * 0.64, sy * 0.60, 2.14), (0.32, 0.30, 0.16), STEEL_DARK)
        # Front (Godot +Z = Blender -Y) core chamber framing arch & brow plate
        k.box((0, -0.70, 0.56), (0.86, 0.26, 0.28), STEEL_LIGHT)
        k.box((0, -0.72, 1.56), (0.94, 0.26, 0.24), COPPER)
        for sx in (-0.36, 0.36):
            k.box((sx, -0.72, 1.06), (0.16, 0.24, 0.88), STEEL_LIGHT)
        # Brow rivets along the front band (leaving clean flat space above at z=1.62)
        for bx in (-0.34, -0.17, 0.0, 0.17, 0.34):
            bolt(k, (bx, -0.85, 1.56), -Y, r=0.024, h=0.026, color=BRASS)
        # Right cheek (+X): spoked iron-oxide valve handwheel (clean manifold offsets)
        k.cyl((0.66, -0.05, 1.06), (0.91, -0.05, 1.06), 0.12, 8, COPPER)
        k.cyl((0.89, -0.05, 1.06), (1.03, -0.05, 1.06), 0.065, 8, BRASS)
        k.torus((0.97, -0.05, 1.06), X, 0.27, 0.038, 14, 6, OXIDE)
        with k.part.region(bevel=0):
            for i in range(4):
                a = i * math.pi / 2 + math.pi / 4
                d = Vector((0, math.cos(a), math.sin(a)))
                ctr = Vector((0.97, -0.05, 1.06))
                k.cyl(ctr + d * 0.055, ctr + d * 0.245, 0.022, 6, OXIDE)
        # Left cheek (-X): recessed intake louver grille
        k.box((-0.70, -0.05, 1.12), (0.12, 0.68, 0.82), IRON)
        for i in range(4):
            k.box((-0.76, -0.05, 0.86 + i * 0.18), (0.06, 0.56, 0.07), STEEL_LIGHT)
        # Corner anchor bolts on top shoulder deck (slight embed to avoid coplanar overlap)
        for sx in (-0.56, 0.56):
            for sy in (-0.52, 0.52):
                bolt(k, (sx, sy, 2.44), Z, r=0.030, h=0.032, color=BRASS)


def build_pistons(k):
    """Twin rear pneumatic pistons framing the top tool display, with a heavy machined crane gusset."""
    with k.using("shrine_metal"):
        for sx in (-0.50, 0.50):
            px, py = sx, 0.34
            k.lathe(
                frame((px, py, 2.40), Z),
                [
                    (0.0, 0.19), (0.09, 0.19),
                    (0.10, 0.14), (0.15, 0.18), (0.18, 0.14),
                    (0.23, 0.14), (0.25, 0.18), (0.30, 0.14),
                    (0.36, 0.14), (0.38, 0.18), (0.43, 0.14),
                    (0.46, 0.10), (0.86, 0.10),
                    (0.87, 0.16), (0.98, 0.16), (1.03, 0.11),
                ],
                8,
                [IRON, COPPER, COPPER, STEEL_DARK, STEEL_DARK, COPPER, STEEL_DARK, STEEL_DARK,
                 COPPER, STEEL_DARK, IRON, STEEL_LIGHT, IRON, IRON, STEEL_LIGHT],
            )
            # Chunky asymmetric triangular steel gusset fin on right piston (+X)
            if sx > 0:
                m_fin = gr.basis((px, py, 0.0), Y, Z, X)
                k.prism([(0.06, 2.34), (0.44, 2.34), (0.44, 2.52), (0.22, 3.24), (0.04, 3.24)], 0.14, m_fin, STEEL)
                k.box((px, py + 0.25, 2.39), (0.22, 0.42, 0.10), STEEL_DARK)
                # Cap yoke linking gusset top into piston hex crown
                k.box((px, py + 0.10, 3.30), (0.24, 0.32, 0.14), STEEL_LIGHT)


def build_glow(k):
    with k.using("shrine_glow"):
        with k.part.region(bevel=0):
            # Front cylindrical core chamber visible through the arch
            k.cyl((0, -0.60, 0.70), (0, -0.60, 1.44), 0.23, 12, "amber")
            # Shallow recessed glowing basin pool insert inside the iron collar
            k.cyl((0, 0, 2.41), (0, 0, 2.47), 0.35, 10, "amber")


def shrine(k):
    build_base(k)
    build_body(k)
    build_pistons(k)
    build_glow(k)


def build(out_dir):
    common.reset()
    polish.enable(bevel=0.025, bevel_min=0.14, sharp_angle=34.0, detail=1)
    k = Kit("ShrinePedestal", "shrine_metal")
    shrine(k)
    bmesh.ops.recalc_face_normals(k.bm, faces=k.bm.faces[:])
    root = common.empty("StakeShrinePedestal")
    obj = k.part.to_object((0, 0, 0), root)
    closed = gr.closed_report(obj)
    common.empty("socket_basin", (0, 0, 2.40), root)
    common.empty("socket_tool", (0, 0, 2.71), root)
    path = os.path.join(out_dir, "stake_shrine_pedestal.glb")
    common.export(root, path)
    m = gr.gltf_metrics(path)
    m.update({"file": os.path.basename(path), "sha256": hashlib.sha256(open(path, "rb").read()).hexdigest(),
              "closed": closed})
    print("SHRINE_EXPORT", json.dumps(m, sort_keys=True))
    return root, closed and all(m[key] <= CAP[key] for key in ("tris", "verts", "draws"))


def preview(root, outdir):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 20
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("preview")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = common.rgba(common.mix("sandstone", "ice", 0.45))
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0.0))
    bpy.context.active_object.data.materials.append(common._flat("ground", "sandstone"))
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.6
    sun_obj = bpy.data.objects.new("sun", sun)
    sun_obj.rotation_euler = (math.radians(48), math.radians(12), math.radians(-38))
    scene.collection.objects.link(sun_obj)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.angle_y = math.radians(34)
    cam.data.sensor_fit = "VERTICAL"
    scene.render.resolution_x, scene.render.resolution_y = 640, 720
    os.makedirs(outdir, exist_ok=True)
    paths = []
    t = Vector((0, 0, 1.55))
    dist = 6.2
    for yaw in (0, 50, 140, 270):
        a = math.radians(yaw)
        cam.location = t + Vector((math.sin(a) * dist, -math.cos(a) * dist, 1.9))
        common._look(cam, t)
        path = os.path.join(outdir, "stake_shrine_pedestal_%03d.png" % yaw)
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        paths.append(path)
    sheet = os.path.join(outdir, "stake_shrine_pedestal_sheet.png")
    import subprocess
    subprocess.run(["montage", *paths, "-tile", "4x", "-geometry", "+4+4", "-background", "#242a28", sheet], check=True)
    print("SHEET", sheet)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default=os.path.join(common.MODELS, "world_one"))
    ap.add_argument("--preview")
    args = ap.parse_args(argv)
    root, ok = build(args.out_dir)
    if args.preview:
        preview(root, args.preview)
    if not ok:
        raise SystemExit("stake_shrine_pedestal: over budget or open")


if __name__ == "__main__":
    main()
