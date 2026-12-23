"""Drifting Quay raft module (World 3 Islands): one repeatable piece, 12 m long x 14 m wide.

Convention: +Y up, ride along +Z, centred on (0, 0, 0) with the flat closed deck top at exact y = 0.0.
Repeats cleanly along Z at steps of 12.0 m (z = -6.0..+6.0) with no seam gap and no doubled cross-beam.
Collider `quay_raft-col` is a single box: (-7.0, -0.80, -6.0) to (+7.0, 0.0, +6.0).
Grey-form pass uses neutral matte vertex colours on a single material (`raft_matte`, 1 draw).

  /Applications/Blender.app/Contents/MacOS/Blender --background --threads 2 --python-exit-code 1 \\
      --python sketches/core-loop/tools/blender/park/quay_raft.py -- [--out-dir DIR]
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

LENGTH_M = 12.0
WIDTH_M = 14.0
HX = WIDTH_M * 0.5   # 7.0
HZ = LENGTH_M * 0.5  # 6.0
DECK_THICK = 0.14
BEAM_X = 5.10
BEAM_Y = -0.48
BEAM_R = 0.34
CROSS_ZS = (-4.2, -1.4, 1.4, 4.2)  # strictly inside +-6.0 so repeated rafts never double a beam
RING_Y = 9.6
RING_R = 0.72
RING_TUBE = 0.11
MAX_TRIS = 3000

# Neutral grey-form tones only (no red, orange, teal, granite, or glow).
DECK_A = ("d6d5d0", "c4c3be", "9b9a96")
DECK_B = ("cac9c4", "b8b7b2", "8f8e8a")
BEAM_T = ("a2a09a", "8e8c86", "676560")
ROPE_T = ("b8b5ae", "a5a29b", "7d7a74")
BAG_T = ("c0bdb6", "adaba4", "82807a")
TAR_T = ("3b3d3e", "2e3031", "1e2021")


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


def lerp3(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def norm3(v):
    ln = math.sqrt(dot(v, v))
    return tuple(c / ln for c in v) if ln > 1e-9 else (0.0, 1.0, 0.0)


class Surface:
    def __init__(self, name, seed, colored=True):
        self.name = name
        self.colored = colored
        self.rng = random.Random(seed)
        self.verts, self.tris, self.colors = [], [], []

    def add(self, verts, faces, tone=DECK_A, mottle=0.06):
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
                c = cross(sub(ring[k], ring[0]), sub(ring[k + 1], ring[0]))
                n = add3(n, c)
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
            c = mixf(base, hexf("202223") if t < 0 else hexf("e2e1dc"), abs(t))
            for k in range(1, len(idx) - 1):
                self.tris.append((idx[0], idx[k], idx[k + 1]))
                self.colors.append(c)

    def box(self, lo, hi, tone=DECK_A, mottle=0.06, skip=()):
        xs, ys, zs = (lo[0], hi[0]), (lo[1], hi[1]), (lo[2], hi[2])
        pts = [(xs[i], ys[j], zs[k]) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
        faces = {
            "-x": (0, 1, 3, 2), "+x": (4, 5, 7, 6),
            "-y": (0, 1, 5, 4), "+y": (2, 3, 7, 6),
            "-z": (0, 2, 6, 4), "+z": (1, 3, 7, 5),
        }
        self.add(pts, [f for name, f in faces.items() if name not in skip], tone, mottle)

    def rod(self, a, b, r, tone, sides=8, r_end=None, mottle=0.06):
        r1 = r if r_end is None else r_end
        d = norm3(sub(b, a))
        up = (0.0, 1.0, 0.0) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0)
        u = norm3(cross(d, up))
        v = cross(d, u)
        ring0 = [add3(scale3(u, math.cos(2.0 * math.pi * k / sides) * r), scale3(v, math.sin(2.0 * math.pi * k / sides) * r)) for k in range(sides)]
        ring1 = [add3(scale3(u, math.cos(2.0 * math.pi * k / sides) * r1), scale3(v, math.sin(2.0 * math.pi * k / sides) * r1)) for k in range(sides)]
        pts = [add3(a, q) for q in ring0] + [add3(b, q) for q in ring1]
        faces = [tuple(range(sides)), tuple(range(sides, 2 * sides))]
        faces += [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)]
        self.add(pts, faces, tone, mottle)

    def ballast_bag(self, center, rx, ry, rz, tone=BAG_T):
        """Low-poly slumped canvas sack hung from the beams."""
        segs = 8
        rings = [
            (-1.00, 0.28),
            (-0.65, 0.88),
            (-0.15, 1.04),
            (0.45, 0.90),
            (0.85, 0.48),
            (1.00, 0.16),
        ]
        pts = []
        for yf, rf in rings:
            for k in range(segs):
                ang = 2.0 * math.pi * k / segs
                bulge = 1.0 + 0.05 * math.sin(ang * 2.0 + yf * 2.0)
                pts.append((
                    center[0] + math.cos(ang) * rx * rf * bulge,
                    center[1] + yf * ry,
                    center[2] + math.sin(ang) * rz * rf * bulge,
                ))
        faces = [tuple(range(segs)), tuple(range((len(rings) - 1) * segs, len(rings) * segs))]
        for r_i in range(len(rings) - 1):
            base0 = r_i * segs
            base1 = (r_i + 1) * segs
            for k in range(segs):
                kn = (k + 1) % segs
                faces.append((base0 + k, base0 + kn, base1 + kn, base1 + k))
        self.add(pts, faces, tone, mottle=0.07)

    def finish(self, root):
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
            mesh.materials.append(raft_material())
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = root
        return obj


def raft_material():
    mat = bpy.data.materials.get("raft_matte")
    if mat is not None:
        return mat
    mat = bpy.data.materials.new("raft_matte")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.92
    bsdf.inputs["Metallic"].default_value = 0.0
    attr = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Color"
    mat.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def build_raft(base, col):
    # Single simple box collider: exact 14 m wide x 12 m long, flat top at y = 0.0.
    col.box((-HX, -0.80, -HZ), (HX, 0.0, HZ))

    # Flush outer fascia beams running the full 12 m (strong edge read at 60 m against cloud sea).
    fascia_w = 0.24
    base.box((-HX, -0.44, -HZ), (-HX + fascia_w, 0.0, HZ), BEAM_T, mottle=0.05)
    base.box((HX - fascia_w, -0.44, -HZ), (HX, 0.0, HZ), BEAM_T, mottle=0.05)

    # Closed flat bleached plank deck (16 lengthwise planks, exact seam z = -6.0..+6.0, top y = 0.0).
    inner_x0, inner_x1 = -HX + fascia_w, HX - fascia_w
    n_planks = 16
    pw = (inner_x1 - inner_x0) / n_planks
    for i in range(n_planks):
        xa = inner_x0 + i * pw
        xb = inner_x0 + (i + 1) * pw
        tone = DECK_A if i % 2 == 0 else DECK_B
        base.box((xa, -DECK_THICK, -HZ), (xb, 0.0, HZ), tone, mottle=0.045)

    # Two long round beams directly underneath, exact z = -6.0..+6.0 so ends meet seamlessly.
    for sx in (-1.0, 1.0):
        base.rod((sx * BEAM_X, BEAM_Y, -HZ), (sx * BEAM_X, BEAM_Y, HZ), BEAM_R, BEAM_T, sides=10)
        # Tarred rope binding straps securing the beams inside the ends (no end overhang).
        for bz in (-4.8, 4.8):
            base.rod((sx * BEAM_X, BEAM_Y, bz - 0.14), (sx * BEAM_X, BEAM_Y, bz + 0.14), BEAM_R + 0.04, TAR_T, sides=8)

    # Four interior cross-bearers (strictly inside +-6.0 so repeated rafts never double a seam beam).
    for cz in CROSS_ZS:
        base.box((-HX + 0.20, -0.46, cz - 0.22), (HX - 0.20, -DECK_THICK + 0.02, cz + 0.22), BEAM_T, mottle=0.05)

    # Four corner suspension ropes converging up to one heavy overhead hanging ring.
    ring_center = (0.0, RING_Y, 0.0)
    knot_top = (0.0, RING_Y - RING_R - 0.04, 0.0)
    corners = [(-6.55, -0.04, -4.85), (6.55, -0.04, -4.85), (-6.55, -0.04, 4.85), (6.55, -0.04, 4.85)]
    for cx, cy, cz in corners:
        # Dark tarred lashing eye / cleat seated cleanly on the deck edge.
        base.box((cx - 0.20, -0.44, cz - 0.22), (cx + 0.20, 0.04, cz + 0.22), TAR_T, mottle=0.04)
        base.rod((cx, cy, cz), knot_top, 0.085, ROPE_T, sides=6)
        # Dark tarred whipping bands spaced along each suspension rope.
        for bt in (0.08, 0.34, 0.60, 0.86):
            p0 = lerp3((cx, cy, cz), knot_top, max(0.0, bt - 0.018))
            p1 = lerp3((cx, cy, cz), knot_top, min(1.0, bt + 0.018))
            base.rod(p0, p1, 0.115, TAR_T, sides=6)

    # Heavy tarred knot collar + overhead hanging ring (vertical in x-y plane).
    base.rod((0.0, RING_Y - RING_R - 0.42, 0.0), (0.0, RING_Y - RING_R + 0.06, 0.0), 0.26, TAR_T, sides=8)
    segs = 12
    ring_pts = [(math.cos(2.0 * math.pi * k / segs) * RING_R, RING_Y + math.sin(2.0 * math.pi * k / segs) * RING_R, 0.0) for k in range(segs)]
    for k in range(segs):
        base.rod(ring_pts[k], ring_pts[(k + 1) % segs], RING_TUBE, TAR_T, sides=6)

    # One torn loose hemp rope end hanging down at one corner (reads at 60 m as loose road).
    torn_pts = [
        (6.55, -0.20, -5.20),
        (6.88, -1.15, -5.36),
        (7.10, -2.30, -5.45),
        (6.95, -3.55, -5.32),
        (6.72, -4.65, -5.18),
        (6.58, -5.35, -5.10),
    ]
    base.box((6.38, -0.44, -5.38), (6.72, -0.04, -5.02), TAR_T, mottle=0.04)
    for k in range(len(torn_pts) - 1):
        r0 = 0.105 if k < 3 else 0.095
        r1 = 0.095 if k < 3 else 0.082
        base.rod(torn_pts[k], torn_pts[k + 1], r0, ROPE_T, sides=6, r_end=r1)
    # Tarred whipping band near the break + 3 frayed hanging strands.
    base.rod(lerp3(torn_pts[0], torn_pts[1], 0.15), lerp3(torn_pts[0], torn_pts[1], 0.45), 0.125, TAR_T, sides=6)
    base.rod(lerp3(torn_pts[-2], torn_pts[-1], 0.55), torn_pts[-1], 0.11, TAR_T, sides=6)
    tail_top = torn_pts[-1]
    for dx, dy, dz in ((-0.16, -0.78, 0.10), (0.08, -0.92, -0.08), (0.20, -0.62, 0.14)):
        base.rod(tail_top, add3(tail_top, (dx, dy, dz)), 0.042, ROPE_T, sides=5, r_end=0.018)

    # Two canvas ballast bags underneath, slung in rope cradles tied straight into the beams.
    for bx, bz in ((-2.2, -2.0), (2.2, 2.0)):
        by = -1.62
        base.ballast_bag((bx, by, bz), 1.35, 0.88, 1.48, tone=BAG_T)
        # Neck tie collar + 4 cradle straps looping straight up into the deck cross-bearers.
        base.rod((bx, by + 0.72, bz), (bx, by + 0.94, bz), 0.24, TAR_T, sides=6)
        for sx in (-0.82, 0.82):
            for sz in (-0.85, 0.85):
                anchor_z = -1.4 if bz < 0 else 1.4
                anchor_x = max(-HX + 0.5, min(HX - 0.5, bx + sx * 1.45))
                base.rod((bx + sx * 0.78, by - 0.25, bz + sz * 0.65), (bx + sx * 0.92, by + 0.48, bz + sz * 0.65), 0.055, ROPE_T, sides=5)
                base.rod((bx + sx * 0.92, by + 0.48, bz + sz * 0.65), (anchor_x, -0.34, anchor_z), 0.055, ROPE_T, sides=5)
        # Cradle bottom loop tying the straps around the underside of each bag.
        base.rod((bx - 0.75, by - 0.72, bz - 0.55), (bx + 0.75, by - 0.72, bz - 0.55), 0.06, TAR_T, sides=5)
        base.rod((bx - 0.75, by - 0.72, bz + 0.55), (bx + 0.75, by - 0.72, bz + 0.55), 0.06, TAR_T, sides=5)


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


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=str(MODELS))
    args = parser.parse_args(argv)
    out = Path(args.out_dir)
    out.mkdir(parents=True, exist_ok=True)

    base = Surface("quay_raft", 3101)
    col = Surface("quay_raft-col", 3101, colored=False)
    build_raft(base, col)

    assert len(base.tris) <= MAX_TRIS, ("base tris", len(base.tris), MAX_TRIS)
    assert len(col.tris) == 12, ("simple box collider expected 12 tris", len(col.tris))

    common.reset()
    root = common.empty("quay_raft_root")
    base.finish(root)
    col.finish(root)
    path = out / "quay_raft.glb"
    common.export(root, str(path))
    m = gltf_metrics(path)
    m["base_tris"] = len(base.tris)
    m["col_tris"] = len(col.tris)
    m["sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
    print("QUAY_RAFT_EXPORT", json.dumps(m, sort_keys=True))


if __name__ == "__main__":
    main()
