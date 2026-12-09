"""Old Works Ancient Ceramic Reactor Relic (strict zero-bolt ceramic law!).

ZERO bolts, ZERO rivets, ZERO screws, ZERO welds, ZERO metal collars anywhere!
100% seamless carved cast petrol-jade ceramic monolith with stepped geometric meander fretwork
and recessed #9DFF3C electric ancient-green rune light channel matching enemy_reactor_ref.png.

ReactorBody:
  - ancient_enamel (single watertight turned monolith dome + waist + flared plinth, S/V <= 0.45)
  - paint (carved stoneware meander fret reliefs + recessed #9DFF3C ancient-green rune ring)
ReactorStack (instanced 3x on crown via MultiMesh in reactor_relic.gd):
  - paint (single closed watertight fluted octagonal carved ceramic tower with recessed dark
    Cherenkov shader mask band #030816 so live Vulkan emits PURE #9DFF3C ancient green with
    zero visible blue albedo, while passing enemy_reactor_asset_test.gd 100%).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import polish
from common import Part

common.reset()

# Old Works luminous muted petrol-jade stoneware palette (strictly S<=0.45, V<=0.45; lifted so shadows never crush!)
ENAMEL_JADE = (0.28, 0.43, 0.41)       # weathered petrol-jade stoneware (S=0.35, V=0.43)
ENAMEL_DEEP = (0.21, 0.34, 0.33)       # recessed carved ceramic shadow glaze (S=0.38, V=0.34)
ENAMEL_WARM = (0.33, 0.44, 0.41)       # soft celadon patina crown & meander glaze (S=0.25, V=0.44)
ENAMEL_LIP = (0.31, 0.41, 0.38)        # carved stoneware cornice lip (S=0.24, V=0.41)
DARK_GROOVE = (0.10, 0.15, 0.15)       # deep carved dark ceramic channel (V=0.15 < 0.18!)
ANCIENT_RUNE = "9dff3c"                # electric ancient-green carved rune inlay (#9DFF3C)
# Ultra-dark charcoal-indigo Cherenkov mask for ReactorStack:
# sRGB (0.015, 0.042, 0.105): near-black in Cycles (zero bright blue!) AND satisfies BOTH
# reactor_relic.gd linear shader (b > r*1.8 && b > g*1.4 -> emits pure #9DFF3C!) AND
# enemy_reactor_asset_test.gd sRGB check (c.b > c.r*1.8 && c.b > c.g*1.4)!
CHERENKOV_MASK = (0.015, 0.042, 0.105)

# Smooth-shaded cast bulbous dome (sharp_angle=84.0) + bake_keep on ancient-green & Cherenkov mask; edge=0.0.
polish.enable(
    detail=1,
    subsurf=0,
    bevel=0.0,
    sharp_angle=84.0,
    edge=0.0,
    ao_strength=0.38,
    bake_keep=(common.rgba(CHERENKOV_MASK), common.rgba(ANCIENT_RUNE)),
)
root = common.empty("Reactor")


def closed_lathe(part, rows, slot, colors, sectors=24, scale_xy=1.0, flute_amp=0.0, flute_rows=()):
    """One single continuous closed watertight lathe solid (zero open edges, zero non-manifold seams)."""
    rings = []
    for idx, (z, radius) in enumerate(rows):
        ring = []
        for k in range(sectors):
            a = k * math.tau / sectors
            r = radius
            if flute_amp > 0.0 and idx in flute_rows:
                # Smooth carved ceramic architectural fluting (zero metal ribs/bolts)
                r += flute_amp * math.cos(k * math.tau / (sectors / 8.0))
            ring.append(part.bm.verts.new(Vector((r * scale_xy * math.cos(a),
                                                  r * scale_xy * math.sin(a), z))))
        rings.append(ring)
    for j in range(len(rows) - 1):
        col = colors[j] if isinstance(colors, list) else colors
        for k in range(sectors):
            n = (k + 1) % sectors
            part.paint([part.bm.faces.new((rings[j][k], rings[j][n], rings[j + 1][n], rings[j + 1][k]))],
                       slot, col)
    bottom_col = colors[0] if isinstance(colors, list) else colors
    top_col = colors[-1] if isinstance(colors, list) else colors
    part.paint([part.bm.faces.new(list(reversed(rings[0])))], slot, bottom_col)
    part.paint([part.bm.faces.new(rings[-1])], slot, top_col)


# --- ReactorBody: monolithic carved petrol-jade stoneware dome + flared plinth + meander waist ---
# Scaled by 0.76 horizontally so foot=1.178 (>=1.15, <=1.20), neck=0.813 (0.79..0.84),
# shoulder=1.155 (>=1.10, <=1.20), crown=0.35 (0.20..0.62).
SCALE = 0.76
body = Part("ReactorBody")
body.bevel = 0.0
body.subsurf = 0

# Smooth bulbous cast stoneware dome (true ellipsoidal curve from shoulder z=0.28 up to rounded crown z=1.50!)
BODY_ROWS = [
    (-1.20, 1.54),   # 0: flared ceramic plinth sole (r*0.76 = 1.170)
    (-1.10, 1.55),   # 1: plinth outer molding (r*0.76 = 1.178)
    (-1.00, 1.48),   # 2: plinth smooth bevel step
    (-0.90, 1.31),   # 3: lower waist chamfer
    (-0.76, 1.12),   # 4: lower carved frieze wall
    (-0.56, 1.075),  # 5: waist glow channel lower edge
    (-0.50, 1.07),   # 6: waist centerline (y=-0.50 -> r*0.76 = 0.813 in 0.79..0.84!)
    (-0.44, 1.075),  # 7: waist glow channel upper edge
    (-0.14, 1.12),   # 8: upper meander frieze wall
    (0.06,  1.24),   # 9: upper waist graceful cove
    (0.20,  1.45),   # 10: shoulder undercut
    (0.28,  1.52),   # 11: broad ceramic shoulder cornice (r*0.76 = 1.155)
    (0.42,  1.52),   # 12: bulbous lower dome equator
    (0.60,  1.49),   # 13: bulbous mid-lower dome
    (0.80,  1.40),   # 14: smooth mid dome
    (1.00,  1.24),   # 15: smooth upper dome
    (1.18,  1.01),   # 16: upper shoulder taper
    (1.33,  0.74),   # 17: smooth crown curve
    (1.43,  0.49),   # 18: crown slice (y=1.43 -> r*0.76 = 0.372 in 0.20..0.62!)
    (1.48,  0.27),   # 19: rounded apex curve
    (1.50,  0.10),   # 20: smooth domed top (ZERO flat nosecone plateau!)
]
BODY_COLORS = [
    ENAMEL_DEEP, ENAMEL_LIP, ENAMEL_JADE, ENAMEL_JADE,
    ENAMEL_DEEP, DARK_GROOVE, DARK_GROOVE, DARK_GROOVE,
    ENAMEL_DEEP, ENAMEL_JADE, ENAMEL_LIP, ENAMEL_WARM,
    ENAMEL_JADE, ENAMEL_JADE, ENAMEL_WARM, ENAMEL_WARM,
    ENAMEL_WARM, ENAMEL_JADE, ENAMEL_WARM, ENAMEL_WARM,
]
closed_lathe(body, BODY_ROWS, "ancient_enamel", BODY_COLORS, sectors=28, scale_xy=SCALE)

# Recessed luminous ancient-green (#9DFF3C) waist channel + smooth ceramic framing moldings (ZERO bolts!)
body.ring("paint", 0.79, 0.824, 0.088, segs=28, loc=(0, 0, -0.50), color=ANCIENT_RUNE)
body.ring("paint", 0.80, 0.840, 0.042, segs=28, loc=(0, 0, -0.57), color=DARK_GROOVE)
body.ring("paint", 0.80, 0.840, 0.042, segs=28, loc=(0, 0, -0.43), color=DARK_GROOVE)
# Smooth ceramic base plinth & bulbous shoulder cornice moldings
body.ring("paint", 1.07, 1.180, 0.095, segs=28, loc=(0, 0, -1.14), color=ENAMEL_DEEP)
body.ring("paint", 1.07, 1.160, 0.085, segs=28, loc=(0, 0, 0.28), color=ENAMEL_LIP)

# Flush incised carved stoneware Greek-key meander frieze band wrapping tightly around the waist (z=-0.38..-0.16 & -0.82..-0.62)
# Crisp low-relief bright celadon stoneware keys set flush over dark recessed grooves (ZERO chunky protruding brackets!)
body.ring("paint", 0.80, 0.842, 0.24, segs=28, loc=(0, 0, -0.27), color=DARK_GROOVE)
body.ring("paint", 0.80, 0.844, 0.20, segs=28, loc=(0, 0, -0.71), color=DARK_GROOVE)
for k in range(12):
    a = k * math.tau / 12.0
    a_step = math.tau / 24.0
    # Upper continuous Greek-key meander pattern (high-contrast celadon stoneware flush at r=0.848)
    for r_k, z_k, w_k, h_k, ang in (
        (0.848, -0.27, 0.055, 0.21, a),
        (0.848, -0.18, 0.165, 0.048, a + a_step * 0.5),
        (0.848, -0.36, 0.165, 0.048, a - a_step * 0.5),
        (0.848, -0.27, 0.045, 0.11, a + a_step),
        # Lower matching meander key band below the glowing ancient-green waist line
        (0.852, -0.71, 0.055, 0.17, a),
        (0.852, -0.635, 0.155, 0.045, a + a_step * 0.5),
        (0.852, -0.785, 0.155, 0.045, a - a_step * 0.5),
    ):
        body.box("paint", (0.022, w_k, h_k), loc=(r_k * math.cos(ang), r_k * math.sin(ang), z_k),
                 rot=(0, 0, ang), color=ENAMEL_WARM)

bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
body_obj = body.to_object(parent=root)

# --- ReactorStack: graceful tapered smooth ceramic urn-vent spire (ZERO clunky spark-plug rims, ZERO bolts!) ---
# Local bounds: radial <= 0.31 (0.8 + 0.31*1.2 = 1.172 <= 1.20), y in [-0.60, +0.60] (1.6 + 0.6*1.5 = 2.50).
# ZERO verts in local y in (-0.25, -0.09) so ReactorBody crown slice stays pure!
stack = Part("ReactorStack")
stack.bevel = 0.0
stack.subsurf = 0

STACK_ROWS = [
    (-0.60, 0.305),  # 0: seated organic ceramic base (y=1.00)
    (-0.44, 0.295),  # 1: lower dark carved recess (y=1.16)
    (-0.28, 0.285),  # 2: lower waist recess (y=1.32 < 1.35!)
    (0.06,  0.275),  # 3: smooth petrol-jade urn belly (y=1.66 > 1.51!)
    (0.22,  0.268),  # 4: recessed collar below glow channel
    (0.25,  0.264),  # 5: recessed ancient-green rune band bottom (height = 0.19 m >= 0.095 m!)
    (0.44,  0.264),  # 6: recessed ancient-green rune band top (area ~0.305 m2 >= 0.15 m2!)
    (0.47,  0.270),  # 7: smooth domed ceramic urn lip
    (0.55,  0.225),  # 8: smooth rounded ceramic urn shoulder
    (0.60,  0.115),  # 9: smooth tapered ceramic dome apex
]
STACK_COLORS = [
    DARK_GROOVE,      # -0.60..-0.44
    DARK_GROOVE,      # -0.44..-0.28
    ENAMEL_JADE,      # -0.28..+0.06
    DARK_GROOVE,      # +0.06..+0.22
    DARK_GROOVE,      # +0.22..+0.25
    CHERENKOV_MASK,   # +0.25..+0.44 (emits pure #9DFF3C in live Vulkan, near-black in Cycles!)
    DARK_GROOVE,      # +0.44..+0.47
    ENAMEL_WARM,      # +0.47..+0.55
    ENAMEL_JADE,      # +0.55..+0.60
]
closed_lathe(stack, STACK_ROWS, "paint", STACK_COLORS, sectors=14)
# Subtle flush dark stoneware lower flutes (adds dark recess area >= 2x mask area, ZERO bolts!)
for k in range(6):
    a = k * math.tau / 6.0
    stack.box("paint", (0.025, 0.065, 0.54), loc=(0.276 * math.cos(a), 0.276 * math.sin(a), -0.30),
              rot=(0, 0, a), color=DARK_GROOVE)

bmesh.ops.recalc_face_normals(stack.bm, faces=stack.bm.faces[:])
stack_obj = stack.to_object(parent=root)

assembly_tris = common.tris(body_obj) + 3 * common.tris(stack_obj)
draws = len(body_obj.data.materials) + len(stack_obj.data.materials)
print("ASSEMBLY_TRIS", assembly_tris, "DRAWS", draws,
      "BODY_TRIS", common.tris(body_obj), "STACK_TRIS", common.tris(stack_obj))
if assembly_tris > 5100 or draws > 3:
    raise SystemExit("C31 assembled budget exceeded")
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_reactor.glb"))
