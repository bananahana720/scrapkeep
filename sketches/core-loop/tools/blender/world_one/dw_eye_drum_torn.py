"""The Dam Warden's eye drum after a blow: dw_eye_drum_torn.glb, in the axes and at the pivot of dw_eye_drum.glb.

A third of its shell tears off with each of the first two blows. What is under it is a wound cable on a spoked
spool, and ends of cable that burst out of the hole.

References: a four ton wrecking ball in a car (the struck panel folds round the ball and the paint stays on it in
sheets), a collapsed winch drum (flanges, cable and lagging in layers), a burst locomotive boiler (the tubes flare out
of the open shell in long curves, all anchored inside).

Nodes: Hull_1, Dial_1, Works_1 after the first blow; Hull_2, Dial_2, Works_2 after the second;
Cheek_1, Face_1, Cheek_2, Face_2 the two pieces, where they sat on the drum.

Run:
  python3 sketches/core-loop/tools/blender/world_one/dw_eye_drum_torn.py
after dw_eye_drum_skin.py, whose unwrap it takes over.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform
from mathutils.noise import noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, cyl_z, g, hn, ring_z  # noqa: E402
import common  # noqa: E402
import dw_eye_drum as whole  # noqa: E402

# Where each piece sits, in turns of the front as the ball sees the drum: from, to, in degrees from +X towards +Y.
CHEEKS = {1: (-28.0, 84.0), 2: (84.0, 176.0)}
# The lamp ring stays whole: it is what the ball has to hit. So do the back rim and the swivels of the cables.
R_IN = 3.36
R_OUT = 5.4
Z_FRONT = -3.4
Z_BACK = 1.25
JAG = 0.32
# No edge of a piece is longer than this, so that it can bend.
FINE = 1.7
LIP = 0.55
LIP_OVER = 0.9
# Off the picture: the shader takes it for bare iron. The inside of the shell and every torn edge lie here.
BARE_UV = (-1.0, -1.0)


def polar(deg, r):
    a = math.radians(deg)
    return math.cos(a) * r, math.sin(a) * r


def tear_line(deg, side):
    """A torn radial edge from the lamp ring out: (x, y) points, the same for both sides of the tear."""
    out = []
    steps = 7
    for i in range(steps + 1):
        r = R_IN + (R_OUT - R_IN) * i / steps
        off = 0.0 if i in (0, steps) else (hn(round(deg), i, side) - 0.5) * 2.0 * JAG
        x, y = polar(deg, r)
        nx, ny = polar(deg + 90.0, 1.0)
        out.append((x + nx * off, y + ny * off))
    return out


def cutter(first, last, name):
    low = tear_line(first, 3)
    high = tear_line(last, 3)
    outer = [polar(first + (last - first) * i / 10.0, R_OUT * 1.05) for i in range(1, 10)]
    inner = [polar(last + (first - last) * i / 12.0, R_IN + 0.10 * (i % 2)) for i in range(1, 12)]
    line = low + outer + list(reversed(high)) + inner
    bm = bmesh.new()
    front = [bm.verts.new(Vector(g(x, y, Z_FRONT))) for x, y in line]
    back = [bm.verts.new(Vector(g(x, y, Z_BACK + 0.35 * (hn(i, 7) - 0.5)))) for i, (x, y) in enumerate(line)]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    for i in range(len(line)):
        j = (i + 1) % len(line)
        bm.faces.new((front[j], front[i], back[i], back[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    layer = mesh.uv_layers.new(name="UVMap")
    for k in range(len(mesh.loops)):
        layer.data[k].uv = BARE_UV
    bpy.context.scene.collection.objects.link(obj)
    return obj


def select_only(objs):
    for o in bpy.context.scene.objects:
        o.select_set(o in objs)
    bpy.context.view_layer.objects.active = objs[0]


def cut(obj, by, how):
    """Each bolted part is cut alone: they stand in each other, and one cut through all of them makes thousands of slivers."""
    select_only([obj])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="LOOSE")
    bpy.ops.object.mode_set(mode="OBJECT")
    parts = list(bpy.context.selected_objects)
    for part in parts:
        mod = part.modifiers.new("cut", "BOOLEAN")
        mod.operation = how
        mod.solver = "EXACT"
        mod.object = by
        bpy.context.view_layer.objects.active = part
        bpy.ops.object.modifier_apply(modifier=mod.name)
    parts.remove(obj)
    for part in [q for q in parts if not q.data.polygons]:
        parts.remove(part)
        bpy.data.objects.remove(part)
    if parts:
        select_only([obj, *parts])
        bpy.ops.object.join()


def copy_of(obj, name):
    new = obj.copy()
    new.data = obj.data.copy()
    new.name = name
    new.data.name = name
    bpy.context.scene.collection.objects.link(new)
    return new


def refine(bm, longest, where):
    for _ in range(3):
        long = [e for e in bm.edges if e.calc_length() > longest and any(where(v.co.x, v.co.z) for v in e.verts)]
        if not long:
            break
        bmesh.ops.subdivide_edges(bm, edges=long, cuts=1)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])


def bend(obj, how, longest, where=lambda x, y: True):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    refine(bm, longest, where)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.004)
    for v in bm.verts:
        x, y, z = v.co.x, v.co.z, -v.co.y
        v.co = Vector(g(*how(x, y, z)))
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges[:], dist=0.01)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.validate()
    # The blade brings a slot of its own, which nothing wears.
    while len(obj.data.materials) > 1:
        obj.data.materials.pop()


def skin_of_whole():
    """The unwrap of the whole drum, by piece: its triangles, and where each lies on the baked picture."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(common.MODELS, "world_one", "dw_eye_drum.glb"), merge_vertices=False)
    came = [o for o in bpy.data.objects if o not in before]
    out = {}
    for kind in ("Drum", "Dial"):
        corners, uvs = [], []
        for o in [o for o in came if o.type == "MESH" and o.name.split(".")[0].startswith(kind)]:
            uv = o.data.uv_layers[0].data
            o.data.calc_loop_triangles()
            for t in o.data.loop_triangles:
                corners.append([o.matrix_world @ o.data.vertices[v].co for v in t.vertices])
                uvs.append([Vector((*uv[k].uv, 0.0)) for k in t.loops])
        tree = BVHTree.FromPolygons([c for tri in corners for c in tri], [(3 * i, 3 * i + 1, 3 * i + 2) for i in range(len(corners))])
        out[kind] = (tree, corners, uvs)
    for o in came:
        bpy.data.objects.remove(o)
    return out


def wear_skin(obj, skin):
    """Every face takes the place on the picture of the whole drum's face it lies on. A face that the whole drum does
    not have, the inside of the open shell, stays bare."""
    tree, corners, uvs = skin
    mesh = obj.data
    while mesh.uv_layers:
        mesh.uv_layers.remove(mesh.uv_layers[0])
    layer = mesh.uv_layers.new(name="UVMap")
    bare = 0
    for face in mesh.polygons:
        mid = obj.matrix_world @ face.center
        best = None
        for _at, way, i, off in tree.find_nearest_range(mid, 0.03):
            if abs(way.dot(face.normal)) > 0.98 and (best is None or off < best[0]):
                best = (off, i)
        for k in face.loop_indices:
            if best is None:
                layer.data[k].uv = BARE_UV
                continue
            at = obj.matrix_world @ mesh.vertices[mesh.loops[k].vertex_index].co
            layer.data[k].uv = barycentric_transform(at, *corners[best[1]], *uvs[best[1]])[:2]
        bare += best is None
    print("SKIN", obj.name, len(mesh.polygons), "faces,", bare, "not on the whole drum")


def near_tear(x, y, lines):
    """1 on a torn edge, 0 further than LIP_OVER from it."""
    deg = math.degrees(math.atan2(y, x))
    r = math.hypot(x, y)
    best = 99.0
    for line in lines:
        off = (deg - line + 180.0) % 360.0 - 180.0
        best = min(best, abs(math.radians(off)) * r)
    return max(0.0, 1.0 - best / LIP_OVER)


def lips(first, last):
    """What stays on the drum: its torn edges are pulled out after the piece that went."""
    def how(x, y, z):
        r = math.hypot(x, y)
        if r < R_IN + 0.05 or z > Z_BACK - 0.1:
            return x, y, z
        pull = near_tear(x, y, (first, last)) ** 2 * LIP * (0.5 + 0.9 * hn(round(x * 2), round(y * 2), 5))
        k = (r + pull) / r
        return x * k, y * k, z - 0.5 * pull
    return how


def crumple(first, last):
    """The piece: folded over its middle, its corners curled and its sheet buckled."""
    mid = math.radians((first + last) * 0.5)
    ux, uy = math.cos(mid), math.sin(mid)

    def how(x, y, z):
        along = x * ux + y * uy
        across = -x * uy + y * ux
        # The ends bend back against the curl of the barrel, the middle is stove in.
        along += 0.055 * across * across - 0.9 * math.exp(-((across / 1.5) ** 2 + ((z + 2.0) / 1.6) ** 2))
        z += 0.05 * across * across * (1.0 if across > 0 else -0.6)
        b = 0.24 * noise(Vector((x * 0.7, y * 0.7, z * 0.7)))
        along += b
        return along * ux - across * uy, along * uy + across * ux, z + b
    return how


def tube(part, points, r, color, segs=5):
    """A round cable through `points`, closed at both ends."""
    pts = [Vector(g(*p)) for p in points]
    rings = []
    up = Vector((0.31, 0.11, 0.94))
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = d.cross(up).normalized()
        b = d.cross(a).normalized()
        k = r * (1.0 if i < len(pts) - 1 else 0.55)
        rings.append([part.bm.verts.new(p + (a * math.cos(t * math.tau / segs) + b * math.sin(t * math.tau / segs)) * k)
                      for t in range(segs)])
    faces = [part.bm.faces.new(list(reversed(rings[0]))), part.bm.faces.new(rings[-1])]
    for i in range(len(rings) - 1):
        for t in range(segs):
            n = (t + 1) % segs
            faces.append(part.bm.faces.new((rings[i][t], rings[i][n], rings[i + 1][n], rings[i + 1][t])))
    part.paint(faces, "sluice_iron", color)


def works(name, open_arcs):
    p = Part(name)
    # The spool: a shaft, wound cable in rows, and a flange with spokes behind the dial.
    cyl_z(p, "sluice_iron", 2.55, 2.55, 3.5, segs=20, at_g=(0.0, 0.0, 0.0), color=dw.C_IRON_DK)
    for i in range(8):
        ring_z(p, "sluice_iron", 2.45, 3.22 - 0.10 * (i % 2), 0.36, segs=24, at_g=(0.0, 0.0, -1.5 + i * 0.4),
               color=dw.C_IRON_BRIGHT if i % 3 == 1 else (dw.C_IRON if i % 2 else dw.C_RUST_DK))
    for k in range(12):
        deg = k * 30.0 + 9.0
        x, y = polar(deg, 3.45)
        cbox(p, "sluice_iron", (1.45, 0.30, 0.26), (x, y, -1.78), dw.C_IRON if k % 2 else dw.C_RUST, ch=0.02,
             rot=(0.0, -math.radians(deg), 0.0))
    # Cable ends, thrown out of the hole in curves that fall at the end. No two are alike.
    n = 0
    for first, last in open_arcs:
        for i in range(9):
            n += 1
            deg = first + (last - first) * (i + 0.5) / 9.0 + 7.0 * (hn(n, 1) - 0.5)
            reach = 1.3 + 2.3 * hn(n, 2) ** 1.6
            z0 = -1.5 + 2.6 * hn(n, 3)
            fore = -1.7 * hn(n, 4)
            turn = 46.0 * (hn(n, 6) - 0.5)
            pts = []
            for s in range(6):
                u = s / 5.0
                x, y = polar(deg + turn * u * u, 2.9 + (1.0 + reach) * (u - 0.22 * u * u))
                pts.append((x, y - 1.5 * u ** 3 * reach * 0.5, z0 + fore * u * u))
            tube(p, pts, 0.085 + 0.05 * hn(n, 8), dw.C_IRON_BRIGHT if n % 3 == 0 else (dw.C_RUST if n % 3 == 1 else dw.C_IRON))
    return p


def main():
    dw.setup_dw_slots()
    dw.make_dial_material()
    root = common.empty("dw_eye_drum_torn")
    drum = Part("Drum")
    whole.fill_drum(drum, hollow=True)
    hull = dw.finish_dw(drum, parent=root, rust_strength=0.28)
    face = Part("Dial")
    whole._build_dial_disc(face, -whole.DIAL_Z, sign_z=-1.0)
    whole._build_dial_disc(face, whole.DIAL_Z, sign_z=1.0)
    dial = dw.finish_dw(face, parent=root, weather=False)
    skins = skin_of_whole()
    wear_skin(hull, skins["Drum"])
    wear_skin(dial, skins["Dial"])
    blades = {n: cutter(a, b, "cut_%d" % n) for n, (a, b) in CHEEKS.items()}
    # The second hole runs into the first, so no sliver is left standing between them.
    over = cutter(CHEEKS[2][0] - 12, CHEEKS[2][1], "cut_over")
    for n, (a, b) in CHEEKS.items():
        for kind, source in (("Cheek", hull), ("Face", dial)):
            piece = copy_of(source, "%s_%d" % (kind, n))
            cut(piece, blades[n], "INTERSECT")
            bend(piece, crumple(a, b), FINE)
            piece.parent = root
    for kind, source in (("Hull", hull), ("Dial", dial)):
        once = copy_of(source, kind + "_1")
        cut(once, blades[1], "DIFFERENCE")
        twice = copy_of(once, kind + "_2")
        cut(twice, over, "DIFFERENCE")
        bend(once, lips(*CHEEKS[1]), FINE, lambda x, y: near_tear(x, y, CHEEKS[1]) > 0.0)
        ends = (CHEEKS[1][0], CHEEKS[2][1])
        bend(twice, lips(*ends), FINE, lambda x, y: near_tear(x, y, ends) > 0.0)
        once.parent = twice.parent = root
    for gone in [hull, dial, over, *blades.values()]:
        bpy.data.objects.remove(gone)
    for n in (1, 2):
        arcs = [CHEEKS[k] for k in range(1, n + 1)]
        dw.finish_dw(works("Works_%d" % n, arcs), parent=root, rust_strength=0.25)
    for o in common.tree(root):
        if o.type == "MESH":
            print("TORN", o.name, sum(len(f.vertices) - 2 for f in o.data.polygons), len(o.data.materials))
    # The fight paints the drum itself, so the dial's pictures stay home.
    nodes = bpy.data.materials["dw_enamel"].node_tree.nodes
    for node in [n for n in nodes if n.type in ("TEX_IMAGE", "NORMAL_MAP")]:
        nodes.remove(node)
    dw.export_dw(root, "dw_eye_drum_torn", max_tris=34000, max_draws=10)


if __name__ == "__main__":
    main()
