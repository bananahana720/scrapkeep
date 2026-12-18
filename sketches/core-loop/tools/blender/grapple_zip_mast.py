"""Zipline anchor mast and shackle ring for the park cables (contraptions.gd _build_cable).

blender --background --python tools/blender/grapple_zip_mast.py -- [--out-dir DIR] [--preview DIR]

zip_anchor_mast.glb: a 10.5 m riveted lattice pylon. Origin at the base centre, Godot +Y up, Godot +Z the
cable's departure side (the oxide plate and chevron face it). Concrete plinth (0 to 1.0 m) under an iron
pedestal (to 1.4 m), a tapered verdigris lattice shaft (1.4 to 8.6 m) with copper collar bands at 5.0 m and
8.35 m, and a brass U-saddle whose cradle centre is socket_cable at y = 10.0 m (inner radius 0.56 m, so a
1.0 m cable ring sits in it).

zip_shackle_ring.glb: the grapple target ring, outer radius 4.2 m, origin at the ring centre, Godot +Y up, the
ring's axis along Godot Z (the cable axis). Iron box-section band with a recessed inner channel holding an
emissive mint track, four riveted copper gussets on the diagonals and an iron clevis with an eyelet on top
(socket_eye).

Two material slots per file (two draws): vertex-coloured satin enamel and vertex-coloured metal on the mast;
vertex-coloured metal and the emissive track on the ring.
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

common.SLOTS.setdefault("zip_enamel", {"vc": True, "rough": 0.5, "metal": 0.3})
common.SLOTS.setdefault("zip_metal", {"vc": True, "rough": 0.38, "metal": 0.78})
common.SLOTS.setdefault("zip_glow", {"color": "a4f7e4", "emit": 3.4, "rough": 0.25})

CAP = {"tris": 4000, "verts": 8000, "draws": 2}

CONCRETE = common.mix("sandstone", "bone", 0.45)
CONCRETE_DARK = common.mix("sandstone", "charcoal", 0.30)
TEAL = common.mix("charcoal", "petrol", 0.32)
TEAL_DARK = common.mix("charcoal", "petrol", 0.18)
RUBBER = common.mix("charcoal", "petrol", 0.15)
IRON = common.mix("charcoal", gr.STEEL, 0.24)
IRON_LIGHT = common.mix("charcoal", gr.STEEL, 0.58)
COPPER = "copper"
BRASS = common.mix("brass", "amber", 0.25)
AMBER = "amber"

# Mast: Blender Z up; Godot +Z (cable departure) is Blender -Y.
FRONT = -Y
Z0, Z1 = 1.4, 8.6
HB, HT = 0.62, 0.34
LEVELS = (1.4, 3.2, 5.0, 6.8, 8.6)
SADDLE_Z = 10.0
SADDLE_IN, SADDLE_OUT = 0.56, 0.74
CHEEK_Y = 0.26

# Ring: axis along Blender Y.
RING_OUT, RING_IN, RING_HALF_D = 4.2, 3.5, 0.4


class Kit(Rig):
    @contextlib.contextmanager
    def using(self, slot):
        prev, self.slot = self.slot, slot
        try:
            yield
        finally:
            self.slot = prev


def half_width(z):
    return HB + (HT - HB) * (z - Z0) / (Z1 - Z0)


def bolt(k, at, normal, r=0.035, h=0.045, color=IRON_LIGHT):
    n = Vector(normal).normalized()
    at = Vector(at)
    k.cyl(at - n * h * 0.3, at + n * h, r, 6, color)


def footing(k):
    with k.using("zip_enamel"):
        k.lathe(frame((0, 0, 0), Z), [(0.0, 1.2), (0.14, 1.2), (0.2, 1.12), (0.86, 0.92), (0.94, 0.86), (1.0, 0.86)],
                8, [CONCRETE_DARK, CONCRETE, CONCRETE, CONCRETE, CONCRETE])
    with k.using("zip_metal"):
        k.box((0, 0, 1.05), (1.5, 1.5, 0.1), IRON)
        k.box((0, 0, 1.25), (1.2, 1.2, 0.3), IRON)
        for a in range(4):
            d = Vector((math.cos(a * math.pi / 2), math.sin(a * math.pi / 2), 0))
            t = Z.cross(d)
            for s in (-0.34, 0.34):
                m = gr.basis(d * 0 + t * s, d, Z, t)
                k.prism([(0.6, 1.1), (0.74, 1.1), (0.66, 1.37), (0.6, 1.37)], 0.05, m, IRON_LIGHT)
            bolt(k, d * 0.68 + Vector((0, 0, 1.1)), Z, r=0.04, h=0.06)
        for sx in (-1, 1):
            for sy in (-1, 1):
                bolt(k, (sx * 0.66, sy * 0.66, 1.1), Z, r=0.045, h=0.07)


def shaft(k):
    with k.using("zip_metal"):
        for sx in (-1, 1):
            for sy in (-1, 1):
                k.box((sx * (HB + 0.01), sy * (HB + 0.01), Z0 + 0.09), (0.3, 0.3, 0.18), IRON)
    with k.using("zip_enamel"):
        for sx in (-1, 1):
            for sy in (-1, 1):
                k.beam((sx * HB, sy * HB, Z0), (sx * HT, sy * HT, Z1), 0.245, 0.245, TEAL, up=X)
        corners = [(1, 1), (-1, 1), (-1, -1), (1, -1)]
        with k.part.region(bevel=0):
            for z in LEVELS[1:-1]:
                h = half_width(z)
                for i in range(4):
                    a, b = corners[i], corners[(i + 1) % 4]
                    k.beam((a[0] * h, a[1] * h, z), (b[0] * h, b[1] * h, z), 0.135, 0.135, TEAL_DARK)
            for p in range(len(LEVELS) - 1):
                za, zb = LEVELS[p], LEVELS[p + 1]
                ha, hbw = half_width(za), half_width(zb)
                for i in range(4):
                    a, b = corners[i], corners[(i + 1) % 4]
                    if p % 2:
                        a, b = b, a
                    k.beam((a[0] * ha, a[1] * ha, za), (b[0] * hbw, b[1] * hbw, zb), 0.105, 0.105, TEAL)
        with k.using("zip_metal"), k.part.region(bevel=0):
            for z in (LEVELS[1], LEVELS[3]):
                h = half_width(z) + 0.105
                for i in range(4):
                    a, b = corners[i], corners[(i + 1) % 4]
                    d = Vector(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 0))
                    t = Vector((b[0] - a[0], b[1] - a[1], 0)).normalized()
                    for e in (-1, 1):
                        c = d * h + t * e * (h - 0.2) + Vector((0, 0, z))
                        k.obox(c, (t, Z, d), (0.3, 0.3, 0.025), IRON)
        # Oxide plate and bone chevron on the cable side.
        zc = 2.45
        h = half_width(zc) + 0.1
        up = Vector((0, -(HT - HB) / (Z1 - Z0), 1)).normalized()
        n = up.cross(X).normalized()
        if n.dot(FRONT) < 0:
            n = -n
        c = Vector((0, 0, zc)) + FRONT * h
        k.obox(c, (X, up, n), (0.78, 0.92, 0.04), "oxide")
        for s in (-1, 1):
            a = c + n * 0.025 + up * 0.2 + X * s * 0.02
            b = c + n * 0.025 + up * -0.12 + X * s * 0.27
            k.beam(a, b, 0.1, 0.02, "bone", up=n)
        hose(k)
    with k.using("zip_metal"):
        for sx in (-1, 1):
            for sy in (-1, 1):
                bolt(k, c + n * 0.02 + X * sx * 0.31 + up * sy * 0.38, n, r=0.03, h=0.03, color=BRASS)
        for z in (5.0, 8.35):
            h = half_width(z) + 0.125
            for a in range(4):
                d = Vector((math.cos(a * math.pi / 2), math.sin(a * math.pi / 2), 0))
                t = Z.cross(d)
                k.obox(d * h + Vector((0, 0, z)), (t, Z, d), (2 * h + 0.1, 0.22, 0.065), BRASS)
                for s in (-0.5, 0.5):
                    bolt(k, d * (h + 0.03) + t * s * h + Vector((0, 0, z)), d, r=0.03, h=0.035)


def hose(k):
    """A rubber feed hose clipped up the back leg into a junction box on the head, and a loose pigtail."""
    run = [(half_width(z) + 0.13, half_width(z) + 0.13, z) for z in (1.42, 2.6, 4.0, 5.6, 7.2, 8.2)]
    run += [(0.6, 0.6, 8.55), (0.56, 0.58, 8.9), (0.36, 0.44, 9.06), (0.14, 0.36, 9.04)]
    k.sweep(run, 0.05, 6, RUBBER)
    k.sweep([(0.0, 0.34, 8.86), (0.05, 0.56, 8.8), (0.18, 0.8, 8.45), (0.26, 0.86, 8.0), (0.28, 0.82, 7.55),
             (0.25, 0.74, 7.3)], 0.035, 6, RUBBER)
    with k.using("zip_metal"):
        k.cyl((0.25, 0.74, 7.3), (0.24, 0.71, 7.2), 0.05, 6, COPPER)
        for z in (3.2, 6.8):
            h = half_width(z) + 0.13
            k.box((h, h, z), (0.14, 0.14, 0.08), IRON_LIGHT)
        k.box((0.0, 0.3, 9.0), (0.34, 0.2, 0.36), IRON)
        k.box((0.0, 0.41, 9.0), (0.26, 0.03, 0.28), "amber")


def head(k):
    with k.using("zip_metal"):
        k.box((0, 0, Z1 + 0.07), (0.95, 0.95, 0.14), IRON)
        for sx in (-1, 1):
            for sy in (-1, 1):
                bolt(k, (sx * 0.4, sy * 0.4, Z1 + 0.14), Z, r=0.035, h=0.05)
    with k.using("zip_enamel"):
        k.lathe(frame((0, 0, Z1 + 0.14), Z), [(0.0, 0.3), (0.1, 0.3), (0.1, 0.2), (0.56, 0.17)], 8,
                [TEAL_DARK, TEAL_DARK, TEAL])
    with k.using("zip_metal"):
        k.cyl((0, 0, 9.0), (0, 0, 9.1), 0.22, 8, COPPER)
        k.box((0, 0, 9.29), (1.0, 0.66, 0.14), IRON)
        for y in (-CHEEK_Y, CHEEK_Y):
            k.part.ring("zip_metal", SADDLE_IN, SADDLE_OUT, 0.08, 14, loc=(0, y, SADDLE_Z), rot=(math.pi / 2, 0, 0),
                        color=BRASS, arc=(math.pi, 2 * math.pi))
            for sx in (-1, 1):
                x = sx * (SADDLE_IN + SADDLE_OUT) / 2
                k.box((x, y, SADDLE_Z + 0.18), (SADDLE_OUT - SADDLE_IN, 0.084, 0.4), BRASS)
                k.cyl((x, y - 0.07, SADDLE_Z + 0.38), (x, y + 0.07, SADDLE_Z + 0.38), 0.1, 8, BRASS)
            for sx in (-1, 1):
                at = Vector((sx * 0.5, y, SADDLE_Z - 0.48))
                k.cyl(at - Y * 0.07, at + Y * 0.07, 0.04, 6, IRON_LIGHT)
        k.part.ring("zip_metal", SADDLE_IN - 0.06, SADDLE_IN + 0.012, 0.5, 12, loc=(0, 0, SADDLE_Z), rot=(math.pi / 2, 0, 0),
                    color=IRON_LIGHT, arc=(math.pi * 1.12, math.pi * 1.88))
        # Back-stay padeye on the side away from the cable.
        k.box((0, -FRONT.y * 0.53, Z1 + 0.32), (0.08, 0.18, 0.36), IRON)
        k.torus((0, -FRONT.y * 0.53, Z1 + 0.56), X, 0.1, 0.035, 10, 6, IRON_LIGHT)


def mast(k):
    footing(k)
    shaft(k)
    head(k)


def ring(k):
    with k.using("zip_metal"):
        g = 0.20
        loop = [(-RING_HALF_D, RING_IN + 0.08), (-RING_HALF_D, RING_OUT - 0.08), (-RING_HALF_D + 0.08, RING_OUT),
                (RING_HALF_D - 0.08, RING_OUT), (RING_HALF_D, RING_OUT - 0.08), (RING_HALF_D, RING_IN + 0.08),
                (RING_HALF_D - 0.08, RING_IN), (g + 0.04, RING_IN), (g, RING_IN + 0.12), (-g, RING_IN + 0.12),
                (-g - 0.04, RING_IN), (-RING_HALF_D + 0.08, RING_IN)]
        cols = [AMBER, BRASS, IRON, BRASS, AMBER, IRON_LIGHT, IRON, IRON, IRON, IRON_LIGHT, IRON, BRASS]
        with k.part.region(bevel=0):
            k.ring_lathe(frame((0, 0, 0), Y), loop, 48, cols)
    with k.using("zip_glow"):
        with k.part.region(bevel=0):
            k.ring_lathe(frame((0, 0, 0), Y), [(-0.17, RING_IN - 0.04), (0.17, RING_IN - 0.04), (0.17, RING_IN + 0.11),
                                              (-0.17, RING_IN + 0.11)], 48, "mint")
    with k.using("zip_metal"):
        for q in range(4):
            a = math.pi / 4 + q * math.pi / 2
            d = Vector((math.cos(a), 0, math.sin(a)))
            t = Y.cross(d).normalized()
            k.obox(d * (RING_OUT + 0.03), (t, Y, d), (0.72, 2 * RING_HALF_D + 0.14, 0.06), COPPER)
            for s in (-1, 1):
                c = d * (RING_IN + RING_OUT) / 2 + Y * s * (RING_HALF_D + 0.03)
                k.obox(c, (t, d, Y), (0.72, RING_OUT - RING_IN + 0.06, 0.06), COPPER)
                for u in (-0.22, 0.22):
                    bolt(k, c + t * u + Y * s * 0.03, Y * s, r=0.045, h=0.05)
        for q in range(4):
            for j in range(3):
                a = q * math.pi / 2 + (j - 1) * 0.28
                if q == 1:
                    continue
                d = Vector((math.cos(a), 0, math.sin(a)))
                for s in (-1, 1):
                    bolt(k, d * (RING_OUT - 0.17) + Y * s * RING_HALF_D, Y * s, r=0.04, h=0.04, color=IRON_LIGHT)
        # Clevis and eyelet on top.
        for s in (-1, 1):
            k.box((0, s * (RING_HALF_D + 0.08), RING_OUT + 0.35), (0.62, 0.1, 1.1), IRON)
        k.cyl((0, -RING_HALF_D - 0.2, RING_OUT + 0.62), (0, RING_HALF_D + 0.2, RING_OUT + 0.62), 0.12, 8, IRON_LIGHT)
        for s in (-1, 1):
            k.cyl((0, s * (RING_HALF_D + 0.18), RING_OUT + 0.62), (0, s * (RING_HALF_D + 0.26), RING_OUT + 0.62), 0.17, 6,
                  BRASS)
        k.box((0, 0, RING_OUT + 0.96), (0.62, 2 * RING_HALF_D + 0.26, 0.16), IRON)
        k.torus((0, 0, RING_OUT + 1.3), Y, 0.24, 0.08, 14, 6, IRON_LIGHT)


def build(name, root_name, build_fn, sockets, opts, out_dir):
    common.reset()
    polish.enable(**opts)
    k = Kit(root_name.replace("Zip", ""), "zip_metal")
    build_fn(k)
    bmesh.ops.recalc_face_normals(k.bm, faces=k.bm.faces[:])
    root = common.empty(root_name)
    obj = k.part.to_object((0, 0, 0), root)
    closed = gr.closed_report(obj)
    for socket, loc in sockets.items():
        common.empty(socket, loc, root)
    path = os.path.join(out_dir, name + ".glb")
    common.export(root, path)
    m = gr.gltf_metrics(path)
    m.update({"file": os.path.basename(path), "sha256": hashlib.sha256(open(path, "rb").read()).hexdigest(),
              "closed": closed})
    print("ZIP_EXPORT", name, json.dumps(m, sort_keys=True))
    return root, closed and all(m[key] <= CAP[key] for key in ("tris", "verts", "draws"))


def preview(root, name, outdir, target, dist, height):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("preview")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = common.rgba(common.mix("sandstone", "ice", 0.5))
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, min(0.0, target[2] - height)))
    bpy.context.active_object.data.materials.append(common._flat("ground", "sandstone"))
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.5
    sun_obj = bpy.data.objects.new("sun", sun)
    sun_obj.rotation_euler = (math.radians(48), math.radians(12), math.radians(-40))
    scene.collection.objects.link(sun_obj)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.angle_y = math.radians(34)
    cam.data.sensor_fit = "VERTICAL"
    scene.render.resolution_x, scene.render.resolution_y = 640, 800
    os.makedirs(outdir, exist_ok=True)
    paths = []
    t = Vector(target)
    for yaw in (0, 60, 150, 240):
        a = math.radians(yaw)
        cam.location = t + Vector((math.sin(a) * dist, -math.cos(a) * dist, dist * 0.3))
        common._look(cam, t)
        path = os.path.join(outdir, "%s_%03d.png" % (name, yaw))
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        paths.append(path)
    sheet = os.path.join(outdir, "%s_sheet.png" % name)
    import subprocess
    subprocess.run(["montage", *paths, "-tile", "4x", "-geometry", "+4+4", "-background", "#242a28", sheet], check=True)
    print("SHEET", sheet)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default=gr.OUT_DIR)
    ap.add_argument("--preview")
    ap.add_argument("--only", choices=("mast", "ring"))
    args = ap.parse_args(argv)
    ok = True
    if args.only in (None, "mast"):
        root, good = build("zip_anchor_mast", "ZipAnchorMast", mast, {"socket_cable": (0, 0, SADDLE_Z)},
                           dict(bevel=0.04, bevel_min=0.3, detail=1), args.out_dir)
        ok = ok and good
        if args.preview:
            preview(root, "zip_anchor_mast", args.preview, (0, 0, 5.4), 20.0, 5.4)
    if args.only in (None, "ring"):
        root, good = build("zip_shackle_ring", "ZipShackleRing", ring, {"socket_eye": (0, 0, RING_OUT + 1.3)},
                           dict(bevel=0.03, bevel_min=0.3, detail=1), args.out_dir)
        ok = ok and good
        if args.preview:
            preview(root, "zip_shackle_ring", args.preview, (0, 0, 0.5), 15.0, 4.4)
    if not ok:
        raise SystemExit("grapple_zip_mast: a file is over its class or open")


if __name__ == "__main__":
    main()
