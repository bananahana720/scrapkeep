"""Park recipe family "anchors": the harpoon anchor posts a `greybox:anchor_field` park row stands up in a lattice.

  anchor_hoodoo_a/_b/_c    sandstone hoodoo: a talus skirt, a column of banded red and cream strata narrowing to a waist,
                           and a darker caprock on top. a: upright, six bands, broad cap; b: leaning, eight thin bands,
                           tilted cap; c: squat waist high up, five thick bands, a two-slab cap.
                           (hoodoo_field, slickrock, butte, spire, mesa_rim)
  anchor_basalt_a/_b/_c    dark basalt lava pillars: hexagonal columns, each with a cooled crust lip at its top and drips
                           hanging down its faces, and a faint warm glow band (vertex colour only) just above the ground.
                           a: a cluster of five; b: one leaning pillar with two stubs; c: six columns stepping up.
                           (lava_tube, sinkhole, cenote_pool)
  anchor_timber_a/_b/_c    mine timber set post on a stone footing: square timber with iron strap bands, a bolted cap
                           block, and a riveted copper plate with a brass lug and anchor ring near the top.
                           a: four timbers, three straps; b: one solid timber, two straps, knee braces under a wide cap;
                           c: two timbers, four straps, a tall cap turned along z.
                           (adit, flume, penstock, dam_face, cliff_dwelling)
  anchor_saguaro_a/_b/_c   saguaro cactus, ribbed, with a woody foot and arms that turn up (the planted saguaro's skeleton).
                           a: two arms opposite; b: one arm and a slight lean; c: two arms, one low and one high.
                           (saguaro_stand)
  anchor_cairn_a/_b/_c     stacked flat-stone cairn with an iron pin and cable ring on the top stone.
                           a: eight neat stones; b: ten thin stones drifting to one side; c: six chunky stones.
                           (sky_island)

Soft toy (Andrew, 18 Oct): polish.enable below opts the kit into tools/blender/POLISH.md. Each convex piece is bevelled on its
hard edges (a few cm to 0.2 m, never more than a quarter of the piece's thinnest side) and smooth shaded; edges past a
per-piece crease angle stay hard (hex basalt corners, timber and strap corners keep a crisp bevelled edge). Round profiles
carry 8 to 24 sides (hoodoo 12 to 14, cairn 12 to 16, saguaro 22 sides with 11 ribs, the small rings 12 segments of 4), and the AO and edge-wear bake
multiplies the `enamel` vertex colour. The bake runs on the render mesh before the `-col` box is attached, so the box
casts no occlusion and gets no UV. The render mesh carries a zeroed TEXCOORD_0 and the `Bake` UV map (TEXCOORD_1); the
loader ignores UVs. Whether normals stay right under the loader's Y stretch is NOT verified here: it depends on how the
MultiMesh path of Godot's scene shader builds the normal matrix (no engine shader source was available to read), so check
the shading of a strongly stretched post on screen before trusting it.

Open joints: the strata bands (hoodoo) and the cairn stones sit on the piece below with their bottom ring overhanging its
bevelled top, so each band or stone after the first gets a flat, unbevelled bottom cap (`Surface.floor`, one n-gon facing
down, its own piece so the bevel never rounds that hidden rim). No player sees through a joint from under a ledge, and
check_recipe asserts every joint is either floored or inside its support.

Authoring contract (the machine-side change to park_recipes.gd place_anchor_field reads it):
  +Y up; the origin at the post's base centre on the ground; the footprint inside the 8 m x 8 m post square
  (ANCHOR_POST_M): x and z in [-4, 4]. Authored height exactly 10.0 m, of which 1.0 m (y -1 to 0) is the part sunk into
  the ground (ANCHOR_SINK_M): geometry spans y -1 to 9. The loader stretches Y only, by tall / 10 per row (tall =
  size[1] + ANCHOR_SINK_M, 0.3x to 3x and beyond), with the instance at y = ground - ANCHOR_SINK_M + tall / 10, so authored
  y -1 meets the box collider's bottom and y 9 its top. The identity feature (caprock, crust and drips, cap block and
  eye, crown and collar, pin and ring) sits in the top 20 % (y 7 and up); every round feature is a horizontal ring or a
  vertical column, which stay round under a Y stretch. Geometry is continuous from y -1 up, so no part floats at any
  stretch.
  Instanced through one MultiMesh per field: each render mesh is at most 1,000 triangles (BASE_TRIS; 400 before the soft-toy
  pass, 700 before the 19 Oct ruling on #149; the dam and crown fields each draw over 6,000 posts, so going above 1,000 needs a
  quiet-machine 4080 frame check first), a single mesh, a single material (`enamel`, vertex colour as albedo, as ledges.py). Deliberate deviation from the park family convention: no detail
  shells (_detail1/_detail2); instanced posts get no shells. Each GLB still carries the collision mesh `<id>-col`
  (the 8 x 8 x 10 post box, never drawn) so it matches the family's file shape; the loader keeps its BoxShape3D colliders.

Files per recipe id (assets/asset_budgets.json class detail: 4,000 triangles, 8,000 vertices, one draw):
  <id>.glb   the render mesh `<id>` and the collision mesh `<id>-col`

Colour: Southwest palette as vertex colour: sandstone c6a274, cream e6d9b8, iron-oxide red 9b513a, desert varnish 3a3027,
sage 7d8b6a, juniper 3f5a3e, basalt charcoal 242a28. The timber post is industrial, so iron, copper b77843 and brass
d9b44a appear there (and iron on the cairn ring). The basalt glow is a warm vertex colour, not an
emission. No texture, no light.

  prlimit -v12884901888 blender --background --threads 2 --python-exit-code 1 --python \\
      sketches/core-loop/tools/blender/park/anchors.py -- [--out-dir DIR] [--count-only] [--log FILE]
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import random
import struct
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE.parent / "plants"))
import common
import polish
import saguaro_form

polish.enable(bevel=0.06, bevel_angle=50.0, sharp_angle=50.0, ao_rays=24, ao_reach=0.18, ao_strength=0.5, edge=0.12,
              bake_slots=("enamel",))

MODELS = Path(common.SKETCH) / "assets/models/park"

POST_HALF = 4.0
SINK = 1.0
TOP = 9.0
BASE_TRIS = 1000
DETAIL_VERTS = 8000
IDENTITY_Y = TOP - 2.0

RED = ("a65f43", "9b513a", "6a3626")
REDS = [RED, ("b3694a", "a85b3e", "78432d"), ("86513c", "7a4733", "52301f")]
CREAM = ("e6d9b8", "d2c5a5", "a39373")
CREAMS = [CREAM, ("ead8b4", "dac9a6", "a99a78")]
SANDTOP = ("d0b88c", "c6a274", "8a6c48")
CAPROCK = ("6e5c48", "5a4a3a", "3a3027")
CAPROCK2 = ("5e5040", "4a3e32", "2b241d")
VARNISH = ("3a3027", "3a3027", "2b241d")
BASALT = ("3b3f3c", "2c302e", "1f2321")
BASALT2 = ("464340", "363432", "242220")
CRUST = ("55493e", "443a31", "2b241d")
GLOW = ("a8582c", "8f4a26", "5e3020")
EMBER = ("c46a32", "b05c2a", "7a3a1c")
TIMBER = ("8a6440", "7a5636", "4a3220")
TIMBER_DARK = ("6b4a30", "5e4128", "3a2819")
FOOTING = ("b2a68e", "9c907a", "6e6454")
IRON = ("5a5853", "4a4844", "33312e")
COPPER = ("c48a52", "b77843", "7a4e2a")
BRASS = ("e0c060", "d9b44a", "9a7e30")
SAGUARO = ("66744c", "56663f", "3c4a2e")
SAGUARO_RIB = ("7c8a5e", "6c7a50", "4c5a3a")
WOOD = ("80705c", "6e604e", "463c30")
WOOD_DARK = ("685a4a", "58493b", "382f26")
BONE = ("b4a48a", "a2927a", "6e624f")
SAND = ("d8c39a", "c9ad80", "8a7050")
STONES = [SANDTOP, CREAM, RED, ("c8b494", "b3a07e", "7a6a50"), ("b78a62", "a8794f", "6e4e34")]
WARM_STONES = [RED, ("b78a62", "a8794f", "6e4e34")]
PALE_STONES = [SANDTOP, CREAM, ("c8b494", "b3a07e", "7a6a50")]


def hexf(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def mixf(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def xyz(v):
    return (v[0], -v[2], v[1])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def unit(a):
    n = math.sqrt(dot(a, a))
    return tuple(c / n for c in a)


class Surface:
    """Convex pieces added in Godot coordinates; every face is wound outward from its piece's centre, then fanned to
    triangles, so no winding is hand-written (ledges.py's Surface, trimmed to posts). The flat triangles feed the bounds and
    the triangle count; `finish` rebuilds each piece from its faces, bevels and smooths it (polish.finish) and joins them.
    `look` is the polish setting the next pieces take: bevel (m), segments, subsurf levels, bevel_angle (edges sharper than
    this are bevelled), sharp (edges sharper than this stay hard after the bevel) and fit (scale back to the unpolished box)."""

    def __init__(self, name, seed, colored=True):
        self.name, self.colored = name, colored
        self.rng = random.Random(seed)
        self.crng = random.Random(seed * 7919 + 17)
        self.floors = []
        self.joints = []
        self.verts, self.tris, self.colors = [], [], []
        self.pieces = []
        self.look = {}

    def add(self, verts, faces, tone=SANDTOP, mottle=0.1, centre=None):
        used = sorted({i for f in faces for i in f})
        remap = {old: k for k, old in enumerate(used)}
        pts = [verts[i] for i in used]
        if centre is None:
            centre = tuple(sum(p[k] for p in pts) / len(pts) for k in range(3))
        off = len(self.verts)
        self.verts.extend(pts)
        kept = []
        flat_tone = polish.options() is None
        piece_t = 0.0 if flat_tone else self.crng.uniform(-1, 1) * mottle
        for f in faces:
            ring = [pts[remap[i]] for i in f]
            n = (0.0, 0.0, 0.0)
            for k in range(1, len(ring) - 1):
                c = cross(sub(ring[k], ring[0]), sub(ring[k + 1], ring[0]))
                n = (n[0] + c[0], n[1] + c[1], n[2] + c[2])
            mid = tuple(sum(p[k] for p in ring) / len(ring) for k in range(3))
            idx = [off + remap[i] for i in f]
            if dot(n, sub(mid, centre)) < 0:
                idx.reverse()
                n = (-n[0], -n[1], -n[2])
            length = math.sqrt(dot(n, n))
            if length < 1e-9:
                continue
            kept.append(([i - off for i in idx], None))
            ny = n[1] / length
            base = hexf(tone[0] if ny > .6 else tone[2] if ny < -.6 else tone[1])
            if flat_tone:
                t = self.crng.uniform(-1, 1) * mottle
            else:
                t = piece_t
            c = mixf(base, hexf(VARNISH[0]) if t < 0 else hexf(CREAM[0]), abs(t))
            kept[-1] = (kept[-1][0], c)
            for k in range(1, len(idx) - 1):
                self.tris.append((idx[0], idx[k], idx[k + 1]))
                self.colors.append(c)
        if kept:
            self.pieces.append((pts, kept, dict(self.look)))

    def box(self, lo, hi, tone=SANDTOP, yaw=0.0, skip=(), mottle=0.1):
        xs, ys, zs = (lo[0], hi[0]), (lo[1], hi[1]), (lo[2], hi[2])
        pts = [(xs[i], ys[j], zs[k]) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
        if yaw:
            cx, cz = (lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2
            cs, sn = math.cos(yaw), math.sin(yaw)
            pts = [(cx + (p[0] - cx) * cs + (p[2] - cz) * sn, p[1], cz - (p[0] - cx) * sn + (p[2] - cz) * cs) for p in pts]
        faces = {"-x": (0, 1, 3, 2), "+x": (4, 5, 7, 6), "-y": (0, 1, 5, 4), "+y": (2, 3, 7, 6), "-z": (0, 2, 6, 4), "+z": (1, 3, 7, 5)}
        self.add(pts, [f for name, f in faces.items() if name not in skip], tone, mottle)

    def prism_z(self, poly_xy, z0, z1, tone, mottle=0.1):
        """A profile in (x, y) extruded along z from z0 to z1."""
        n = len(poly_xy)
        pts = [(x, y, z0) for x, y in poly_xy] + [(x, y, z1) for x, y in poly_xy]
        faces = [tuple(range(n)), tuple(range(n, 2 * n))]
        faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        self.add(pts, faces, tone, mottle)

    def prism_x(self, poly_zy, x0, x1, tone, mottle=0.1):
        """A profile in (z, y) extruded across x from x0 to x1."""
        n = len(poly_zy)
        pts = [(x0, y, z) for z, y in poly_zy] + [(x1, y, z) for z, y in poly_zy]
        faces = [tuple(range(n)), tuple(range(n, 2 * n))]
        faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        self.add(pts, faces, tone, mottle)

    def frustum(self, y0, y1, r0, r1, sides, tone, c0=(0.0, 0.0), c1=None, phase=0.0, radii=None, caps=(True, True), mottle=0.1):
        """A vertical column piece: an n-gon ring at y0 around c0 to one at y1 around c1 (x, z). `radii` multiplies each
        corner's radius (both rings alike, so the faces stay planar enough to read as cut stone). r1 0 ends in an apex."""
        c1 = c0 if c1 is None else c1
        radii = radii or [1.0] * sides
        ang = [phase + 2 * math.pi * k / sides for k in range(sides)]
        lo = [(c0[0] + math.cos(a) * r0 * m, y0, c0[1] + math.sin(a) * r0 * m) for a, m in zip(ang, radii)]
        if r1 <= 0.0:
            pts = lo + [(c1[0], y1, c1[1])]
            faces = [(k, (k + 1) % sides, sides) for k in range(sides)]
            if caps[0]:
                faces.append(tuple(range(sides)))
            self.add(pts, faces, tone, mottle)
            return lo, None
        hi = [(c1[0] + math.cos(a) * r1 * m, y1, c1[1] + math.sin(a) * r1 * m) for a, m in zip(ang, radii)]
        pts = lo + hi
        faces = [(k, (k + 1) % sides, sides + (k + 1) % sides, sides + k) for k in range(sides)]
        if caps[0]:
            faces.append(tuple(range(sides)))
        if caps[1]:
            faces.append(tuple(range(sides, 2 * sides)))
        self.add(pts, faces, tone, mottle)
        return lo, hi

    def floor(self, ring, tone, mottle=0.1):
        """Close a piece's open bottom ring with one flat n-gon facing down, as its own unbevelled piece (the rim sits hidden
        in the joint). Restores the caller's look."""
        keep, self.look = self.look, {"bevel": 0.0}
        cx = sum(p[0] for p in ring) / len(ring)
        cz = sum(p[2] for p in ring) / len(ring)
        self.add(list(ring), [tuple(range(len(ring)))], tone, mottle, centre=(cx, ring[0][1] + 1.0, cz))
        self.look = keep
        self.floors.append(ring)

    def rod(self, a, b, r, tone, sides=8, caps=(True, True)):
        """A round pole from a to b."""
        d = unit(sub(b, a))
        up = (0.0, 1.0, 0.0) if abs(d[1]) < .9 else (1.0, 0.0, 0.0)
        u = unit(cross(d, up))
        v = cross(d, u)
        ring = [tuple(math.cos(2 * math.pi * k / sides) * r * u[i] + math.sin(2 * math.pi * k / sides) * r * v[i] for i in range(3)) for k in range(sides)]
        pts = [tuple(a[i] + q[i] for i in range(3)) for q in ring] + [tuple(b[i] + q[i] for i in range(3)) for q in ring]
        faces = [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)]
        if caps[0]:
            faces.append(tuple(range(sides)))
        if caps[1]:
            faces.append(tuple(range(sides, 2 * sides)))
        self.add(pts, faces, tone, 0.12)

    def ring(self, centre, radius, tube, tone, segments=8, sides=4):
        """A horizontal ring (anchor or cable ring) as open tube segments, each its own convex piece; lying flat, it stays
        round under the loader's Y stretch."""
        for s in range(segments):
            a0, a1 = 2 * math.pi * s / segments, 2 * math.pi * (s + 1) / segments
            ends = []
            for a in (a0, a1):
                out = (math.cos(a), 0.0, math.sin(a))
                ends.append([(centre[0] + out[0] * (radius + math.cos(2 * math.pi * k / sides) * tube),
                              centre[1] + math.sin(2 * math.pi * k / sides) * tube,
                              centre[2] + out[2] * (radius + math.cos(2 * math.pi * k / sides) * tube)) for k in range(sides)])
            pts = ends[0] + ends[1]
            faces = [(k, (k + 1) % sides, sides + (k + 1) % sides, sides + k) for k in range(sides)]
            self.add(pts, faces, tone, 0.08)

    def drip(self, cx, cz, angle, apothem, y_top, length, width, tone):
        """A cooled drip hanging down a column face: a thin tetrahedron hugging the face at `angle`."""
        d = (math.cos(angle), math.sin(angle))
        t = (-d[1], d[0])
        a = apothem - .03
        pts = [(cx + d[0] * a + t[0] * width, y_top, cz + d[1] * a + t[1] * width),
               (cx + d[0] * a - t[0] * width, y_top, cz + d[1] * a - t[1] * width),
               (cx + d[0] * (a + .28), y_top - length * .3, cz + d[1] * (a + .28)),
               (cx + d[0] * a, y_top - length, cz + d[1] * a)]
        self.add(pts, [(0, 1, 2), (0, 1, 3), (0, 2, 3), (1, 2, 3)], tone, 0.1)

    def rock(self, centre, size, tone, yaw=None):
        """A jittered, chunky stone: a box with its corners moved by up to a quarter of its size."""
        r = self.rng
        lo = (centre[0] - size[0] / 2, centre[1] - size[1] / 2, centre[2] - size[2] / 2)
        pts = []
        for i in (0, 1):
            for j in (0, 1):
                for k in (0, 1):
                    p = [lo[0] + i * size[0], lo[1] + j * size[1], lo[2] + k * size[2]]
                    for a in range(3):
                        p[a] += r.uniform(-.25, .25) * size[a]
                    pts.append(tuple(p))
        faces = [(0, 1, 3, 2), (4, 5, 7, 6), (0, 1, 5, 4), (2, 3, 7, 6), (0, 2, 6, 4), (1, 3, 7, 5)]
        a = r.uniform(0, math.pi) if yaw is None else yaw
        cs, sn = math.cos(a), math.sin(a)
        pts = [(centre[0] + (p[0] - centre[0]) * cs + (p[2] - centre[2]) * sn, p[1],
                centre[2] - (p[0] - centre[0]) * sn + (p[2] - centre[2]) * cs) for p in pts]
        self.add(pts, faces, tone, 0.14)

    def bounds(self):
        lo = [min(v[k] for v in self.verts) for k in range(3)]
        hi = [max(v[k] for v in self.verts) for k in range(3)]
        return lo, hi

    def polished(self):
        """The pieces as one bmesh: each bevelled and smoothed alone under its own look, so a bevel never folds a thin piece
        into its neighbour, then triangulated the way common.Part does under polish."""
        opts = polish.options()
        out = bmesh.new()
        out.loops.layers.float_color.new("Color")
        for pts, faces, look in self.pieces:
            bm = bmesh.new()
            layer = bm.loops.layers.float_color.new("Color")
            vs = [bm.verts.new(xyz(p)) for p in pts]
            for idx, c in faces:
                face = bm.faces.new([vs[i] for i in idx])
                for loop in face.loops:
                    loop[layer] = common.rgba(c)
            bm.normal_update()
            o = dict(opts, bevel_segments=look.get("segments", 1), bevel_angle=look.get("bevel_angle", opts["bevel_angle"]),
                     sharp_angle=look.get("sharp", opts["sharp_angle"]), fit=look.get("fit", False))
            bm = polish.finish(bm, o, look.get("bevel", opts["bevel"]), look.get("subsurf", 0))
            polish._append(out, bm)
            bm.free()
        col = out.loops.layers.float_color["Color"]
        out.normal_update()
        for f in list(out.faces):
            if len(f.verts) > 4 and common._convex(f):
                vs = [loop.vert for loop in f.loops]
                color = tuple(f.loops[0][col])

                def flat(k):
                    w = vs[k:] + vs[:k]
                    return any((w[i].co - w[0].co).cross(w[i + 1].co - w[0].co).length < 1e-9 for i in range(1, len(w) - 1))
                k = next((k for k in range(len(vs)) if not flat(k)), 0)
                vs = vs[k:] + vs[:k]
                out.faces.remove(f)
                for i in range(1, len(vs) - 1):
                    nf = out.faces.new((vs[0], vs[i], vs[i + 1]))
                    for loop in nf.loops:
                        loop[col] = color
        fixed, alternate = [], []
        for f in out.faces:
            if len(f.verts) != 4:
                fixed.append(f)
                continue
            c = [tuple(v.co) for v in f.verts]
            d02, d13 = math.dist(c[0], c[2]), math.dist(c[1], c[3])
            first = d02 < d13 if abs(d02 - d13) > 1e-9 * max(d02, d13) else min(c[0], c[2]) < min(c[1], c[3])
            (fixed if first else alternate).append(f)
        bmesh.ops.triangulate(out, faces=fixed, quad_method="FIXED", ngon_method="EAR_CLIP")
        bmesh.ops.triangulate(out, faces=alternate, quad_method="ALTERNATE", ngon_method="EAR_CLIP")
        return polish._canonical(out)

    def finish(self, root):
        mesh = bpy.data.meshes.new(self.name)
        if self.colored and polish.options() is not None:
            bm = self.polished()
            bm.to_mesh(mesh)
            bm.free()
            self.polished_tris = len(mesh.polygons)
        else:
            mesh.from_pydata([xyz(v) for v in self.verts], [], [tuple(t) for t in self.tris])
            mesh.update()
            for poly in mesh.polygons:
                poly.use_smooth = False
        if self.colored:
            if mesh.color_attributes.get("Color") is None:
                attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
                for poly, c in zip(mesh.polygons, self.colors):
                    for li in poly.loop_indices:
                        attr.data[li].color = common.rgba(c)
            mesh.color_attributes.active_color = mesh.color_attributes["Color"]
            mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
            mesh.materials.append(stone_material())
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = root
        return obj


def stone_material():
    mat = bpy.data.materials.get("enamel")
    if mat is not None:
        return mat
    mat = bpy.data.materials.new("enamel")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = .93
    bsdf.inputs["Metallic"].default_value = 0.0
    attr = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Color"
    mat.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


ROCK_LOOK = {"bevel": 0.0}


def jitter(rng, sides, amount):
    return [1.0 + rng.uniform(-amount, amount) for _ in range(sides)]


def inside_by(ring, poly, margin):
    """True when every point of `ring` lies inside the convex polygon `poly` (3D points in order, x and z used) by at least
    `margin`."""
    n = len(poly)
    area = sum(poly[i][0] * poly[(i + 1) % n][2] - poly[(i + 1) % n][0] * poly[i][2] for i in range(n))
    sign = 1.0 if area > 0 else -1.0
    for q in ring:
        for i in range(n):
            a, b = poly[i], poly[(i + 1) % n]
            ex, ez = b[0] - a[0], b[2] - a[2]
            d = sign * (ex * (q[2] - a[2]) - ez * (q[0] - a[0])) / math.hypot(ex, ez)
            if d < margin - 1e-6:
                return False
    return True


def lerp_profile(profile, y):
    """Piecewise-linear radius along y from a [(y, r)] list."""
    if y <= profile[0][0]:
        return profile[0][1]
    for (ya, ra), (yb, rb) in zip(profile, profile[1:]):
        if y <= yb:
            return ra + (rb - ra) * (y - ya) / (yb - ya)
    return profile[-1][1]


HOODOO = {
    "a": {"sides": 14, "bands": 6, "profile": [(.3, 3.05), (2.4, 2.55), (5.2, 1.4), (6.6, 1.7), (7.4, 2.05)], "lean": (0.0, 0.0), "cap_y": 7.4,
          "cap": [(2.95, 3.25, 1.0), (2.75, 2.3, .6)], "tilt": (0.0, 0.0)},
    "b": {"sides": 12, "bands": 8, "profile": [(.3, 2.7), (3.0, 2.1), (5.6, 1.2), (7.1, 1.5), (7.7, 1.8)], "lean": (.11, .04), "cap_y": 7.7,
          "cap": [(2.35, 2.6, .8), (2.4, 1.9, .5)], "tilt": (.35, -.15)},
    "c": {"sides": 14, "bands": 5, "profile": [(.3, 3.3), (2.6, 3.0), (4.6, 2.1), (6.4, 1.3), (7.0, 1.6)], "lean": (-.04, .05), "cap_y": 7.0,
          "cap": [(2.6, 2.75, .9), (1.9, 2.05, .55), (1.25, .9, .55)], "tilt": (-.2, .3)},
}


def hoodoo(base, variant):
    p = HOODOO[variant]
    r = base.rng
    lean = p["lean"]

    def centre(y):
        return (lean[0] * (y + SINK), lean[1] * (y + SINK))

    sides = p["sides"]
    base.look = {"bevel": .1, "sharp": 80.0}
    base.frustum(-SINK, .4, 3.75, 3.2, 12, SANDTOP, centre(-SINK), centre(.4), phase=r.uniform(0, 1), radii=jitter(r, 12, .05), caps=(False, True))
    base.look = ROCK_LOOK
    for k in range(3):
        a = r.uniform(0, 2 * math.pi)
        base.rock((math.cos(a) * 3.1, .15, math.sin(a) * 3.1), (r.uniform(.7, 1.1), r.uniform(.5, .8), r.uniform(.7, 1.1)), SANDTOP)
    y0, y1 = .3, p["cap_y"] + .05
    n = p["bands"]
    base.look = {"bevel": .08, "sharp": 80.0}
    edges = [y0] + sorted(y0 + (y1 - y0) * (k + r.uniform(-.25, .25)) / n for k in range(1, n)) + [y1]
    for k in range(n):
        ya, yb = edges[k], edges[k + 1]
        step = 1.0 + r.uniform(-.06, .07)
        tone = REDS[k % 3] if k % 2 == 0 else CREAMS[(k // 2) % 2]
        lo_ring, top_ring = base.frustum(ya, yb, lerp_profile(p["profile"], ya) * step, lerp_profile(p["profile"], yb) * step, sides, tone,
                                         centre(ya), centre(yb), phase=r.uniform(0, 1), radii=jitter(r, sides, .07), caps=(k == 0, True))
        if k:
            base.floor(lo_ring, tone)
            base.joints.append(("band %d" % k, lo_ring, below_top, .08))
        below_top = top_ring
    y = p["cap_y"]
    total = sum(h for _, _, h in p["cap"])
    scale = (TOP - y) / total
    tilt = p["tilt"]
    base.look = {"bevel": .15, "sharp": 80.0, "segments": 2}
    cap_top = None
    for k, (ra, rb, h) in enumerate(p["cap"]):
        h *= scale
        ca, cb = centre(y), centre(y + h)
        off = (tilt[0] * k, tilt[1] * k)
        tone = CAPROCK if k % 2 == 0 else CAPROCK2
        lo_ring, top_ring = base.frustum(y, y + h, ra, rb, sides, tone, (ca[0] + off[0], ca[1] + off[1]),
                                         (cb[0] + off[0] + tilt[0] * .5, cb[1] + off[1] + tilt[1] * .5), phase=r.uniform(0, 1),
                                         radii=jitter(r, sides, .05), caps=(k == 0, True))
        if k:
            if not inside_by(lo_ring, cap_top, .15):
                base.floor(lo_ring, tone)
            base.joints.append(("cap slab %d" % k, lo_ring, cap_top, .15))
        cap_top = top_ring
        y += h


BASALT_COLS = {
    "a": [(0.0, 0.0, 1.75, TOP, 0.0, 0.0, 3), (2.15, .6, 1.25, 7.6, .25, .05, 2), (-1.6, 1.55, 1.2, 6.8, -.2, .2, 2),
          (-.9, -2.05, 1.3, 8.2, -.1, -.25, 2), (1.35, -1.85, 1.0, 5.6, .2, -.15, 2)],
    "b": [(-.4, -.2, 2.2, TOP, .9, .35, 4), (2.2, 1.5, 1.05, 4.2, .1, .1, 2), (-2.3, 1.6, 1.0, 3.1, -.1, .15, 1)],
    "c": [(-2.2, -1.2, 1.15, 5.2, 0, 0, 1), (-.6, -1.9, 1.15, 6.1, 0, 0, 1), (1.05, -1.0, 1.2, 7.0, 0, 0, 1),
          (.8, 1.0, 1.25, 7.9, 0, 0, 1), (-.95, .9, 1.3, TOP, 0, 0, 1), (2.45, .5, .95, 4.4, 0, 0, 1)],
}


def basalt(base, variant):
    r = base.rng
    base.look = {"bevel": .1}
    base.frustum(-SINK, .25, 3.72, 3.3, 8, BASALT2, phase=r.uniform(0, 1), radii=jitter(r, 8, .05), caps=(False, True))
    for x, z, rad, top, lx, lz, drips in BASALT_COLS[variant]:
        phase = r.uniform(0, math.pi / 3)
        span = top - .25
        tone = BASALT if base.crng.random() < .6 else BASALT2

        def at(y, x=x, z=z, lx=lx, lz=lz, span=span):
            f = (y - .25) / span
            return (x + lx * f, z + lz * f)

        g0, g1 = -.2, .95
        crust_h = .45 + .05 * rad
        base.look = {"bevel": .08}
        base.frustum(g0, g1, rad * 1.03, rad, 6, GLOW, at(g0), at(g1), phase, caps=(False, False), mottle=.04)
        base.look = {"bevel": .13, "segments": 2}
        base.frustum(g1, top - crust_h, rad, rad * .94, 6, tone, at(g1), at(top - crust_h), phase, caps=(False, False))
        base.look = {"bevel": .13}
        base.frustum(top - crust_h, top, rad * 1.1, rad * 1.04, 6, CRUST, at(top - crust_h), at(top), phase)
        cx, cz = at(top - crust_h)
        base.look = {"bevel": 0.0}
        for k in range(drips):
            face = phase + math.pi / 6 + (math.pi / 3) * r.randrange(6)
            base.drip(cx, cz, face, rad * .94 * math.cos(math.pi / 6), top - crust_h + .02, r.uniform(.9, 1.8) * (rad / 1.5 + .3), r.uniform(.18, .3), CRUST)
    base.look = ROCK_LOOK
    for k in range(1):
        a = r.uniform(0, 2 * math.pi)
        base.rock((math.cos(a) * 3.2, .3, math.sin(a) * 3.2), (.6, .35, .6), EMBER)


TIMBER_V = {
    "a": {"grid": (2, 2), "hw": 2.15, "straps": (2.2, 4.4, 6.4), "cap": (3.7, 2.8, 8.15), "braces": False, "eye": "+z", "footing": .5},
    "b": {"grid": (1, 1), "hw": 1.85, "straps": (3.0, 6.0), "cap": (3.95, 2.6, 7.9), "braces": True, "eye": "+z", "footing": .35},
    "c": {"grid": (1, 2), "hw": 2.0, "straps": (1.6, 3.3, 5.0, 6.6), "cap": (2.7, 3.8, 7.75), "braces": False, "eye": "+x", "footing": .8},
}


def timber(base, variant):
    p = TIMBER_V[variant]
    r = base.rng
    hw = p["hw"]
    fy = p["footing"]
    base.look = {"bevel": .12, "segments": 2}
    base.box((-3.8, -SINK, -3.8), (3.8, fy, 3.8), FOOTING, skip=("-y",), mottle=.12)
    cx_, cz_, cap_y = p["cap"]
    nx, nz = p["grid"]
    gap = .12
    wx, wz = (2 * hw - gap * (nx - 1)) / nx, (2 * hw - gap * (nz - 1)) / nz
    base.look = {"bevel": .1}
    for i in range(nx):
        for k in range(nz):
            x0, z0 = -hw + i * (wx + gap), -hw + k * (wz + gap)
            base.box((x0, fy - .1, z0), (x0 + wx, cap_y + .05, z0 + wz), TIMBER if (i + k) % 2 == 0 else TIMBER_DARK, skip=("-y", "+y"), mottle=.14)
    base.look = {"bevel": .06, "segments": 2}
    for y in p["straps"]:
        base.box((-hw - .1, y, -hw - .1), (hw + .1, y + .38, hw + .1), IRON, mottle=.06)
    if p["braces"]:
        base.look = {"bevel": .08}
        for s in (1, -1):
            a, b = hw - .02, cx_ - .25
            poly = [(s * a, cap_y - 2.2), (s * a, cap_y - 1.5), (s * b, cap_y + .02), (s * (b - .7), cap_y + .02)]
            base.prism_z(poly, -.55, .55, TIMBER_DARK, mottle=.1)
    base.look = {"bevel": .16, "segments": 2}
    base.box((-cx_, cap_y, -cz_), (cx_, TOP, cz_), TIMBER_DARK, mottle=.1)
    ym = (cap_y + TOP) / 2
    base.look = {"bevel": 0.0}
    for s in (1, -1):
        for f in (-.55, .55):
            x = f * cx_
            base.box((x - .16, ym - .16, s * cz_ - (.1 if s < 0 else 0)), (x + .16, ym + .16, s * cz_ + (.1 if s > 0 else 0)), IRON,
                     skip=("+z",) if s < 0 else ("-z",), mottle=.04)
    ey = IDENTITY_Y + .3
    base.look = {"bevel": 0.0}
    if p["eye"] == "+z":
        face = hw
        base.box((-.85, ey - .65, face), (.85, ey + .65, face + .1), COPPER, skip=("-z",), mottle=.06)
        for dx in (-.6, .6):
            for dy in (-.42, .42):
                base.box((dx - .07, ey + dy - .07, face + .1), (dx + .07, ey + dy + .07, face + .18), BRASS, skip=("-z",), mottle=.03)
        base.box((-.22, ey - .12, face + .1), (.22, ey + .12, face + .78), BRASS, skip=("-z",), mottle=.04)
        base.ring((0.0, ey, face + .78), .42, .09, BRASS, segments=12, sides=4)
    else:
        face = hw
        base.box((face, ey - .65, -.85), (face + .1, ey + .65, .85), COPPER, skip=("-x",), mottle=.06)
        for dz in (-.6, .6):
            for dy in (-.42, .42):
                base.box((face + .1, ey + dy - .07, dz - .07), (face + .18, ey + dy + .07, dz + .07), BRASS, skip=("-x",), mottle=.03)
        base.box((face + .1, ey - .12, -.22), (face + .78, ey + .12, .22), BRASS, skip=("-x",), mottle=.04)
        base.ring((face + .78, ey, 0.0), .42, .09, BRASS, segments=12, sides=4)


def saguaro(base, variant):
    """The planted saguaro's skeleton (../plants/saguaro_form.py), cut to a post's triangle cap."""
    form = saguaro_form.FORMS[variant]
    base.look = {"bevel": 0.0, "sharp": 60.0}
    foot, skin_to = 1.2, form.get("skin_to", TOP)

    def column(pts, radii, ribs, tone, edge):
        """Rings square to the path, every second corner sunk into a furrow. The two
        flanks of a rib take different greens, so it reads at a distance."""
        sides = ribs * 2
        rings, side = [], None
        for i, p in enumerate(pts):
            ahead = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if side is None:
                side = ahead.cross(Vector((0, 0, 1)) if abs(ahead.z) < 0.9 else Vector((1, 0, 0))).normalized()
            else:
                side = (side - ahead * side.dot(ahead)).normalized()
            other = ahead.cross(side)
            ring = []
            for k in range(sides):
                a = math.tau * k / sides
                out = side * math.cos(a) + other * math.sin(a)
                q = p + out * (radii[i] * (1.0 if k % 2 == 0 else 1.0 - edge))
                # A ring square to a leaning path dips at one side: the post ends stay level.
                y = p.y if p.y <= -SINK + 1e-4 or p.y >= TOP - 1e-4 else min(TOP, max(-SINK, q.y))
                ring.append((q.x, y, q.z))
            rings.append(ring)
        for i, (lo, hi) in enumerate(zip(rings, rings[1:])):
            centre = tuple((pts[i] + pts[i + 1]) / 2)
            for odd in (0, 1):
                faces = [(k, (k + 1) % sides, sides + (k + 1) % sides, sides + k) for k in range(odd, sides, 2)]
                base.add(lo + hi, faces, tone[odd], 0.05, centre=centre)

    def between(lo, hi, every):
        count = max(1, round((hi - lo) / every))
        return [lo + (hi - lo) * i / count for i in range(count + 1)]

    def stem(ys, k=1.0):
        return ([saguaro_form.axis(form, y) for y in ys],
                [form["girth"] * k * (0.84 if y < 0.5 else 1.0 - 0.14 * max(0.0, y / TOP - 0.6)) for y in ys])

    column(*stem([-SINK, 0.0, 0.45], 1.12), 11, (WOOD, WOOD_DARK), 0.08)
    column(*stem([0.45, foot]), 11, (WOOD, WOOD_DARK), 0.08)
    live = (SAGUARO, SAGUARO_RIB)
    if "skin_to" in form:
        column(*stem(between(foot, skin_to, 1.8)), 11, live, 0.17)
        for k in range(7):
            a = math.tau * k / 7
            out = Vector((math.cos(a), 0.0, math.sin(a)))
            high = TOP if k == 2 else skin_to + 1.0 + (k * 5 % 7) * 0.22
            low = saguaro_form.axis(form, skin_to - 0.5) + out * (form["girth"] * 0.82)
            tip = saguaro_form.axis(form, high) + out * (form["girth"] * (0.72 + 0.03 * k))
            base.frustum(low.y, tip.y, 0.06, 0.03, 4, BONE, (low.x, low.z), (tip.x, tip.z), caps=(False, True), mottle=.08)
    else:
        neck = TOP - form["girth"] * 0.9
        pts, radii = stem(between(foot, neck, 1.7))
        saguaro_form.domed(pts, radii, (0.6, 1.0))
        pts[-1].y = TOP
        radii[-1] = 0.02
        column(pts, radii, 11, live, 0.17)

    for specs, path, tone in ((form["arms"], saguaro_form.arm, live), (form.get("dead", []), saguaro_form.dead_arm, (WOOD_DARK, WOOD))):
        for spec in specs:
            pts, radii = path(form, spec, 0.85)
            saguaro_form.domed(pts, radii, (0.6, 1.0))
            column(pts, radii, 5, tone, 0.17)


# World 3 pale granite cairn palette (encoded cleanly for anchor_cairn.gdshader:
# neutral pale granite blocks, dark warm tarred mast & cord, cool dark iron eye,
# bright unbleached cream linen band).
GRANITE_A = ("b4b1aa", "aaa7a0", "8c8983")
GRANITE_B = ("a6a49e", "9c9a94", "807e79")
GRANITE_C = ("bcb9b2", "b2afa8", "94918b")
GRANITE_STONES = [GRANITE_A, GRANITE_B, GRANITE_C]
TAR_MAST = ("2c251e", "241e18", "181410")
CAIRN_IRON = ("4d525a", "42474f", "32363d")
LINEN_CREAM = ("f5edd6", "efe4c8", "d6c9a8")


def _stone_slab(base, y_lo, y_hi, rad_lo, rad_hi, sides, center, yaw, tilt_x, tilt_z, tone, rng,
                rad_scale_x=1.0, rad_scale_z=1.0, asym=0.14):
    """Add one closed angular 4-to-6-sided granite block with flat split faces,
    gentle tilt so no horizontal ring runs all the way round, and XY clamped
    strictly inside [-3.94, 3.94] so bevel/polish never leaves the post box."""
    cx, cz = center
    ym = (y_lo + y_hi) * 0.5
    half_h = (y_hi - y_lo) * 0.5
    rad_jitter = [1.0 + rng.uniform(-asym, asym) for _ in range(sides)]
    top_scale = [rng.uniform(0.92, 1.06) for _ in range(sides)]
    cos_x, sin_x = math.cos(tilt_x), math.sin(tilt_x)
    cos_z, sin_z = math.cos(tilt_z), math.sin(tilt_z)
    lim = POST_HALF - 0.08

    def _xform(lx, ly, lz):
        # Tilt around X then Z, then translate and clamp inside post box footprint.
        y1 = ly * cos_x - lz * sin_x
        z1 = ly * sin_x + lz * cos_x
        x2 = lx * cos_z - y1 * sin_z
        y2 = lx * sin_z + y1 * cos_z
        wx = max(-lim, min(lim, cx + x2))
        wz = max(-lim, min(lim, cz + z1))
        wy = max(-SINK, min(TOP, ym + y2))
        return (wx, wy, wz)

    lo_pts = []
    hi_pts = []
    for i in range(sides):
        a = yaw + 2.0 * math.pi * i / sides + rng.uniform(-0.14, 0.14)
        ca, sa = math.cos(a), math.sin(a)
        rl = rad_lo * rad_jitter[i]
        rh = rad_hi * rad_jitter[i] * top_scale[i]
        # Undercut / slope each corner height subtly so edges are never perfectly level.
        yl = -half_h + (0.0 if y_lo <= -SINK + 0.01 else rng.uniform(-0.10, 0.10) * min(1.0, half_h))
        yh = half_h + rng.uniform(-0.11, 0.11) * min(1.0, half_h)
        p_lo = _xform(ca * rl * rad_scale_x, yl, sa * rl * rad_scale_z)
        p_hi = _xform(ca * rh * rad_scale_x, yh, sa * rh * rad_scale_z)
        if y_lo <= -SINK + 0.01:
            p_lo = (p_lo[0], -SINK, p_lo[2])
        lo_pts.append(p_lo)
        hi_pts.append(p_hi)

    verts = lo_pts + hi_pts
    faces = []
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((i, j, sides + j, sides + i))
    faces.append(tuple(range(sides, 2 * sides)))
    faces.append(tuple(range(sides - 1, -1, -1)))
    base.add(verts, faces, tone, mottle=0.04, centre=(cx, ym, cz))


def _hanging_ribbon(base, anchor, side_dir, drop_len, w_top, w_end, thick, tone, twist=0.22):
    """Curved solid cloth end sweeping outward and downward at ~42-50 deg so
    all 1.65-1.95 m hangs free in open air clear of the top granite block."""
    ax, ay, az = anchor
    dx, dz = side_dir
    dlen = max(1e-5, math.hypot(dx, dz))
    dx, dz = dx / dlen, dz / dlen
    # Perpendicular horizontal axis for ribbon width
    px, pz = -dz, dx
    segs = 5
    verts = []
    out_span = drop_len * 0.72
    drop_span = drop_len * 0.69
    for s in range(segs + 1):
        t = s / segs
        # Gentle catenary/wind sag: pulls clear outward first, then droops steeply near tip.
        out = out_span * (1.28 * t - 0.28 * t * t)
        dy = -drop_span * (0.45 * t + 0.55 * t * t)
        cx = ax + dx * out
        cy = ay + dy
        cz = az + dz * out
        hw = 0.5 * (w_top + (w_end - w_top) * t)
        ht = 0.5 * thick * (1.0 - 0.12 * t)
        tw = twist * t
        ct, st = math.cos(tw), math.sin(tw)
        wx, wz = px * ct + dx * st, pz * ct + dz * st
        nx, nz = dx * ct - px * st, dz * ct - pz * st
        # Orient ribbon face roughly upright-diagonal (tilted slightly across its width too).
        verts.extend([
            (cx - wx * hw - nx * ht, cy + hw * 0.18, cz - wz * hw - nz * ht),
            (cx + wx * hw - nx * ht, cy - hw * 0.18, cz + wz * hw - nz * ht),
            (cx + wx * hw + nx * ht, cy - hw * 0.18, cz + wz * hw + nz * ht),
            (cx - wx * hw + nx * ht, cy + hw * 0.18, cz - wz * hw + nz * ht),
        ])
    faces = []
    for s in range(segs):
        a0 = s * 4
        b0 = (s + 1) * 4
        for k in range(4):
            kn = (k + 1) % 4
            faces.append((a0 + k, a0 + kn, b0 + kn, b0 + k))
    faces.append((0, 3, 2, 1))
    end = segs * 4
    faces.append((end, end + 1, end + 2, end + 3))
    base.add(verts, faces, tone, mottle=0.02)


# Three distinct hand-piled dry-stone cairn stacks (5..8 angular blocks each,
# 4..6 flat sides, subtle hand-piled horizontal shifts with honest dry-stone
# batter so no course overhangs empty air, broad base filling +/-4 m solid box
# in y = 0..3 m).
# Block tuple: (y_lo, y_hi, rad_lo, rad_hi, sides, cx, cz, yaw_deg, tilt_x_deg, tilt_z_deg, sx, sz)
CAIRN_V = {
    "a": {
        "blocks": [
            (-1.00, 1.15, 3.68, 3.45, 5,  0.08, -0.06,  14,  1.8, -1.5, 1.04, 1.03),
            ( 0.85, 2.38, 3.22, 2.96, 6, -0.14,  0.10,  48, -2.5,  2.0, 1.03, 1.02),
            ( 2.10, 3.45, 2.74, 2.52, 4,  0.10, -0.10,  22,  2.8, -2.2, 1.04, 0.98),
            # Interlocking dressing stone seated cleanly inside block 2's footprint
            ( 3.12, 3.66, 2.28, 2.12, 5,  0.22,  0.06,   8, -2.5,  2.2, 1.04, 0.94),
            # Slightly proud shoulder slab kept within the supporting course footprint
            ( 3.38, 4.72, 2.22, 2.08, 5,  0.20,  0.08,  72, -2.0,  2.5, 1.03, 0.96),
            ( 4.46, 5.75, 1.98, 1.78, 6,  0.06, -0.10, 118,  2.5, -2.2, 1.00, 1.04),
            ( 5.52, 6.82, 1.72, 1.50, 5,  0.24,  0.08,  34, -2.0,  2.0, 1.02, 0.96),
        ],
        # Low angular foot stones filling the 0..3 m solid box edges cleanly
        "buttresses": [
            (-1.00, 1.65, 1.65, 1.35, 4, -2.42,  2.15,  32, -2.5,  2.5, 1.02, 1.04),
            (-1.00, 1.50, 1.55, 1.25, 4,  2.38, -2.20,  64,  2.0, -3.0, 1.04, 0.98),
            (-1.00, 2.25, 1.60, 1.20, 5, -2.35, -2.25,  18,  3.0,  2.0, 1.00, 1.02),
            (-1.00, 1.95, 1.55, 1.25, 4,  2.42,  2.22,  45, -2.2, -2.5, 1.00, 1.00),
        ],
        "mast": (0.24, 0.08, 6.62, 0.31),
        "tail": ((0.88, 0.45), 1.85, 0.62, 0.38, 0.14, 0.25),
    },
    "b": {
        "blocks": [
            (-1.00, 0.95, 3.62, 3.40, 6, -0.08,  0.08,   6, -1.5,  2.0, 1.04, 1.04),
            ( 0.72, 1.92, 3.18, 2.94, 4,  0.16, -0.10,  38,  2.2, -2.8, 1.04, 0.98),
            ( 1.68, 2.86, 2.80, 2.58, 5, -0.10,  0.12,  76, -2.8,  2.0, 1.02, 1.04),
            ( 2.62, 3.66, 2.42, 2.22, 6,  0.14, -0.08,  18,  2.8, -2.2, 1.03, 0.98),
            # Interlocking dressing stone tucked on the -X face inside block 3
            ( 3.36, 3.92, 2.12, 1.96, 4, -0.16, -0.08,  28,  2.5, -2.8, 1.04, 0.96),
            # Stepped shoulder course kept squarely over block 4
            ( 3.62, 4.68, 2.02, 1.86, 5, -0.18, -0.10, 108,  2.0, -2.5, 1.04, 0.96),
            ( 4.46, 5.64, 1.80, 1.62, 4, -0.06,  0.10,  52, -2.5,  2.2, 1.02, 1.02),
            ( 5.42, 6.80, 1.60, 1.38, 6, -0.22, -0.06,  14,  2.2, -2.0, 0.98, 1.04),
        ],
        "buttresses": [
            (-1.00, 1.80, 1.62, 1.30, 5,  2.42,  2.22,  24, -2.5, -2.8, 1.02, 1.02),
            (-1.00, 1.55, 1.60, 1.28, 4, -2.42, -2.20,  58,  2.8,  2.2, 1.00, 1.02),
            (-1.00, 2.35, 1.58, 1.22, 4,  2.40, -2.18,  12,  2.2, -3.0, 1.02, 1.00),
            (-1.00, 1.90, 1.58, 1.26, 5, -2.38,  2.24,  42, -2.8,  2.2, 1.00, 1.00),
        ],
        "mast": (-0.22, -0.06, 6.60, 0.32),
        "tail": ((-0.92, 0.38), 1.92, 0.62, 0.38, 0.14, -0.28),
    },
    "c": {
        "blocks": [
            (-1.00, 1.45, 3.68, 3.42, 4,  0.00,  0.04,  42,  1.5, -1.8, 1.05, 1.04),
            ( 1.20, 2.95, 2.92, 2.66, 5, -0.14, -0.08,  14, -2.8,  2.4, 1.03, 1.02),
            # Interlocking dressing stone seated firmly over block 1
            ( 2.66, 3.30, 2.48, 2.32, 4,  0.10,  0.08,  22, -2.5,  2.8, 1.04, 0.96),
            # Broad chunky tabletop stone staying within block 2's bearing footprint
            ( 2.92, 4.78, 2.32, 2.12, 6,  0.12,  0.06,  68,  2.0, -2.2, 1.03, 0.98),
            ( 4.54, 6.84, 1.94, 1.68, 5, -0.04, -0.10, 102, -2.4,  2.0, 1.02, 1.04),
        ],
        "buttresses": [
            (-1.00, 2.10, 1.66, 1.34, 4, -2.42,  2.20,  16, -2.2,  2.8, 1.02, 1.00),
            (-1.00, 1.95, 1.62, 1.30, 5,  2.42, -2.18,  52,  2.5, -2.5, 1.02, 1.02),
            (-1.00, 2.40, 1.60, 1.24, 4,  2.38,  2.22,  28, -2.8, -2.2, 1.00, 1.02),
            (-1.00, 1.75, 1.60, 1.28, 4, -2.40, -2.22,  66,  3.0,  2.0, 1.00, 1.00),
        ],
        "mast": (-0.04, -0.10, 6.64, 0.34),
        "tail": ((0.62, -0.78), 1.78, 0.64, 0.40, 0.14, 0.22),
    },
}


def cairn(base, variant):
    """Hand-piled pale granite cairn (moss on ledges, joints, and foot in shader)
    with a tarred timber mast, forged iron eye, and wound cream hook band with
    double tarred cord and one loose hanging end."""
    p = CAIRN_V[variant]
    r = base.rng
    base.look = {"bevel": 0.0, "sharp": 52.0}

    for k, (ylo, yhi, rlo, rhi, sides, cx, cz, yaw_d, tx_d, tz_d, sx, sz) in enumerate(p["blocks"]):
        tone = GRANITE_STONES[(k + (0 if variant == "a" else 1 if variant == "b" else 2)) % len(GRANITE_STONES)]
        # Seat every upper course deeply enough that tilted edges never open an air slice.
        seated_lo = ylo if k == 0 else ylo - 0.45
        _stone_slab(base, seated_lo, yhi, rlo, rhi, sides, (cx, cz),
                    math.radians(yaw_d), math.radians(tx_d * 0.45), math.radians(tz_d * 0.45),
                    tone, r, rad_scale_x=sx, rad_scale_z=sz, asym=0.08)

    for k, (ylo, yhi, rlo, rhi, sides, cx, cz, yaw_d, tx_d, tz_d, sx, sz) in enumerate(p["buttresses"]):
        tone = GRANITE_STONES[(k + 1) % len(GRANITE_STONES)]
        _stone_slab(base, ylo, yhi, rlo, rhi, sides, (cx, cz),
                    math.radians(yaw_d), math.radians(tx_d), math.radians(tz_d),
                    tone, r, rad_scale_x=sx, rad_scale_z=sz, asym=0.10)

    mast_x, mast_z, ytop, mr = p["mast"]
    # Short tarred-timber mast wedged cleanly into the top granite block (ytop -> TOP 9.0)
    base.look = {"bevel": 0.0, "sharp": 58.0}
    base.frustum(ytop - 0.35, TOP, mr * 1.06, mr * 0.90, 8, TAR_MAST,
                 (mast_x, mast_z), (mast_x, mast_z), caps=(False, True), mottle=0.03)
    # Wooden wedges bracing the mast base inside the stone top
    for wk in range(3 if variant == "c" else 2):
        wa = wk * (2.0 * math.pi / (3 if variant == "c" else 2)) + 0.45
        wx = mast_x + math.cos(wa) * (mr * 1.32)
        wz = mast_z + math.sin(wa) * (mr * 1.32)
        base.box((wx - 0.14, ytop - 0.14, wz - 0.14), (wx + 0.14, ytop + 0.36, wz + 0.14),
                 TAR_MAST, skip=("-y",), mottle=0.02)

    # Forged iron collar cap & thick eye ring near top (hook point stays y = 8.52)
    eye_y = TOP - 0.48
    base.look = {"bevel": 0.0}
    base.frustum(eye_y - 0.18, eye_y + 0.22, mr * 1.22, mr * 1.20, 8, CAIRN_IRON,
                 (mast_x, mast_z), (mast_x, mast_z), caps=(True, True), mottle=0.02)
    base.ring((mast_x + mr * 0.98, eye_y, mast_z), 0.42, 0.10, CAIRN_IRON, segments=10, sides=4)

    # Wound cream linen band (~1.05 m high) framed by dark tarred cord above & below
    band_hi = eye_y - 0.32
    band_lo = band_hi - 1.05
    band_mid = 0.5 * (band_lo + band_hi)
    # Lower and upper dark tarred cord lashings
    base.frustum(band_lo - 0.17, band_lo, mr * 1.66, mr * 1.68, 8, TAR_MAST,
                 (mast_x, mast_z), (mast_x, mast_z), caps=(True, True), mottle=0.02)
    base.frustum(band_hi, band_hi + 0.15, mr * 1.68, mr * 1.64, 8, TAR_MAST,
                 (mast_x, mast_z), (mast_x, mast_z), caps=(True, True), mottle=0.02)
    # Wound cloth body with gentle wrapped bulge at mid-height
    base.frustum(band_lo, band_mid, mr * 1.50, mr * 1.62, 8, LINEN_CREAM,
                 (mast_x, mast_z), (mast_x, mast_z), caps=(True, False), mottle=0.02)
    base.frustum(band_mid, band_hi, mr * 1.62, mr * 1.48, 8, LINEN_CREAM,
                 (mast_x, mast_z), (mast_x, mast_z), caps=(False, True), mottle=0.02)

    # One loose cream cloth end sweeping outward & downward (1.75..1.92 m, fully clear of top stone)
    tail_dir, tail_len, w_top, w_end, thick, twist = p["tail"]
    dl = max(1e-5, math.hypot(tail_dir[0], tail_dir[1]))
    tdx, tdz = tail_dir[0] / dl, tail_dir[1] / dl
    anchor = (mast_x + tdx * mr * 1.56, band_hi - 0.16, mast_z + tdz * mr * 1.56)
    base.look = {"bevel": 0.0}
    _hanging_ribbon(base, anchor, (tdx, tdz), tail_len, w_top, w_end, thick, LINEN_CREAM, twist=twist)


FAMILIES = {"hoodoo": (hoodoo, 1301), "basalt": (basalt, 1311), "timber": (timber, 1321), "saguaro": (saguaro, 1331), "cairn": (cairn, 1341)}
RECIPES = {"anchor_%s_%s" % (fam, v): (fn, seed + k, v) for fam, (fn, seed) in FAMILIES.items() for k, v in enumerate("abc")}


def check_recipe(rid, base, col):
    """Fails loud on anything the authoring contract names."""
    lo, hi = base.bounds()
    assert abs(lo[1] + SINK) < 1e-4 and abs(hi[1] - TOP) < 1e-4, (rid, "render mesh spans y -1 to 9", lo, hi)
    for k in (0, 2):
        assert lo[k] >= -POST_HALF and hi[k] <= POST_HALF, (rid, "footprint inside the 8 m post square", lo, hi)
    assert 0 < len(base.tris), (rid, "no triangles")
    for name, ring, poly, margin in base.joints:
        assert any(ring is f for f in base.floors) or inside_by(ring, poly, margin), (rid, name, "open bottom ring floored or inside the piece below")
    if polish.options() is None:
        assert len(base.tris) <= BASE_TRIS, (rid, "instanced post triangle cap (flat)", len(base.tris), BASE_TRIS)
    else:
        bm = base.polished()
        count = len(bm.faces)
        plo = [min(v.co[0] for v in bm.verts), min(v.co[2] for v in bm.verts), min(-v.co[1] for v in bm.verts)]
        phi = [max(v.co[0] for v in bm.verts), max(v.co[2] for v in bm.verts), max(-v.co[1] for v in bm.verts)]
        bm.free()
        assert 0 < count <= BASE_TRIS, (rid, "instanced post triangle cap", count, BASE_TRIS)
        assert abs(plo[1] + SINK) < 1e-4 and abs(phi[1] - TOP) < 1e-4, (rid, "polished mesh spans y -1 to 9", plo, phi)
        for k in (0, 2):
            assert plo[k] >= -POST_HALF and phi[k] <= POST_HALF, (rid, "polished footprint inside the post square", plo, phi)
        base.polished_count = count
    clo, chi = col.bounds()
    assert clo == [-POST_HALF, -SINK, -POST_HALF] and chi == [POST_HALF, TOP, POST_HALF], (rid, "collider is the post box", clo, chi)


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


def export_one(path, name, surfaces):
    common.reset()
    root = common.empty(name + "_root")
    for s in surfaces:
        s.finish(root)
        if s.colored and common.POLISH is not None:
            bpy.context.view_layer.update()
            polish.bake(root, common.POLISH)
    bake = polish.bake
    polish.bake = lambda *a, **k: None
    try:
        common.export(root, str(path))
    finally:
        polish.bake = bake
    return gltf_metrics(path)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=str(MODELS))
    parser.add_argument("--count-only", action="store_true")
    parser.add_argument("--log", default=None)
    args = parser.parse_args(argv)
    out = Path(args.out_dir)
    rows = {}
    for rid, (fn, seed, variant) in RECIPES.items():
        base = Surface(rid, seed)
        col = Surface(rid + "-col", seed, colored=False)
        fn(base, variant)
        col.box((-POST_HALF, -SINK, -POST_HALF), (POST_HALF, TOP, POST_HALF))
        check_recipe(rid, base, col)
        counts = {"base": getattr(base, "polished_count", len(base.tris)), "flat": len(base.tris), "col": len(col.tris)}
        print("ANCHORS_COUNT", rid, json.dumps(counts, sort_keys=True))
        if args.count_only:
            continue
        path = out / (rid + ".glb")
        m = export_one(path, rid, [base, col])
        assert m["vertices"] <= DETAIL_VERTS, (rid, "detail class verts cap", m["vertices"], DETAIL_VERTS)
        rows[rid] = {"counts": counts, "file": path.name, "sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "triangles": m["triangles"],
                     "vertices": m["vertices"], "primitives": m["primitives"], "materials": m["materials"], "nodes": m["nodes"], "bounds": m["bounds"]}
        print("ANCHORS_EXPORT", rid, json.dumps(rows[rid], sort_keys=True))
    if args.log and rows:
        Path(args.log).parent.mkdir(parents=True, exist_ok=True)
        Path(args.log).write_text(json.dumps(rows, indent=1, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
