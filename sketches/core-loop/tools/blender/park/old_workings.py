"""The mouth of an old mine tunnel that the open pit has cut into: timbers, rubble and the dark behind them.

It leans on a wall of the park, so it has no rock of its own but loose stones:
  - Two battered square sets (0.45 m posts, 0.48 m caps, wedges) with close boards along the sides and overhead.
  - Two metres in, a black face closes the opening. The boards darken towards it.
  - Rubble at both feet, on the roof and in the dark. The middle stays free, 6 m wide.
  - Narrow-gauge rails that come out of the dark on to the bench and end there, bent.

+z looks out of the wall, y = 0 is the ground in front. Nothing here has a collision mesh.

Run:
  nice -n 10 blender --background --threads 2 --python-exit-code 1 --python \
    sketches/core-loop/tools/blender/park/old_workings.py -- [--out DIR]
"""
import argparse
import json
import math
from pathlib import Path
import random
import struct
import sys

import bpy
from mathutils import Euler, Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import common

SKETCH = HERE.parents[2]
OUT_DEFAULT = SKETCH / "assets/models/park"

HEX = {
    "timber": "6b5846",
    "timber_dk": "4b3c2e",
    "timber_end": "8a7660",
    "iron": "34302d",
    "rust": "5a3a2b",
    "dark": "030202",
}


def col(name):
    return common.srgb(HEX[name])


class MeshBuf:
    def __init__(self):
        self.verts = []
        self.faces = []  # (idxs, rgba_tuple, smooth)

    def v(self, p):
        self.verts.append(Vector(p))
        return len(self.verts) - 1

    def face(self, idxs, c, smooth=False):
        self.faces.append((tuple(idxs), c, smooth))

    def box(self, size, center, rot=(0, 0, 0), c=None, ec=None):
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        m = Matrix.Translation(Vector(center)) @ Euler(rot, "YXZ").to_matrix().to_4x4()
        pts = [m @ Vector((sx * hx, sy * hy, sz * hz))
               for sx, sy, sz in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1),
                                  (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1))]
        vs = [self.v(p) for p in pts]
        cc = c or col("timber")
        ecc = ec or cc
        for q, qc in (
            ((vs[0], vs[3], vs[2], vs[1]), ecc),
            ((vs[4], vs[5], vs[6], vs[7]), ecc),
            ((vs[0], vs[1], vs[5], vs[4]), cc),
            ((vs[3], vs[7], vs[6], vs[2]), cc),
            ((vs[0], vs[4], vs[7], vs[3]), cc),
            ((vs[1], vs[2], vs[6], vs[5]), cc),
        ):
            self.face(q, qc, False)

    def beam(self, a, b, w, h, c, ec=None):
        va, vb = Vector(a), Vector(b)
        d = vb - va
        ln = d.length
        if ln < 1e-4:
            return
        mid = (va + vb) * 0.5
        z_ax = d / ln
        up = Vector((0, 1, 0)) if abs(z_ax.y) < 0.92 else Vector((1, 0, 0))
        x_ax = up.cross(z_ax).normalized()
        y_ax = z_ax.cross(x_ax).normalized()
        hx, hy, hz = w * 0.5, h * 0.5, ln * 0.5
        pts = [mid + x_ax * (sx * hx) + y_ax * (sy * hy) + z_ax * (sz * hz)
               for sx, sy, sz in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1),
                                  (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1))]
        vs = [self.v(p) for p in pts]
        ecc = ec or c
        for q, qc in (
            ((vs[0], vs[3], vs[2], vs[1]), ecc),
            ((vs[4], vs[5], vs[6], vs[7]), ecc),
            ((vs[0], vs[1], vs[5], vs[4]), c),
            ((vs[3], vs[7], vs[6], vs[2]), c),
            ((vs[0], vs[4], vs[7], vs[3]), c),
            ((vs[1], vs[2], vs[6], vs[5]), c),
        ):
            self.face(q, qc, False)

    def stone(self, at, size, rng):
        """One broken stone, a box with every corner knocked about. Its colour is a mask for the park's rock: dust, wet, varnish."""
        turn = Euler((rng.uniform(-0.5, 0.5), rng.uniform(0, math.tau), rng.uniform(-0.5, 0.5)), "YXZ").to_matrix()
        half = [size * rng.uniform(0.7, 1.15) * 0.5, size * rng.uniform(0.5, 0.85) * 0.5, size * rng.uniform(0.6, 1.0) * 0.5]
        vs = []
        for sx, sy, sz in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)):
            p = Vector([k * h * rng.uniform(0.62, 1.0) for k, h in zip((sx, sy, sz), half)])
            vs.append(self.v(Vector(at) + turn @ p))
        for q in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (3, 7, 6, 2), (0, 4, 7, 3), (1, 2, 6, 5)):
            self.face([vs[k] for k in q], (0.35, 0.0, 0.25), False)


def build_old_workings():
    rng = random.Random(4242)
    rock = MeshBuf()
    wood = MeshBuf()
    dark = MeshBuf()
    front, second, dark_z, tail = 4.6, 2.75, 2.35, -3.0
    post_w, cap_h, cap_y, foot_y = 0.45, 0.48, 9.15, -2.2
    x_bot, x_top = 5.95, 5.45

    def dim(c, k):
        return tuple(v * k for v in c)

    for z, k in ((front, 1.0), (second, 0.35)):
        dk, lt, end = dim(col("timber_dk"), k), dim(col("timber"), k), dim(col("timber_end"), k)
        for side in (-1, 1):
            # The right post of the front set has been pushed in by the wall.
            push = -0.35 if (z == front and side == 1) else 0.0
            wood.beam((side * x_bot, foot_y, z), (side * x_top + push, cap_y - cap_h * 0.45, z), post_w, post_w, lt, end)
            wood.box((0.95, 0.34, 0.90), (side * x_bot, 0.10, z), (0, 0, 0), dk, end)
            wood.beam((side * (x_top + 0.14) + push, cap_y - 1.55, z), (side * (x_top - 1.15), cap_y - cap_h * 0.4, z), 0.26, 0.26, dk, end)
        # The cap of the front set sags to the pushed side.
        sag = 0.28 if z == front else 0.0
        wood.beam((-x_top - 0.75, cap_y + 0.04, z), (x_top + 0.62, cap_y - sag, z), 0.48, cap_h, lt, end)
        for wx in (-4.2, -1.6, 1.4, 4.0):
            wood.box((0.55, 0.40, 0.42), (wx, cap_y + 0.34 - sag * (wx + 6.0) / 12.0, z), (0, 0, 0.06 if wx > 0 else -0.06), end)

    # Close boards along the sides and overhead: lit at the mouth, dark further in, no light between them.
    def board(size_xy, at_xy, tilt, k, c):
        reach = 0.42 + 0.35 * k
        for z0, z1, shade in ((3.55, front + reach, 1.0), (dark_z, 3.55, 0.3), (tail, dark_z, 0.12)):
            wood.box((size_xy[0], size_xy[1], z1 - z0), (at_xy[0], at_xy[1], (z0 + z1) * 0.5), (0, 0, tilt), dim(c, shade), dim(col("timber_end"), shade))

    for side in (-1, 1):
        y = -0.3
        while y < cap_y - 0.1:
            high = rng.uniform(0.52, 0.70)
            t = max(0.0, min(1.0, (y + high * 0.5) / cap_y))
            lx = side * (x_bot + (x_top - x_bot) * t + 0.33)
            board((0.20, high + 0.03), (lx, y + high * 0.5), side * 0.05, rng.uniform(-1, 1), col("timber_dk") if rng.random() < 0.5 else col("timber"))
            y += high
    x = -x_top - 0.7
    while x < x_top + 0.5:
        wide = rng.uniform(0.60, 0.86)
        board((wide + 0.03, 0.18), (x + wide * 0.5, cap_y + 0.62), 0.0, rng.uniform(-1, 1), col("timber_dk") if rng.random() < 0.5 else col("timber"))
        x += wide

    # The dark: a face across the whole opening, behind the second set.
    w, h0, h1 = 6.35, foot_y, cap_y + 0.6
    dark.face([dark.v(p) for p in ((-w, h0, dark_z), (w, h0, dark_z), (w, h1, dark_z), (-w, h1, dark_z))], col("dark"))

    # Rubble: against the feet of both sides outside, on the roof back to the wall, and a little that has run in.
    # Every stone rests: on the ground, where a bed of broken rock lies just under it, or on the boards overhead.
    for side in (-1, 1):
        rock.box((6.6, 0.5, 6.4), (side * 6.5, -0.37, 2.3), (0, 0, 0), (0.35, 0.0, 0.25))
        for _ in range(18):
            out = rng.random()
            size = rng.uniform(0.6, 1.7) * (1.45 - 0.8 * out)
            rock.stone((side * (6.7 + 2.6 * out), size * 0.16, rng.uniform(-0.5, front + 0.6)), size, rng)
        for _ in range(7):
            size = rng.uniform(0.45, 0.95)
            rock.stone((side * rng.uniform(3.7, 5.3), size * 0.12, rng.uniform(dark_z + 0.2, front + 0.2)), size, rng)
    for _ in range(30):
        back = rng.random()
        size = rng.uniform(0.6, 1.3) + 1.3 * back
        rock.stone((rng.uniform(-5.6, 5.6), cap_y + 0.71 + size * 0.14, front - 0.6 - 5.4 * back), size, rng)

    # The rails come out of the dark. Four metres out on the bench one of them ends bent.
    z = dark_z + 0.3
    while z < 9.4:
        wood.box((2.4 + rng.uniform(-0.2, 0.3), 0.16, 0.26), (rng.uniform(-0.1, 0.1), 0.06, z), (0, rng.uniform(-0.05, 0.05), 0), col("timber_dk"), col("timber_end"))
        z += rng.uniform(1.15, 1.45)
    wood.beam((-0.82, 0.20, dark_z), (-0.82, 0.20, 9.6), 0.12, 0.13, col("rust"))
    wood.beam((0.82, 0.20, dark_z), (0.82, 0.20, 7.4), 0.12, 0.13, col("rust"))
    wood.beam((0.82, 0.20, 7.4), (1.25, 0.62, 9.0), 0.12, 0.13, col("rust"))

    return rock, wood, dark


def make_obj(name, buf, mat_name, metal=0.0, rough=0.88):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(v.x, -v.z, v.y) for v in buf.verts], [], [f for f, _, _ in buf.faces])
    mesh.update()
    ca = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
    for poly, (_, rgb, sm) in zip(mesh.polygons, buf.faces):
        poly.use_smooth = sm
        for li in poly.loop_indices:
            ca.data[li].color = (rgb[0], rgb[1], rgb[2], 1.0)
    mesh.color_attributes.active_color = ca
    mat = bpy.data.materials.get(mat_name) or bpy.data.materials.new(mat_name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(OUT_DEFAULT))
    args = ap.parse_args(argv)
    Path(args.out).mkdir(parents=True, exist_ok=True)
    common.reset()
    root = common.empty("OldWorkings")
    rock, wood, dark = build_old_workings()
    o_rock = make_obj("OldWorkingsRock", rock, "world_rock", metal=0.0, rough=0.92)
    o_wood = make_obj("OldWorkingsTimber", wood, "steel", metal=0.15, rough=0.85)
    # No light reaches the back of a tunnel, so nothing on it may shine.
    o_dark = make_obj("OldWorkingsDark", dark, "mine_dark")
    nodes = o_dark.data.materials[0].node_tree
    black = nodes.nodes.new("ShaderNodeBackground")
    black.inputs["Color"].default_value = (*col("dark"), 1.0)
    nodes.links.new(black.outputs[0], next(n for n in nodes.nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"])
    o_dark.parent = root
    o_rock.parent = root
    o_wood.parent = root
    out_path = Path(args.out) / "old_workings.glb"
    common.export(root, str(out_path))
    data = out_path.read_bytes()
    doc = json.loads(data[20:20 + struct.unpack_from("<I", data, 12)[0]])
    tris = 0
    for m in doc["meshes"]:
        for p in m["primitives"]:
            tris += doc["accessors"][p["indices"]]["count"] // 3
    print("OLD_WORKINGS", json.dumps({"file": out_path.name, "tris": tris, "bytes": len(data)}))


if __name__ == "__main__":
    main()
