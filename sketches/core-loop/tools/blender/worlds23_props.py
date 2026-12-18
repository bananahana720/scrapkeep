"""World 2 & 3 industrial props requested by worlds23-builder:

blender --background --python tools/blender/worlds23_props.py -- [--only dig|sky] [--preview DIR]

1. dig_lamp_stilt.glb -> assets/models/dig_mechanical/
   Origin at top bracket center (0,0,0), hanging straight down Godot -Y to y = -1.0 m (scaled in Y by
   dig_scenery.gd:_lamp_support() to fit wall drop height), Godot +Z (Blender -Y) facing tunnel center.
   Bolted dark quarry-iron C-channel stanchion with copper gusset bracket collar at y=0 and flared flanged
   rock-anchor foot at y=-1.0 m.

2. sky_mooring_beacon.glb -> assets/models/highdraft/
   Origin at base center (0,0,0), Godot +Y up, height ~5.2 m, Godot +Z (Blender -Y) facing the next island
   launch gap. Flared bolted stone-and-iron plinth (1.8 m wide), tapered verdigris-painted pylon mast with
   riveted cross-straps, brass wind-ring collar, recessed warm-amber glass lantern crown at y~4.2 m, and
   twin directional bronze launch fins pointing +Z.

Budget: `detail` class (<=4000 tris, <=8000 verts, <=2 draws), closed manifold, zero lights, zero `-col`.
"""
import argparse
import contextlib
import hashlib
import json
import math
import os
import subprocess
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

common.SLOTS.setdefault("w23_iron", {"vc": True, "rough": 0.68, "metal": 0.55})
common.SLOTS.setdefault("w23_copper", {"vc": True, "rough": 0.38, "metal": 0.78})
common.SLOTS.setdefault("w23_pylon", {"vc": True, "rough": 0.46, "metal": 0.42})
common.SLOTS.setdefault("w23_amber", {"color": "e5a044", "emit": 2.8, "rough": 0.22})

CAP = {"tris": 4000, "verts": 8000, "draws": 2}

IRON = common.mix("charcoal", gr.STEEL, 0.22)
IRON_LIGHT = common.mix("charcoal", gr.STEEL, 0.48)
COPPER = "copper"
BRASS = common.mix("brass", "copper", 0.16)
BRONZE = common.mix("copper", "charcoal", 0.24)
STONE = common.mix("sandstone", "bone", 0.35)
STONE_DARK = common.mix("sandstone", "charcoal", 0.32)
VERDIGRIS = common.mix("petrol", "mint", 0.20)
VERDIGRIS_DARK = common.mix("petrol", "charcoal", 0.25)

# Blender Z-up -> Godot Y-up: Godot +Z is Blender -Y.
FRONT = -Y


class Kit(Rig):
    @contextlib.contextmanager
    def using(self, slot):
        prev, self.slot = self.slot, slot
        try:
            yield
        finally:
            self.slot = prev


def bolt(k, at, normal, r=0.022, h=0.022, color=BRASS):
    n = Vector(normal).normalized()
    at = Vector(at)
    k.cyl(at - n * h * 0.25, at + n * h, r, 6, color)


def build_dig_lamp_stilt(k):
    """C-channel stanchion hanging from z=0 (top bracket) down to z=-1.0 (rock anchor foot)."""
    with k.using("w23_iron"):
        # Back web & two forward side flanges of C-channel (open side faces FRONT = -Y)
        k.box((0.0, 0.065, -0.50), (0.20, 0.036, 0.90), IRON)
        for sx in (-0.088, 0.088):
            k.box((sx, -0.008, -0.50), (0.036, 0.16, 0.90), IRON_LIGHT)
        # Internal horizontal stiffener ribs along channel
        for rz in (-0.25, -0.50, -0.75):
            k.box((0.0, 0.005, rz), (0.15, 0.095, 0.026), IRON_LIGHT)
        # Top mounting plate at z=0
        k.box((0.0, 0.0, -0.026), (0.30, 0.28, 0.052), IRON)
        # Flared flanged rock-anchor foot at z=-1.0
        k.box((0.0, 0.0, -0.975), (0.34, 0.34, 0.05), IRON)
        k.box((0.0, 0.0, -0.915), (0.24, 0.24, 0.07), IRON_LIGHT)
        # Triangular rock-anchor gussets at base
        for sx in (-1, 1):
            m = gr.basis((sx * 0.115, 0.0, 0.0), X * sx, Z, Y)
            k.prism([(0.0, -0.96), (0.055, -0.96), (0.055, -0.90), (0.0, -0.80)], 0.12, m, IRON_LIGHT)
    with k.using("w23_copper"):
        # Copper gusset bracket collar wrapping top z=0..-0.14
        k.box((0.0, 0.0, -0.095), (0.255, 0.235, 0.085), COPPER)
        for sx in (-0.115, 0.115):
            # Copper diagonal gusset cheeks holding the rail lamp head
            m = gr.basis((sx, 0.0, 0.0), FRONT, Z, X)
            k.prism([(-0.08, -0.045), (0.13, -0.045), (0.13, -0.09), (-0.01, -0.19), (-0.08, -0.19)], 0.028, m, COPPER)
        # Lower copper retention collar band above foot
        k.box((0.0, 0.0, -0.84), (0.23, 0.215, 0.05), COPPER)
        # Corner hex anchor bolts on top plate & bottom rock-anchor flange
        for sx in (-0.11, 0.11):
            for sy in (-0.10, 0.10):
                bolt(k, (sx, sy, -0.052), -Z, r=0.018, h=0.020, color=BRASS)
                bolt(k, (sx * 1.15, sy * 1.15, -0.95), Z, r=0.020, h=0.022, color=BRASS)
        # Rivets on front channel flanges
        for sx in (-0.088, 0.088):
            for rz in (-0.30, -0.50, -0.70):
                bolt(k, (sx, -0.088, rz), FRONT, r=0.014, h=0.016, color=BRASS)


def build_sky_mooring_beacon(k):
    """5.2m sky-island launch-edge wind-mooring bollard/beacon, front = Godot +Z (Blender -Y)."""
    with k.using("w23_pylon"):
        # Flared bolted stone-and-iron plinth (~1.8 m wide)
        k.lathe(
            frame((0, 0, 0), Z),
            [(0.0, 0.92), (0.14, 0.92), (0.22, 0.84), (0.58, 0.72), (0.68, 0.64), (0.76, 0.64)],
            8,
            [STONE_DARK, STONE, STONE, STONE_DARK, STONE_DARK],
        )
        # Heavy dark-iron base plate collar on plinth
        k.lathe(frame((0, 0, 0.74), Z), [(0.0, 0.62), (0.14, 0.62), (0.20, 0.50)], 8, [IRON, IRON_LIGHT])
        # Four anchor gusset fins around the base plate
        for q in range(4):
            ang = q * math.pi / 2 + math.pi / 4
            d = Vector((math.cos(ang), math.sin(ang), 0))
            t = Z.cross(d)
            m = gr.basis((0, 0, 0), d, Z, t)
            k.prism([(0.32, 0.78), (0.72, 0.78), (0.72, 0.92), (0.40, 1.48), (0.28, 1.48)], 0.12, m, IRON_LIGHT)
        # Tapered verdigris octagonal pylon mast (0.90 .. 3.72 m)
        k.lathe(
            frame((0, 0, 0.88), Z),
            [(0.0, 0.36), (1.10, 0.30), (1.20, 0.34), (1.30, 0.29), (2.78, 0.23), (2.92, 0.32)],
            8,
            [VERDIGRIS, VERDIGRIS_DARK, BRONZE, VERDIGRIS, IRON_LIGHT],
        )
        # Riveted vertical cross-strap ribs on 4 cardinal faces
        for q in range(4):
            ang = q * math.pi / 2
            d = Vector((math.cos(ang), math.sin(ang), 0))
            t = Z.cross(d)
            a = d * 0.36 + Vector((0, 0, 0.96))
            b = d * 0.24 + Vector((0, 0, 3.60))
            k.beam(a, b, 0.09, 0.06, IRON, up=t)
        # Riveted brass collar straps at y=1.55 and y=2.90
        for cz, cr in ((1.55, 0.365), (2.90, 0.295)):
            k.part.ring("w23_pylon", cr - 0.04, cr + 0.045, 0.16, 8, loc=(0, 0, cz), color=COPPER)
            for q in range(8):
                ang = q * math.pi / 4
                d = Vector((math.cos(ang), math.sin(ang), 0))
                bolt(k, d * (cr + 0.045) + Vector((0, 0, cz)), d, r=0.022, h=0.025, color=BRASS)
        # Lantern base gallery & crown cap (y=3.74 .. 5.20 m)
        k.lathe(frame((0, 0, 3.74), Z), [(0.0, 0.42), (0.14, 0.48), (0.22, 0.38)], 8, [IRON, IRON_LIGHT])
        # Brass wind-ring collar circling the lantern waist
        k.torus((0, 0, 4.22), Z, 0.62, 0.055, 16, 6, BRASS)
        for q in range(4):
            ang = q * math.pi / 2 + math.pi / 4
            d = Vector((math.cos(ang), math.sin(ang), 0))
            # Support struts connecting lantern gallery -> brass wind-ring
            k.cyl(d * 0.34 + Vector((0, 0, 3.86)), d * 0.59 + Vector((0, 0, 4.22)), 0.032, 6, BRONZE)
            # Lantern vertical corner cage mullions
            k.cyl(d * 0.34 + Vector((0, 0, 3.92)), d * 0.34 + Vector((0, 0, 4.54)), 0.038, 6, IRON)
        # Stepped domed brass-and-iron beacon roof cap + wind-fin spire (to 5.20 m)
        k.lathe(
            frame((0, 0, 4.52), Z),
            [(0.0, 0.46), (0.09, 0.46), (0.24, 0.30), (0.36, 0.14), (0.48, 0.08), (0.64, 0.045), (0.68, 0.0)],
            8,
            [IRON, COPPER, BRASS, IRON_LIGHT, COPPER, BRASS],
        )
        # Twin directional bronze launch fins pointing toward Godot +Z (Blender -Y)
        for sx in (-1, 1):
            m_fin = gr.basis((sx * 0.23, 0.0, 0.0), FRONT, Z, X)
            k.prism(
                [(-0.08, 2.74), (0.60, 3.00), (0.80, 3.40), (0.20, 3.48), (-0.18, 3.16)],
                0.11,
                m_fin,
                BRONZE if sx < 0 else COPPER,
            )
            # Brass bevelled leading strip bolt rivets on fin
            bolt(k, (sx * 0.29, -0.32, 3.24), X * sx, r=0.028, h=0.024, color=BRASS)
        # Plinth corner anchor bolts seated directly onto the stone-to-iron shoulder
        for q in range(8):
            ang = q * math.pi / 4 + math.pi / 8
            d = Vector((math.cos(ang), math.sin(ang), 0))
            bolt(k, d * 0.57 + Vector((0, 0, 0.87)), Z, r=0.032, h=0.034, color=BRASS)
    with k.using("w23_amber"):
        # Recessed warm-amber lantern glass cylinder (y = 3.94 .. 4.52 m)
        with k.part.region(bevel=0):
            k.cyl((0, 0, 3.94), (0, 0, 4.52), 0.27, 10, "amber")


def build_asset(name, root_name, build_fn, out_dir, bevel=0.02, bevel_min=0.10):
    common.reset()
    polish.enable(bevel=bevel, bevel_min=bevel_min, sharp_angle=36.0, detail=1)
    k = Kit(root_name, "w23_iron" if "dig" in name else "w23_pylon")
    build_fn(k)
    bmesh.ops.recalc_face_normals(k.bm, faces=k.bm.faces[:])
    root = common.empty(root_name + "Root")
    obj = k.part.to_object((0, 0, 0), root)
    closed = gr.closed_report(obj)
    path = os.path.join(out_dir, name + ".glb")
    common.export(root, path)
    m = gr.gltf_metrics(path)
    m.update({"file": os.path.basename(path), "sha256": hashlib.sha256(open(path, "rb").read()).hexdigest(),
              "closed": closed})
    print("W23_EXPORT", name, json.dumps(m, sort_keys=True))
    return root, closed and all(m[key] <= CAP[key] for key in ("tris", "verts", "draws"))


def preview(root, name, outdir, target, dist, elev, ground_z):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 20
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("preview")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = common.rgba(common.mix("sandstone", "ice", 0.5))
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.72
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, ground_z))
    bpy.context.active_object.data.materials.append(common._flat("ground", "sandstone"))
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.5
    sun_obj = bpy.data.objects.new("sun", sun)
    sun_obj.rotation_euler = (math.radians(48), math.radians(12), math.radians(-38))
    scene.collection.objects.link(sun_obj)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.angle_y = math.radians(34)
    cam.data.sensor_fit = "VERTICAL"
    scene.render.resolution_x, scene.render.resolution_y = 560, 680
    os.makedirs(outdir, exist_ok=True)
    paths = []
    t = Vector(target)
    for yaw in (0, 55, 145, 255):
        a = math.radians(yaw)
        cam.location = t + Vector((math.sin(a) * dist, -math.cos(a) * dist, elev))
        common._look(cam, t)
        path = os.path.join(outdir, "%s_%03d.png" % (name, yaw))
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        paths.append(path)
    sheet = os.path.join(outdir, "%s_sheet.png" % name)
    subprocess.run(["montage", *paths, "-tile", "4x", "-geometry", "+4+4", "-background", "#242a28", sheet], check=True)
    print("SHEET", sheet)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", choices=("dig", "sky"))
    ap.add_argument("--preview")
    ap.add_argument("--dig-out", default=os.path.join(common.MODELS, "dig_mechanical"))
    ap.add_argument("--sky-out", default=os.path.join(common.MODELS, "highdraft"))
    args = ap.parse_args(argv)
    ok = True
    if args.only in (None, "dig"):
        root, good = build_asset("dig_lamp_stilt", "DigLampStilt", build_dig_lamp_stilt, args.dig_out,
                                 bevel=0.012, bevel_min=0.06)
        ok = ok and good
        if args.preview:
            preview(root, "dig_lamp_stilt", args.preview, (0, 0, -0.5), 2.35, 0.55, -1.0)
    if args.only in (None, "sky"):
        root, good = build_asset("sky_mooring_beacon", "SkyMooringBeacon", build_sky_mooring_beacon, args.sky_out,
                                 bevel=0.024, bevel_min=0.14)
        ok = ok and good
        if args.preview:
            preview(root, "sky_mooring_beacon", args.preview, (0, 0, 2.65), 10.6, 2.4, 0.0)
    if not ok:
        raise SystemExit("worlds23_props: a file is over budget or open")


if __name__ == "__main__":
    main()
