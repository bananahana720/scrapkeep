"""ToM Wave-3 Actives, Ordnance & Boss Shutter Vent 3D GLBs (NB3 Wave 4 PR-16 rebuild).

All 6 active GLBs under assets/models/actives/ rebuilt to NB3 PR-01C sculptural craft:
  - Fleet ordnance (act_cutting_torch_nozzle, act_quake_knock_hammer, act_scrap_rocket_pod,
    act_silo_battery_missile): crisp bolted/riveted brass, copper, oxblood & forged charcoal-iron
    dieselpunk hardware with hollow recessed bores, hex bolts, cooling fins, and radiant amber glow.
  - Old Works relics (act_glass_lance_spear, act_lift_pulse_coil): STRICT ZERO-BOLT seamless carved
    petrol-jade stoneware ceramic + recessed #9DFF3C/#8BF0D3 luminous crystal inlays (zero bolts,
    zero rivets, zero screws, zero metal collars).

All assets stay strictly within the `prop` budget class (<= 2000 tris, <= 4600 verts, <= 2 draws),
1.0000 watertight manifold, proper box-projected UVMap, UV2 edge=0.0 (0.0% edge_lift washout),
and ZERO HAZARD #ff5a3c or Foreman purple on all friendly actives.

Run headless:
  nice -n 10 blender -b --factory-startup --threads 2 --python-exit-code 1 \
      -P tom3_actives_ordnance.py -- [--only actives|all] [--out-dir DIR] [--render DIR]
"""
import math
import os
import subprocess
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))

import common
import palette_gd
import polish
from common import Part

# --- Fleet dieselpunk palette (zero HAZARD #ff5a3c, zero Foreman purple) ---
IRON_DARK = "24282c"
IRON = "2f343a"
IRON_MID = "464c54"
STEEL_WORN = "7b838a"
SOOT = "14171a"
OXBLOOD = "8b4938"
OXBLOOD_DARK = "683427"
COPPER = "b86d44"
COPPER_HI = "d48858"
BRASS = "cfa252"
BRASS_HI = "e3bf72"
VERDIGRIS_TUBE = "3e6868"
VERDIGRIS_HI = "5d8f8c"
BONE = palette_gd.HEX["SAND"]
AMBER = palette_gd.HEX["AMBER"]
AMBER_HOT = "ff8f18"
HAZARD = palette_gd.HEX["HAZARD"]

# --- Old Works strict zero-bolt carved stoneware palette ---
JADE_DARK = "182c2e"
JADE_DEEP = "2a4d4e"
JADE_MID = "3f6d6e"
JADE_LIGHT = "568786"
SLATE_STONE = "475458"
SLATE_LIGHT = "677478"
BONE_CERAMIC = "d7c9ae"
BONE_HI = "efe5ce"
OCHRE_GLAZE = "b58b49"
OCHRE_WARM = "c89c5e"
ANCIENT_LIME = "7ee838"
LIVE_MINT = "46e07c"

METAL = "hydraulic"
CERAMIC = "ancient_enamel"
ARC_GLOW = "field"
AMBER_GLOW = "cons_amber_rim"
HAZARD_GLOW = "hazard_core"

TRIS_CAP = 2000
VERTS_CAP = 4600
DRAWS_CAP = 2

ALONG_X = (0.0, math.pi / 2.0, 0.0)
ALONG_Y = (math.pi / 2.0, 0.0, 0.0)


def _register_slots():
    common.SLOTS[METAL] = {"vc": True, "rough": 0.38, "metal": 0.58}
    common.SLOTS[CERAMIC] = {"vc": True, "rough": 0.52, "metal": 0.0}
    common.SLOTS[ARC_GLOW] = {"color": LIVE_MINT, "rough": 0.22, "metal": 0.04, "emit": 0.85}
    common.SLOTS[AMBER_GLOW] = {"color": AMBER_HOT, "rough": 0.24, "metal": 0.08, "emit": 0.90}
    common.SLOTS[HAZARD_GLOW] = {"color": HAZARD, "rough": 0.28, "metal": 0.12, "emit": 1.35}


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


def _hex_bolt(p, loc, rot=(0.0, 0.0, 0.0), r=0.028, h=0.026, color=STEEL_WORN):
    p.cyl(METAL, r, r * 0.92, h, segs=6, loc=loc, rot=rot, color=color)


def _lathe(p, slot, rows, colors, segs=12, mtx=None):
    """Single closed watertight lathe solid along local Z."""
    m = mtx if mtx is not None else Matrix.Identity(4)
    rings = []
    for z, r in rows:
        ring = []
        for k in range(segs):
            a = k * math.tau / segs
            ring.append(p.bm.verts.new(m @ Vector((r * math.cos(a), r * math.sin(a), z))))
        rings.append(ring)
    faces = []
    for j in range(len(rows) - 1):
        col = colors[j] if isinstance(colors, list) else colors
        for k in range(segs):
            n = (k + 1) % segs
            f = p.bm.faces.new((rings[j][k], rings[j][n], rings[j + 1][n], rings[j + 1][k]))
            p.paint([f], slot, col)
            faces.append(f)
    f_bot = p.bm.faces.new(list(reversed(rings[0])))
    f_top = p.bm.faces.new(rings[-1])
    p.paint([f_bot], slot, colors[0] if isinstance(colors, list) else colors)
    p.paint([f_top], slot, colors[-1] if isinstance(colors, list) else colors)
    faces.extend([f_bot, f_top])
    return faces


def _diamond_shard(p, slot, length, r_x, r_z, tail_frac=0.22, mtx=None, color=None):
    """Closed sharp-faceted 4-sided crystal blade along local +Y."""
    m = mtx if mtx is not None else Matrix.Identity(4)
    y_mid = length * tail_frac
    v_tail = p.bm.verts.new(m @ Vector((0.0, 0.0, 0.0)))
    v_tip = p.bm.verts.new(m @ Vector((0.0, length, 0.0)))
    ring = [
        p.bm.verts.new(m @ Vector((r_x, y_mid, 0.0))),
        p.bm.verts.new(m @ Vector((0.0, y_mid, r_z))),
        p.bm.verts.new(m @ Vector((-r_x, y_mid, 0.0))),
        p.bm.verts.new(m @ Vector((0.0, y_mid, -r_z))),
    ]
    faces = []
    for i in range(4):
        j = (i + 1) % 4
        faces.append(p.bm.faces.new((v_tail, ring[j], ring[i])))
        faces.append(p.bm.faces.new((v_tip, ring[i], ring[j])))
    return p.paint(faces, slot, color)


def build_cutting_torch_nozzle(p, root):
    """Redjaw Workshops plate-cutting torch nozzle (Fleet dieselpunk — Board 1 TL):
    Beveled charcoal-iron baseplate with 6 corner hex bolts, twin riveted oxblood gussets,
    faceted octagonal iron manifold topped with knurled round brass valve wheel, twin forward
    copper fuel barrels + curved bypass tube ending in beveled hex brass muzzle nuts with deep
    hollow dark bores, 5 spaced tapered copper cooling fins, and glowing AMBER emitter tip."""
    # Beveled stepped charcoal-iron baseplate + 6 corner/mid hex anchor bolts
    p.prism(METAL, _chamfer_rect(0.56, 0.64, 0.07), 0.085,
            matrix=common.mtx((0.0, -0.06, 0.0425)), color=IRON)
    p.prism(METAL, _chamfer_rect(0.48, 0.54, 0.05), 0.032,
            matrix=common.mtx((0.0, -0.06, 0.095)), color=IRON_MID)
    for sx in (-0.21, 0.21):
        for sy in (-0.30, -0.06, 0.18):
            _hex_bolt(p, (sx, sy, 0.102), r=0.024, h=0.026, color=STEEL_WORN)

    # Twin angled oxblood riveted side gussets + brass/steel flank rivets
    for sx in (-1.0, 1.0):
        p.prism(METAL, [(-0.22, 0.0), (0.20, 0.0), (0.14, 0.24), (-0.18, 0.24)], 0.075,
                matrix=common.mtx((sx * 0.215, -0.06, 0.10), rot=(math.pi / 2.0, 0.0, math.pi / 2.0)),
                color=OXBLOOD)
        for sy in (-0.16, 0.04):
            _hex_bolt(p, (sx * 0.262, sy, 0.21), rot=ALONG_X, r=0.022, h=0.020, color=BRASS)

        # Twin copper fuel feed barrels along +Y terminating in chunky beveled hex brass muzzle nuts
        # with DEEP HOLLOW DARK BORES (ring walls + recessed soot plug!)
        p.cyl(METAL, 0.062, 0.062, 0.44, segs=8, loc=(sx * 0.175, -0.22, 0.28), rot=ALONG_Y, color=COPPER)
        p.ring(METAL, 0.056, 0.084, 0.045, segs=8, loc=(sx * 0.175, -0.40, 0.28), rot=ALONG_Y, color=IRON_DARK)
        # Beveled hex brass muzzle nut with true hollow bore at -Y fuel intake end
        p.ring(METAL, 0.038, 0.094, 0.095, segs=6, loc=(sx * 0.175, -0.47, 0.28), rot=ALONG_Y, color=BRASS_HI)
        p.cyl(METAL, 0.042, 0.042, 0.030, segs=6, loc=(sx * 0.175, -0.435, 0.28), rot=ALONG_Y, color=SOOT)
        # Curved copper bypass elbow feeding forward into thermal shroud
        p.rod(METAL, (sx * 0.175, -0.04, 0.28), (sx * 0.155, 0.14, 0.34), 0.036, segs=6, color=COPPER_HI)
        p.ring(METAL, 0.032, 0.056, 0.035, segs=6, loc=(sx * 0.165, 0.06, 0.31), rot=ALONG_Y, color=BRASS)

    # Central faceted octagonal forged-iron breech manifold + stepped steel collar
    p.cyl(METAL, 0.195, 0.180, 0.38, segs=8, loc=(0.0, -0.02, 0.33), rot=ALONG_Y, color=IRON)
    p.ring(METAL, 0.165, 0.218, 0.055, segs=8, loc=(0.0, 0.15, 0.33), rot=ALONG_Y, color=STEEL_WORN)
    p.ring(METAL, 0.165, 0.212, 0.045, segs=8, loc=(0.0, -0.18, 0.33), rot=ALONG_Y, color=IRON_MID)

    # Top knurled round brass pressure valve wheel seated low on chunky stepped collar (no tall stem!)
    p.cyl(METAL, 0.082, 0.072, 0.058, segs=8, loc=(0.0, -0.04, 0.510), color=IRON_MID)
    p.ring(METAL, 0.050, 0.086, 0.028, segs=8, loc=(0.0, -0.04, 0.542), color=COPPER)
    p.cyl(METAL, 0.122, 0.122, 0.044, segs=12, loc=(0.0, -0.04, 0.570), color=BRASS)
    for k in range(6):
        a = k * math.tau / 6.0
        p.box(METAL, (0.032, 0.022, 0.050),
              loc=(math.cos(a) * 0.120, -0.04 + math.sin(a) * 0.120, 0.570),
              rot=(0.0, 0.0, a), color=BRASS_HI)
    _hex_bolt(p, (0.0, -0.04, 0.598), r=0.030, h=0.024, color=STEEL_WORN)
    # Curved copper right-side bypass feed tube looping from breech into cooling shroud
    p.rod(METAL, (0.18, -0.06, 0.36), (0.27, 0.08, 0.42), 0.028, segs=6, color=COPPER_HI)
    p.rod(METAL, (0.27, 0.08, 0.42), (0.16, 0.26, 0.37), 0.028, segs=6, color=COPPER_HI)
    p.ring(METAL, 0.022, 0.046, 0.032, segs=6, loc=(0.265, 0.08, 0.415), rot=ALONG_Y, color=BRASS)

    # Tapered forward thermal barrel + 5 crisp spaced copper cooling fins (real air gaps!)
    p.cyl(METAL, 0.155, 0.098, 0.42, segs=8, loc=(0.0, 0.38, 0.33), rot=ALONG_Y, color=IRON_DARK)
    for idx, (y_fin, r_out) in enumerate([(0.20, 0.235), (0.275, 0.222), (0.35, 0.208), (0.425, 0.190), (0.50, 0.170)]):
        p.ring(METAL, 0.110, r_out, 0.034, segs=8, loc=(0.0, y_fin, 0.33), rot=ALONG_Y,
               color=COPPER if idx % 2 == 0 else COPPER_HI)

    # Chunky beveled hex brass emitter nut w/ deep hollow bore & glowing AMBER plasma throat
    p.ring(METAL, 0.066, 0.145, 0.105, segs=6, loc=(0.0, 0.615, 0.33), rot=ALONG_Y, color=BRASS)
    p.ring(METAL, 0.056, 0.112, 0.065, segs=8, loc=(0.0, 0.688, 0.33), rot=ALONG_Y, color=IRON_MID)
    p.cyl(METAL, 0.058, 0.058, 0.035, segs=8, loc=(0.0, 0.640, 0.33), rot=ALONG_Y, color=SOOT)
    # Radiant AMBER torch core & twin recessed side pilot slits
    p.cyl(AMBER_GLOW, 0.052, 0.024, 0.115, segs=8, loc=(0.0, 0.725, 0.33), rot=ALONG_Y)
    for sx in (-1.0, 1.0):
        p.box(AMBER_GLOW, (0.034, 0.24, 0.044), loc=(sx * 0.145, 0.36, 0.33))

    common.empty("SocketMuzzle", loc=(0.0, 0.78, 0.33), parent=root)


def build_glass_lance_spear(p, root):
    """Mind Glass piercing crystal lance spear (OLD WORKS — STRICT ZERO-BOLT — Board 2 TL):
    100% seamless carved petrol-jade stoneware + pale-bone carved ceramic tail fins + glazed
    bronze-ochre ceramic spacer + recessed #9DFF3C dorsal conduit + 3-shard sharp-faceted
    translucent crystal blade. ZERO bolts, ZERO rivets, ZERO screws, ZERO metal bands."""
    z0 = 0.28
    # Flared dark-slate stoneware pommel cup + sleek tapered petrol-jade shaft along +Y
    shaft_rows = [
        (-0.74, 0.092), (-0.70, 0.098), (-0.64, 0.062), (-0.54, 0.068),
        (-0.20, 0.088), (0.02, 0.102), (0.06, 0.132), (0.14, 0.138),
        (0.18, 0.122), (0.24, 0.126), (0.29, 0.112), (0.44, 0.072),
    ]
    shaft_cols = [
        SLATE_STONE, JADE_DARK, JADE_DEEP, JADE_MID,
        JADE_MID, JADE_DEEP, JADE_MID, JADE_LIGHT,
        OCHRE_GLAZE, OCHRE_WARM, JADE_DEEP,
    ]
    _lathe(p, CERAMIC, shaft_rows, shaft_cols, segs=8,
           mtx=common.mtx((0.0, 0.0, z0), rot=(-math.pi / 2.0, 0.0, 0.0)))

    # Recessed dark pommel cavity at rear (-Y)
    p.ring(CERAMIC, 0.055, 0.096, 0.045, segs=8, loc=(0.0, -0.74, z0), rot=ALONG_Y, color=SLATE_LIGHT)
    p.cyl(CERAMIC, 0.058, 0.058, 0.020, segs=8, loc=(0.0, -0.725, z0), rot=ALONG_Y, color=JADE_DARK)

    # Seamless beveled octagonal stoneware mid-collar + glazed bronze-ochre ceramic spacer band (ZERO rivets!)
    p.ring(CERAMIC, 0.095, 0.160, 0.110, segs=8, loc=(0.0, 0.10, z0), rot=ALONG_Y, color=JADE_MID)
    p.ring(CERAMIC, 0.095, 0.146, 0.058, segs=8, loc=(0.0, 0.215, z0), rot=ALONG_Y, color=OCHRE_GLAZE)
    p.ring(CERAMIC, 0.095, 0.132, 0.036, segs=8, loc=(0.0, 0.268, z0), rot=ALONG_Y, color=OCHRE_WARM)
    p.ring(CERAMIC, 0.090, 0.138, 0.036, segs=8, loc=(0.0, 0.008, z0), rot=ALONG_Y, color=JADE_DARK)
    # Carved stoneware architectural flutes along lower shaft (zero metal/bolts)
    for k in range(6):
        a = k * math.tau / 6.0 + math.pi / 6.0
        if math.sin(a) > 0.7:
            continue
        p.box(CERAMIC, (0.022, 0.36, 0.024),
              loc=(math.cos(a) * 0.088, -0.24, z0 + math.sin(a) * 0.088),
              rot=(0.0, a, 0.0), color=JADE_LIGHT)

    # Recessed glowing #9DFF3C dorsal conduit channel inlaid along the stoneware shaft
    p.box(CERAMIC, (0.068, 0.44, 0.032), loc=(0.0, -0.24, z0 + 0.088), color=JADE_DARK)
    p.box(CERAMIC, (0.036, 0.40, 0.024), loc=(0.0, -0.24, z0 + 0.100), color=ANCIENT_LIME)
    # Subtle twin incised side lime inlay pips near the collar
    for sx in (-1.0, 1.0):
        p.box(CERAMIC, (0.022, 0.14, 0.024), loc=(sx * 0.146, 0.10, z0), color=ANCIENT_LIME)

    # 3 sweeping carved pale-bone ceramic tail fins w/ stepped notches & beveled spines
    fin_pts = [
        (-0.22, 0.00), (0.14, 0.00), (0.20, 0.06), (0.04, 0.22),
        (-0.10, 0.20), (-0.14, 0.14), (-0.25, 0.17), (-0.28, 0.07),
    ]
    for k in range(3):
        a = k * math.tau / 3.0 + math.pi / 2.0
        fx, fz = math.cos(a), math.sin(a)
        fin_m = (
            Matrix.Translation((fx * 0.075, -0.44, z0 + fz * 0.075))
            @ Matrix.Rotation(a - math.pi / 2.0, 4, "Y")
            @ Matrix.Rotation(math.pi / 2.0, 4, "Y")
        )
        p.prism(CERAMIC, fin_pts, 0.030, matrix=fin_m, color=BONE_CERAMIC)
        # Beveled pale spine ridge along outer fin edge
        p.prism(CERAMIC, [(-0.18, 0.02), (0.10, 0.02), (0.02, 0.15), (-0.14, 0.12)], 0.042,
                matrix=fin_m, color=BONE_HI)

    # 3-shard asymmetric bold diamond-faceted crystal spearhead (saturated chartreuse-mint ARC_GLOW!)
    _diamond_shard(p, ARC_GLOW, 0.72, 0.135, 0.095, tail_frac=0.20,
                   mtx=common.mtx((0.0, 0.36, z0)))
    # Asymmetric upper & lower swept bold crystal side shards
    _diamond_shard(p, ARC_GLOW, 0.44, 0.092, 0.058, tail_frac=0.26,
                   mtx=common.mtx((0.068, 0.32, z0 + 0.018), rot=(0.04, 0.0, -0.24)))
    _diamond_shard(p, ARC_GLOW, 0.36, 0.080, 0.052, tail_frac=0.28,
                   mtx=common.mtx((-0.064, 0.34, z0 - 0.014), rot=(-0.03, 0.0, 0.27)))

    common.empty("SocketCore", loc=(0.0, 0.10, z0), parent=root)
    common.empty("SocketTip", loc=(0.0, 1.06, z0), parent=root)


def build_lift_pulse_coil(p, root):
    """Highdraft Roosts turbine lift-fan pulse coil (OLD WORKS — STRICT ZERO-BOLT per #190 — Board 2 TR):
    Wide octagonal stepped carved petrol-jade stoneware base, 4 monolithic beveled corner feet
    with carved keyways, deeply recessed dark circular well containing 12 pitched radial stoneware
    turbine vanes, glazed copper-ochre ceramic upper rim & cradle, glowing #8BF0D3/#9DFF3C updraft
    pulse ring + floating faceted icosahedral crystal core, and twin thick beveled overhead focus
    arches ending in circular emitter cups aimed at the crystal. ZERO bolts/rivets/pins."""
    # Stepped octagonal dark slate-petrol base plinth
    p.cyl(CERAMIC, 0.62, 0.59, 0.085, segs=8, loc=(0.0, 0.0, 0.0425), rot=(0.0, 0.0, math.pi / 8.0), color=SLATE_STONE)
    p.ring(CERAMIC, 0.45, 0.58, 0.22, segs=8, loc=(0.0, 0.0, 0.19), rot=(0.0, 0.0, math.pi / 8.0), color=JADE_MID)
    # Carved stoneware recessed well floor
    p.cyl(CERAMIC, 0.46, 0.46, 0.06, segs=12, loc=(0.0, 0.0, 0.085), color=JADE_DARK)

    # Glazed copper-ochre ceramic upper rim & carved inner channel lip (ZERO rivets!)
    p.ring(CERAMIC, 0.44, 0.59, 0.055, segs=8, loc=(0.0, 0.0, 0.315), rot=(0.0, 0.0, math.pi / 8.0), color=OCHRE_GLAZE)
    p.ring(CERAMIC, 0.46, 0.55, 0.035, segs=8, loc=(0.0, 0.0, 0.348), rot=(0.0, 0.0, math.pi / 8.0), color=OCHRE_WARM)

    # 4 monolithic beveled corner anchor feet with carved stoneware keyway slots (ZERO bolts!)
    for k in range(4):
        a = k * math.pi / 2.0 + math.pi / 4.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(CERAMIC, (0.24, 0.16, 0.115), loc=(fx * 0.56, fy * 0.56, 0.0575),
              rot=(0.0, 0.0, a), color=SLATE_STONE)
        p.box(CERAMIC, (0.14, 0.09, 0.045), loc=(fx * 0.58, fy * 0.58, 0.125),
              rot=(0.0, 0.0, a), color=JADE_LIGHT)
        # Carved dark keyway notch on outer foot
        p.box(CERAMIC, (0.04, 0.06, 0.065), loc=(fx * 0.67, fy * 0.67, 0.055),
              rot=(0.0, 0.0, a), color=JADE_DARK)

    # Stepped glazed ceramic central cradle hub inside the deeply recessed well
    p.cyl(CERAMIC, 0.16, 0.13, 0.16, segs=10, loc=(0.0, 0.0, 0.17), color=JADE_DEEP)
    p.ring(CERAMIC, 0.10, 0.16, 0.045, segs=10, loc=(0.0, 0.0, 0.265), color=OCHRE_GLAZE)
    p.cyl(CERAMIC, 0.105, 0.105, 0.03, segs=10, loc=(0.0, 0.0, 0.260), color=JADE_DARK)
    # Recessed #9DFF3C ancient-green carved rune ring inside cradle collar
    p.ring(CERAMIC, 0.115, 0.145, 0.026, segs=12, loc=(0.0, 0.0, 0.295), color=ANCIENT_LIME)

    # 14 crisp pitched radial carved stoneware turbine vanes inside the recessed well!
    for k in range(14):
        a = k * math.tau / 14.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(CERAMIC, (0.275, 0.054, 0.030),
              loc=(fx * 0.295, fy * 0.295, 0.185),
              rot=(math.radians(28.0), 0.0, a), color=BONE_CERAMIC if k % 2 == 0 else SLATE_LIGHT)
    # 8 seamless carved stoneware architectural flutes around outer octagon wall (ZERO bolts!)
    for k in range(8):
        a = k * math.tau / 8.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(CERAMIC, (0.034, 0.075, 0.175), loc=(fx * 0.545, fy * 0.545, 0.195),
              rot=(0.0, 0.0, a), color=JADE_DARK)
        p.box(CERAMIC, (0.022, 0.042, 0.135), loc=(fx * 0.556, fy * 0.556, 0.195),
              rot=(0.0, 0.0, a), color=JADE_LIGHT)

    # Glowing luminous updraft pulse ring seated around recessed inner well rim
    p.ring(ARC_GLOW, 0.39, 0.445, 0.048, segs=16, loc=(0.0, 0.0, 0.328))

    # Floating sharp-faceted icosahedral crystal core (flat faceted look)
    p.ico(ARC_GLOW, 0.135, subdiv=1, loc=(0.0, 0.0, 0.49))

    # Twin symmetric smoothly arched beveled overhead stoneware focus arms (ZERO squared elbows, ZERO bolts!)
    for sx in (-1.0, 1.0):
        pts = [
            Vector((sx * 0.50, 0.0, 0.31)),
            Vector((sx * 0.54, 0.0, 0.44)),
            Vector((sx * 0.48, 0.0, 0.57)),
            Vector((sx * 0.37, 0.0, 0.65)),
            Vector((sx * 0.24, 0.0, 0.62)),
        ]
        for a_pt, b_pt in zip(pts, pts[1:]):
            p.beam(CERAMIC, a_pt, b_pt, 0.068, 0.084, color=SLATE_STONE)
        # Smooth octagonal carved ceramic collar sleeves blending the arch curve (zero boxy elbows!)
        for pt in pts[1:-1]:
            p.cyl(CERAMIC, 0.052, 0.052, 0.094, segs=8, loc=tuple(pt), rot=ALONG_Y, color=JADE_MID)
        # Tapered circular carved stoneware emitter cup aimed at the floating crystal
        cup_rot = (0.0, sx * math.radians(-118.0), 0.0)
        p.ring(CERAMIC, 0.042, 0.082, 0.072, segs=8, loc=(sx * 0.220, 0.0, 0.600), rot=cup_rot, color=OCHRE_GLAZE)
        p.cyl(ARC_GLOW, 0.044, 0.028, 0.032, segs=8, loc=(sx * 0.196, 0.0, 0.582), rot=cup_rot)

    common.empty("SocketCore", loc=(0.0, 0.0, 0.49), parent=root)


def build_quake_knock_hammer(p, root):
    """Waking seismic pneumatic pile-driver knock hammer (Fleet — Board 2 BR):
    Heavy octagonal bolted steel-and-iron breaker base collar with 4 copper-oxblood bumper lugs
    and 4 recessed glowing amber shock-vent slots, central machined steel hydraulic piston,
    twin copper guide rods with stepped brass bushings, massive chamfered weathered-iron striker
    head with bolted front/rear steel armor plates + 8 rivets + oxblood side yokes, and radiant
    faceted warm-amber shock crystal on stepped anvil crown."""
    # Heavy octagonal breaker anvil base collar + stepped steel flange
    p.cyl(METAL, 0.56, 0.50, 0.15, segs=8, loc=(0.0, 0.0, 0.075), rot=(0.0, 0.0, math.pi / 8.0), color=IRON)
    p.ring(METAL, 0.42, 0.55, 0.065, segs=8, loc=(0.0, 0.0, 0.175), rot=(0.0, 0.0, math.pi / 8.0), color=STEEL_WORN)
    # 4 projecting chamfered copper-oxblood corner bumper lugs + anchor bolts
    for k in range(4):
        a = k * math.pi / 2.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.22, 0.15, 0.165), loc=(fx * 0.49, fy * 0.49, 0.0825), rot=(0.0, 0.0, a), color=OXBLOOD)
        _hex_bolt(p, (fx * 0.53, fy * 0.53, 0.176), r=0.028, h=0.028, color=BRASS)
    # 4 recessed glowing amber shock-vent slots framed by dark iron bezel lips
    for k in range(4):
        a = k * math.pi / 2.0 + math.pi / 4.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.055, 0.19, 0.115), loc=(fx * 0.46, fy * 0.46, 0.095), rot=(0.0, 0.0, a), color=IRON_DARK)
        p.box(AMBER_GLOW, (0.042, 0.135, 0.068), loc=(fx * 0.485, fy * 0.485, 0.095), rot=(0.0, 0.0, a))

    # Central machined steel hydraulic piston shaft with stepped wiper ring
    p.cyl(METAL, 0.165, 0.165, 0.56, segs=10, loc=(0.0, 0.0, 0.45), color=STEEL_WORN)
    p.ring(METAL, 0.155, 0.215, 0.065, segs=10, loc=(0.0, 0.0, 0.24), color=IRON_MID)
    p.ring(METAL, 0.155, 0.205, 0.050, segs=10, loc=(0.0, 0.0, 0.66), color=IRON_DARK)

    # Twin copper hydraulic guide columns with 3 stepped brass bushings each
    for sx in (-0.33, 0.33):
        p.cyl(METAL, 0.072, 0.072, 0.62, segs=8, loc=(sx, 0.0, 0.46), color=COPPER)
        for rz in (0.26, 0.46, 0.65):
            p.ring(METAL, 0.068, 0.112, 0.055, segs=8, loc=(sx, 0.0, rz), color=BRASS)

    # Massive overhanging chamfered weathered-iron striker head block
    p.prism(METAL, _chamfer_rect(0.88, 0.50, 0.07), 0.35,
            matrix=common.mtx((0.0, 0.0, 0.89)), color=IRON_MID)
    # Oxblood structural side yoke frames + recessed dark-steel side anvil pads
    for sx in (-1.0, 1.0):
        p.box(METAL, (0.12, 0.44, 0.30), loc=(sx * 0.42, 0.0, 0.89), color=OXBLOOD)
        p.box(METAL, (0.06, 0.32, 0.20), loc=(sx * 0.48, 0.0, 0.89), color=IRON_DARK)
    # Front & rear bolted weathered-steel striker armor plates w/ 4 corner hex rivets each
    for sy in (-1.0, 1.0):
        p.box(METAL, (0.68, 0.055, 0.27), loc=(0.0, sy * 0.255, 0.89), color=STEEL_WORN)
        for rx in (-0.27, 0.27):
            for rz in (0.79, 0.99):
                _hex_bolt(p, (rx, sy * 0.292, rz), rot=ALONG_Y, r=0.026, h=0.024, color=IRON_DARK)

    # Stepped anvil cap + brass socket collar cradling faceted warm-amber shock crystal
    p.prism(METAL, _chamfer_rect(0.60, 0.44, 0.06), 0.085,
            matrix=common.mtx((0.0, 0.0, 1.095)), color=IRON)
    p.ring(METAL, 0.12, 0.20, 0.065, segs=8, loc=(0.0, 0.0, 1.155), color=BRASS)
    p.ico(AMBER_GLOW, 0.155, subdiv=1, loc=(0.0, 0.0, 1.24))

    common.empty("SocketImpact", loc=(0.0, 0.0, 0.0), parent=root)
    common.empty("SocketCore", loc=(0.0, 0.0, 1.24), parent=root)


def build_scrap_rocket_pod(p, root):
    """Spillway Works 2x2 quad homing scrap rocket rack pod (Fleet — Board 1 BL):
    Bolted chamfered dark-iron base plinth, riveted oxblood lower cradle, heavy tilted notched
    sheet-iron front blast shield with 4 domed bolts, 2x2 quad cluster of hollow octagonal
    oxidized verdigris-copper launch tubes with recessed bores, brass rear nozzles & peeking
    warheads, twin bolted copper-rust clamping yokes with corner hex bolts, and side-mounted
    beveled antique-brass junction box with recessed dark slot."""
    # Bolted chamfered dark-iron base plinth
    p.prism(METAL, _chamfer_rect(0.56, 0.66, 0.07), 0.10,
            matrix=common.mtx((0.0, -0.02, 0.05)), color=IRON)
    for sx in (-0.21, 0.21):
        for sy in (-0.26, 0.22):
            _hex_bolt(p, (sx, sy, 0.11), r=0.024, h=0.024, color=STEEL_WORN)
        # Riveted oxblood lower cradle arms
        p.box(METAL, (0.09, 0.48, 0.22), loc=(sx * 1.08, -0.04, 0.20), color=OXBLOOD)
        for sy in (-0.18, 0.10):
            _hex_bolt(p, (sx * 1.28, sy, 0.20), rot=ALONG_X, r=0.022, h=0.020, color=BRASS)

    # 2x2 quad tilted octagonal verdigris-copper hollow launch tubes
    tilt = math.radians(15.0)
    tilt_m = Matrix.Translation((0.0, 0.02, 0.45)) @ Matrix.Rotation(tilt, 4, "X")
    offsets = [(-0.142, -0.132), (0.142, -0.132), (-0.142, 0.132), (0.142, 0.132)]
    for ox, oz in offsets:
        tube_m = tilt_m @ Matrix.Translation((ox, 0.0, oz)) @ Matrix.Rotation(math.pi / 2.0, 4, "X")
        # Single continuous hollow octagonal verdigris-copper tube (zero coplanar seam!)
        p.ring(METAL, 0.080, 0.110, 0.68, segs=8, loc=tuple(tube_m.translation),
               rot=tuple(tube_m.to_euler()), color=VERDIGRIS_TUBE)
        # Beveled oxidized muzzle lip collar (non-coplanar radii!)
        lip_m = tilt_m @ Matrix.Translation((ox, 0.305, oz)) @ Matrix.Rotation(math.pi / 2.0, 4, "X")
        p.ring(METAL, 0.084, 0.122, 0.068, segs=8, loc=tuple(lip_m.translation),
               rot=tuple(lip_m.to_euler()), color=VERDIGRIS_HI)
        # Recessed dark bore backing & brass rear exhaust nozzle ring
        back_m = tilt_m @ Matrix.Translation((ox, -0.355, oz)) @ Matrix.Rotation(math.pi / 2.0, 4, "X")
        p.ring(METAL, 0.062, 0.098, 0.065, segs=8, loc=tuple(back_m.translation),
               rot=tuple(back_m.to_euler()), color=BRASS)
        plug_m = tilt_m @ Matrix.Translation((ox, 0.18, oz)) @ Matrix.Rotation(math.pi / 2.0, 4, "X")
        p.cyl(METAL, 0.076, 0.076, 0.05, segs=8, loc=tuple(plug_m.translation),
              rot=tuple(plug_m.to_euler()), color=SOOT)
        # Peeking stubby seeker warhead nose inside hollow muzzle
        nose_m = tilt_m @ Matrix.Translation((ox, 0.295, oz)) @ Matrix.Rotation(math.pi / 2.0, 4, "X")
        p.cyl(METAL, 0.058, 0.028, 0.135, segs=8, loc=tuple(nose_m.translation),
              rot=tuple(nose_m.to_euler()), color=BONE)
        tip_pos = tilt_m @ Vector((ox, 0.375, oz))
        p.ico(AMBER_GLOW, 0.036, subdiv=1, loc=tuple(tip_pos))

    # Heavy tilted notched front sheet-iron blast shield w/ 4 domed corner bolts
    shield_m = tilt_m @ Matrix.Translation((0.0, 0.29, 0.0)) @ Matrix.Rotation(math.pi / 2.0, 4, "X")
    p.prism(METAL, _chamfer_rect(0.58, 0.54, 0.075), 0.042, matrix=shield_m, color=IRON_MID)
    for sx in (-0.23, 0.23):
        for sz in (-0.21, 0.21):
            bp = tilt_m @ Vector((sx, 0.325, sz))
            _hex_bolt(p, tuple(bp), rot=(tilt + math.pi / 2.0, 0.0, 0.0), r=0.025, h=0.024, color=STEEL_WORN)

    # Twin heavy bolted copper-rust rectangular clamping yokes w/ 8 corner hex bolts
    for yy in (-0.16, 0.12):
        ym = tilt_m @ Matrix.Translation((0.0, yy, 0.0)) @ Matrix.Rotation(math.pi / 2.0, 4, "X")
        p.prism(METAL, _chamfer_rect(0.56, 0.52, 0.05), 0.085, matrix=ym, color=COPPER)
        for sx in (-0.26, 0.26):
            for sz in (-0.22, 0.22):
                bp = tilt_m @ Vector((sx, yy, sz))
                _hex_bolt(p, tuple(bp), rot=(0.0, math.pi / 2.0, 0.0), r=0.022, h=0.045, color=IRON_DARK)

    # Side-mounted prominent beveled antique-brass junction box w/ recessed dark slot & 4 corner pins
    box_m = tilt_m @ Matrix.Translation((0.335, 0.00, 0.01)) @ Matrix.Rotation(math.pi / 2.0, 4, "Y")
    p.prism(METAL, _chamfer_rect(0.24, 0.30, 0.030), 0.095, matrix=box_m, color=BRASS_HI)
    slot_p = tilt_m @ Vector((0.388, 0.00, 0.01))
    p.box(METAL, (0.024, 0.16, 0.056), loc=tuple(slot_p), rot=(tilt, 0.0, 0.0), color=SOOT)
    for dy in (-0.105, 0.105):
        for dz in (-0.075, 0.075):
            pp = tilt_m @ Vector((0.388, dy, 0.01 + dz))
            _hex_bolt(p, tuple(pp), rot=ALONG_X, r=0.016, h=0.018, color=IRON_DARK)

    common.empty("SocketMuzzle", loc=(0.0, 0.44, 0.56), parent=root)


def build_silo_battery_missile(p, root):
    """Fleet Surplus orbital barrage silo missile (Fleet — Board 1 BR):
    Upright ~3:1 riveted oxblood-copper missile on hollow dark-iron nozzle bell w/ glowing AMBER
    exhaust throat, 4 thick beveled riveted gunmetal tail fins, two-tier riveted oxblood-copper
    fuselage w/ vertical seam strakes, 3 thick projecting riveted antique-brass/copper beacon
    collars, paneled dark-iron conical nosecone, and sharp fluted satin-brass warhead tip."""
    # Hollow forged-iron thruster nozzle bell & recessed glowing AMBER throat
    p.ring(METAL, 0.155, 0.235, 0.15, segs=12, loc=(0.0, 0.0, 0.075), color=IRON, taper=0.045)
    p.cyl(METAL, 0.16, 0.16, 0.04, segs=12, loc=(0.0, 0.0, 0.12), color=SOOT)
    p.cyl(AMBER_GLOW, 0.125, 0.095, 0.085, segs=10, loc=(0.0, 0.0, 0.065))

    # 4 thick beveled riveted gunmetal-steel tail fins w/ bold outer edge bevels & brass root rivets
    fin_pts = [(0.16, 0.04), (0.43, 0.05), (0.43, 0.24), (0.29, 0.44), (0.16, 0.45)]
    for k in range(4):
        a = k * math.pi / 2.0
        fm = Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(math.pi / 2.0, 4, "X")
        p.prism(METAL, fin_pts, 0.058, matrix=fm, color=IRON)
        # Beveled outer steel edge cap & brass root rivets
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.062, 0.072, 0.20), loc=(fx * 0.422, fy * 0.422, 0.145), rot=(0.0, 0.0, a), color=STEEL_WORN)
        for rz in (0.14, 0.30):
            _hex_bolt(p, (fx * 0.29, fy * 0.29, rz), rot=(math.pi / 2.0, 0.0, a), r=0.020, h=0.076, color=BRASS_HI)

    # Two-tier cylindrical riveted oxblood-copper fuselage + dark-iron conical nosecone (continuous lathe)
    body_rows = [
        (0.14, 0.205), (0.22, 0.225), (0.56, 0.232), (0.60, 0.215),
        (0.64, 0.226), (0.94, 0.214), (0.98, 0.205), (1.22, 0.105),
    ]
    body_cols = [
        IRON_DARK, OXBLOOD, OXBLOOD_DARK, COPPER,
        OXBLOOD, IRON_MID, IRON,
    ]
    _lathe(p, METAL, body_rows, body_cols, segs=12)

    # Vertical overlapping armor seam strakes along fuselage & nosecone
    for k in range(4):
        a = k * math.pi / 2.0 + math.pi / 4.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.036, 0.045, 0.72), loc=(fx * 0.226, fy * 0.226, 0.56), rot=(0.0, 0.0, a), color=OXBLOOD_DARK)
        p.rod(METAL, (fx * 0.205, fy * 0.205, 0.99), (fx * 0.105, fy * 0.105, 1.22), 0.020, segs=5, color=STEEL_WORN)

    # 3 thick projecting riveted brass/copper beacon collars (bottom, mid, heavy upper shoulder)
    for rz, r_out, depth, col in (
        (0.24, 0.268, 0.065, COPPER),
        (0.60, 0.275, 0.075, BRASS),
        (0.96, 0.270, 0.088, BRASS_HI),
    ):
        p.ring(METAL, 0.205, r_out, depth, segs=12, loc=(0.0, 0.0, rz), color=col)
        for k in range(6):
            a = k * math.tau / 6.0
            _hex_bolt(p, (math.cos(a) * r_out, math.sin(a) * r_out, rz),
                      rot=(0.0, math.pi / 2.0, a), r=0.018, h=0.022, color=IRON_DARK)

    # Narrow non-emissive beveled satin-brass collar ring (NB3!) + sharp faceted satin-brass warhead tip
    p.ring(METAL, 0.092, 0.128, 0.048, segs=12, loc=(0.0, 0.0, 1.235), color=BRASS)
    p.cyl(METAL, 0.108, 0.016, 0.22, segs=6, loc=(0.0, 0.0, 1.365), color=BRASS_HI)

    common.empty("SocketCore", loc=(0.0, 0.0, 0.66), parent=root)
    common.empty("SocketNose", loc=(0.0, 0.0, 1.48), parent=root)


# --- Preserved VFX builders (never exported unless --only all) ---
def build_ordnance_lobber_mortar(p, root):
    p.cyl(METAL, 0.32, 0.54, 0.32, segs=12, loc=(0.0, 0.0, -0.20), color=IRON)
    p.cyl(METAL, 0.535, 0.52, 0.36, segs=12, loc=(0.0, 0.0, 0.11), color=OXBLOOD)
    p.cyl(METAL, 0.515, 0.25, 0.28, segs=12, loc=(0.0, 0.0, 0.41), color=IRON)
    p.ring(METAL, 0.50, 0.60, 0.11, segs=12, loc=(0.0, 0.0, 0.04), color=COPPER)
    for k in range(6):
        a = k * math.tau / 6.0
        p.box(METAL, (0.11, 0.08, 0.48), loc=(math.cos(a) * 0.52, math.sin(a) * 0.52, 0.11), rot=(0.0, 0.0, a), color=STEEL_WORN)
    p.ring(METAL, 0.36, 0.44, 0.16, segs=12, loc=(0.0, 0.0, -0.52), color=IRON)
    for k in range(4):
        a = k * math.pi / 2.0
        p.box(METAL, (0.32, 0.06, 0.32), loc=(math.cos(a) * 0.25, math.sin(a) * 0.25, -0.47), rot=(0.0, 0.0, a), color=STEEL_WORN)
    p.cyl(HAZARD_GLOW, 0.24, 0.10, 0.16, segs=10, loc=(0.0, 0.0, 0.62))
    common.empty("SocketCenter", loc=(0.0, 0.0, 0.0), parent=root)


def build_ordnance_sticky_satchel(p, root):
    p.cyl(METAL, 0.34, 0.30, 0.20, segs=8, loc=(0.0, 0.0, 0.0), color=IRON)
    p.ring(METAL, 0.24, 0.36, 0.08, segs=8, loc=(0.0, 0.0, -0.02), color=OXBLOOD)
    p.ico(AMBER_GLOW, 0.13, subdiv=1, loc=(0.0, 0.0, 0.15))
    common.empty("SocketCenter", loc=(0.0, 0.0, 0.0), parent=root)
    common.empty("SocketCore", loc=(0.0, 0.0, 0.16), parent=root)


def build_boss_shutter_vent(p, root):
    p.box(METAL, (1.56, 0.24, 0.34), loc=(0.0, -0.48, 0.17), color=IRON)
    p.box(METAL, (1.56, 0.24, 0.34), loc=(0.0, 0.48, 0.17), color=IRON)
    p.box(HAZARD_GLOW, (0.96, 0.66, 0.18), loc=(0.0, 0.0, 0.18))
    common.empty("SocketCore", loc=(0.0, 0.0, 0.32), parent=root)


# (subdir, builder, ground, allow_hazard, polish_opts)
ASSETS = {
    "act_cutting_torch_nozzle": (
        "actives", build_cutting_torch_nozzle, True, False,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.46, "ao_reach": 0.28, "edge": 0.0},
    ),
    "act_glass_lance_spear": (
        "actives", build_glass_lance_spear, True, False,
        {
            "detail": 1, "bevel": 0.0, "sharp_angle": 54.0, "ao_strength": 0.42, "ao_reach": 0.28, "edge": 0.0,
            "bake_keep": (common.rgba(ANCIENT_LIME)[:3],),
        },
    ),
    "act_lift_pulse_coil": (
        "actives", build_lift_pulse_coil, True, False,
        {
            "detail": 1, "bevel": 0.0, "sharp_angle": 52.0, "ao_strength": 0.46, "ao_reach": 0.30, "edge": 0.0,
            "bake_keep": (common.rgba(ANCIENT_LIME)[:3],),
        },
    ),
    "act_quake_knock_hammer": (
        "actives", build_quake_knock_hammer, True, False,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.48, "ao_reach": 0.30, "edge": 0.0},
    ),
    "act_scrap_rocket_pod": (
        "actives", build_scrap_rocket_pod, True, False,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 48.0, "ao_strength": 0.46, "ao_reach": 0.28, "edge": 0.0},
    ),
    "act_silo_battery_missile": (
        "actives", build_silo_battery_missile, True, False,
        {"detail": 1, "bevel": 0.0, "sharp_angle": 50.0, "ao_strength": 0.46, "ao_reach": 0.30, "edge": 0.0},
    ),
    "ordnance_lobber_mortar": (
        "vfx", build_ordnance_lobber_mortar, False, True,
        {"detail": 1, "bevel": 0.008, "bevel_min": 0.10, "ao_strength": 0.36, "ao_reach": 0.30, "edge": 0.0},
    ),
    "ordnance_sticky_satchel": (
        "vfx", build_ordnance_sticky_satchel, False, False,
        {"detail": 1, "bevel": 0.006, "bevel_min": 0.06, "ao_strength": 0.34, "ao_reach": 0.24, "edge": 0.0},
    ),
    "boss_shutter_vent": (
        "vfx", build_boss_shutter_vent, True, True,
        {"detail": 1, "bevel": 0.009, "bevel_min": 0.10, "ao_strength": 0.36, "ao_reach": 0.30, "edge": 0.0},
    ),
}


def build_one(name):
    subdir, builder, ground, allow_hazard, pol_opts = ASSETS[name]
    common.reset()
    _register_slots()
    polish.enable(**pol_opts)
    root = common.empty(name)
    part = Part(name + "_mesh")
    builder(part, root)
    if not allow_hazard:
        assert HAZARD_GLOW not in part.slots, f"{name}: friendly asset must not use HAZARD material"
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    obj = part.to_object(parent=root)
    if ground:
        _ground_root(root)
    _add_box_uv(obj, scale=1.0)

    tris = common.tris(obj)
    verts = len(obj.data.vertices)
    draws = len(obj.data.materials)
    lo = [min((obj.matrix_world @ v.co)[i] for v in obj.data.vertices) for i in range(3)]
    hi = [max((obj.matrix_world @ v.co)[i] for v in obj.data.vertices) for i in range(3)]
    dims = [hi[i] - lo[i] for i in range(3)]
    rad = common.max_radius(obj)
    print(f"TOM3 {subdir:7s} {name:26s} {tris:4d}T {verts:4d}V {draws}D "
          f"size=({dims[0]:.2f},{dims[1]:.2f},{dims[2]:.2f})m r={rad:.2f}m minZ={lo[2]:.4f}")
    assert tris <= TRIS_CAP, f"{name}: {tris} tris exceeds {TRIS_CAP}"
    assert verts <= VERTS_CAP, f"{name}: {verts} verts exceeds {VERTS_CAP}"
    assert draws <= DRAWS_CAP, f"{name}: {draws} draws exceeds {DRAWS_CAP}"
    if ground:
        assert abs(lo[2]) < 1e-3, f"{name}: min Z {lo[2]} not grounded at 0"
    return root, obj, lo, hi


def _parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = {"out_dir": None, "render": None, "only": "actives"}
    i = 0
    while i < len(argv):
        if argv[i] == "--out-dir" and i + 1 < len(argv):
            opts["out_dir"] = argv[i + 1]
            i += 2
        elif argv[i] == "--render" and i + 1 < len(argv):
            opts["render"] = argv[i + 1]
            i += 2
        elif argv[i] == "--only" and i + 1 < len(argv):
            opts["only"] = argv[i + 1]
            i += 2
        else:
            i += 1
    return opts


def _selected_names(only):
    if only == "all":
        return list(ASSETS.keys())
    return [k for k, v in ASSETS.items() if v[0] == only]


def _render_contact_sheets(render_dir, names):
    os.makedirs(render_dir, exist_ok=True)
    yaws = (35, 125, 215, 305)
    group_rows = {}
    for name in names:
        subdir = ASSETS[name][0]
        root, obj, lo, hi = build_one(name)
        center = [(lo[i] + hi[i]) * 0.5 for i in range(3)]
        span = max(hi[i] - lo[i] for i in range(3))
        dist = max(1.8, span * 2.25)
        ground_z = lo[2] - 0.02
        views = [("iso", dist, math.radians(26.0), 34.0, (420, 340))]
        sheet = common.render_turntable(
            root, name, render_dir, views,
            ground_z=ground_z, target=center, yaws=yaws,
        )
        group_rows.setdefault(subdir, []).append(sheet)
    for grp, sheets in group_rows.items():
        combined = os.path.join(render_dir, f"tom3_{grp}_contact_sheet.png")
        subprocess.run(
            ["montage", *sheets, "-tile", "1x", "-geometry", "+0+6",
             "-background", "#242a28", combined],
            check=True,
        )
        print("COMBINED_SHEET", combined)


def main():
    opts = _parse_args()
    names = _selected_names(opts["only"])
    if opts["render"]:
        _render_contact_sheets(opts["render"], names)
        return
    for name in names:
        subdir = ASSETS[name][0]
        root, _, _, _ = build_one(name)
        if opts["out_dir"]:
            out_dir = opts["out_dir"]
        else:
            out_dir = os.path.join(common.MODELS, subdir)
        os.makedirs(out_dir, exist_ok=True)
        common.export(root, os.path.join(out_dir, name + ".glb"))


if __name__ == "__main__":
    main()
