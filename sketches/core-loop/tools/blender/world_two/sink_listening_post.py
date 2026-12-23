"""A place to listen at fallen rock: an iron pipe driven into it with a brass horn on the near end, a stool in front of
the horn, and a tarred board of chalk strokes, always two and two. The last pair is the largest, and half of it is missing.
A hammer hangs by a string on the board's last plank.

One file, read by src/world/scene_set.gd: its head says what the names of the parts mean. The hammer "hook_30" comes down
with its plank "pole_30"; the stool and the prop under the pipe are "boot_*", they go when the deck under them goes.
The rock is the shared broken rock (w2_block_*), placed by hand and wearing its own finish.
Godot's axes in every number: x along the front, y up, +z the open side.

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/world_two/sink_listening_post.py -- [--out FOLDER] [--render FOLDER]
"""

import math
import os
import random
import sys

import bpy
from mathutils import Euler, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from _set_common import BRASS, IRON, RUSTED, Bits, Part, at, beam, bent, blend, common, join, render, shade, stand, tone

NAME = "sink_listening_post"
common.SLOTS["world_rock_loose"] = {"vc": True, "rough": 0.95}
ROCKS = os.path.join(HERE, "../../../assets/models/rubble/w2_block_%s.glb")

DECK_Y = 0.80
DECK_Z = (-1.12, 1.88)
BOARD_Z = -1.55
BOARD_X, PLANK, PLANKS = -0.35, 0.585, 6
HAMMER_X = BOARD_X + PLANK * PLANKS + 0.30
STOOL = (0.72, -0.30)
PIPE_Y, PIPE_Z = 1.90, -0.62

CHALK = (0.93, 0.92, 0.87)
TAR = (0.150, 0.138, 0.128)
DECK = (0.55, 0.50, 0.44)
OLD = (0.40, 0.36, 0.32)
SEAT = (0.80, 0.74, 0.63)

# Which block, how large, where its middle stands and how it lies: x, y, z, then turned about x, y and z in degrees.
HEAP = (
    ("a_lod1", 0.56, (-3.95, 0.20, -2.10), (8, 20, -6)), ("b_lod1", 0.52, (-2.35, 0.18, -2.75), (-6, 110, 5)),
    ("c_lod1", 0.64, (-3.05, 0.15, -1.15), (4, 200, 9)), ("c_lod1", 0.55, (-5.05, 0.10, -1.35), (-9, 75, 4)),
    ("a_lod1", 0.40, (-1.72, 0.12, -1.85), (12, 160, 8)), ("b_lod2", 0.40, (-4.75, 0.15, -3.20), (5, 260, -8)),
    ("b_lod1", 0.44, (-3.35, 1.05, -2.05), (14, 35, 10)), ("c_lod1", 0.56, (-2.45, 1.10, -1.95), (-16, 140, -12)),
    ("a_lod1", 0.40, (-4.30, 1.02, -2.15), (-10, 290, 14)), ("c_lod1", 0.50, (-3.05, 1.92, -2.00), (18, 65, -10)),
    ("a_lod1", 0.32, (-2.30, 1.86, -2.30), (-14, 215, 12)), ("a_lod2", 0.26, (-3.75, 1.85, -2.35), (20, 10, 16)),
    ("c_lod2", 0.26, (-4.05, 0.10, -0.62), (6, 300, -14)), ("a_lod2", 0.18, (-2.35, 0.06, -0.25), (15, 50, 20)),
    ("c_lod2", 0.17, (-5.25, 0.05, -0.62), (-20, 130, 6)), ("a_lod2", 0.13, (-3.30, 0.05, -0.12), (30, 90, 10)),
)


def block(file):
    """The faces of a rock model as they are: corner points, colours of its mask, and which corner is whose."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=ROCKS % file)
    new = [o for o in bpy.data.objects if o not in before]
    mesh = next(o for o in new if o.type == "MESH")
    paint = mesh.data.color_attributes[0]
    spots = [mesh.matrix_world @ v.co for v in mesh.data.vertices]
    faces = []
    for poly in mesh.data.polygons:
        loops = [mesh.data.loops[k] for k in poly.loop_indices]
        faces.append(([v.vertex_index for v in loops], [tuple(paint.data[k if paint.domain == "CORNER" else v.vertex_index].color)
                                                        for k, v in zip(poly.loop_indices, loops)]))
    for o in new:
        bpy.data.objects.remove(o)
    return spots, faces


def heap():
    p, known = Bits("crib_0"), {}
    idx = p._slot("world_rock_loose")
    for file, size, spot, turn in HEAP:
        if file not in known:
            known[file] = block(file)
        p.split()
        spots, faces = known[file]
        lies = Euler([math.radians(turn[0]), math.radians(turn[2]), math.radians(turn[1])]).to_matrix()
        verts = [p.bm.verts.new(at(*spot) + lies @ (v * size)) for v in spots]
        for corners, mask in faces:
            f = p.bm.faces.new([verts[k] for k in corners])
            f.material_index, f.smooth = idx, True
            for loop, c in zip(f.loops, mask):
                loop[p.col] = c
    return p


def deck(rng):
    p = Bits("bench_0")
    count = 6
    wide = (DECK_Z[1] - DECK_Z[0]) / count
    for k in range(count):
        z, joint = DECK_Z[0] + wide * (k + 0.5), (-0.62, 0.86)[k % 2]
        for a, b in ((-3.0 - rng.uniform(0.0, 0.10), joint - 0.008), (joint + 0.008, 3.0 + rng.uniform(0.0, 0.10))):
            p.split()
            beam(p, (a, DECK_Y - 0.035 + rng.uniform(-0.006, 0.006), z), (b, DECK_Y - 0.035, z), wide - 0.022, 0.07, rng, DECK)
            for x in (a + 0.12, b - 0.12):
                for s in (-1, 1):
                    p.rod("sluice_iron", at(x, DECK_Y - 0.01, z + s * wide * 0.27), at(x, DECK_Y + 0.006, z + s * wide * 0.27), 0.014, 5, shade(RUSTED, 0.7))
    return p


def footing(rng):
    p = Part("footing")
    for x in (-2.7, -0.9, 0.9, 2.7):
        beam(p, (x, DECK_Y - 0.17, DECK_Z[0] + 0.05), (x, DECK_Y - 0.17, DECK_Z[1] - 0.05), 0.20, 0.20, rng, OLD)
        for z in (DECK_Z[0] + 0.25, DECK_Z[1] - 0.25):
            beam(p, (x, -0.35, z), (x, DECK_Y - 0.27, z), 0.24, 0.24, rng, OLD)
    return p


def stroke(p, x, top, low, wide, rng, worn=0.0):
    """Chalk dragged down a plank by hand; it wavers, and it is thinner where it lets go."""
    steps, idx, seed = 16, p._slot("flat_paint"), rng.uniform(0.0, 90.0)
    bow, lean = rng.uniform(-0.012, 0.012), rng.uniform(-0.018, 0.018)
    colour = tone(rng, CHALK, 0.03)
    wiped, reach = rng.uniform(0.1, 0.9), rng.uniform(0.12, 0.3)
    lines = []
    for k in range(steps + 1):
        u = k / steps
        mid = x + lean * (0.5 - u) * 2.0 + bow * math.sin(math.pi * u) + 0.10 * wide * noise.noise(Vector((u * 4.0, seed, 0.0)))
        half = wide * 0.5 * (0.80 + 0.20 * min(1.0, u * 9.0)) * (1.0 - 0.50 * u ** 5) * (1.0 + 0.16 * noise.noise(Vector((u * 7.0, seed, 3.0)))) * (1.0 - 0.30 * worn)
        gone = min(0.9, worn * (0.7 + 0.9 * math.exp(-((u - wiped) / reach) ** 2)))
        paint = common.rgba(blend(colour, TAR, gone))
        lines.append([(p.bm.verts.new(at(mid + s * half, top + (low - top) * u, BOARD_Z + 0.034)), paint) for s in (-1, 1)])
    for hi, lo in zip(lines, lines[1:]):
        corners = (lo[0], lo[1], hi[1], hi[0])
        f = p.bm.faces.new([v for v, _c in corners])
        f.material_index = idx
        for loop, (_v, c) in zip(f.loops, corners):
            loop[p.col] = c


def board(rng):
    """Upright planks from the ground up. A pair of strokes is never cut by a joint."""
    p = Bits("wall_0")
    for n in range(PLANKS):
        p.split()
        x = BOARD_X + PLANK * (n + 0.5)
        beam(p, (x, -0.35, BOARD_Z), (x, 3.55 + rng.uniform(-0.06, 0.06), BOARD_Z), PLANK - 0.014, 0.06, rng, shade(TAR, rng.uniform(0.85, 1.2)))
        for row, y in enumerate((3.24, 2.70, 2.16)):
            if row == 2 and n > 1:
                break
            worn = max(0.0, 0.55 - 0.18 * row - 0.02 * n + rng.uniform(-0.1, 0.1))
            for s in (-1, 1):
                low = rng.uniform(-0.03, 0.03)
                stroke(p, x + s * 0.085, y + 0.19 + low, y - 0.19 + low, 0.062, rng, worn)
        if n == 3:
            stroke(p, x - 0.15, 2.22, 1.10, 0.125, rng)
            stroke(p, x + 0.15, 2.20, 1.72, 0.125, rng)
    return p


def back(rng):
    p = Bits("rail_0")
    left, right, joint = BOARD_X - 0.05, HAMMER_X + 0.25, BOARD_X + PLANK * 3
    for y in (0.55, 3.05):
        for a, b in ((left, joint - 0.01), (joint + 0.01, right)):
            p.split()
            beam(p, (a, y, BOARD_Z - 0.09), (b, y, BOARD_Z - 0.09), 0.12, 0.16, rng, OLD)
    return p


def props(rng):
    """What keeps the board upright from behind."""
    out = []
    for n, x in enumerate((BOARD_X + 0.10, BOARD_X + PLANK * 5.0)):
        p = Part("post_%d" % n)
        beam(p, (x, -0.35, BOARD_Z - 0.25), (x, 3.35, BOARD_Z - 0.25), 0.16, 0.16, rng, OLD)
        beam(p, (x, -0.35, BOARD_Z - 1.45), (x, 2.35, BOARD_Z - 0.30), 0.13, 0.13, rng, OLD)
        out.append(p)
    return out


def hammer(rng):
    """Its plank, and by a string from the nail a hammer, the handle upward."""
    plank, p = Part("pole_30"), Part("hook_30")
    x, top, z = HAMMER_X, 2.86, BOARD_Z + 0.075
    beam(plank, (x, -0.35, BOARD_Z), (x, 3.70, BOARD_Z), 0.58, 0.06, rng, TAR)
    plank.rod("sluice_iron", at(x, top, BOARD_Z + 0.02), at(x, top + 0.012, z + 0.02), 0.014, 6, RUSTED)
    string = (0.78, 0.72, 0.58)
    for s in (-1, 1):
        bent(p, [at(x, top + 0.012, z), at(x + s * 0.020, top - 0.20, z), at(x + s * 0.012, top - 0.42, z)], 0.0065, string, 5)
    p.rod("flat_paint", at(x, top - 0.38, z), at(x, top - 1.02, z), 0.021, 8, (0.66, 0.52, 0.35), r2=0.026)
    p.box("sluice_iron", (0.24, 0.085, 0.095), at(x + 0.01, top - 1.05, z), color=(0.42, 0.40, 0.38))
    p.rod("sluice_iron", at(x + 0.13, top - 1.05, z), at(x + 0.17, top - 1.05, z), 0.056, 10, (0.56, 0.54, 0.51))
    p.rod("sluice_iron", at(x - 0.11, top - 1.05, z), at(x - 0.20, top - 1.05, z), 0.044, 8, (0.42, 0.40, 0.38), r2=0.012)
    return plank, p, at(x, top + 0.012, z)


def pipe(rng):
    p, prop = Part("thing_0"), Part("boot_1")
    near, far = (-0.62, PIPE_Y - 0.03, PIPE_Z), (-3.05, PIPE_Y - 0.12, PIPE_Z - 1.05)
    p.rod("sluice_iron", at(*far), at(*near), 0.062, 12, shade(IRON, 0.95))
    for u in (0.06, 0.52):
        a = [n + (f - n) * u for n, f in zip(near, far)]
        b = [n + (f - n) * (u + 0.035) for n, f in zip(near, far)]
        p.rod("sluice_iron", at(*a), at(*b), 0.082, 12, shade(RUSTED, 0.75))
    # The horn, thin at the pipe and wide at the ear.
    way = (Vector(near) - Vector(far)).normalized()
    radii = ((0.0, 0.055), (0.12, 0.062), (0.24, 0.085), (0.34, 0.125), (0.42, 0.185), (0.45, 0.205))
    at_u = lambda u: at(*(Vector(near) + way * (u - 0.02)))
    for (u0, r0), (u1, r1) in zip(radii, radii[1:]):
        p.cyl_open(at_u(u0), at_u(u1), r0, r1)
    # A fork cut from a branch, under the pipe.
    x, z = -1.02, PIPE_Z - 0.17
    foot = PIPE_Y - 0.10
    beam(prop, (x, DECK_Y, z), (x + 0.02, foot - 0.30, z), 0.10, 0.10, rng, OLD)
    for s in (-1, 1):
        beam(prop, (x + 0.02, foot - 0.34, z), (x + 0.02 + s * 0.03, foot + 0.06, z + s * 0.13), 0.065, 0.065, rng, OLD)
    for s in (-1, 1):
        beam(prop, (x + s * 0.30, DECK_Y + 0.02, z), (x, DECK_Y + 0.42, z), 0.06, 0.06, rng, OLD)
    return p, prop


def horn_wall(self, a, b, r0, r1):
    """One flare of the horn, seen from inside and outside."""
    turn = (b - a).to_track_quat("Z", "Y")
    n, idx = 20, self._slot("sluice_iron")
    for inner in (False, True):
        off = 0.006 if inner else 0.0
        rings = [[self.bm.verts.new(mid + turn @ Vector((math.cos(t) * (r - off), math.sin(t) * (r - off), 0))) for t in (math.tau * k / n for k in range(n))]
                 for mid, r in ((a, r0), (b, r1))]
        paint = common.rgba(shade(BRASS, 0.75 if inner else 1.15))
        for k in range(n):
            quad = [rings[0][k], rings[0][(k + 1) % n], rings[1][(k + 1) % n], rings[1][k]]
            f = self.bm.faces.new(quad[::-1] if inner else quad)
            f.material_index, f.smooth = idx, True
            for loop in f.loops:
                loop[self.col] = paint


Part.cyl_open = horn_wall


def stool(rng):
    """Three legs and a seat rubbed pale, on it the rest of the chalk."""
    p = Part("boot_0")
    x, z = STOOL
    top = DECK_Y + 0.60
    p.rod("canal_beam", at(x, top - 0.055, z), at(x, top, z), 0.235, 20, SEAT)
    p.rod("flat_paint", at(x, top, z), at(x, top + 0.004, z), 0.170, 18, shade(SEAT, 1.08))
    for k in range(3):
        a = math.tau * (k / 3 + 0.08)
        foot, head = (x + math.cos(a) * 0.24, DECK_Y, z + math.sin(a) * 0.24), (x + math.cos(a) * 0.13, top - 0.05, z + math.sin(a) * 0.13)
        p.rod("canal_timber", at(*foot), at(*head), 0.030, 8, tone(rng, OLD, 0.1))
    p.rod("flat_paint", at(x + 0.05, top + 0.022, z + 0.07), at(x + 0.13, top + 0.022, z + 0.03), 0.018, 8, CHALK)
    return p


def step(rng):
    p = Part("thing_1")
    for k, z in enumerate((2.06, 2.30)):
        beam(p, (-0.75, 0.36, z), (0.30, 0.36, z), 0.225, 0.06, rng, DECK)
    for x in (-0.60, 0.15):
        beam(p, (x, -0.35, 2.18), (x, 0.33, 2.18), 0.36, 0.09, rng, OLD)
    return p


VIEWS = (("front", (0.4, 2.2, 10.5), (-0.6, 1.7, 0), 34), ("near", (1.9, 2.0, 3.4), (0.7, 1.75, -1.2), 26),
         ("side", (-7.5, 2.4, 5.0), (-1.2, 1.4, -0.8), 32), ("hammer", (3.2, 2.1, 1.6), (2.6, 2.1, -1.5), 30))


def build():
    common.reset()
    rng = random.Random(4127)
    rock = heap()
    root = common.empty("SinkListeningPost")
    plank, tool, nail = hammer(rng)
    loose = [rock, deck(rng), board(rng), back(rng)]
    bits = [stand(b, root) for p in loose for b in p.bits()]
    still = [stand(p, root) for p in [*loose, *props(rng), plank, *pipe(rng), stool(rng), step(rng)]]
    still.append(stand(footing(rng), root, (0, 0, 0)))
    whole = join("whole", still, root)
    hangs = stand(tool, root, nail)
    return root, still + bits, whole


def main():
    opts = common.args()
    root, still, whole = build()
    folder = opts["out"] or os.path.join(HERE, "../../../assets/models/world_two")
    common.export(root, os.path.join(folder, NAME + ".glb"))
    print("whole", common.tris(whole), "all", common.tri_total(root))
    if opts["render"]:
        render(opts["render"], still, VIEWS)


main()
