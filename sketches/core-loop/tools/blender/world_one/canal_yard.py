"""The two things that stand about the yard: a crate of bung-mortar plugs and a steel site box.

mortar_crate          1.6 cube: slatted crate, iron corners, plugs standing proud, a red warning
mortar_crate_burst    the floor and irons, six boards and five plugs, in place, to be thrown
yard_box              4 wide x 3 high x 3 deep: a riveted iron site box on skids with a hasped lid
yard_box_dented       the same box stove in where it was struck

Pivots on the floor at the middle; faces -z.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_yard.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import TAU, V, g, kit, mix, noise, shade  # noqa: E402

RECIPE = "canal_yard.py"
H = 0.775
PLUG = "a8a096"
PAPER = "d8cda8"


def board(b, lo, hi, key):
    tone = mix(c.TIMBER, c.TIMBER_DRY if noise("board", key) > 0.5 else c.TIMBER_DARK, noise("bm", key))
    c.slab(b, "canal_timber", lo, hi, tone, chamfer=0.025, edge=shade(tone, 1.4))


def face_boards():
    """The crate's sides as (name, lo, hi, outward normal): three boards a side and the floor."""
    out = []
    for n, (axis, side) in enumerate(((2, -1), (0, 1), (2, 1), (0, -1))):
        for k, (y0, y1) in enumerate(((0.1, 0.4), (0.46, 0.76), (0.82, 1.12))):
            lo, hi = [-H + 0.1, y0, -H + 0.1], [H - 0.1, y1, H - 0.1]
            edge = sorted((side * (H - 0.09), side * (H - 0.01)))
            lo[axis], hi[axis] = edge
            out.append(((n, k), tuple(lo), tuple(hi), (axis, side)))
    return out


def corner(b, sx, sz):
    """An iron angle up one corner, bolted at each board."""
    x0, x1 = sorted((sx * (H - 0.16), sx * H))
    z0, z1 = sorted((sz * (H - 0.16), sz * H))
    c.slab(b, "sluice_iron", (x0, 0.0, z0), (x1, 1.2, z1), c.IRON, chamfer=0.035, edge=c.IRON_EDGE)
    for y in (0.25, 0.61, 0.97):
        b.bolt("sluice_iron", (sx * (H - 0.08), y, sz * H), (0, 0, sz), 0.045, c.IRON_EDGE, h=0.025)


def warning(b):
    """A red diamond with a black bar and dot on the face the ball meets."""
    z = -H + 0.01
    mid = V(0.0, 0.61, z)
    pts = [mid + V(0, 0.42, 0), mid + V(0.42, 0, 0), mid + V(0, -0.42, 0), mid + V(-0.42, 0, 0)]
    c.stroke(b, "sluice_iron", pts + pts[:1], 0.09, (0, 0, -1), c.PAINT_RUST, key="diamond", wear=0.15)
    c.stroke(b, "sluice_iron", [mid + V(0, 0.2, 0), mid + V(0, -0.08, 0)], 0.1, (0, 0, -1), c.PAINT_BLACK,
             lift=0.02, key="bar")
    c.stroke(b, "sluice_iron", [mid + V(0, -0.2, 0), mid + V(0, -0.24, 0)], 0.1, (0, 0, -1), c.PAINT_BLACK,
             lift=0.02, key="dot")


def plug(b, x, z, top, key, lean=(0.0, 0.0)):
    """A tapered bung of mortar in a paper collar, with a stub of fuse."""
    base = V(x, top - 0.62, z)
    tip = V(x + lean[0], top, z + lean[1])
    mid = base.lerp(tip, 0.62)
    b.tube("sluice_iron", [base, mid, tip], [0.17, 0.2, 0.15], 9, PLUG, smooth=False)
    b.tube("sluice_iron", [base.lerp(tip, 0.55), base.lerp(tip, 0.72)], 0.212, 9, PAPER, caps=False, smooth=False)
    b.tube("sluice_iron", [tip, tip + V(0.02, 0.09, 0.0), tip + V(0.09 * (noise(key) - 0.5), 0.15, 0.06)], 0.018, 5,
           c.PAINT_RUST)


PLUGS = [(-0.4, -0.38, 1.39, (0.02, -0.03)), (0.1, -0.42, 1.31, (-0.04, 0.0)), (0.46, -0.2, 1.42, (0.05, 0.02)),
         (-0.45, 0.14, 1.3, (-0.02, 0.03)), (0.02, 0.06, 1.45, (0.0, 0.05)), (0.4, 0.36, 1.33, (0.03, -0.02)),
         (-0.18, 0.44, 1.4, (-0.05, 0.02))]


def base(b):
    """The floor, the corner irons and the straw: what holds the boards and plugs."""
    board(b, (-H + 0.06, 0.0, -H + 0.06), (H - 0.06, 0.12, H - 0.06), "floor")
    for sx in (-1, 1):
        for sz in (-1, 1):
            corner(b, sx, sz)
    b.lump("canal_timber", (0, 0.86, 0), (1.46, 0.42, 1.46), "straw", c.TIMBER_DRY)


def crate():
    root = kit.node("MortarCrateModel")
    b = c.Build("MortarCrate")
    base(b)
    for key, lo, hi, _face in face_boards():
        board(b, lo, hi, key)
    warning(b)
    for n, (x, z, top, lean) in enumerate(PLUGS):
        plug(b, x, z, top, n, lean)
    b.done(parent=root)
    boxes = c.Boxes()
    boxes.add("crate", [V(-H, 0.0, -H), V(H, 1.6, H)], "MortarCrate")
    c.ship(root, "mortar_crate", "prop", RECIPE,
           "Slatted crate with iron corners, a red warning diamond and seven plugs of bung mortar with fuses",
           "floor, middle; warning towards -z", boxes)

    root = kit.node("MortarCrateBurstModel")
    b = c.Build("CrateBase")
    base(b)
    b.done(parent=root)
    for n, (axis_side, k) in enumerate((((2, -1), 1), ((0, 1), 0), ((0, 1), 2), ((2, 1), 1), ((0, -1), 0), ((0, -1), 2))):
        b = c.Build("CrateBoard%d" % (n + 1))
        _key, lo, hi, _face = [f for f in face_boards() if f[3] == axis_side and f[0][1] == k][0]
        board(b, lo, hi, ("burst", n))
        b.done(origin=tuple((p + q) / 2.0 for p, q in zip(lo, hi)), parent=root)
    for n, (x, z, top, lean) in enumerate(PLUGS[:5]):
        b = c.Build("MortarPlug%d" % (n + 1))
        plug(b, x, z, top, n, lean)
        b.done(origin=(x, top - 0.3, z), parent=root)
    c.ship(root, "mortar_crate_burst", "chunk", RECIPE,
           "The floor, irons and straw, six boards and five plugs where they stood, to be thrown; visual chunks, "
           "no collision",
           "model origin as the whole crate; each piece's node sits at its own middle")


# The site box: half width, height of the body, half depth.
BX, BY, BZ = 1.86, 2.55, 1.34


def dent(p, normal, dented):
    """Where a point of a wall goes once the box has been struck on its front left and its side."""
    if not dented:
        return p
    out = V(p)
    for centre, reach, depth, face in ((V(0.75, 1.35, -BZ), 1.35, 0.55, V(0, 0, -1)),
                                       (V(-BX, 1.0, 0.3), 1.0, 0.32, V(-1, 0, 0))):
        if V(normal).dot(face) < 0.5:
            continue
        d = (p - centre).length / reach
        if d < 1.0:
            crease = 0.8 + 0.4 * noise("crease", round(p.x, 1), round(p.y, 1), round(p.z, 1))
            out -= face * depth * (1.0 - d * d) * crease
    return out


def wall(b, centre, normal, width, height, dented, key):
    """One side of the box: a plate with thickness, fine enough to fold."""
    n = V(normal)
    up = V(0, 1, 0) if abs(n.y) < 0.5 else V(0, 0, 1)
    right = up.cross(n)
    cols, rows = 8, 6
    outer = [[V(centre) + right * width * (j / cols - 0.5) + up * height * (i / rows - 0.5) for j in range(cols + 1)]
             for i in range(rows + 1)]
    inner = [[dent(p - n * 0.08, n, dented) for p in row] for row in outer]
    outer = [[dent(p, n, dented) for p in row] for row in outer]
    faces = b.sheet("sluice_iron", outer, inner, c.PLATE, inner_color=c.PLATE_DARK, edge_color=c.IRON_EDGE,
                    smooth=False)
    for k, f in enumerate(faces[:rows * cols]):
        j, i = k % cols, k // cols
        b.p.paint([f], "sluice_iron", shade(c.PLATE, 0.9 + 0.2 * noise(key, i // 2, j // 3)))


def site_box(asset, name, dented):
    root = kit.node(name + "Model")
    b = c.Build(name)
    mid = 0.25 + BY / 2.0
    wall(b, (0, mid, -BZ), (0, 0, -1), 2 * BX, BY, dented, "front")
    wall(b, (0, mid, BZ), (0, 0, 1), 2 * BX, BY, dented, "back")
    wall(b, (-BX, mid, 0), (-1, 0, 0), 2 * BZ - 0.16, BY, dented, "left")
    wall(b, (BX, mid, 0), (1, 0, 0), 2 * BZ - 0.16, BY, dented, "right")
    # Corner castings and the rim the lid sits on.
    for sx in (-1, 1):
        for sz in (-1, 1):
            c.slab(b, "sluice_iron", (sx * BX - 0.12, 0.2, sz * BZ - 0.12), (sx * BX + 0.12, 0.25 + BY, sz * BZ + 0.12),
                   c.IRON, chamfer=0.05, edge=c.IRON_EDGE)
            for y in (0.45, 1.5, 2.55):
                b.bolt("sluice_iron", (sx * (BX - 0.02), y, sz * (BZ + 0.12)), (0, 0, sz), 0.06, c.IRON_EDGE, h=0.035)
    # The lid, lifted a finger where the box is stove in.
    tilt = 0.14 if dented else 0.0
    lid = [V(-BX - 0.14, 0, -BZ - 0.14), V(BX + 0.14, 0, -BZ - 0.14), V(BX + 0.14, 0, BZ + 0.14),
           V(-BX - 0.14, 0, BZ + 0.14)]
    rise = lambda p, y: V(p.x, y + tilt * max(0.0, p.x / BX) * (1.0 if p.z < 0 else 0.3), p.z)
    faces = b.poly_solid("sluice_iron", [rise(p, 2.92) for p in lid], [rise(p, 0.25 + BY) for p in lid], c.PLATE_DARK)
    c.solid(b, faces)
    for x in (-1.2, 0.0, 1.2):
        y = 2.93 + tilt * max(0.0, x / BX) * 0.65
        c.slab(b, "sluice_iron", (x - 0.09, y - 0.02, -BZ - 0.16), (x + 0.09, y + 0.06, BZ + 0.16), c.IRON,
               chamfer=0.02, edge=c.IRON_EDGE)
    # Hasp and padlock on the front, the skids underneath, the stencil.
    hasp = dent(V(-0.55, 2.75, -BZ), (0, 0, -1), dented)
    c.slab(b, "sluice_iron", (hasp.x - 0.14, 2.45, hasp.z - 0.07), (hasp.x + 0.14, 2.86, hasp.z - 0.01), c.IRON,
           chamfer=0.02, edge=c.IRON_EDGE)
    c.slab(b, "sluice_iron", (hasp.x - 0.11, 2.18, hasp.z - 0.13), (hasp.x + 0.11, 2.42, hasp.z - 0.03), "c9a34a",
           chamfer=0.04, edge="e8c878")
    b.tube("sluice_iron", [(hasp.x - 0.06, 2.4, hasp.z - 0.08), (hasp.x - 0.06, 2.55, hasp.z - 0.08),
                           (hasp.x + 0.06, 2.55, hasp.z - 0.08), (hasp.x + 0.06, 2.4, hasp.z - 0.08)], 0.025, 6,
           c.IRON_EDGE)
    for x in (-1.45, 1.45):
        c.slab(b, "sluice_iron", (x - 0.2, 0.0, -BZ - 0.02), (x + 0.2, 0.26, BZ + 0.02), c.IRON_DARK, chamfer=0.07,
               edge=c.IRON_EDGE)
    for k, x in enumerate((1.32, 0.92, 0.52)):
        path = [dent(V(x + 0.3 * u, 0.5 + 0.55 * u, -BZ), (0, 0, -1), dented) for u in (0.0, 0.5, 1.0)]
        c.stroke(b, "sluice_iron", path, 0.14, (0, 0, -1), "d8a93a", lift=0.02, key=("hazard", k), wear=0.3)
    for j, ch in enumerate("47"):
        for path in c.DIGITS[ch]:
            pts = [dent(V(-0.75 - j * 0.45 - x * 0.16, 1.15 + y * 0.16, -BZ), (0, 0, -1), dented) for x, y in path]
            c.stroke(b, "sluice_iron", pts, 0.09, (0, 0, -1), c.PAINT_WHITE, lift=0.02, key=("no", j))
    c.stood_in_water(b, 1.1)
    b.done(parent=root)
    boxes = c.Boxes()
    boxes.add("box", [V(-2.0, 0.0, -1.5), V(2.0, 3.07 if dented else 3.0, 1.5)], name)
    c.ship(root, asset, "park_large", RECIPE,
           ("The site box stove in on its front and one side, lid sprung" if dented else
            "A steel site box on skids: riveted corners, strapped lid, hasp and padlock, stencil 47"),
           "floor, middle; hasp towards -z", boxes)


crate()
site_box("yard_box", "YardBox", False)
site_box("yard_box_dented", "YardBoxDented", True)
