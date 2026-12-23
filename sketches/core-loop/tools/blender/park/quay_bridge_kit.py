"""Quay-to-Loom hanging bridge kit (World 3 Islands): grey-form modular parts matching quay_raft.glb.

Parts exported (no placement, no layout file; uses the same neutral matte `raft_matte` material as quay_raft):
  quay_bridge_frame.glb   end portal frame (timber on stone feet), free lane 13.5 m (>= 12.9 m),
                          head beam underside 10.45 m (>= 9.6 m), twin cable saddles at x=+-0.20, y=9.98
                          aligned directly inside quay_raft's hanging ring hole.
                          Collider `quay_bridge_frame-col`: two simple boxes for the posts ONLY.
  quay_chock.glb          whole ball-high timber wedge chock holding one loose rope tied up to a ~4 m
                          mooring post beside it (60 m landmark), with cream mark node `quay_chock_mark`
                          ("yours to use") as its own separate part.
                          Collider `quay_chock-col`: simple boxes for wedge chock and mooring post.
  quay_chock_broken.glb   knocked-away split chock with footplate <= 0.10 m and halves pushed clear
                          (>= 1.5 m from lane center) on both sides (no mark, no collider).
  quay_rope_span.glb      1.0 m thick tarred rope length along +Z (z = 0..1) meant to be scaled along Z.

  /Applications/Blender.app/Contents/MacOS/Blender --background --threads 2 --python-exit-code 1 \\
      --python sketches/core-loop/tools/blender/park/quay_bridge_kit.py -- [--out-dir DIR]
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import random
import struct
import sys

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import common

MODELS = Path(common.SKETCH) / "assets/models/park"

# End frame measurements (aligned to quay_raft: clear deck lane 12.9 m, ring center (0, 9.6, 0), inner r=0.605 m).
FRAME_INNER_X = 6.75        # free clear lane = 13.5 m (>= 12.9 m)
POST_W = 0.80               # post outer faces at +-7.55 m
POST_D = 0.90               # post depth along Z (-0.45..+0.45)
POST_CX = FRAME_INNER_X + POST_W * 0.5  # 7.15 m
HEAD_UNDERSIDE_Y = 10.45    # >= 9.6 m, clears quay_raft ring top (10.32 m)
HEAD_TOP_Y = 11.30
CABLE_X = 0.20              # twin ropes at x=+-0.20 pass cleanly through ring hole (min inner r=0.58 m)
CABLE_Y = 9.98              # passes just below ring inner top (10.185 m) with clean clearance
CABLE_R = 0.12
FOOT_BOT_Y = -1.60          # deep plinth skirt seats cleanly on sloped Quay/Loom ground

# Neutral grey-form palette (no paint yet; cream mark stays muted off-white, zero glow/red/orange/teal).
G_STONE = ("9a9994", "868580", "62615d")
G_TIMBER = ("b8b6b0", "a4a29c", "7a7873")
G_DARK = ("4e5052", "3d3f41", "2b2d2f")
G_ROPE = ("4a4844", "3b3936", "292725")
G_CREAM = ("efe9d8", "dfd9c8", "b8b2a2")


def hexf(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def mixf(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def xyz(v):
    return (v[0], -v[2], v[1])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def add3(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def scale3(v, s):
    return (v[0] * s, v[1] * s, v[2] * s)


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def norm3(v):
    ln = math.sqrt(dot(v, v))
    return tuple(c / ln for c in v) if ln > 1e-9 else (0.0, 1.0, 0.0)


def rot_x(pts, pivot, angle):
    ca, sa = math.cos(angle), math.sin(angle)
    out = []
    for p in pts:
        dy = p[1] - pivot[1]
        dz = p[2] - pivot[2]
        out.append((p[0], pivot[1] + dy * ca - dz * sa, pivot[2] + dy * sa + dz * ca))
    return out


class Surface:
    def __init__(self, name, seed, colored=True):
        self.name = name
        self.colored = colored
        self.rng = random.Random(seed)
        self.verts, self.tris, self.colors = [], [], []

    def add(self, verts, faces, tone=G_TIMBER, mottle=0.05):
        used = sorted({i for f in faces for i in f})
        remap = {old: k for k, old in enumerate(used)}
        pts = [verts[i] for i in used]
        centre = tuple(sum(p[k] for p in pts) / len(pts) for k in range(3))
        off = len(self.verts)
        self.verts.extend(pts)
        for f in faces:
            ring = [pts[remap[i]] for i in f]
            n = (0.0, 0.0, 0.0)
            for k in range(1, len(ring) - 1):
                n = add3(n, cross(sub(ring[k], ring[0]), sub(ring[k + 1], ring[0])))
            mid = tuple(sum(p[k] for p in ring) / len(ring) for k in range(3))
            idx = [off + remap[i] for i in f]
            if dot(n, sub(mid, centre)) < 0:
                idx.reverse()
                n = scale3(n, -1.0)
            length = math.sqrt(dot(n, n))
            if length < 1e-9:
                continue
            ny = n[1] / length
            base = hexf(tone[0] if ny > 0.6 else tone[2] if ny < -0.6 else tone[1])
            t = self.rng.uniform(-1.0, 1.0) * mottle
            c = mixf(base, hexf("202223") if t < 0 else hexf("e6e4de"), abs(t))
            for k in range(1, len(idx) - 1):
                self.tris.append((idx[0], idx[k], idx[k + 1]))
                self.colors.append(c)

    def box(self, lo, hi, tone=G_TIMBER, mottle=0.05, skip=()):
        xs, ys, zs = (lo[0], hi[0]), (lo[1], hi[1]), (lo[2], hi[2])
        pts = [(xs[i], ys[j], zs[k]) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
        faces = {
            "-x": (0, 1, 3, 2), "+x": (4, 5, 7, 6),
            "-y": (0, 1, 5, 4), "+y": (2, 3, 7, 6),
            "-z": (0, 2, 6, 4), "+z": (1, 3, 7, 5),
        }
        self.add(pts, [f for name, f in faces.items() if name not in skip], tone, mottle)

    def tapered_box(self, cx, cz, y0, y1, wx0, wz0, wx1, wz1, tone=G_STONE, mottle=0.07):
        pts = [
            (cx - wx0, y0, cz - wz0), (cx + wx0, y0, cz - wz0),
            (cx + wx0, y0, cz + wz0), (cx - wx0, y0, cz + wz0),
            (cx - wx1, y1, cz - wz1), (cx + wx1, y1, cz - wz1),
            (cx + wx1, y1, cz + wz1), (cx - wx1, y1, cz + wz1),
        ]
        faces = [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        self.add(pts, faces, tone, mottle)

    def prism_x(self, poly_zy, x0, x1, tone=G_TIMBER, mottle=0.05, rot_pivot=None, rot_ang=0.0):
        n = len(poly_zy)
        pts = [(x0, y, z) for z, y in poly_zy] + [(x1, y, z) for z, y in poly_zy]
        if rot_pivot is not None and abs(rot_ang) > 1e-6:
            pts = rot_x(pts, rot_pivot, rot_ang)
        faces = [tuple(range(n)), tuple(range(n, 2 * n))]
        faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        self.add(pts, faces, tone, mottle)

    def rod(self, a, b, r, tone=G_TIMBER, sides=8, mottle=0.05):
        d = norm3(sub(b, a))
        up = (0.0, 1.0, 0.0) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0)
        u = norm3(cross(d, up))
        v = cross(d, u)
        ring = [add3(scale3(u, math.cos(2.0 * math.pi * k / sides) * r), scale3(v, math.sin(2.0 * math.pi * k / sides) * r)) for k in range(sides)]
        pts = [add3(a, q) for q in ring] + [add3(b, q) for q in ring]
        faces = [tuple(range(sides)), tuple(range(sides, 2 * sides))]
        faces += [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)]
        self.add(pts, faces, tone, mottle)

    def finish(self, root, mat):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata([xyz(v) for v in self.verts], [], [tuple(t) for t in self.tris])
        mesh.update()
        for poly in mesh.polygons:
            poly.use_smooth = False
        if self.colored:
            attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
            for poly, c in zip(mesh.polygons, self.colors):
                for li in poly.loop_indices:
                    attr.data[li].color = common.rgba(c)
            mesh.color_attributes.active_color = attr
        if mat is not None:
            mesh.materials.append(mat)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = root
        return obj


def make_matte_material(name="raft_matte"):
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.92
    bsdf.inputs["Metallic"].default_value = 0.0
    attr = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Color"
    mat.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def build_end_frame(base, col):
    """Timber portal frame on battered stone feet, clear lane 13.5 m, head beam underside 10.45 m."""
    for sx in (-1.0, 1.0):
        px = sx * POST_CX
        # Battered stone foot skirt (-1.6..+1.15) seated deep for sloped Quay/Loom edges.
        base.tapered_box(px, 0.0, FOOT_BOT_Y, 1.15, 0.88, 0.94, 0.62, 0.66, G_STONE)
        # Main heavy vertical timber post (sits cleanly outside +-6.75 m lane).
        base.box((px - POST_W * 0.5, 1.10, -POST_D * 0.5), (px + POST_W * 0.5, HEAD_TOP_Y + 0.55, POST_D * 0.5), G_TIMBER)
        # Simple post-only box collider (12 tris per post, 24 total).
        col.box((px - POST_W * 0.5, FOOT_BOT_Y, -POST_D * 0.5), (px + POST_W * 0.5, HEAD_UNDERSIDE_Y, POST_D * 0.5))
        # Dark collar bands at post foot and under head beam.
        base.box((px - POST_W * 0.54, 1.10, -POST_D * 0.54), (px + POST_W * 0.54, 1.55, POST_D * 0.54), G_DARK)
        base.box((px - POST_W * 0.54, HEAD_UNDERSIDE_Y - 0.35, -POST_D * 0.54), (px + POST_W * 0.54, HEAD_UNDERSIDE_Y + 0.05, POST_D * 0.54), G_DARK)
        # Outside angled buttress strut + stone pad (never enters the 13.5 m free lane).
        outer_x = sx * (POST_CX + 2.45)
        base.tapered_box(outer_x, 0.0, FOOT_BOT_Y, 0.65, 0.52, 0.56, 0.40, 0.44, G_STONE)
        base.rod((outer_x, 0.55, 0.0), (px + sx * 0.25, 7.60, 0.0), 0.26, G_TIMBER, sides=6)
        base.rod((px + sx * 0.25, 3.60, 0.0), (px + sx * 1.45, 3.60, 0.0), 0.16, G_TIMBER, sides=5)
        # High interior knee brace (stays above y = 8.4 m and well clear of the raft/ball).
        base.rod((px - sx * 0.25, 8.65, 0.0), (px - sx * 2.05, HEAD_UNDERSIDE_Y + 0.10, 0.0), 0.22, G_TIMBER, sides=6)
        # Twin upper anchor tie-back cap ears.
        base.box((px - 0.26, HEAD_TOP_Y + 0.55, -0.32), (px + 0.26, HEAD_TOP_Y + 0.85, 0.32), G_DARK)

    # Heavy head beam spanning cleanly between both posts (underside exact y = 10.45 m).
    base.box((-8.35, HEAD_UNDERSIDE_Y, -0.52), (8.35, HEAD_TOP_Y, 0.52), G_TIMBER)
    # Upper cap ridge tie beam.
    base.box((-7.85, HEAD_TOP_Y, -0.38), (7.85, HEAD_TOP_Y + 0.32, 0.38), G_DARK)

    # Twin cable saddles aligned to x = +-0.20, y = 9.98 (straight through quay_raft ring hole).
    for sx in (-1.0, 1.0):
        cx = sx * CABLE_X
        base.box((cx - 0.16, CABLE_Y - 0.16, -0.62), (cx + 0.16, HEAD_UNDERSIDE_Y + 0.05, 0.62), G_DARK)
        base.rod((cx, CABLE_Y, -0.78), (cx, CABLE_Y, 0.78), 0.15, G_ROPE, sides=8)


def build_chock_whole(base, mark, col):
    """Ball-high (~1.95 m) timber wedge chock holding a rope tied up to a ~4 m post beside it."""
    # Ground anchor footplate.
    base.box((-0.92, -0.18, -1.18), (0.92, 0.28, 1.18), G_STONE)
    # Heavy triangular wedge timber body (front slopes up facing -Z toward incoming ram).
    wedge_zy = [(-1.05, 0.26), (1.05, 0.26), (1.05, 1.92), (0.40, 1.92), (-1.05, 0.85)]
    base.prism_x(wedge_zy, -0.72, 0.72, G_TIMBER)
    # Dark rope-holding yoke/pin on top notch.
    base.box((-0.82, 1.48, 0.45), (0.82, 1.98, 0.96), G_DARK)
    base.rod((-0.88, 1.72, 0.70), (0.88, 1.72, 0.70), 0.14, G_ROPE, sides=8)
    # Tall ~4.1 m timber mooring post beside the chock so it reads from 60 m ("this holds that").
    px, pz = 1.85, 0.70
    base.tapered_box(px, pz, -0.18, 0.58, 0.50, 0.50, 0.34, 0.34, G_STONE)
    base.box((px - 0.26, 0.54, pz - 0.26), (px + 0.26, 4.10, pz + 0.26), G_TIMBER)
    base.box((px - 0.30, 3.45, pz - 0.30), (px + 0.30, 3.72, pz + 0.30), G_DARK)
    base.box((px - 0.28, 4.02, pz - 0.28), (px + 0.28, 4.22, pz + 0.28), G_DARK)
    # Small cross-cleat near top so the silhouette reads as a mooring post from 60 m.
    base.box((px - 0.62, 3.52, pz - 0.11), (px + 0.62, 3.66, pz + 0.11), G_TIMBER)
    # Taut held tarred rope running from the chock yoke up to the post's upper tie collar (+ short tail).
    base.rod((0.72, 1.72, 0.70), (px - 0.22, 3.56, pz), CABLE_R, G_ROPE, sides=8, mottle=0.04)
    base.rod((px + 0.22, 3.56, pz), (px + 0.95, 3.30, pz + 0.85), CABLE_R, G_ROPE, sides=8, mottle=0.04)
    # Separate cream "yours to use" mark (own node: quay_chock_mark), flush chevron-and-band on sloping face.
    dz, dy = 0.40 - (-1.05), 1.92 - 0.85
    ln = math.sqrt(dz * dz + dy * dy)
    tz, ty = dz / ln, dy / ln
    nz, ny = -dy / ln, dz / ln
    thick = 0.055

    def _slope_quad(pts_xu, sink=-0.015, lift=thick):
        # pts_xu: list of (x, u) where u in [0, ln] runs up the slope from (-1.05, 0.85) toward (0.40, 1.92).
        n = len(pts_xu)
        verts = []
        for off in (sink, lift):
            for x, u in pts_xu:
                z = -1.05 + tz * u + nz * off
                y = 0.85 + ty * u + ny * off
                verts.append((x, y, z))
        faces = [tuple(range(n)), tuple(range(n, 2 * n))]
        faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        mark.add(verts, faces, G_CREAM, mottle=0.015)

    # Lower horizontal cream ram band + crisp upward chevron (two convex arms) pointing to the rope yoke.
    _slope_quad([(-0.50, 0.24), (0.50, 0.24), (0.50, 0.56), (-0.50, 0.56)])
    _slope_quad([(-0.46, 0.78), (-0.46, 1.06), (0.0, 1.66), (0.0, 1.38)])
    _slope_quad([(0.0, 1.38), (0.0, 1.66), (0.46, 1.06), (0.46, 0.78)])
    # Simple box colliders: ball-high chock wedge + mooring post beside it.
    col.box((-0.92, 0.0, -1.18), (0.92, 1.95, 1.18))
    col.box((px - 0.28, 0.0, pz - 0.28), (px + 0.28, 4.10, pz + 0.28))


def build_chock_broken(base):
    """Knocked-away split chock: low footplate (<= 0.10 m) and halves pushed >= 1.5 m clear of lane center."""
    # Low cracked footplate flush to the deck (top exact y = 0.09 m <= 0.10 m so balls roll cleanly over).
    base.box((-0.92, -0.18, -1.18), (0.92, 0.09, 1.18), G_STONE)
    # Two split wedge halves knocked wide outward to |x| >= 1.58 m (3.16 m free center lane, no collider).
    left_zy = [(-0.88, -0.18), (0.72, -0.18), (0.72, 0.36), (-0.36, 0.28), (-0.88, 0.08)]
    base.prism_x(left_zy, -2.62, -1.58, G_TIMBER)
    right_zy = [(-0.44, -0.18), (1.06, -0.18), (1.06, 0.44), (0.16, 0.34), (-0.44, 0.10)]
    base.prism_x(right_zy, 1.58, 2.64, G_TIMBER)
    # Snapped yoke stub resting flush on the low footplate (top 0.099 m <= 0.10 m, avoids coplanar z-fight at 0.09).
    base.box((-0.78, -0.02, 0.48), (0.74, 0.099, 0.72), G_DARK)


def build_rope_span(base):
    """1.0 m stretchable thick tarred rope unit running exact z = 0.0..1.0."""
    base.rod((0.0, 0.0, 0.0), (0.0, 0.0, 1.0), CABLE_R, G_ROPE, sides=8, mottle=0.04)


def gltf_metrics(path):
    data = Path(path).read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + length])
    tris = verts = draws = 0
    lo, hi = [float("inf")] * 3, [-float("inf")] * 3
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            p = doc["accessors"][prim["attributes"]["POSITION"]]
            verts += p["count"]
            tris += doc["accessors"][prim["indices"]]["count"] // 3
            draws += 1
            for k in range(3):
                lo[k], hi[k] = min(lo[k], p["min"][k]), max(hi[k], p["max"][k])
    return {"triangles": tris, "vertices": verts, "primitives": draws, "materials": [m["name"] for m in doc.get("materials", [])],
            "nodes": [n["name"] for n in doc["nodes"]], "bounds": {"min": lo, "max": hi}}


def export_part(out, fname, surfaces, col_surf=None):
    common.reset()
    root = common.empty(fname + "_root")
    mat = make_matte_material("raft_matte")
    for s in surfaces:
        s.finish(root, mat)
    if col_surf is not None:
        col_surf.finish(root, None)
    path = out / (fname + ".glb")
    common.export(root, str(path))
    m = gltf_metrics(path)
    m["sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
    print("QUAY_BRIDGE_EXPORT", fname, json.dumps(m, sort_keys=True))
    return m


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=str(MODELS))
    args = parser.parse_args(argv)
    out = Path(args.out_dir)
    out.mkdir(parents=True, exist_ok=True)

    f_base = Surface("quay_bridge_frame", 4101)
    f_col = Surface("quay_bridge_frame-col", 4101, colored=False)
    build_end_frame(f_base, f_col)
    export_part(out, "quay_bridge_frame", [f_base], f_col)

    c_base = Surface("quay_chock", 4102)
    c_mark = Surface("quay_chock_mark", 4103)
    c_col = Surface("quay_chock-col", 4102, colored=False)
    build_chock_whole(c_base, c_mark, c_col)
    export_part(out, "quay_chock", [c_base, c_mark], c_col)

    cb_base = Surface("quay_chock_broken", 4104)
    build_chock_broken(cb_base)
    export_part(out, "quay_chock_broken", [cb_base])

    r_base = Surface("quay_rope_span", 4105)
    build_rope_span(r_base)
    export_part(out, "quay_rope_span", [r_base])


if __name__ == "__main__":
    main()
