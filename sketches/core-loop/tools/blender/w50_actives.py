"""W50 Actives 3D world & held pod models (Magnet Sling & Slag Mortar — NB3 Wave 4 PR-16).

Four closed, watertight graphic-novel Fleet dieselpunk GLBs under assets/models/actives/,
all within the `prop` budget class (<= 2000 tris, <= 4600 verts, <= 2 draws), proper
box-projected UVMap, UV2 edge=0.0 (0.0% edge_lift washout), ZERO HAZARD #ff5a3c, ZERO purple:

  1. act_magnet_sling_buoy.glb  - Fleet Surplus deployed horseshoe-coil cluster anchor buoy
  2. act_magnet_sling_pod.glb   - Heroic side-mount/dropped Magnet Sling rack launcher pod
  3. act_slag_mortar_shell.glb  - Redjaw Workshops heavy ribbed kiln slag mortar shell
  4. act_slag_mortar_pod.glb    - Heroic side-mount/dropped Slag Mortar kiln tube pod

Run headless:
  nice -n 10 blender -b --factory-startup --threads 2 --python-exit-code 1 -P w50_actives.py [-- --out DIR]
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

# Fleet dieselpunk palette (strictly zero HAZARD #ff5a3c, zero Foreman purple)
IRON_DARK = "24282c"
IRON = "2e3338"
IRON_MID = "4a525a"
STEEL_WORN = "6e7780"
SOOT = "14171a"
OXBLOOD = "914c3a"
OXBLOOD_DARK = "6c3629"
COPPER = "b3663e"
COPPER_HI = "d38252"
BRASS = "cfa24f"
BRASS_HI = "e4c170"
LIVE_MINT = "34d99e"
AMBER_HOT = "ff8a14"

METAL = "hydraulic"
ARC_GLOW = "field"
AMBER_GLOW = "cons_amber_rim"

TRIS_CAP = 2000
VERTS_CAP = 4600
DRAWS_CAP = 2

ALONG_X = (0.0, math.pi / 2.0, 0.0)
ALONG_Y = (math.pi / 2.0, 0.0, 0.0)


def _register_slots():
    common.SLOTS[METAL] = {"vc": True, "rough": 0.38, "metal": 0.58}
    common.SLOTS[ARC_GLOW] = {"color": LIVE_MINT, "rough": 0.22, "metal": 0.06, "emit": 0.90}
    common.SLOTS[AMBER_GLOW] = {"color": AMBER_HOT, "rough": 0.24, "metal": 0.08, "emit": 0.92}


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


def _add_box_uv(obj, scale=1.0):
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


def _chamfer_rect(w, h, c):
    hw, hh = w * 0.5, h * 0.5
    return [
        (-hw + c, -hh), (hw - c, -hh),
        (hw, -hh + c), (hw, hh - c),
        (hw - c, hh), (-hw + c, hh),
        (-hw, hh - c), (-hw, -hh + c),
    ]


def _hex_bolt(p, loc, rot=(0.0, 0.0, 0.0), r=0.025, h=0.024, color=STEEL_WORN):
    p.cyl(METAL, r, r * 0.92, h, segs=6, loc=loc, rot=rot, color=color)


def _lathe(p, slot, rows, colors, segs=12, mtx=None):
    m = mtx if mtx is not None else Matrix.Identity(4)
    rings = []
    for z, r in rows:
        ring = []
        for k in range(segs):
            a = k * math.tau / segs
            ring.append(p.bm.verts.new(m @ Vector((r * math.cos(a), r * math.sin(a), z))))
        rings.append(ring)
    for j in range(len(rows) - 1):
        col = colors[j] if isinstance(colors, list) else colors
        for k in range(segs):
            n = (k + 1) % segs
            p.paint([p.bm.faces.new((rings[j][k], rings[j][n], rings[j + 1][n], rings[j + 1][k]))], slot, col)
    p.paint([p.bm.faces.new(list(reversed(rings[0])))], slot, colors[0] if isinstance(colors, list) else colors)
    p.paint([p.bm.faces.new(rings[-1])], slot, colors[-1] if isinstance(colors, list) else colors)


def build_magnet_sling_buoy(p, root):
    """Fleet Surplus cluster anchor buoy (NB3 Board 2 BL-right):
    Heavy sloped 8-sided riveted dark-iron base with 4 bolted square steel outrigger feet,
    copper pedestal hub with 4-rivet antique-brass front nameplate, stacked iron-and-copper
    pylon ringed by a thick beveled octagonal luminous live-mint polarity ring, twin tall
    chunky articulated riveted copper pincer arms ending in heavy chamfered dark-steel magnetic
    pole shoes framing a floating faceted live-mint icosahedral crystal."""
    # Sloped octagonal dark-iron base + perimeter rivets + copper pedestal hub
    p.cyl(METAL, 0.54, 0.44, 0.145, segs=8, loc=(0.0, 0.0, 0.0725), rot=(0.0, 0.0, math.pi / 8.0), color=IRON)
    for k in range(8):
        a = k * math.tau / 8.0
        _hex_bolt(p, (math.cos(a) * 0.455, math.sin(a) * 0.455, 0.145), r=0.020, h=0.022, color=STEEL_WORN)
    p.cyl(METAL, 0.36, 0.31, 0.19, segs=8, loc=(0.0, 0.0, 0.235), rot=(0.0, 0.0, math.pi / 8.0), color=COPPER)
    p.ring(METAL, 0.28, 0.38, 0.048, segs=8, loc=(0.0, 0.0, 0.16), rot=(0.0, 0.0, math.pi / 8.0), color=IRON_MID)

    # 4 bolted square steel outrigger fluke feet
    for k in range(4):
        a = k * math.pi / 2.0 + math.pi / 4.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.30, 0.15, 0.14), loc=(fx * 0.48, fy * 0.48, 0.07), rot=(0.0, 0.0, a), color=STEEL_WORN)
        _hex_bolt(p, (fx * 0.54, fy * 0.54, 0.152), r=0.026, h=0.026, color=IRON_DARK)

    # 4-rivet antique-brass front requisition nameplate
    p.box(METAL, (0.28, 0.045, 0.155), loc=(0.0, -0.34, 0.24), color=BRASS)
    for rx in (-0.105, 0.105):
        for rz in (0.19, 0.29):
            _hex_bolt(p, (rx, -0.368, rz), rot=ALONG_Y, r=0.015, h=0.016, color=IRON_DARK)

    # Stacked iron-and-copper central pylon w/ thick beveled octagonal live-mint polarity ring
    p.cyl(METAL, 0.205, 0.185, 0.68, segs=8, loc=(0.0, 0.0, 0.66), color=IRON)
    for rz in (0.44, 0.86):
        p.ring(METAL, 0.185, 0.285, 0.068, segs=8, loc=(0.0, 0.0, rz), color=COPPER_HI)
    p.ring(METAL, 0.22, 0.34, 0.042, segs=8, loc=(0.0, 0.0, 0.59), color=IRON_MID)
    p.ring(METAL, 0.22, 0.34, 0.042, segs=8, loc=(0.0, 0.0, 0.71), color=IRON_MID)
    p.ring(ARC_GLOW, 0.25, 0.375, 0.088, segs=8, loc=(0.0, 0.0, 0.65))
    # Top iron emitter emitter pedestal + floating sharp-faceted live-mint icosahedron
    p.ring(METAL, 0.14, 0.23, 0.055, segs=8, loc=(0.0, 0.0, 0.99), color=STEEL_WORN)
    p.ico(ARC_GLOW, 0.185, subdiv=1, loc=(0.0, 0.0, 1.18))

    # Twin tall chunky articulated riveted copper pincer arms + heavy chamfered steel pole shoes
    for sx in (-1.0, 1.0):
        pts = [
            Vector((sx * 0.24, 0.0, 0.34)),
            Vector((sx * 0.54, 0.0, 0.56)),
            Vector((sx * 0.58, 0.0, 1.04)),
            Vector((sx * 0.35, 0.0, 1.32)),
        ]
        for a_pt, b_pt in zip(pts, pts[1:]):
            p.beam(METAL, a_pt, b_pt, 0.115, 0.135, color=COPPER)
        # Bolted dark-iron articulated elbow knuckles w/ brass axle rivets
        for pt in pts[1:-1]:
            p.box(METAL, (0.155, 0.165, 0.145), loc=tuple(pt), color=IRON_MID)
            _hex_bolt(p, (pt.x, -0.09, pt.z), rot=ALONG_Y, r=0.032, h=0.026, color=BRASS)
            _hex_bolt(p, (pt.x, 0.09, pt.z), rot=ALONG_Y, r=0.032, h=0.026, color=BRASS)
        # Heavy chamfered dark-steel magnetic pole shoe framing the floating crystal
        p.box(METAL, (0.17, 0.22, 0.16), loc=(sx * 0.30, 0.0, 1.33),
              rot=(0.0, sx * math.radians(-22.0), 0.0), color=IRON_MID)
        p.box(ARC_GLOW, (0.042, 0.16, 0.115), loc=(sx * 0.21, 0.0, 1.31),
              rot=(0.0, sx * math.radians(-22.0), 0.0))

    common.empty("SocketCore", loc=(0.0, 0.0, 1.18), parent=root)
    common.empty("SocketArc", loc=(0.0, 0.0, 1.34), parent=root)


def build_magnet_sling_pod(p, root):
    """Heroic Magnet Sling launcher pod (NB3 Board 2 BL-left):
    Compact horizontal bolted dark-steel rail sled, rear copper-wire-wound spool drum with
    real parallel coil grooves between beveled brass flanges & riveted hubs, bolted copper-rust
    gearbox housing with recessed glowing live-mint top polarity strip, and heavy chamfered
    dark-steel front clasp jaws framing a glowing live-mint emitter lens."""
    # Bolted dark-steel base rail sled
    p.prism(METAL, _chamfer_rect(0.50, 0.62, 0.055), 0.095,
            matrix=common.mtx((0.0, 0.0, 0.0475)), color=IRON)
    for sx in (-0.20, 0.20):
        for sy in (-0.23, 0.23):
            _hex_bolt(p, (sx, sy, 0.104), r=0.022, h=0.022, color=STEEL_WORN)

    # Bolted copper-rust central gearbox housing
    p.prism(METAL, _chamfer_rect(0.38, 0.56, 0.045), 0.26,
            matrix=common.mtx((0.0, -0.02, 0.23)), color=OXBLOOD)
    for sx in (-0.20, 0.20):
        for sy in (-0.16, 0.10):
            _hex_bolt(p, (sx, sy, 0.24), rot=ALONG_X, r=0.022, h=0.024, color=STEEL_WORN)
    # Recessed glowing live-mint polarity strip on top ridge
    p.box(METAL, (0.14, 0.34, 0.045), loc=(0.0, 0.02, 0.365), color=IRON_DARK)
    p.box(ARC_GLOW, (0.075, 0.28, 0.036), loc=(0.0, 0.02, 0.382))

    # Rear copper-wire-wound spool drum (6 real raised parallel copper coil ridges + beveled brass flanges!)
    p.cyl(METAL, 0.135, 0.135, 0.44, segs=12, loc=(0.0, -0.35, 0.28), rot=ALONG_X, color=IRON_DARK)
    for wx in (-0.15, -0.09, -0.03, 0.03, 0.09, 0.15):
        p.ring(METAL, 0.125, 0.168, 0.034, segs=12, loc=(wx, -0.35, 0.28), rot=ALONG_X,
               color=COPPER if int(round((wx + 0.15) / 0.06)) % 2 == 0 else COPPER_HI)
    for sx in (-0.21, 0.21):
        p.ring(METAL, 0.08, 0.215, 0.048, segs=12, loc=(sx, -0.35, 0.28), rot=ALONG_X, color=BRASS_HI)
        _hex_bolt(p, (sx * 1.15, -0.35, 0.28), rot=ALONG_X, r=0.048, h=0.038, color=STEEL_WORN)

    # Heavy chamfered dark-steel forward horseshoe clasp rails framing glowing live-mint emitter lens
    for sx in (-0.225, 0.225):
        p.box(METAL, (0.105, 0.56, 0.21), loc=(sx, 0.24, 0.28), color=COPPER)
        p.box(METAL, (0.145, 0.15, 0.25), loc=(sx, 0.49, 0.28), color=IRON_MID)
        _hex_bolt(p, (sx * 1.32, 0.49, 0.28), rot=ALONG_X, r=0.026, h=0.024, color=BRASS)
    p.ring(METAL, 0.105, 0.165, 0.08, segs=10, loc=(0.0, 0.36, 0.28), rot=ALONG_Y, color=IRON_DARK)
    p.cyl(ARC_GLOW, 0.108, 0.088, 0.24, segs=10, loc=(0.0, 0.35, 0.28), rot=ALONG_Y)
    p.ring(ARC_GLOW, 0.125, 0.175, 0.042, segs=10, loc=(0.0, 0.47, 0.28), rot=ALONG_Y)

    common.empty("SocketMuzzle", loc=(0.0, 0.56, 0.28), parent=root)


def build_slag_mortar_shell(p, root):
    """Redjaw Workshops kiln slag mortar shell (NB3 Board 1 TR-right):
    Stout acorn shell on octagonal dark-iron stabilizer base with 4 vertical notched steel fins,
    tapered forged-iron lower belly, thick beveled copper flange, RECESSED GLOWING MOLTEN-AMBER
    EQUATORIAL SLAG BELT bridged by 4 vertical riveted copper straps, paneled conical iron nosecone
    with 4 riveted seam ribs, and tiered brass percussion fuze with micro-rivet collar & faceted tip."""
    # Octagonal dark-iron stabilizer base ring & 4 thick notched beveled steel tail fins w/ rivets
    p.ring(METAL, 0.22, 0.295, 0.145, segs=8, loc=(0.0, 0.0, 0.08), color=IRON)
    fin_pts = [(0.08, 0.00), (0.33, 0.00), (0.33, 0.12), (0.27, 0.16), (0.30, 0.23), (0.20, 0.31), (0.08, 0.31)]
    for k in range(4):
        a = k * math.pi / 2.0
        fm = Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(math.pi / 2.0, 4, "X")
        p.prism(METAL, fin_pts, 0.052, matrix=fm, color=IRON_MID)
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.048, 0.060, 0.12), loc=(fx * 0.322, fy * 0.322, 0.06), rot=(0.0, 0.0, a), color=STEEL_WORN)
        _hex_bolt(p, (fx * 0.24, fy * 0.24, 0.21), rot=(math.pi / 2.0, 0.0, a), r=0.017, h=0.068, color=BRASS)

    # Tapered forged-iron lower belly (up to copper flange)
    lower_rows = [(0.14, 0.20), (0.24, 0.26), (0.44, 0.335), (0.50, 0.325)]
    _lathe(p, METAL, lower_rows, [IRON_DARK, IRON, IRON_MID], segs=12)

    # Lower thick beveled copper flange collar
    p.ring(METAL, 0.29, 0.378, 0.075, segs=12, loc=(0.0, 0.0, 0.51), color=COPPER_HI)

    # RECESSED GLOWING MOLTEN-AMBER EQUATORIAL SLAG BELT (continuous blazing core!)
    p.cyl(AMBER_GLOW, 0.318, 0.315, 0.19, segs=12, loc=(0.0, 0.0, 0.625))

    # Upper thick beveled copper flange collar
    p.ring(METAL, 0.285, 0.368, 0.068, segs=12, loc=(0.0, 0.0, 0.735), color=COPPER)

    # 4 vertical riveted copper armor straps bridging the molten belt!
    for k in range(4):
        a = k * math.pi / 2.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.062, 0.115, 0.29), loc=(fx * 0.342, fy * 0.342, 0.625), rot=(0.0, 0.0, a), color=COPPER_HI)
        for rz in (0.515, 0.735):
            _hex_bolt(p, (fx * 0.382, fy * 0.382, rz), rot=(0.0, math.pi / 2.0, a), r=0.020, h=0.022, color=IRON_DARK)

    # Paneled conical forged-iron nosecone w/ 4 vertical riveted seam ribs
    upper_rows = [(0.75, 0.325), (0.86, 0.285), (1.02, 0.155)]
    _lathe(p, METAL, upper_rows, [IRON_MID, IRON], segs=12)
    for k in range(4):
        a = k * math.pi / 2.0 + math.pi / 4.0
        fx, fy = math.cos(a), math.sin(a)
        p.rod(METAL, (fx * 0.325, fy * 0.325, 0.77), (fx * 0.155, fy * 0.155, 1.02), 0.022, segs=5, color=STEEL_WORN)

    # Tiered antique-brass percussion fuze w/ micro-rivet collar & sharp faceted tip
    p.ring(METAL, 0.115, 0.178, 0.052, segs=12, loc=(0.0, 0.0, 1.04), color=BRASS)
    for k in range(6):
        a = k * math.tau / 6.0
        _hex_bolt(p, (math.cos(a) * 0.175, math.sin(a) * 0.175, 1.04),
                  rot=(0.0, math.pi / 2.0, a), r=0.015, h=0.018, color=IRON_DARK)
    p.cyl(METAL, 0.125, 0.078, 0.095, segs=8, loc=(0.0, 0.0, 1.105), color=BRASS_HI)
    p.ring(METAL, 0.062, 0.096, 0.028, segs=10, loc=(0.0, 0.0, 1.152), color=IRON_MID)
    p.cyl(METAL, 0.068, 0.014, 0.095, segs=6, loc=(0.0, 0.0, 1.195), color=BRASS)

    common.empty("SocketCore", loc=(0.0, 0.0, 0.625), parent=root)


def build_slag_mortar_pod(p, root):
    """Heroic Slag Mortar held/dropped rack pod (NB3 Board 1 TR-left):
    Stepped bolted dark-iron square base, twin upright riveted oxblood trunnion yokes with
    chunky machined steel pivot axles, stubby ~45-deg heat-blued iron barrel with TRUE HOLLOW
    recessed soot muzzle bore & deep kiln amber glow, dual raised stepped copper/brass
    reinforcing bands with iron groove between them, and faceted polyhedral brass breech knob."""
    # Stepped bolted dark-iron square recoil base
    p.prism(METAL, _chamfer_rect(0.60, 0.66, 0.065), 0.095,
            matrix=common.mtx((0.0, 0.0, 0.0475)), color=IRON)
    p.prism(METAL, _chamfer_rect(0.48, 0.52, 0.045), 0.040,
            matrix=common.mtx((0.0, 0.0, 0.112)), color=IRON_MID)
    for sx in (-0.23, 0.23):
        for sy in (-0.25, 0.25):
            _hex_bolt(p, (sx, sy, 0.106), r=0.026, h=0.026, color=STEEL_WORN)

    # Twin upright riveted oxblood trunnion yokes w/ chunky side pivot axles
    yoke_pts = [(-0.22, 0.0), (0.20, 0.0), (0.14, 0.34), (-0.16, 0.34)]
    for sx in (-1.0, 1.0):
        ym = common.mtx((sx * 0.27, -0.02, 0.095), rot=(math.pi / 2.0, 0.0, math.pi / 2.0))
        p.prism(METAL, yoke_pts, 0.088, matrix=ym, color=OXBLOOD)
        # Chunky steel trunnion axle boss + hex cap
        p.cyl(METAL, 0.072, 0.072, 0.125, segs=8, loc=(sx * 0.325, -0.02, 0.35), rot=ALONG_X, color=STEEL_WORN)
        _hex_bolt(p, (sx * 0.395, -0.02, 0.35), rot=ALONG_X, r=0.040, h=0.026, color=BRASS)
        for sy in (-0.12, 0.08):
            _hex_bolt(p, (sx * 0.322, sy, 0.20), rot=ALONG_X, r=0.020, h=0.020, color=IRON_DARK)

    # Stubby ~44-deg heat-blued iron mortar barrel w/ TRUE HOLLOW recessed soot bore!
    elev = math.radians(-44.0)
    barrel_m = Matrix.Translation((0.0, 0.04, 0.44)) @ Matrix.Rotation(elev, 4, "X")
    # Solid lower breech chamber
    breech_m = barrel_m @ Matrix.Translation((0.0, 0.0, -0.22))
    p.cyl(METAL, 0.215, 0.228, 0.34, segs=12, loc=tuple(breech_m.translation),
          rot=tuple(breech_m.to_euler()), color=IRON)
    # Hollow upper barrel wall (true recessed muzzle bore!)
    tube_m = barrel_m @ Matrix.Translation((0.0, 0.0, 0.14))
    p.ring(METAL, 0.165, 0.228, 0.40, segs=12, loc=tuple(tube_m.translation),
           rot=tuple(tube_m.to_euler()), color=IRON_MID)
    # Heavy beveled muzzle crown lip
    crown_m = barrel_m @ Matrix.Translation((0.0, 0.0, 0.33))
    p.ring(METAL, 0.160, 0.275, 0.095, segs=12, loc=tuple(crown_m.translation),
           rot=tuple(crown_m.to_euler()), color=IRON_DARK)
    # Recessed soot bore floor + deep glowing molten amber kiln throat inside muzzle
    soot_m = barrel_m @ Matrix.Translation((0.0, 0.0, 0.04))
    p.cyl(METAL, 0.168, 0.168, 0.05, segs=12, loc=tuple(soot_m.translation),
          rot=tuple(soot_m.to_euler()), color=SOOT)
    glow_m = barrel_m @ Matrix.Translation((0.0, 0.0, 0.10))
    p.cyl(AMBER_GLOW, 0.145, 0.120, 0.06, segs=12, loc=tuple(glow_m.translation),
          rot=tuple(glow_m.to_euler()))

    # Dual raised stepped copper & brass reinforcing barrel bands w/ dark iron groove between
    for z_band, r_out, col in ((-0.03, 0.264, COPPER), (0.14, 0.266, BRASS)):
        bm = barrel_m @ Matrix.Translation((0.0, 0.0, z_band))
        p.ring(METAL, 0.215, r_out, 0.088, segs=12, loc=tuple(bm.translation),
               rot=tuple(bm.to_euler()), color=col)
    # Glowing amber kiln heat-vent ports along lower chamber flanks
    for sx in (-1.0, 1.0):
        vp = barrel_m @ Vector((sx * 0.218, 0.0, -0.14))
        p.box(AMBER_GLOW, (0.038, 0.085, 0.115), loc=tuple(vp), rot=tuple(barrel_m.to_euler()))

    # Faceted polyhedral antique-brass rear breech knob on stepped collar + side pressure dial
    neck_m = barrel_m @ Matrix.Translation((0.0, 0.0, -0.415))
    p.cyl(METAL, 0.115, 0.145, 0.075, segs=8, loc=tuple(neck_m.translation),
          rot=tuple(neck_m.to_euler()), color=COPPER)
    knob_p = barrel_m @ Vector((0.0, 0.0, -0.505))
    p.ico(METAL, 0.125, subdiv=1, loc=tuple(knob_p), color=BRASS_HI)
    # Side brass pressure gauge dial on right trunnion flank
    p.cyl(METAL, 0.075, 0.075, 0.036, segs=10, loc=(0.335, 0.11, 0.25), rot=ALONG_X, color=BRASS)
    p.cyl(METAL, 0.055, 0.055, 0.042, segs=10, loc=(0.335, 0.11, 0.25), rot=ALONG_X, color=SOOT)

    muzzle_p = barrel_m @ Vector((0.0, 0.0, 0.39))
    common.empty("SocketMuzzle", loc=tuple(muzzle_p), parent=root)


ASSETS = {
    "act_magnet_sling_buoy": (
        build_magnet_sling_buoy,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.46, "ao_reach": 0.30, "edge": 0.0},
    ),
    "act_magnet_sling_pod": (
        build_magnet_sling_pod,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.46, "ao_reach": 0.28, "edge": 0.0},
    ),
    "act_slag_mortar_shell": (
        build_slag_mortar_shell,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.46, "ao_reach": 0.28, "edge": 0.0},
    ),
    "act_slag_mortar_pod": (
        build_slag_mortar_pod,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.46, "ao_reach": 0.28, "edge": 0.0},
    ),
}


def build_one(name):
    builder, pol_opts = ASSETS[name]
    common.reset()
    _register_slots()
    polish.enable(**pol_opts)
    root = common.empty(name)
    part = Part(name + "_mesh")
    builder(part, root)
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    obj = part.to_object(parent=root)
    _ground_root(root)
    _add_box_uv(obj, scale=1.0)

    tris = common.tris(obj)
    verts = len(obj.data.vertices)
    draws = len(obj.data.materials)
    lo = [min((obj.matrix_world @ v.co)[i] for v in obj.data.vertices) for i in range(3)]
    hi = [max((obj.matrix_world @ v.co)[i] for v in obj.data.vertices) for i in range(3)]
    dims = [hi[i] - lo[i] for i in range(3)]
    print(f"ACTIVE {name:24s} {tris:4d}T {verts:4d}V {draws}D size=({dims[0]:.2f}, {dims[1]:.2f}, {dims[2]:.2f})m minZ={lo[2]:.4f}")
    assert tris <= TRIS_CAP, f"{name}: {tris} tris exceeds {TRIS_CAP}"
    assert verts <= VERTS_CAP, f"{name}: {verts} verts exceeds {VERTS_CAP}"
    assert draws <= DRAWS_CAP, f"{name}: {draws} draws exceeds {DRAWS_CAP}"
    assert abs(lo[2]) < 1e-3, f"{name}: min Z {lo[2]} not grounded at 0"
    return root


def main():
    opts = common.args()
    out_dir = opts["out"] or os.path.join(common.MODELS, "actives")
    os.makedirs(out_dir, exist_ok=True)
    for name in ASSETS:
        root = build_one(name)
        common.export(root, os.path.join(out_dir, name + ".glb"))


if __name__ == "__main__":
    main()
