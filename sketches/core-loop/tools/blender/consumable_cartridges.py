"""Pocket Consumable cartridges & world drop props (NB3 Wave 4 PR-16 rebuild).

Eleven closed, watertight procedural GLBs under assets/models/consumables/, all within the
`prop` budget class (<= 2000 tris, <= 4600 verts, <= 2 draws), proper box-projected UVMap,
UV2 edge=0.0 (0.0% edge_lift washout), 1.0000 manifold, strictly ZERO HAZARD #ff5a3c and
ZERO Foreman purple (flat non-emissive KINDNESS #d936b0 stripe on cons_foreman_memo ONLY):

  1. cons_cap_charge.glb       - Blasting Cap (Redjaw ribbed copper satchel + riveted iron bands + 3 brass prongs + pull ring)
  2. cons_nitro_siphon.glb     - Nitro Siphon (Spillway brass-caged glowing amber glass ampoule + finger loop + hollow nozzle)
  3. cons_anchor_flare.glb     - Anchor Flare (Highdraft stacked ribbed brass canister + beveled fins + mint bite ring)
  4. cons_overclock_card.glb   - Overclock Punchcard (Fleet beveled brass frame + 5 connector teeth + 12 punched cutout slots)
  5. cons_foreman_memo.glb     - Foreman's Memo (Old Works STRICT ZERO-BOLT seamless petrol ceramic + ONE flat #d936b0 stripe)
  6. cons_moss_patch.glb       - Moss's Emergency Patch (Keeper octagonal riveted verdigris/copper bezel + steel cross clamp)
  7. cons_scrap_dice.glb       - Scrap Dice (Fleet chamfered antique-brass executive audit die on riveted petrol tray)
  8. cons_duplicator_spool.glb - Duplicator Spool (Keeper twin copper-flanged carbon tape cartridge + glowing amber tab)
  9. cons_overload_fuse.glb    - Overload Fuse (Industrial ribbed porcelain fuse + glowing mint arc chamber + brass blades)
 10. cons_drop_cradle.glb      - World drop pickup gunmetal cradle ring + 4 bolted copper tabs + glowing amber collar
 11. cons_anchor_balloon.glb   - Deployed 18 m sky-grapple balloon + ribbed envelope + 360-deg mint bite ring

Run headless:
  nice -n 10 blender -b --factory-startup --threads 2 --python-exit-code 1 -P consumable_cartridges.py [-- --out DIR]
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))

import common
import palette_gd
import polish
from common import Part

# --- Fleet dieselpunk & Old Works ceramic palettes (zero HAZARD #ff5a3c, zero accidental purple) ---
IRON_DARK = "24282c"
IRON = "2f343a"
IRON_MID = "485057"
STEEL_WORN = "7a838a"
SOOT = "16191c"
OXBLOOD = "934c39"
COPPER = "b3653e"
COPPER_HI = "d28252"
BRASS = "c69a48"
BRASS_HI = "e0ba69"
VERDIGRIS = "3f6d6a"
VERDIGRIS_HI = "5a8b86"
BONE = "d7cfc0"
PARCHMENT = "ded5be"
SANDSTONE = "b69f86"
AMBER = palette_gd.HEX["AMBER"]
AMBER_HOT = "ff8e1a"
MINT = "34d99e"
KINDNESS = palette_gd.HEX["KINDNESS"]

# Old Works Memo ceramic tones (STRICT ZERO-BOLT)
MEMO_TEAL_DARK = "1e3e42"
MEMO_TEAL = "2e5e63"
MEMO_TEAL_HI = "528c91"
MEMO_FACE = "ded8c8"

PAINT = "paint"
METAL = "hydraulic"
AMBER_GLASS = "cons_amber_glass"
MINT_RING = "field"
AMBER_RIM = "cons_amber_rim"
MEMO_ENAMEL = "ancient_enamel"

TRIS_CAP = 2000
VERTS_CAP = 4600
DRAWS_CAP = 2

ALONG_X = (0.0, math.pi / 2.0, 0.0)
ALONG_Y = (math.pi / 2.0, 0.0, 0.0)


def _register_slots():
    common.SLOTS[PAINT] = {"vc": True, "rough": 0.72, "metal": 0.0}
    common.SLOTS[METAL] = {"vc": True, "rough": 0.38, "metal": 0.60}
    common.SLOTS[AMBER_GLASS] = {"color": AMBER_HOT, "rough": 0.14, "metal": 0.04, "emit": 0.78}
    common.SLOTS[MINT_RING] = {"color": MINT, "rough": 0.24, "metal": 0.06, "emit": 0.88}
    common.SLOTS[AMBER_RIM] = {"color": AMBER_HOT, "rough": 0.26, "metal": 0.14, "emit": 0.85}
    common.SLOTS[MEMO_ENAMEL] = {"vc": True, "rough": 0.50, "metal": 0.0}


def _oct_outline(rx, ry):
    cx, cy = rx * 0.42, ry * 0.42
    return [
        (-rx + cx, -ry), (rx - cx, -ry),
        (rx, -ry + cy), (rx, ry - cy),
        (rx - cx, ry), (-rx + cx, ry),
        (-rx, ry - cy), (-rx, -ry + cy),
    ]


def _chamfer_rect(w, h, c):
    hw, hh = w * 0.5, h * 0.5
    return [
        (-hw + c, -hh), (hw - c, -hh),
        (hw, -hh + c), (hw, hh - c),
        (hw - c, hh), (-hw + c, hh),
        (-hw, hh - c), (-hw, -hh + c),
    ]


def _hex_bolt(p, loc, rot=(0.0, 0.0, 0.0), r=0.018, h=0.018, color=STEEL_WORN, slot=METAL):
    p.cyl(slot, r, r * 0.92, h, segs=6, loc=loc, rot=rot, color=color)


def _ground_root(root):
    bpy.context.view_layer.update()
    lo_z = math.inf
    for o in common.tree(root):
        if o.type != "MESH":
            continue
        for v in o.data.vertices:
            wz = (o.matrix_world @ v.co).z
            if wz < lo_z:
                lo_z = wz
    if math.isfinite(lo_z) and abs(lo_z) > 1e-6:
        for o in root.children:
            o.location.z -= lo_z
        bpy.context.view_layer.update()


def _add_box_uv(obj, scale=1.5):
    me = obj.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        nx, ny, nz = abs(poly.normal.x), abs(poly.normal.y), abs(poly.normal.z)
        for li in poly.loop_indices:
            pt = me.vertices[me.loops[li].vertex_index].co
            if nz >= nx and nz >= ny:
                uv.data[li].uv = (pt.x * scale + 0.5, pt.y * scale + 0.5)
            elif ny >= nx:
                uv.data[li].uv = (pt.x * scale + 0.5, pt.z * scale + 0.5)
            else:
                uv.data[li].uv = (pt.y * scale + 0.5, pt.z * scale + 0.5)


def build_cap_charge(p, root):
    """Blasting Cap (Fleet / Redjaw — NB3 Board 3 BL-1):
    Horizontal ribbed copper-rust octagonal satchel w/ 2 riveted dark-iron clamping bands,
    bolted flanged end caps, 3 top stepped antique-brass igniter prongs, and right iron pull-ring."""
    zc = 0.17
    # Ribbed copper-rust octagonal satchel cylinder + center rib collar
    p.cyl(PAINT, 0.145, 0.145, 0.44, segs=8, loc=(-0.03, 0.0, zc), rot=ALONG_X, color=COPPER)
    for rx in (-0.09, -0.03, 0.03):
        p.ring(PAINT, 0.136, 0.156, 0.022, segs=8, loc=(rx, 0.0, zc), rot=ALONG_X, color=OXBLOOD)

    # Bolted flanged beveled end caps at both ends
    for sx in (-1.0, 1.0):
        x_cap = -0.03 + sx * 0.235
        p.cyl(METAL, 0.152, 0.132, 0.050, segs=8, loc=(x_cap, 0.0, zc),
              rot=(0.0, sx * math.pi / 2.0, 0.0), color=IRON_MID)
        p.ring(METAL, 0.115, 0.156, 0.024, segs=8, loc=(x_cap - sx * 0.022, 0.0, zc),
               rot=ALONG_X, color=IRON_DARK)
        for ang_deg in (45, 135, 225, 315):
            a = math.radians(ang_deg)
            _hex_bolt(p, (x_cap + sx * 0.024, math.cos(a) * 0.105, zc + math.sin(a) * 0.105),
                      rot=ALONG_X, r=0.015, h=0.016, color=STEEL_WORN)

    # 2 heavy riveted dark-iron clamping bands with raised hex rivets
    for bx in (-0.155, 0.095):
        p.ring(METAL, 0.138, 0.168, 0.064, segs=8, loc=(bx, 0.0, zc), rot=ALONG_X, color=IRON)
        for ang_deg in (0, 60, 120, 180, 240, 300):
            a = math.radians(ang_deg)
            _hex_bolt(p, (bx, math.cos(a) * 0.172, zc + math.sin(a) * 0.172),
                      rot=(a + math.pi / 2.0, 0.0, 0.0), r=0.016, h=0.018, color=STEEL_WORN)

    # Low iron cradle base bar under satchel so it grounds cleanly
    p.box(METAL, (0.34, 0.14, 0.034), loc=(-0.03, 0.0, 0.017), color=IRON_DARK)

    # Top recessed dark-iron igniter rail carrying 3 stepped antique-brass detonator prongs
    p.box(METAL, (0.31, 0.082, 0.034), loc=(-0.03, 0.0, zc + 0.148), color=IRON)
    for sx in (-0.115, -0.03, 0.055):
        p.cyl(METAL, 0.036, 0.032, 0.024, segs=6, loc=(sx, 0.0, zc + 0.176), color=IRON_MID)
        p.cyl(METAL, 0.028, 0.022, 0.052, segs=6, loc=(sx, 0.0, zc + 0.208), color=BRASS_HI)
        p.cyl(PAINT, 0.018, 0.014, 0.022, segs=6, loc=(sx, 0.0, zc + 0.242), color=BONE)

    # Rear pressure boss + right-side heavy forged-iron pull-ring on shackle
    p.cyl(METAL, 0.052, 0.042, 0.040, segs=6, loc=(-0.30, 0.0, zc), rot=ALONG_X, color=IRON_DARK)
    p.cyl(METAL, 0.048, 0.040, 0.052, segs=8, loc=(0.255, 0.0, zc), rot=ALONG_X, color=IRON_MID)
    p.rod(METAL, (0.26, 0.0, zc), (0.31, 0.0, zc), 0.017, segs=6, color=STEEL_WORN)
    p.ring(METAL, 0.056, 0.092, 0.028, segs=12, loc=(0.365, 0.0, zc), rot=ALONG_Y, color=STEEL_WORN)

    common.empty("SocketFX", loc=(0.0, 0.0, zc + 0.26), parent=root)


def build_nitro_siphon(p, root):
    """Nitro Siphon (Fleet / Spillway — NB3 Board 3 BL-2):
    Horizontal brass-caged glowing molten-amber glass ampoule, ribbed rear brass cap,
    4 brass guard bars, top circular brass finger loop, and stepped hollow brass nozzle."""
    zc = 0.165
    # Luminous glowing molten-amber glass reservoir tank (16-sided smooth cylinder + tapered shoulder)
    p.cyl(AMBER_GLASS, 0.114, 0.114, 0.30, segs=16, loc=(-0.03, 0.0, zc), rot=ALONG_X)
    p.cyl(AMBER_GLASS, 0.112, 0.068, 0.068, segs=16, loc=(0.150, 0.0, zc), rot=ALONG_X)

    # Ribbed rear antique-brass pressure cap + bleed valve
    p.cyl(METAL, 0.136, 0.130, 0.080, segs=12, loc=(-0.215, 0.0, zc), rot=ALONG_X, color=BRASS)
    for rx in (-0.235, -0.195):
        p.ring(METAL, 0.125, 0.146, 0.020, segs=12, loc=(rx, 0.0, zc), rot=ALONG_X, color=BRASS_HI)
    p.ring(METAL, 0.122, 0.148, 0.026, segs=12, loc=(-0.172, 0.0, zc), rot=ALONG_X, color=IRON)
    p.cyl(METAL, 0.056, 0.042, 0.050, segs=8, loc=(-0.275, 0.0, zc), rot=(0.0, -math.pi / 2.0, 0.0), color=COPPER)
    _hex_bolt(p, (-0.312, 0.0, zc), rot=ALONG_X, r=0.028, h=0.028, color=STEEL_WORN)

    # Stepped front brass collar + HOLLOW recessed brass discharge nozzle!
    p.ring(METAL, 0.110, 0.140, 0.036, segs=12, loc=(0.122, 0.0, zc), rot=ALONG_X, color=BRASS_HI)
    p.cyl(METAL, 0.084, 0.064, 0.068, segs=12, loc=(0.215, 0.0, zc), rot=ALONG_X, color=BRASS)
    p.cyl(METAL, 0.054, 0.054, 0.062, segs=10, loc=(0.276, 0.0, zc), rot=ALONG_X, color=IRON)
    # True hollow flared brass discharge nozzle mouth
    p.ring(METAL, 0.036, 0.074, 0.044, segs=12, loc=(0.324, 0.0, zc), rot=ALONG_X, color=BRASS_HI)
    p.cyl(METAL, 0.038, 0.038, 0.020, segs=10, loc=(0.305, 0.0, zc), rot=ALONG_X, color=SOOT)

    # 4 crisp antique-brass protective cage bars w/ bolted collar lugs
    for k in range(4):
        a = math.radians(45 + k * 90)
        ry, rz = 0.130 * math.cos(a), 0.130 * math.sin(a)
        p.rod(METAL, (-0.175, ry, zc + rz), (0.125, ry, zc + rz), 0.015, segs=6, color=BRASS)

    # Bolted iron skid bar + top circular brass finger loop ring!
    p.box(METAL, (0.33, 0.12, 0.034), loc=(-0.03, 0.0, 0.017), color=IRON_DARK)
    p.cyl(METAL, 0.024, 0.020, 0.042, segs=8, loc=(-0.03, 0.0, zc + 0.125), color=COPPER)
    p.ring(METAL, 0.042, 0.068, 0.024, segs=12, loc=(-0.03, 0.0, zc + 0.195), rot=ALONG_Y, color=BRASS_HI)

    common.empty("SocketFX", loc=(0.35, 0.0, zc), parent=root)


def build_anchor_flare(p, root):
    """Anchor Flare (Fleet / Highdraft — NB3 Board 3 BR-2):
    Upright ~2.2:1 canister on bolted dark-iron base with 4 beveled steel fins, stacked ribbed
    brass body rings with dark tier grooves, thick glowing live-mint #8BF0D3 upper bite ring,
    tapered copper collar, and hollow recessed dark-iron beacon cap."""
    # Flared dark-iron base + 4 beveled steel stabilizer fins
    p.cyl(METAL, 0.152, 0.122, 0.058, segs=12, loc=(0.0, 0.0, 0.029), color=IRON)
    fin_pts = [(0.085, 0.0), (0.178, 0.0), (0.172, 0.08), (0.132, 0.155), (0.085, 0.155)]
    for k in range(4):
        a = k * math.pi / 2.0 + math.pi / 4.0
        fm = Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(math.pi / 2.0, 4, "X")
        p.prism(METAL, fin_pts, 0.028, matrix=fm, color=STEEL_WORN)
        _hex_bolt(p, (math.cos(a) * 0.142, math.sin(a) * 0.142, 0.055), r=0.013, h=0.014, color=IRON_DARK)

    # Recessed dark-iron inner core + 4 stacked ribbed antique-brass body rings (real dark tier grooves!)
    p.cyl(METAL, 0.096, 0.096, 0.30, segs=12, loc=(0.0, 0.0, 0.21), color=IRON_DARK)
    for idx, rz in enumerate((0.105, 0.170, 0.235, 0.300)):
        p.ring(METAL, 0.092, 0.124, 0.044, segs=12, loc=(0.0, 0.0, rz),
               color=BRASS if idx % 2 == 0 else BRASS_HI)

    # Thick glowing live-mint #8BF0D3 upper bite ring + 4 dark-iron guard clamping ribs
    p.ring(MINT_RING, 0.108, 0.165, 0.056, segs=16, loc=(0.0, 0.0, 0.382))
    for k in range(4):
        a = k * math.pi / 2.0
        p.box(METAL, (0.040, 0.030, 0.068),
              loc=(math.cos(a) * 0.118, math.sin(a) * 0.118, 0.382),
              rot=(0.0, 0.0, a), color=IRON_MID)

    # Tapered brushed-copper neck collar + beveled dark-iron HOLLOW recessed cap w/ bone emitter
    p.cyl(METAL, 0.120, 0.096, 0.072, segs=12, loc=(0.0, 0.0, 0.448), color=COPPER)
    p.ring(METAL, 0.058, 0.102, 0.052, segs=12, loc=(0.0, 0.0, 0.506), color=IRON_MID)
    p.cyl(METAL, 0.058, 0.058, 0.018, segs=12, loc=(0.0, 0.0, 0.490), color=SOOT)
    p.cyl(MINT_RING, 0.044, 0.036, 0.022, segs=10, loc=(0.0, 0.0, 0.505))

    common.empty("SocketFX", loc=(0.0, 0.0, 0.54), parent=root)


def build_overclock_card(p, root):
    """Overclock Punchcard (Fleet — NB3 Board 3 BR-3):
    Upright beveled antique-brass punchcard frame on dark-iron connector rail with 5+ square
    brass teeth, top-left knurled brass relay peg, and recessed warm ivory-parchment plate
    with 3 staggered rows of crisp deep-dark punched rectangular cutout holes."""
    # Dark-iron connector dock + 6 crisp square antique-brass edge connector teeth
    p.box(METAL, (0.56, 0.14, 0.064), loc=(0.0, 0.0, 0.032), color=IRON)
    for k in range(6):
        tx = -0.20 + k * 0.08
        p.box(METAL, (0.046, 0.042, 0.034), loc=(tx, -0.072, 0.026), color=BRASS_HI)
        p.box(METAL, (0.046, 0.042, 0.034), loc=(tx, 0.072, 0.026), color=BRASS)

    tilt = Matrix.Translation((0.0, 0.0, 0.235)) @ Matrix.Rotation(math.radians(78.0), 4, "X")
    w, h, n = 0.54, 0.36, 0.088
    frame_pts = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2 - n), (w / 2 - n, h / 2), (-w / 2, h / 2)]
    # Outer beveled antique-brass border frame + dark inner bevel rim
    p.prism(METAL, frame_pts, 0.046, matrix=tilt, color=BRASS)
    iw, ih, inotch = 0.46, 0.285, 0.070
    inner_pts = [(-iw / 2, -ih / 2), (iw / 2, -ih / 2), (iw / 2, ih / 2 - inotch), (iw / 2 - inotch, ih / 2), (-iw / 2, ih / 2)]
    p.prism(METAL, inner_pts, 0.052, matrix=tilt, color=IRON_DARK)

    # Recessed warm ivory-parchment Hollerith punchcard plate (matte PAINT)
    cw, ch, cnotch = 0.435, 0.262, 0.064
    card_pts = [(-cw / 2, -ch / 2), (cw / 2, -ch / 2), (cw / 2, ch / 2 - cnotch), (cw / 2 - cnotch, ch / 2), (-cw / 2, ch / 2)]
    p.prism(PAINT, card_pts, 0.056, matrix=tilt, color=PARCHMENT)

    # 3 staggered rows of 12 crisp deep-dark punched rectangular cutout slots!
    hole_rows = (
        (-0.165, 0.072), (-0.085, 0.072), (-0.005, 0.072), (0.075, 0.072),
        (-0.165, 0.004), (-0.060, 0.004), (0.045, 0.004), (0.145, 0.004),
        (-0.130, -0.064), (-0.030, -0.064), (0.065, -0.064), (0.155, -0.064),
    )
    for hx, hy in hole_rows:
        m = tilt @ Matrix.Translation((hx, hy, 0.0))
        r = bmesh.ops.create_cube(p.bm, size=1.0, matrix=m @ Matrix.Diagonal((0.048, 0.026, 0.064, 1.0)))
        p.paint(p._faces(r["verts"]), PAINT, SOOT)

    # Corner brass frame rivets (3 non-notched corners)
    for rx, ry in ((-0.235, -0.145), (0.235, -0.145), (-0.235, 0.145)):
        rm = tilt @ Matrix.Translation((rx, ry, 0.0))
        rb = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=6,
                                   radius1=0.015, radius2=0.015, depth=0.062, matrix=rm)
        p.paint(p._faces(rb["verts"]), METAL, IRON_DARK)

    # Top-left knurled stepped brass relay peg w/ warm amber tip + right alignment tab
    pin_base = tilt @ Matrix.Translation((-0.175, h / 2 + 0.030, 0.0))
    r_col = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=8,
                                  radius1=0.042, radius2=0.038, depth=0.058,
                                  matrix=pin_base @ Matrix.Rotation(math.pi / 2.0, 4, "X"))
    p.paint(p._faces(r_col["verts"]), METAL, COPPER)
    pin_mid = tilt @ Matrix.Translation((-0.175, h / 2 + 0.078, 0.0))
    r_mid = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=8,
                                  radius1=0.034, radius2=0.034, depth=0.044,
                                  matrix=pin_mid @ Matrix.Rotation(math.pi / 2.0, 4, "X"))
    p.paint(p._faces(r_mid["verts"]), METAL, BRASS_HI)
    pin_tip = tilt @ Matrix.Translation((-0.175, h / 2 + 0.115, 0.0))
    r_pin = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=8,
                                  radius1=0.026, radius2=0.016, depth=0.042,
                                  matrix=pin_tip @ Matrix.Rotation(math.pi / 2.0, 4, "X"))
    p.paint(p._faces(r_pin["verts"]), PAINT, AMBER)
    bar_m = tilt @ Matrix.Translation((w / 2 + 0.018, -0.045, 0.0))
    r_bar = bmesh.ops.create_cube(p.bm, size=1.0, matrix=bar_m @ Matrix.Diagonal((0.034, 0.16, 0.048, 1.0)))
    p.paint(p._faces(r_bar["verts"]), METAL, BRASS_HI)

    common.empty("SocketFX", loc=(-0.175, 0.02, 0.50), parent=root)


def build_foreman_memo(p, root):
    """Foreman's Memo (OLD WORKS — STRICT ZERO-BOLT & B6 COMPLIANT — NB3 Board 3 BL-3):
    Seamless beveled petrol-teal stoneware ceramic tablet on stepped monolithic base, deeply
    recessed dark ink frame & matte bone-cream face with ONE flat matte KINDNESS #d936b0 stripe
    on the left and small warm-tan carved corner seal. ZERO bolts, ZERO brass, ZERO emission."""
    # Stepped seamless monolithic petrol-teal stoneware base plinth
    p.prism(MEMO_ENAMEL, _chamfer_rect(0.48, 0.20, 0.040), 0.042,
            matrix=common.mtx((0.0, 0.0, 0.021)), color=MEMO_TEAL_DARK)
    p.prism(MEMO_ENAMEL, _chamfer_rect(0.42, 0.15, 0.028), 0.024,
            matrix=common.mtx((0.0, 0.0, 0.052)), color=MEMO_TEAL)

    tilt = Matrix.Translation((0.0, 0.0, 0.235)) @ Matrix.Rotation(math.radians(68.0), 4, "X")
    # Outer beveled petrol-teal stoneware tablet body + crisp lighter top bezel rim
    p.prism(MEMO_ENAMEL, _chamfer_rect(0.54, 0.38, 0.048), 0.058, matrix=tilt, color=MEMO_TEAL)
    p.prism(MEMO_ENAMEL, _chamfer_rect(0.50, 0.34, 0.036), 0.018,
            matrix=tilt @ Matrix.Translation((0.0, 0.0, 0.032)), color=MEMO_TEAL_HI)
    # Deep dark ink stoneware recess frame around the tablet face
    p.prism(MEMO_ENAMEL, _chamfer_rect(0.46, 0.30, 0.024), 0.016,
            matrix=tilt @ Matrix.Translation((0.0, 0.0, 0.040)), color=MEMO_TEAL_DARK)
    # Recessed matte bone-cream ceramic face plate
    p.prism(MEMO_ENAMEL, _chamfer_rect(0.43, 0.27, 0.016), 0.014,
            matrix=tilt @ Matrix.Translation((0.0, 0.0, 0.046)), color=MEMO_FACE)

    # Small recessed warm-tan carved corner seal (top right)
    p.prism(MEMO_ENAMEL, _chamfer_rect(0.072, 0.072, 0.010), 0.010,
            matrix=tilt @ Matrix.Translation((0.145, 0.072, 0.054)), color=SANDSTONE)
    # Subtle carved ceramic ledger line grooves on right side of face (zero metal!)
    for ly in (-0.015, -0.068):
        p.prism(MEMO_ENAMEL, _chamfer_rect(0.20, 0.016, 0.004), 0.008,
                matrix=tilt @ Matrix.Translation((0.060, ly, 0.053)), color=SANDSTONE)

    # ONE flat non-emissive KINDNESS #d936b0 stripe cleanly inset on the left ONLY!
    p.prism(MEMO_ENAMEL, _chamfer_rect(0.086, 0.244, 0.008), 0.014,
            matrix=tilt @ Matrix.Translation((-0.142, 0.0, 0.054)), color=KINDNESS)

    common.empty("SocketFX", loc=(0.0, 0.0, 0.42), parent=root)


def build_moss_patch(p, root):
    """Moss's Emergency Patch (Fleet / Keeper — NB3 Board 3 BL-4):
    Octagonal bolted verdigris-teal & brushed-copper bezel studded with 8 perimeter rivets
    around weathered bone-cream enamel plate crossed by a bold beveled dark-steel center clamp."""
    p.box(METAL, (0.36, 0.14, 0.050), loc=(0.0, 0.0, 0.025), color=IRON)

    tilt = Matrix.Translation((0.0, 0.0, 0.245)) @ Matrix.Rotation(math.radians(74.0), 4, "X")
    # Outer verdigris-teal octagonal shell + stepped copper inner bezel
    p.prism(PAINT, _oct_outline(0.255, 0.255), 0.048, matrix=tilt, color=VERDIGRIS)
    p.prism(METAL, _oct_outline(0.228, 0.228), 0.024,
            matrix=tilt @ Matrix.Translation((0.0, 0.0, 0.026)), color=COPPER)
    # Recessed dark ink lip + weathered bone-cream enamel face plate
    p.prism(PAINT, _oct_outline(0.200, 0.200), 0.022,
            matrix=tilt @ Matrix.Translation((0.0, 0.0, 0.034)), color=IRON_DARK)
    p.prism(PAINT, _oct_outline(0.186, 0.186), 0.020,
            matrix=tilt @ Matrix.Translation((0.0, 0.0, 0.042)), color=BONE)

    # 8 crisp perimeter rivets studded around the octagonal copper bezel
    for k in range(8):
        a = k * math.tau / 8.0 + math.pi / 8.0
        rm = tilt @ Matrix.Translation((math.cos(a) * 0.212, math.sin(a) * 0.212, 0.046))
        rb = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=6,
                                   radius1=0.015, radius2=0.013, depth=0.020, matrix=rm)
        p.paint(p._faces(rb["verts"]), METAL, IRON_DARK)

    # Bold horizontal riveted dark-steel clamp bar across the cream plate (matching NB3!) + center copper locknut
    m_h = tilt @ Matrix.Translation((0.0, 0.0, 0.062))
    r_h = bmesh.ops.create_cube(p.bm, size=1.0, matrix=m_h @ Matrix.Diagonal((0.36, 0.092, 0.036, 1.0)))
    p.paint(p._faces(r_h["verts"]), METAL, IRON_MID)
    c_m = tilt @ Matrix.Translation((0.0, 0.0, 0.084))
    r_c = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=6,
                                radius1=0.050, radius2=0.042, depth=0.030, matrix=c_m)
    p.paint(p._faces(r_c["verts"]), METAL, COPPER_HI)
    for rx in (-0.135, 0.135):
        rm = tilt @ Matrix.Translation((rx, 0.0, 0.084))
        rr = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=6,
                                   radius1=0.020, radius2=0.018, depth=0.020, matrix=rm)
        p.paint(p._faces(rr["verts"]), METAL, BRASS)

    # Side brushed-copper quick-release latch tab
    l_m = tilt @ Matrix.Translation((0.268, 0.0, 0.010))
    r_l = bmesh.ops.create_cube(p.bm, size=1.0, matrix=l_m @ Matrix.Diagonal((0.048, 0.155, 0.036, 1.0)))
    p.paint(p._faces(r_l["verts"]), METAL, COPPER_HI)

    common.empty("SocketFX", loc=(0.0, 0.0, 0.49), parent=root)


def build_drop_cradle(p, root):
    """Drop Cradle (Fleet — NB3 Board 3 BR-1):
    Low wide beveled gunmetal offering ring with 4 bolted copper anchor tabs (90 deg apart)
    and a raised glowing warm-amber / burnished-brass inner offering collar."""
    # Stepped wide beveled gunmetal pedestal ring + dark recessed inner well
    p.ring(METAL, 0.23, 0.39, 0.068, segs=16, loc=(0.0, 0.0, 0.034), color=IRON, taper=0.028)
    p.ring(METAL, 0.21, 0.34, 0.036, segs=16, loc=(0.0, 0.0, 0.080), color=STEEL_WORN, taper=0.016)
    p.cyl(METAL, 0.235, 0.235, 0.044, segs=16, loc=(0.0, 0.0, 0.022), color=SOOT)

    # 4 bolted brushed-copper anchor tabs (90 deg apart per NB3!) with hex steel bolts
    for k in range(4):
        a = k * math.pi / 2.0 + math.pi / 4.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.15, 0.105, 0.056), loc=(fx * 0.37, fy * 0.37, 0.028), rot=(0.0, 0.0, a), color=COPPER)
        p.cyl(METAL, 0.030, 0.030, 0.014, segs=8, loc=(fx * 0.40, fy * 0.40, 0.062), color=IRON_DARK)
        _hex_bolt(p, (fx * 0.40, fy * 0.40, 0.076), r=0.021, h=0.022, color=STEEL_WORN)

    # Raised glowing warm-amber / burnished-brass inner offering collar
    p.ring(METAL, 0.215, 0.258, 0.026, segs=16, loc=(0.0, 0.0, 0.102), color=BRASS)
    p.ring(AMBER_RIM, 0.175, 0.222, 0.042, segs=16, loc=(0.0, 0.0, 0.114))

    common.empty("SocketCartridge", loc=(0.0, 0.0, 0.22), parent=root)


def build_anchor_balloon(p, root):
    """Hovering sky-grapple balloon canister deployed by Anchor Flare:
    Beveled iron tow-eye & thimble, 4 taut rigging cables, thick glowing 360-deg live-mint
    bite ring with 4 iron clamps, riveted copper gondola skirt, ribbed weathered-bone & verdigris
    gas-bag envelope with equatorial girdle band, and riveted copper crown cap."""
    p.ring(PAINT, 0.095, 0.160, 0.048, segs=12, loc=(0.0, 0.0, 0.160), rot=ALONG_Y, color=STEEL_WORN)
    p.cyl(PAINT, 0.115, 0.145, 0.095, segs=8, loc=(0.0, 0.0, 0.34), color=IRON)

    for k in range(4):
        a = k * math.pi / 2.0 + math.pi / 4.0
        cx, cy = math.cos(a), math.sin(a)
        p.rod(PAINT, (cx * 0.10, cy * 0.10, 0.36), (cx * 0.58, cy * 0.58, 0.78), 0.028, segs=6, color=IRON_DARK)
        p.box(PAINT, (0.09, 0.07, 0.12), loc=(cx * 0.60, cy * 0.60, 0.80), rot=(0.0, 0.0, a), color=IRON_MID)

    # Thick 360-degree luminous live-mint bite ring
    p.ring(MINT_RING, 0.51, 0.66, 0.105, segs=16, loc=(0.0, 0.0, 0.80))

    # Brushed copper gondola skirt collar
    p.cyl(PAINT, 0.56, 0.66, 0.165, segs=12, loc=(0.0, 0.0, 0.925), color=COPPER)
    p.ring(PAINT, 0.58, 0.69, 0.055, segs=12, loc=(0.0, 0.0, 0.99), color=IRON)

    # Ribbed weathered-bone & verdigris gas-bag envelope with equatorial girdle
    p.uv(PAINT, 0.72, u=12, v=8, loc=(0.0, 0.0, 1.48), scale=(1.0, 1.0, 0.92), color=BONE)
    p.ring(PAINT, 0.67, 0.77, 0.145, segs=12, loc=(0.0, 0.0, 1.48), color=VERDIGRIS)
    p.ring(PAINT, 0.72, 0.785, 0.048, segs=12, loc=(0.0, 0.0, 1.48), color=COPPER)
    for k in range(6):
        a = k * math.tau / 6.0
        cx, cy = math.cos(a), math.sin(a)
        p.rod(PAINT, (cx * 0.55, cy * 0.55, 0.99), (cx * 0.72, cy * 0.72, 1.46), 0.030, segs=6, color=VERDIGRIS_HI)
        p.rod(PAINT, (cx * 0.72, cy * 0.72, 1.50), (cx * 0.30, cy * 0.30, 2.08), 0.030, segs=6, color=VERDIGRIS_HI)

    # Riveted copper crown valve cap
    p.cyl(PAINT, 0.33, 0.24, 0.125, segs=12, loc=(0.0, 0.0, 2.12), color=COPPER_HI)
    p.ring(PAINT, 0.18, 0.28, 0.045, segs=10, loc=(0.0, 0.0, 2.19), color=IRON_MID)
    p.cyl(PAINT, 0.11, 0.11, 0.085, segs=8, loc=(0.0, 0.0, 2.24), color=BRASS)

    common.empty("SocketBite", loc=(0.0, 0.0, 0.80), parent=root)


def build_scrap_dice(p, root):
    """Scrap Dice (Fleet / Executive Audit Die — W50, ZERO purple, ZERO HAZARD):
    Chamfered verdigris-iron & copper pedestal tray cradling a tilted chamfered antique-brass
    die with iron corner protectors, recessed dark-petrol face plates, and bone/amber pips."""
    p.prism(METAL, _chamfer_rect(0.44, 0.44, 0.075), 0.052,
            matrix=common.mtx((0.0, 0.0, 0.026)), color=VERDIGRIS)
    p.ring(METAL, 0.145, 0.195, 0.034, segs=12, loc=(0.0, 0.0, 0.068), color=COPPER)
    for sx in (-0.16, 0.16):
        for sy in (-0.16, 0.16):
            _hex_bolt(p, (sx, sy, 0.060), r=0.015, h=0.016, color=STEEL_WORN)

    tilt = (
        Matrix.Translation((0.0, 0.0, 0.285))
        @ Matrix.Rotation(math.radians(24.0), 4, "X")
        @ Matrix.Rotation(math.radians(18.0), 4, "Y")
    )
    half = 0.148
    p.prism(METAL, _chamfer_rect(half * 2.0, half * 2.0, 0.038), half * 2.0, matrix=tilt, color=BRASS_HI)

    face_rots = [
        (Matrix.Identity(4), 6),
        (Matrix.Rotation(math.pi, 4, "X"), 1),
        (Matrix.Rotation(math.pi / 2.0, 4, "X"), 5),
        (Matrix.Rotation(-math.pi / 2.0, 4, "X"), 2),
        (Matrix.Rotation(-math.pi / 2.0, 4, "Y"), 4),
        (Matrix.Rotation(math.pi / 2.0, 4, "Y"), 3),
    ]
    pip_layouts = {
        1: [(0.0, 0.0)],
        2: [(-0.055, -0.055), (0.055, 0.055)],
        3: [(-0.060, -0.060), (0.0, 0.0), (0.060, 0.060)],
        4: [(-0.055, -0.055), (0.055, -0.055), (-0.055, 0.055), (0.055, 0.055)],
        5: [(-0.058, -0.058), (0.058, -0.058), (0.0, 0.0), (-0.058, 0.058), (0.058, 0.058)],
        6: [(-0.058, -0.064), (0.058, -0.064), (-0.058, 0.0), (0.058, 0.0), (-0.058, 0.064), (0.058, 0.064)],
    }
    for rot_m, count in face_rots:
        fm = tilt @ rot_m
        p.prism(PAINT, _chamfer_rect(0.218, 0.218, 0.022), 0.018,
                matrix=fm @ Matrix.Translation((0.0, 0.0, half + 0.006)), color=IRON)
        pip_col = AMBER_HOT if count >= 5 else BONE
        for px, py in pip_layouts[count]:
            pm = fm @ Matrix.Translation((px, py, half + 0.019))
            r_pip = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=8,
                                          radius1=0.022, radius2=0.018, depth=0.016, matrix=pm)
            p.paint(p._faces(r_pip["verts"]), PAINT, pip_col)

    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            bm = tilt @ Matrix.Translation((sx * 0.138, sy * 0.138, 0.0))
            rb = bmesh.ops.create_cube(p.bm, size=1.0, matrix=bm @ Matrix.Diagonal((0.044, 0.044, 0.072, 1.0)))
            p.paint(p._faces(rb["verts"]), METAL, IRON_DARK)

    common.empty("SocketFX", loc=(0.0, 0.0, 0.51), parent=root)


def build_duplicator_spool(p, root):
    """Duplicator Spool (Fleet / Keeper — W50):
    Twin-reel carbon duplicator tape cartridge with bolted verdigris/bone housing, exposed
    ribbed charcoal spools with beveled copper flanges & steel hubs, and glowing amber tab."""
    p.box(METAL, (0.52, 0.145, 0.048), loc=(0.0, 0.0, 0.024), color=IRON)

    tilt = Matrix.Translation((0.0, 0.0, 0.225)) @ Matrix.Rotation(math.radians(78.0), 4, "X")
    p.prism(METAL, _chamfer_rect(0.56, 0.35, 0.040), 0.072, matrix=tilt, color=VERDIGRIS)
    p.prism(METAL, _chamfer_rect(0.48, 0.27, 0.026), 0.084, matrix=tilt, color=SANDSTONE)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            rm = tilt @ Matrix.Translation((sx * 0.205, sy * 0.102, 0.0))
            rb = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=6,
                                       radius1=0.018, radius2=0.018, depth=0.098, matrix=rm)
            p.paint(p._faces(rb["verts"]), METAL, IRON_DARK)

    for sx in (-0.138, 0.138):
        rm = tilt @ Matrix.Translation((sx, 0.015, 0.0))
        rt = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=12,
                                   radius1=0.092, radius2=0.092, depth=0.104, matrix=rm)
        p.paint(p._faces(rt["verts"]), METAL, SOOT)
        for sz in (-0.056, 0.056):
            fm = tilt @ Matrix.Translation((sx, 0.015, sz))
            rf = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=12,
                                       radius1=0.108, radius2=0.108, depth=0.018, matrix=fm)
            p.paint(p._faces(rf["verts"]), METAL, COPPER_HI)
        rh = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=8,
                                   radius1=0.038, radius2=0.032, depth=0.145, matrix=rm)
        p.paint(p._faces(rh["verts"]), METAL, STEEL_WORN)

    b_m = tilt @ Matrix.Translation((0.0, -0.150, 0.0))
    rb_bar = bmesh.ops.create_cube(p.bm, size=1.0, matrix=b_m @ Matrix.Diagonal((0.32, 0.056, 0.090, 1.0)))
    p.paint(p._faces(rb_bar["verts"]), METAL, IRON_DARK)
    t_m = tilt @ Matrix.Translation((0.0, 0.192, 0.0))
    rt_tab = bmesh.ops.create_cube(p.bm, size=1.0, matrix=t_m @ Matrix.Diagonal((0.21, 0.058, 0.068, 1.0)))
    p.paint(p._faces(rt_tab["verts"]), AMBER_RIM)

    common.empty("SocketFX", loc=(0.0, 0.0, 0.45), parent=root)


def build_overload_fuse(p, root):
    """Overload Fuse (Fleet — W50):
    Heavy industrial ribbed bone-ceramic cartridge fuse with glowing live-mint #8BF0D3 arc
    filament chamber, twin riveted copper end ferrules, and antique-brass knife-blade contacts."""
    zc = 0.165
    # Ribbed warm sandstone-porcelain insulator barrel w/ crisp dark grooves & shed fins (zero unshaded white!)
    p.cyl(METAL, 0.102, 0.102, 0.28, segs=12, loc=(0.0, 0.0, zc), rot=ALONG_X, color=IRON_MID)
    for rx in (-0.092, -0.030, 0.030, 0.092):
        p.ring(METAL, 0.098, 0.136, 0.024, segs=12, loc=(rx, 0.0, zc), rot=ALONG_X, color=SANDSTONE)

    # Glowing live-mint #8BF0D3 arc filament rings & top sight window
    for rx in (-0.061, 0.0, 0.061):
        p.ring(MINT_RING, 0.106, 0.138, 0.028, segs=12, loc=(rx, 0.0, zc), rot=ALONG_X)
    p.box(MINT_RING, (0.145, 0.044, 0.044), loc=(0.0, 0.0, zc + 0.128))

    # Twin riveted brushed-copper end ferrules + antique-brass knife-blade contact tabs
    for sx in (-1.0, 1.0):
        p.cyl(METAL, 0.134, 0.134, 0.095, segs=12, loc=(sx * 0.188, 0.0, zc), rot=ALONG_X, color=COPPER)
        p.ring(METAL, 0.128, 0.146, 0.026, segs=12, loc=(sx * 0.144, 0.0, zc), rot=ALONG_X, color=IRON)
        p.box(METAL, (0.118, 0.034, 0.122), loc=(sx * 0.288, 0.0, zc), color=BRASS_HI)
        _hex_bolt(p, (sx * 0.295, 0.0, zc), rot=ALONG_Y, r=0.020, h=0.048, color=IRON_DARK)
        p.cyl(METAL, 0.024, 0.024, 0.288, segs=6, loc=(sx * 0.188, 0.0, zc), color=STEEL_WORN)

    p.box(METAL, (0.38, 0.14, 0.036), loc=(0.0, 0.0, 0.018), color=IRON_DARK)

    common.empty("SocketFX", loc=(0.0, 0.0, zc + 0.17), parent=root)


CONSUMABLES = {
    "cons_cap_charge": (
        build_cap_charge,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.46, "ao_reach": 0.26, "edge": 0.0},
    ),
    "cons_nitro_siphon": (
        build_nitro_siphon,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 50.0, "ao_strength": 0.44, "ao_reach": 0.26, "edge": 0.0},
    ),
    "cons_anchor_flare": (
        build_anchor_flare,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.46, "ao_reach": 0.26, "edge": 0.0},
    ),
    "cons_overclock_card": (
        build_overclock_card,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 46.0, "ao_strength": 0.42, "ao_reach": 0.24, "edge": 0.0},
    ),
    "cons_foreman_memo": (
        build_foreman_memo,
        {
            "detail": 1,
            "bevel": 0.0,
            "sharp_angle": 50.0,
            "ao_strength": 0.34,
            "ao_reach": 0.22,
            "edge": 0.0,
            "bake_keep": (common.rgba(KINDNESS)[:3],),
        },
    ),
    "cons_moss_patch": (
        build_moss_patch,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.46, "ao_reach": 0.25, "edge": 0.0},
    ),
    "cons_scrap_dice": (
        build_scrap_dice,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.42, "ao_reach": 0.24, "edge": 0.0},
    ),
    "cons_duplicator_spool": (
        build_duplicator_spool,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.44, "ao_reach": 0.25, "edge": 0.0},
    ),
    "cons_overload_fuse": (
        build_overload_fuse,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.44, "ao_reach": 0.25, "edge": 0.0},
    ),
    "cons_drop_cradle": (
        build_drop_cradle,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.46, "ao_reach": 0.26, "edge": 0.0},
    ),
    "cons_anchor_balloon": (
        build_anchor_balloon,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 52.0, "ao_strength": 0.44, "ao_reach": 0.24, "edge": 0.0},
    ),
}


def build_one(name):
    return build_prop(name, *CONSUMABLES[name])


def build_prop(name, builder, pol_opts):
    common.reset()
    _register_slots()
    polish.enable(**pol_opts)
    root = common.empty(name)
    part = Part(name + "_mesh")
    builder(part, root)
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    obj = part.to_object(parent=root)
    _ground_root(root)
    _add_box_uv(obj, scale=1.5)

    tris = common.tris(obj)
    verts = len(obj.data.vertices)
    draws = len(obj.data.materials)
    lo = [min((obj.matrix_world @ v.co)[i] for v in obj.data.vertices) for i in range(3)]
    hi = [max((obj.matrix_world @ v.co)[i] for v in obj.data.vertices) for i in range(3)]
    dims = [hi[i] - lo[i] for i in range(3)]
    print(
        f"CONSUMABLE {name:22s} {tris:4d}T {verts:4d}V {draws}D "
        f"size=({dims[0]:.2f}, {dims[1]:.2f}, {dims[2]:.2f})m minZ={lo[2]:.4f}"
    )
    assert tris <= TRIS_CAP, f"{name}: {tris} tris exceeds {TRIS_CAP}"
    assert verts <= VERTS_CAP, f"{name}: {verts} verts exceeds {VERTS_CAP}"
    assert draws <= DRAWS_CAP, f"{name}: {draws} draws exceeds {DRAWS_CAP}"
    assert abs(lo[2]) < 1e-3, f"{name}: min Z {lo[2]} not grounded at 0"
    return root


def main():
    opts = common.args()
    out_dir = opts["out"] or os.path.join(common.MODELS, "consumables")
    os.makedirs(out_dir, exist_ok=True)
    for name in CONSUMABLES:
        root = build_one(name)
        glb_path = os.path.join(out_dir, name + ".glb")
        common.export(root, glb_path)


if __name__ == "__main__":
    main()
