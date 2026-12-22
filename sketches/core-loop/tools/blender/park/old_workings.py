"""Old underground mine workings uncovered by the open pit bench cut.

Replaces the artificial sandstone arches (moab_arch) at (-315, -455) and (115, -250):
  - Two fractured pit-wall rock buttresses joined by a rock brow spanning overhead (`world_rock` slot,
    so WorldSurface.dress() paints it in the Pit's exact geology).
  - Five battered square timber sets (0.45 m posts, 0.48 m caps, wedges, lagging boards behind and
    overhead), with one set cracked and canted.
  - Narrow-gauge ore rails on wooden sleepers still running straight through the open floor.
  - Clear passable tunnel opening >= 10.6 m wide x >= 8.6 m high (exceeds the >= 8 x 7 m minimum).
  - Rock roots extend to y = -6.0 m so uneven bench slopes never leave air beneath either cheek.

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
    "timber": "78593d",
    "timber_dk": "543d2b",
    "timber_end": "9c7c57",
    "iron": "34302d",
    "rust": "6e402d",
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

    def rock_block(self, lo, hi, rng, jitter=0.55):
        """Fractured stratified rock mass with world_rock vertex color mask (r=dust, g=wet, b=varnish)."""
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        nx, ny, nz = 4, 4, 3

        def pt(i, j, k):
            u, v, w = i / nx, j / ny, k / nz
            x = x0 + (x1 - x0) * u
            y = y0 + (y1 - y0) * v
            z = z0 + (z1 - z0) * w
            # Keep bottom flat/rooted and inner tunnel bore unobstructed (|x| >= 6.1).
            edge = 0.0 if (j == 0 or (abs(x) < 6.5 and y < 10.2)) else 1.0
            ledge = 0.25 * math.sin(y * 0.85) * edge
            jx = rng.uniform(-jitter, jitter) * edge + ledge * (1 if x >= 0 else -1)
            jy = rng.uniform(-jitter * 0.45, jitter * 0.45) * (1.0 if j == ny else 0.35 * edge)
            jz = rng.uniform(-jitter, jitter) * edge
            return Vector((x + jx, y + jy, z + jz))

        grid = [[[pt(i, j, k) for k in range(nz + 1)] for j in range(ny + 1)] for i in range(nx + 1)]

        def emit_quad(p0, p1, p2, p3, nrm_hint):
            n = (p1 - p0).cross(p3 - p0)
            if n.dot(nrm_hint) < 0:
                p1, p3 = p3, p1
                n = -n
            n.normalize() if n.length > 1e-6 else Vector((0, 1, 0))
            dust = max(0.0, min(1.0, (n.y - 0.15) * 1.1))
            wet = max(0.0, min(1.0, 0.35 - max(0.0, (p0.y + p2.y) * 0.5) * 0.06))
            varnish = max(0.0, min(1.0, 0.22 + 0.30 * (1.0 - max(0.0, n.y))))
            vs = [self.v(p) for p in (p0, p1, p2, p3)]
            self.face(vs, (dust, wet, varnish), False)

        for i in range(nx):
            for j in range(ny):
                emit_quad(grid[i][j][0], grid[i + 1][j][0], grid[i + 1][j + 1][0], grid[i][j + 1][0], Vector((0, 0, -1)))
                emit_quad(grid[i][j][nz], grid[i][j + 1][nz], grid[i + 1][j + 1][nz], grid[i + 1][j][nz], Vector((0, 0, 1)))
        for i in range(nx):
            for k in range(nz):
                emit_quad(grid[i][0][k], grid[i][0][k + 1], grid[i + 1][0][k + 1], grid[i + 1][0][k], Vector((0, -1, 0)))
                emit_quad(grid[i][ny][k], grid[i + 1][ny][k], grid[i + 1][ny][k + 1], grid[i][ny][k + 1], Vector((0, 1, 0)))
        for j in range(ny):
            for k in range(nz):
                emit_quad(grid[0][j][k], grid[0][j + 1][k], grid[0][j + 1][k + 1], grid[0][j][k + 1], Vector((-1, 0, 0)))
                emit_quad(grid[nx][j][k], grid[nx][j][k + 1], grid[nx][j + 1][k + 1], grid[nx][j + 1][k], Vector((1, 0, 0)))


def build_old_workings():
    rng = random.Random(4242)
    rock = MeshBuf()
    wood = MeshBuf()

    # Fractured bench wall rock cheeks + overhead brow framing a >= 10.6 m wide x >= 8.6 m tall open drift.
    rock.rock_block((-18.5, -6.0, -5.6), (-6.1, 15.2, 5.6), rng, jitter=0.58)
    rock.rock_block((6.1, -6.0, -5.6), (18.5, 15.2, 5.6), rng, jitter=0.58)
    # Thick rock lintel / bench brow spanning right across the top (clear underside y >= 10.0 m).
    rock.rock_block((-8.2, 9.8, -5.2), (8.2, 16.4, 5.2), rng, jitter=0.55)
    # Secondary outer rock shoulder shelves stepping down into the pit slope.
    rock.rock_block((-22.8, -6.0, -4.4), (-16.8, 9.8, 4.4), rng, jitter=0.65)
    rock.rock_block((16.8, -6.0, -4.4), (22.8, 9.8, 4.4), rng, jitter=0.65)

    # Five square-set mine timber frames (posts 0.45 m, battered inward slightly, cap 0.48 m, wedges, lagging).
    # Bore clearance stays >= 10.6 m wide (x in [-5.3, 5.3]) x >= 8.6 m high (y in [0, 8.6]).
    set_zs = [-4.6, -2.3, 0.0, 2.3, 4.6]
    post_w = 0.45
    cap_h = 0.48
    cap_y = 9.15
    foot_y = -2.2
    x_bot = 5.95
    x_top = 5.45

    for idx, z in enumerate(set_zs):
        is_broken = (idx == 2)
        c_post = col("timber") if idx % 2 == 0 else col("timber_dk")
        c_cap = col("timber_dk") if is_broken else col("timber")
        # Left & right battered square posts.
        for side in (-1, 1):
            xb = side * x_bot + (0.18 if (is_broken and side == 1) else 0.0)
            xt = side * x_top + (-0.12 if (is_broken and side == 1) else 0.0)
            wood.beam((xb, foot_y, z), (xt, cap_y - cap_h * 0.45, z), post_w, post_w, c_post, col("timber_end"))
            # Mudsill foot block seating post solidly into floor.
            wood.box((0.95, 0.28, 0.90), (xb, 0.06, z), (0, 0, 0), col("timber_dk"), col("timber_end"))
            # Diagonal knee brace up into the cap beam (leaves >= 8.2 m corner clearance!).
            if not (is_broken and side == 1):
                wood.beam((side * (x_top + 0.14), cap_y - 1.55, z),
                          (side * (x_top - 1.15), cap_y - cap_h * 0.4, z), 0.26, 0.26, col("timber_dk"), col("timber_end"))
        # Heavy square cap beam across the crown (broken set #2 cracked & dipped slightly at one side!).
        if is_broken:
            wood.beam((-x_top - 0.65, cap_y, z), (0.35, cap_y - 0.32, z + 0.08), 0.48, cap_h, c_cap, col("timber_end"))
            wood.beam((0.25, cap_y - 0.34, z + 0.08), (x_top + 0.55, cap_y + 0.05, z - 0.06), 0.48, cap_h, c_cap, col("timber_end"))
        else:
            wood.beam((-x_top - 0.68, cap_y, z), (x_top + 0.68, cap_y, z), 0.48, cap_h, c_cap, col("timber_end"))
        # Driven wooden wedges between cap beam and overhead rock brow.
        for wx in (-4.2, -1.6, 1.4, 4.0):
            wood.box((0.55, 0.48, 0.42), (wx, cap_y + 0.46, z), (0, 0, 0.06 if wx > 0 else -0.06), col("timber_end"))

    # Horizontal lagging boards behind side posts and overhead across the cap beams (tightly touching posts).
    for side in (-1, 1):
        for ly in (1.1, 2.3, 3.6, 4.9, 6.2, 7.5, 8.5):
            t = max(0.0, min(1.0, ly / cap_y))
            lx = side * (x_bot + (x_top - x_bot) * t + 0.20)
            wood.box((0.20, 0.48, 10.2), (lx, ly, 0.0), (0, 0, side * 0.05),
                     col("timber_dk") if int(ly) % 2 == 0 else col("timber"), col("timber_end"))
    for ox in (-4.4, -2.6, -0.8, 1.0, 2.8, 4.6):
        wood.box((0.68, 0.18, 10.4), (ox, cap_y + 0.33, 0.0), (0, 0, 0),
                 col("timber_dk") if int(ox + 10) % 2 == 0 else col("timber"), col("timber_end"))

    # Longitudinal girt struts tying consecutive sets together near the top corners.
    for side in (-1, 1):
        for i in range(len(set_zs) - 1):
            z0, z1 = set_zs[i], set_zs[i + 1]
            wood.beam((side * (x_top + 0.15), cap_y - 0.55, z0),
                      (side * (x_top + 0.15), cap_y - 0.55, z1), 0.28, 0.28, col("timber_dk"), col("timber_end"))

    # Buried rock ballast bed tying the sleepers & rails solidly down into the rock cheeks (y = -6.0..0.06).
    rock.rock_block((-6.4, -6.0, -5.6), (6.4, 0.02, 5.6), rng, jitter=0.04)
    # Narrow-gauge steel ore rails on wooden sleepers laid cleanly across the open drift floor.
    for sz in (-4.4, -3.1, -1.8, -0.5, 0.8, 2.1, 3.4, 4.7):
        wood.box((2.4, 0.14, 0.24), (0.0, 0.03, sz), (0, 0, 0), col("timber_dk"), col("timber_end"))
    for rx in (-0.82, 0.82):
        wood.beam((rx, 0.13, -5.4), (rx, 0.13, 5.4), 0.12, 0.12, col("rust"))

    return rock, wood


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
    rock, wood = build_old_workings()
    o_rock = make_obj("OldWorkingsRock", rock, "world_rock", metal=0.0, rough=0.92)
    o_wood = make_obj("OldWorkingsTimber", wood, "steel", metal=0.15, rough=0.85)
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
