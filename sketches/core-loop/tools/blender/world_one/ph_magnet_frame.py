"""The trappers' magnet frame: a crane magnet on a braced gantry (6 m wide, 5 m tall, 3 m deep)
with a fringe of scrap stuck to it. The first camp a player can smash.

Local frame: floor at y 0, open side to -z. Both files carry the same seven mesh nodes:

  LegL, LegR              upper half of each A-frame, origin on the pin under the beam
    LegL_Lower, LegR_Lower  lower half with its feet, a child turning on the knee pin
  Beam, Magnet            origin at each one's middle
  Scrap                   everything loose: the fringe, the chains and the supply cable

  ph_magnet_frame.glb         standing
  ph_magnet_frame_folded.glb  legs folded at the knee, beam down, magnet on the floor, scrap spilt

Leg, beam and magnet meshes are the same in both files and only their node transforms differ, so
the game can ease them from one pose to the other. Scrap is a different mesh in each: swap it.
"""
import math
import os
import sys

from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ph_kit as kit
from ph_kit import Build, V, noise, shade, TAU

MAT = "sluice_iron"
FRAME = "a86a3a"
FRAME_DARK = "6e4a34"
MAGNET = "4a4650"
BLACK = "262220"
# Plates and blocks: dark, but light enough that their edges still read on the shaded side.
IRON = "5c534d"
SAFETY = "e0a526"


# Trims round sides and nut washers: at full detail the flat-shaded frame passes the vertex cap.
kit.LOD = 0.8


def slab(b, size, at, color=IRON, rot=(0.0, 0.0, 0.0)):
    """A box with its edges baked in: lit top, plain faces, darker ends and underside."""
    faces = b.box(MAT, size, at, color, rot=rot)
    for face, k in zip(faces, (0.7, 0.7, 0.55, 1.45, 1.0, 1.0)):
        b.p.paint([face], MAT, shade(color, k))
    return faces


def rust_run(at, out, length, r):
    """The drip under a bolt on an upright face."""
    at, out = V(at), V(out)
    top = at + out * 0.006 + V(0, -r * 0.85, 0)
    return [(top, r * 0.5), (top + V(0, -length, 0), 0.0)]


def gusset(b, at, w, h):
    slab(b, (w, h, 0.09), at)
    for dx in (-w * 0.3, w * 0.3):
        for dy in (-h * 0.3, h * 0.3):
            face = V(at) + V(dx, dy, -0.045)
            b.bolt(MAT, face, (0, 0, -1), 0.065, shade(IRON, 1.12), drip=rust_run(face, (0, 0, -1), 0.13, 0.065))


def foot_plate(b, x, z):
    slab(b, (0.85, 0.14, 0.85), (x, 0.07, z))
    for dx in (-0.3, 0.3):
        for dz in (-0.3, 0.3):
            b.nut(MAT, (x + dx, 0.14, z + dz), (0, 1, 0), 0.07, shade(IRON, 1.12))


def hip(side):
    """The pin under the beam that an upper leg turns on."""
    return V(side * 2.4, 4.52, 0.0)


def strut(side, zs):
    """Foot, knee and head of one strut."""
    foot = V(side * 2.57, 0.14, zs * 1.08)
    head = V(side * 2.4, 4.52, zs * 0.28)
    return foot, foot.lerp(head, 0.46), head


def knee_pin(side):
    knee = strut(side, 1)[1]
    return V(knee.x, knee.y, 0.0)


def upper_leg(side):
    b = Build("LegL" if side < 0 else "LegR")
    for zs in (-1, 1):
        foot, knee, head = strut(side, zs)
        b.beam(MAT, knee, head, 0.34, color=FRAME)
    mid = V(side * 2.447, 3.3, 0.0)
    b.beam(MAT, mid + V(0, 0, -0.55), mid + V(0, 0, 0.55), 0.16, color=FRAME_DARK)
    b.beam(MAT, V(side * 2.485, 2.45, -0.64), mid + V(0, 0, 0.5), 0.13, color=FRAME_DARK)
    # The knee braces back to the top beam.
    b.beam(MAT, mid, V(side * 1.35, 4.5, 0.0), 0.22, color=FRAME)
    gusset(b, (side * 2.4, 4.28, -0.42), 0.75, 0.66)
    return b


def lower_leg(side):
    """Each A-frame is hinged at a knee it was never meant to have."""
    b = Build("LegL_Lower" if side < 0 else "LegR_Lower")
    for zs in (-1, 1):
        foot, knee, _head = strut(side, zs)
        foot_plate(b, foot.x, foot.z)
        b.beam(MAT, foot, knee, 0.34, color=FRAME)
        slab(b, (0.5, 0.42, 0.5), knee)
        face = knee + V(0, 0, -0.25)
        b.bolt(MAT, face, (0, 0, -1), 0.14, shade(IRON, 1.15), drip=rust_run(face, (0, 0, -1), 0.3, 0.14))
        # Toe in hazard paint, the first thing a ball meets.
        for k in range(3):
            a, c = foot.lerp(knee, 0.05 + 0.1 * k), foot.lerp(knee, 0.1 + 0.1 * k)
            b.beam(MAT, a, c, 0.37, color=SAFETY if k % 2 == 0 else BLACK)
    pin = knee_pin(side)
    b.cyl(MAT, pin + V(0, 0, -1.02), pin + V(0, 0, 1.02), 0.09, 8, "8a7d74", smooth=False)
    lo_a, lo_b = V(side * 2.51, 1.55, -0.84), V(side * 2.51, 1.55, 0.84)
    b.beam(MAT, lo_a, lo_b, 0.2, color=FRAME_DARK)
    b.beam(MAT, lo_a, V(side * 2.49, 2.1, 0.7), 0.13, color=FRAME_DARK)
    if side > 0:
        # The cable drum, lashed to the back strut.
        slab(b, (0.55, 0.65, 0.75), DRUM, "566f60")
        for x in (-1, 1):
            face = DRUM + V(x * 0.275, 0.12, 0)
            b.bolt(MAT, face, (x, 0, 0), 0.14, SAFETY, drip=rust_run(face, (x, 0, 0), 0.24, 0.14))
    return b


DRUM = V(2.62, 1.98, 0.35)


def beam_part():
    b = Build("Beam")
    a0, a1 = V(-3.0, 4.72, 0.0), V(3.0, 4.72, 0.0)
    ax, up = V(1, 0, 0), V(0, 1, 0)
    length = (a1 - a0).length
    # An I-section: two flanges and a web, ends painted to be seen.
    for dy in (0.2, -0.2):
        b.beam(MAT, a0 + up * dy, a1 + up * dy, 0.5, 0.09, color=FRAME)
    b.beam(MAT, a0, a1, 0.12, 0.32, color=FRAME_DARK)
    for end, d in ((a0, 1.0), (a1, -1.0)):
        for k in range(4):
            p = end + ax * d * (0.04 + 0.2 * k)
            q = end + ax * d * (0.24 + 0.2 * k)
            b.beam(MAT, p, q, 0.54, 0.52, color=SAFETY if k % 2 == 0 else BLACK)
    for k in range(5):
        p = a0 + ax * (length * (0.2 + 0.15 * k))
        for dz in (-0.17, 0.17):
            b.bolt(MAT, p + up * 0.245 + V(0, 0, dz), up, 0.055, shade(FRAME, 1.12))
    # The trolley the magnet hangs from, and its sheave.
    mid = a0 + ax * (length * 0.5)
    slab(b, (0.95, 0.34, 0.66), mid + up * -0.42)
    for x in (-0.32, 0.32):
        for z in (-0.28, 0.28):
            b.cyl(MAT, mid + V(x, -0.22, z - 0.07), mid + V(x, -0.22, z + 0.07), 0.14, 8, "8a7d74", smooth=False)
    # A trapper's lamp slung off the beam.
    b.tube(MAT, [V(1.75, 4.5, -0.2), V(1.75, 4.2, -0.6), V(1.6, 3.95, -0.62)], 0.05, 5, BLACK)
    b.lathe(MAT, (1.6, 3.58, -0.62), [(0.05, 0.0), (0.2, 0.08), (0.2, 0.28), (0.26, 0.3), (0.05, 0.4)], 8, SAFETY,
            smooth=False)
    return b


def magnet_part(centre):
    b = Build("Magnet")
    c = V(centre)

    def at(p):
        return c + V(p)

    profile = [(0.05, -0.36), (1.14, -0.36), (1.21, -0.22), (1.36, -0.22), (1.36, 0.16), (1.2, 0.26), (0.82, 0.3),
               (0.66, 0.52), (0.38, 0.58), (0.05, 0.6)]
    cols = [BLACK, BLACK, MAGNET, MAGNET, MAGNET, "57515a", MAGNET, "6a5f66", "6a5f66"]
    b.lathe(MAT, c, profile, 24, MAGNET, smooth=False, color_at=lambda i: cols[i])
    # Warning chevrons round the rim.
    for k in range(12):
        a0, a1 = TAU * k / 12, TAU * (k + 0.5) / 12
        quad = [at((1.375 * math.cos(a), y, 1.375 * math.sin(a))) for a, y in
                ((a0, -0.2), (a0 + 0.12, 0.14), (a1 + 0.12, 0.14), (a1, -0.2))]
        mid = ((a0 + a1) / 2 + 0.06)
        out = V(math.cos(mid), 0, math.sin(mid))
        n = (quad[1] - quad[0]).cross(quad[2] - quad[0])
        b.face(MAT, quad if n.dot(out) > 0 else list(reversed(quad)), SAFETY)
    for k in range(8):
        a = TAU * (k + 0.3) / 8
        b.bolt(MAT, at((0.98 * math.cos(a), 0.29, 0.98 * math.sin(a))), (0, 1, 0), 0.1, shade(MAGNET, 1.3))
    for k in range(3):
        a = TAU * k / 3 + 0.5
        slab(b, (0.18, 0.3, 0.18), at((1.0 * math.cos(a), 0.4, 1.0 * math.sin(a))))
    return b


def chain(b, a, c, color="55483f"):
    a, c = V(a), V(c)
    n = max(3, int((c - a).length / 0.24))
    for i in range(n):
        p, q = a.lerp(c, i / n), a.lerp(c, min(1.0, (i + 1.25) / n))
        w, h = (0.16, 0.06) if i % 2 else (0.06, 0.16)
        b.beam(MAT, p, q, w, h, color=color if i % 2 else shade(color, 0.75))


def gear(b, at, r, rot, color):
    m = kit.basis(rot)
    at = V(at)
    outline = []
    teeth = 8
    for k in range(teeth * 4):
        a = TAU * k / (teeth * 4)
        rr = r if k % 4 in (1, 2) else r * 0.78
        outline.append((rr * math.cos(a), rr * math.sin(a)))
    b.poly_solid(MAT, [at + m @ V(x, y, -0.09) for x, y in reversed(outline)],
                 [at + m @ V(x, y, 0.09) for x, y in reversed(outline)], color)
    b.cyl(MAT, at + m @ V(0, 0, -0.14), at + m @ V(0, 0, 0.14), r * 0.28, 6, BLACK, smooth=False)


def plate(b, at, size, rot, color, key):
    m = kit.basis(rot)
    at = V(at)
    pts = []
    for k in range(6):
        a = TAU * k / 6 + noise(key, k) * 0.7
        rr = size * (0.6 + 0.6 * noise(key, "r", k))
        pts.append((rr * math.cos(a), rr * 0.75 * math.sin(a)))
    b.poly_solid(MAT, [at + m @ V(x, y, -0.035) for x, y in reversed(pts)],
                 [at + m @ V(x, y, 0.035) for x, y in reversed(pts)], color)
    for k in (0, 3):
        b.bolt(MAT, at + m @ V(pts[k][0] * 0.7, pts[k][1] * 0.7, -0.035), m @ V(0, 0, -1), 0.055, shade(color, 1.12))


def pipe_bit(b, at, length, r, rot, color):
    d = kit.basis(rot) @ V(length / 2, 0, 0)
    at = V(at)
    b.tube(MAT, [at - d, at + d], r, 7, color, caps=False)
    b.tube(MAT, [at + d, at - d], r * 0.7, 7, BLACK, caps=False)
    for p in (at - d * 0.9, at + d * 0.9):
        b.tube(MAT, [p - d * 0.08, p + d * 0.08], r * 1.4, 7, shade(color, 0.7), smooth=False)


def wheel(b, at, r, rot, color):
    m = kit.basis(rot)
    at = V(at)
    ring = [at + m @ V(r * math.cos(TAU * k / 12), r * math.sin(TAU * k / 12), 0) for k in range(13)]
    b.tube(MAT, ring, r * 0.16, 5, color, caps=False)
    for k in range(4):
        b.beam(MAT, at, at + m @ V(r * math.cos(TAU * k / 4), r * math.sin(TAU * k / 4), 0), r * 0.11, color=color)


def rebar(b, at, size, rot, color, key):
    m = kit.basis(rot)
    at = V(at)
    pts = [at + m @ V(size * (i / 3.0 - 0.5), size * 0.35 * (noise(key, i) - 0.5), size * 0.25 * (noise(key, "z", i) - 0.5))
           for i in range(4)]
    b.tube(MAT, pts, 0.045, 5, color)


def bucket(b, at, r, rot):
    b.lathe(MAT, at, [(r * 0.7, -r * 0.8), (r, r * 0.8), (r * 0.9, r * 0.8), (r * 0.62, -r * 0.7)], 10, "7a8478",
            smooth=False, rot=rot)


RUSTS = ["9a5a34", "7a4228", "8a8078", "b07a44", "5f5a58", "a83c28", "3f7a70", "c2a060"]


def junk(b, i, at, size, rot):
    kind = i % 7
    color = RUSTS[(i * 5 + 1) % len(RUSTS)]
    if kind == 0:
        gear(b, at, size, rot, color)
    elif kind == 1:
        plate(b, at, size * 1.15, rot, color, "p%d" % i)
    elif kind == 2:
        pipe_bit(b, at, size * 2.3, size * 0.28, rot, color)
    elif kind == 3:
        rebar(b, at, size * 3.0, rot, color, "r%d" % i)
    elif kind == 4:
        wheel(b, at, size, rot, color)
    elif kind == 5:
        bucket(b, at, size * 0.6, rot)
    else:
        b.box(MAT, (size * 1.5, size * 0.7, size), at, color, rot=rot)
        for s in (-1, 1):
            b.nut(MAT, V(at) + kit.basis(rot) @ V(s * size * 0.45, size * 0.36, 0), kit.basis(rot) @ V(0, 1, 0),
                  size * 0.13, shade(color, 1.12))


def fringe(centre):
    """Stuck to the underside and the rim, longest in the middle of each clump."""
    b = Build("Scrap")
    c = V(centre)
    spots = []
    for k in range(13):
        a = TAU * (k + 0.2 * noise("fa", k)) / 13
        r = 0.82 + 0.4 * noise("fr", k)
        spots.append((V(r * math.cos(a), -0.52 - 0.18 * noise("fy", k), r * math.sin(a)), 0.3 + 0.16 * noise("fs", k)))
    for k in range(6):
        a = TAU * k / 6 + 0.4
        spots.append((V(0.5 * math.cos(a), -0.68, 0.5 * math.sin(a)), 0.36))
    # Tails that hang lower, so the outline below the disc is ragged.
    for k, (x, z) in enumerate(((-1.15, -0.35), (-0.3, 0.55), (0.45, -0.6), (1.05, 0.25))):
        spots.append((V(x, -1.05 - 0.22 * noise("tail", k), z), 0.3))
    for i, (p, size) in enumerate(spots):
        rot = (noise("rx", i) * 120 - 60, noise("ry", i) * 360, noise("rz", i) * 120 - 60)
        junk(b, i, c + p, size, rot)
    for k in range(8):
        a = TAU * (k + 0.5) / 8
        junk(b, k * 3 + 1, c + V(1.36 * math.cos(a), -0.24 - 0.2 * noise("rim", k), 1.36 * math.sin(a)), 0.2,
             (noise("q", k) * 80, noise("w", k) * 360, 0))
    return b


def spill():
    b = Build("Scrap")
    for i in range(31):
        a = TAU * noise("sa", i)
        r = 1.2 + 2.1 * noise("sr", i) ** 0.7
        size = 0.24 + 0.16 * noise("ss", i)
        rot = (90 + noise("tx", i) * 30 - 15, 0, noise("tz", i) * 360)
        if i % 7 in (2, 3):
            rot = (noise("tx", i) * 10, noise("ty", i) * 360, noise("tz", i) * 14 - 7)
        junk(b, i, V(r * math.cos(a) * 1.25, size * 0.3 + 0.02, r * math.sin(a) * 0.8), size, rot)
    return b


def curve(a, pull, b, steps=14):
    """A hanging line: a quadratic sweep from a to b drawn towards pull."""
    a, pull, b = V(a), V(pull), V(b)
    return [a.lerp(pull, i / steps).lerp(pull.lerp(b, i / steps), i / steps) for i in range(steps + 1)]


def islands(bm):
    """The separate solids of a mesh under construction, each as its vertices."""
    seen, out = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        seen.add(v)
        todo, part = [v], []
        while todo:
            at = todo.pop()
            part.append(at)
            for e in at.link_edges:
                other = e.other_vert(at)
                if other not in seen:
                    seen.add(other)
                    todo.append(other)
        out.append(part)
    return out


class Solid:
    def __init__(self, points, faces):
        self.points, self.faces = points, faces
        self.tree = BVHTree.FromPolygons(points, faces)

    @classmethod
    def of(cls, part):
        order = {v: i for i, v in enumerate(part)}
        faces = sorted({f for v in part for f in v.link_faces}, key=lambda f: min(order[v] for v in f.verts))
        return cls([v.co.copy() for v in part], [[order[v] for v in f.verts] for f in faces])

    def gap(self, other):
        """How far apart two solids are, and the move that would close it."""
        if self.tree.overlap(other.tree):
            return 0.0, Vector()
        best = (1e9, Vector())
        for points, tree, sign in ((self.points, other.tree, 1.0), (other.points, self.tree, -1.0)):
            for p in points:
                near, _n, _i, dist = tree.find_nearest(p)
                if dist < best[0]:
                    best = (dist, (near - p) * sign)
        return best


def settle(b, held):
    """Nothing hangs in the air: draws each loose piece in until it touches the magnet or a piece
    that already does. held is a Solid."""
    anchored, loose = [held], [(part, Solid.of(part)) for part in islands(b.bm)]
    while loose:
        gaps = [min((solid.gap(a) for a in anchored), key=lambda g: g[0]) for _part, solid in loose]
        touching = [i for i, g in enumerate(gaps) if g[0] <= 0.004]
        if not touching:
            i = min(range(len(loose)), key=lambda i: gaps[i][0])
            part = loose[i][0]
            move = gaps[i][1] * (1.0 + 0.02 / gaps[i][0])
            for v in part:
                v.co += move
            loose[i] = (part, Solid.of(part))
            touching = [i]
        for i in reversed(touching):
            anchored.append(loose.pop(i)[1])


def drop(b):
    """Every heap of spilt scrap comes to rest on the floor."""
    heaps = []
    for part in islands(b.bm):
        solid = Solid.of(part)
        joined = [h for h in heaps if any(solid.gap(other)[0] <= 0.004 for _p, other in h)]
        heap = [(part, solid)]
        for h in joined:
            heap += h
            heaps.remove(h)
        heaps.append(heap)
    for heap in heaps:
        low = min(v.co.z for part, _solid in heap for v in part)
        for part, _solid in heap:
            for v in part:
                v.co.z -= low


def lift(b):
    """Nothing loose lies below the floor."""
    for v in b.bm.verts:
        if v.co.z < 0.0:
            v.co.z = 0.0


def turned(rot):
    """A Godot rotation (degrees about x, y, z) as Blender holds it."""
    swap = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
    return (swap @ kit.basis(rot) @ swap.transposed()).to_quaternion()


def pose(obj, rot, at=None):
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = turned(rot)
    if at is not None:
        obj.location = kit.g(at)


# The folded pose. Each lower leg tips outwards over the outer edge of its foot plates; the upper
# leg comes down from the knee to where its end of the fallen beam lies.
TIP = 55.0
HIP_DOWN = {-1: 1.08, 1: 1.14}
BEAM_DOWN, BEAM_ROT = V(0.0, 1.33, 0.3), (80.0, 0.0, 0.8)
MAGNET_DOWN, MAGNET_ROT = V(-0.45, 0.76, -1.5), (-13.0, 0.0, 11.0)


def leg_pose(side):
    """(hip position, upper turn, knee turn relative to the upper) with turns about +z in degrees."""
    pivot = V(side * 2.995, 0.0, 0.0)
    low = -side * TIP
    knee = pivot + kit.basis((0, 0, low)) @ (knee_pin(side) - pivot)
    rest = knee_pin(side) - hip(side)
    reach = math.hypot(rest.x, rest.y)
    y = HIP_DOWN[side]
    at = V(knee.x - side * math.sqrt(reach ** 2 - (knee.y - y) ** 2), y, 0.0)
    down = knee - at
    up = math.degrees(math.atan2(down.y, down.x) - math.atan2(rest.y, rest.x))
    up = (up + 180.0) % 360.0 - 180.0
    return at, up, low - up


def eye(k, centre, rot):
    a = TAU * k / 3 + 0.5
    return centre + kit.basis(rot) @ V(1.0 * math.cos(a), 0.5, 1.0 * math.sin(a))


def build(folded):
    root = kit.node("MagnetFrameFoldedModel" if folded else "MagnetFrameModel")
    for side in (-1, 1):
        upper = upper_leg(side).done(origin=hip(side), parent=root)
        lower = lower_leg(side).done(origin=knee_pin(side), parent=upper)
        if folded:
            at, up, knee = leg_pose(side)
            pose(upper, (0, 0, up), at)
            pose(lower, (0, 0, knee))
    beam = beam_part().done(origin=(0, 4.72, 0), parent=root)
    centre = V(0.0, 2.6, 0.0)
    magnet = magnet_part(centre).done(origin=centre, parent=root)
    if not folded:
        b = fringe(centre)
        mesh = magnet.data
        settle(b, Solid([v.co + kit.g(centre) for v in mesh.vertices], [list(f.vertices) for f in mesh.polygons]))
        for k in range(3):
            a = TAU * k / 3 + 0.5
            chain(b, eye(k, centre, (0, 0, 0)), (0.12 * math.cos(a), 4.2, 0.12 * math.sin(a)))
        b.tube(MAT, curve((0.45, 4.3, 0.2), (1.5, 1.1, 1.0), DRUM + V(0, 0.33, 0.15)), 0.06, 5, "34302e",
               caps=False)
        b.done(origin=centre, parent=root)
        kit.finish(root, "ph_magnet_frame.glb", 4800, 7)
        return
    pose(beam, BEAM_ROT, BEAM_DOWN)
    pose(magnet, MAGNET_ROT, MAGNET_DOWN)
    b = spill()
    drop(b)
    for k in range(3):
        a = TAU * k / 3 + 0.5
        start = eye(k, MAGNET_DOWN, MAGNET_ROT)
        chain(b, start, start + V(1.4 * math.cos(a), -start.y + 0.08, 1.4 * math.sin(a)))
    pivot = V(2.995, 0.0, 0.0)
    drum = pivot + kit.basis((0, 0, -TIP)) @ (DRUM - pivot)
    trolley = BEAM_DOWN + kit.basis(BEAM_ROT) @ V(0, -0.42, 0)
    b.tube(MAT, curve(drum, (2.6, -0.9, 1.9), trolley), 0.06, 5, "34302e", caps=False)
    lift(b)
    b.done(origin=(0, 0.2, 0), parent=root)
    kit.finish(root, "ph_magnet_frame_folded.glb", 6000, 23)


build(False)
build(True)
