"""Headless recipes for the eight hero landmarks of the park stages (design-v3/park/LANDMARK-CARDS.md, the hero_landmark
budget class): landmark_dam, landmark_penstock_tower, landmark_headframe, landmark_sinkhole, landmark_sky_island,
landmark_spire, landmark_ridge_gate and landmark_top_station. Each writes five GLBs: <id>.glb (base, with the <id>-col trimesh and the named empties),
<id>_detail1.glb and <id>_detail2.glb (detail shells, one draw each), <id>_mid.glb and <id>_far.glb (the hero_landmark
mid and far views park_recipes.gd paths() names). landmark_sky_island also writes landmark_sky_island_tip.glb: the
moving tip's collider alone, which nothing loads until the isle's tilt drives it (ISLE-TIP).

Convention (LANDMARK-CARDS.md section 1): +Y up, metres, origin at the footprint centre on each card's y datum, local +Z
the side facing the arriving player; the stage's landmark row turns it by yaw_deg. Each builder is written in that local
frame; FRAMES holds each row's at, y datum and yaw so a builder can place a part from world coordinates (Frame.local).
The row numbers come from src/world/park/<map>.json; the terrain numbers come from the stage bake at
assets/park/<map>/ground.bin (sampled 2026-10-17, read with a GCPF/zstd reader), and each builder names the ones it
fits to. Storyboard rulings (design-v3/park/storyboards/DECISIONS.md, Andrew 2026-10-16) override the cards: the
headframe legs are solid to the ground, the sinkhole gallery is a full ring, the spire has a 30 m waist to 60 m and
the Hanging Isle's tip is a moving harpoon anchor. Wave 15 (PW1) lowered the stage 5 hand to y 66, so the isle hangs
the hand from its tip on a tether.

Files: the base GLB holds one drawn mesh named <id> (one surface per material slot, at most 6), separate drawn nodes
where a part moves (the dam's gate_l and gate_r, origin on their hinges; the headframe's sheave_l and sheave_r, origin on
their hubs and turned so that their axle is an axis of the node; the isle's tether, origin on the tip), the
"<id>-col-col" trimesh (Godot strips one -col, so it imports as <id>-col; park_recipes.gd makes it the trimesh and never
draws it) and the empties sight_top, beam_root, warden_anchor, hp_0..hp_2 and each card's extras. Surfaces are named
by runtime material slots; the resource slots (enamel, steel, stone, elastomer, glass) take their material from
src/presentation/material_slots.gd at placement and every vertex carries its colour; ancient_lens keeps its exported
emissive uranium-glass green #9dff3c. No light nodes. Palette: dam-era concrete, black iron, copper #b77843 for
machinery (never brass), basalt and limestone, red and cream slickrock, desert varnish.

Real-culture guardrail (PARK.md section 4): every landmark is dam-era, mining, natural, ancient or Fleet work; nothing
here names or imitates a living people's work.

Soft toy (Andrew, 18 Oct): the base GLB and the detail shells run through the polish toolkit's bevel, smooth shading and AO/edge-wear
bake (the SOFT adapter below; tools/blender/POLISH.md). Those meshes carry a zeroed first UV map (UVMap) and the toolkit's second
map (Bake: x unoccluded fraction, y wear); the -col meshes, the mid and far views and the isle tip stay unpolished and map-free.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/park/landmarks.py -- \
      [--out-dir DIR] [--only landmark_dam,...] [--count-only]
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
import common
import polish
import skyislands as sky

SKETCH = HERE.parents[2]
MODELS = SKETCH / "assets/models/park"
CLASSES = json.loads((SKETCH / "assets/asset_budgets.json").read_text())["classes"]
HERO, DETAIL = CLASSES["hero_landmark"], CLASSES["detail"]
SLOTS = ("enamel", "steel", "stone", "elastomer", "glass", "ancient_lens", "falling_water", "strike_glass", "poured", "hole_rock")
TAU = math.tau
UP = (0.0, 1.0, 0.0)
FLUSH = 0.12
CLEAR = 8.0

HEX = {
    "concrete": "8f8b82", "concrete_lt": "a8a398", "concrete_dk": "706c65", "joint": "5c5a54", "patch": "9a9488",
    "stain": "4a4038", "iron": "2b2724", "iron_hi": "3d3732", "iron_worn": "666769", "steel": "4f4c48", "copper": "b77843", "copper_dk": "8d5a32",
    "oxide": "9b513a", "rust": "7a4430", "timber": "7a5a3d", "timber_dk": "5a4230", "timber_lt": "8c6d4c",
    "basalt": "57504b", "basalt_dk": "3b3633", "lime": "e6dccb", "lime_dk": "c9bba1", "ochre": "c9a066",
    "calcite": "f2eee6", "mangan": "6a5f58", "verdigris": "8fa38a", "varnish": "3a2e29", "slick_red": "a9553a",
    "deep_red": "7d3a2a", "cream": "e3d3ad", "sandstone": "c6a274", "caprock": "4a3a33", "bone": "d2c5a5",
    "cable": "34312e", "amber": "e5a044", "water": "bfe3ea", "mist": "e9f2ef", "fulgurite": "dfe9e6", "lens": "9dff3c",
    "sage": "6b7a4e", "pine": "3f5238", "juniper": "4b5c3e",
}


def col(name):
    return common.srgb(HEX.get(name, name))


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def shade(name, k, seed, amount=0.08):
    """A colour with a deterministic brightness wobble, so repeated panels do not read as one flat sheet."""
    c = col(name)
    f = 1.0 + (sky.rnd(*seed) - 0.5) * 2 * amount
    return tuple(max(0.0, min(1.0, x * f * k)) for x in c)


rnd = sky.rnd


def vadd(a, b, k=1.0):
    return (a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k)


def vsub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def vscale(a, k):
    return (a[0] * k, a[1] * k, a[2] * k)


def vlerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def vlen(a):
    return math.sqrt(sky.dot(a, a))


def frame(d):
    """Two unit vectors across the unit direction d; the second leans up where it can."""
    ref = UP if abs(d[1]) < 0.95 else (1.0, 0.0, 0.0)
    u = sky.norm(sky.cross(d, ref))
    return u, sky.norm(sky.cross(u, d))


class Frame:
    """A landmark row's place: at [x, z], the y datum and yaw_deg, as park_recipes.gd row_transform builds it."""

    def __init__(self, at, y, yaw_deg):
        self.ax, self.az, self.y = float(at[0]), float(at[1]), float(y)
        self.c, self.s = math.cos(math.radians(yaw_deg)), math.sin(math.radians(yaw_deg))

    def local(self, x, y, z):
        dx, dz = x - self.ax, z - self.az
        return (dx * self.c - dz * self.s, y - self.y, dx * self.s + dz * self.c)

    def world(self, x, y, z):
        return (self.ax + x * self.c + z * self.s, y + self.y, self.az - x * self.s + z * self.c)

    def dir_local(self, x, z):
        return (x * self.c - z * self.s, 0.0, x * self.s + z * self.c)


FRAMES = {
    "landmark_dam": Frame((0, 620), 0.0, 180.0),
    "landmark_penstock_tower": Frame((270, 510), 0.0, 31.0),
    "landmark_headframe": Frame((0, 255), -100.0, 180.0),
    "landmark_sinkhole": Frame((0, 350), 0.0, 0.0),
    "landmark_sky_island": Frame((0, 520), 200.0, 0.0),
    "landmark_spire": Frame((0, 470), -12.0, 0.0),
    "landmark_ridge_gate": Frame((0, 540), 96.0, 0.0),
    "landmark_top_station": Frame((0, 492), 112.0, 0.0),
}


def circle(c, r, y, n, spin=0.0):
    """n points on a horizontal circle about (c[0], c[1]); bearing 0 is +Z, turning toward +X."""
    return [(c[0] + r * math.sin(spin + TAU * i / n), y, c[1] + r * math.cos(spin + TAU * i / n)) for i in range(n)]


def frustum(s, c, r0, r1, y0, y1, n, color, caps=(True, True), spin=0.0):
    s.ring_solid(circle(c, r0, y0, n, spin), circle(c, r1, y1, n, spin), color, caps)


def box(s, lo, hi, color):
    (x0, y0, z0), (x1, y1, z1) = lo, hi
    s.ring_solid([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
                 [(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)], color)


def obox(s, c, half, axes, color):
    """A box about centre c with half extents along the three unit axes (ax, ay, az)."""
    ax, ay, az = axes
    ring = []
    for sy in (-1, 1):
        ring.append([vadd(vadd(vadd(c, ax, sx * half[0]), ay, sy * half[1]), az, sz * half[2])
                     for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    s.ring_solid(ring[0], ring[1], color)


def yawed(yaw):
    c, n = math.cos(yaw), math.sin(yaw)
    return ((c, 0.0, -n), UP, (n, 0.0, c))


def beam(s, a, b, w, h, color, caps=True):
    """A rectangular bar from a to b, w across and h up; caps is one flag, or one for each end."""
    d = sky.norm(vsub(b, a))
    u, v = frame(d)
    ring = lambda p: [vadd(vadd(p, u, x * w / 2), v, y * h / 2) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    s.ring_solid(ring(a), ring(b), color, caps if isinstance(caps, tuple) else (caps, caps))


def tube(s, a, b, r, n, color, r2=None, caps=True):
    d = sky.norm(vsub(b, a))
    u, v = frame(d)
    ring = lambda p, rr: [vadd(vadd(p, u, rr * math.cos(TAU * i / n)), v, rr * math.sin(TAU * i / n)) for i in range(n)]
    s.ring_solid(ring(a, r), ring(b, r if r2 is None else r2), color, (caps, caps))


def wheel(s, centre, axis, radius, rim, spokes, segs, color, hub_color):
    """A spoked wheel in the plane across the unit axis: a rim of segs bars, spokes and a hub drum."""
    u, v = frame(axis)
    pt = lambda a, r: vadd(vadd(centre, u, r * math.cos(a)), v, r * math.sin(a))
    for i in range(segs):
        a0, a1 = TAU * i / segs, TAU * (i + 1) / segs
        beam(s, pt(a0, radius - rim / 2), pt(a1, radius - rim / 2), rim, rim, color, caps=False)
    for i in range(spokes):
        a = TAU * (i + 0.5) / spokes
        beam(s, pt(a, rim), pt(a, radius - rim), rim * 0.45, rim * 0.45, color, caps=False)
    tube(s, vadd(centre, axis, -0.7), vadd(centre, axis, 0.7), max(rim * 1.4, 0.5), 8, hub_color)


def annulus(s, c, r0, r1, y0, y1, n, color_fn, arc=None, sides=True):
    """A flat ring of n cells from radius r0 to r1, its top at y1; arc=(a0, a1) keeps a sector (bearings)."""
    a0, a1 = arc if arc else (0.0, TAU)
    p = lambda r, t, y: (c[0] + r * math.sin(t), y, c[1] + r * math.cos(t))
    for i in range(n):
        t0, t1 = a0 + (a1 - a0) * i / n, a0 + (a1 - a0) * (i + 1) / n
        cc = color_fn(i)
        s.poly([p(r0, t0, y1), p(r1, t0, y1), p(r1, t1, y1), p(r0, t1, y1)], cc, up=UP)
        if sides:
            mid = p((r0 + r1) / 2, (t0 + t1) / 2, (y0 + y1) / 2)
            s.poly([p(r1, t0, y0), p(r1, t1, y0), p(r1, t1, y1), p(r1, t0, y1)], cc, inside=mid)
            s.poly([p(r0, t0, y0), p(r0, t1, y0), p(r0, t1, y1), p(r0, t0, y1)], cc, inside=mid)


def slab(s, outline, y0, y1, color, top_color=None):
    """A prism over a convex outline [(x, z)] from y0 to y1."""
    lo = [(x, y0, z) for x, z in outline]
    hi = [(x, y1, z) for x, z in outline]
    mid = (sum(x for x, _ in outline) / len(outline), (y0 + y1) / 2, sum(z for _, z in outline) / len(outline))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        s.poly([lo[i], lo[j], hi[j], hi[i]], color, inside=mid)
    s.poly(hi, top_color or color, inside=mid)
    s.poly(lo, color, inside=mid)


def card(s, corners, color, normal):
    """One flat quad facing normal (a decal laid on a wall or floor)."""
    s.poly(list(corners), color, up=normal)


def lattice(s, a, b, wa, wb, panels, color, chord=0.5, lace=0.22):
    """A four-chord lattice leg from a to b, half width wa at a and wb at b, laced in alternating diagonals."""
    d = sky.norm(vsub(b, a))
    u, v = frame(d)
    signs = ((-1, -1), (1, -1), (1, 1), (-1, 1))

    def corner(t, i):
        w = wa + (wb - wa) * t
        return vadd(vadd(vlerp(a, b, t), u, signs[i][0] * w), v, signs[i][1] * w)

    for i in range(4):
        beam(s, corner(0.0, i), corner(1.0, i), chord, chord, color)
    for k in range(panels):
        t0, t1 = k / panels, (k + 1) / panels
        for i in range(4):
            j = (i + 1) % 4
            if (k + i) % 2 == 0:
                beam(s, corner(t0, i), corner(t1, j), lace, lace, color, caps=False)
            else:
                beam(s, corner(t0, j), corner(t1, i), lace, lace, color, caps=False)
            if k % 2 == 1:
                beam(s, corner(t1, i), corner(t1, j), lace, lace, color, caps=False)


def hexcell(s, c, normal, r, depth, color, rim=None, open_end=False):
    """A six-sided cell standing out of a wall along normal; rim paints the mouth ring a second colour (a second Surf)."""
    u, v = frame(normal)
    base = [vadd(vadd(c, u, r * math.cos(TAU * i / 6 + 0.5)), v, r * math.sin(TAU * i / 6 + 0.5)) for i in range(6)]
    top = [vadd(p, normal, depth) for p in base]
    s.ring_solid(base, top, color, (False, not open_end))
    if rim is not None:
        surf, rim_color = rim
        inner = [vadd(vlerp(p, vadd(c, normal, depth), 0.25), normal, 0.02) for p in top]
        lip = [vadd(p, normal, 0.02) for p in top]
        for i in range(6):
            j = (i + 1) % 6
            surf.poly([lip[i], lip[j], inner[j], inner[i]], rim_color, up=normal)


class View:
    """The drawn parts of one GLB view, one sky.Surf per material slot, merged into one mesh at export."""

    def __init__(self, name):
        self.name = name
        self.parts = {}

    def __getitem__(self, slot):
        assert slot in SLOTS, slot
        if slot not in self.parts:
            self.parts[slot] = sky.Surf("%s:%s" % (self.name, slot))
        return self.parts[slot]

    def surfs(self):
        return [(self.parts[k], k) for k in SLOTS if k in self.parts and self.parts[k].t]

    def tris(self):
        return sum(len(s.t) for s, _ in self.surfs())

    def absorb(self, other):
        for s, slot in other.surfs():
            dst = self[slot]
            base = len(dst.v)
            dst.v += s.v
            dst.c += s.c
            dst.t += [(a + base, b + base, c + base) for a, b, c in s.t]


def verts_of(views):
    for view in views:
        if isinstance(view, View):
            for s, _ in view.surfs():
                yield from s.v
        else:
            yield from view.v


DAM_FACE_Z = -19.94
DAM_RAMP_TOP = 30.0
DAM_PLATEAU = 100.0
DAM_CHORD = 160.0
DAM_CANYON = 200.0
DAM_CREST = 121.0
DAM_TOWER = (12.0, 24.0)
DAM_TOWER_Z = (-27.0, -15.0)
DAM_TOP = 141.0
DAM_ANCHOR = (0.0, 22.0, 30.0)
DAM_HINGE = (44.0, -8.0)
DAM_GATE_R = 11.5
DAM_JIB_TIP = (0.0, 44.0, 30.0)


def dam_ramp_y(z):
    return max(0.0, min(DAM_RAMP_TOP, 1.2 * (5.0 - z)))


def dam_arch_z(x):
    """The upper arch's front face: 46 m behind the face line at the abutments, 71 m at the crown."""
    return -46.0 - 25.0 * (1.0 - (x / DAM_CHORD) ** 2)


def arch_pieces(x, z, thick):
    """The upper arch's cross-section at x as drawn, in convex pieces (a ring_solid winds each face away from its piece's
    centre, so a concave ring turns faces inward): the body from 99 m to the crest deck at DAM_CREST, and the two
    parapets (0.6 m wide, 1.2 m tall) on its edges."""
    top, cap = DAM_CREST, DAM_CREST + 1.2
    return [[(x, 99.0, z), (x, top, z), (x, top, z - thick), (x, 99.0, z - thick)],
            [(x, top, z), (x, cap, z), (x, cap, z - 0.6), (x, top, z - 0.6)],
            [(x, top, z - thick + 0.6), (x, cap, z - thick + 0.6), (x, cap, z - thick), (x, top, z - thick)]]


def dam_gate(name, x0, x1):
    """One radial gate leaf: skin plate, ribs and two arms on the trunnion; landmark-local vertices (the node's origin is the hinge)."""
    v = View(name)
    hy, hz = DAM_HINGE
    hx = (x0 + x1) / 2
    steps = 8
    th = 0.62
    pts = [(-th + 2 * th * k / steps) for k in range(steps + 1)]
    skin = lambda x, t, dr=0.0: (x, hy + (DAM_GATE_R + dr) * math.sin(t), hz - (DAM_GATE_R + dr) * math.cos(t))
    hub = (hx, hy, hz)
    for k in range(steps):
        t0, t1 = pts[k], pts[k + 1]
        c = shade("iron_hi", 1.0, (k, int(x0)), 0.06)
        v["steel"].poly([skin(x0, t0), skin(x1, t0), skin(x1, t1), skin(x0, t1)], c, inside=(hx, hy, hz - 50.0))
        v["steel"].poly([skin(x0, t0, 0.35), skin(x0, t1, 0.35), skin(x1, t1, 0.35), skin(x1, t0, 0.35)], col("iron"),
                        inside=hub)
    for t in pts[::2]:
        beam(v["steel"], skin(x0, t, 0.2), skin(x1, t, 0.2), 0.5, 0.6, col("iron"))
    for x in (x0 + 0.5, x1 - 0.5):
        for t in (-th, th):
            beam(v["steel"], skin(x, t, 0.3), (x, hy, hz), 0.7, 0.9, col("iron"))
        tube(v["steel"], (x - 0.6, hy, hz), (x + 0.6, hy, hz), 0.9, 10, col("copper"))
    return v


# The face is one poured arch wall, curved both ways: its foot stands straight along the top of the slope the
# ball rides, and outside DAM_FLAT of the centre its upper courses lean out toward the viewer. The collider
# follows the drawn face, row for row.
DAM_FLAT = 60.0
DAM_SWEEP = 22.0
DAM_LEAN = (36.0, 92.0)
DAM_FOOT = 29.9
DAM_LIP = DAM_PLATEAU + 0.3
WHITE = (1.0, 1.0, 1.0)
# Outlet houses behind the four falls of spillway_outfall: centre x, sill height, opening width. The row is
# turned about, so local x is the negative of world x.
DAM_OUTLETS = ((91.0, 42.0, 12.0), (25.5, 32.0, 15.0), (-31.0, 34.0, 26.0), (-117.5, 47.0, 20.0))
DAM_OUTLET_REACH = 2.4
# Scupper pipes that drain the lifts; assets/park/dam_concrete.gdshader rusts the wall under each.
DAM_SCUPPER_Y = 72.0
DAM_SCUPPER_PITCH = 24.0
DAM_CLAIM = "ALL WATER IS NOW INVENTORY"
DAM_CHALK = "Tell the river."


def smooth01(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def dam_sweep(x, y):
    """How far the face at (x, y) stands forward of DAM_FACE_Z."""
    t = max(0.0, abs(x) - DAM_FLAT) / (DAM_CANYON - DAM_FLAT)
    return DAM_SWEEP * t * t * smooth01(DAM_LEAN[0], DAM_LEAN[1], y)


def face_z(x, y):
    return DAM_FACE_Z + dam_sweep(x, y)


def dam_columns(flat_cuts, pitch):
    """Cuts across x: the flat centre by flat_cuts, each swept wing every pitch metres or so."""
    n = max(1, int(math.ceil((DAM_CANYON - DAM_FLAT) / pitch)))
    wing = [DAM_FLAT + (DAM_CANYON - DAM_FLAT) * k / n for k in range(n + 1)]
    return [-x for x in reversed(wing)] + list(flat_cuts) + wing


def on_face(x, y, out=0.0):
    return (x, y, face_z(x, y) + out)


def face_strip(s, xs, y0, y1, out0, out1, color):
    """A bar that follows the face's plan curve, from out0 to out1 metres in front of it, between y0 and y1."""
    for xa, xb in zip(xs, xs[1:]):
        ring = lambda x: [on_face(x, y0, out0), on_face(x, y0, out1), on_face(x, y1, out1), on_face(x, y1, out0)]
        s.ring_solid(ring(xa), ring(xb), color, caps=(xa == xs[0], xb == xs[-1]))


def face_block(s, x0, x1, y0, y1, out0, out1, color):
    """A small solid set on the face."""
    ring = lambda y: [on_face(x0, y, out0), on_face(x1, y, out0), on_face(x1, y, out1), on_face(x0, y, out1)]
    s.ring_solid(ring(y0), ring(y1), color)


def face_rect(s, x0, x1, y0, y1, out, color, cuts=1):
    for k in range(cuts):
        xa, xb = x0 + (x1 - x0) * k / cuts, x0 + (x1 - x0) * (k + 1) / cuts
        s.poly([on_face(xa, y0, out), on_face(xb, y0, out), on_face(xb, y1, out), on_face(xa, y1, out)], color,
               up=(0.0, 0.0, 1.0))


def dam_face(e, xs, ys):
    for xa, xb in zip(xs, xs[1:]):
        for y0, y1 in zip(ys, ys[1:]):
            e.poly([on_face(xa, y0), on_face(xb, y0), on_face(xb, y1), on_face(xa, y1)], WHITE, up=(0.0, 0.0, 1.0))


def dam_letters(text, height=None, size_x=None, scale=None):
    """A line of text in Blender's built-in face as XY triangles from (0, 0): (triangles, width, height, scale). The scale
    fits the given height and width, or is given outright so that two lines share one size."""
    cu = bpy.data.curves.new("dam_text", "FONT")
    cu.body = text
    cu.size = 1.0
    ob = bpy.data.objects.new("dam_text", cu)
    bpy.context.scene.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    me = ob.evaluated_get(dg).to_mesh()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    tris = [[(v.co.x, v.co.y) for v in f.verts] for f in bm.faces]
    xs = [p[0] for t in tris for p in t]
    ys = [p[1] for t in tris for p in t]
    bm.free()
    ob.evaluated_get(dg).to_mesh_clear()
    bpy.data.objects.remove(ob)
    bpy.data.curves.remove(cu)
    k = scale or height / (max(ys) - min(ys))
    if size_x and not scale:
        k = min(k, size_x / (max(xs) - min(xs)))
    x0, y0 = min(xs), min(ys)
    return [[((x - x0) * k, (y - y0) * k) for x, y in t] for t in tris], (max(xs) - x0) * k, (max(ys) - y0) * k, k

_BAND = []


def dam_band():
    """The Fleet's claim band, one size in every view: (half width, letter triangles, letter width)."""
    if not _BAND:
        y0, y1 = 85.4, 95.0
        tris, width, _, _ = dam_letters(DAM_CLAIM, (y1 - y0) * 0.62, size_x=250.0)
        _BAND.extend((width / 2 + 6.0, tris, width))
    return _BAND


def dam_apron(e, pieces, lift):
    """The poured slope under the wall, in the ground's own plane, `lift` metres over it."""
    step = 2 * DAM_CANYON / pieces
    for i in range(pieces):
        x0, x1 = -DAM_CANYON + step * i, -DAM_CANYON + step * (i + 1)
        for j in range(5):
            z0, z1 = 4.9 - j * (24.84 / 5), 4.9 - (j + 1) * (24.84 / 5)
            e.poly([(x0, dam_ramp_y(z0) + lift, z0), (x1, dam_ramp_y(z0) + lift, z0), (x1, dam_ramp_y(z1) + lift, z1),
                    (x0, dam_ramp_y(z1) + lift, z1)], WHITE, up=(0.0, 0.83, 0.55))


def dam_lettering(e, out):
    y0, y1 = 85.4, 95.0
    _, tris, width = dam_band()
    ly = y0 + (y1 - y0) * 0.19
    for t in tris:
        e.poly([on_face(-width / 2 + x, ly + y, out) for x, y in t], col("bone"), up=(0.0, 0.0, 1.0))


def dam_claim(e, d1):
    """The Fleet's stencil sprayed across the upper face, bone on an oxide band, and the crew's chalk under it."""
    y0, y1 = 85.4, 95.0
    half = dam_band()[0]
    face_rect(e, -half, half, y0, y1, 0.025, col("oxide"), cuts=48)
    dam_lettering(e, 0.05)
    # The river people's answer, chalked right under the claim, on open wall between its band and the scuppers.
    tris, _, high, _ = dam_letters(DAM_CHALK, 5.4)
    x0, y0 = -half + 9.0, 76.0
    top = 0.0
    for t in tris:
        line = [(x0 + x + 0.18 * y, y0 + y + 0.035 * x) for x, y in t]
        top = max(top, *(y for _, y in line))
        d1.poly([on_face(x, y, 0.06) for x, y in line], col("calcite"), up=(0.0, 0.0, 1.0))
    assert DAM_SCUPPER_Y + 1.5 < y0 and top < 85.4 - 0.8, top


def dam_cornice(e, xs):
    """The road ledge's overhang: a slab on corbels, then posts and rails just outside the ledge's edge."""
    face_strip(e, xs, 98.8, 100.25, -0.2, 1.7, WHITE)
    face_strip(e, xs, 95.6, 96.3, -0.1, 0.35, WHITE)
    x = -DAM_CANYON + 1.6
    while x < DAM_CANYON - 1.0:
        face_block(e, x - 0.55, x + 0.55, 96.9, 98.8, -0.1, 0.65, WHITE)
        face_block(e, x - 0.55, x + 0.55, 97.9, 98.8, 0.65, 1.3, WHITE)
        x += 3.2


def dam_posts(e, st, pitch):
    x = -DAM_CANYON + 4.0
    posts = []
    while x <= DAM_CANYON - 3.9:
        posts.append(x)
        x += pitch
    for x in posts:
        face_block(e, x - 0.7, x + 0.7, 100.2, 101.8, 0.5, 1.7, WHITE)
        face_block(e, x - 0.9, x + 0.9, 101.8, 102.2, 0.3, 1.9, WHITE)
    for xa, xb in zip(posts, posts[1:]):
        for y in (100.9, 101.5):
            beam(st, on_face(xa, y, 1.2), on_face(xb, y, 1.2), 0.12, 0.12, col("iron"), caps=False)


def dam_outlet(e, st, col_s, x, sill, width):
    """A spillway mouth: an outlet house standing out of the wall with a sill and lip, deep piers, a hood under a
    stepped parapet, and the dark throat with its raised gate. The water of spillway_outfall leaves from the sill."""
    h = 9.0
    x0, x1 = x - width / 2, x + width / 2
    reach = DAM_OUTLET_REACH
    solids = [(x0 - 2.4, x1 + 2.4, sill - 2.0, sill - 0.2, reach - 0.3), (x0 - 2.4, x0, sill - 0.2, sill + h, reach),
              (x1, x1 + 2.4, sill - 0.2, sill + h, reach), (x0 - 2.4, x1 + 2.4, sill + h, sill + h + 1.6, reach + 0.3)]
    bays = 2 if width > 14.0 else 1
    if bays == 2:
        solids.append((x - 0.9, x + 0.9, sill - 0.2, sill + h, reach + 0.2))
    for xa, xb, ya, yb, out in solids:
        face_block(e, xa, xb, ya, yb, -0.2, out, WHITE)
        face_block(col_s, xa, xb, ya, yb, -0.2, out, col("concrete"))
    # Hood, its drip mould and two steps of parapet; a lip under the sill to throw the water clear.
    face_block(e, x0 - 3.2, x1 + 3.2, sill + h + 1.6, sill + h + 2.3, -0.2, reach + 1.0, WHITE)
    face_block(e, x0 - 1.4, x1 + 1.4, sill + h + 2.3, sill + h + 3.5, -0.2, reach - 0.6, WHITE)
    face_block(e, x - width * 0.22, x + width * 0.22, sill + h + 3.5, sill + h + 4.6, -0.2, reach - 1.2, WHITE)
    face_block(e, x0 - 0.3, x1 + 0.3, sill - 0.9, sill - 0.2, reach - 0.3, reach + 0.5, WHITE)
    for xx in (x0 - 1.2, x1 + 1.2):
        face_block(e, xx - 0.6, xx + 0.6, sill - 4.2, sill - 2.0, -0.2, reach - 1.0, WHITE)
        face_block(e, xx - 0.45, xx + 0.45, sill + 0.4, sill + h - 0.5, reach, reach + 0.3, WHITE)
    face_rect(e, x0, x1, sill - 0.2, sill + h, 0.1, col("varnish"), cuts=2)
    bay = width / bays
    for b in range(bays):
        a, c = x0 + bay * b + (0.0 if b == 0 else 0.9), x0 + bay * (b + 1) - (0.0 if b == bays - 1 else 0.9)
        face_rect(st, a, c, sill + 4.8, sill + h - 0.1, 0.9, col("iron_hi"))
        for y in (sill + 4.8, sill + 6.2, sill + 7.6):
            beam(st, on_face(a, y, 1.05), on_face(c, y, 1.05), 0.3, 0.34, col("iron"))
        for xx in (a + 0.9, c - 0.9):
            beam(st, on_face(xx, sill + 4.8, 1.25), on_face(xx, sill + h, 1.25), 0.26, 0.26, col("iron"), caps=False)


def octagon(cx, cz, half, cut, y):
    a, b = half, half - cut
    return [(cx + x, y, cz + z) for x, z in ((-b, a), (b, a), (a, b), (a, -b), (b, -a), (-b, -a), (-a, -b), (-a, b))]


def dam_tower(e, st, cx, cz, half, y0, y1):
    """An intake tower of the old works: a fluted eight-sided shaft, a belvedere of tall windows and a stepped crown.
    Everything stays inside half metres of the axis."""
    k = half / 6.0
    cut = 1.9 * k
    shaft_top = y1 - 9.0 * k
    ring = lambda h, c, y: octagon(cx, cz, h, c, y)
    e.ring_solid(ring(half - 0.45 * k, cut, y0), ring(half - 0.55 * k, cut, shaft_top), WHITE)
    for band_y, out in ((y0, 0.0), (y0 + (shaft_top - y0) * 0.5, 0.15), (shaft_top - 0.9 * k, 0.0)):
        e.ring_solid(ring(half - out * k, cut, band_y), ring(half - out * k, cut, band_y + 0.9 * k), WHITE)
    flat = half - 0.5 * k
    for axis in ((1.0, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.0, -1.0)):
        ax, az = axis
        tx, tz = -az, ax
        for side in (-0.55, 0.0, 0.55):
            u = side * (half - cut)
            c = (cx + ax * (flat + 0.2 * k) + tx * u, (y0 + shaft_top) / 2, cz + az * (flat + 0.2 * k) + tz * u)
            obox(e, c, (0.3 * k, (shaft_top - y0) / 2 - 0.2, 0.28 * k), ((tx, 0.0, tz), UP, (ax, 0.0, az)), WHITE)
    deck = shaft_top + 0.9 * k
    e.ring_solid(ring(half, cut, shaft_top), ring(half, cut, deck), WHITE)
    e.ring_solid(ring(half - 1.0 * k, cut * 0.8, deck), ring(half - 1.0 * k, cut * 0.8, deck + 4.6 * k), WHITE)
    for axis in ((1.0, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.0, -1.0)):
        ax, az = axis
        tx, tz = -az, ax
        for side in (-1.9, 0.0, 1.9):
            f = half - 1.0 * k + 0.02
            c = (cx + ax * f + tx * side * k, deck + 2.3 * k, cz + az * f + tz * side * k)
            e.poly([(c[0] - tx * 0.55 * k, c[1] - 1.8 * k, c[2] - tz * 0.55 * k), (c[0] + tx * 0.55 * k, c[1] - 1.8 * k, c[2] + tz * 0.55 * k),
                    (c[0] + tx * 0.55 * k, c[1] + 1.8 * k, c[2] + tz * 0.55 * k), (c[0] - tx * 0.55 * k, c[1] + 1.8 * k, c[2] - tz * 0.55 * k)],
                   col("varnish"), up=(ax, 0.0, az))
    crown = deck + 4.6 * k
    e.ring_solid(ring(half - 0.3 * k, cut, crown), ring(half - 0.3 * k, cut, crown + 0.8 * k), WHITE)
    e.ring_solid(ring(half - 1.4 * k, cut * 0.7, crown + 0.8 * k), ring(half - 1.4 * k, cut * 0.7, crown + 1.7 * k), WHITE)
    st.ring_solid(ring(half - 2.0 * k, cut * 0.6, crown + 1.7 * k), ring(half - 3.6 * k, cut * 0.25, y1 - 0.01), col("copper_dk"))


def dam_crest(e, st, col_s):
    """The upper arch: the reservoir's own wall with its road, cornice on corbels, piers and lamp posts."""
    n = 32
    thick = 9.0
    xs = [-DAM_CHORD + 2 * DAM_CHORD * k / n for k in range(n + 1)]
    top = DAM_CREST
    for k in range(n):
        xa, xb = xs[k], xs[k + 1]
        za, zb = dam_arch_z(xa), dam_arch_z(xb)
        ctr = ((xa + xb) / 2, 110.0, (za + zb) / 2 - thick / 2)
        e.poly([(xa, 99.0, za), (xb, 99.0, zb), (xb, top, zb), (xa, top, za)], WHITE, inside=ctr)
        e.poly([(xa, 99.0, za - thick), (xa, top, za - thick), (xb, top, zb - thick), (xb, 99.0, zb - thick)], WHITE, inside=ctr)
        e.poly([(xa, top, za), (xb, top, zb), (xb, top, zb - thick), (xa, top, za - thick)], WHITE, up=UP)
        for dz in (0.0, -thick + 0.6):
            beam(e, (xa, top + 0.6, za + dz - 0.3), (xb, top + 0.6, zb + dz - 0.3), 0.6, 1.2, WHITE)
        for ya, yb, out in ((119.6, 120.7, 1.1), (104.6, 105.2, 0.25)):
            e.ring_solid([(xa, ya, za - 0.1), (xa, ya, za + out), (xa, yb, za + out), (xa, yb, za - 0.1)],
                         [(xb, ya, zb - 0.1), (xb, ya, zb + out), (xb, yb, zb + out), (xb, yb, zb - 0.1)], WHITE,
                         caps=(k == 0, k == n - 1))
        for t in (0.25, 0.75):
            x, z = xa + (xb - xa) * t, za + (zb - za) * t
            box(e, (x - 0.45, 118.3, z - 0.1), (x + 0.45, 119.6, z + 0.8), WHITE)
        for ra, rb in zip(arch_pieces(xa, za, thick), arch_pieces(xb, zb, thick)):
            col_s.ring_solid(ra, rb, col("concrete"), caps=(k == 0, k == n - 1))
    for k in range(0, n + 1, 4):
        x, z = xs[k], dam_arch_z(xs[k])
        box(e, (x - 1.3, 99.0, z - 0.1), (x + 1.3, 120.9, z + 0.25), WHITE)
        box(e, (x - 0.9, top, z - 0.55), (x + 0.9, top + 2.0, z + 0.25), WHITE)
        back = z - thick + 0.3
        tube(st, (x, top + 1.2, back), (x, top + 5.6, back), 0.16, 6, col("iron"))
        box(st, (x - 0.35, top + 5.6, back - 0.35), (x + 0.35, top + 6.4, back + 0.35), col("copper"))
    for sx in (-1, 1):
        x = sx * DAM_CHORD
        z = dam_arch_z(x)
        e.poly([(x, 99.0, z), (x, top, z), (x, top, z - thick), (x, 99.0, z - thick)], WHITE, inside=(x - sx, 110.0, z - thick / 2))


def dam_far_towers(e, st):
    """The two outer intake towers standing in the reservoir behind the crest, each on its footbridge."""
    for sx in (-1, 1):
        x = sx * 70.0
        dam_tower(e, st, x, -122.0, 9.0, 92.0, 172.0)
        face = dam_arch_z(x) - 9.0
        box(e, (x - 2.2, 119.6, -122.0 + 8.0), (x + 2.2, 121.0, face), WHITE)


def dam_abutment(e, col_s, sx):
    x0, x1 = sorted((sx * 164.0, sx * 174.0))
    x = sx * 169.0
    y0 = dam_ramp_y(face_z(x, 30.0) + 3.0) - 0.6
    for ya, yb, out in ((y0, 45.0, 3.0), (45.0, 60.0, 3.0), (60.0, 70.0, 3.0), (70.0, 82.0, 2.6), (82.0, 96.0, 2.6), (96.0, 103.0, 2.6),
                        (103.0, 106.0, 2.6)):
        ring = lambda y: [(x0, y, face_z(x, y) - 1.0), (x1, y, face_z(x, y) - 1.0), (x1, y, face_z(x, y) + out), (x0, y, face_z(x, y) + out)]
        for s, c in ((e, WHITE), (col_s, col("concrete"))):
            s.ring_solid(ring(ya), ring(yb), c)
    z = face_z(x, 106.0)
    box(e, (x0 - 0.8, 106.0, z - 1.8), (x1 + 0.8, 107.4, z + 3.4), WHITE)
    box(e, (x0 + 1.0, 107.4, z - 1.0), (x1 - 1.0, 109.0, z + 2.0), WHITE)
    for k in (-1, 0, 1):
        # Glazed on the tower's own flat front.
        xm = x + 2.6 * k
        glass = face_z(x, 96.0) + 2.62
        e.poly([(xm - 0.5, 96.0, glass), (xm + 0.5, 96.0, glass), (xm + 0.5, 103.0, glass), (xm - 0.5, 103.0, glass)],
               col("varnish"), up=(0.0, 0.0, 1.0))


def dam_drain_adits(e, st):
    """The inspection gallery's openings low on the face, each in a shallow frame."""
    for x in (-152.0, -120.0, -74.0, 66.0, 88.0, 148.0):
        x0, x1 = x - 1.2, x + 1.2
        face_rect(e, x0, x1, 32.6, 36.2, 0.05, col("varnish"))
        for a, b, ya, yb in ((x0 - 0.45, x1 + 0.45, 36.2, 36.8), (x0 - 0.45, x0, 32.2, 36.2), (x1, x1 + 0.45, 32.2, 36.2),
                             (x0 - 0.45, x1 + 0.45, 31.8, 32.6)):
            face_block(e, a, b, ya, yb, -0.1, 0.25, WHITE)


def build_dam():
    base, exempt, mid, far = View("landmark_dam"), View("cradle"), View("landmark_dam_mid"), View("landmark_dam_far")
    colm = sky.Surf("landmark_dam-col-col")
    d1, d2 = sky.Surf("landmark_dam_detail1"), sky.Surf("landmark_dam_detail2")
    e, st = base["enamel"], base["steel"]
    fz = DAM_FACE_Z

    dam_apron(e, 20, 0.06)

    xs = dam_columns((-24.0, 0.0, 24.0), 5.0)
    ys = [DAM_FOOT, 37.0, 45.0, 54.0, 64.0, 75.0, 87.0, DAM_LIP]
    dam_face(e, xs, ys)
    dam_drain_adits(e, st)
    dam_claim(e, d1)
    dam_cornice(e, xs)
    dam_posts(e, st, 16.0)

    # The collider is the same wall: its face, the ledge on top, its back, foot and two ends.
    cx = dam_columns((), 10.0)
    cy = [30.5] + ys[1:-1] + [DAM_PLATEAU]
    back = -30.0
    for xa, xb in zip(cx, cx[1:]):
        for y0, y1 in zip(cy, cy[1:]):
            colm.poly([on_face(xa, y0), on_face(xb, y0), on_face(xb, y1), on_face(xa, y1)], col("concrete"), up=(0.0, 0.0, 1.0))
        colm.poly([on_face(xa, DAM_PLATEAU), on_face(xb, DAM_PLATEAU), (xb, DAM_PLATEAU, back), (xa, DAM_PLATEAU, back)],
                  col("concrete"), up=UP)
        colm.poly([(xa, 30.5, back), (xa, DAM_PLATEAU, back), (xb, DAM_PLATEAU, back), (xb, 30.5, back)], col("concrete"),
                  up=(0.0, 0.0, -1.0))
        colm.poly([on_face(xa, 30.5), on_face(xb, 30.5), (xb, 30.5, back), (xa, 30.5, back)], col("concrete"), up=(0.0, -1.0, 0.0))
    for x, nx in ((-DAM_CANYON, -1.0), (DAM_CANYON, 1.0)):
        for y0, y1 in zip(cy, cy[1:]):
            colm.poly([(x, y0, back), on_face(x, y0), on_face(x, y1), (x, y1, back)], col("concrete"), up=(nx, 0.0, 0.0))
    for y0, y1 in zip(ys, ys[1:]):
        for x, nx in ((-DAM_CANYON, -1.0), (DAM_CANYON, 1.0)):
            e.poly([(x, y0, fz - 2.5), on_face(x, y0), on_face(x, y1), (x, y1, fz - 2.5)], WHITE, up=(nx, 0.0, 0.0))

    for sx in (-1, 1):
        dam_abutment(e, colm, sx)
    for xa, xb in zip(xs, xs[1:]):
        e.poly([on_face(xa, DAM_PLATEAU + 0.08, 0.0), (xa, DAM_PLATEAU + 0.08, -44.0), (xb, DAM_PLATEAU + 0.08, -44.0),
                on_face(xb, DAM_PLATEAU + 0.08, 0.0)], WHITE, up=UP)
    for x, sill, width in DAM_OUTLETS:
        dam_outlet(e, st, colm, x, sill, width)
    x = -DAM_CANYON + 8.0
    while x < DAM_CANYON - 4.0:
        if abs(x) > 30.0:
            tube(st, on_face(x, DAM_SCUPPER_Y, -0.2), on_face(x, DAM_SCUPPER_Y - 0.25, 0.75), 0.24, 6, col("iron"))
            face_block(d1, x - 0.6, x + 0.6, DAM_SCUPPER_Y + 0.25, DAM_SCUPPER_Y + 0.55, -0.1, 0.35, WHITE)
        x += DAM_SCUPPER_PITCH

    dam_crest(e, st, colm)
    for sx in (-1, 1):
        x0, x1 = sorted((sx * DAM_TOWER[0], sx * DAM_TOWER[1]))
        cx_t, cz_t = (x0 + x1) / 2, (DAM_TOWER_Z[0] + DAM_TOWER_Z[1]) / 2
        dam_tower(e, st, cx_t, cz_t, 6.0, DAM_PLATEAU, DAM_TOP)
        colm.ring_solid(octagon(cx_t, cz_t, 6.0, 1.9, DAM_PLATEAU), octagon(cx_t, cz_t, 6.0, 1.9, DAM_TOP), col("concrete"))
        for xc in (x0 + 2.0, x1 - 2.0):
            beam(st, (xc, 92.0, fz + 0.2), (xc, DAM_PLATEAU, DAM_TOWER_Z[1]), 0.8, 0.8, col("iron"))
        xm = sx * 18.0
        z_arch = dam_arch_z(xm)
        for dx in (-2.0, 2.0):
            beam(st, (xm + dx, 119.0, DAM_TOWER_Z[0]), (xm + dx, 119.0, z_arch), 0.5, 0.7, col("iron"))
            beam(st, (xm + dx, DAM_CREST + 1.2, DAM_TOWER_Z[0]), (xm + dx, DAM_CREST + 1.2, z_arch), 0.4, 0.5, col("iron"))
            steps = 10
            for k in range(steps):
                za, zb = DAM_TOWER_Z[0] + (z_arch - DAM_TOWER_Z[0]) * k / steps, DAM_TOWER_Z[0] + (z_arch - DAM_TOWER_Z[0]) * (k + 1) / steps
                ya, yb = (119.0, DAM_CREST + 1.2) if k % 2 == 0 else (DAM_CREST + 1.2, 119.0)
                beam(st, (xm + dx, ya, za), (xm + dx, yb, zb), 0.25, 0.25, col("iron_hi"), caps=False)
        box(e, (xm - 2.4, 118.6, z_arch + 0.5), (xm + 2.4, 119.0, DAM_TOWER_Z[0]), WHITE)
        for k in range(1, 66, 2):
            y = DAM_PLATEAU + 0.5 * k
            beam(d2, (sx * (DAM_TOWER[0] - 0.1), y, -21.4), (sx * (DAM_TOWER[0] - 0.1), y, -20.6), 0.07, 0.07, col("iron"), caps=False)
    dam_far_towers(e, st)
    gz = -20.0
    for dy in (138.0, DAM_TOP - 0.25):
        for dz in (-1.5, 1.5):
            beam(st, (-DAM_TOWER[0], dy, gz + dz), (DAM_TOWER[0], dy, gz + dz), 0.5, 0.5, col("iron"))
    for k in range(12):
        xa, xb = -DAM_TOWER[0] + 2.0 * k, -DAM_TOWER[0] + 2.0 * (k + 1)
        for dz in (-1.5, 1.5):
            ya, yb = (138.0, DAM_TOP - 0.25) if k % 2 == 0 else (DAM_TOP - 0.25, 138.0)
            beam(st, (xa, ya, gz + dz), (xb, yb, gz + dz), 0.22, 0.22, col("iron_hi"), caps=False)
    box(st, (-3.0, 138.3, gz - 1.2), (3.0, 140.2, gz + 1.2), col("copper"))
    box(colm, (-DAM_TOWER[0], 137.75, gz - 1.75), (DAM_TOWER[0], DAM_TOP, gz + 1.75), col("iron"))
    hy, hz = DAM_HINGE
    for x in (-12.4, 0.0, 12.4):
        beam(e, (x, hy, fz), (x, hy, hz - 0.8), 1.2, 2.0, WHITE)
    tip = DAM_JIB_TIP
    for sx in (-1, 1):
        roots = [(sx * 22.0, 76.0, fz + 0.3), (sx * 22.0, 52.0, fz + 0.3)]
        for root in roots:
            beam(st, root, tip, 1.1, 1.1, col("iron"))
        lace = 8
        for k in range(lace):
            a = vlerp(roots[0], tip, k / lace)
            b = vlerp(roots[1], tip, (k + 1) / lace) if k % 2 == 0 else vlerp(roots[1], tip, k / lace)
            beam(st, a, b, 0.35, 0.35, col("iron_hi"), caps=False)
            if k % 2:
                beam(st, vlerp(roots[0], tip, k / lace), vlerp(roots[1], tip, k / lace), 0.35, 0.35, col("iron_hi"), caps=False)
    for sx in (-1, 1):
        box(e, (sx * 22.0 - 2.0, 49.0, fz), (sx * 22.0 + 2.0, 79.0, fz + 1.0), WHITE)
    for y in (52.0, 76.0):
        beam(st, (-22.0, y, fz + 0.3), (22.0, y, fz + 0.3), 0.7, 0.7, col("iron"))
    box(st, (tip[0] - 1.6, tip[1] - 1.6, tip[2] - 1.6), (tip[0] + 1.6, tip[1] + 1.6, tip[2] + 1.6), col("copper"))
    wheel(st, (0.0, tip[1] - 1.4, tip[2]), (1.0, 0.0, 0.0), 1.3, 0.25, 4, 12, col("iron"), col("copper_dk"))
    gates = [dam_gate("gate_l", -11.6, -0.4), dam_gate("gate_r", 0.4, 11.6)]

    # Mid and far hold the same outline: the swept wall, its overhang, the outlet houses, the crest and the towers.
    me, ms = mid["enamel"], mid["steel"]
    mx = dam_columns((0.0,), 14.0)
    dam_face(me, mx, [DAM_FOOT, 45.0, 60.0, 75.0, 88.0, DAM_LIP])
    half = dam_band()[0]
    face_rect(me, -half, half, 85.4, 95.0, 0.025, col("oxide"), cuts=24)
    dam_lettering(me, 0.05)
    dam_apron(me, 8, 0.25)
    face_strip(me, mx, 98.8, 100.25, -0.2, 1.7, WHITE)
    for x, sill, width in DAM_OUTLETS:
        face_block(me, x - width / 2 - 3.0, x + width / 2 + 3.0, sill + 9.0, sill + 11.6, -0.2, 3.4, WHITE)
        for xa, xb in ((x - width / 2 - 2.4, x - width / 2), (x + width / 2, x + width / 2 + 2.4)):
            face_block(me, xa, xb, sill - 2.0, sill + 9.0, -0.2, DAM_OUTLET_REACH, WHITE)
        face_rect(me, x - width / 2, x + width / 2, sill, sill + 9.0, 0.2, col("varnish"))
    n = 16
    xs_c = [-DAM_CHORD + 2 * DAM_CHORD * k / n for k in range(n + 1)]
    thick = 9.0
    for k in range(n):
        xa, xb = xs_c[k], xs_c[k + 1]
        za, zb = dam_arch_z(xa), dam_arch_z(xb)
        ctr = ((xa + xb) / 2, 110.0, (za + zb) / 2 - thick / 2)
        for s, top in ((me, DAM_CREST + 1.2),):
            s.poly([(xa, 99.0, za), (xb, 99.0, zb), (xb, top, zb), (xa, top, za)], WHITE, inside=ctr)
            s.poly([(xa, top, za), (xb, top, zb), (xb, top, zb - thick), (xa, top, za - thick)], WHITE, up=UP)
    for sx in (-1, 1):
        cx_t, cz_t = sx * 18.0, (DAM_TOWER_Z[0] + DAM_TOWER_Z[1]) / 2
        for s in (me, far["enamel"]):
            s.ring_solid(octagon(cx_t, cz_t, 6.0, 1.9, DAM_PLATEAU), octagon(cx_t, cz_t, 6.0, 1.9, 138.0), WHITE)
            s.ring_solid(octagon(sx * 70.0, -122.0, 9.0, 2.8, 92.0), octagon(sx * 70.0, -122.0, 8.4, 2.6, 162.0), WHITE)
        # The belvedere under each cap: an overhanging deck and tall dark windows.
        for x, z, half, deck in ((cx_t, cz_t, 6.0, 131.0), (sx * 70.0, -122.0, 8.6, 151.0)):
            me.ring_solid(octagon(x, z, half + 0.5, 2.0, deck), octagon(x, z, half + 0.5, 2.0, deck + 1.0), WHITE)
            for u in (-0.3, 0.3):
                # The far pair taper, so their glass leans with the shaft.
                face = lambda y: z + 0.02 + (half if half == 6.0 else 9.0 - 0.6 * (y - 92.0) / 70.0)
                ya, yb = deck + 1.8, deck + 5.6
                me.poly([(x + (u - 0.12) * half, ya, face(ya)), (x + (u + 0.12) * half, ya, face(ya)),
                         (x + (u + 0.12) * half, yb, face(yb)), (x + (u - 0.12) * half, yb, face(yb))], col("varnish"),
                        up=(0.0, 0.0, 1.0))
        box(me, (sx * 70.0 - 2.2, 119.6, -114.0), (sx * 70.0 + 2.2, DAM_CREST + 1.2, dam_arch_z(sx * 70.0) - 9.0), WHITE)
        for s in (ms, far["steel"]):
            s.ring_solid(octagon(cx_t, cz_t, 4.6, 1.5, 138.0), octagon(cx_t, cz_t, 2.4, 0.8, DAM_TOP - 0.01), col("copper_dk"))
            s.ring_solid(octagon(sx * 70.0, -122.0, 6.0, 1.8, 162.0), octagon(sx * 70.0, -122.0, 1.6, 0.5, 172.0), col("copper_dk"))
        box(ms, (sx * 18.0 - 2.4, 118.6, dam_arch_z(18.0)), (sx * 18.0 + 2.4, DAM_CREST + 1.2, DAM_TOWER_Z[0]), col("iron"))
        x = sx * 169.0
        for s in (me, far["enamel"]):
            s.ring_solid([(x - 5, 20.0, face_z(x, 30.0) - 1), (x + 5, 20.0, face_z(x, 30.0) - 1), (x + 5, 20.0, face_z(x, 30.0) + 3), (x - 5, 20.0, face_z(x, 30.0) + 3)],
                         [(x - 5, 108.0, face_z(x, 100.0) - 1), (x + 5, 108.0, face_z(x, 100.0) - 1), (x + 5, 108.0, face_z(x, 100.0) + 3), (x - 5, 108.0, face_z(x, 100.0) + 3)], WHITE)
    box(ms, (-DAM_TOWER[0], 138.0, gz - 1.5), (DAM_TOWER[0], DAM_TOP, gz + 1.5), col("iron"))
    for x0, x1 in ((-11.6, -0.4), (0.4, 11.6)):
        box(ms, (x0, 37.3, fz + 0.1), (x1, 50.7, fz + 1.4), col("iron_hi"))
    for sx in (-1, 1):
        beam(ms, (sx * 22.0, 76.0, fz + 0.3), DAM_JIB_TIP, 1.4, 1.4, col("iron"))
        beam(ms, (sx * 22.0, 52.0, fz + 0.3), DAM_JIB_TIP, 1.4, 1.4, col("iron"))

    fe = far["enamel"]
    fx = dam_columns((0.0,), 35.0)
    dam_apron(fe, 2, 0.6)
    dam_face(fe, fx, [DAM_FOOT, 55.0, 80.0, DAM_LIP])
    face_rect(fe, -half, half, 85.4, 95.0, 0.3, col("oxide"), cuts=10)
    for x, sill, width in DAM_OUTLETS:
        face_rect(fe, x - width / 2, x + width / 2, sill, sill + 9.0, 0.3, col("varnish"))
    for k in range(10):
        xa, xb = -DAM_CHORD + 2 * DAM_CHORD * k / 10, -DAM_CHORD + 2 * DAM_CHORD * (k + 1) / 10
        za, zb = dam_arch_z(xa), dam_arch_z(xb)
        ctr = ((xa + xb) / 2, 110.0, (za + zb) / 2 - thick / 2)
        fe.poly([(xa, 99.0, za), (xb, 99.0, zb), (xb, DAM_CREST + 1.2, zb), (xa, DAM_CREST + 1.2, za)], WHITE, inside=ctr)
        fe.poly([(xa, DAM_CREST + 1.2, za), (xb, DAM_CREST + 1.2, zb), (xb, DAM_CREST + 1.2, zb - thick), (xa, DAM_CREST + 1.2, za - thick)],
                WHITE, up=UP)
    box(far["steel"], (-DAM_TOWER[0], 138.0, gz - 1.5), (DAM_TOWER[0], DAM_TOP, gz + 1.5), col("iron"))
    for sx in (-1, 1):
        beam(far["steel"], (sx * 22.0, 76.0, fz + 0.3), DAM_JIB_TIP, 2.0, 2.0, col("iron"))
        beam(far["steel"], (sx * 22.0, 52.0, fz + 0.3), DAM_JIB_TIP, 2.0, 2.0, col("iron"))

    ax, ay, az = DAM_ANCHOR
    empties = {
        "sight_top": (0.0, DAM_TOP, gz), "beam_root": DAM_ANCHOR, "warden_anchor": DAM_ANCHOR,
        "hp_0": (ax, ay + 1.6, az), "hp_1": (ax + 10.0, ay, az), "hp_2": (ax - 10.0, ay, az),
        "gate_l_hinge": (-6.0, hy, hz), "gate_r_hinge": (6.0, hy, hz),
    }
    nodes = [(g, (sx * 6.0, hy, hz)) for g, sx in zip(gates, (-1, 1))]
    return {"base": base, "exempt": exempt, "col": colm, "nodes": nodes, "empties": empties, "mid": mid, "far": far,
            "shells": (d1, d2), "shell_slot": "enamel", "clear": CLEAR,
            "soft": {"bevel": 0.0}}  # poured concrete keeps its arrises


FLUME_DRUM = (230.0, 480.0)
FLUME_FLOOR = -14.0
FLUME_WALL = (40.0, 42.0)
FLUME_TOWER = (345.0, 600.0)
FLUME_ANCHOR = (230.0, -2.0, 480.0)
# Open on the sides a ball arrives from.
FLUME_PARAPET = (("N", 212.0, 268.0),)
FLUME_LINE_CROSSINGS = ((188.0, 445.0), (189.0, 441.0), (253.0, 438.0))


def flume_tower_r(y):
    if y <= 80.0:
        return 9.0 - 2.0 * y / 80.0
    if y <= 87.0:
        return 7.0 + 4.0 * (y - 80.0) / 7.0
    return 11.0 - 0.8 * (y - 87.0) / 3.0


def build_penstock_tower():
    F = FRAMES["landmark_penstock_tower"]
    L = lambda x, y, z: F.local(x, y, z)
    base, exempt, mid, far = View("landmark_penstock_tower"), View("cradle"), View("landmark_penstock_tower_mid"), View("landmark_penstock_tower_far")
    colm = sky.Surf("landmark_penstock_tower-col-col")
    e, st, ln = base["enamel"], base["steel"], base["ancient_lens"]
    tx, _, tz = L(FLUME_TOWER[0], 0.0, FLUME_TOWER[1])
    tc = (tx, tz)
    ys = [-1.0] + [3.0 * k for k in range(1, 27)] + [80.0, 82.0, 84.0, 86.0, 87.0, 89.0, 90.0]
    for k in range(len(ys) - 1):
        y0, y1 = ys[k], ys[k + 1]
        c = shade("concrete_lt" if k % 2 else "concrete", 1.0, (k, 2), 0.04)
        frustum(e, tc, flume_tower_r(max(y0, 0.0)), flume_tower_r(y1), y0, y1, 32, c, caps=(k == 0, k == len(ys) - 2))
    frustum(e, tc, 10.5, 10.2, -1.0, 1.5, 32, col("concrete_dk"))
    annulus(st, tc, 9.4, 12.6, 83.4, 83.8, 32, lambda i: col("iron"))
    for i in range(16):
        a = TAU * i / 16
        p = (tc[0] + 12.4 * math.sin(a), 83.8, tc[1] + 12.4 * math.cos(a))
        beam(st, p, vadd(p, UP, 1.1), 0.12, 0.12, col("iron"), caps=False)
        q = (tc[0] + 12.4 * math.sin(a + TAU / 16), 84.9, tc[1] + 12.4 * math.cos(a + TAU / 16))
        beam(st, vadd(p, UP, 1.1), q, 0.1, 0.1, col("iron"), caps=False)
    annulus(ln, tc, 2.0, 3.2, 90.0, 90.06, 16, lambda i: col("lens"), sides=False)
    # Tall thin steel lattice lamp mast rising from y=90 to y=122 so the tower reads clearly from the drop-in ridge and >85% of open ground.
    mast_top = 122.0
    for i in range(4):
        a = TAU * (i + 0.5) / 4.0
        p0 = (tc[0] + 1.3 * math.sin(a), 90.0, tc[1] + 1.3 * math.cos(a))
        p1 = (tc[0] + 0.45 * math.sin(a), mast_top - 1.5, tc[1] + 0.45 * math.cos(a))
        beam(st, p0, p1, 0.16, 0.16, col("iron"), caps=False)
    for k in range(7):
        y0 = 90.0 + 4.35 * k
        y1 = min(y0 + 4.35, mast_top - 1.5)
        r0 = 1.3 - 0.85 * (y0 - 90.0) / (mast_top - 91.5)
        r1 = 1.3 - 0.85 * (y1 - 90.0) / (mast_top - 91.5)
        for i in range(4):
            a0 = TAU * (i + 0.5) / 4.0
            a1 = TAU * (i + 1.5) / 4.0
            beam(st, (tc[0] + r0 * math.sin(a0), y0, tc[1] + r0 * math.cos(a0)),
                 (tc[0] + r0 * math.sin(a1), y0, tc[1] + r0 * math.cos(a1)), 0.10, 0.10, col("iron"), caps=False)
            beam(st, (tc[0] + r0 * math.sin(a0), y0, tc[1] + r0 * math.cos(a0)),
                 (tc[0] + r1 * math.sin(a1), y1, tc[1] + r1 * math.cos(a1)), 0.08, 0.08, col("iron_hi"), caps=False)
    frustum(st, tc, 0.9, 0.9, mast_top - 1.8, mast_top - 1.3, 8, col("iron_hi"))
    frustum(ln, tc, 0.75, 0.75, mast_top - 1.3, mast_top - 0.2, 8, col("lens"))
    frustum(st, tc, 0.95, 0.12, mast_top - 0.2, mast_top + 0.6, 8, col("iron_hi"))
    frustum(colm, tc, 9.0, 7.0, FLUME_FLOOR, 80.0, 12, col("concrete"))
    frustum(colm, tc, 7.0, 11.0, 80.0, 87.0, 12, col("concrete"))
    frustum(colm, tc, 11.0, 10.2, 87.0, 90.0, 12, col("concrete"))
    cx, cz = FLUME_DRUM
    d0, d1w = FLUME_WALL
    inset = 0.07
    sides = {"N": ((1, 0), (0, 1)), "S": ((1, 0), (0, -1)), "E": ((0, 1), (1, 0)), "W": ((0, 1), (-1, 0))}
    park = json.loads((SKETCH / "src/world/park/park_flume.json").read_text())
    grade = next(row for row in park["park_rows"] if row["id"] == "drum_service_grade")
    assert grade["yaw_deg"] == 90, "the drum service grade must run east from the liner"
    grade_z = grade["at"][1]
    half_width = grade["size"][2] / 2
    opening = (grade_z - half_width, 488.0)

    def liner_face(surface, name, out, points, color, skin_inset):
        inward = vscale(F.dir_local(*out), -1.0)
        if name != "E":
            surface.poly([L(*point) for point in points], color, up=inward)
            return
        outline = [(z, y) for _, y, z in points]
        for normal, limit in (((1, 0), opening[0]), ((-1, 0), -opening[1])):
            section = clip(outline, normal, limit)
            surface.poly([L(cx + d0 + (d1w - d0) * (y - FLUME_FLOOR) / 14.0 - skin_inset, y, z)
                          for z, y in section], color, up=inward)

    for name, (along, out) in sides.items():
        for i in range(10):
            for j in range(3):
                pts = []
                for (fa, fy) in ((i / 10, j / 3), ((i + 1) / 10, j / 3), ((i + 1) / 10, (j + 1) / 3), (i / 10, (j + 1) / 3)):
                    y = FLUME_FLOOR + 14.0 * fy
                    d = d0 + (d1w - d0) * (y - FLUME_FLOOR) / 14.0 - inset
                    a = -d + 2 * d * fa
                    wx = cx + along[0] * a + out[0] * d
                    wz = cz + along[1] * a + out[1] * d
                    pts.append((wx, y, wz))
                liner_face(e, name, out, pts, shade("concrete", 1.0, (i, j, ord(name)), 0.06), inset)
    for side, a0, a1 in FLUME_PARAPET:
        if side == "W":
            lo, hi = (cx - 43.8, FLUME_FLOOR, a0), (cx - 42.3, 4.0, a1)
        elif side == "N":
            lo, hi = (a0, FLUME_FLOOR, cz + 42.3), (a1, 4.0, cz + 43.8)
        else:
            lo, hi = (a0, FLUME_FLOOR, cz - 43.8), (a1, 4.0, cz - 42.3)
        corners = [L(lo[0], 0, lo[2]), L(hi[0], 0, lo[2]), L(hi[0], 0, hi[2]), L(lo[0], 0, hi[2])]
        outline = [(p[0], p[2]) for p in corners]
        slab(e, outline, lo[1], hi[1], col("concrete"), col("concrete_lt"))
        slab(colm, outline, lo[1], hi[1], col("concrete"))
        length = a1 - a0
        for k in range(int(length // 8) + 1):
            a = a0 + min(length, 8.0 * k)
            if side == "W":
                plo, phi = (cx - 44.1, 0.0, a - 0.6), (cx - 42.0, 4.6, a + 0.6)
            elif side == "N":
                plo, phi = (a - 0.6, 0.0, cz + 42.0), (a + 0.6, 4.6, cz + 44.1)
            else:
                plo, phi = (a - 0.6, 0.0, cz - 44.1), (a + 0.6, 4.6, cz - 42.0)
            pc = [L(plo[0], 0, plo[2]), L(phi[0], 0, plo[2]), L(phi[0], 0, phi[2]), L(plo[0], 0, phi[2])]
            slab(e, [(p[0], p[2]) for p in pc], plo[1], phi[1], col("concrete_lt"))
    # Drum kept open to the sky (steel roof trusses and tall perimeter posts removed for fight sightlines).
    ring_pts = [(cx - 43.0, cz - 43.0), (cx + 43.0, cz - 43.0), (cx + 43.0, cz + 43.0), (cx - 43.0, cz + 43.0)]
    # Covers of the old inlets, flat in the leaning wall: the ball rolls along it on the bank.
    skin = cz - (d0 + (d1w - d0) * 8.0 / 14.0 - inset)
    for dx in (-16.0, 0.0, 16.0):
        face = L(cx + dx, -6.0, skin)
        out = sky.norm(vsub(L(cx + dx, -6.0 + (d1w - d0) / 14.0, skin + 1.0), face))
        for radius, proud, tint in ((2.9, 0.04, "copper_dk"), (2.3, 0.09, "copper")):
            tube(st, vadd(face, out, -0.5), vadd(face, out, proud), radius, 16, col(tint))
    ax, ay, az = FLUME_ANCHOR
    hp = {"hp_0": (ax, ay + 1.6, az), "hp_1": (ax - 3.1, ay + 4.0, az + 3.9), "hp_2": (ax + 3.1, ay + 4.0, az - 3.9)}

    me, ms = mid["enamel"], mid["steel"]
    for k, (y0, y1) in enumerate(((FLUME_FLOOR, 30.0), (30.0, 60.0), (60.0, 80.0), (80.0, 87.0), (87.0, 90.0))):
        frustum(me, tc, flume_tower_r(max(y0, 0.0)), flume_tower_r(y1), y0, y1, 16, col("concrete_lt" if k % 2 else "concrete"), caps=(k == 0, k == 4))
    annulus(ms, tc, 9.4, 12.6, 83.4, 83.8, 16, lambda i: col("iron"))
    frustum(ms, tc, 0.95, 0.45, 90.0, 121.0, 8, col("iron"))
    frustum(ms, tc, 0.85, 0.15, 121.0, 122.2, 8, col("iron_hi"))
    for name, (along, out) in sides.items():
        pts = []
        for fa, y in ((0.0, FLUME_FLOOR), (1.0, FLUME_FLOOR), (1.0, 0.0), (0.0, 0.0)):
            d = d0 + (d1w - d0) * (y - FLUME_FLOOR) / 14.0 - inset
            a = -d + 2 * d * fa
            pts.append((cx + along[0] * a + out[0] * d, y, cz + along[1] * a + out[1] * d))
        liner_face(me, name, out, pts, col("concrete"), inset)
    for side, a0, a1 in FLUME_PARAPET:
        if side == "W":
            lo, hi = (cx - 43.8, a0), (cx - 42.3, a1)
        elif side == "N":
            lo, hi = (a0, cz + 42.3), (a1, cz + 43.8)
        else:
            lo, hi = (a0, cz - 43.8), (a1, cz - 42.3)
        corners = [L(lo[0], 0, lo[1]), L(hi[0], 0, lo[1]), L(hi[0], 0, hi[1]), L(lo[0], 0, hi[1])]
        slab(me, [(p[0], p[2]) for p in corners], FLUME_FLOOR, 4.0, col("concrete"))
    # Drum mid LOD kept open to the sky (no overhead steel roof trusses or perimeter posts).

    fe = far["enamel"]
    frustum(fe, tc, 9.0, 7.0, -1.0, 80.0, 12, col("concrete"), caps=(False, False))
    frustum(fe, tc, 7.0, 11.0, 80.0, 87.0, 12, col("concrete_lt"), caps=(False, False))
    frustum(fe, tc, 11.0, 10.2, 87.0, 90.0, 12, col("concrete"), caps=(False, True))
    frustum(far["steel"], tc, 0.9, 0.45, 90.0, 122.0, 6, col("iron"))
    for k in range(4):
        a, b = ring_pts[k], ring_pts[(k + 1) % 4]
        spans = [(a, b)] if k != 1 else [(a, (a[0], opening[0])), ((b[0], opening[1]), b)]
        for start, end in spans:
            beam(fe, L(start[0], 1.5, start[1]), L(end[0], 1.5, end[1]), 1.5, 5.0, col("concrete_lt"))

    s1, s2 = sky.Surf("landmark_penstock_tower_detail1"), sky.Surf("landmark_penstock_tower_detail2")
    for k in range(6):
        a = TAU * (k + 0.5) / 6
        for j in range(6):
            y0 = 8.0 + 12.0 * j
            r = flume_tower_r(y0 + 2.5) + 0.03
            n = (math.sin(a), 0.0, math.cos(a))
            t = (math.cos(a), 0.0, -math.sin(a))
            p = (tc[0] + r * n[0], 0.0, tc[1] + r * n[2])
            card(s1, [vadd(vadd(p, t, -0.6), UP, y0), vadd(vadd(p, t, 0.6), UP, y0), vadd(vadd(p, t, 0.6), UP, y0 + 5.0),
                      vadd(vadd(p, t, -0.6), UP, y0 + 5.0)], col("iron"), n)
    for i in range(16):
        a = TAU * (i + 0.5) / 16
        p0 = (tc[0] + flume_tower_r(80.5) * math.sin(a), 80.5, tc[1] + flume_tower_r(80.5) * math.cos(a))
        p1 = (tc[0] + 11.6 * math.sin(a), 83.3, tc[1] + 11.6 * math.cos(a))
        beam(s1, p0, p1, 0.3, 0.3, col("iron"), caps=False)
    # Overhead drum roof truss caps omitted so the drum stays open to the sky.
    for k in range(30):
        y = 2.0 + 2.7 * k
        a = TAU * rnd(k, 3)
        r = flume_tower_r(y) + 0.02
        n = (math.sin(a), 0.0, math.cos(a))
        t = (math.cos(a), 0.0, -math.sin(a))
        for m in range(4):
            p = (tc[0] + r * math.sin(a + m * 0.35), y, tc[1] + r * math.cos(a + m * 0.35))
            nm = (math.sin(a + m * 0.35), 0.0, math.cos(a + m * 0.35))
            tm = (math.cos(a + m * 0.35), 0.0, -math.sin(a + m * 0.35))
            card(s2, [vadd(vadd(p, tm, -0.12), UP, -0.12), vadd(vadd(p, tm, 0.12), UP, -0.12), vadd(vadd(p, tm, 0.12), UP, 0.12),
                      vadd(vadd(p, tm, -0.12), UP, 0.12)], col("joint"), nm)
    for name, (along, out) in sides.items():
        for k in range(12):
            a = -36.0 + 72.0 * rnd(k, ord(name), 1)
            w = 0.5 + 1.2 * rnd(k, ord(name), 2)
            top = -0.5 - 2.0 * rnd(k, ord(name), 3)
            bot = FLUME_FLOOR + 1.0 + 6.0 * rnd(k, ord(name), 4)
            pts = []
            for aa, y in ((a - w, bot), (a + w, bot), (a + w * 0.5, top), (a - w * 0.5, top)):
                d = d0 + (d1w - d0) * (y - FLUME_FLOOR) / 14.0 - inset - 0.03
                pts.append((cx + along[0] * aa + out[0] * d, y, cz + along[1] * aa + out[1] * d))
            liner_face(s2, name, out, pts, lerp(col("stain"), col("rust"), rnd(k, ord(name), 5)), inset + 0.03)
    # Exit river sluice gate frame and two dry closed leaves at x = 312 (clear of reward gates at x = 300) across the 16 m channel (z = 472..488).
    gx, gz0, gz1, gy_bot, gy_top = 312.0, 472.0, 488.0, -7.0, 6.0
    gz_mid = 0.5 * (gz0 + gz1)
    for pz in (gz0 - 1.4, gz1 + 1.4):
        pc = [L(gx - 2.0, 0.0, pz - 1.4), L(gx + 2.0, 0.0, pz - 1.4), L(gx + 2.0, 0.0, pz + 1.4), L(gx - 2.0, 0.0, pz + 1.4)]
        slab(e, [(p[0], p[2]) for p in pc], FLUME_FLOOR, gy_top + 1.5, col("concrete_dk"), col("concrete_lt"))
        slab(colm, [(p[0], p[2]) for p in pc], gy_bot, gy_top + 1.5, col("concrete"))
    # Vertical steel guide tracks tie the overhead lintel down through the piers to the foundation.
    for pz in (gz0 - 0.1, gz1 + 0.1):
        gp = L(gx, 0.0, pz)
        box(st, (gp[0] - 0.55, FLUME_FLOOR, gp[2] - 0.55), (gp[0] + 0.55, gy_top + 2.0, gp[2] + 0.55), col("iron"))
    # Concrete sill connecting both piers beneath the closed gate leaves.
    sc = [L(gx - 1.4, 0.0, gz0 - 1.4), L(gx + 1.4, 0.0, gz0 - 1.4), L(gx + 1.4, 0.0, gz1 + 1.4), L(gx - 1.4, 0.0, gz1 + 1.4)]
    slab(e, [(p[0], p[2]) for p in sc], FLUME_FLOOR, gy_bot + 0.1, col("concrete_dk"), col("concrete"))
    # Overhead steel lintel girder spanning the river mouth (well clear of any rolling ball).
    beam(st, L(gx, gy_top + 0.6, gz0 - 0.5), L(gx, gy_top + 0.6, gz1 + 0.5), 2.0, 2.6, col("iron"))
    beam(st, L(gx, gy_top + 1.8, gz0 - 0.5), L(gx, gy_top + 1.8, gz1 + 0.5), 0.7, 0.8, col("iron_hi"))
    gate_l, gate_r = View("gate_l"), View("gate_r")
    hinge_l = L(gx, -1.0, gz0)
    hinge_r = L(gx, -1.0, gz1)
    for leaf_view, za, zb, hinge in ((gate_l, gz0 - 0.4, gz_mid - 0.01, hinge_l), (gate_r, gz_mid + 0.01, gz1 + 0.4, hinge_r)):
        lc = [L(gx - 0.45, 0.0, za), L(gx + 0.45, 0.0, za), L(gx + 0.45, 0.0, zb), L(gx - 0.45, 0.0, zb)]
        # make_mesh subtracts the node origin (hinge) once; pass landmark-local coords here.
        slab(leaf_view["steel"], [(p[0], p[2]) for p in lc], FLUME_FLOOR + 1.0, gy_top - 0.2, col("iron"), col("iron_hi"))
        for ry in (gy_bot + 2.2, gy_bot + 5.2, gy_bot + 8.2, gy_bot + 11.2):
            p0, p1 = L(gx, ry + 1.0, za + 0.1), L(gx, ry + 1.0, zb - 0.1)
            beam(leaf_view["steel"], (p0[0], ry + 1.0, p0[2]), (p1[0], ry + 1.0, p1[2]), 0.35, 1.15, col("iron_hi"))
    empties = {
        "sight_top": (tc[0], 122.0, tc[1]), "beam_root": (tc[0], 122.0, tc[1]), "warden_anchor": L(*FLUME_ANCHOR),
        "gate_l_hinge": hinge_l, "gate_r_hinge": hinge_r,
    }
    empties.update({k: L(*v) for k, v in hp.items()})
    nodes = [(gate_l, hinge_l), (gate_r, hinge_r)]
    return {"base": base, "exempt": exempt, "col": colm, "nodes": nodes, "empties": empties, "mid": mid, "far": far,
            "shells": (s1, s2), "shell_slot": "enamel", "clear": CLEAR}


PIT_FEET = ((11.63, 9.69), (-11.63, 9.69), (-11.63, -9.69), (11.63, -9.69))
PIT_TOPS = ((6.0, 5.0), (-6.0, 5.0), (-6.0, -5.0), (6.0, -5.0))
PIT_FOOT_Y, PIT_DECK_Y = -4.8, 104.5
PIT_ROPE = (0.882, 0.0, 0.470)
PIT_PERP = (-0.470, 0.0, 0.882)
PIT_WHEEL_Y, PIT_WHEEL_R = 116.0, 9.0
PIT_WELL = (6.0, 0.0, 38.0)
PIT_DECK_BOX = ((-8.0, 40.0, 3.0), (8.0, 42.0, 27.0))
PIT_HOUSE_ROW = ((-75.0, 215.0), -63.0, (44.0, 16.0, 26.0))
PIT_ROPE_END_D = 12.0
PIT_SLOT = (PIT_ROPE_END_D * (PIT_ROPE[0] ** 2 + PIT_ROPE[2] ** 2), 14.0, 5.5, 12.0)


def pit_house():
    """(centre, length axis, width axis, half length, half width, roof) of the hoist house in the landmark frame."""
    F = FRAMES["landmark_headframe"]
    (wx, wz), yaw, size = PIT_HOUSE_ROW
    c = F.local(wx, F.y, wz)
    a = math.radians(yaw)
    ax = F.dir_local(math.sin(a), math.cos(a))
    aw = F.dir_local(math.cos(a), -math.sin(a))
    return c, ax, aw, size[0] / 2, size[2] / 2, size[1]


def clip(poly, n, k):
    """The part of a convex outline [(x, z)] with n . p <= k (Sutherland-Hodgman, one plane)."""
    out = []
    for i, p in enumerate(poly):
        q = poly[(i + 1) % len(poly)]
        dp, dq = n[0] * p[0] + n[1] * p[1] - k, n[0] * q[0] + n[1] * q[1] - k
        if dp <= 0:
            out.append(p)
        if dp * dq < 0:
            t = dp / (dp - dq)
            out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out


def pit_house_pieces():
    """[(outline, y0, y1)]: the house up to the slot floor, then the roof block round the rope slot (each convex)."""
    c, ax, aw, hl, hw, roof = pit_house()
    rect = [(c[0] + ax[0] * sl * hl + aw[0] * sw * hw, c[2] + ax[2] * sl * hl + aw[2] * sw * hw)
            for sl, sw in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    d0, d1, hq, floor = PIT_SLOT
    u, p = (-PIT_ROPE[0], -PIT_ROPE[2]), (PIT_PERP[0], PIT_PERP[2])
    du = u[0] * c[0] + u[1] * c[2]
    dp = p[0] * c[0] + p[1] * c[2]
    neg = lambda n: (-n[0], -n[1])
    parts = [(rect, 0.0, floor), (clip(rect, u, du + d0), floor, roof), (clip(rect, neg(u), -du - d1), floor, roof)]
    band = clip(clip(rect, neg(u), -du - d0), u, du + d1)
    parts += [(clip(band, neg(p), -dp - hq), floor, roof), (clip(band, p, dp - hq), floor, roof)]
    return [(o, y0, y1) for o, y0, y1 in parts if len(o) >= 3]


def pit_rope_ends():
    return [vadd(vadd((75.0, 14.0, 40.0), PIT_ROPE, -PIT_ROPE_END_D), PIT_PERP, s * 3.5) for s in (-1, 1)]


def pit_house_solid(s, roof_col, wall_col, slot=True, cut=None):
    """cut: a height at which the walls get a ring of points, so that a colour can end there."""
    if not slot:
        c, ax, aw, hl, hw, roof = pit_house()
        for y0, y1 in ((0.0, cut), (cut, roof)) if cut else ((0.0, roof),):
            obox(s, vadd(c, UP, (y0 + y1) / 2), (hw, (y1 - y0) / 2, hl), (aw, UP, ax), wall_col)
        return
    pieces = pit_house_pieces()
    if cut:
        outline, y0, y1 = pieces[0]
        pieces[:1] = [(outline, y0, cut), (outline, cut, y1)]
    for outline, y0, y1 in pieces:
        slab(s, outline, y0, y1, wall_col, roof_col if y1 > PIT_SLOT[3] + 1 else wall_col)


def pit_stack():
    c, ax, aw, hl, hw, roof = pit_house()
    return vadd(vadd(c, ax, 14.0), aw, -6.0)


def pit_leg(i, y):
    t = (y - PIT_FOOT_Y) / (PIT_DECK_Y - PIT_FOOT_Y)
    (fx, fz), (tx, tz) = PIT_FEET[i], PIT_TOPS[i]
    return (fx + (tx - fx) * t, y, fz + (tz - fz) * t)


def pit_back():
    u, p = PIT_ROPE, PIT_PERP
    feet = [vadd(vscale(u, 45.0), p, s * 10.0) for s in (1, -1)]
    tops = [vadd(vscale(u, 6.0), p, s * 5.0) for s in (1, -1)]
    return [((f[0], -2.0, f[2]), (t[0], PIT_DECK_Y, t[2])) for f, t in zip(feet, tops)]


def pit_footings(drawn, solid):
    """A poured pedestal under each leg and back strut, the same block drawn and solid."""
    flat = ((1.0, 0.0, 0.0), UP, (0.0, 0.0, 1.0))
    # The dish is 3.2 m deep where the legs stand in it.
    blocks = [(pit_leg(i, -3.2), 1.65, 1.65, flat, -6.0, -2.6) for i in range(4)]
    for f, t in pit_back():
        along = sky.norm((t[0] - f[0], 0.0, t[2] - f[2]))
        c = vlerp(f, t, (0.6 - f[1]) / (t[1] - f[1]))
        blocks.append((c, 1.75, 1.9, ((-along[2], 0.0, along[0]), UP, along), -0.8, 1.4))
    for c, hw, hl, axes, y0, y1 in blocks:
        step = y1 - 0.35
        for s in (drawn, solid):
            obox(s, (c[0], (y0 + step) / 2, c[2]), (hw, (step - y0) / 2, hl), axes, col("concrete_dk" if s is drawn else "concrete"))
            rings = []
            for y, inset in ((step, 0.0), (y1, 0.2)):
                rings.append([vadd(vadd((c[0], y, c[2]), axes[0], sx * (hw - inset)), axes[2], sz * (hl - inset))
                              for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
            s.ring_solid(rings[0], rings[1], col("concrete"))
def _hoist_pt(c, ax, aw, lx, ly, lw):
    return vadd(vadd(vadd(c, ax, lx), aw, lw), UP, ly)


def _corrugated_panel(s, c, ax, aw, x0, x1, y0, y1, lw, out_sign, color, rib_step=0.62, depth=0.14):
    """True 3D ribbed corrugated iron panel oriented in the (ax, UP) plane at offset lw along aw."""
    n = max(2, int(round(abs(x1 - x0) / rib_step)))
    dx = (x1 - x0) / n
    for k in range(n):
        xa = x0 + k * dx
        xb = xa + dx
        da = 0.0 if k % 2 == 0 else depth * out_sign
        db = depth * out_sign if k % 2 == 0 else 0.0
        p0 = _hoist_pt(c, ax, aw, xa, y0, lw + da)
        p1 = _hoist_pt(c, ax, aw, xb, y0, lw + db)
        p2 = _hoist_pt(c, ax, aw, xb, y1, lw + db)
        p3 = _hoist_pt(c, ax, aw, xa, y1, lw + da)
        card(s, [p0, p1, p2, p3], color, vscale(aw, out_sign))


def _pit_drum_geometry(hc):
    """Exact drum axle centre so ropes leave each drum barrel cleanly along the line to the sheave wheels."""
    ends = pit_rope_ends()
    top0 = vadd(vadd((0.0, PIT_WHEEL_Y, 0.0), PIT_PERP, -3.5), PIT_ROPE, PIT_WHEEL_R - 0.3)
    rope_dir = sky.norm(vsub(top0, ends[0]))
    # Perpendicular direction pointing roughly toward the house interior/down.
    n_in = sky.norm(sky.cross(PIT_PERP, rope_dir))
    if n_in[1] > 0:
        n_in = vscale(n_in, -1.0)
    r_drum = 2.85
    mid_end = vlerp(ends[0], ends[1], 0.5)
    tangent_mid = vadd(mid_end, rope_dir, -4.4)
    axle_mid = vadd(tangent_mid, n_in, r_drum)
    return axle_mid, r_drum, rope_dir, n_in


PIT_DUST_Y = 5.3


def pit_aged(c):
    """A brick or sheet red after eighty years of white sun and rock dust: brown and dull, lighter or darker as it was."""
    brown = col("665a4a")
    lum = lambda x: 0.2126 * x[0] + 0.7152 * x[1] + 0.0722 * x[2]
    k = min(1.0, 0.86 * lum(c) / lum(brown))
    return lerp(c, vscale(brown, k), 0.78)


def pit_dusted(surf, first, scanned):
    """Pale dust from the pit floor on every point from number `first` on: thick at the ground, gone at PIT_DUST_Y.
    scanned: the game lays a dark brown rock scan over this surface and multiplies, so its dust has to be near white."""
    pale = (0.80, 0.92, 1.0) if scanned else col("c8bda8")
    for i in range(first, len(surf.v)):
        t = max(0.0, min(1.0, 1.0 - surf.v[i][1] / PIT_DUST_Y))
        surf.c[i] = lerp(surf.c[i], pale, 0.86 * t ** 1.1)


def build_pit_hoist_house(base, mid, far, colm):
    """Real brick-and-corrugated-iron winding engine house with plinth, visible steel frame,
    open front bay showing twin spoked winding drums with rope wraps, warm interior lamp,
    brick chimney with iron bands, and lean-to coal shed. Preserves pit_house() outer bounds,
    pit_house_solid() collider, and PIT_SLOT roof opening.
    """
    hc, hax, haw, hhl, hhw, hroof = pit_house()
    d0, d1, hq, floor = PIT_SLOT
    stone = base["stone"]
    st = base["steel"]
    # Panes and lamp share the paint's draw, so the two turning wheels fit in the tower's six.
    en = base["enamel"]
    iron = col("iron")
    iron_hi = col("iron_hi")
    brick_a = pit_aged(lerp(col("oxide"), col("deep_red"), 0.35))
    brick_b = pit_aged(col("oxide"))
    conc = lerp(col("concrete"), col("lime"), 0.25)
    conc_lt = lerp(col("concrete_lt"), col("lime"), 0.35)
    stain = col("stain")
    galv = col("concrete_lt")
    oxide_sheet = pit_aged(shade("oxide", 0.72, (7, 3), 0.10))
    rust_sheet = pit_aged(shade("rust", 0.85, (11, 2), 0.10))
    yellow = col("amber")
    before = [(s, len(s.v)) for s in (stone, st, en, mid["steel"], far["steel"])]

    # Collider stays exact to the original house box so no route changes.
    pit_house_solid(colm, iron, iron, slot=False)

    # Open front bay facing player (-haw wall) aligned to inspect the winding drum directly.
    bay_x0, bay_x1 = -13.5, 0.5
    bay_y1 = 12.2
    y_plinth = 1.9
    y_brick = 6.2
    y_eave = 13.7

    def put_wall_box(surf, lx0, lx1, ly0, ly1, lw0, lw1, color):
        cx = 0.5 * (lx0 + lx1)
        cy = 0.5 * (ly0 + ly1)
        cw = 0.5 * (lw0 + lw1)
        half = (max(0.05, 0.5 * (lx1 - lx0)), max(0.05, 0.5 * (ly1 - ly0)), max(0.05, 0.5 * (lw1 - lw0)))
        obox(surf, _hoist_pt(hc, hax, haw, cx, cy, cw), half, (hax, UP, haw), color)

    # 1. Concrete foundation slab & plinth with damp/oil stain line along the lower band.
    put_wall_box(stone, -hhl - 0.35, hhl + 0.35, -1.6, 0.65, -hhw - 0.35, hhw + 0.35, stain)
    put_wall_box(stone, -hhl - 0.25, hhl + 0.25, 0.65, y_plinth - 0.25, -hhw - 0.25, hhw + 0.25, conc)
    put_wall_box(stone, -hhl - 0.40, hhl + 0.40, y_plinth - 0.25, y_plinth + 0.10, -hhw - 0.40, hhw + 0.40, conc_lt)

    # 2. Brick lower walls (y = 1.9..6.2 m), leaving open front doorway on -haw wall.
    wall_t = 0.9
    # Back (+haw) wall
    put_wall_box(stone, -hhl, hhl, y_plinth, y_brick, hhw - wall_t, hhw, brick_a)
    # Front (-haw) wall split around open bay
    put_wall_box(stone, -hhl, bay_x0, y_plinth, y_brick, -hhw, -hhw + wall_t, brick_a)
    put_wall_box(stone, bay_x1, hhl, y_plinth, y_brick, -hhw, -hhw + wall_t, brick_a)
    # End walls (-hax, +hax)
    put_wall_box(stone, -hhl, -hhl + wall_t, y_plinth, y_brick, -hhw + wall_t, hhw - wall_t, brick_b)
    put_wall_box(stone, hhl - wall_t, hhl, y_plinth, y_brick, -hhw + wall_t, hhw - wall_t, brick_b)

    # Brick pilasters + stone window sills along long walls (matches mine-headframe-03.jpg).
    for side in (-1, 1):
        lw_in = side * (hhw - 0.05)
        lw_out = side * (hhw + 0.38)
        lw0, lw1 = min(lw_in, lw_out), max(lw_in, lw_out)
        for lx in (-21.4, -14.2, -7.0, 0.8, 7.6, 14.5, 21.4):
            if side == -1 and bay_x0 + 0.5 < lx < bay_x1 - 0.5:
                continue
            put_wall_box(stone, lx - 0.55, lx + 0.55, y_plinth, y_brick + 0.25, lw0, lw1, pit_aged(shade("deep_red", 0.82, (int(lx) + 30, side + 2), 0.08)))
        # Window sill belt course (skip front open bay).
        if side == 1:
            put_wall_box(stone, -hhl - 0.25, hhl + 0.25, y_brick, y_brick + 0.32, lw0, lw1, conc_lt)
        else:
            put_wall_box(stone, -hhl - 0.25, bay_x0 + 0.1, y_brick, y_brick + 0.32, lw0, lw1, conc_lt)
            put_wall_box(stone, bay_x1 - 0.1, hhl + 0.25, y_brick, y_brick + 0.32, lw0, lw1, conc_lt)

    # End wall brick pilasters & stone sills
    for end_s in (-1, 1):
        x0 = end_s * hhl if end_s < 0 else hhl - 0.05
        x1 = x0 + (0.38 if end_s > 0 else -0.38)
        lx0, lx1 = min(x0, x1), max(x0, x1)
        for lw in (-12.2, -4.0, 4.0, 12.2):
            put_wall_box(stone, lx0, lx1, y_plinth, y_brick + 0.25, lw - 0.55, lw + 0.55, brick_a)
        put_wall_box(stone, lx0, lx1, y_brick, y_brick + 0.32, -hhw - 0.25, hhw + 0.25, conc_lt)

    # 3. Exposed dark steel structural frame & corrugated iron cladding (y = 6.2..14.3 m).
    frame_xs = (-21.6, -13.8, 0.8, 7.6, 14.5, 21.6)
    for side in (-1, 1):
        lw_col = side * (hhw - 0.18)
        for lx in frame_xs:
            # Columns stop at brick height except framing open front bay down to floor.
            y_bot = y_plinth if (side == -1 and lx in (-13.8, 0.8)) else y_brick
            put_wall_box(st, lx - 0.28, lx + 0.28, y_bot, y_eave + 0.1, lw_col - 0.28, lw_col + 0.28, iron)
        # Horizontal girts
        for gy in (y_brick + 0.2, 10.2, y_eave - 0.15):
            if side == -1 and gy < bay_y1:
                put_wall_box(st, -hhl, bay_x0, gy - 0.18, gy + 0.18, lw_col - 0.22, lw_col + 0.22, iron_hi)
                put_wall_box(st, bay_x1, hhl, gy - 0.18, gy + 0.18, lw_col - 0.22, lw_col + 0.22, iron_hi)
            else:
                put_wall_box(st, -hhl, hhl, gy - 0.18, gy + 0.18, lw_col - 0.22, lw_col + 0.22, iron_hi)

    # Corrugated bays along front (-haw) and back (+haw) walls — mix faded red, rust, and 2 newer galvanized sheets.
    panel_spans = [(-21.5, -13.9), (-13.7, 0.7), (0.9, 7.5), (7.7, 14.4), (14.6, 21.5)]
    for side in (-1, 1):
        lw_p = side * (hhw + 0.04)
        for bi, (xa, xb) in enumerate(panel_spans):
            if side == -1 and bi == 1:
                # Wide open front bay transom strip above bay_y1 only!
                _corrugated_panel(en, hc, hax, haw, xa, xb, bay_y1 + 0.1, y_eave, lw_p, side, oxide_sheet, rib_step=1.9)
                # Steel lintel truss beam + yellow safety kick/edge rail framing the open machinery bay.
                put_wall_box(st, xa - 0.2, xb + 0.2, bay_y1 - 0.45, bay_y1 + 0.25, lw_p - 0.35, lw_p + 0.35, iron)
                put_wall_box(en, xa - 0.15, xb + 0.15, bay_y1 - 0.58, bay_y1 - 0.42, lw_p - 0.38, lw_p + 0.15, yellow)
                continue
            # Newer galvanized replacement sheets on two contrasting panels.
            if (side == -1 and bi == 3) or (side == 1 and bi == 1):
                c_bot, c_top = shade("concrete_lt", 0.86, (bi, side), 0.05), shade("concrete_lt", 0.96, (bi + 5, side), 0.05)
                slot_p = st
            else:
                c_bot = pit_aged(shade("oxide", 0.68, (bi, side), 0.10)) if bi % 2 == 0 else rust_sheet
                c_top = oxide_sheet if bi % 2 == 1 else rust_sheet
                slot_p = en
            # One slightly loose tilted sheet on the front wall for real weathered wear.
            if side == -1 and bi == 2:
                _corrugated_panel(slot_p, hc, hax, haw, xa, xa + 2.8, y_brick + 0.28, y_eave, lw_p + 0.08, side, c_bot, rib_step=2.1)
                _corrugated_panel(st, hc, hax, haw, xa + 2.9, xb, y_brick + 0.28, y_eave, lw_p, side, galv, rib_step=2.1)
            elif side == -1:
                _corrugated_panel(slot_p, hc, hax, haw, xa, xb, y_brick + 0.28, y_eave, lw_p, side, c_bot, rib_step=2.2)
            else:
                # Rear (+haw) bays use double-sided solid sheets so you never see cliff through the open bay!
                bp = [
                    _hoist_pt(hc, hax, haw, xa, y_brick + 0.28, lw_p),
                    _hoist_pt(hc, hax, haw, xb, y_brick + 0.28, lw_p),
                    _hoist_pt(hc, hax, haw, xb, y_eave, lw_p),
                    _hoist_pt(hc, hax, haw, xa, y_eave, lw_p),
                ]
                card(slot_p, bp, c_bot, vscale(haw, side))
                card(slot_p, list(reversed(bp)), col("iron"), vscale(haw, -side))

            # Industrial steel-mullion window in each closed bay (matches mine-headframe-03.jpg).
            wx_mid = 0.5 * (xa + xb)
            wy0, wy1 = y_brick + 0.65, 10.6
            hw_win = min(1.8, (xb - xa) * 0.28)
            w_out = lw_p + 0.18 * side
            card(en, [
                _hoist_pt(hc, hax, haw, wx_mid - hw_win, wy0, w_out),
                _hoist_pt(hc, hax, haw, wx_mid + hw_win, wy0, w_out),
                _hoist_pt(hc, hax, haw, wx_mid + hw_win, wy1, w_out),
                _hoist_pt(hc, hax, haw, wx_mid - hw_win, wy1, w_out),
            ], col("iron"), vscale(haw, side))
    # Window mullions only on the player-visible front wall (-haw) and compact steel trim on back wall.
            if side == -1:
                for mx in (wx_mid - hw_win, wx_mid, wx_mid + hw_win):
                    put_wall_box(st, mx - 0.10, mx + 0.10, wy0 - 0.08, wy1 + 0.12, min(lw_p, w_out + 0.08 * side), max(lw_p, w_out + 0.08 * side), iron)
                for my in (wy0, 0.5 * (wy0 + wy1), wy1):
                    put_wall_box(st, wx_mid - hw_win - 0.12, wx_mid + hw_win + 0.12, my - 0.10, my + 0.10, min(lw_p, w_out + 0.08 * side), max(lw_p, w_out + 0.08 * side), iron)
            else:
                put_wall_box(st, wx_mid - hw_win, wx_mid + hw_win, wy0 - 0.08, wy0 + 0.12, min(lw_p, w_out), max(lw_p, w_out), iron)
                put_wall_box(st, wx_mid - hw_win, wx_mid + hw_win, wy1 - 0.08, wy1 + 0.12, min(lw_p, w_out), max(lw_p, w_out), iron)

    # End walls corrugated iron + gable triangles + framing.
    for end_s in (-1, 1):
        lx_p = end_s * (hhl + 0.04)
        for lw in (-12.5, 0.0, 12.5):
            put_wall_box(st, lx_p - 0.22, lx_p + 0.22, y_brick, y_eave + 0.1, lw - 0.22, lw + 0.22, iron)
        _corrugated_panel(en if end_s < 0 else st, hc, haw, hax, -hhw, hhw, y_brick + 0.28, y_eave, lx_p, end_s,
                          oxide_sheet if end_s < 0 else shade("concrete_lt", 0.78, (4, end_s), 0.06), rib_step=3.0)
        # Interior liner on end walls so the drum bay reads enclosed, never see-through.
        ep = [
            _hoist_pt(hc, hax, haw, lx_p - 0.12 * end_s, y_brick + 0.28, -hhw),
            _hoist_pt(hc, hax, haw, lx_p - 0.12 * end_s, y_brick + 0.28, hhw),
            _hoist_pt(hc, hax, haw, lx_p - 0.12 * end_s, y_eave, hhw),
            _hoist_pt(hc, hax, haw, lx_p - 0.12 * end_s, y_eave, -hhw),
        ]
        card(st, ep if end_s < 0 else list(reversed(ep)), col("iron"), vscale(hax, -end_s))
        # Gable peak triangle wall up to ridge y = 16.0
        g_pts = [
            _hoist_pt(hc, hax, haw, lx_p, y_eave, -hhw),
            _hoist_pt(hc, hax, haw, lx_p, y_eave, hhw),
            _hoist_pt(hc, hax, haw, lx_p, hroof, 0.0),
        ]
        card(en, g_pts, rust_sheet, vscale(hax, end_s))
        card(st, list(reversed(g_pts)), col("iron"), vscale(hax, -end_s))
        # Gable steel rake trim
        beam(st, _hoist_pt(hc, hax, haw, lx_p + 0.12 * end_s, y_eave, -hhw - 0.4),
             _hoist_pt(hc, hax, haw, lx_p + 0.12 * end_s, hroof + 0.05, 0.0), 0.35, 0.35, iron)
        beam(st, _hoist_pt(hc, hax, haw, lx_p + 0.12 * end_s, y_eave, hhw + 0.4),
             _hoist_pt(hc, hax, haw, lx_p + 0.12 * end_s, hroof + 0.05, 0.0), 0.35, 0.35, iron)

    # 4. Pitched corrugated gable roof, leaving the exact PIT_SLOT opening completely clear!
    def in_slot_xz(x_w, z_w):
        rel = (x_w - hc[0], 0.0, z_w - hc[2])
        rd = -sky.dot(rel, PIT_ROPE)
        rq = sky.dot(rel, PIT_PERP)
        return (d0 - 0.6) <= rd <= (d1 + 0.6) and abs(rq) <= (hq + 0.6)

    nx_roof = 8
    nw_roof = 3
    dx_r = (2 * (hhl + 0.6)) / nx_roof
    dw_r = (hhw + 0.7) / nw_roof
    for side in (-1, 1):
        for ix in range(nx_roof):
            xa = -hhl - 0.6 + ix * dx_r
            xb = xa + dx_r
            for iw in range(nw_roof):
                wa = side * iw * dw_r
                wb = side * (iw + 1) * dw_r
                mid_p = _hoist_pt(hc, hax, haw, 0.5 * (xa + xb), 0.0, 0.5 * (wa + wb))
                if in_slot_xz(mid_p[0], mid_p[2]):
                    continue
                ya = hroof - (abs(wa) / (hhw + 0.7)) * (hroof - y_eave)
                yb = hroof - (abs(wb) / (hhw + 0.7)) * (hroof - y_eave)
                p0 = _hoist_pt(hc, hax, haw, xa, ya, wa)
                p1 = _hoist_pt(hc, hax, haw, xb, ya, wa)
                p2 = _hoist_pt(hc, hax, haw, xb, yb, wb)
                p3 = _hoist_pt(hc, hax, haw, xa, yb, wb)
                if side < 0:
                    p0, p1, p2, p3 = p3, p2, p1, p0
                r_col = oxide_sheet if (ix + iw) % 3 != 0 else (rust_sheet if ix != 9 else galv)
                card(en if r_col != galv else st, [p0, p1, p2, p3], r_col, UP)
                # Dark interior roof soffit so looking up through the open bay shows a solid ceiling.
                card(st, [p3, p2, p1, p0], col("iron"), (0.0, -1.0, 0.0))
        # Raised roof fascia/gutter along eaves
        beam(st, _hoist_pt(hc, hax, haw, -hhl - 0.6, y_eave, side * (hhw + 0.65)),
             _hoist_pt(hc, hax, haw, hhl + 0.6, y_eave, side * (hhw + 0.65)), 0.42, 0.35, iron)
    # Ridge cap beam
    beam(st, _hoist_pt(hc, hax, haw, -hhl - 0.6, hroof + 0.12, 0.0),
         _hoist_pt(hc, hax, haw, hhl + 0.6, hroof + 0.12, 0.0), 0.65, 0.32, iron_hi)

    # Dark steel curb framing the exact PIT_SLOT roof cutout.
    for q_s in (-1, 1):
        pa = vadd(vadd(hc, PIT_ROPE, -d0), PIT_PERP, q_s * (hq + 0.3))
        pb = vadd(vadd(hc, PIT_ROPE, -d1), PIT_PERP, q_s * (hq + 0.3))
        beam(st, (pa[0], floor + 2.6, pa[2]), (pb[0], floor + 2.6, pb[2]), 0.45, 0.65, iron)
    for d_s in (d0, d1):
        pa = vadd(vadd(hc, PIT_ROPE, -d_s), PIT_PERP, -hq - 0.3)
        pb = vadd(vadd(hc, PIT_ROPE, -d_s), PIT_PERP, hq + 0.3)
        beam(st, (pa[0], floor + 2.6, pa[2]), (pb[0], floor + 2.6, pb[2]), 0.45, 0.65, iron)

    # Yellow safety rail flanking the open machinery bay porch edge (seated on concrete plinth cap).
    for rx in (bay_x0 - 0.8, bay_x1 + 0.8):
        for dy in (0.65, 1.35):
            p_a = _hoist_pt(hc, hax, haw, rx, y_plinth + dy, -hhw - 0.24)
            p_b = _hoist_pt(hc, hax, haw, rx + (2.4 if rx > 0 else -2.4), y_plinth + dy, -hhw - 0.24)
            beam(en, p_a, p_b, 0.10, 0.10, yellow)
        for dx in (0.0, 2.4 if rx > 0 else -2.4):
            beam(en, _hoist_pt(hc, hax, haw, rx + dx, y_plinth - 0.08, -hhw - 0.24),
                 _hoist_pt(hc, hax, haw, rx + dx, y_plinth + 1.4, -hhw - 0.24), 0.11, 0.11, yellow)

    # 5. Twin-drum winding engine inside the open bay (winch-drum-00.jpg + mining-hoist-00.jpg).
    axle_mid, r_drum, rope_dir, n_in = _pit_drum_geometry(hc)
    # Concrete engine bed + bearing pedestals underneath the drum axle.
    for q_off in (-5.2, 0.0, 5.2):
        ped = vadd(axle_mid, PIT_PERP, q_off)
        obox(stone, (ped[0], 0.5 * (ped[1] - 0.4), ped[2]), (2.1, 0.5 * (ped[1] - 0.4), 0.65), (PIT_ROPE, UP, PIT_PERP), conc)
        obox(st, (ped[0], ped[1] - 0.2, ped[2]), (0.85, 0.72, 0.58), (PIT_ROPE, UP, PIT_PERP), iron_hi)
        obox(en, (ped[0], ped[1] + 0.42, ped[2]), (0.48, 0.24, 0.45), (PIT_ROPE, UP, PIT_PERP), col("copper"))
    # Central steel forged axle
    tube(st, vadd(axle_mid, PIT_PERP, -6.2), vadd(axle_mid, PIT_PERP, 6.2), 0.48, 12, iron_hi)
    # Central spoked bull gear / brake disc between the two drums (mining-hoist-00.jpg).
    wheel(en, axle_mid, PIT_PERP, r_drum + 0.45, 0.52, 8, 16, col("oxide"), iron_hi)
    # Twin drums aligned exactly with q = ±3.5 m (sheave wheel planes!)
    ends = pit_rope_ends()
    for s_idx, s in enumerate((-1, 1)):
        dc = vadd(axle_mid, PIT_PERP, s * 3.5)
        u_d, v_d = frame(PIT_PERP)
        # Flared oxide-red drum side flanges
        for side_f in (-1.25, 1.25):
            fc = vadd(dc, PIT_PERP, side_f)
            ring = [vadd(vadd(fc, u_d, (r_drum + 0.58) * math.cos(TAU * k / 14)),
                         v_d, (r_drum + 0.58) * math.sin(TAU * k / 14)) for k in range(14)]
            en.ring_solid([vadd(p, PIT_PERP, -0.14) for p in ring], [vadd(p, PIT_PERP, 0.14) for p in ring], col("oxide"))
        # Drum barrel with grooved wire-rope wraps (winch-drum-00.jpg)
        tube(st, vadd(dc, PIT_PERP, -1.2), vadd(dc, PIT_PERP, 1.2), r_drum - 0.18, 12, iron)
        for ri in (-1, 0, 1):
            rc = vadd(dc, PIT_PERP, ri * 0.65)
            ring = [vadd(vadd(rc, u_d, (r_drum + 0.05) * math.cos(TAU * k / 10)),
                         v_d, (r_drum + 0.05) * math.sin(TAU * k / 10)) for k in range(10)]
            st.ring_solid([vadd(p, PIT_PERP, -0.22) for p in ring], [vadd(p, PIT_PERP, 0.22) for p in ring], col("cable"))
        # Lower hoist rope running dead-straight tangent from drum barrel up to pit_rope_ends()[s_idx].
        tangent_pt = vadd(dc, n_in, -r_drum)
        tube(st, tangent_pt, ends[s_idx], 0.22, 6, col("cable"))

    # One caged warm interior lamp hanging from roof truss over the winding drum.
    lamp_top = (axle_mid[0], y_eave - 0.2, axle_mid[2])
    lamp_at = (axle_mid[0], y_eave - 2.3, axle_mid[2])
    beam(st, lamp_top, lamp_at, 0.10, 0.10, iron)
    frustum(st, (lamp_at[0], lamp_at[2]), 0.92, 0.34, lamp_at[1], lamp_at[1] + 0.55, 10, iron)
    frustum(en, (lamp_at[0], lamp_at[2]), 0.36, 0.30, lamp_at[1] - 0.55, lamp_at[1] + 0.02, 8, yellow)

    # 6. Brick chimney with iron tension bands at pit_stack().
    sc = pit_stack()
    box(stone, (sc[0] - 2.35, -1.5, sc[2] - 2.35), (sc[0] + 2.35, 4.6, sc[2] + 2.35), brick_a)
    box(stone, (sc[0] - 2.6, 4.6, sc[2] - 2.6), (sc[0] + 2.6, 5.15, sc[2] + 2.6), conc_lt)
    frustum(stone, (sc[0], sc[2]), 1.80, 1.15, 5.0, 33.6, 10, pit_aged(shade("deep_red", 0.92, (2, 1), 0.06)))
    for by in (10.5, 16.5, 22.5, 28.5):
        t = (by - 5.0) / (33.6 - 5.0)
        br = 1.80 + (1.15 - 1.80) * t + 0.07
        frustum(st, (sc[0], sc[2]), br, br, by, by + 0.42, 10, iron)
    # Corbeled brick crown + iron cap ring
    frustum(stone, (sc[0], sc[2]), 1.18, 1.48, 33.1, 34.0, 10, brick_b)
    frustum(st, (sc[0], sc[2]), 1.52, 1.52, 34.0, 34.4, 10, iron_hi)
    frustum(colm, (sc[0], sc[2]), 1.55, 1.15, 0.0, 34.0, 8, iron)

    # 7. Lean-to shed with coal heap tucked against the +hax far end wall (clear of headframe routes).
    lt_x0, lt_x1 = hhl + 0.05, hhl + 7.2
    lt_w0, lt_w1 = -10.5, 1.5
    lt_y_wall, lt_y_eave = 6.1, 4.2
    for lw in (lt_w0 + 0.35, 0.5 * (lt_w0 + lt_w1), lt_w1 - 0.35):
        put_wall_box(st, lt_x1 - 0.45, lt_x1 - 0.05, -0.8, lt_y_eave, lw - 0.2, lw + 0.2, iron)
        beam(st, _hoist_pt(hc, hax, haw, lt_x0, lt_y_wall - 0.15, lw),
             _hoist_pt(hc, hax, haw, lt_x1 + 0.35, lt_y_eave - 0.15, lw), 0.24, 0.28, iron_hi)
    card(en, [
        _hoist_pt(hc, hax, haw, lt_x0, lt_y_wall, lt_w0),
        _hoist_pt(hc, hax, haw, lt_x0, lt_y_wall, lt_w1),
        _hoist_pt(hc, hax, haw, lt_x1 + 0.45, lt_y_eave, lt_w1),
        _hoist_pt(hc, hax, haw, lt_x1 + 0.45, lt_y_eave, lt_w0),
    ], rust_sheet, UP)
    # Timber retaining crib wall & faceted coal heap underneath the lean-to (butt into main wall & plinth).
    put_wall_box(st, lt_x0 - 0.15, lt_x1 - 0.55, -1.5, 1.15, lt_w0 + 0.5, lt_w0 + 0.9, col("timber_dk"))
    put_wall_box(st, lt_x0 - 0.15, lt_x1 - 0.55, -1.5, 1.15, lt_w1 - 0.9, lt_w1 - 0.5, col("timber_dk"))
    heap_c = _hoist_pt(hc, hax, haw, lt_x0 + 3.2, -0.2, 0.5 * (lt_w0 + lt_w1))
    frustum(stone, (heap_c[0], heap_c[2]), 3.8, 0.9, -0.2, 2.5, 9, col("basalt_dk"))
    heap_c2 = _hoist_pt(hc, hax, haw, lt_x0 + 1.8, -0.2, lt_w0 + 3.4)
    frustum(stone, (heap_c2[0], heap_c2[2]), 2.6, 0.7, -0.2, 1.9, 7, col("cable"))

    # Mid & Far LOD silhouettes matching the pitched gable roof, brick body, lean-to & brick chimney.
    ms = mid["steel"]
    pit_house_solid(ms, oxide_sheet, brick_a, cut=PIT_DUST_Y)
    r_cut = 1.75 - 0.60 * PIT_DUST_Y / 34.0
    frustum(ms, (sc[0], sc[2]), 1.75, r_cut, 0.0, PIT_DUST_Y, 8, brick_a)
    frustum(ms, (sc[0], sc[2]), r_cut, 1.15, PIT_DUST_Y, 34.0, 8, brick_a)
    card(ms, [
        _hoist_pt(hc, hax, haw, lt_x0 - 0.08, lt_y_wall, lt_w0),
        _hoist_pt(hc, hax, haw, lt_x0 - 0.08, lt_y_wall, lt_w1),
        _hoist_pt(hc, hax, haw, lt_x1 + 0.4, lt_y_eave, lt_w1),
        _hoist_pt(hc, hax, haw, lt_x1 + 0.4, lt_y_eave, lt_w0),
    ], rust_sheet, UP)
    fs = far["steel"]
    pit_house_solid(fs, oxide_sheet, brick_a, slot=False, cut=PIT_DUST_Y)
    r_cut = 1.75 - 0.60 * PIT_DUST_Y / 34.0
    frustum(fs, (sc[0], sc[2]), 1.75, r_cut, 0.0, PIT_DUST_Y, 6, brick_a)
    frustum(fs, (sc[0], sc[2]), r_cut, 1.15, PIT_DUST_Y, 34.0, 6, brick_a)
    for surf, first in before:
        pit_dusted(surf, first, surf is stone)


def _build_sheave_wheel(name, centre, axis, radius, rim_w, rim_d, spokes, segs, iron_col, hub_col, worn_col, start_angle=0.35):
    """Build a single movable sheave wheel in a View named `name`, centred at `centre` in the plane across `axis`.
    Continuous hollow rim ring (zero internal cap tris), its spokes, and one ~40-degree arc of worn bare steel
    (no glow) so turning reads clearly from 860 m.
    """
    view = View(name)
    s = view["steel"]
    ax = sky.norm(axis)
    u, v = frame(ax)
    pt = lambda a, r: vadd(vadd(centre, u, r * math.cos(a)), v, r * math.sin(a))
    # The worn arc covers ~40 degrees (rounded to nearest whole segment count >= 1).
    worn_segs = max(1, int(round(segs * (40.0 / 360.0))))
    r_in = radius - rim_w
    r_out = radius
    hd = rim_d * 0.5
    # Emit each rim arc segment as a clean 4-face hollow box strip (outer, inner, +ax, -ax) without internal caps.
    for i in range(segs):
        a0 = start_angle + TAU * i / segs
        a1 = start_angle + TAU * (i + 1) / segs
        seg_col = worn_col if i < worn_segs else iron_col
        o0f = vadd(pt(a0, r_out), ax, hd)
        o1f = vadd(pt(a1, r_out), ax, hd)
        o0b = vadd(pt(a0, r_out), ax, -hd)
        o1b = vadd(pt(a1, r_out), ax, -hd)
        i0f = vadd(pt(a0, r_in), ax, hd)
        i1f = vadd(pt(a1, r_in), ax, hd)
        i0b = vadd(pt(a0, r_in), ax, -hd)
        i1b = vadd(pt(a1, r_in), ax, -hd)
        s.poly([o0f, o1f, o1b, o0b], seg_col, up=sky.norm(vsub(pt(0.5 * (a0 + a1), 1.0), centre)))
        s.poly([i0f, i0b, i1b, i1f], seg_col, up=sky.norm(vsub(centre, pt(0.5 * (a0 + a1), 1.0))))
        s.poly([i0f, i1f, o1f, o0f], seg_col, up=ax)
        s.poly([i0b, o0b, o1b, i1b], seg_col, up=vscale(ax, -1.0))
    # Spokes connecting hub to rim.
    spoke_w = max(0.42, rim_w * 0.5)
    spoke_d = max(0.42, rim_d * 0.58)
    for i in range(spokes):
        a = start_angle + TAU * (i + 0.5) / spokes
        beam(s, centre, pt(a, radius - rim_w * 0.75), spoke_w, spoke_d, iron_col, caps=False)
    # Central hub drum.
    hub_r = max(1.35, radius * 0.16)
    tube(s, vadd(centre, ax, -rim_d * 0.72), vadd(centre, ax, rim_d * 0.72), hub_r, 8, hub_col)
    return view


def build_headframe():
    base, exempt, mid, far = View("landmark_headframe"), View("cradle"), View("landmark_headframe_mid"), View("landmark_headframe_far")
    colm = sky.Surf("landmark_headframe-col-col")
    st = base["steel"]
    iron = col("iron")
    for i in range(4):
        a, b = pit_leg(i, PIT_FOOT_Y), pit_leg(i, PIT_DECK_Y)
        lattice(st, a, b, 1.4, 0.9, 16, iron)
        c0, c1 = pit_leg(i, PIT_FOOT_Y), pit_leg(i, PIT_DECK_Y)
        beam(colm, c0, c1, 2.8, 2.8, iron)
    pit_footings(base["poured"], colm)
    pit_footings(mid["poured"], sky.Surf("unused"))
    levels = [-2.0, 14.0, 30.0, 46.0, 62.0, 78.0, 94.0, PIT_DECK_Y - 0.5]
    for k in range(len(levels) - 1):
        y0, y1 = levels[k], levels[k + 1]
        for i in range(4):
            j = (i + 1) % 4
            beam(st, pit_leg(i, y0), pit_leg(j, y1), 0.45, 0.45, col("iron_hi"), caps=False)
            beam(st, pit_leg(j, y0), pit_leg(i, y1), 0.45, 0.45, col("iron_hi"), caps=False)
            beam(st, pit_leg(i, y1), pit_leg(j, y1), 0.6, 0.6, iron)
    for (f, t) in pit_back():
        lattice(st, f, t, 1.5, 1.0, 15, iron)
        beam(colm, f, t, 3.0, 3.0, iron)
        for y in (40.0, 76.0):
            tt = (y - f[1]) / (t[1] - f[1])
            pb = vlerp(f, t, tt)
            near = min(range(4), key=lambda i: vlen(vsub(pit_leg(i, y), pb)))
            beam(st, pb, pit_leg(near, y), 0.5, 0.5, col("iron_hi"), caps=False)
    (fa, ta), (fb, tb) = pit_back()
    for y in (20.0, 52.0, 84.0):
        pa = vlerp(fa, ta, (y - fa[1]) / (ta[1] - fa[1]))
        pb = vlerp(fb, tb, (y - fb[1]) / (tb[1] - fb[1]))
        beam(st, pa, pb, 0.5, 0.5, col("iron_hi"), caps=False)
    dy0, dy1 = PIT_DECK_Y, PIT_DECK_Y + 1.5
    for lo, hi in (((-8.0, -7.0), (-2.0, 7.0)), ((2.0, -7.0), (8.0, 7.0)), ((-2.0, -7.0), (2.0, -2.0)), ((-2.0, 2.0), (2.0, 7.0))):
        box(st, (lo[0], dy0, lo[1]), (hi[0], dy1, hi[1]), col("iron_hi"))
    box(colm, (-8.0, dy0, -7.0), (8.0, dy1, 7.0), iron)
    axle_a = vadd((0.0, PIT_WHEEL_Y, 0.0), PIT_PERP, -5.4)
    axle_b = vadd((0.0, PIT_WHEEL_Y, 0.0), PIT_PERP, 5.4)
    tube(st, axle_a, axle_b, 0.45, 8, col("iron_hi"))
    # Bare steel where the rope has worn the rim. Not cream: that says "hit here" (docs/DESIGN.md).
    worn = (0.36, 0.37, 0.38)
    sheave_nodes = []
    for s, nm in ((-1, "sheave_l"), (1, "sheave_r")):
        c = vadd((0.0, PIT_WHEEL_Y, 0.0), PIT_PERP, s * 3.5)
        sheave_nodes.append((_build_sheave_wheel(nm, c, PIT_PERP, PIT_WHEEL_R, 0.85, 0.80, 8, 27, iron, col("copper"), worn), c))
        for k in (-1, 1):
            # Foot stays outboard on the bearing plane (s * 4.9) so wheel clears A-frame at every rotation angle.
            foot = vadd(vadd((c[0], dy1, c[2]), PIT_PERP, s * 1.4), PIT_ROPE, k * 3.2)
            beam(st, foot, vadd((c[0], PIT_WHEEL_Y - 0.6, c[2]), PIT_PERP, s * 1.4), 0.6, 0.6, iron)
        blk = vadd((0.0, PIT_WHEEL_Y, 0.0), PIT_PERP, s * 5.0)
        box(st, (blk[0] - 0.7, PIT_WHEEL_Y - 0.9, blk[2] - 0.7), (blk[0] + 0.7, PIT_WHEEL_Y + 0.9, blk[2] + 0.7), col("copper"))
        a = vadd(vadd(c, PIT_ROPE, PIT_WHEEL_R - 0.3), UP, 0.0)
        hoist = vadd(vadd((75.0, 14.0, 40.0), PIT_ROPE, -12.0), PIT_PERP, s * 3.5)
        tube(st, a, hoist, 0.22, 4, col("cable"))
    for lo, hi in (((-8.5, -8.5), (8.5, -6.5)), ((-8.5, 6.5), (8.5, 8.5)), ((-8.5, -6.5), (-6.5, 6.5)), ((6.5, -6.5), (8.5, 6.5))):
        box(st, (lo[0], -9.78, lo[1]), (hi[0], -9.7, hi[1]), col("iron_hi"))
    for sx in (-1, 1):
        root = pit_leg(0 if sx > 0 else 1, 39.2)
        beam(st, (sx * 8.4, 39.2, root[2]), (sx * 8.4, 39.2, 27.5), 0.6, 1.0, iron)
        beam(st, root, (sx * 8.4, 39.2, root[2]), 0.6, 1.0, iron)
        beam(st, pit_leg(0 if sx > 0 else 1, 18.0), (sx * 8.4, 38.7, 22.0), 0.5, 0.5, col("iron_hi"))
    for z in (12.0, 20.0, 27.0):
        beam(st, (-8.4, 38.9, z), (8.4, 38.9, z), 0.4, 0.5, col("iron_hi"), caps=False)
    (dx0, dyb, dz0), (dx1, dyt, dz1) = PIT_DECK_BOX
    box(st, (dx0, dyt - 0.4, dz0), (dx1, dyt, dz1), col("steel"))
    for sx in (-1, 1):
        box(st, (min(sx * 7.7, sx * 8.0), 39.7, dz0), (max(sx * 7.7, sx * 8.0), dyt - 0.4, dz1), iron)
        for z in (4.0, 9.0, 15.0, 21.0, 26.0):
            box(st, (min(sx * 7.7, sx * 8.7), 39.7, z - 0.3), (max(sx * 7.7, sx * 8.7), 40.0, z + 0.3), col("iron_hi"))
    for z in (dz0 + 0.2, 7.0, 11.0, 15.0, 19.0, 23.0, dz1 - 0.2):
        box(st, (-7.7, dyb + 0.2, z - 0.2), (7.7, dyt - 0.4, z + 0.2), col("iron_hi"))
    box(colm, (dx0, dyb, dz0), (dx1, dyt, dz1), iron)
    hc, hax, haw, hhl, hhw, hroof = pit_house()
    d0, d1, hq, floor = PIT_SLOT
    build_pit_hoist_house(base, mid, far, colm)

    ms = mid["steel"]
    for i in range(4):
        beam(ms, pit_leg(i, PIT_FOOT_Y), pit_leg(i, PIT_DECK_Y), 2.4, 2.4, iron)
    for k in range(len(levels) - 1):
        for i in range(4):
            j = (i + 1) % 4
            beam(ms, pit_leg(i, levels[k]), pit_leg(j, levels[k + 1]), 0.6, 0.6, col("iron_hi"), caps=False)
            beam(ms, pit_leg(j, levels[k]), pit_leg(i, levels[k + 1]), 0.6, 0.6, col("iron_hi"), caps=False)
    for (f, t) in pit_back():
        beam(ms, f, t, 2.6, 2.6, iron)
    box(ms, (-8.0, dy0, -7.0), (8.0, dy1, 7.0), col("iron_hi"))
    mid_nodes = []
    for s, nm in ((-1, "sheave_l"), (1, "sheave_r")):
        c = vadd((0.0, PIT_WHEEL_Y, 0.0), PIT_PERP, s * 3.5)
        mid_nodes.append((_build_sheave_wheel(nm, c, PIT_PERP, PIT_WHEEL_R, 0.85, 0.80, 8, 18, iron, iron, worn), c))
        hoist = vadd(vadd((75.0, 14.0, 40.0), PIT_ROPE, -12.0), PIT_PERP, s * 3.5)
        tube(ms, vadd(c, PIT_ROPE, PIT_WHEEL_R - 0.3), hoist, 0.3, 3, col("cable"))
    box(ms, PIT_DECK_BOX[0], PIT_DECK_BOX[1], col("steel"))

    fs = far["steel"]
    for i in range(4):
        beam(fs, pit_leg(i, PIT_FOOT_Y), pit_leg(i, PIT_DECK_Y), 2.6, 2.6, iron)
    for (f, t) in pit_back():
        beam(fs, f, t, 2.8, 2.8, iron)
    for y in (30.0, 62.0, 94.0):
        for i in range(4):
            beam(fs, pit_leg(i, y), pit_leg((i + 1) % 4, y), 0.8, 0.8, iron, caps=False)
    box(fs, (-8.0, dy0, -7.0), (8.0, dy1, 7.0), iron)
    far_nodes = []
    # The coarser views keep the axle and its legs: without them the wheels float above the deck.
    for surf in (ms, fs):
        tube(surf, axle_a, axle_b, 0.55, 6, col("iron_hi"))
        for s in (-1, 1):
            for k in (-1, 1):
                foot = vadd(vadd((0.0, dy1, 0.0), PIT_PERP, s * 4.9), PIT_ROPE, k * 3.2)
                beam(surf, foot, vadd((0.0, PIT_WHEEL_Y - 0.6, 0.0), PIT_PERP, s * 4.9), 0.7, 0.7, iron)
    for s, nm in ((-1, "sheave_l"), (1, "sheave_r")):
        c = vadd((0.0, PIT_WHEEL_Y, 0.0), PIT_PERP, s * 3.5)
        far_nodes.append((_build_sheave_wheel(nm, c, PIT_PERP, PIT_WHEEL_R, 1.05, 0.90, 8, 18, iron, iron, worn), c))

    s1, s2 = sky.Surf("landmark_headframe_detail1"), sky.Surf("landmark_headframe_detail2")
    for k in range(len(levels)):
        for i in range(4):
            p = pit_leg(i, levels[k])
            box(s1, (p[0] - 1.9, p[1] - 0.9, p[2] - 1.9), (p[0] + 1.9, p[1] + 0.9, p[2] + 1.9), col("iron_hi"))
    for side in (-0.5, 0.5):
        a, b = pit_leg(3, PIT_FOOT_Y + 2.0), pit_leg(3, PIT_DECK_Y)
        off = (2.0, 0.0, side - 1.6)
        beam(s1, vadd(a, off), vadd(b, off), 0.1, 0.1, col("iron_hi"), caps=False)
    for k in range(0, 112, 3):
        y = PIT_FOOT_Y + 2.0 + k
        p = pit_leg(3, y)
        beam(s1, vadd(p, (2.0, 0.0, -2.1)), vadd(p, (2.0, 0.0, -1.1)), 0.06, 0.06, col("iron_hi"), caps=False)
    for x0, x1, z in ((-8.0, 8.0, 7.0), (-8.0, 8.0, -7.0)):
        beam(s1, (x0, dy1 + 1.1, z), (x1, dy1 + 1.1, z), 0.08, 0.08, col("iron_hi"), caps=False)
        for k in range(9):
            x = x0 + 2.0 * k
            beam(s1, (x, dy1, z), (x, dy1 + 1.1, z), 0.06, 0.06, col("iron_hi"), caps=False)
    # Hoist house framing, brick pilasters, and corrugated ribs live directly in base now.
    for k in range(len(levels)):
        for i in range(4):
            p = pit_leg(i, levels[k])
            for m in range(3):
                q = vadd(p, (-1.0 + m, 0.95, 2.0 if p[2] > 0 else -2.0))
                box(s2, vsub(q, (0.09, 0.09, 0.09)), vadd(q, (0.09, 0.09, 0.09)), col("copper_dk"))
    for sx in (-1, 1):
        for k in range(12):
            q = (sx * 8.05, 40.8, 4.0 + 2.0 * k)
            box(s2, vsub(q, (0.07, 0.07, 0.07)), vadd(q, (0.07, 0.07, 0.07)), col("copper_dk"))
    empties = {"sight_top": (0.0, 120.0, 0.0), "beam_root": (0.0, 120.0, 0.0),
               "warden_anchor": (0.0, 4.0, 0.0), "hoist_high": (0.0, 34.0, 0.0), "sheave_rope": (0.0, 110.0, 0.0)}
    return {"base": base, "exempt": exempt, "col": colm, "nodes": sheave_nodes, "mid_nodes": mid_nodes, "far_nodes": far_nodes,
            # headframe_rig.gd turns a wheel about the thinnest side of its own box, so that side must be its axle.
            "yaws": dict.fromkeys(("sheave_l", "sheave_r"), math.atan2(PIT_PERP[0], PIT_PERP[2])),
            "empties": empties, "mid": mid, "far": far, "shells": (s1, s2), "shell_slot": "steel", "clear": CLEAR}


SINK_FLOOR = -100.0
SINK_RING = (46.0, 61.0)
SINK_LANE_TOP = -92.0
SINK_POOL = (40.0, -120.0, -100.0)
SINK_ANCHOR = (0.0, -99.0, 38.0)
LAMP_R = 44.2
SINK_HEAD_X = 100.0
SINK_WASH = (math.radians(142.0), math.radians(183.0))


def sink_in_wash(a):
    return SINK_WASH[0] <= a % TAU <= SINK_WASH[1]
SINK_ALCOVE = [(0.0, 66.0), (12.0, 66.0), (15.0, 65.0), (18.0, 64.0), (21.0, 63.0), (24.0, 62.0), (27.0, 61.0),
               (30.0, 60.0), (33.0, 59.0), (36.0, 58.0), (39.0, 55.0), (42.0, 54.0), (45.0, 49.0), (46.5, 48.0)]


def sink_wall_x(y):
    return 124.0 + 0.02 * (y - SINK_FLOOR)


def sink_wall_z(y, x=None):
    """The south wall at height y: the plane z 48, or the alcove's floor line where x falls inside it."""
    z = 48.0
    ax = abs(x) if x is not None else 99.0
    for (xa, za), (xb, zb) in zip(SINK_ALCOVE, SINK_ALCOVE[1:]):
        if xa <= ax <= xb:
            z = max(z, za + (zb - za) * (ax - xa) / (xb - xa))
    return z + 0.02 * (y - SINK_FLOOR)


def sink_south_xs(step):
    """Column breaks along the south wall: the planes in about step-metre columns, the alcove at its sampled knots."""
    edge = sink_wall_x(-97.0) - 0.4
    n = max(1, round((edge - SINK_ALCOVE[-1][0]) / step))
    plane = [SINK_ALCOVE[-1][0] + (edge - SINK_ALCOVE[-1][0]) * i / n for i in range(n + 1)]
    knots = [x for x, _ in SINK_ALCOVE][::1 if step <= 12.0 else 2]
    if knots[-1] != SINK_ALCOVE[-1][0]:
        knots.append(SINK_ALCOVE[-1][0])
    half = sorted(set(knots[1:] + plane))
    return [-x for x in reversed(half)] + [0.0] + half


def sink_south_normal(xa, xb):
    """The horizontal normal into the hole of the south wall between xa and xb."""
    dz = sink_wall_z(SINK_FLOOR, xb) - sink_wall_z(SINK_FLOOR, xa)
    return sky.norm((dz, 0.0, -(xb - xa)))


STRATA_SINK = [("basalt_dk", 4.0), ("basalt", 6.0), ("lime_dk", 3.0), ("lime", 9.0), ("ochre", 2.5), ("lime", 7.0),
               ("lime_dk", 4.0), ("lime", 11.0), ("mangan", 1.5), ("lime", 8.0), ("lime_dk", 5.0), ("lime", 10.0),
               ("ochre", 3.0), ("lime", 12.0), ("lime_dk", 14.0)]


def sink_band(y):
    d = -y
    acc = 0.0
    for name, th in STRATA_SINK:
        acc += th
        if d < acc:
            return name
    return STRATA_SINK[-1][0]


def sink_walls(s, cols, rows, inset, color_fn, y_top=-3.0, y_bot=-97.0):
    """Covers the three wall planes with a grid of cards; color_fn(wall, i, j, y_mid) paints them."""
    walls = []
    rings = {name: sink_section(name, inset, 16, SINK_TUBE_FREE) for name in "EW"}
    for sx in (-1, 1):
        z0, z1 = -100.0, sink_wall_z(y_bot) - 0.4
        walls.append((("E" if sx > 0 else "W"), lambda a, y, sx=sx: (sx * (sink_wall_x(y) - inset), y, a), z0, z1, (-sx, 0.0, 0.0)))
    for name, at, a0, a1, normal in walls:
        n_cols = max(4, int(cols * 0.6))
        for i in range(n_cols):
            for j in range(rows):
                aa, ab = a0 + (a1 - a0) * i / n_cols, a0 + (a1 - a0) * (i + 1) / n_cols
                ya, yb = y_bot + (y_top - y_bot) * j / rows, y_bot + (y_top - y_bot) * (j + 1) / rows
                c = color_fn(name, i, j, (ya + yb) / 2)
                for piece in sink_around([(aa, ya), (ab, ya), (ab, yb), (aa, yb)], rings[name]):
                    s.poly([at(a, y) for a, y in piece], c, up=normal)
    xs = sink_south_xs(2.0 * sink_wall_x(y_bot) / cols)
    at = lambda a, y: (a, y, sink_wall_z(y, a) - inset)
    for i, (aa, ab) in enumerate(zip(xs, xs[1:])):
        normal = sink_south_normal(aa, ab)
        for j in range(rows):
            ya, yb = y_bot + (y_top - y_bot) * j / rows, y_bot + (y_top - y_bot) * (j + 1) / rows
            c = color_fn("S", i, j, (ya + yb) / 2)
            card(s, [at(aa, ya), at(ab, ya), at(ab, yb), at(aa, yb)], c, normal)


def sink_alcove_rim(s, step, color_fn):
    """Coping slabs on the plateau round the alcove's rim (top 0.08 m over grade, no collider), step metres apart."""
    xs = [x for x in sink_south_xs(step) if abs(x) <= SINK_ALCOVE[-1][0]]
    for k, (xa, xb) in enumerate(zip(xs, xs[1:])):
        n = sink_south_normal(xa, xb)
        za, zb = sink_wall_z(0.0, xa) + 0.1, sink_wall_z(0.0, xb) + 0.1
        w = 2.4 + 1.6 * rnd(k, 24)
        slab(s, [(xa, za), (xb, zb), (xb - n[0] * w, zb - n[2] * w), (xa - n[0] * w, za - n[2] * w)], -0.6, 0.08, color_fn(k))


# The hole's wall is layered lava rock: thick flows broken into blocks, each face broken and turned its own way,
# some flows standing as columns, with thin rubbly beds lying back between them. It is built unpolished, so
# the edges stay sharp. All of it stands just before the three wall planes; the floor shader draws the height
# map's steps back behind them (assets/park/sinkhole_hole.gdshaderinc holds the same planes).
# The ball rides past the foot of the wall: below SINK_RIDE_M no rock stands more than SINK_PROUD before the
# solid ground, which is the height map's.
SINK_RIDE_M = 8.0
SINK_FULL_M = 17.0  # from this height over the floor the blocks stand out as far as they will
SINK_NEST = (19.0, -84.0)  # half width and top of the alcove's cell nest, which the rock must not cover
SINK_RIM_Y = -0.6
SINK_PROUD = 0.3
# South wall, |x| ranges where the height map's 1 m steps stand behind the slanted plane: how far behind.
SINK_SOLID = ((11.0, 42.0, 0.67), (42.0, 46.5, 1.34))
SINK_DEEP = -1.35  # the backing and the backs of the blocks, behind the deepest of them
# Where the park hangs its own timber on a wall, the rock lies flat behind it: (wall, run from, to, height from, to,
# furthest before the plane). The east wall's bore and timber portals stand 0.4 m out.
SINK_KEEP = (("E", -93.0, 21.0, -19.0, -12.0, 0.05),)
# Cold greys: the park's low warm light browns them.
SINK_ROCK = ("34353a", "3f4044", "4b4a4a", "57534f", "45423f")
SINK_CINDER = ("47403b", "51433a", "423d3c", "564238")
SINK_COLUMNS = (6, 20, 34)  # the flows that stand as columns, counted from the floor


def sink_sides():
    """The three walls: name, the block widths, the rubble width, the run along it and a place for (run, y, depth)."""
    out = []
    for sx in (-1, 1):
        out.append(("E" if sx > 0 else "W", (28.0, 44.0), 32.0, -100.0, sink_wall_z(SINK_FLOOR),
                    lambda a, y, d, sx=sx: (sx * (sink_wall_x(y) - d), y, a), lambda a, sx=sx: (-sx, 0.0, 0.0)))
    edge = sink_wall_x(SINK_FLOOR)

    def south(a, y, d):
        return (a, y, sink_wall_z(y, a) - d)

    def south_normal(a):
        return sink_south_normal(a - 0.5, a + 0.5)

    out.append(("S", (10.0, 22.0), 16.0, -edge, edge, south, south_normal))
    return out


def sink_near(name, ua, ub):
    """The furthest before the plane that rock may stand at the foot of the wall, over the run ua to ub."""
    back = 0.0
    if name == "S":
        for x0, x1, behind in SINK_SOLID:
            for lo, hi in ((x0, x1), (-x1, -x0)):
                if ub > lo and ua < hi:
                    back = max(back, behind)
    return SINK_PROUD - back


def sink_cap(name, ua, ub, y0, y1):
    """The furthest before the plane that rock may stand there for the park's timber on the wall."""
    cap = min([cap for wall, a, b, lo, hi, cap in SINK_KEEP if wall == name and ub > a and ua < b and y1 > lo and y0 < hi],
              default=99.0)
    return cap


def sink_cuts(a0, a1, lo, hi, seed):
    cuts = [a0]
    k = 0
    while cuts[-1] < a1 - hi:
        cuts.append(cuts[-1] + lo + (hi - lo) * rnd(seed, k, 1))
        k += 1
    cuts.append(a1)
    return cuts


def sink_beds():
    """(low, high, is a flow, nr) from the floor to the rim."""
    out = []
    y, k = SINK_FLOOR, 0
    while y < SINK_RIM_Y - 0.1:
        flow = k % 2 == 0
        thick = 1.6 + 1.4 * rnd(k, 90) if flow else 0.5 + 0.8 * rnd(k, 91) ** 2
        top = min(SINK_RIM_Y, y + thick)
        out.append((y, top, flow, k))
        y, k = top, k + 1
    return out


# A return tube of the map (its row in park_sinkhole.json has return_m) runs out through the west wall near the floor
# and comes back higher up. The wall is open just there: rock, backing and solid body end at the tube's own outline.
# Without such a row the wall is whole. Course in src/world/water_tube.gd is the same sum.
SINK_TUBE_EASE = 24.0
SINK_TUBE_MESH = (40, 1.5)  # SIDES and STEP_M of its picture
SINK_TUBE_FREE = 0.15  # the body stays this far off the bore
SINK_TUBE_ROCK = 0.42  # the drawn rock: its broken ends run straight from front to back while the tube bends
SINK_TUBE_TIGHT = 0.05  # and the dark face behind the rock, which closes the last slit
SINK_NICHE_END = -56.0  # from here on the solid ground stands behind the east wall
SINK_BODY = 0.15  # the walls' solid body stands this far before the plane, in the middle of the foot's rock


def sink_tubes():
    """The return tubes of the map as functions of s: (length, middle, along, side, up, half width, half height) in the landmark's frame."""
    rows = json.loads((SKETCH / "src/world/park/park_sinkhole.json").read_text())["contraption_rows"]
    out = []
    for row in rows:
        if row["kind"] != "water_tube" or not row.get("return_m"):
            continue
        turn = row["turn_m"] + SINK_TUBE_EASE
        rate = TAU * row["turns"] / row["turn_m"]
        straight = row["lead_m"] + turn + row["tail_m"]
        r, back = row["bend_r"], row["return_m"]
        assert row["yaw_deg"] == 0 and (180.0 / row["rise_deg"]) % 1 == 0, (row["id"], "only an elbow straight up")
        total = straight + r * math.pi + back
        h = math.radians(row["heading_deg"])
        fwd, side = (math.sin(h), 0.0, math.cos(h)), (math.cos(h), 0.0, -math.sin(h))
        start = FRAMES["landmark_sinkhole"].local(*row["from"])

        def at(s, row=row, turn=turn, rate=rate, straight=straight, r=r, back=back, total=total, fwd=fwd, side=side, start=start):
            q = min(max(s - row["lead_m"], 0.0), turn)
            left = turn - q
            ease = SINK_TUBE_EASE
            twist = (rate * q * q / (2 * ease) if q < ease else rate * (q - ease / 2) if left > ease else
                     rate * (turn - ease) - rate * left * left / (2 * ease))
            a = min(max(s - straight, 0.0) / r, math.pi)
            run, rise = min(s, straight) + r * math.sin(a), r * (1.0 - math.cos(a))
            run -= max(0.0, s - (total - back))
            middle = vadd(vadd(start, fwd, run), UP, rise)
            up = vadd(vscale(fwd, -math.sin(a)), UP, math.cos(a))
            across = vadd(vscale(side, math.cos(twist)), up, math.sin(twist))
            tall = vadd(vscale(side, -math.sin(twist)), up, math.cos(twist))
            k = min(max((s - total + row["lip"][2]) / row["lip"][2], 0.0), 1.0)
            k = k * k * (3.0 - 2.0 * k)
            return middle, across, tall, row["bore"][0] + (row["lip"][0] - row["bore"][0]) * k, row["bore"][1] + (row["lip"][1] - row["bore"][1]) * k

        out.append((total, at))
    return out


def sink_section(name, depth, count, grow):
    """The convex outlines [(run, height)] of the tubes where they cut the east or west wall `depth` before its plane,
    from the floor up. Their sides touch the tube, their corners stand off it."""
    sx = 1.0 if name == "E" else -1.0
    out = []
    for total, at in sink_tubes():
        sides_n, step = SINK_TUBE_MESH
        steps = math.ceil(total / step)
        parts, last, before = [], None, None
        for i in range(steps + 1):
            m, across, tall, hw, hh = at(total * i / steps)
            ring = [vadd(vadd(m, across, math.sin(TAU * j / sides_n) * (hw + grow)), tall, -math.cos(TAU * j / sides_n) * (hh + grow)) for j in range(sides_n)]
            past = [sx * p[0] - (sink_wall_x(p[1]) - depth) for p in ring]
            found = []
            # Every edge of the tube's picture: round it, along it and across each face.
            pairs = [(past[j - 1], ring[j - 1], past[j], ring[j]) for j in range(sides_n)]
            if before:
                pairs += [(before[0][k], before[1][k], past[j], ring[j]) for j in range(sides_n) for k in (j, j - 1)]
            before = (past, ring)
            for a, p, b, q in pairs:
                if (a > 0) != (b > 0):
                    hit = vlerp(p, q, a / (a - b))
                    if -101.0 < hit[2] < 48.0:  # north of the walls another tube grazes their plane
                        found.append((hit[2], hit[1]))
            if found:
                if last is None or i > last + 1:
                    parts.append([])
                parts[-1] += found
                last = i
        for points in parts:
            sides = []
            for j in range(count):
                n = (math.sin(TAU * j / count), -math.cos(TAU * j / count))
                sides.append((n, max(n[0] * z + n[1] * y for z, y in points)))
            ring = []
            for (n, k), (m, l) in zip(sides, sides[1:] + sides[:1]):
                turn = n[0] * m[1] - n[1] * m[0]
                ring.append(((k * m[1] - l * n[1]) / turn, (l * n[0] - k * m[0]) / turn))
            if max(z for z, _ in ring) - min(z for z, _ in ring) < 0.2:
                continue
            assert min(z for z, _ in ring) > -98.0 and max(z for z, _ in ring) < 46.0, (name, ring, "a tube cuts the wall's end")
            out.append(ring)
    return sorted(out, key=lambda ring: min(y for _, y in ring))


def sink_beside(ring, y):
    """The run from where to where the outline is open at height y. Over or under it: the point of its tip."""
    runs = []
    for (za, ya), (zb, yb) in zip(ring, ring[1:] + ring[:1]):
        if (ya <= y) != (yb <= y):
            runs.append(za + (zb - za) * (y - ya) / (yb - ya))
    if runs:
        return min(runs), max(runs)
    tip = min(ring, key=lambda p: abs(p[1] - y))[0]
    return tip, tip


def sink_joint(rings, y0, y1, side):
    """A straight joint from height y0 to y1 beside the opening: side -1 before it, 1 past it. Its run at both ends."""
    a, b = (side * max(side * sink_beside(ring, y)[0 if side < 0 else 1] for ring in rings) for y in (y0, y1))
    off = 0.0
    for z, y in (p for ring in rings for p in ring):
        if y0 < y < y1:
            off = max(off, side * (z - (a + (b - a) * (y - y0) / (y1 - y0))))
    return a + side * off, b + side * off


def sink_round(ring):
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1]))
    return ring if area > 0 else ring[::-1]


def sink_around(poly, rings):
    """The convex pieces of a convex outline [(run, height)] that lie outside the openings."""
    pieces = [poly]
    for ring in rings:
        ring = sink_round(ring)
        rest = []
        for piece in pieces:
            inner = piece
            cut = []
            for (za, ya), (zb, yb) in zip(ring, ring[1:] + ring[:1]):
                n = (yb - ya, za - zb)
                k = n[0] * za + n[1] * ya
                outer = clip(inner, (-n[0], -n[1]), -k)
                inner = clip(inner, n, k)
                if len(outer) > 2:
                    cut.append(outer)
                if len(inner) < 3:
                    break
            rest += cut if len(inner) > 2 else [piece]
        pieces = rest
    return pieces


def sink_plate(s_poly, a0, a1, y0, y1, rings):
    """One flat rectangle of the west wall with its openings: each opening in a frame of its own, few long triangles."""
    level = y0
    for ring in map(sink_round, rings):
        za, zb = min(z for z, _ in ring), max(z for z, _ in ring)
        ya, yb = min(y for _, y in ring), max(y for _, y in ring)
        lo, hi = max(y0, ya - 0.05), min(y1, yb + 0.05)
        if ya < y0 + 0.05:  # it reaches down to the plate's edge
            for piece in sink_around([(a0, y0), (a1, y0), (a1, hi), (a0, hi)], [ring]):
                s_poly(piece)
            level = hi
            continue
        if lo > level:
            s_poly([(a0, level), (a1, level), (a1, lo), (a0, lo)])
        corners = [(a0, lo), (a1, lo), (a1, hi), (a0, hi)]
        middle = ((za + zb) / 2, (ya + yb) / 2)

        def quarter(p):
            return (0 if p[0] < middle[0] else 1) if p[1] < middle[1] else (2 if p[0] >= middle[0] else 3)

        for p, q in zip(ring, ring[1:] + ring[:1]):
            cp, cq = quarter(p), quarter(q)
            s_poly([corners[cp], q, p])
            if cp != cq:
                s_poly([corners[cp], corners[cq], q])
        level = hi
    s_poly([(a0, level), (a1, level), (a1, y1), (a0, y1)])


# The park's rock stands over the foot of the west wall's north end: run up to there and height up to there are inside it.
SINK_BURIED = (-71.0, -46.0)


def sink_buried(name, u1, y1):
    return name == "W" and u1 <= SINK_BURIED[0] and y1 <= SINK_BURIED[1]


def sink_open(name, depths, u0, u1, y0, y1):
    """The opening a piece of the wall runs into, or None: (outlines over the piece's depths, outline at the wall's
    back). The tube turns about its line, so the outline is another one at every depth."""
    if name == "S":
        return None
    keys = [k / 10.0 for k in range(math.floor(min(depths) * 10.0), math.ceil(max(depths) * 10.0) + 1, 2)]
    for at in keys + [SINK_DEEP]:
        if (name, at) not in SINK_OPENINGS:
            SINK_OPENINGS[name, at] = sink_section(name, at, 48, SINK_TUBE_ROCK)
    # A tube that only turns inside the rock opens its front but not its back.
    for front in SINK_OPENINGS[name, keys[-1]]:
        middle = [sum(c) / len(front) for c in zip(*front)]
        rings = [ring for at in keys for ring in SINK_OPENINGS[name, at] if sink_within(ring, middle, 8.0)]
        deep = [ring for ring in SINK_OPENINGS[name, SINK_DEEP] if sink_within(ring, middle, 8.0)]
        runs = [z for ring in rings for z, y in ring if y0 - 0.5 < y < y1 + 0.5]
        if runs and min(runs) < u1 and max(runs) > u0:
            return rings, deep[0] if deep else rings[0]
    return None


def sink_within(ring, point, slack):
    return all(min(q[k] for q in ring) - slack < point[k] < max(q[k] for q in ring) + slack for k in (0, 1))


SINK_OPENINGS = {}


def sink_split(s, place, edges, y, d, limits, rings, deep, colour, facing, seed):
    """A block of the wall that a tube runs through: what is left of it before and past the opening, each with a broken
    end down to the wall's back. edges (ua, va, ub, vb) and y (y00, y10, y11, y01) as in sink_rock. Says whether the
    block's own two ends are still there."""
    ua, va, ub, vb = edges
    y00, y10, y11, y01 = y
    low, high = min(y00, y10), max(y01, y11)
    far, near = limits
    kept = []
    for side in (-1, 1):
        cut, back = [], []
        for outlines, at in ((rings, cut), ([deep], back)):
            j0, j1 = sink_joint(outlines, low, high, side)
            for lo, hi, y0, y1, u in ((ua, ub, y00, y10, j0), (va, vb, y01, y11, j1)):
                # The joint runs from low to high, the block's own slanted edge meets it a little further in.
                for _ in range(3):
                    there = y0 + (y1 - y0) * min(max((u - lo) / max(0.01, hi - lo), 0.0), 1.0)
                    u = j0 + (j1 - j0) * (there - low) / max(0.01, high - low)
                at.append(min(max(u, lo), hi) if at is cut else u)
        ends = ((ua, va), cut) if side < 0 else (cut, (ub, vb))
        if max(ends[1][0] - ends[0][0], ends[1][1] - ends[0][1]) < 0.3:
            kept.append(False)
            continue
        kept.append(True)

        def corner(u, top, k):
            a, b = (va, vb) if top else (ua, ub)
            t = (u - a) / max(0.01, b - a)
            ya, yb = (y01, y11) if top else (y00, y10)
            da, db = (d[3], d[2]) if top else (d[0], d[1])
            depth = da + (db - da) * t
            if k:
                depth = min(near, max(far, depth + 0.5 * (rnd(*seed, side, top, 120) - 0.5)))
            return u, ya + (yb - ya) * t, depth

        (l0, l1), (r0, r1) = ends
        c = [corner(l0, 0, side > 0), corner(r0, 0, side < 0), corner(r1, 1, side < 0), corner(l1, 1, side > 0)]
        h0, h1 = max(0.3, c[3][1] - c[0][1]), max(0.3, c[2][1] - c[1][1])
        middle = (l0 + r0) / 2
        sink_face(s, [place(*q) for q in c], colour, facing(middle), [(0.0, h0), (0.0, h1), (h1, 0.0), (h0, 0.0)])
        b0, b1 = (l0, back[0]) if side < 0 else (back[0], r0)
        if max(c[0][1], c[1][1]) > SINK_FLOOR + 0.3:  # the underside of a block on the floor is never seen
            sink_face(s, [place(b0, c[0][1], SINK_DEEP), place(b1, c[1][1], SINK_DEEP), place(*c[1]), place(*c[0])], colour, (0.0, -1.0, 0.0))
        e0, e1 = (c[1], c[2]) if side < 0 else (c[0], c[3])
        along = vscale(vsub(place(middle + 0.5, low, 0.0), place(middle - 0.5, low, 0.0)), -side)
        sink_face(s, [place(*e0), place(back[0], e0[1], SINK_DEEP), place(back[1], e1[1], SINK_DEEP), place(*e1)], colour, along)
    return kept


def sink_heave(a, k):
    """How far the floor of bed k lies from level at run a, so no bed is ruled straight."""
    if k == 0:
        return 0.0
    return 0.9 * math.sin(a / 23.0 + k * 0.37) + 0.45 * math.sin(a / 8.3 + k * 2.3)


SINK_WHOLE = (10.0, 10.0)  # a face with no edge to tear


def sink_face(s, points, colour, up, edge=None):
    """One face of the wall's rock. edge holds, for each point, its distance in metres to the two edges the
    paint tears ragged; it goes into the mesh's UVs."""
    start, first = len(s.v), len(s.t)
    s.poly(points, colour, up=up)
    # A corner cut down to nothing leaves triangles without area: they cost budget and show nothing.
    s.t[first:] = [t for t in s.t[first:] if math.hypot(*sky.cross(vsub(s.v[t[1]], s.v[t[0]]), vsub(s.v[t[2]], s.v[t[0]]))) > 1e-4]
    for k in range(start, len(s.v)):
        j = next(j for j, p in enumerate(points) if tuple(p) == s.v[k])
        s.uv[k] = SINK_WHOLE if edge is None else edge[j]


def sink_backing(s):
    """One dark face just before each wall's plane: what shows in a bite or between two beds."""
    colour = col("2b2a2e")
    for name, widths, rubble_m, a0, a1, place, facing in sink_sides():
        runs = [a0 - 2.0, a1 + 2.0]  # past the corners, which open as the walls lean out
        if name == "S":
            runs += [sx * x for x, _z in SINK_ALCOVE for sx in (-1, 1)]
        runs = sorted(set(runs))
        if name != "S":
            sink_plate(lambda points: sink_face(s, [place(a, y, SINK_DEEP) for a, y in points], colour, facing(0.0)),
                       runs[0], runs[-1], SINK_FLOOR - 0.5, SINK_RIM_Y - 0.5, sink_section(name, SINK_DEEP, 22, SINK_TUBE_TIGHT))
            continue
        for ua, ub in zip(runs, runs[1:]):
            y0, y1 = SINK_FLOOR - 0.5, SINK_RIM_Y - 0.5
            sink_face(s, [place(ua, y0, SINK_DEEP), place(ub, y0, SINK_DEEP), place(ub, y1, SINK_DEEP), place(ua, y1, SINK_DEEP)],
                      colour, facing((ua + ub) / 2))
    # The alcove's cell nest grows out of rock: a flat face a finger behind the cells, across the straight
    # middle where the solid ground stands on the plane.
    flat = SINK_SOLID[0][0]
    y0, y1 = SINK_FLOOR - 0.5, SINK_NEST[1]
    sink_face(s, [(x, y, sink_wall_z(y, x) - 0.04) for x, y in ((-flat, y0), (flat, y0), (flat, y1), (-flat, y1))],
              col(SINK_CINDER[2]), sink_south_normal(-0.5, 0.5))


def sink_rock(s):
    sink_backing(s)
    beds = sink_beds()
    for w, (name, widths, rubble_m, a0, a1, place, facing) in enumerate(sink_sides()):
        for low, high, flow, k in beds:
            def level(a, edge, k=k, low=low, high=high):
                if edge:
                    return SINK_RIM_Y if high >= SINK_RIM_Y else high + sink_heave(a, k + 1)
                return low + sink_heave(a, k)

            if not flow:
                cuts = sink_cuts(a0, a1, 0.4 * rubble_m, 1.2 * rubble_m, 300 + 40 * w + k)
                for i, (ua, ub) in enumerate(zip(cuts, cuts[1:])):
                    depth = 0.4 + 1.1 * rnd(w, k, i, 92) ** 2  # here and there it stands out with the flows
                    colour = col(SINK_CINDER[int(rnd(w, k, i, 93) * len(SINK_CINDER)) % len(SINK_CINDER)])
                    # At the foot a dark seam behind every block. The strip reaches 1.1 m under its bed.
                    if min(level(ua, False), level(ub, False)) - 1.1 < SINK_FLOOR + SINK_RIDE_M:
                        depth, colour = sink_near(name, ua, ub) - 0.27, tuple(c * 0.85 for c in colour)
                    depth = min(depth, sink_cap(name, ua, ub, level(ua, False) - 1.1, level(ub, True) + 1.1) - 0.02)
                    # Runs in under the flows above and below, so no gap opens between them.
                    ta, tb = min(SINK_RIM_Y, level(ua, True) + 1.1), min(SINK_RIM_Y, level(ub, True) + 1.1)
                    ya, yb = level(ua, False) - 1.1, level(ub, False) - 1.1
                    if sink_buried(name, ub, max(ta, tb)):
                        continue
                    opening = sink_open(name, (depth, depth), ua, ub, min(ya, yb), max(ta, tb))
                    if opening:
                        for side in (-1, 1):
                            j0, j1 = sink_joint(opening[0], min(ya, yb), max(ta, tb), side)
                            slope = (j1 - j0) / (max(ta, tb) - min(ya, yb))
                            strip = clip([(ua, ya), (ub, yb), (ub, tb), (ua, ta)], (-side, side * slope),
                                         -side * (j0 - slope * min(ya, yb)))
                            if len(strip) > 2 and max(a for a, _ in strip) - min(a for a, _ in strip) > 0.3:
                                sink_face(s, [place(a, y, depth) for a, y in strip], colour, facing((ua + ub) / 2))
                        continue
                    sink_face(s, [place(ua, level(ua, False) - 1.1, depth), place(ub, level(ub, False) - 1.1, depth),
                                  place(ub, tb, depth), place(ua, ta, depth)], colour, facing((ua + ub) / 2))
                continue
            columns = name == "S" and k // 2 in SINK_COLUMNS
            # At the foot the wall is seen from close by: shorter blocks there.
            lo, hi = (2.4, 3.6) if columns else (widths if low >= SINK_FLOOR + SINK_RIDE_M else (8.0, 18.0))
            cuts = sink_cuts(a0, a1, lo, hi, 100 + 40 * w + k)
            lean = 0.12 * lo if columns else 0.3 * lo
            # One slanted joint between two blocks: where it meets the floor and the top of the bed.
            joints = [(u, u) if i in (0, len(cuts) - 1) else
                      (u + lean * (2.0 * rnd(w, k, i, 108) - 1.0), u + lean * (2.0 * rnd(w, k, i, 109) - 1.0))
                      for i, u in enumerate(cuts)]
            before = (0.05, 0.05)  # the right edge of the block before: depth low and high
            for i, ((ua, va), (ub, vb)) in enumerate(zip(joints, joints[1:])):
                middle = (ua + ub) / 2
                # A block's underside dips up to half a metre below its bed.
                foot = min(level(ua, False), level(ub, False)) - 0.6 < SINK_FLOOR + SINK_RIDE_M
                nest = name == "S" and abs(middle) < SINK_NEST[0] and low < SINK_NEST[1]
                base = 0.8 + 1.5 * rnd(w, k, i, 94)
                rough = 0.55
                if columns:
                    base, rough = 1.0 + 0.9 * rnd(w, k, i, 94), 0.15
                out_far = min(1.0, max(0.0, (level(middle, False) - SINK_FLOOR - SINK_RIDE_M) / (SINK_FULL_M - SINK_RIDE_M)))
                base, rough = 0.5 + (base - 0.5) * out_far, rough * out_far
                if nest:
                    base, rough = 0.1 + 0.15 * rnd(w, k, i, 95), 0.02
                # The depths a corner of this block may take.
                near = sink_near(name, min(ua, va), max(ub, vb)) if foot else 99.0
                near = min(near, sink_cap(name, min(ua, va), max(ub, vb), level(ua, False) - 0.6, level(vb, True) + 0.2))
                far = 0.1
                if near < 99.0:
                    base, rough, far = near - 0.12, 0.12, near - 0.24
                d = [min(near, max(far, base + rough * (2.0 * rnd(w, k, i, 96 + c) - 1.0))) for c in range(4)]
                if foot:  # a dark slot parts the blocks, so no course runs on as one long strip
                    ua, va, ub, vb = ua + 0.25, va + 0.25, ub - 0.25, vb - 0.25
                rags = 0.35 if foot else 1.0  # at the foot the blocks keep nearly their bed's full height
                y00, y10 = level(ua, False) + 0.9 * rags * (rnd(w, k, i, 101) - 0.5), level(ub, False) + 0.9 * rags * (rnd(w, k, i, 102) - 0.5)
                y01, y11 = level(va, True) - 0.8 * rags * rnd(w, k, i, 103), level(vb, True) - 0.8 * rags * rnd(w, k, i, 104)
                if high >= SINK_RIM_Y:
                    y01 = y11 = SINK_RIM_Y
                colour = col(SINK_ROCK[int(rnd(w, k, i, 105) * len(SINK_ROCK)) % len(SINK_ROCK)])
                if rnd(k, 106) < 0.14:
                    colour = lerp(colour, col("rust"), 0.4)
                colour = tuple(c * (0.85 + 0.35 * rnd(w, k, i, 107)) * (0.75 if foot else 1.0) for c in colour)
                out = facing(middle)
                p00, p10 = place(ua, y00, d[0]), place(ub, y10, d[1])
                p11, p01 = place(vb, y11, d[2]), place(va, y01, d[3])
                torn = high < SINK_RIM_Y  # the rim keeps its edges whole
                h0, h1 = max(0.3, y01 - y00), max(0.3, y11 - y10)
                e00, e10, e11, e01 = ((0.0, h0), (0.0, h1), (h1, 0.0), (h0, 0.0)) if torn else (SINK_WHOLE,) * 4
                lip0, lip1 = ((0.0, 10.0), (0.0, 10.0)) if torn else (SINK_WHOLE,) * 2
                back0, back1 = ((d[0] - SINK_DEEP, 10.0), (d[1] - SINK_DEEP, 10.0)) if torn else (SINK_WHOLE,) * 2
                if sink_buried(name, max(ub, vb), max(y01, y11)):
                    before = (SINK_DEEP, SINK_DEEP)
                    continue
                opening = sink_open(name, (max(far, min(d) - 0.25), min(near, max(d) + 0.25)), min(ua, va), max(ub, vb), min(y00, y10), max(y01, y11))
                if opening:
                    first, last = sink_split(s, place, (ua, va, ub, vb), (y00, y10, y11, y01), d, (far, near), *opening, colour, facing, (w, k, i))
                    along = vsub(place(ua + 0.5, y00, 0.0), place(ua - 0.5, y00, 0.0))
                    if last and foot:
                        sink_face(s, [p10, place(ub, y10, SINK_DEEP), place(vb, y11, SINK_DEEP), p11], colour, along)
                    if first:
                        behind = (SINK_DEEP, SINK_DEEP) if foot else before
                        turn = -1.0 if d[0] + d[3] >= behind[0] + behind[1] else 1.0
                        sink_face(s, [place(ua, y00, behind[0]), p00, p01, place(va, y01, behind[1])], colour, vscale(along, turn))
                    before = (d[1], d[2]) if last and not foot else (SINK_DEEP, SINK_DEEP)
                    continue
                under = [place(ua, y00, SINK_DEEP), place(ub, y10, SINK_DEEP)]
                if columns:
                    sink_face(s, [p00, p10, p11, p01], colour, out, [e00, e10, e11, e01])
                    sink_face(s, under + [p10, p00], colour, (0.0, -1.0, 0.0), [back0, back1, lip1, lip0])
                else:
                    # A broken face: a ridge or a hollow part way along turns its two halves apart.
                    t = 0.3 + 0.4 * rnd(w, k, i, 110)
                    push = 0.0 if nest else (rnd(w, k, i, 111) - 0.45) * (0.3 if foot else 1.4 * out_far)
                    dip = 0.0 if nest else 1.3 * rags * (rnd(w, k, i, 112) - 0.5)
                    bottom = y00 + t * (y10 - y00) + dip
                    top = y01 + t * (y11 - y01) - (0.0 if high >= SINK_RIM_Y else 0.6 * dip)
                    bottom = min(bottom, top - 0.8)
                    m0 = place(ua + t * (ub - ua), bottom, min(near, max(far, d[0] + t * (d[1] - d[0]) + push)))
                    m1 = place(va + t * (vb - va), top, min(near, max(far, d[3] + t * (d[2] - d[3]) + push * 0.6)))
                    hm = top - bottom
                    em0, em1 = ((0.0, hm), (hm, 0.0)) if torn else (SINK_WHOLE,) * 2
                    sink_face(s, [p00, m0, m1, p01], colour, out, [e00, em0, em1, e01])
                    sink_face(s, [m0, p10, p11, m1], colour, out, [em0, e10, e11, em1])
                    sink_face(s, under + [p10, m0, p00], colour, (0.0, -1.0, 0.0), [back0, back1, lip1, lip0, lip0])
                along = vsub(place(ua + 0.5, y00, 0.0), place(ua - 0.5, y00, 0.0))
                if foot:  # both ends of a block with a slot beside it
                    before = (SINK_DEEP, SINK_DEEP)
                    sink_face(s, [p10, place(ub, y10, SINK_DEEP), place(vb, y11, SINK_DEEP), p11], colour, along)
                # The step to the block before, seen from the side that lies further back.
                if d[0] + d[3] >= before[0] + before[1]:
                    along = vscale(along, -1.0)
                sink_face(s, [place(ua, y00, before[0]), p00, p01, place(va, y01, before[1])], colour, along)
                before = (d[1], d[2])


def sink_agree(s):
    """Wind the two triangles of every shared edge alike. The paint draws both sides, so nothing shows it."""
    at = [tuple(round(c, 4) for c in v) for v in s.v]

    def edges(t):
        return [(at[t[i]], at[t[(i + 1) % 3]]) for i in range(3)]

    shared = {}
    for f, t in enumerate(s.t):
        for a, b in edges(t):
            shared.setdefault(frozenset((a, b)), []).append(f)
    seen = [False] * len(s.t)
    for start in range(len(s.t)):
        if seen[start]:
            continue
        seen[start] = True
        todo = [start]
        while todo:
            f = todo.pop()
            for a, b in edges(s.t[f]):
                pair = shared[frozenset((a, b))]
                if len(pair) != 2:
                    continue
                g = pair[0] + pair[1] - f
                if seen[g]:
                    continue
                if (a, b) in edges(s.t[g]):  # it runs along the edge the same way: turn it over
                    s.t[g] = (s.t[g][0], s.t[g][2], s.t[g][1])
                seen[g] = True
                todo.append(g)


def sink_rim_rocks(s):
    """Broken blocks over the rim: they hide the height map's lip and leave no ruled edge against the sky."""
    for w, (name, widths, rubble_m, a0, a1, place, facing) in enumerate(sink_sides()):
        cuts = sink_cuts(a0, a1, 6.0, 12.0, 500 + w)
        faces = [(0.8 + 1.4 * rnd(w, i, 110), 0.8 + 1.4 * rnd(w, i, 111), SINK_RIM_Y - 0.3 - 1.3 * rnd(w, i, 113),
                  SINK_RIM_Y - 0.3 - 1.3 * rnd(w, i, 114)) for i in range(len(cuts) - 1)]
        for i, (ua, ub) in enumerate(zip(cuts, cuts[1:])):
            d0, d1 = 0.8 + 1.4 * rnd(w, i, 110), 0.8 + 1.4 * rnd(w, i, 111)
            back = -1.6 - 1.4 * rnd(w, i, 112)
            y0, y1 = SINK_RIM_Y - 0.3 - 1.3 * rnd(w, i, 113), SINK_RIM_Y - 0.3 - 1.3 * rnd(w, i, 114)
            top = 0.1
            colour = tuple(c * (0.85 + 0.35 * rnd(w, i, 115)) for c in col("basalt"))
            out = facing((ua + ub) / 2)
            a, b = ua - 0.25, ub + 0.25  # they overlap, so no nick of sky shows between two
            sink_face(s, [place(a, y0, d0 - 0.45), place(b, y1, d1 - 0.45), place(b, top, d1), place(a, top, d0)], colour, out)
            sink_face(s, [place(a, y0, 0.05), place(b, y1, 0.05), place(b, y1, d1 - 0.45), place(a, y0, d0 - 0.45)], colour, (0.0, -1.0, 0.0))
            sink_face(s, [place(a, top, d0), place(b, top, d1), place(b, top, back), place(a, top, back)], colour, UP)
            for end, y, d, turn in ((a, y0, d0, -1.0), (b, y1, d1, 1.0)):
                j = i + int(turn)
                if 0 <= j < len(faces) and faces[j][turn < 0] >= d and faces[j][2 + (turn < 0)] <= y:
                    continue  # this end lies inside the next block
                along = vscale(vsub(place(end + 0.5, 0.0, 0.0), place(end - 0.5, 0.0, 0.0)), turn)
                sink_face(s, [place(end, y, 0.05), place(end, y, d - 0.45), place(end, top, d), place(end, top, 0.05)], colour, along)


TRESTLE_N = 30
TRESTLE_PLANK = 0.14
TRESTLE_STRINGERS = (47.2, 51.4, 55.6, 59.8)
TRESTLE_SAG = 0.9
TRESTLE_DEPTH = 0.5
TRESTLE_BENT_INSET = math.radians(0.6)
TRESTLE_LEG_FOOT = -107.8


def sink_pt(r, t, y):
    return (r * math.sin(t), y, r * math.cos(t))


def sink_trestle(e, ex, mid):
    """e: the base enamel surface (substructure), ex: the flush deck's, mid: the mid view's enamel."""
    a0, a1 = SINK_WASH
    top = SINK_FLOOR + 0.1
    seat = top - TRESTLE_PLANK
    r0, r1 = SINK_RING
    at = lambda u: a0 + (a1 - a0) * u
    for i in range(TRESTLE_N):
        ta, tb = at(i / TRESTLE_N), at((i + 1) / TRESTLE_N)
        c = shade("timber" if i % 3 else "timber_dk", 1.0, (i, 42), 0.08)
        lo = [sink_pt(r0, ta, seat), sink_pt(r1, ta, seat), sink_pt(r1, tb, seat), sink_pt(r0, tb, seat)]
        hi = [sink_pt(r0, ta, top), sink_pt(r1, ta, top), sink_pt(r1, tb, top), sink_pt(r0, tb, top)]
        ex.ring_solid(lo, hi, c)
    segs = 10
    for r in TRESTLE_STRINGERS:
        for k in range(segs):
            rings = []
            for u in (k / segs, (k + 1) / segs):
                t, bot = at(u), seat - TRESTLE_DEPTH - TRESTLE_SAG * math.sin(math.pi * u)
                rings.append([sink_pt(r - 0.25, t, bot), sink_pt(r + 0.25, t, bot), sink_pt(r + 0.25, t, seat),
                              sink_pt(r - 0.25, t, seat)])
            e.ring_solid(rings[0], rings[1], col("timber_dk"), (k == 0, k == segs - 1))
    for k in range(7):
        t = at((k + 0.5) / 7)
        beam(e, sink_pt(r0 + 0.3, t, seat - 0.2), sink_pt(r1 - 0.3, t, seat - 0.2), 0.3, 0.36, col("timber_lt"), caps=True)
    legs = (47.5, 53.5, 59.5)
    for tb, inward in ((a0 + TRESTLE_BENT_INSET, 1.0), (a1 - TRESTLE_BENT_INSET, -1.0)):
        cap = seat - TRESTLE_DEPTH
        beam(e, sink_pt(r0 + 0.3, tb, cap - 0.28), sink_pt(r1 - 0.3, tb, cap - 0.28), 0.7, 0.56, col("timber"))
        for r in legs:
            beam(e, sink_pt(r, tb, TRESTLE_LEG_FOOT), sink_pt(r, tb, cap), 0.6, 0.6, col("timber"))
            tk = tb + inward * math.radians(3.0)
            beam(e, sink_pt(r, tb, cap - 2.6), sink_pt(r, tk, seat - TRESTLE_DEPTH - 0.2), 0.3, 0.3, col("timber_lt"))
    annulus(mid, (0.0, 0.0), r0, r1, seat, top, 10, lambda i: col("timber"), arc=SINK_WASH, sides=False)
    bot = lambda u: seat - TRESTLE_DEPTH - TRESTLE_SAG * math.sin(math.pi * u)
    for r in TRESTLE_STRINGERS:
        for k in range(4):
            ta, tb = at(k / 4), at((k + 1) / 4)
            mid.ring_solid([sink_pt(r - 0.3, ta, bot(k / 4)), sink_pt(r + 0.3, ta, bot(k / 4)), sink_pt(r + 0.3, ta, seat), sink_pt(r - 0.3, ta, seat)],
                           [sink_pt(r - 0.3, tb, bot((k + 1) / 4)), sink_pt(r + 0.3, tb, bot((k + 1) / 4)), sink_pt(r + 0.3, tb, seat), sink_pt(r - 0.3, tb, seat)],
                           col("timber_dk"), (False, False))


def build_sinkhole():
    base, exempt, mid, far = View("landmark_sinkhole"), View("flush"), View("landmark_sinkhole_mid"), View("landmark_sinkhole_far")
    colm = sky.Surf("landmark_sinkhole-col-col")
    sto, e, st, ln = base["stone"], base["enamel"], base["steel"], base["ancient_lens"]
    wall_colour = lambda name, i, j, y: shade(sink_band(y), 1.0, (i, j, ord(name)), 0.05)
    rough = View("landmark_sinkhole_rock")
    rough["hole_rock"].uv = {}
    sink_rock(rough["hole_rock"])
    sink_rim_rocks(rough["hole_rock"])
    sink_agree(rough["hole_rock"])
    # Behind the west wall and the north end of the east wall the park's ground runs on level, so there the wall has a
    # body of its own. It faces the hole only: what ever gets behind it can come back.
    for name, sx, run in (("W", -1.0, sink_wall_z(SINK_FLOOR) + 2.0), ("E", 1.0, SINK_NICHE_END)):
        sink_plate(lambda points: colm.poly([(sx * (sink_wall_x(y) - SINK_BODY), y, a) for a, y in points], col("basalt"), up=(-sx, 0.0, 0.0)),
                   -102.0, run, SINK_FLOOR - 1.0, SINK_RIM_Y, sink_section(name, SINK_BODY, 12, SINK_TUBE_FREE))
    fe = exempt["enamel"]
    deck_arc = (SINK_WASH[1], SINK_WASH[0] + TAU)
    annulus(fe, (0.0, 0.0), SINK_RING[0], SINK_RING[1], SINK_FLOOR, SINK_FLOOR + 0.1, 106, arc=deck_arc, color_fn=
            lambda i: shade("timber" if i % 3 else "timber_dk", 1.0, (i, 41), 0.08))
    sink_trestle(e, fe, mid["enamel"])
    annulus(exempt["steel"], (0.0, 0.0), SINK_POOL[0] + 0.15, SINK_POOL[0] + 1.1, SINK_FLOOR, SINK_FLOOR + 0.08, 64,
            lambda i: shade("steel", 1.0, (i, 51), 0.06))
    for k in range(16):
        a = TAU * (k + 0.5) / 16
        if sink_in_wash(a):
            continue
        p = (LAMP_R * math.sin(a), SINK_FLOOR + 0.1, LAMP_R * math.cos(a))
        box(e, (p[0] - 0.12, p[1], p[2] - 0.12), (p[0] + 0.12, p[1] + 2.6, p[2] + 0.12), col("timber_dk"))
        box(e, (p[0] - 0.35, p[1] + 2.6, p[2] - 0.35), (p[0] + 0.35, p[1] + 3.1, p[2] + 0.35), col("amber"))
    for sx in (-1, 1):
        annulus(exempt["steel"], (sx * 20.0, 43.0), 0.45, 0.9, SINK_FLOOR, SINK_FLOOR + 0.11, 12,
                lambda i: col("copper") if i % 2 else col("copper_dk"))
    hx = SINK_HEAD_X
    for z in (-11.0, 11.0):
        for x in (hx - 8.0, hx + 8.0):
            beam(e, (x, SINK_FLOOR - 1.0, z), (hx, -72.0, z), 0.9, 0.9, col("timber"))
            beam(colm, (x, SINK_FLOOR - 1.0, z), (hx, -72.0, z), 0.9, 0.9, col("timber"))
        beam(e, (hx - 5.0, -90.0, z), (hx + 5.0, -90.0, z), 0.6, 0.6, col("timber_dk"))
    beam(e, (hx, -71.4, -12.0), (hx, -71.4, 12.0), 1.0, 1.2, col("timber_dk"))
    wheel(st, (hx, -68.6, 0.0), (0.0, 0.0, 1.0), 2.4, 0.3, 6, 16, col("iron"), col("copper"))
    tube(st, (hx - 2.4, -68.6, 0.0), (78.0, -94.0, 0.0), 0.12, 4, col("cable"))
    cells = []
    for i in range(-9, 10):
        for j in range(0, 9):
            x = i * 1.9 + (0.95 if j % 2 else 0.0)
            y = SINK_FLOOR + 1.2 + j * 1.65
            if abs(x) > 17.0 - j * 0.9 or rnd(i, j, 61) < 0.18:
                continue
            cells.append((x, y, i, j))
    for x, y, i, j in cells:
        depth = 0.6 + 1.4 * rnd(i, j, 62)
        z = sink_wall_z(y, x) - 0.05
        dist = math.sqrt(x * x + (y - SINK_ANCHOR[1]) ** 2 + (z - depth - SINK_ANCHOR[2]) ** 2)
        if dist < CLEAR + 0.3:
            depth = max(0.2, depth - (CLEAR + 0.3 - dist))
        central = abs(x) < 5.0 and j < 5
        hexcell(sto, (x, y, z), (0.0, 0.0, -1.0), 0.92, depth, shade("basalt_dk", 1.0, (i, j, 63), 0.12),
                rim=(e, col("copper")) if central and rnd(i, j, 64) > 0.35 else None, open_end=rnd(i, j, 65) > 0.6)
    for k in range(6):
        x = -14.0 + 28.0 * rnd(k, 66)
        y = SINK_FLOOR + 3.0 + 9.0 * rnd(k, 67)
        beam(e, (x, y, sink_wall_z(y, x) - 0.1), (x + 2.5 * (rnd(k, 68) - 0.5), y - 1.5, sink_wall_z(y, x) - 2.2), 0.4, 0.4, col("timber_dk"))
    gx, gz0, gz1, gy = 10.5, 42.6, 63.5, -83.0
    for sx in (-1, 1):
        for z in (gz0, gz1):
            beam(e, (sx * gx, SINK_FLOOR, z), (sx * gx, gy, z), 0.7, 0.7, col("timber"))
        beam(e, (sx * gx, gy, gz0 - 0.4), (sx * gx, gy, gz1 + 0.4), 0.8, 0.9, col("timber_dk"))
        beam(e, (sx * gx, gy - 4.0, gz1), (sx * gx, gy - 0.5, gz1 - 3.5), 0.4, 0.4, col("timber_dk"))
        beam(e, (sx * gx, gy - 4.0, gz0), (sx * gx, gy - 0.5, gz0 + 3.5), 0.4, 0.4, col("timber_dk"))
        box(e, (sx * gx - 0.35, gy + 0.45, gz1 - 0.35), (sx * gx + 0.35, gy + 0.95, gz1 + 0.35), col("amber"))
    for z in (gz0, 44.6, gz1):
        beam(e, (-gx - 0.4, gy, z), (gx + 0.4, gy, z), 0.8, 0.9, col("timber_dk"))
    # Leave the gantry open above the Warden. The nest already lines the alcove wall.
    sink_walls(mid["stone"], 6, 5, 0.08, wall_colour, y_top=-0.6)
    annulus(mid["enamel"], (0.0, 0.0), SINK_RING[0], SINK_RING[1], SINK_FLOOR, SINK_FLOOR + 0.1, 42, lambda i: col("timber"),
            arc=deck_arc, sides=False)
    annulus(mid["steel"], (0.0, 0.0), SINK_POOL[0] + 0.15, SINK_POOL[0] + 1.1, SINK_FLOOR, SINK_FLOOR + 0.08, 32, lambda i: col("steel"), sides=False)
    for sx in (-1, 1):
        box(mid["stone"], (min(sx * 126.1, sx * 129.0), -0.6, -50.0), (max(sx * 126.1, sx * 129.0), 0.08, 48.0), col("basalt"))
    for sx in (-1, 1):
        box(mid["stone"], (min(sx * 47.1, sx * 104.0), -0.6, 50.1), (max(sx * 47.1, sx * 104.0), 0.08, 53.0), col("basalt"))
    sink_alcove_rim(mid["stone"], 9.0, lambda k: col("basalt"))
    for z in (-11.0, 11.0):
        for x in (SINK_HEAD_X - 8.0, SINK_HEAD_X + 8.0):
            beam(mid["enamel"], (x, SINK_FLOOR - 1.0, z), (SINK_HEAD_X, -72.0, z), 1.0, 1.0, col("timber"), caps=False)
    beam(mid["enamel"], (SINK_HEAD_X, -71.4, -12.0), (SINK_HEAD_X, -71.4, 12.0), 1.0, 1.2, col("timber_dk"))

    for sx in (-1, 1):
        box(far["stone"], (min(sx * 126.1, sx * 129.0), -0.6, -50.0), (max(sx * 126.1, sx * 129.0), 0.08, 48.0), col("basalt"))
    for sx in (-1, 1):
        box(far["stone"], (min(sx * 47.1, sx * 104.0), -0.6, 50.1), (max(sx * 47.1, sx * 104.0), 0.08, 53.0), col("basalt"))
    sink_alcove_rim(far["stone"], 15.0, lambda k: col("basalt"))
    sink_walls(far["stone"], 4, 2, 0.08, lambda name, i, j, y: col("basalt_dk") if j else col("lime"), y_top=-0.6, y_bot=-20.0)

    s1, s2 = sky.Surf("landmark_sinkhole_detail1"), sky.Surf("landmark_sinkhole_detail2")
    for k in range(60):
        a = TAU * k / 60
        if sink_in_wash(a):
            continue
        p0 = (SINK_RING[0] * math.sin(a), SINK_FLOOR + 0.105, SINK_RING[0] * math.cos(a))
        p1 = (SINK_RING[1] * math.sin(a), SINK_FLOOR + 0.105, SINK_RING[1] * math.cos(a))
        t = (math.cos(a), 0.0, -math.sin(a))
        card(s1, [vadd(p0, t, -0.06), vadd(p1, t, -0.06), vadd(p1, t, 0.06), vadd(p0, t, 0.06)], col("timber_dk"), UP)
    for k in range(TRESTLE_N // 2):
        t = SINK_WASH[0] + (SINK_WASH[1] - SINK_WASH[0]) * (k + 0.5) / (TRESTLE_N // 2)
        tg = (math.cos(t), 0.0, -math.sin(t))
        p0, p1 = sink_pt(SINK_RING[0], t, SINK_FLOOR + 0.105), sink_pt(SINK_RING[1], t, SINK_FLOOR + 0.105)
        card(s1, [vadd(p0, tg, -0.06), vadd(p1, tg, -0.06), vadd(p1, tg, 0.06), vadd(p0, tg, 0.06)], col("timber_dk"), UP)
    for k in range(48):
        wall = k % 3
        sz = 0.2 + 0.25 * rnd(k, 71)
        if wall == 2:
            x = -110.0 + 220.0 * rnd(k, 72)
            p = (x, SINK_FLOOR, sink_wall_z(SINK_FLOOR, x) - 0.8 - 2.0 * rnd(k, 73))
        else:
            sx = 1 if wall == 0 else -1
            p = (sx * (sink_wall_x(SINK_FLOOR) - 0.8 - 2.0 * rnd(k, 73)), SINK_FLOOR, -40.0 + 85.0 * rnd(k, 72))
        if wall < 2 and any(min(z for z, _ in ring) - 1.5 < p[2] < max(z for z, _ in ring) + 1.5 for ring in sink_section("EW"[wall], 2.0, 16, 0.0) if ring[0][1] < SINK_FLOOR + 3.0):
            continue  # it would lie in the tube
        s1.chunk(p, (sz * 1.6, sz, sz * 1.3), rnd(k, 74) * TAU, k, shade("basalt", 1.0, (k, 75), 0.1), jitter=0.2, top=0.7)
    for k in range(16):
        a = TAU * (k + 0.5) / 16
        if sink_in_wash(a):
            continue
        p = (LAMP_R * math.sin(a), SINK_FLOOR + 2.2, LAMP_R * math.cos(a))
        t = (math.sin(a), 0.0, math.cos(a))
        beam(s1, p, vadd(p, t, 0.6), 0.08, 0.08, col("iron"), caps=False)
    for k in range(96):
        a = TAU * k / 96
        r = SINK_POOL[0] + 0.62
        p = (r * math.sin(a), SINK_FLOOR + 0.08, r * math.cos(a))
        box(s2, (p[0] - 0.06, p[1], p[2] - 0.06), (p[0] + 0.06, p[1] + 0.03, p[2] + 0.06), col("iron_hi"))
    for k in range(40):
        sx = (-1, 1)[k % 2]
        a = -45.0 + 90.0 * rnd(k, 81)
        top = -1.0 - 3.0 * rnd(k, 82)
        bot = top - 4.0 - 8.0 * rnd(k, 83)
        w = 0.2 + 0.4 * rnd(k, 84)
        pts = [(sx * (sink_wall_x(bot) - 0.2), bot, a - w), (sx * (sink_wall_x(bot) - 0.2), bot, a + w),
               (sx * (sink_wall_x(top) - 0.2), top, a + w), (sx * (sink_wall_x(top) - 0.2), top, a - w)]
        card(s2, pts, col("varnish"), (-sx, 0.0, 0.0))
    ax, ay, az = SINK_ANCHOR
    empties = {"sight_top": (0.0, 140.0, 38.0), "beam_root": SINK_ANCHOR, "warden_anchor": SINK_ANCHOR,
               "hp_0": (ax, ay + 1.6, az), "hp_1": (ax + 20.0, ay + 3.0, az + 5.0), "hp_2": (ax - 20.0, ay + 3.0, az + 5.0)}
    return {"base": base, "exempt": exempt, "col": colm, "nodes": [(rough, (0.0, 0.0, 0.0))], "sharp": ("landmark_sinkhole_rock",),
            "empties": empties, "mid": mid, "far": far, "shells": (s1, s2), "shell_slot": "stone", "clear": CLEAR}


ISLE_SHIFT = (0.0, 200.0, -sky.I_R)
ISLE_PIVOT = 118.0
ISLE_HAND_Y = 66.0 - 200.0
ISLE_HAND_CLEAR = 16.0
ISLE_TIP = (0.0, -ISLE_PIVOT, 0.0)
ISLE_COL_RING = 20
ISLE_NEAR = (72, 44)      # sides and rings of the rock in the near view
ISLE_TIP_RING = 33        # of those rings the first one of the tip's collider, a little above the end of the base's
ISLE_TIP_SKIN = 0.1       # the tip's collider lies this far outside the rock, half way out to the stays on it
ISLE_TIP_SWELL = 0.2      # and this much more under the clamps of the stays, fading out to either side
ISLE_WINCHES = ((-1, 12.0, 34.0), (1, -24.0, 49.0))     # side, z and height of the two winches on the rim


def isle_shift(surf, name):
    out = sky.Surf(name)
    out.v = [vadd(v, ISLE_SHIFT) for v in surf.v]
    out.c = list(surf.c)
    out.t = list(surf.t)
    return out


class IsleDetail:
    """Temporarily raises floating_island's ring and side counts; the builders read them at call time."""

    def __init__(self, sides, rings):
        self.want = (sides, rings)

    def __enter__(self):
        self.saved = (sky.I_SIDES, sky.I_RINGS)
        sky.I_SIDES, sky.I_RINGS = self.want

    def __exit__(self, *exc):
        sky.I_SIDES, sky.I_RINGS = self.saved


def isle_hull_r(depth):
    """floating_island's hull radius at a depth below the rim (its i_radius without the strata cuts)."""
    u = min(1.0, depth / sky.I_DROP)
    return sky.I_R * (1.0 - u) ** 0.78


def isle_tip_col():
    """The tip collider: the rock of the near view itself, ring by ring, down to the point, with the six rails on it.

    A plain cone let the ball up to 1.8 m into the drawn rock. The stays stand out so little that they need no edge.
    The rails are filled down to the rock, so that nothing gets in behind them."""
    s = sky.Surf("isle_tip-col-col")
    with IsleDetail(*ISLE_NEAR):
        # Twice the sides of the picture: the same outline, with half the bend at each edge for a ball that grazes it.
        sides, rings = sky.I_SIDES * 2, []
        for k in range(ISLE_TIP_RING, sky.I_RINGS):
            y, ring = 200.0 - sky.i_depth(k), []
            for n in range(sides):
                a = TAU * n / sides
                r = sky.i_radius(k, a)
                for side, z, _ in ISLE_WINCHES:
                    # The hull counts its angles from +x, the stays from +z.
                    off = math.remainder(TAU / 4 - a - isle_stay_way(side, *isle_stay_ends(side, z), y), TAU)
                    r += ISLE_TIP_SWELL * (1.0 - smooth01(1.6, 3.4, abs(off) * r)) * smooth01(-98.0, -88.0, y)
                ring.append(((r + ISLE_TIP_SKIN) * math.cos(a), y, (r + ISLE_TIP_SKIN) * math.sin(a)))
            rings.append(ring)
    for r0, r1 in zip(rings, rings[1:]):
        for n in range(sides):
            m = (n + 1) % sides
            s.poly([r0[n], r0[m], r1[m], r1[n]], col("sandstone"), inside=(0.0, (r0[n][1] + r1[n][1]) / 2, 0.0))
    # A little off the axis: a ray straight up it, as a hook is thrown, would slip through where all faces meet.
    point = vadd(ISLE_TIP, (0.031, 0.0, 0.027))
    for n in range(sides):
        s.poly([rings[-1][n], rings[-1][(n + 1) % sides], point], col("sandstone"), inside=(0.0, rings[-1][0][1] + 1.0, 0.0))
    s.poly(list(rings[0]), col("sandstone"), inside=(0.0, rings[0][0][1] - 5.0, 0.0))

    def filling(p, q, half):
        """From the middle of a bar between p and q back into the rock."""
        ends = []
        for x, y, z in (p, q):
            r = math.hypot(x, z)
            out, across = (x / r, 0.0, z / r), (z / r, 0.0, -x / r)
            ends.append([vadd(vadd((0.0, y, 0.0), out, d), across, e * half) for e, d in ((-1, r * 0.75), (1, r * 0.75), (1, r), (-1, r))])
        s.ring_solid(ends[0], ends[1], col("rust"))

    for k in range(6):
        for a, b, w, h, _ in isle_rail_bars(k):
            beam(s, a, b, w, h, col("rust"))
        pts = isle_rail(k)
        for p, q in zip(pts, pts[1:]):
            filling(p, q, 0.7)
        for p in pts[1:-1:2]:
            filling(vadd(p, UP, 0.3), vadd(p, UP, -0.3), 1.6)
    return s


def isle_rail(k):
    """The course of one of the six rails down the keel."""
    a = TAU * (k + 0.5) / 6
    pts = []
    for m in range(9):
        depth = 236.0 + 62.0 * m / 8
        r = isle_hull_r(depth) * 0.97 + 1.4
        pts.append((r * math.sin(a), 200.0 - depth, r * math.cos(a)))
    return pts


ISLE_STAY_ON = -30.0      # below this height the stay lies on the rock
ISLE_STAY_PROUD = 0.2     # metres it stands out of the rock; half that at the toe. Its clamps stand out 0.3
ISLE_STAY_RAIL_END = -100.0


def isle_rock(surf):
    """The rock as it is now: the far view draws its iron into the same surface."""
    out = sky.Surf("rock")
    out.v, out.c, out.t = list(surf.v), list(surf.c), list(surf.t)
    return out


def isle_rock_r(hull, a, y):
    """How far out the drawn rock reaches at angle a (0 is +z, a quarter turn is +x) and height y."""
    dx, dz, out = math.sin(a), math.cos(a), 0.0
    for t in hull.t:
        q = [hull.v[i] for i in t]
        if min(v[1] for v in q) > y or max(v[1] for v in q) < y:
            continue
        # The slice of the triangle at this height, as a segment, against the ray from the axis.
        cut = []
        for g, h in ((q[0], q[1]), (q[1], q[2]), (q[2], q[0])):
            if (g[1] - y) * (h[1] - y) <= 0.0 and g[1] != h[1]:
                k = (y - g[1]) / (h[1] - g[1])
                cut.append((g[0] + (h[0] - g[0]) * k, g[2] + (h[2] - g[2]) * k))
        for (x0, z0), (x1, z1) in zip(cut, cut[1:]):
            s0, s1 = x0 * dz - z0 * dx, x1 * dz - z1 * dx
            if s0 * s1 <= 0.0 and s0 != s1:
                k = s0 / (s0 - s1)
                out = max(out, (x0 + (x1 - x0) * k) * dx + (z0 + (z1 - z0) * k) * dz)
    return out


def isle_rail_bars(k):
    """The bars of a rail as (from, to, width, height, is it the last length; None for a crosspiece)."""
    pts, bars = isle_rail(k), []
    for p, q in zip(pts, pts[1:]):
        # Each length runs a little into the next one, whose own end closes the joint.
        last = q is pts[-1]
        bars.append((p, q if last else vadd(q, sky.norm(vsub(q, p)), 0.15), 1.6, 1.1, last))
    a = TAU * (k + 0.5) / 6
    t = (math.cos(a), 0.0, -math.sin(a))
    return bars + [(vadd(p, t, -1.6), vadd(p, t, 1.6), 0.6, 0.6, None) for p in pts[1:-1:2]]


def isle_iron_tones(color):
    """The iron's colour along the middle of a bar and along its edges: so it looks round, in sun and in shade."""
    return tuple(min(1.0, c * 1.55) for c in color), vscale(color, 0.8)


def isle_joint():
    """The iron of clamps, shoes and crosspieces: a breath of rust, brown and never red."""
    return vscale(lerp(col("iron_worn"), col("rust"), 0.18), 0.72)


def isle_iron_bar(s, a, b, w, h, color, caps):
    """A beam as before, its outer face divided along the middle for the light that lies there."""
    light, dark = isle_iron_tones(color)
    u, v = frame(sky.norm(vsub(b, a)))
    ring = lambda p: [vadd(vadd(p, u, x * w / 2), v, y * h / 2) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    r0, r1, mid = ring(a), ring(b), vscale(vadd(a, b), 0.5)
    outward = lambda i: sky.dot(vsub(vadd(r0[i], r1[(i + 1) % 4]), vscale(mid, 2.0)), (mid[0], 0.0, mid[2]))
    outer = max(range(4), key=outward)
    for i in range(4):
        j = (i + 1) % 4
        if i != outer:
            s.poly([r0[i], r0[j], r1[j], r1[i]], dark, inside=mid)
            continue
        m0, m1 = vlerp(r0[i], r0[j], 0.5), vlerp(r1[i], r1[j], 0.5)
        s.poly([r0[i], m0, m1, r1[i]], [dark, light, light, dark], inside=mid)
        s.poly([m0, r0[j], r1[j], m1], [light, dark, dark, light], inside=mid)
    for ring_, end in zip((r0, r1), caps):
        if end:
            s.poly(list(ring_), dark, inside=mid)


def isle_stay_ends(side, z):
    """Where a stay leaves the elbow of its winch, and its toe on the collar."""
    return (99.0 * side, 158.0, z), (4.2 * side, -111.0, 0.0)


def isle_stay_way(side, elbow, toe, y):
    """The angle at which a stay lies on the keel at height y."""
    k = (elbow[1] - y) / (elbow[1] - toe[1])
    x, z = elbow[0] + (toe[0] - elbow[0]) * k, elbow[2] + (toe[2] - elbow[2]) * k
    a, r = math.atan2(x, z), math.hypot(x, z)
    rail = side * TAU / 4
    # Beside the rail as long as that runs, then in to the toe.
    clear = 2.3 / r * smooth01(toe[1], ISLE_STAY_RAIL_END, y)
    off = (a - rail) * side
    return rail + side * max(off, clear)


def isle_stay(s, hull, side, elbow, toe, color, collar):
    """A lifting stay from the elbow of its winch to the keel's collar: free in the air, then a strap on the rock.

    Half sunk and near black it looked like a slot into the mountain. It lies on the rock in dark weathered iron, not in
    orange, which means danger here, and only its joints are a little brown: the clamps at the heights of the rails' crosspieces
    and the shoe that holds the collar, which reaches in to the radius `collar` (None far away: no clamps, no shoe)."""
    joint = isle_joint()

    def way(y):
        return isle_stay_way(side, elbow, toe, y)

    def ring(y, w, proud, deep=1.2):
        a = way(y)
        across, out = (math.cos(a), 0.0, -math.sin(a)), (math.sin(a), 0.0, math.cos(a))
        r = isle_rock_r(hull, a, y)
        rock = max(r, *(isle_rock_r(hull, a + e * w / 2 / max(r, 1.0), y) for e in (-1, 1)))
        face = vscale(out, rock + proud)
        return [vadd(vadd((0.0, y, 0.0), face), across, e * w / 2) if d == 0 else
                vadd(vadd(vadd((0.0, y, 0.0), face), across, e * w / 2), out, -deep) for e, d in ((-1, 1), (1, 1), (1, 0), (-1, 0))]

    step = 27.0 if collar is None else 5.4
    n = round((ISLE_STAY_ON - toe[1]) / step)
    ys = [ISLE_STAY_ON + (toe[1] - ISLE_STAY_ON) * i / n for i in range(n + 1)]
    widths = [2.1 - 0.5 * i / n for i in range(n + 1)]
    proud = [ISLE_STAY_PROUD * (1.0 - 0.5 * i / n) for i in range(n + 1)]
    rings = [ring(y, w, out) for y, w, out in zip(ys, widths, proud)]
    if collar is not None:
        # Where the rock bulges through the strap between two rings, both stand out as much more.
        lift = [0.0] * (n + 1)
        for i in range(n):
            for t, e in [(t / 8, e / 2) for t in range(1, 8) for e in (-2, -1, 0, 1, 2)]:
                edge = [vlerp(q[3], q[2], 0.5 + 0.48 * e) for q in rings[i:i + 2]]
                x, y, z = vlerp(edge[0], edge[1], t)
                over = isle_rock_r(hull, math.atan2(x, z), y) - math.hypot(x, z)
                if over > 0.0:
                    lift[i], lift[i + 1] = max(lift[i], over + 0.04), max(lift[i + 1], over + 0.04)
        rings = [ring(y, w, out + more) for y, w, out, more in zip(ys, widths, proud, lift)]
    a = way(ys[0])
    on = vadd(vscale(vadd(rings[0][2], rings[0][3]), 0.5), (math.sin(a), 0.0, math.cos(a)), -0.6)
    if collar is None:
        beam(s, elbow, on, 2.1, 2.1, color, caps=False)
    else:
        isle_iron_bar(s, elbow, on, 2.1, 2.1, color, (False, False))

    def strap(r0, r1, c):
        """No face at the back: that lies in the rock."""
        for i, j in ((1, 2), (2, 3), (3, 0)):
            s.poly([r0[i], r0[j], r1[j], r1[i]], c, inside=vscale(vadd(r0[0], r1[1]), 0.5))

    def grip(*rows):
        for r0, r1 in zip(rows, rows[1:]):
            strap(r0, r1, joint)
        for end in (rows[0], rows[-1]):
            s.poly(list(end), joint, inside=vscale(vadd(rows[0][0], rows[-1][2]), 0.5))

    light, dark = isle_iron_tones(color)
    for r0, r1 in zip(rings, rings[1:]):
        if collar is None:
            strap(r0, r1, color)
            continue
        inside = vscale(vadd(r0[0], r1[1]), 0.5)
        for i, j in ((1, 2), (3, 0)):
            s.poly([r0[i], r0[j], r1[j], r1[i]], dark, inside=inside)
        m0, m1 = vlerp(r0[2], r0[3], 0.5), vlerp(r1[2], r1[3], 0.5)
        s.poly([r0[2], m0, m1, r1[2]], [dark, light, light, dark], inside=inside)
        s.poly([m0, r0[3], r1[3], m1], [light, dark, dark, light], inside=inside)
    s.poly(list(rings[0]), color, inside=vscale(vadd(rings[1][0], rings[1][2]), 0.5))
    if collar is None:
        return
    for y in [ISLE_STAY_ON] + [200.0 - (236.0 + 62.0 * m / 8) for m in (1, 3, 5, 7)]:
        grip(ring(y + 0.45, 3.2, 0.3), ring(y - 0.45, 3.2, 0.3))
    end = toe[1] - 0.7
    grip(ring(toe[1] + 2.6, 2.2, 0.2), ring(toe[1], 2.4, 0.2), ring(end, 2.4, collar - isle_rock_r(hull, way(end), end)))


def isle_hoists(s, hull, collar):
    """Paired winches carry the lifting stays down the outside of the island."""
    far = collar is None
    for side, z, height in ISLE_WINCHES:
        iron = shade("iron_worn", 1.0, (side + 1, 7))
        def p(r, y, depth=0.0):
            return (r * side, 200.0 + y, z + depth)
        def bar(a, b, w, h, caps):
            if far:
                beam(s, a, b, w, h, iron, caps)
            else:
                isle_iron_bar(s, a, b, w, h, iron, (caps, caps))
        tip = p(111, height - 4)
        for x in (46, 80):
            beam(s, p(x, -2), p(69, height), 3.4, 4.2, col("iron"))
        bar(p(40, height + 3), p(116, height - 4.5), 5.5, 4.5, True)
        beam(s, p(79, 5), tip, 2.5, 2.5, col("iron"))
        tube(s, p(110, height - 4, -3), p(110, height - 4, 3), 6, 8 if not far else 5, iron)
        if not far:
            bar(p(56, height * 0.52), p(84, height * 0.52), 3.0, 2.2, True)
            beam(s, p(40, height + 3), p(40, height - 7), 7.0, 8.0, col("charcoal"))
            tube(s, p(110, height - 4, -4), p(110, height - 4, 4), 2.5, 8, col("iron"))
        elbow, toe = isle_stay_ends(side, z)
        beam(s, tip, elbow, 2.1, 2.1, iron, caps=False)
        isle_stay(s, hull, side, elbow, toe, iron, collar)
        bar(elbow, p(69, -42), 3.0, 3.0, True)


def isle_skin(view, level, sides, rings):
    stream = sky.Surf("falling_water") if level != "far" else None
    with IsleDetail(sides, rings):
        hull = sky.build_island_base(distant=level != "base", stream=stream, metal=HEX["iron_worn"])
    view.parts["elastomer"] = isle_shift(hull, view.name + ":elastomer")
    if stream is not None:
        view.parts["falling_water"] = isle_shift(stream, view.name + ":falling_water")


def build_sky_island():
    base, exempt, mid, far = View("landmark_sky_island"), View("tether"), View("landmark_sky_island_mid"), View("landmark_sky_island_far")
    isle_skin(base, "base", *ISLE_NEAR)
    st, ln = base["steel"], base["ancient_lens"]
    for k in range(6):
        iron = shade("iron_worn", 1.0, (k, 7))
        for a, b, w, h, last in isle_rail_bars(k):
            if last is None:
                beam(st, a, b, w, h, isle_joint())
            else:
                isle_iron_bar(st, a, b, w, h, iron, (True, last))
    collar_d = 312.0
    bright = vscale(col("iron_worn"), 1.3)
    r = isle_hull_r(collar_d) + 0.6
    # The clearest shape at the tip: lighter iron than the rest, with the light along its outer edge.
    for k in range(12):
        a0, a1 = TAU * k / 12, TAU * (k + 1) / 12
        isle_iron_bar(st, (r * math.sin(a0), 200.0 - collar_d, r * math.cos(a0)), (r * math.sin(a1), 200.0 - collar_d, r * math.cos(a1)),
                      0.8, 1.4, bright, (True, True))
    annulus(ln, (0.0, 0.0), 3.0, 4.2, 200.0 + sky.I_CROWN - 0.02, 200.0 + sky.I_CROWN + 0.02, 16, lambda i: col("lens"), sides=False)
    tet = exempt["steel"]
    top = ISLE_TIP
    grip = (0.0, ISLE_HAND_Y + 3.0, 0.0)
    links = 14
    for k in range(links):
        y0 = top[1] + (grip[1] - top[1]) * k / links
        y1 = top[1] + (grip[1] - top[1]) * (k + 1) / links
        h, w = (y0 - y1) * 0.62, 0.42
        yc = (y0 + y1) / 2
        if k % 2 == 0:
            corners = [(-w, yc - h), (w, yc - h), (w, yc + h), (-w, yc + h)]
            pts = [(x, y, 0.0) for x, y in corners]
        else:
            pts = [(0.0, y, z) for z, y in ((-w, yc - h), (w, yc - h), (w, yc + h), (-w, yc + h))]
        for i in range(4):
            beam(tet, pts[i], pts[(i + 1) % 4], 0.22, 0.22, col("iron"), caps=False)
    tube(tet, top, (0.0, top[1] - 1.0, 0.0), 1.1, 8, bright)
    tube(tet, (0.0, grip[1] + 0.8, 0.0), (0.0, grip[1] - 0.4, 0.0), 0.9, 8, bright)
    colm = sky.Surf("landmark_sky_island-col-col")
    rings = 5
    for j in range(rings):
        r0, r1 = sky.I_R * j / rings, sky.I_R * (j + 1) / rings
        for n in range(sky.I_SIDES):
            a0, a1 = TAU * n / sky.I_SIDES, TAU * (n + 1) / sky.I_SIDES
            p = lambda rr, a: (rr * math.cos(a), 200.0 + sky.i_crown(rr), rr * math.sin(a))
            pts = [p(r0, a0), p(r1, a0), p(r1, a1), p(r0, a1)] if j > 0 else [p(r0, a0), p(r1, a0), p(r1, a1)]
            colm.poly(pts, col("sandstone"), up=UP)
    ks = [0, 2, 5, 8, 11, 14, 17, ISLE_COL_RING]
    for a_, b_ in zip(ks, ks[1:]):
        r0 = [vadd(p, ISLE_SHIFT) for p in sky.i_hull_ring(a_)]
        r1 = [vadd(p, ISLE_SHIFT) for p in sky.i_hull_ring(b_)]
        for n in range(sky.I_SIDES):
            m = (n + 1) % sky.I_SIDES
            colm.poly([r0[n], r0[m], r1[m], r1[n]], col("sandstone"), inside=(0.0, (r0[n][1] + r1[n][1]) / 2, 0.0))
    last = [vadd(p, ISLE_SHIFT) for p in sky.i_hull_ring(ISLE_COL_RING)]
    colm.poly(list(last), col("sandstone"), inside=(0.0, last[0][1] + 5.0, 0.0))

    isle_hoists(st, base["elastomer"], isle_hull_r(collar_d) + 0.35)
    for view, sides, rings in [(mid, 40, 32), (far, 12, 9)]:
        is_far = view is far
        isle_skin(view, "far" if is_far else "mid", sides, rings)
        rig = view["elastomer"] if is_far else view["steel"]
        if is_far:
            isle_hoists(rig, isle_rock(view["elastomer"]), None)
        else:
            isle_hoists(rig, view["elastomer"], isle_hull_r(collar_d) + 1.0)
        tube(rig, ISLE_TIP, grip, 0.5, 4, col("iron"))
        # Carry vertical keel ribs, copper waist/rim collars, and cantilevered gantry ledges
        # onto mid and far views so the Hanging Isle breaks up its cone silhouette as a citadel.
        def bar(a, b, w, h, color):
            if is_far:
                beam(rig, a, b, w, h, color, caps=False)
            else:
                isle_iron_bar(rig, a, b, w, h, color, (False, False))
        seg_n = 2 if is_far else 4
        for k in range(6):
            a = TAU * (k + 0.5) / 6
            pts = []
            for m in range(seg_n + 1):
                depth = 165.0 + 140.0 * m / seg_n
                r = isle_hull_r(depth) * 0.99 + 1.8
                pts.append((r * math.sin(a), 200.0 - depth, r * math.cos(a)))
            rib_c = shade("iron_worn", 1.0, (k, 7))
            for p, q in zip(pts, pts[1:]):
                bar(p, q, 2.8 if is_far else 2.2, 2.0 if is_far else 1.5, rib_c)
        collar_defs = ((120.0, 2.8), (255.0, 2.4)) if is_far else (
            (110.0, 2.6), (210.0, 2.2), (312.0, 2.0))
        c_sides = 8 if is_far else 12
        for c_depth, c_h in collar_defs:
            cr = isle_hull_r(c_depth) + 1.5
            for k in range(c_sides):
                a0, a1 = TAU * k / c_sides, TAU * (k + 1) / c_sides
                bar((cr * math.sin(a0), 200.0 - c_depth, cr * math.cos(a0)),
                    (cr * math.sin(a1), 200.0 - c_depth, cr * math.cos(a1)),
                    1.6 if is_far else 1.3, c_h, bright if c_depth == collar_d else col("iron_worn"))
        # Cantilevered buttress decks jutting outward to break the triangular inverted-cone outline.
        ledge_count = 4 if is_far else 6
        for k in range(ledge_count):
            a = TAU * k / ledge_count + 0.38
            sx, cz = math.sin(a), math.cos(a)
            depth = 75.0 if k % 2 == 0 else 155.0
            r_in = isle_hull_r(depth) * 0.88
            r_out = isle_hull_r(depth) + (20.0 if k % 2 == 0 else 16.0)
            y_d = 200.0 - depth
            p_in = (r_in * sx, y_d, r_in * cz)
            p_out = (r_out * sx, y_d + 2.0, r_out * cz)
            p_low = (r_in * 0.92 * sx, y_d - 34.0, r_in * 0.92 * cz)
            bar(p_in, p_out, 10.0 if k % 2 == 0 else 8.0, 5.5, col("iron_worn"))
            bar(p_low, (r_out * 0.96 * sx, y_d - 1.0, r_out * 0.96 * cz), 3.6, 3.6, col("iron_worn"))

    s1 = isle_shift(sky.build_island_d1(), "landmark_sky_island_detail1")
    s2 = isle_shift(sky.build_island_d2(), "landmark_sky_island_detail2")
    for k in range(6):
        a = TAU * (k + 0.5) / 6
        for m in range(1, 8):
            depth = 236.0 + 62.0 * m / 8
            r = isle_hull_r(depth) * 0.97 + 2.3
            p = (r * math.sin(a), 200.0 - depth, r * math.cos(a))
            n = (math.sin(a), 0.0, math.cos(a))
            t = (math.cos(a), 0.0, -math.sin(a))
            card(s2, [vadd(vadd(p, t, -1.0), UP, -1.0), vadd(vadd(p, t, 1.0), UP, -1.0), vadd(vadd(p, t, 1.0), UP, 1.0),
                      vadd(vadd(p, t, -1.0), UP, 1.0)], col("iron_worn"), n)
    empties = {"sight_top": (0.0, 200.0, 0.0), "beam_root": (0.0, 200.0 + sky.I_CROWN, 0.0),
               "warden_anchor": (0.0, ISLE_HAND_Y, 0.0), "tip": ISLE_TIP, "pivot": (0.0, 0.0, 0.0),
               "spray": vadd(sky.fall_point(0, 1.0), ISLE_SHIFT)}
    tip_glb = {"nodes": [("isle_tip-col-col", [(isle_tip_col(), None)], (0.0, 0.0, 0.0))], "empties": {"tip": ISLE_TIP}}
    return {"base": base, "exempt": View("none"), "col": colm, "nodes": [(exempt, ISLE_TIP)], "empties": empties,
            "mid": mid, "far": far, "shells": (s1, s2), "shell_slot": "elastomer", "clear": ISLE_HAND_CLEAR,
            "extra": {"landmark_sky_island_tip": tip_glb}}


SPIRE_PROFILE = ((-2.0, 15.0), (0.0, 15.0), (60.0, 15.0), (120.0, 25.0), (200.0, 22.0), (280.0, 16.0), (330.0, 10.0))
SPIRE_TOP = 342.0
SPIRE_PERCHES = ((0.0, 30.0, 45.0), (39.0, 30.0, -22.5), (-39.0, 30.0, -22.5))
SPIRE_ARC_RISE = 9.0
SPIRE_ARC_CLEAR = 6.0
SPIRE_WAIST = 15.0
STRATA_SPIRE = [("slick_red", 9.0), ("cream", 5.0), ("oxide", 12.0), ("sandstone", 7.0), ("deep_red", 8.0), ("cream", 3.5),
                ("slick_red", 14.0), ("varnish", 2.5), ("sandstone", 6.0)]


def spire_r(y):
    pts = SPIRE_PROFILE
    if y <= pts[0][0]:
        return pts[0][1]
    for (y0, r0), (y1, r1) in zip(pts, pts[1:]):
        if y <= y1:
            t = (y - y0) / (y1 - y0)
            s = t * t * (3 - 2 * t)
            return r0 + (r1 - r0) * s
    return pts[-1][1]


def spire_flute(a, y):
    return 0.05 * (0.5 + 0.5 * math.sin(7 * a + 0.02 * y)) + 0.03 * (0.5 + 0.5 * math.sin(13 * a + 1.3 + 0.05 * y))


def spire_band(y, a):
    d = y + 1.2 * math.sin(a + 0.6)
    d %= sum(t for _, t in STRATA_SPIRE)
    acc = 0.0
    for name, th in STRATA_SPIRE:
        acc += th
        if d < acc:
            return name
    return STRATA_SPIRE[0][0]


def spire_shaft(s, sides, ys, flutes=True, colour=None):
    rings = []
    for y in ys:
        ring = []
        for n in range(sides):
            a = TAU * n / sides
            r = spire_r(y) * (1.0 - (spire_flute(a, y) if flutes else 0.0))
            ring.append((r * math.sin(a), y, r * math.cos(a)))
        rings.append(ring)
    for k in range(len(ys) - 1):
        for n in range(sides):
            m = (n + 1) % sides
            a = TAU * (n + 0.5) / sides
            c = colour(k, n) if colour else shade(spire_band((ys[k] + ys[k + 1]) / 2, a), 1.0, (k, n // 6, 5), 0.03)
            s.poly([rings[k][n], rings[k][m], rings[k + 1][m], rings[k + 1][n]], c, inside=(0.0, (ys[k] + ys[k + 1]) / 2, 0.0))
    return rings[-1]


def spire_cap(s, sides, top_ring, color):
    y = top_ring[0][1]
    lip = circle((0.0, 0.0), 11.4, y + 4.0, sides)
    crown = circle((0.0, 0.0), 7.0, SPIRE_TOP, sides)
    s.ring_solid(top_ring, lip, color, caps=(False, False))
    s.ring_solid(lip, crown, color, caps=(False, True))


def _spire_granite_col(x, y, z, a, inner=False, scar_angles=(), crack_dist=99.0):
    """Natural pale granite VC multiplier (1.0 = full World 3 high_rock granite), with dark
    lightning scars, scorched tip, and dark fulgurite veins on the torn inner wall."""
    # Pale granite neutral variation (no red/cream paint stripes!)
    n = 0.90 + 0.14 * sky.rnd(round(x * 0.25), round(y * 0.18), round(z * 0.25))
    c = (n, n * 0.99, n * 0.97)
    # Dark scorched crown tip above y = 275 m
    if y > 275.0:
        st = max(0.0, min(1.0, (y - 275.0) / 60.0))
        scorch = 0.14 + 0.08 * math.sin(a * 5.0 + y * 0.15)
        c = lerp(c, (scorch, scorch * 0.96, scorch * 0.94), st * 0.88)
    # Black branching lightning scars running beside the conductor (y = 110 .. 330)
    for sa in scar_angles:
        if 95.0 < y < 332.0:
            da = abs(((a - sa) + math.pi) % TAU - math.pi)
            branch = 0.06 * math.sin(y * 0.19 + sa * 3.0) + 0.04 * math.cos(y * 0.43)
            if abs(da - abs(branch)) < 0.095:
                c = lerp(c, (0.07, 0.065, 0.07), 0.90)
            elif abs(da - abs(branch)) < 0.18:
                c = lerp(c, (0.28, 0.26, 0.25), 0.65)
    # Torn inner face: darker fractured granite with branching black-glass lightning trunk in VC!
    if inner:
        c = lerp(c, (0.48, 0.47, 0.46), 0.65)
        trunk_z = 2.8 * math.sin(y * 0.031 + 0.5) + 1.4 * math.cos(y * 0.089)
        dz = abs(z - trunk_z)
        if dz < 1.15:
            c = (0.045, 0.04, 0.06)
        elif dz < 2.2:
            c = lerp(c, (0.14, 0.13, 0.16), 0.82)
        # Side branches fanning across the torn fracture plane
        b_wave = abs(((z - trunk_z) - (y % 42.0 - 21.0) * 0.45))
        if b_wave < 0.85 and (int(y / 21.0) % 2 == 0):
            c = (0.055, 0.05, 0.075)
    # Subtle soot darkening along outer crack lip (x ≈ 0)
    if not inner and crack_dist < 1.1:
        c = lerp(c, (0.18, 0.17, 0.18), (1.0 - crack_dist / 1.1) * 0.55)
    return c


def _spire_half_shell(gr, side_sign, ys, sides_half, scar_angles):
    """Build one watertight vertical half (x <= 0 for side_sign=-1, x >= 0 for side_sign=+1)
    with fluted pale granite outside and ragged torn fracture wall inside x = 0."""
    # Angles span [0 .. pi] for right (+1) and [-pi .. 0] for left (-1), so sin(a) matches side_sign.
    a_vals = [(side_sign * math.pi * i / sides_half) for i in range(sides_half + 1)]
    outer_rings = []
    inner_col_rings = []
    for y in ys:
        oring = []
        iring = []
        r_base = spire_r(y)
        for i, a in enumerate(a_vals):
            edge_lock = (i == 0 or i == sides_half)
            flute = 0.0 if edge_lock else spire_flute(a, y)
            # Subtle chipped stone notch beside upper lightning scars
            chip = 0.0
            if not edge_lock and y > 130.0:
                for sa in scar_angles:
                    da = abs(((a - sa) + math.pi) % TAU - math.pi)
                    if da < 0.22:
                        chip = 0.06 * (1.0 - da / 0.22) * (0.6 + 0.4 * math.sin(y * 0.17))
            r = r_base * (1.0 - flute - chip)
            # Keep seam vertices straight on x = 0 so the closed halves meet tightly!
            px = 0.0 if edge_lock else r * math.sin(a)
            pz = r * math.cos(a)
            oring.append((px, y, pz))
        # Inner split column connecting z = +r_base (i=sides_half for +1) back to z = -r_base
        n_in = 4
        z_hi = oring[-1][2]
        z_lo = oring[0][2]
        for j in range(1, n_in):
            t = j / float(n_in)
            pz = z_hi + (z_lo - z_hi) * t
            # Ragged inward fracture depth up to 0.6 m (tapered to 0 at y = 38 / 330 edges)
            jag = 0.12 + 0.46 * (0.5 + 0.5 * math.sin(y * 0.29 + pz * 0.37 + side_sign))
            px = side_sign * jag
            iring.append((px, y, pz))
        outer_rings.append(oring)
        inner_col_rings.append(iring)

    # Outer curved granite faces
    for k in range(len(ys) - 1):
        ym = 0.5 * (ys[k] + ys[k + 1])
        for i in range(sides_half):
            am = 0.5 * (a_vals[i] + a_vals[i + 1])
            p0, p1 = outer_rings[k][i], outer_rings[k][i + 1]
            p2, p3 = outer_rings[k + 1][i + 1], outer_rings[k + 1][i]
            cx = 0.25 * (p0[0] + p1[0] + p2[0] + p3[0])
            cz = 0.25 * (p0[2] + p1[2] + p2[2] + p3[2])
            c = _spire_granite_col(cx, ym, cz, am, inner=False, scar_angles=scar_angles, crack_dist=abs(cx))
            gr.poly([p0, p1, p2, p3], c, inside=(side_sign * 2.0, ym, 0.0))

    # Torn inner fracture wall closing plane x ≈ 0
    for k in range(len(ys) - 1):
        ym = 0.5 * (ys[k] + ys[k + 1])
        r0_seam = [outer_rings[k][-1]] + inner_col_rings[k] + [outer_rings[k][0]]
        r1_seam = [outer_rings[k + 1][-1]] + inner_col_rings[k + 1] + [outer_rings[k + 1][0]]
        for j in range(len(r0_seam) - 1):
            p0, p1 = r0_seam[j], r0_seam[j + 1]
            p2, p3 = r1_seam[j + 1], r1_seam[j]
            cz = 0.25 * (p0[2] + p1[2] + p2[2] + p3[2])
            c = _spire_granite_col(0.0, ym, cz, 0.0, inner=True)
            gr.poly([p0, p1, p2, p3], c, inside=(side_sign * 4.0, ym, cz))

    # Half top cap up to SPIRE_TOP (342 m) — dark scorched granite
    top_y = ys[-1]
    cap_col = (0.17, 0.16, 0.16)
    lip_pts = [(0.0 if (i == 0 or i == sides_half) else 11.4 * math.sin(a), top_y + 4.0, 11.4 * math.cos(a))
               for i, a in enumerate(a_vals)]
    crn_pts = [(0.0 if (i == 0 or i == sides_half) else 7.0 * math.sin(a), SPIRE_TOP, 7.0 * math.cos(a))
               for i, a in enumerate(a_vals)]
    for i in range(sides_half):
        gr.poly([outer_rings[-1][i], outer_rings[-1][i + 1], lip_pts[i + 1], lip_pts[i]], cap_col, inside=(side_sign * 2.0, top_y + 2.0, 0.0))
        gr.poly([lip_pts[i], lip_pts[i + 1], crn_pts[i + 1], crn_pts[i]], cap_col, inside=(side_sign * 2.0, top_y + 8.0, 0.0))
    # Close inner top cap seam & crown flat lid
    gr.poly([outer_rings[-1][-1], outer_rings[-1][0], lip_pts[0], lip_pts[-1]], (0.12, 0.11, 0.12), inside=(side_sign * 3.0, top_y + 2.0, 0.0))
    gr.poly([lip_pts[-1], lip_pts[0], crn_pts[0], crn_pts[-1]], (0.12, 0.11, 0.12), inside=(side_sign * 3.0, top_y + 8.0, 0.0))
    gr.poly(crn_pts, (0.14, 0.13, 0.14), up=UP)
    # Close bottom flat cap at y = 38.0 so tilted halves look solid from below!
    gr.poly(list(reversed(outer_rings[0])), (0.42, 0.41, 0.40), up=(0.0, -1.0, 0.0))


def _spire_broken_band(hw, y, r, side_sign, wedges=True):
    """Broken forged iron compression band wrapping one half, ending cleanly short of x = 0."""
    iron_col = lerp(col("iron"), col("cream"), 0.24)
    iron_hi = lerp(col("iron"), col("cream"), 0.36)
    a0 = side_sign * 0.05
    a1 = side_sign * (math.pi - 0.05)
    lo_a, hi_a = min(a0, a1), max(a0, a1)
    annulus(hw, (0.0, 0.0), r - 0.45, r + 0.36, y - 0.38, y + 0.38, 12, lambda i: iron_col if i % 3 else iron_hi,
            arc=(lo_a, hi_a), sides=True)
    if wedges:
        timber_w = lerp(col("timber_lt"), col("cream"), 0.18)
        for k in (1, 4, 7, 10):
            ang = lo_a + (hi_a - lo_a) * (k / 11.0)
            wx, wz = (r + 0.06) * math.sin(ang), (r + 0.06) * math.cos(ang)
            box(hw, (wx - 0.26, y - 0.56, wz - 0.26), (wx + 0.26, y + 0.62, wz + 0.26), timber_w)


def _spire_foot_and_hardware(foot_gr):
    """1-draw natural granite foot (y = -2..38 m) with talus boulders <= 16.8 m and
    lower iron band/ladder/conductor marks painted directly in vertex colour."""
    sides = 24
    ys = [-2.0, 0.0, 4.0, 8.0, 14.0, 20.0, 26.0, 32.0, 38.0]
    rings = []
    for y in ys:
        flare = 1.65 * max(0.0, 1.0 - (y + 2.0) / 14.0) ** 1.6
        ring = []
        for i in range(sides):
            a = TAU * i / sides
            fl = 0.04 * (0.5 + 0.5 * math.sin(7 * a + 0.05 * y))
            r = min(SPIRE_WAIST + flare * 0.0, SPIRE_WAIST * (1.0 - fl))
            if y < 6.0:
                # Subtle root shoulder up to 16.4 m right at ground datum, well inside 17.0 m clearance!
                r = min(16.4, SPIRE_WAIST * (1.0 - fl) + 1.45 * max(0.0, 1.0 - max(0.0, y) / 6.0))
            ring.append((r * math.sin(a), y, r * math.cos(a)))
        rings.append(ring)
    iron_vc = (0.28, 0.26, 0.25)
    copper_vc = (0.72, 0.48, 0.28)
    timber_vc = (0.48, 0.36, 0.25)
    cond_a = math.pi - 0.52   # right half (-Z visible)
    ladd_a = -math.pi + 0.58  # left half (-Z visible)
    for k in range(len(ys) - 1):
        ym = 0.5 * (ys[k] + ys[k + 1])
        is_band = (13.0 < ym < 15.0) or (25.0 < ym < 27.0)
        for i in range(sides):
            m = (i + 1) % sides
            am = TAU * (i + 0.5) / sides
            p0, p1, p2, p3 = rings[k][i], rings[k][m], rings[k + 1][m], rings[k + 1][i]
            cx = 0.25 * (p0[0] + p1[0] + p2[0] + p3[0])
            c = _spire_granite_col(cx, ym, 0.25 * (p0[2] + p1[2] + p2[2] + p3[2]), am, inner=False, crack_dist=abs(cx))
            if is_band:
                c = iron_vc
            elif abs(((am - cond_a) + math.pi) % TAU - math.pi) < 0.08:
                c = copper_vc
            elif abs(((am - ladd_a) + math.pi) % TAU - math.pi) < 0.09:
                c = timber_vc
            foot_gr.poly([p0, p1, p2, p3], c, inside=(0.0, ym, 0.0))
    foot_gr.poly(rings[-1], (0.46, 0.45, 0.44), up=UP)
    # Fallen natural angular granite talus blocks around the foot (ALL strictly <= 16.8 m radius!).
    for k in range(14):
        a = TAU * (k + 0.35 * sky.rnd(k, 91)) / 14.0
        # Keep natural gap clear right at x = 0 crack seams (-Z and +Z)
        if abs(math.sin(a)) < 0.14:
            continue
        r_blk = 14.6 + 1.2 * sky.rnd(k, 92)
        sx = 0.9 + 0.9 * sky.rnd(k, 93)
        sy = 0.8 + 1.8 * sky.rnd(k, 94)
        sz = 0.9 + 1.0 * sky.rnd(k, 95)
        shade_k = 0.86 + 0.16 * sky.rnd(k, 96)
        foot_gr.chunk((r_blk * math.sin(a), sy * 0.32 - 0.3, r_blk * math.cos(a)), (sx, sy, sz),
                      a + sky.rnd(k, 97), 810 + k, (shade_k, shade_k * 0.99, shade_k * 0.97), jitter=0.22, top=0.72)


def build_spire():
    # Exact 6-draw contract:
    #   landmark_spire_foot (1: elastomer granite VC)
    #   landmark_spire_left (2: elastomer granite VC + steel hardware VC), pivot (-15, 38, 0)
    #   landmark_spire_right (2: elastomer granite VC + steel hardware VC), pivot (+15, 38, 0)
    #   landmark_spire_crack (1: strike_glass, UV.y 0..1), origin (0, 0, 0)
    foot_v = View("landmark_spire_foot")
    left_v = View("landmark_spire_left")
    right_v = View("landmark_spire_right")
    crack_v = View("landmark_spire_crack")
    mid, far = View("landmark_spire_mid"), View("landmark_spire_far")
    colm = sky.Surf("landmark_spire-col-col")

    _spire_foot_and_hardware(foot_v["elastomer"])

    ys_up = [38.0, 50.0, 62.0, 76.0, 92.0, 110.0, 128.0, 148.0, 168.0, 188.0, 208.0, 228.0, 248.0, 268.0, 288.0, 308.0, 322.0, 330.0]
    cond_a = math.pi - 0.52   # right half (x > 0, z < 0 facing arriving player!)
    ladd_a = -math.pi + 0.58  # left half (x < 0, z < 0 facing arriving player!)
    right_scars = (cond_a + 0.14, cond_a - 0.18, 1.35)
    left_scars = (-1.15, -2.10)

    _spire_half_shell(left_v["elastomer"], -1.0, ys_up, 10, left_scars)
    _spire_half_shell(right_v["elastomer"], +1.0, ys_up, 10, right_scars)

    # Broken iron compression bands with wedges on BOTH halves (stop short of x = 0 crack!)
    for by in (46.0, 78.0, 112.0, 152.0, 192.0, 232.0, 272.0, 308.0, 326.0):
        rr = spire_r(by)
        _spire_broken_band(left_v["steel"], by, rr, -1.0, wedges=(by < 290.0))
        _spire_broken_band(right_v["steel"], by, rr, +1.0, wedges=(by < 290.0))

    # Timber ladder with 4 rest platforms wholly on LEFT half (x < -1.0, NEVER crosses x = 0!).
    timber_col = lerp(col("timber"), col("cream"), 0.16)
    timber_dk = lerp(col("timber_dk"), col("cream"), 0.12)
    iron_col = lerp(col("iron"), col("cream"), 0.28)
    sl, cl = math.sin(ladd_a), math.cos(ladd_a)
    tlx, tlz = cl, -sl
    for k in range(len(ys_up) - 2):
        y0, y1 = ys_up[k], ys_up[k + 1]
        r0, r1 = spire_r(y0) + 0.72, spire_r(y1) + 0.72
        for off in (-0.42, 0.42):
            p0 = (r0 * sl + tlx * off, y0, r0 * cl + tlz * off)
            p1 = (r1 * sl + tlx * off, y1, r1 * cl + tlz * off)
            beam(left_v["steel"], p0, p1, 0.20, 0.20, timber_col)
        # Timber rungs spaced cleanly along the exact straight chord between p0 and p1 (zero L35 gaps!)
        n_rungs = 4
        for ri in range(n_rungs):
            t = (ri + 0.5) / n_rungs
            yr = y0 + (y1 - y0) * t
            rr = r0 + (r1 - r0) * t
            beam(left_v["steel"], (rr * sl - tlx * 0.54, yr, rr * cl - tlz * 0.54),
                 (rr * sl + tlx * 0.54, yr, rr * cl + tlz * 0.54), 0.14, 0.14, timber_dk)
        # Iron stand-off bracket spanning deep into granite and completely through both ladder rails
        beam(left_v["steel"], ((r0 - 2.6) * sl, y0, (r0 - 2.6) * cl), ((r0 + 0.22) * sl, y0, (r0 + 0.22) * cl), 0.30, 0.28, iron_col)
        beam(left_v["steel"], ((r0 + 0.05) * sl - tlx * 0.52, y0, (r0 + 0.05) * cl - tlz * 0.52),
             ((r0 + 0.05) * sl + tlx * 0.52, y0, (r0 + 0.05) * cl + tlz * 0.52), 0.24, 0.22, iron_col)
    for py in (92.0, 158.0, 224.0, 290.0):
        rp = spire_r(py) + 0.45
        pc = (rp * sl, py, rp * cl)
        obox(left_v["steel"], (pc[0] + sl * 0.75, py, pc[2] + cl * 0.75), (1.45, 0.18, 1.05), yawed(ladd_a), timber_dk)
        # Diagonal knee brace under platform
        beam(left_v["steel"], ((rp - 0.8) * sl, py - 2.6, (rp - 0.8) * cl),
             ((rp + 1.15) * sl, py - 0.12, (rp + 1.15) * cl), 0.22, 0.22, timber_col)

    # Copper conductor as thick as a leg (0.48 m dia!) in iron clamps wholly on RIGHT half (x > 1.0!).
    copper_col = col("copper")
    sc, cc = math.sin(cond_a), math.cos(cond_a)
    for k in range(len(ys_up) - 1):
        y0, y1 = ys_up[k], ys_up[k + 1]
        r0, r1 = spire_r(y0) + 0.52, spire_r(y1) + 0.52
        tube(right_v["steel"], (r0 * sc, y0, r0 * cc), (r1 * sc, y1, r1 * cc), 0.24, 6, copper_col)
        if k % 2 == 0:
            # Forged iron stand-off clamp holding conductor tight against the granite
            beam(right_v["steel"], ((r0 - 0.85) * sc, y0, (r0 - 0.85) * cc),
                 ((r0 + 0.28) * sc, y0, (r0 + 0.28) * cc), 0.34, 0.32, iron_col)
    # Lightning rod tip rising cleanly from the copper conductor on right side
    rt = spire_r(330.0) + 0.45
    tube(right_v["steel"], (rt * sc, 330.0, rt * cc), (rt * sc * 0.72, SPIRE_TOP + 1.5, rt * cc * 0.72), 0.22, 6, copper_col, r2=0.06)

    # 8 leg-thick earth cables: 4 rigidly in LEFT hardware, 4 rigidly in RIGHT hardware (r <= 16.6 m!).
    for half_view, angles in ((left_v, (-2.68, -2.02, -1.24, -0.46)), (right_v, (0.46, 1.24, 2.02, 2.68))):
        for a in angles:
            sa, ca = math.sin(a), math.cos(a)
            p_in = (15.45 * sa, 46.0, 15.45 * ca)
            p_out = (16.60 * sa, -0.6, 16.60 * ca)
            box(half_view["steel"], (15.0 * sa - 0.38, 45.4, 15.0 * ca - 0.38),
                (15.85 * sa + 0.38, 46.6, 15.85 * ca + 0.38), iron_col)
            tube(half_view["steel"], p_in, p_out, 0.23, 6, iron_col)

    # Ragged strike_glass crack seam running y = 0 .. 330 in plane x = 0, visible on BOTH -Z and +Z!
    sg = crack_v["strike_glass"]
    c_ys = [0.0, 14.0, 28.0, 38.0, 56.0, 78.0, 102.0, 128.0, 156.0, 184.0, 212.0, 240.0, 268.0, 296.0, 318.0, 330.0]
    glass_col = (0.06, 0.05, 0.10)
    for k in range(len(c_ys) - 1):
        y0, y1 = c_ys[k], c_ys[k + 1]
        for z_sign in (-1.0, 1.0):
            wx0 = 0.42 * math.sin(y0 * 0.075 + z_sign * 0.9)
            wx1 = 0.42 * math.sin(y1 * 0.075 + z_sign * 0.9)
            z0 = z_sign * (spire_r(y0) + 0.22)
            z1 = z_sign * (spire_r(y1) + 0.22)
            hw_c = 0.36
            sg.poly([(wx0 - hw_c, y0, z0), (wx0 + hw_c, y0, z0), (wx1 + hw_c, y1, z1), (wx1 - hw_c, y1, z1)],
                    glass_col, inside=(0.0, 0.5 * (y0 + y1), 0.0))

    # Collider EXACTLY unchanged!
    cys = [-2.0, 60.0, 90.0, 120.0, 160.0, 200.0, 240.0, 280.0, 330.0]
    rings = [circle((0.0, 0.0), spire_r(y), y, 12) for y in cys]
    for k in range(len(cys) - 1):
        colm.ring_solid(rings[k], rings[k + 1], col("sandstone"), caps=(k == 0, False))
    colm.ring_solid(rings[-1], circle((0.0, 0.0), 7.0, SPIRE_TOP, 12), col("caprock"), caps=(False, True))

    # Mid & far stay in ONE piece, recoloured to pale granite + scorched tip!
    top_m = spire_shaft(mid["elastomer"], 16, [-2.0] + [16.0 * k for k in range(0, 21)] + [330.0], flutes=False,
                        colour=lambda k, n: (0.18, 0.17, 0.17) if k >= 18 else (0.86, 0.85, 0.83))
    spire_cap(mid["elastomer"], 16, top_m, (0.16, 0.15, 0.16))
    top_f = spire_shaft(far["elastomer"], 10, [-2.0, 30.0, 60.0, 90.0, 120.0, 160.0, 200.0, 240.0, 280.0, 310.0, 330.0], flutes=False,
                        colour=lambda k, n: (0.18, 0.17, 0.17) if k >= 8 else (0.86, 0.85, 0.83))
    spire_cap(far["elastomer"], 10, top_f, (0.16, 0.15, 0.16))

    # Subtle granite detail shells (no red/cream paint!)
    s1, s2 = sky.Surf("landmark_spire_detail1"), sky.Surf("landmark_spire_detail2")
    for k in range(28):
        a = TAU * rnd(k, 21)
        sz = 0.32 + 0.45 * rnd(k, 22)
        r = SPIRE_WAIST - sz - 0.15
        s1.chunk((r * math.sin(a), -0.5, r * math.cos(a)), (sz, sz * 0.7, sz), a, 500 + k, (0.84, 0.83, 0.81), jitter=0.2, top=0.7)
    for k in range(18):
        a = TAU * rnd(k, 31)
        y1 = 58.0 - 20.0 * rnd(k, 32)
        y0 = 2.0 + 10.0 * rnd(k, 33)
        w = 0.18 + 0.28 * rnd(k, 34)
        pts = []
        for y, ww in ((y0, w), (y0, -w), (y1, -w), (y1, w)):
            r = spire_r(y) + 0.04
            aa = a + ww / r
            pts.append((r * math.sin(aa), y, r * math.cos(aa)))
        s2.poly(pts, (0.72, 0.71, 0.69), inside=(0.0, (y0 + y1) / 2, 0.0))

    empties = {"sight_top": (0.0, SPIRE_TOP, 0.0), "beam_root": (0.0, SPIRE_TOP, 0.0), "warden_anchor": SPIRE_PERCHES[0]}
    for i, p in enumerate(SPIRE_PERCHES, start=1):
        empties["perch_%d" % i] = p
    return {
        "base": View("none"),
        "exempt": View("none"),
        "col": colm,
        "replace_base": True,
        "soft": False,
        "nodes": [
            (foot_v, (0.0, 0.0, 0.0)),
            (left_v, (-15.0, 38.0, 0.0)),
            (right_v, (15.0, 38.0, 0.0)),
            (crack_v, (0.0, 0.0, 0.0)),
        ],
        "empties": empties,
        "mid": mid,
        "far": far,
        "shells": (s1, s2),
        "shell_slot": "elastomer",
        "clear": CLEAR,
    }


GATE_TOWER = (12.4, 27.0)
GATE_HALF_Z = 7.0
GATE_LEVELS = (0.0, 12.0, 24.0, 36.0, 48.0, 60.0, 72.0, 84.0)
GATE_ARCH_Y = 31.0
GATE_BEAM_Y = 88.6
GATE_WHEEL_R = 8.0
GATE_WHEEL_Y = 101.0
GATE_WHEEL_X = 9.5
BRICK, BRICK_DK, BRICK_LT = "7b5a49", "5b443b", "94735f"


def gate_tower_box(sx, y):
    """The plan of a tower at height y: its inner side stands straight, the other three lean in."""
    t = max(0.0, y) / GATE_LEVELS[-1]
    x0, x1 = GATE_TOWER[0], GATE_TOWER[1] - 5.0 * t
    hz = GATE_HALF_Z - 1.6 * t
    return (min(sx * x0, sx * x1), max(sx * x0, sx * x1), -hz, hz)


def gate_ring(sx, y, out=0.0):
    x0, x1, z0, z1 = gate_tower_box(sx, y)
    return [(x0 - out, y, z0 - out), (x1 + out, y, z0 - out), (x1 + out, y, z1 + out), (x0 - out, y, z1 + out)]


def gate_arch(s, half, y, rise, thick, hz, n, color):
    """A round-headed arch between the two towers, one block to each of its n stones."""
    at = lambda a, r: (math.cos(a) * (half + r), y + math.sin(a) * (rise + r))
    for i in range(n):
        a0, a1 = math.pi * i / n, math.pi * (i + 1) / n
        ring = [at(a0, 0.0), at(a0, thick), at(a1, thick), at(a1, 0.0)]
        s.ring_solid([(x, h, -hz) for x, h in ring], [(x, h, hz) for x, h in ring], shade(color, 1.0, (i, 71), 0.12))


def build_ridge_gate():
    """Two brick towers either side of the way through the ridge, a raised gate between them and its two rope wheels on top.
    Nothing stands in the way itself: |x| < 12 under y 31 is open."""
    rid = "landmark_ridge_gate"
    base, mid, far = View(rid), View(rid + "_mid"), View(rid + "_far")
    colm = sky.Surf(rid + "-col-col")
    st, br = base["steel"], base["stone"]
    iron, hi = col("iron"), col("iron_hi")
    top = GATE_LEVELS[-1]
    s1, s2 = sky.Surf(rid + "_detail1"), sky.Surf(rid + "_detail2")
    for sx in (-1, 1):
        colm.ring_solid(gate_ring(sx, -3.0), gate_ring(sx, top), col(BRICK))
        for view in (mid, far):
            view["stone"].ring_solid(gate_ring(sx, -3.0), gate_ring(sx, top), col(BRICK), (False, True))
        for k in range(len(GATE_LEVELS) - 1):
            y0, y1 = GATE_LEVELS[k], GATE_LEVELS[k + 1]
            for m in range(3):
                a, b = y0 + (y1 - y0) * m / 3 - (3.0 if k + m == 0 else 0.0), y0 + (y1 - y0) * (m + 1) / 3
                br.ring_solid(gate_ring(sx, a), gate_ring(sx, b), shade((BRICK, BRICK_LT, BRICK)[m], 1.0 - 0.035 * k, (k, m, sx, 5), 0.09), (False, False))
            br.ring_solid(gate_ring(sx, y1 - 1.0, 0.45), gate_ring(sx, y1, 0.45), shade(BRICK_DK, 1.0, (k, sx, 6), 0.08))
            belt = gate_ring(sx, y0 + 6.0, 0.28), gate_ring(sx, y0 + 6.7, 0.28)
            st.ring_solid(belt[0], belt[1], iron)
            if k % 2 == 0:
                mid["steel"].ring_solid(gate_ring(sx, y1 - 1.4, 0.5), gate_ring(sx, y1, 0.5), iron)
            x0, x1, z0, z1 = gate_tower_box(sx, y0 + 6.0)
            cx = (x0 + x1) / 2
            if 0 < k < 6:
                # A blind flue mouth in the face the way in looks at, and in the one behind.
                for z in (z0 - 0.1, z1 + 0.1):
                    n = (0.0, 0.0, -1.0 if z < 0 else 1.0)
                    arch = [(cx - 1.7, y0 + 2.2, z), (cx + 1.7, y0 + 2.2, z)] + [
                        (cx + 1.7 * math.cos(a), y0 + 5.0 + 1.7 * math.sin(a), z) for a in (0.0, 0.6, 1.2, 1.94, 2.54, math.pi)]
                    br.poly(arch, col("241f1d"), up=n)
                    for j in range(6):
                        a0, a1 = math.pi * j / 6, math.pi * (j + 1) / 6
                        pts = [(cx + r * math.cos(a), y0 + 5.0 + r * math.sin(a), z + n[2] * 0.12) for a, r in ((a0, 1.7), (a0, 2.5), (a1, 2.5), (a1, 1.7))]
                        br.poly(pts, shade(BRICK_LT, 1.05, (j, k, 8), 0.08), up=n)
        # The crown: three courses stepping out, then four short chimneys.
        for m, out in enumerate((0.8, 1.5, 2.1)):
            br.ring_solid(gate_ring(sx, top + m * 1.2, out), gate_ring(sx, top + m * 1.2 + 1.2, out), shade((BRICK_DK, BRICK, BRICK_LT)[m], 1.0, (m, sx, 9), 0.05))
        x0, x1, z0, z1 = gate_tower_box(sx, top)
        outer = x1 - 2.4 if sx > 0 else x0 + 2.4
        for z in (-2.7, 2.7):
            frustum(br, (outer, z), 1.7, 1.2, top + 3.6, top + 13.0, 10, shade(BRICK, 0.95, (z, sx), 0.06))
            frustum(br, (outer, z), 1.6, 1.6, top + 12.4, top + 13.6, 10, col(BRICK_DK))
            frustum(mid["stone"], (outer, z), 1.7, 1.2, top + 3.6, top + 13.6, 6, col(BRICK))
            frustum(far["stone"], (outer, z), 1.8, 1.4, top, top + 13.6, 4, col(BRICK))
        for view in (mid, far):
            view["stone"].ring_solid(gate_ring(sx, top, 1.6), gate_ring(sx, top + 3.6, 2.1), col(BRICK_DK))
        # Buttress on the bank side, and its cap.
        bx = GATE_TOWER[1] - 1.0
        br.ring_solid([(sx * bx, -3.0, -3.4), (sx * (bx + 7.0), -3.0, -3.4), (sx * (bx + 7.0), -3.0, 3.4), (sx * bx, -3.0, 3.4)],
                      [(sx * (bx - 3.2), 44.0, -2.2), (sx * (bx - 1.0), 44.0, -2.2), (sx * (bx - 1.0), 44.0, 2.2), (sx * (bx - 3.2), 44.0, 2.2)], col(BRICK_DK))
        # Guide rails the gate runs in, and a ladder up the inner face.
        for z in (-3.0, 3.0):
            beam(st, (sx * 12.1, 28.0, z), (sx * 12.1, top, z), 0.5, 0.5, hi, caps=False)
        beam(s1, (sx * 17.0, 2.0, -GATE_HALF_Z - 0.5), (sx * 17.0, top, -GATE_HALF_Z + 1.2), 0.12, 0.12, hi, caps=False)
    half = GATE_TOWER[0] + 0.3
    for view, n in ((base, 18), (mid, 10), (far, 6)):
        gate_arch(view["stone"], half - 1.3, GATE_ARCH_Y, 6.0, 2.4, 5.0, n, BRICK_LT)
        box(view["stone"], (-half, GATE_ARCH_Y + 8.0, -4.4), (half, GATE_ARCH_Y + 10.5, 4.4), col(BRICK_DK))
    # The raised gate: iron bars in a frame.
    g0, g1 = GATE_ARCH_Y + 13.0, GATE_ARCH_Y + 37.0
    for view in (base, mid, far):
        s = view["steel"]
        for y in (g0, g1):
            beam(s, (-12.5, y, 0.0), (12.5, y, 0.0), 1.2, 1.2, iron)
        for x in (-11.0, 11.0):
            beam(s, (x, g0, 0.0), (x, g1, 0.0), 1.2, 1.2, iron)
        for x in ((-8.8, -6.6, -4.4, -2.2, 0.0, 2.2, 4.4, 6.6, 8.8) if view is base else (-6.6, -2.2, 2.2, 6.6)):
            beam(s, (x, g0 - (1.8 if view is base else 0.0), 0.0), (x, g1, 0.0), 0.5, 0.5, hi)
        for y in ((g0 + 6.0, g0 + 12.0, g0 + 18.0) if view is base else (g0 + 12.0,)):
            beam(s, (-11.0, y, 0.0), (11.0, y, 0.0), 0.7, 0.7, iron)
        for z in (-3.4, 3.4):
            beam(s, (-half - 3.0, GATE_BEAM_Y, z), (half + 3.0, GATE_BEAM_Y, z), 1.2, 2.6, iron)
    for k in range(9):
        x0, x1 = -half + 2 * half * k / 9, -half + 2 * half * (k + 1) / 9
        beam(st, (x0, GATE_BEAM_Y + 1.0, -3.4 if k % 2 else 3.4), (x1, GATE_BEAM_Y + 1.0, 3.4 if k % 2 else -3.4), 0.4, 0.4, hi, caps=False)
    # Bearings for the two wheels, and the ropes from each down to the gate and to a weight behind the tower.
    nodes = []
    for sx, name in ((-1, "sheave_l"), (1, "sheave_r")):
        c = (sx * GATE_WHEEL_X, GATE_WHEEL_Y, 0.0)
        view = View(name)
        wheel(view["steel"], c, (0.0, 0.0, 1.0), GATE_WHEEL_R, 0.8, 8, 28, iron, col("copper"))
        nodes.append((view, c))
        for v in (mid, far):
            n = 16 if v is mid else 10
            tube(v["steel"], (c[0], c[1], -0.4), (c[0], c[1], 0.4), GATE_WHEEL_R, n, iron)
            for z in (-3.0, 3.0):
                beam(v["steel"], (c[0], GATE_BEAM_Y, z), (c[0], GATE_WHEEL_Y, z), 0.9, 0.9, iron)
            box(v["steel"], (c[0] - 0.7, c[1] - 0.6, -3.2), (c[0] + 0.7, c[1] + 0.8, 3.2), iron)
        for z in (-2.6, 2.6):
            for dx in (-3.4, 3.4):
                beam(st, (c[0] + dx, GATE_BEAM_Y + 1.0, z), (c[0], GATE_WHEEL_Y, z), 0.7, 0.7, iron)
            box(st, (c[0] - 0.9, GATE_WHEEL_Y - 0.9, z - 0.5), (c[0] + 0.9, GATE_WHEEL_Y + 0.9, z + 0.5), col("copper"))
        for v in (base, mid):
            tube(v["steel"], (sx * 1.6, GATE_WHEEL_Y, 0.0), (sx * 1.6, g1, 0.0), 0.24, 4, col("cable"))
    for sx in (-1, 1):
        for k in range(20):
            y = 4.0 + 4.0 * k
            x0, x1, z0, _z1 = gate_tower_box(sx, y)
            box(s1, ((x0 + x1) / 2 - 1.4, y, z0 - 0.62), ((x0 + x1) / 2 + 1.4, y + 0.25, z0 - 0.1), hi)
        for k in range(46):
            y = 2.0 + 80.0 * rnd(k, sx, 41)
            x0, x1, z0, _z1 = gate_tower_box(sx, y)
            x = x0 + 1.2 + (x1 - x0 - 2.4) * rnd(k, sx, 42)
            box(s2, (x - 0.6, y, z0 - 0.12), (x + 0.6, y + 0.4, z0 + 0.3), shade(BRICK_LT, 1.05, (k, sx, 43), 0.15))
    sight = (0.0, 110.0, 0.0)
    return {"base": base, "exempt": View("none"), "col": colm, "nodes": nodes, "mid": mid, "far": far, "shells": (s1, s2),
            "shell_slot": "stone", "clear": CLEAR,
            "empties": {"sight_top": sight, "beam_root": sight, "warden_anchor": (0.0, 0.0, -60.0)}}


STATION_FOOT = (64.0, 34.0, 50.0)
STATION_TOP = (5.0, 92.0, 2.0)
STATION_STAY = (30.0, 74.0, 122.0)
STATION_WHEEL_Y = 86.0
STATION_WHEEL_R = 9.0
STATION_HOOK_Y = 47.0


def build_top_station():
    """A great frame leaning over the yard: two legs from the banks behind it, two stays to the hill, a rope wheel under its
    head and an empty hook. It stands wholly outside the yard, so the floor under it is as open as it was."""
    rid = "landmark_top_station"
    base, mid, far = View(rid), View(rid + "_mid"), View(rid + "_far")
    colm = sky.Surf(rid + "-col-col")
    st, ps = base["steel"], base["poured"]
    iron, hi = col("iron"), col("iron_hi")
    leg = lambda sx, t: vlerp((sx * STATION_FOOT[0], STATION_FOOT[1], STATION_FOOT[2]), (sx * STATION_TOP[0], STATION_TOP[1], STATION_TOP[2]), t)
    s1, s2 = sky.Surf(rid + "_detail1"), sky.Surf(rid + "_detail2")
    for sx in (-1, 1):
        foot = leg(sx, 0.0)
        lattice(st, foot, leg(sx, 1.0), 2.6, 1.5, 18, iron, chord=0.8, lace=0.34)
        lo, up = (foot[0] - 6.0, foot[1] - 12.0, foot[2] - 6.0), (foot[0] + 6.0, foot[1] + 3.0, foot[2] + 6.0)
        for view in (base, mid):
            box(view["poured"], lo, up, col("concrete_dk"))
        box(ps, (lo[0] + 1.2, up[1], lo[2] + 1.2), (up[0] - 1.2, up[1] + 1.6, up[2] - 1.2), col("concrete"))
        box(colm, lo, up, iron)
        end = (sx * STATION_STAY[0], STATION_STAY[1], STATION_STAY[2])
        lattice(st, end, leg(sx, 1.0), 1.5, 1.1, 14, iron, chord=0.5, lace=0.24)
        box(ps, vsub(end, (4.0, 9.0, 4.0)), vadd(end, (4.0, 2.0, 4.0)), col("concrete_dk"))
        beam(mid["steel"], foot, leg(sx, 1.0), 4.2, 4.2, iron)
        beam(mid["steel"], end, leg(sx, 1.0), 2.4, 2.4, iron)
        beam(far["steel"], foot, leg(sx, 1.0), 4.6, 4.6, iron)
        beam(far["steel"], end, leg(sx, 1.0), 2.8, 2.8, iron)
        for k in range(1, 18):
            p = leg(sx, k / 18)
            w = 2.6 - 1.1 * k / 18
            box(s1, vsub(p, (0.5, 0.12, w)), vadd(p, (0.5, 0.12, w)), hi)
        for k in range(40):
            p = leg(sx, 0.03 + 0.94 * k / 40)
            for z in (-2.2, 2.2):
                box(s2, vadd(p, (-0.18, -0.18, z - 0.18)), vadd(p, (0.18, 0.18, z + 0.18)), col("copper_dk"))
    for t in (0.34, 0.62, 0.84):
        for view, w in ((base, 1.1), (mid, 1.4), (far, 1.8)):
            beam(view["steel"], leg(-1, t), leg(1, t), w, w * 1.5, iron)
    for t0, t1 in ((0.34, 0.62), (0.62, 0.84)):
        for view in (base, mid):
            beam(view["steel"], leg(-1, t0), leg(1, t1), 0.7, 0.7, hi, caps=False)
            beam(view["steel"], leg(1, t0), leg(-1, t1), 0.7, 0.7, hi, caps=False)
    # The head: a deck with a rail, and a small house with a roof whose windows are dark glass.
    ty = STATION_TOP[1]
    for view in (base, mid, far):
        s = view["steel"]
        box(s, (-9.0, ty, -7.0), (9.0, ty + 1.4, 9.0), hi)
        box(s, (-5.0, ty + 1.4, -3.6), (5.0, ty + 8.0, 5.0), col("timber_dk"))
        s.ring_solid([(-6.0, ty + 8.0, -4.6), (6.0, ty + 8.0, -4.6), (6.0, ty + 8.0, 6.0), (-6.0, ty + 8.0, 6.0)],
                     [(-5.0, ty + 12.4, 0.5), (5.0, ty + 12.4, 0.5), (5.0, ty + 12.4, 0.9), (-5.0, ty + 12.4, 0.9)], iron)
    for x in (-3.2, 0.0, 3.2):
        box(base["glass"], (x - 1.0, ty + 3.2, -3.75), (x + 1.0, ty + 6.4, -3.5), col("c7bca2"))
    for k in range(10):
        x = -9.0 + 2.0 * k
        beam(s1, (x, ty + 1.4, -7.0), (x, ty + 2.9, -7.0), 0.14, 0.14, hi, caps=False)
    beam(s1, (-9.0, ty + 2.9, -7.0), (9.0, ty + 2.9, -7.0), 0.18, 0.18, hi, caps=False)
    # The wheel under the head, its rope, the block and the empty hook.
    c = (0.0, STATION_WHEEL_Y - 6.0, 0.0)
    for view in (base, mid, far):
        for x in (-1.8, 1.8):
            beam(view["steel"], (x, ty + 0.2, 0.0), (x, c[1] - 1.0, 0.0), 0.8, 0.8, iron)
        tube(view["steel"], vadd(c, (-1.9, 0.0, 0.0)), vadd(c, (1.9, 0.0, 0.0)), 0.5, 6, iron)
    wheel(st, c, (1.0, 0.0, 0.0), STATION_WHEEL_R, 0.9, 10, 30, iron, col("copper"))
    for view, n in ((mid, 16), (far, 10)):
        tube(view["steel"], vadd(c, (-0.4, 0.0, 0.0)), vadd(c, (0.4, 0.0, 0.0)), STATION_WHEEL_R, n, iron)
    for view, r in ((base, 0.2), (mid, 0.3), (far, 0.45)):
        for z in (-STATION_WHEEL_R + 0.4, STATION_WHEEL_R - 0.4):
            tube(view["steel"], (0.0, c[1], z), (0.0, STATION_HOOK_Y + 5.0, z * 0.16), r, 4, col("cable"))
        box(view["steel"], (-1.6, STATION_HOOK_Y + 1.0, -2.0), (1.6, STATION_HOOK_Y + 5.4, 2.0), col("copper_dk"))
    arc = [(0.0, STATION_HOOK_Y - 1.4 + 2.6 * math.cos(a), 2.6 * math.sin(a)) for a in [math.radians(20 + 34 * k) for k in range(7)]]
    for a, b in zip(arc, arc[1:]):
        beam(st, a, b, 0.9, 0.9, iron)
    sight = (0.0, 104.0, 0.0)
    return {"base": base, "exempt": View("none"), "col": colm, "nodes": [], "mid": mid, "far": far, "shells": (s1, s2),
            "shell_slot": "steel", "clear": CLEAR,
            "empties": {"sight_top": sight, "beam_root": sight, "warden_anchor": (24.0, 10.0, -26.0)}}


BUILDERS = {
    "landmark_dam": build_dam,
    "landmark_penstock_tower": build_penstock_tower,
    "landmark_headframe": build_headframe,
    "landmark_sinkhole": build_sinkhole,
    "landmark_sky_island": build_sky_island,
    "landmark_spire": build_spire,
    "landmark_ridge_gate": build_ridge_gate,
    "landmark_top_station": build_top_station,
}


def all_views(spec):
    out = [spec["base"], spec["exempt"], spec["col"], spec["mid"], spec["far"], *spec["shells"]]
    out += [v for v, _ in spec["nodes"]]
    return out


def node_world_verts(spec):
    """Every drawn and collider vertex of the base GLB, moving nodes included, in the landmark's local frame."""
    for view, origin in spec["nodes"]:
        for s, _ in view.surfs():
            for v in s.v:
                yield v


def check_clear(rid, spec):
    """No base geometry within spec['clear'] of warden_anchor, except the cradle, flush decking and the tether."""
    anchor = spec["empties"]["warden_anchor"]
    lim = spec["clear"]
    pool = list(verts_of([spec["base"], spec["col"]]))
    pool += [v for view, _ in spec["nodes"] if view.name.startswith("gate") for s, _ in view.surfs() for v in s.v]
    if rid == "landmark_sky_island":
        pool = [v for v in pool if vlen(vsub(v, ISLE_TIP)) > 1e-6]
    worst = min(vlen(vsub(v, anchor)) for v in pool)
    assert worst >= lim - 1e-6, (rid, "geometry inside the warden clear volume", round(worst, 3), lim)
    return round(worst, 3)


def check_card(rid, spec):
    """Each card's own pins (LANDMARK-CARDS.md 'Test that pins it') that the recipe can prove from its geometry."""
    every = list(verts_of(all_views(spec))) + list(node_world_verts(spec))
    out = {}
    if rid == "landmark_dam":
        colv = spec["col"].v
        low = [v for v in colv if v[1] < 30.0 - 1e-6 and abs(v[0]) <= DAM_CHORD]
        assert not low, (rid, "collider below y 30 inside the chord", low[:3])
        gap = min(abs(v[0]) for v in colv if v[2] > -40.0 and DAM_PLATEAU - 1e-6 <= v[1] < 137.7 and abs(v[0]) < DAM_CANYON - 1.0)
        assert gap >= DAM_TOWER[0] - 1e-6, (rid, "tower gap", gap)
        rail = [v for v in colv if -38.0 < v[2] < -34.0 and 100.0 < v[1] < 104.0 and abs(v[0]) < 150.0]
        assert not rail, (rid, "collider over the crest_rail line", rail[:3])
        out["tower_gap_m"] = round(2 * gap, 3)
        names = [v.name for v, _ in spec["nodes"]]
        assert names == ["gate_l", "gate_r"], names
    if rid == "landmark_headframe":
        hw, y0, y1 = PIT_WELL
        inside = [v for v in every if abs(v[0]) < hw and abs(v[2]) < hw and y0 < v[1] < y1]
        assert not inside, (rid, "geometry in the hive well", inside[:3])
        assert min(v[1] for v in spec["col"].v) <= -2.0, (rid, "legs do not reach the ground")
        c, ax, aw, hl, hw, roof = pit_house()
        d0, d1, hq, floor = PIT_SLOT
        for s, end in zip((-1, 1), pit_rope_ends()):
            rel = vsub(end, c)
            d, q = -sky.dot(rel, PIT_ROPE), sky.dot(rel, PIT_PERP)
            assert abs(d - d0) < 1e-6 and abs(q) < hq and floor < end[1] < roof, (rid, "rope end off the drum wall", d, q, end)
            top = vadd(vadd((0.0, PIT_WHEEL_Y, 0.0), PIT_PERP, s * 3.5), PIT_ROPE, PIT_WHEEL_R - 0.3)
            for k in range(1, 401):
                p = vlerp(end, top, k / 400)
                r = vsub(p, c)
                over = abs(sky.dot(r, ax)) <= hl and abs(sky.dot(r, aw)) <= hw
                in_slot = d0 <= -sky.dot(r, PIT_ROPE) <= d1 and abs(sky.dot(r, PIT_PERP)) < hq
                assert not over or in_slot or p[1] >= roof, (rid, "rope through the hoist house roof", p)
    if rid == "landmark_sinkhole":
        r, ya, yb = SINK_POOL
        inside = [v for v in every if math.hypot(v[0], v[2]) < r and ya < v[1] < yb]
        assert not inside, (rid, "geometry in the pool cylinder", inside[:3])
        deck = max(v[1] for s, _ in spec["exempt"].surfs() for v in s.v)
        assert deck <= SINK_FLOOR + FLUSH, (rid, "ring deck not flush", deck)
        assert all(v[0] > 88.0 or v[0] < -123.0 for v in spec["col"].v), (rid, "the sinkhole collides only at the headgear and its side walls")
        lane = [v for v in every if SINK_RING[0] < math.hypot(v[0], v[2]) < SINK_RING[1] and SINK_FLOOR + 0.2 < v[1] < SINK_LANE_TOP]
        assert not lane, (rid, "geometry in the ring lane under its clear height", lane[:3])
        out["ring_deck_proud_m"] = round(deck - SINK_FLOOR, 3)
    if rid == "landmark_sky_island":
        tip, piv = spec["empties"]["tip"], spec["empties"]["pivot"]
        assert vlen(piv) < 1e-9 and abs(piv[1] - tip[1] - ISLE_PIVOT) <= 0.5, (rid, tip, piv)
        assert min(v[1] for v in spec["col"].v) > ISLE_TIP[1] + 40.0, (rid, "base collider reaches the moving tip")
    if rid == "landmark_spire":
        colv = spec["col"].v + list(verts_of([spec["base"]]))
        waist = max(math.hypot(v[0], v[2]) for v in colv if v[1] < 60.0)
        assert waist <= SPIRE_WAIST + 1e-6, (rid, "waist", waist)
        worst = 1e9
        for i in range(3):
            a, b = SPIRE_PERCHES[i], SPIRE_PERCHES[(i + 1) % 3]
            for k in range(61):
                t = k / 60
                p = (a[0] + (b[0] - a[0]) * t, a[1] + SPIRE_ARC_RISE * math.sin(math.pi * t), a[2] + (b[2] - a[2]) * t)
                near = [v for v in spec["col"].v if abs(v[1] - p[1]) < 70.0]
                worst = min(worst, math.hypot(p[0], p[2]) - max(spire_r(p[1]), max(math.hypot(v[0], v[2]) for v in near if v[1] <= 60.0)))
        assert worst >= SPIRE_ARC_CLEAR, (rid, "flight arc clearance", worst)
        out["waist_r_m"] = round(waist, 3)
        out["arc_clear_m"] = round(worst, 3)
    if rid == "landmark_ridge_gate":
        way = [v for v in every if abs(v[0]) < GATE_TOWER[0] - 1.6 and v[1] < GATE_ARCH_Y]
        assert not way, (rid, "geometry in the way through", way[:3])
    if rid == "landmark_top_station":
        yard = [v for v in every if math.hypot(v[0], v[2]) < 60.0 and v[1] < STATION_HOOK_Y - 5.0]
        assert not yard, (rid, "geometry over the yard floor", yard[:3])
    if rid == "landmark_penstock_tower":
        F = FRAMES[rid]
        for wx, wz in FLUME_LINE_CROSSINGS:
            p = F.local(wx, 0.0, wz)
            near = min(math.hypot(v[0] - p[0], v[2] - p[2]) for v in spec["col"].v if v[1] < 6.0)
            assert near >= 12.0, (rid, "parapet near a line crossing", (wx, wz), near)
    return out


def budgets(rid, spec):
    base_t = spec["base"].tris() + spec["exempt"].tris() + len(spec["col"].t) + sum(v.tris() for v, _ in spec["nodes"])
    rows = {"base": base_t, "col": len(spec["col"].t), "mid": spec["mid"].tris(), "far": spec["far"].tris(),
            "detail1": len(spec["shells"][0].t), "detail2": len(spec["shells"][1].t)}
    assert base_t <= HERO["tris"], (rid, "base", base_t)
    assert rows["mid"] <= HERO["mid_tris"], (rid, "mid", rows["mid"])
    assert rows["far"] <= HERO["far_tris"], (rid, "far", rows["far"])
    for k in ("detail1", "detail2"):
        assert rows[k] <= DETAIL["tris"], (rid, k, rows[k])
    for sf in all_views(spec):
        for v in verts_of([sf]):
            assert all(math.isfinite(x) for x in v), (rid, v)
    return rows


def material(slot):
    mat = bpy.data.materials.get(slot)
    if mat:
        return mat
    mat = bpy.data.materials.new(slot)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = {"steel": 0.5, "glass": 0.1, "ancient_lens": 0.3}.get(slot, 0.9)
    bsdf.inputs["Metallic"].default_value = 0.5 if slot == "steel" else 0.0
    if slot == "ancient_lens":
        lin = common.rgba(col("lens"))
        bsdf.inputs["Base Color"].default_value = lin
        bsdf.inputs["Emission Color"].default_value = lin
        bsdf.inputs["Emission Strength"].default_value = 3.0
    elif slot == "strike_glass":
        lin = common.rgba(col("0e0b16"))
        bsdf.inputs["Base Color"].default_value = lin
        bsdf.inputs["Roughness"].default_value = 0.09
        bsdf.inputs["Metallic"].default_value = 0.18
        bsdf.inputs["Emission Color"].default_value = common.rgba(col("75e6ff"))
        bsdf.inputs["Emission Strength"].default_value = 0.55
    else:
        attr = mat.node_tree.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Color"
        mat.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


SOFT = {
    "bevel": 0.06,
    "bevel_angle": 40.0,
    "bevel_min": 0.45,
    "sharp_angle": 50.0,
    "ao_rays": 16,
    "ao_reach_m": 3.0,
    "ao_strength": 0.45,
    "edge": 0.12,
    "bake_slots": ("enamel", "steel", "stone", "elastomer", "glass"),
}


def fan_polys(surf):
    """The polygons of a Surf as vertex index runs: Surf.poly writes each as a fan (b, b+i, b+i+1)."""
    polys, t, i = [], surf.t, 0
    while i < len(t):
        b, last = t[i][0], t[i][2]
        assert t[i][1] == b + 1, (surf.name, "not a fan", t[i])
        j = i + 1
        while j < len(t) and t[j][0] == b and t[j][1] == last:
            last = t[j][2]
            j += 1
        polys.append(list(range(b, last + 1)))
        i = j
    return polys


def surf_pieces(surf):
    """Polygons grouped into pieces: a polygon joins the running piece when it shares an edge with it and no edge of the
    piece would then carry a third face."""
    key = lambda v: (round(v[0], 4) + 0.0, round(v[1], 4) + 0.0, round(v[2], 4) + 0.0)
    pieces, cur = [], None
    for vs in fan_polys(surf):
        keys = [key(surf.v[k]) for k in vs]
        edges = [frozenset((keys[k], keys[(k + 1) % len(keys)])) for k in range(len(keys))]
        same = frozenset(keys)
        if cur is not None and same not in cur[2] and any(cur[1].get(e, 0) == 1 for e in edges) and all(cur[1].get(e, 0) < 2 for e in edges):
            cur[0].append(vs)
        else:
            cur = ([vs], {}, set())
            pieces.append(cur)
        cur[2].add(same)
        for e in edges:
            cur[1][e] = cur[1].get(e, 0) + 1
    return [p[0] for p in pieces]


def piece_thickness(surf, polys):
    """The least width of a piece across any of its face normals (its true thickness, whatever its yaw)."""
    pts = sorted({surf.v[k] for vs in polys for k in vs})
    normals = set()
    for vs in polys:
        n = (0.0, 0.0, 0.0)
        for a in range(len(vs)):
            n = vadd(n, sky.cross(surf.v[vs[a]], surf.v[vs[(a + 1) % len(vs)]]))
        ln = vlen(n)
        if ln > 1e-9:
            n = vscale(n, 1.0 / ln)
            if (n[0], n[1], n[2]) < (0.0, 0.0, 0.0):
                n = vscale(n, -1.0)
            normals.add((round(n[0], 3) + 0.0, round(n[1], 3) + 0.0, round(n[2], 3) + 0.0))
    normals = sorted(normals)
    if len(normals) > 48:
        normals = normals[::len(normals) // 48 + 1]
    if not normals:
        return 0.0
    thin = 1e9
    for n in normals:
        d = [n[0] * p[0] + n[1] * p[1] + n[2] * p[2] for p in pts]
        thin = min(thin, max(d) - min(d))
    return thin


def soft_bmesh(surf, slot_index, origin, o):
    """One Surf as a polished, triangulated bmesh: faces carry slot_index and a loop colour."""
    key = lambda v: (round(v[0], 4) + 0.0, round(v[1], 4) + 0.0, round(v[2], 4) + 0.0)
    groups = {}
    for polys in surf_pieces(surf):
        w = min(o["bevel"], 0.25 * piece_thickness(surf, polys))
        w = 0.0 if w < 0.005 else round(w * 200.0) / 200.0
        groups.setdefault(w, []).append(polys)
    out = bmesh.new()
    out.loops.layers.float_color.new("Color")
    for w in sorted(groups):
        bm = bmesh.new()
        layer = bm.loops.layers.float_color.new("Color")
        for polys in groups[w]:
            weld = {}
            for vs in polys:
                ring = []
                for k in vs:
                    kk = key(surf.v[k])
                    if not ring or ring[-1][0] != kk:
                        ring.append((kk, k))
                if len(ring) > 1 and ring[0][0] == ring[-1][0]:
                    ring.pop()
                if len({r[0] for r in ring}) < 3 or len({r[0] for r in ring}) != len(ring):
                    continue
                bverts = []
                for kk, k in ring:
                    if kk not in weld:
                        weld[kk] = bm.verts.new(sky.xyz(vsub(surf.v[k], origin)))
                    bverts.append(weld[kk])
                try:
                    face = bm.faces.new(bverts)
                except ValueError:
                    raise AssertionError((surf.name, "soft pass would drop a face on existing points", [tuple(v.co) for v in bverts]))
                for loop, (kk, k) in zip(face.loops, ring):
                    loop[layer] = common.rgba(surf.c[k])
        bm.normal_update()
        bm = polish.finish(bm, dict(o, bevel_segments=1), w, 0)
        col_layer = bm.loops.layers.float_color["Color"]
        bm.normal_update()
        for f in list(bm.faces):
            if len(f.verts) > 4 and common._convex(f):
                vs = [loop.vert for loop in f.loops]
                color = tuple(f.loops[0][col_layer])

                def flat(k):
                    q = vs[k:] + vs[:k]
                    return any((q[i].co - q[0].co).cross(q[i + 1].co - q[0].co).length < 1e-9 for i in range(1, len(q) - 1))
                k = next((k for k in range(len(vs)) if not flat(k)), 0)
                vs = vs[k:] + vs[:k]
                bm.faces.remove(f)
                for i in range(1, len(vs) - 1):
                    nf = bm.faces.new((vs[0], vs[i], vs[i + 1]))
                    for loop in nf.loops:
                        loop[col_layer] = color
        fixed, alternate = [], []
        for f in bm.faces:
            if len(f.verts) != 4:
                fixed.append(f)
                continue
            c = [tuple(v.co) for v in f.verts]
            d02, d13 = math.dist(c[0], c[2]), math.dist(c[1], c[3])
            first = d02 < d13 if abs(d02 - d13) > 1e-9 * max(d02, d13) else min(c[0], c[2]) < min(c[1], c[3])
            (fixed if first else alternate).append(f)
        bmesh.ops.triangulate(bm, faces=fixed, quad_method="FIXED", ngon_method="EAR_CLIP")
        bmesh.ops.triangulate(bm, faces=alternate, quad_method="ALTERNATE", ngon_method="EAR_CLIP")
        for f in bm.faces:
            f.material_index = slot_index
        polish._append(out, bm)
        bm.free()
    return polish._canonical(out)


def soft_options(nodes):
    lo = [1e9] * 3
    hi = [-1e9] * 3
    for _, parts, _ in nodes:
        for surf, slot in parts:
            for v in surf.v:
                for k in range(3):
                    lo[k], hi[k] = min(lo[k], v[k]), max(hi[k], v[k])
    half = max(vlen(vsub(tuple(hi), tuple(lo))) * 0.5, 1.0)
    keys = ("bevel", "bevel_angle", "bevel_min", "sharp_angle", "ao_rays", "ao_strength", "edge", "bake_slots")
    o = dict(polish.DEFAULTS, **{k: SOFT[k] for k in keys})
    o["ao_reach"] = SOFT["ao_reach_m"] / half
    return o


def make_mesh(name, parts, parent, origin=(0.0, 0.0, 0.0), soft=None):
    """parts: [(Surf, slot or None)] merged into one mesh, one material per slot; vertices relative to origin."""
    if soft is not None:
        slots = []
        acc = bmesh.new()
        for surf, slot in parts:
            if not surf.t:
                continue
            if slot not in slots:
                slots.append(slot)
            bm = soft_bmesh(surf, slots.index(slot), origin, soft)
            polish._append(acc, bm)
            bm.free()
        acc = polish._canonical(acc)
        mesh = bpy.data.meshes.new(name)
        acc.to_mesh(mesh)
        acc.free()
        mesh.color_attributes.active_color = mesh.color_attributes["Color"]
        mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
        for slot in slots:
            mesh.materials.append(material(slot))
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = parent
        obj.location = sky.xyz(origin)
        return obj
    verts, tris, cols, mats, slots = [], [], [], [], []
    for surf, slot in parts:
        if not surf.t:
            continue
        if slot is not None and slot not in slots:
            slots.append(slot)
        mi = slots.index(slot) if slot is not None else 0
        b = len(verts)
        verts += [sky.xyz(vsub(v, origin)) for v in surf.v]
        cols += surf.c
        tris += [(a + b, c + b, d + b) for a, c, d in surf.t]
        mats += [mi] * len(surf.t)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], tris)
    mesh.update()
    if any(hasattr(surf, "uv") for surf, _ in parts):
        uvs = [getattr(surf, "uv", {}).get(k, (0.0, 0.0)) for surf, _ in parts if surf.t for k in range(len(surf.v))]
        layer = mesh.uv_layers.new(name="UVMap")
        for loop in mesh.loops:
            layer.data[loop.index].uv = uvs[loop.vertex_index]
    attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
    uv_layer = mesh.uv_layers.new(name="UVMap") if "strike_glass" in slots else None
    sg_idx = slots.index("strike_glass") if "strike_glass" in slots else -1
    for poly in mesh.polygons:
        poly.use_smooth = (bool(slots) and name.startswith("landmark_spire") and slots[mats[poly.index]] != "strike_glass")
        poly.material_index = mats[poly.index]
        for li in poly.loop_indices:
            vi = mesh.loops[li].vertex_index
            attr.data[li].color = common.rgba(cols[vi])
            if uv_layer is not None and poly.material_index == sg_idx:
                co = mesh.vertices[vi].co
                # Blender Z = Godot Y (0..330 m). Crack UV.y = 0 at foot, 1 at top.
                uv_layer.data[li].uv = (0.5 + co.x, max(0.0, min(1.0, (co.z + origin[1]) / 330.0)))
    mesh.color_attributes.active_color = attr
    for slot in slots:
        mesh.materials.append(material(slot))
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.location = sky.xyz(origin)
    return obj


def turned(obj, yaw):
    """Give a part its own frame: the node carries the yaw (radians about the height), the drawing stays where it was."""
    obj.data.transform(Matrix.Rotation(-yaw, 4, "Z"))
    obj.rotation_euler.z = yaw


def export_glb(path, nodes, empties, soft=False, sharp=(), yaws=None):
    """nodes: [(name, parts, origin)]; empties: {name: local point}. Nodes named in sharp keep their edges.
    yaws: {name: radians}, for a part the game turns about an axis of its own.
    Returns the measured row read back from the file."""
    common.reset()
    root = common.empty(Path(path).stem + "_root")
    drawn_nodes = [n for n in nodes if soft and n[0] not in sharp and n[1] and all(slot is not None for _, slot in n[1])]
    o = soft_options(drawn_nodes) if drawn_nodes else None
    base_options = dict(o, **soft) if o is not None and isinstance(soft, dict) else o  # the named node alone
    for name, parts, origin in nodes:
        if soft and name not in sharp and parts and all(slot is not None for _, slot in parts):
            make_mesh(name, parts, root, origin, soft=base_options if name == Path(path).stem else o)
    yaws = yaws or {}
    for obj in root.children:
        if obj.name in yaws:
            turned(obj, yaws[obj.name])
    if o is not None:
        bpy.context.view_layer.update()
        polish.bake(root, o)
    for name, parts, origin in nodes:
        if not (soft and name not in sharp and parts and all(slot is not None for _, slot in parts)):
            obj = make_mesh(name, parts, root, origin)
            if name in yaws:
                turned(obj, yaws[name])
    for name, loc in empties.items():
        common.empty(name, sky.xyz(loc), root)
    common.export(root, str(path))
    row = sky.read_glb(path)
    row["sha256"] = hashlib.sha256(Path(path).read_bytes()).hexdigest()
    return row


def drawn(row):
    return {k: m for k, m in row["meshes"].items() if not k.endswith("-col")}


def build(rid, out_dir, count_only=False):
    spec = BUILDERS[rid]()
    rows = {"recipe": rid, "counts": budgets(rid, spec), "clear_m": check_clear(rid, spec), "pins": check_card(rid, spec)}
    if count_only:
        return rows
    out = Path(out_dir)
    if spec.get("replace_base"):
        nodes = [(view.name, view.surfs(), origin) for view, origin in spec["nodes"]]
    else:
        merged = View(rid)
        merged.absorb(spec["base"])
        merged.absorb(spec["exempt"])
        nodes = [(rid, merged.surfs(), (0.0, 0.0, 0.0))]
        for view, origin in spec["nodes"]:
            nodes.append((view.name, view.surfs(), origin))
    nodes.append((rid + "-col-col", [(spec["col"], None)], (0.0, 0.0, 0.0)))
    glb = {}
    glb[rid] = export_glb(out / (rid + ".glb"), nodes, spec["empties"], soft=spec.get("soft", True), sharp=spec.get("sharp", ()),
                          yaws=spec.get("yaws"))
    for k, sh in enumerate(spec["shells"], start=1):
        name = "%s_detail%d" % (rid, k)
        glb[name] = export_glb(out / (name + ".glb"), [(name, [(sh, spec["shell_slot"])], (0.0, 0.0, 0.0))], {}, soft=spec.get("soft", True))
    for view_name in ("mid", "far"):
        name = "%s_%s" % (rid, view_name)
        extra_nodes = [(view.name, view.surfs(), origin) for view, origin in spec.get(view_name + "_nodes", [])]
        glb[name] = export_glb(out / (name + ".glb"), [(name, spec[view_name].surfs(), (0.0, 0.0, 0.0))] + extra_nodes, {},
                               yaws=spec.get("yaws"))
    for name, extra in spec.get("extra", {}).items():
        glb[name] = export_glb(out / (name + ".glb"), extra["nodes"], extra["empties"])
    b = glb[rid]
    draws = sum(m["draws"] for m in drawn(b).values())
    tris = sum(m["tris"] for m in b["meshes"].values())
    verts = sum(m["verts"] for m in b["meshes"].values())
    assert draws <= HERO["draws"] and tris <= HERO["tris"] and verts <= HERO["verts"], (rid, draws, tris, verts)
    assert rid + "-col-col" in b["meshes"], (rid, list(b["meshes"]))
    for name in spec["empties"]:
        assert name in b["nodes"], (rid, "empty", name)
    for k in (1, 2):
        m = glb["%s_detail%d" % (rid, k)]["meshes"]["%s_detail%d" % (rid, k)]
        assert m["draws"] == 1 and m["tris"] <= DETAIL["tris"] and m["verts"] <= DETAIL["verts"], (rid, k, m)
    if spec.get("replace_base"):
        b_drawn = drawn(b)
        assert len(b_drawn) == len(spec["nodes"]), (rid, list(b_drawn))
    assert sum(m["tris"] for m in glb[rid + "_mid"]["meshes"].values()) <= HERO["mid_tris"], rid
    assert sum(m["tris"] for m in glb[rid + "_far"]["meshes"].values()) <= HERO["far_tris"], rid
    rows["base_draws"] = draws
    rows["glb"] = {name: {"sha256": g["sha256"], "tris": sum(m["tris"] for m in g["meshes"].values()),
                          "verts": sum(m["verts"] for m in g["meshes"].values()), "materials": g["materials"]}
                   for name, g in glb.items()}
    return rows


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=str(MODELS))
    parser.add_argument("--only", default="")
    parser.add_argument("--count-only", action="store_true")
    args = parser.parse_args(argv)
    ids = [i for i in args.only.split(",") if i] or list(BUILDERS)
    shas = {}
    for rid in ids:
        row = build(rid, args.out_dir, args.count_only)
        print("LANDMARK", rid, json.dumps(row, sort_keys=True))
        shas.update({k: v["sha256"] for k, v in row.get("glb", {}).items()})
    if shas:
        print("LANDMARK_SHA256", json.dumps(shas, sort_keys=True))


if __name__ == "__main__":
    main()
