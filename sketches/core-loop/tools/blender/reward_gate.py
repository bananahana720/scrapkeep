"""Headless recipe for the stage-end reward gate: assets/models/reward_gate.glb.

Rebuilt against approved PR-01C 4-angle NB3 turnaround (`interactable_reward_gate_ref.png`):
- Riveted dark-iron structural channel frames bounding both gantry legs with stepped bolted
  footplates and recessed beveled Southwest tri-tone leg armor panels (sandstone-cream lower boots,
  patina petrol-teal mid panels, muted dusty rust-oxide terracotta upper panels — zero HAZARD red)
- Layered dark-iron girder lintel with bolted diagonal corner knee-braces, 4 warm-amber marker
  lamps, and a sculpted triangular lower lintel pendant housing a glowing mint-turquoise diamond core
- Overhead signboard scaffold with hammered-copper top gantry bar and 3 thick riveted dark-iron
  framed display boards clipped cleanly to the crossbar
- Sculpted 3D multi-layered symmetric Topper_{common,rare,relic,evolved} crests (beveled dark-iron
  outer outline + hammered-copper chevron inlays + rarity core + glowing mint-turquoise diamond core
  on relic & evolved), with Topper_evolved >= 1.2x taller than Topper_relic
- Preserves exact node names, BAND (1500..3700) per combo, and gate class cap (<= 6000 T, <= 11800 V,
  <= 20 D).

  nice -n 10 blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/reward_gate.py
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy

import common
import polish
from common import Part, Vector

polish.enable(detail=1, bevel=0.025, bevel_min=0.35, subsurf=0, ao=True, ao_rays=24, ao_reach=0.22, ao_strength=0.40, edge=0.14)

HEIGHT = 7.0
POST_X = 4.25
TOPPER_Z = HEIGHT + 1.2
GLYPH_Z = HEIGHT + 2.9
GANTRY_Z = GLYPH_Z + 0.95
PLATE_X = (-1.5, 0.0, 1.5)
BAND = (1500, 3700)
RAMP = {"common": "bone", "rare": "amber", "relic": "mint", "evolved": "ancient"}

IRON = "262928"
IRON_HI = "3c403e"
PETROL = "3e6b6b"
OXIDE_MUTED = "9e4e36"
CREAM = "c8bca4"
COPPER = "b77843"
COPPER_DK = "85512b"
AMBER_LAMP = "f2b448"


def post(p, x):
    # Stepped bolted dark-iron footplates
    p.box("paint", (1.48, 1.48, 0.24), loc=(x, 0, 0.12), color=IRON)
    p.box("paint", (1.18, 1.18, 0.18), loc=(x, 0, 0.33), color=IRON_HI)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.bolt((x + sx * 0.56, sy * 0.56, 0.24), (0, 0, 1), r=0.055, h=0.05, slot="bare_metal")

    # Recessed beveled Southwest tri-tone leg armor panels (symmetric & grounded; zero HAZARD red)
    tiers = [
        (0.42, 2.10, 0.88, CREAM),
        (2.68, 2.02, 0.84, PETROL),
        (4.86, 1.72, 0.80, OXIDE_MUTED),
    ]
    for z0, h, w, col in tiers:
        p.box("paint", (w, w, h), loc=(x, 0, z0 + h * 0.5), color=col)
        # Riveted horizontal dark-iron clamping collar band between tiers
        p.box("paint", (w + 0.16, w + 0.16, 0.16), loc=(x, 0, z0 + h + 0.08), color=IRON)
        for sy in (-1, 1):
            for dx in (-0.28, 0.28):
                p.bolt((x + dx, sy * (w * 0.5 + 0.08), z0 + h + 0.08), (0, sy, 0), r=0.045, h=0.04, slot="bare_metal")

    # 4 full-height riveted dark-iron structural corner channel rails bounding each gantry leg
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.beam("paint", (x + sx * 0.45, sy * 0.45, 0.24), (x + sx * 0.45, sy * 0.45, HEIGHT - 0.32), 0.14, color=IRON_HI)


def diamond(p, slot, size, loc, color=None):
    sx, sy, sz = size
    c = Vector(loc)
    pts = [c + Vector(v) for v in ((sx, 0, 0), (0, sy, 0), (-sx, 0, 0), (0, -sy, 0), (0, 0, sz), (0, 0, -sz))]
    vs = [p.bm.verts.new(q) for q in pts]
    faces = []
    for i in range(4):
        j = (i + 1) % 4
        faces.append(p.bm.faces.new((vs[i], vs[j], vs[4])))
        faces.append(p.bm.faces.new((vs[j], vs[i], vs[5])))
    return p.paint(faces, slot, color)


def arch():
    p = Part("Arch")
    post(p, -POST_X)
    post(p, POST_X)
    span = 2 * POST_X + 1.15

    # Layered dark-iron girder lintel (recessed web + heavy upper & lower protruding flanges)
    p.box("paint", (span, 0.36, 0.78), loc=(0, 0, HEIGHT), color=IRON)
    for dz in (-0.43, 0.43):
        p.box("paint", (span + 0.16, 0.78, 0.14), loc=(0, 0, HEIGHT + dz), color=IRON_HI)
    # Recessed oxidized-terracotta & hammered-copper lintel accent strips
    p.box("paint", (span - 0.6, 0.44, 0.52), loc=(0, 0, HEIGHT), color=OXIDE_MUTED)
    for dy in (-0.23, 0.23):
        p.box("rarity", (span - 1.4, 0.05, 0.24), loc=(0, dy, HEIGHT))
    # Lintel top-flange hex bolts
    for x in (-3.6, -2.4, -1.4, 1.4, 2.4, 3.6):
        for dy in (-0.32, 0.32):
            p.bolt((x, dy, HEIGHT + 0.50), (0, 0, 1), r=0.05, h=0.045, slot="bare_metal")

    # 4 warm-amber lintel shoulder marker lamps (front & rear)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box("paint", (0.28, 0.16, 0.24), loc=(sx * 3.45, sy * 0.36, HEIGHT), color=IRON_HI)
            p.box("paint", (0.18, 0.10, 0.16), loc=(sx * 3.45, sy * 0.43, HEIGHT), color=AMBER_LAMP)

    # Bolted diagonal dark-iron corner knee-braces / triangular gussets under lintel
    for sx in (-1, 1):
        p.beam("paint", (sx * (POST_X - 0.42), 0, HEIGHT - 1.55), (sx * (POST_X - 1.65), 0, HEIGHT - 0.42), 0.22, color=IRON)
        # Copper corner reinforcement gusset bracket
        p.box("paint", (0.48, 0.30, 0.48), loc=(sx * (POST_X - 0.52), 0, HEIGHT - 0.52), color=COPPER_DK)

    # Sculpted triangular lower lintel pendant with twin-sided glowing mint-turquoise diamond core
    pendant_outer = [(-1.05, 0.36), (1.05, 0.36), (0.0, -1.08)]
    pendant_inner = [(-0.74, 0.24), (0.74, 0.24), (0.0, -0.78)]
    p.prism("paint", pendant_outer, 0.56, matrix=common.mtx((0, 0, HEIGHT - 0.22), (math.pi / 2, 0, 0)), color=IRON)
    p.prism("paint", pendant_inner, 0.62, matrix=common.mtx((0, 0, HEIGHT - 0.22), (math.pi / 2, 0, 0)), color=COPPER)
    diamond(p, "rarity", (0.64, 0.36, 0.82), (0, 0, HEIGHT - 0.18))
    diamond(p, "field", (0.34, 0.46, 0.48), (0, 0, HEIGHT - 0.18))

    # Overhead bolted signboard scaffold with hammered-copper top gantry crossbar
    for sx in (-1, 1):
        p.beam("paint", (sx * 3.22, 0.10, HEIGHT + 0.48), (sx * 3.22, 0.10, GANTRY_Z + 0.08), 0.16, color=IRON)
        p.beam("paint", (sx * 3.22, 0.10, HEIGHT + 1.35), (sx * 2.45, 0.10, HEIGHT + 0.48), 0.12, color=IRON_HI)
        # Bolted copper scaffold cap collar
        p.box("paint", (0.28, 0.28, 0.24), loc=(sx * 3.22, 0.10, GANTRY_Z), color=COPPER_DK)
    p.beam("paint", (-3.48, 0.10, GANTRY_Z), (3.48, 0.10, GANTRY_Z), 0.20, color=COPPER)
    return p


def glyph_plate(i):
    g = Part("GlyphPlate%d" % i)
    c = Vector((PLATE_X[i], 0.14, GLYPH_Z))
    # Dark slate recessed display board
    g.box("rubber", (1.28, 0.08, 1.28), loc=c)
    # Thick riveted dark-iron structural outer frame around the board
    for a, b in (
        ((-0.68, 0.68), (0.68, 0.68)),
        ((-0.68, -0.68), (0.68, -0.68)),
        ((-0.68, -0.68), (-0.68, 0.68)),
        ((0.68, -0.68), (0.68, 0.68)),
    ):
        g.beam("paint", c + Vector((a[0], 0, a[1])), c + Vector((b[0], 0, b[1])), 0.11, color=IRON)
    # Twin forged-iron hanger clips connecting board cleanly to overhead copper crossbar
    for sx in (-0.44, 0.44):
        g.rod("paint", c + Vector((sx, -0.04, 0.68)), c + Vector((sx, -0.04, GANTRY_Z - GLYPH_Z)), 0.042, 4, color=IRON_HI)
        g.box("paint", (0.14, 0.16, 0.16), loc=c + Vector((sx, -0.04, GANTRY_Z - GLYPH_Z)), color=COPPER_DK)
    return g, c


def outline_loop(p, pts, width, z_scale=1.0, slot="paint", y=0.0, color=IRON):
    c = Vector((0, 0, TOPPER_Z))
    for i in range(len(pts)):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        p.beam(slot, c + Vector((a[0], y, a[1] * z_scale)), c + Vector((b[0], y, b[1] * z_scale)), width, color=color)


def star(n, outer, inner):
    return [
        ((outer if k % 2 == 0 else inner) * math.sin(k * math.pi / n),
         (outer if k % 2 == 0 else inner) * math.cos(k * math.pi / n))
        for k in range(2 * n)
    ]


CROWN_RISE = 1.52
CROWN = [
    (x, (z - 0.25) * CROWN_RISE)
    for x, z in [
        (-1.12, -0.58), (-1.12, 0.72), (-0.82, 0.08), (-0.54, 0.98), (-0.26, 0.08),
        (0.0, 1.28), (0.26, 0.08), (0.54, 0.98), (0.82, 0.08), (1.12, 0.72), (1.12, -0.58),
    ]
]


def offset(pts, d):
    """Push 2D outline outward along edge normals (mitred, sharp points capped at 3d)."""
    n = len(pts)
    area = sum(pts[i][0] * pts[(i + 1) % n][1] - pts[(i + 1) % n][0] * pts[i][1] for i in range(n))
    sgn = 1.0 if area > 0 else -1.0
    normals = []
    for i in range(n):
        (ax, ay), (bx, by) = pts[i], pts[(i + 1) % n]
        length = math.hypot(bx - ax, by - ay)
        normals.append((sgn * (by - ay) / length, -sgn * (bx - ax) / length))
    out = []
    for i in range(n):
        n1, n2 = normals[i - 1], normals[i]
        mx, my = n1[0] + n2[0], n1[1] + n2[1]
        ml = math.hypot(mx, my)
        mx, my = mx / ml, my / ml
        reach = min(d / max(mx * n1[0] + my * n1[1], 1e-6), 3.0 * d)
        out.append((pts[i][0] + mx * reach, pts[i][1] + my * reach))
    return out


def topper(rarity):
    t = Part("Topper_" + rarity)
    c = Vector((0, 0, TOPPER_Z))
    upright = common.mtx(c, (math.pi / 2, 0, 0))
    if rarity == "common":
        t.box("paint", (1.84, 0.44, 0.50), loc=c, color=IRON)
        t.box("rarity", (1.46, 0.48, 0.28), loc=c)
        for sx in (-1, 1):
            t.box("paint", (0.20, 0.52, 0.56), loc=c + Vector((sx * 0.88, 0, 0)), color=COPPER)
    elif rarity == "rare":
        diamond(t, "rarity", (0.76, 0.30, 0.96), c)
        rim = [(1.02, 0.0), (0.0, 1.24), (-1.02, 0.0), (0.0, -1.24)]
        inner_rim = [(0.82, 0.0), (0.0, 1.00), (-0.82, 0.0), (0.0, -1.00)]
        outline_loop(t, rim, 0.16, slot="paint", color=IRON)
        outline_loop(t, inner_rim, 0.09, slot="paint", color=COPPER)
    elif rarity == "relic":
        tall = 1.08
        pts = [(x, y * tall) for x, y in star(4, 0.94, 0.34)]
        t.prism("rarity", pts, 0.32, matrix=upright)
        outline_loop(t, star(4, 1.10, 0.42), 0.10, tall, slot="paint", color=COPPER)
        outline_loop(t, star(4, 1.24, 0.50), 0.11, tall, slot="paint", color=IRON)
        diamond(t, "field", (0.34, 0.40, 0.46), c)
    else:
        # Evolved: NB3 sculpted 3D multi-layered spiked crown crest (>= 1.2x taller than relic!)
        # Layered dark-iron outer spiked frame + stepped hammered-copper & cream chevron inlays
        # + rarity body + framed glowing mint-turquoise central diamond core (symmetric front/rear)
        t.prism("paint", offset(CROWN, 0.22), 0.26, matrix=upright, color=IRON)
        t.prism("paint", offset(CROWN, 0.10), 0.34, matrix=upright, color=COPPER)
        t.prism("rarity", CROWN, 0.40, matrix=upright)
        # Cream chevron base collar + dark-iron diamond bezel + glowing mint-turquoise core
        t.box("paint", (2.42, 0.42, 0.24), loc=c + Vector((0, 0, -1.16)), color=CREAM)
        t.box("paint", (2.60, 0.46, 0.18), loc=c + Vector((0, 0, -1.36)), color=IRON)
        diamond(t, "paint", (0.54, 0.44, 0.72), c + Vector((0, 0, -0.08)), color=IRON)
        diamond(t, "field", (0.34, 0.50, 0.48), c + Vector((0, 0, -0.08)))
    return t, c


def main():
    common.reset()
    a = common.args()
    root = common.empty("RewardGate")
    arch_obj = arch().to_object((0, 0, 0), root)
    plates = []
    for i in range(3):
        g_part, c = glyph_plate(i)
        plates.append(g_part.to_object(c, root))
    toppers = {}
    for rarity in RAMP:
        t_part, c = topper(rarity)
        toppers[rarity] = t_part.to_object(c, root)
    base = common.tris(arch_obj) + sum(common.tris(o) for o in plates)
    rows = [("arch+plates+" + r, base + common.tris(o), BAND) for r, o in toppers.items()]
    ok = common.report("reward_gate", rows)
    total_tris = common.tri_total(root)
    total_verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
    total_draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    print("GATE_TOTAL", total_tris, "T", total_verts, "V", total_draws, "D")
    common.export(root, a["out"] or common.default_out("reward_gate"))
    if not ok or total_tris > 6000 or total_verts > 11800 or total_draws > 20:
        raise SystemExit("gate budget out of range")


main()
