"""Kilns dressing kit (world 4, night), used by both of its parks.

A fired-clay works between two shifts: ware drying on racks, clay boxes in columns, brick stacked crosswise so
the air gets through, coal beside the shovel that moves it, brooms hung with their bristles off the ground. Nothing
is thrown away: a cracked pot goes on the heap of sherds that is ground up for the next clay. Cold things are pale or
grey; no part of a prop looks hot. The post lamp's glass is a plain pale pane, its light comes from the park's air rows.

blender -b --factory-startup --threads 2 --python-exit-code 1 -P \
  sketches/core-loop/tools/blender/park/props/kilns.py -- \
  [--out-dir D] [--only k1,k2] [--count-only] [--preview-dir D]
"""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import kit
from kit import C, of, shade, tint

K = kit.Kit("kilns", polish_opts={"detail": 1})

CELADON = of("plain", "8fae94")
TEA = of("plain", "6a4a30")
CRACKLE = of("plain", "d8d4c6")
BISCUIT = of("stone", "c3a07e")
CLAY = of("stone", "a27c5d")
WET = of("stone", "77604c")
FIREBRICK = of("stone", "b59a7c")
BRICK = of("stone", "845240")
SALT = of("stone", "dfe3e4")
SACK = of("cloth", "a89a7c")
COAL = of("stone", "2b2c30")
LAVA = of("stone", "5a5e63")
BRONZE = of("iron", "6f5c3e")
IRON = C["iron"]
STRAW = of("leaf", "a08c58")
WOOD = C["timber"]
WOOD_D = C["timber_dark"]
WOOD_G = C["timber_grey"]
TAU = math.tau
FLAT = math.pi / 2


def lathe(p, loc, outline, col, segs=10, rot=(0, 0, 0), style="flat"):
    """A turned thing: `outline` is [(radius, height), ...] from the foot up, closed at both ends."""
    part = p.part(style)
    m = kit.common.mtx(loc, rot)
    rows = [[part.bm.verts.new(m @ kit.Vector((r * math.cos(TAU * i / segs), r * math.sin(TAU * i / segs), z)))
             for i in range(segs)] for r, z in outline]
    faces = [part.bm.faces.new((low[i], low[(i + 1) % segs], high[(i + 1) % segs], high[i]))
             for low, high in zip(rows, rows[1:]) for i in range(segs)]
    faces += [part.bm.faces.new(rows[0][::-1]), part.bm.faces.new(rows[-1])]
    p.paint(part, faces, col)
    return faces


def pot(p, loc, r, h, col, segs=10, lip=True):
    """A turned pot: narrow foot, full shoulder, and with `lip` a drawn-in neck round a dark mouth."""
    outline = [(r * 0.58, 0), (r * 0.9, h * 0.3), (r, h * 0.56), (r * 0.86, h * 0.8)]
    outline += [(r * 0.6, h * 0.9), (r * 0.68, h)] if lip else [(r * 0.8, h)]
    lathe(p, loc, outline, col, segs)
    p.cyl(outline[-1][0] * 0.82, 0.06, (loc[0], loc[1], loc[2] + h - 0.02), shade(TEA, 0.6), segs=segs, style="flat")


def bowl(p, loc, r, col, segs=10, turn=1.0):
    """turn -1 stands it on its mouth, as bowls are stacked to dry."""
    outline = [(r * 0.36, 0), (r * 0.42, r * 0.1), (r * 0.85, r * 0.34), (r, r * 0.6)]
    if turn < 0:
        outline = [(k, r * 0.6 - z) for k, z in reversed(outline)]
    lathe(p, loc, outline, col, segs)


def saggar(p, loc, r, h, col, segs=12):
    """A plain clay box: straight wall, rounded foot, a wad line where it sat on the one below."""
    lathe(p, loc, [(r * 0.94, 0), (r, h * 0.08), (r, h * 0.88), (r * 0.93, h * 0.92), (r * 0.93, h)], col, segs)


def shovel(p, foot, top, col=IRON):
    p.rod(foot, top, 0.035, WOOD, segs=5)
    d = [top[i] - foot[i] for i in range(3)]
    n = math.sqrt(sum(k * k for k in d))
    u = [k / n for k in d]
    p.beam(tuple(foot[i] - u[i] * 0.05 for i in range(3)), tuple(foot[i] + u[i] * 0.42 for i in range(3)), 0.34, col, h=0.04)
    p.box((0.26, 0.05, 0.05), top, WOOD_D)


def broom(p, x, y, z, length, col=STRAW, lean=0.0):
    """Hung by its handle's end, bristles down."""
    p.rod((x, y, z), (x + lean, y, z - length), 0.03, WOOD, segs=5)
    p.cyl(0.09, 0.18, (x + lean, y, z - length), WOOD_D, segs=8, style="hard_smooth")
    p.cyl(0.24, 0.5, (x + lean * 1.2, y, z - length - 0.32), col, segs=8, r2=0.1, style="soft")


HEAP = ((1.0, 0.0), (0.88, 0.34), (0.62, 0.72), (0.32, 0.94), (0.08, 1.0))


def heap(p, r, h, col):
    lathe(p, (0, 0, 0), [(r * k, h * z) for k, z in HEAP], col, 14)


def on_heap(x, y, r, h, sunk):
    """The skin of a heap at x, y, less `sunk`, or the ground beside it."""
    at = math.hypot(x, y) / r * 1.1
    for (k0, z0), (k1, z1) in zip(HEAP, HEAP[1:]):
        if k1 <= at <= k0:
            return h * (z0 + (z1 - z0) * (k0 - at) / (k0 - k1)) - sunk
    return h - sunk if at < 1.0 else 0.0


def trestle(p, w, h, col=WOOD_G, d=0.55):
    for s in (-1, 1):
        p.beam((s * w / 2, -d, 0), (s * w / 2, 0, h), 0.13, col)
        p.beam((s * w / 2, d, 0), (s * w / 2, 0, h), 0.13, shade(col, 0.85))
        p.beam((s * w / 2, -d * 0.55, h * 0.42), (s * w / 2, d * 0.55, h * 0.42), 0.09, WOOD_D)
    p.beam((-w / 2 - 0.2, 0, h), (w / 2 + 0.2, 0, h), 0.15, col)


@K.kind("pot_stack", tags=["ware"], variants="abc",
        story="Finished pots counted onto a plank, big ones at the foot, set aside to cool.")
def pot_stack(p, v, rng):
    glaze = {"a": (CELADON, CRACKLE), "b": (TEA, CELADON), "c": (CRACKLE, TEA)}[v]
    p.box((3.0, 1.3, 0.12), (0, 0, 0.14), WOOD_G)
    for s in (-1, 1):
        p.box((0.16, 1.3, 0.16), (s * 1.1, 0, 0.08), WOOD_D)
    if v == "c":
        for i in range(3):
            pot(p, (-0.95 + i * 0.95, 0.05, 0.2), 0.46, 1.25, tint(glaze[i % 2], rng, 0.05), segs=12)
        for i in range(2):
            bowl(p, (-0.48 + i * 0.95, -0.42, 0.16), 0.24, tint(glaze[1], rng, 0.05))
    else:
        for i in range(4):
            for j in range(2):
                pot(p, (-1.05 + i * 0.7, -0.33 + j * 0.66, 0.16), 0.3, 0.72, tint(glaze[(i + j) % 2], rng, 0.05))
        p.box((2.6, 1.0, 0.06), (0, 0, 0.91), WOOD)
        for i in range(3):
            pot(p, (-0.7 + i * 0.7, 0, 0.93), 0.27, 0.6, tint(glaze[i % 2], rng, 0.05))
        if v == "b":
            bowl(p, (1.05, 0.2, 0.93), 0.26, CRACKLE, turn=-1)


@K.kind("ware_rack", tags=["ware"], variants="ab",
        story="Boards of bowls drying on a rack, each board carried in by one pair of arms.")
def ware_rack(p, v, rng):
    w, h, shelves = (3.4, 2.5, 3) if v == "a" else (2.4, 2.9, 4)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.beam((sx * w / 2, sy * 0.42, 0), (sx * w / 2, sy * 0.42, h), 0.13, tint(WOOD_G, rng, 0.06))
        p.beam((sx * w / 2, -0.42, 0.2), (sx * w / 2, 0.42, h - 0.3), 0.08, WOOD_D)
    for k in range(shelves):
        z = 0.42 + k * (h - 0.55) / shelves
        p.box((w + 0.5, 0.9, 0.07), (0, 0, z), tint(WOOD, rng, 0.06))
        n = 6 if v == "a" else 4
        for i in range(n):
            if k == shelves - 1 and i > n - 3:
                continue
            col = tint((BISCUIT, CLAY, BISCUIT, CELADON)[k % 4], rng, 0.05)
            x = -w / 2 + 0.3 + i * (w - 0.6) / (n - 1)
            if k % 2:
                bowl(p, (x, 0, z + 0.015), 0.24, col, segs=8, turn=-1)
            else:
                pot(p, (x, 0, z + 0.015), 0.19, 0.42, col, segs=8, lip=False)


@K.kind("saggar_row", tags=["ware"], variants="abc",
        story="Clay boxes in columns, the lid of the last one leaning where somebody looked in.")
def saggar_row(p, v, rng):
    tall = {"a": (4, 5, 3), "b": (3, 1), "c": (2, 4, 4, 1)}[v]
    for i, n in enumerate(tall):
        x, y = (i - (len(tall) - 1) / 2) * 1.12, 0.12 * (-1) ** i
        for k in range(n):
            saggar(p, (x + rng.uniform(-0.03, 0.03), y + rng.uniform(-0.03, 0.03), k * 0.44), 0.52, 0.44, tint(FIREBRICK if (i + k) % 3 else CLAY, rng, 0.08))
        p.cyl(0.55, 0.08, (x, y, n * 0.44 + 0.01), tint(FIREBRICK, rng, 0.05), segs=12, style="flat")
    p.cyl(0.52, 0.09, ((len(tall) / 2) * 1.12 + 0.05, -0.55, 0.49), BISCUIT, segs=12, rot=(0.0, 1.2, 0.3), style="hard_smooth")


@K.kind("brick_pile", tags=["brick"], variants="abc",
        story="New brick stacked crosswise, open enough that the night air cools the middle.")
def brick_pile(p, v, rng):
    if v == "c":
        for i in range(16):
            a = TAU * i / 16 * 1.7
            r = rng.uniform(0.1, 1.1)
            p.box((0.52, 0.25, 0.17), (r * math.cos(a), r * math.sin(a), 0.09 + 0.16 * (i % 4) * (1.1 - r)), tint(BRICK, rng, 0.12),
                  rot=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), rng.uniform(0, 3)), style="fine")
        return
    n, rows = (5, 7) if v == "a" else (4, 4)
    size = n * 0.32
    for k in range(rows):
        for i in range(n):
            if k == rows - 1 and i >= n - 2:
                continue
            at = (i - (n - 1) / 2) * 0.32
            loc = (at, 0, 0.1 + k * 0.19) if k % 2 else (0, at, 0.1 + k * 0.19)
            dims = (0.24, size, 0.18) if k % 2 else (size, 0.24, 0.18)
            p.box(dims, loc, tint(BRICK if (k + i) % 4 else FIREBRICK, rng, 0.1), style="fine")
    p.box((0.5, 0.24, 0.17), (size * 0.8, -0.3, 0.09), tint(BRICK, rng), rot=(0, 0, 0.7), style="fine")


@K.kind("coal_heap", tags=["coal"], variants="ab",
        story="Coal tipped beside the fire it feeds, a shovel standing in it.")
def coal_heap(p, v, rng):
    s = 1.0 if v == "a" else 0.72
    heap(p, 1.75 * s, 0.72 * s, COAL)
    for i in range(22 if v == "a" else 14):
        a = TAU * i * 0.381966
        r = s * rng.uniform(0.3, 1.5)
        x, y = r * math.cos(a) * 1.15, r * math.sin(a)
        lump = rng.uniform(0.11, 0.24)
        p.ico(lump, (x, y, max(lump * 0.9, on_heap(x, y, 1.75 * s, 0.72 * s, 0.04))), tint(COAL, rng, 0.1), subdiv=1, style="flat", jit=0.03)
    shovel(p, (0.3 * s, -0.55 * s, 0.42 * s), (0.75 * s, -1.4 * s, 1.75))
    if v == "b":
        p.cyl(0.34, 0.5, (-1.3, -0.4, 0.25), IRON, segs=8, r2=0.42, style="flat")
        p.cyl(0.36, 0.05, (-1.3, -0.4, 0.47), COAL, segs=10, style="flat")


@K.kind("broom_rack", tags=["tool"], variants="ab",
        story="Brooms hung by their handles so the bristles keep their shape, and a rake for the ash.")
def broom_rack(p, v, rng):
    w = 2.3 if v == "a" else 1.6
    trestle(p, w, 2.2)
    for i in range(4 if v == "a" else 2):
        broom(p, -w / 2 + 0.38 + i * 0.5, -0.08, 2.2, 1.2 + 0.1 * (i % 2), tint(STRAW, rng, 0.08), 0.04 * (i - 1))
    x = w / 2 - 0.25
    p.rod((x, 0.09, 2.2), (x, 0.12, 0.5), 0.03, WOOD, segs=5)
    p.box((0.6, 0.07, 0.08), (x, 0.12, 0.5), WOOD_D)
    for i in range(5):
        p.box((0.04, 0.05, 0.2), (x - 0.24 + i * 0.12, 0.12, 0.38), IRON)


@K.kind("tool_rack", tags=["tool"], variants="ab",
        story="Long tongs and pokers against a rail, longest at the back; the hot end always stands down.")
def tool_rack(p, v, rng):
    trestle(p, 1.9, 1.5, WOOD_D, 0.45)
    for i in range(5 if v == "a" else 3):
        x = -0.7 + i * 0.34
        top = 2.3 + 0.18 * (i % 3)
        p.rod((x, -0.75, 0.04), (x + 0.05, 0.18, top), 0.032, tint(IRON, rng, 0.1), segs=5)
        if i % 2:
            p.torus(0.1, 0.025, (x + 0.05, 0.2, top + 0.08), IRON, rot=(FLAT, 0, 0), major=8, minor=4)
        else:
            p.rod((x + 0.12, -0.75, 0.04), (x - 0.02, 0.18, top), 0.032, tint(IRON, rng, 0.1), segs=5)
    if v == "b":
        p.cyl(0.36, 0.6, (0.75, -0.55, 0.3), WOOD_G, segs=12, r2=0.42, style="hard_smooth")
        for z in (0.14, 0.46):
            p.torus(0.39, 0.03, (0.75, -0.55, z), IRON, major=12, minor=4)
        p.cyl(0.35, 0.03, (0.75, -0.55, 0.56), LAVA, segs=12, style="flat")


@K.kind("timber_rick", tags=["wood"], variants="ab",
        story="Split wood for the long fires, bark side up, chocked at both ends.")
def timber_rick(p, v, rng):
    rows, cols = (4, 7) if v == "a" else (3, 5)
    for k in range(rows):
        for i in range(cols - (k == rows - 1) * 2):
            y = (i - (cols - 1) / 2) * 0.34 + 0.16 * (k % 2)
            p.cyl(0.18, 2.5 + rng.uniform(-0.15, 0.15), (rng.uniform(-0.08, 0.08), y, 0.18 + k * 0.27), tint((WOOD_D, WOOD_G, WOOD)[(i + k) % 3], rng, 0.08), segs=7, rot=(0, FLAT, 0), style="flat")
    for s in (-1, 1):
        for x in (-0.8, 0.8):
            p.beam((x, s * (cols * 0.17 + 0.16), 0), (x, s * (cols * 0.17 + 0.26), rows * 0.3 + 0.25), 0.11, WOOD_G)


@K.kind("rope_coil", tags=["rope"], variants="ab",
        story="Rope laid down in one long coil, its end tucked so it runs out clean.")
def rope_coil(p, v, rng):
    for k in range(5 if v == "a" else 3):
        p.torus(0.62 - 0.02 * (k % 2), 0.075, (0.02 * (-1) ** k, 0, 0.08 + k * 0.13), tint(C["canvas_dark"], rng, 0.08), major=16, minor=5, style="flat")
    p.rod((0.6, 0, 0.08), (1.25, -0.4, 0.07), 0.07, C["canvas_dark"], segs=5)
    if v == "b":
        p.cyl(0.3, 0.16, (-1.0, 0.4, 0.42), IRON, segs=12, rot=(1.3, 0, 0.5), style="hard_smooth")
        p.box((0.2, 0.3, 0.62), (-1.0, 0.4, 0.34), WOOD_D, rot=(-0.27, 0, 0.5))
        for k in range(2):
            p.torus(0.42, 0.07, (-0.9, -0.55, 0.08 + k * 0.12), C["canvas"], major=14, minor=5, style="flat")


@K.kind("post_lamp", tags=["lamp"], variants="ab",
        story="A lamp on a post, hung low over the place where hands work.")
def post_lamp(p, v, rng):
    h = 3.4 if v == "a" else 2.6
    p.box((0.7, 0.7, 0.24), (0, 0, 0.12), LAVA, style="hard_smooth", jit=0.02)
    p.beam((0, 0, 0.1), (0, 0, h), 0.2, WOOD_G)
    p.beam((0, 0, h - 0.12), (0.85, 0, h - 0.12), 0.13, WOOD_G)
    p.beam((0, 0, h - 0.75), (0.5, 0, h - 0.16), 0.09, WOOD_D)
    p.rod((0.75, 0, h - 0.18), (0.75, 0, h - 0.42), 0.02, IRON, segs=5)
    z = h - 0.86
    p.cyl(0.24, 0.05, (0.75, 0, z), IRON, segs=8)
    p.cyl(0.17, 0.32, (0.75, 0, z + 0.18), CRACKLE, segs=8, style="round")
    for k in range(4):
        a = TAU * k / 4 + 0.4
        p.rod((0.75 + 0.21 * math.cos(a), 0.21 * math.sin(a), z), (0.75 + 0.21 * math.cos(a), 0.21 * math.sin(a), z + 0.38), 0.016, IRON, segs=4)
    p.cyl(0.3, 0.16, (0.75, 0, z + 0.44), IRON, segs=8, r2=0.07, style="hard_smooth")
    if v == "b":
        p.cyl(0.05, 0.3, (-0.14, 0, 1.5), IRON, segs=6, rot=(0, FLAT, 0))
        p.torus(0.2, 0.05, (-0.24, 0, 1.3), C["canvas_dark"], rot=(0, FLAT, 0), major=12, minor=4)


@K.kind("salt_sacks", tags=["salt"], variants="ab",
        story="Raked salt in sacks, one open with the scoop left standing in it.")
def salt_sacks(p, v, rng):
    spots = ((-0.62, 0.1, 0, 0.1), (0.1, 0.2, 0, -0.2), (0.8, 0.0, 0, 0.3), (-0.25, 0.12, 0.42, 0.5)) if v == "a" else ((-0.4, 0, 0, 0.3), (0.4, 0.1, 0, -0.1))
    for x, y, z, r in spots:
        p.uv(0.42, (x, y, z + 0.22), tint(SACK, rng, 0.07), scale=(1.0, 0.72, 0.56), rot=(0, 0, r), u=10, v=7, style="flat")
        p.cyl(0.08, 0.16, (x + 0.42 * math.cos(r), y + 0.42 * math.sin(r), z + 0.24), SACK, segs=6, rot=(0, FLAT, r), style="flat")
    p.cyl(0.36, 0.62, (0.55, -0.72, 0.31), SACK, segs=12, r2=0.33, style="soft", jit=0.02)
    p.ico(0.31, (0.55, -0.72, 0.62), SALT, scale=(1, 1, 0.5), subdiv=1, style="soft")
    p.rod((0.6, -0.72, 0.66), (0.86, -0.95, 1.08), 0.028, WOOD, segs=5)
    p.ico(0.62, (-0.5, -0.8, 0.08), SALT, scale=(1.2, 0.9, 0.2), subdiv=1, style="soft")


@K.kind("clay_tub", tags=["clay"], variants="ab",
        story="Clay left to stiffen under a wet cloth, cut with a wire this evening.")
def clay_tub(p, v, rng):
    p.cyl(0.85, 0.6, (0, 0, 0.3), WOOD_G, segs=16, r2=0.95, style="hard_smooth")
    for z in (0.14, 0.48):
        p.torus(0.92, 0.035, (0, 0, z), IRON, major=18, minor=4)
    p.cyl(0.84, 0.06, (0, 0, 0.56), WET, segs=16, style="flat")
    p.box((0.62, 0.5, 0.38), (-0.2, 0.1, 0.76), WET, rot=(0, 0, 0.3), style="soft")
    p.box((0.66, 0.54, 0.06), (-0.2, 0.1, 0.97), C["canvas_stain"], rot=(0, 0.05, 0.3), style="soft")
    for i in range(3 if v == "a" else 1):
        p.box((0.46, 0.4, 0.34), (1.35 + 0.02 * i, 0.1 - 0.46 * (i % 2), 0.17 + 0.34 * (i // 2)), tint(WET, rng, 0.06), rot=(0, 0, 0.15 * i), style="soft")
    p.box((1.3, 0.8, 0.05), (1.4, -0.15, 0.02), WOOD)


@K.kind("glaze_board", tags=["ware"], variants="ab",
        story="Test tiles on a board, a row to a firing: grey green, tea brown and crackle white.")
def glaze_board(p, v, rng):
    for s in (-1, 1):
        p.beam((s * 0.85, 0.5, 0), (s * 0.75, -0.02, 2.1), 0.1, WOOD_D)
        p.beam((s * 0.85, -0.3, 0), (s * 0.75, 0.0, 2.1), 0.1, WOOD_G)
    p.box((2.0, 0.08, 1.35), (0, -0.16, 1.35), WOOD, rot=(-0.1, 0, 0))
    cols = (CELADON, TEA, CRACKLE, shade(CELADON, 0.8), LAVA)
    for r in range(4):
        for c in range(6):
            if v == "b" and (r * 6 + c) in (7, 22, 23):
                continue
            z = 0.88 + r * 0.31
            p.box((0.24, 0.05, 0.24), (-0.78 + c * 0.31, -0.205 + (z - 1.35) * 0.1, z), tint(cols[(r + c * 2) % 5], rng, 0.08), rot=(-0.1, 0, 0), style="fine")


@K.kind("hand_barrow", tags=["cart"], variants="ab",
        story="A flat barrow parked with its handles up, ready for the next load.")
def hand_barrow(p, v, rng):
    for s in (-1, 1):
        p.beam((s * 0.42, -1.1, 0.62), (s * 0.3, 1.15, 0.42), 0.1, WOOD_G)
        p.beam((s * 0.4, -0.4, 0.55), (s * 0.44, -0.5, 0.0), 0.09, WOOD_D)
    for i in range(5):
        p.box((0.86, 0.26, 0.05), (0, -0.4 + i * 0.29, 0.6 - i * 0.026), tint(WOOD, rng, 0.08))
    p.torus(0.36, 0.05, (0, 1.1, 0.41), IRON, rot=(0, FLAT, 0), major=16, minor=5, style="flat")
    p.cyl(0.09, 0.44, (0, 1.1, 0.41), WOOD_D, segs=8, rot=(0, FLAT, 0))
    for k in range(3):
        p.beam((0, 1.1 - 0.34 * math.cos(k * TAU / 6), 0.41 - 0.34 * math.sin(k * TAU / 6)), (0, 1.1 + 0.34 * math.cos(k * TAU / 6), 0.41 + 0.34 * math.sin(k * TAU / 6)), 0.05, WOOD_G)
    if v == "a":
        for i in range(3):
            for j in range(2):
                pot(p, (-0.24 + j * 0.48, -0.32 + i * 0.4, 0.57), 0.2, 0.44, tint((CELADON, BISCUIT)[(i + j) % 2], rng, 0.05), segs=8, lip=False)
    else:
        for i in range(8):
            p.box((0.46, 0.22, 0.15), (-0.24 + 0.48 * (i % 2), -0.36 + (i // 2 % 2) * 0.5, 0.665 + 0.145 * (i // 4) - 0.045 * (i // 2 % 2)), tint(BRICK, rng, 0.1), style="fine")


@K.kind("sherd_heap", tags=["ware"], variants="abc",
        story="Pots that cracked in the fire, kept: ground small, they go into the next clay.")
def sherd_heap(p, v, rng):
    s = {"a": 1.0, "b": 0.7, "c": 1.25}[v]
    heap(p, 1.35 * s, 0.4 * s, shade(BISCUIT, 0.8))
    for i in range(int(20 * s)):
        a = TAU * i * 0.381966
        r = 1.45 * s * math.sqrt((i + 0.5) / (20 * s))
        z = max(0.05, on_heap(r * math.cos(a), r * math.sin(a), 1.35 * s, 0.4 * s, 0.04))
        col = tint((CELADON, BISCUIT, TEA, CRACKLE, CLAY)[i % 5], rng, 0.08)
        big = rng.uniform(0.16, 0.32)
        p.cyl(big, big * 0.8, (r * math.cos(a), r * math.sin(a), z), col, segs=6, r2=big * 0.5,
              rot=(rng.uniform(-1.4, 1.4), rng.uniform(-1.4, 1.4), a), style="flat")
    pot(p, (0.2 * s, 0.1, 0.28 * s), 0.34, 0.75, CRACKLE, segs=10)


@K.kind("casting_flask", tags=["cast"], variants="ab",
        story="Half a mould in its iron rings, dried loam still in it, waiting for its other half.")
def casting_flask(p, v, rng):
    r = 1.0 if v == "a" else 0.75
    for k, (z, rr) in enumerate(((0.1, 1.12), (0.55, 1.05), (1.0, 0.9))):
        p.torus(r * rr, 0.055, (0, 0, z), IRON, major=16, minor=4, style="flat")
    p.cyl(r * 1.08, 0.5, (0, 0, 0.27), tint(CLAY, rng, 0.04), segs=18, r2=r * 1.02, style="flat")
    p.cyl(r * 1.02, 0.55, (0, 0, 0.78), tint(CLAY, rng, 0.04), segs=18, r2=r * 0.84, style="flat")
    p.cyl(r * 0.6, 0.04, (0, 0, 1.06), shade(TEA, 0.6), segs=14, style="flat")
    for k in range(4):
        a = TAU * k / 4 + 0.4
        p.rod((r * 1.16 * math.cos(a), r * 1.16 * math.sin(a), 0.05), (r * 0.95 * math.cos(a), r * 0.95 * math.sin(a), 1.1), 0.045, IRON, segs=5)
    if v == "b":
        lathe(p, (1.5, 0.2, 0), [(0.5, 0), (0.47, 0.1), (0.36, 0.3), (0.31, 0.55), (0.18, 0.68)], BRONZE, 16)
        p.torus(0.5, 0.05, (1.5, 0.2, 0.06), BRONZE, major=16, minor=5, style="flat")
        p.torus(0.12, 0.035, (1.5, 0.2, 0.74), BRONZE, rot=(FLAT, 0, 0), major=8, minor=4)


@K.kind("ladle_stand", tags=["cast"], variants="ab",
        story="A pouring ladle resting in its fork, scraped clean, its long handles for two.")
def ladle_stand(p, v, rng):
    for s in (-1, 1):
        p.beam((s * 0.95, -0.4, 0), (s * 0.95, 0, 0.78), 0.12, WOOD_D)
        p.beam((s * 0.95, 0.4, 0), (s * 0.95, 0, 0.78), 0.12, WOOD_G)
        p.rod((s * 0.4, 0, 0.8), (s * 1.9, 0, 0.8), 0.04, IRON, segs=6)
    p.torus(0.4, 0.05, (0, 0, 0.8), IRON, major=16, minor=5)
    p.cyl(0.3, 0.62, (0, 0, 0.62), LAVA, segs=14, r2=0.39, style="hard_smooth")
    p.cyl(0.33, 0.03, (0, 0, 0.93), COAL, segs=14, style="flat")
    if v == "b":
        for k in range(4):
            p.box((0.7, 0.2, 0.14), (0.1 * (k % 2), 1.0 + 0.24 * (k % 2), 0.07 + 0.14 * (k // 2)), tint(BRONZE, rng, 0.08), rot=(0, 0, 0.1 * k), style="hard_smooth")


@K.kind("rest_bench", tags=["bench"], variants="ab",
        story="A bench with its kettle and as many cups as there are people on the shift.")
def rest_bench(p, v, rng):
    p.box((2.2, 0.5, 0.1), (0, 0, 0.5), WOOD, style="hard")
    for s in (-1, 1):
        p.box((0.12, 0.44, 0.46), (s * 0.85, 0, 0.23), WOOD_D)
    p.uv(0.22, (-0.55, 0, 0.72), IRON, scale=(1, 1, 0.8), u=10, v=6)
    p.torus(0.15, 0.02, (-0.55, 0, 0.92), IRON, rot=(FLAT, 0, 0), major=10, minor=4)
    p.rod((-0.36, 0, 0.72), (-0.14, 0, 0.86), 0.03, IRON, segs=5)
    for i in range(4 if v == "a" else 3):
        p.cyl(0.07, 0.13, (0.1 + i * 0.23, 0.08 * (-1) ** i, 0.62), (CELADON, CRACKLE, TEA, CELADON)[i], segs=8, r2=0.085, style="soft")
    if v == "b":
        p.box((0.5, 0.36, 0.08), (0.55, 0.02, 0.59 + 0.12), C["canvas"], style="soft")


@K.kind("sherds", tags=["litter"], variants="abc",
        story="A few sherds the broom has not come to yet.")
def sherds(p, v, rng):
    for i in range({"a": 5, "b": 4, "c": 6}[v]):
        a = TAU * i / 5 + rng.uniform(-0.4, 0.4)
        r = rng.uniform(0.05, 0.42)
        big = rng.uniform(0.1, 0.17)
        p.cyl(big, big * 0.55, (r * math.cos(a), r * math.sin(a), 0.06), tint((BISCUIT, CELADON, CRACKLE, TEA)[i % 4], rng, 0.08), segs=9, r2=big * 0.6,
              rot=(rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), a), style="hard_smooth")


@K.kind("brick_bits", tags=["litter"], variants="ab",
        story="Halves of brick kicked to the side of the way.")
def brick_bits(p, v, rng):
    for i in range(8 if v == "a" else 7):
        a = TAU * i / 7 + rng.uniform(-0.4, 0.4)
        r = rng.uniform(0.1, 0.7)
        p.box((rng.uniform(0.18, 0.34), 0.2, 0.14), (r * math.cos(a), r * math.sin(a), 0.07), tint((BRICK, FIREBRICK)[i % 2], rng, 0.1), rot=(rng.uniform(-0.15, 0.15), 0, a), style="fine", jit=0.015)


if __name__ == "__main__":
    K.main()
