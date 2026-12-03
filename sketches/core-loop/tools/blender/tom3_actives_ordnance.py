"""ToM Wave-3 Actives, Ordnance & Boss Shutter Vent 3D GLBs.

Nine closed, watertight, UV2-baked graphic-novel GLBs within the `prop` budget class
(<= 2000 tris, <= 4600 verts, <= 2 draws), strictly using canon src/core/palette.gd hexes
(ZERO HAZARD #ff5a3c on all 6 friendly actives and friendly ordnance_sticky_satchel):

  assets/models/actives/ (6 friendly active skills):
    1. act_cutting_torch_nozzle.glb  - Redjaw Workshops oxy-slag plate-cutting torch nozzle
    2. act_glass_lance_spear.glb     - Mind Glass faceted crystalline piercing lance spear
    3. act_lift_pulse_coil.glb       - Highdraft Roosts turbine lift-fan pulse coil
    4. act_quake_knock_hammer.glb    - Waking seismic pneumatic pile-driver knock hammer
    5. act_scrap_rocket_pod.glb      - Spillway Works 2x2 quad homing scrap rocket rack pod
    6. act_silo_battery_missile.glb  - Fleet Surplus orbital barrage silo artillery missile

  assets/models/vfx/ (3 ordnance & boss weak-point props):
    7. ordnance_lobber_mortar.glb    - Hostile ribbed finned mortar shell (0.75 m radius, centered)
    8. ordnance_sticky_satchel.glb   - Friendly Kest clamped demolition satchel puck (centered)
    9. boss_shutter_vent.glb         - Boss shuttered reactor-vent weak-point housing (grounded)

Run headless:
  blender -b --factory-startup --python-exit-code 1 -P tom3_actives_ordnance.py [-- --out-dir DIR] [-- --render DIR]
"""
import math
import os
import subprocess
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))

import common
import palette_gd
import polish
from common import Part

BONE = palette_gd.HEX["SAND"]
SANDSTONE = palette_gd.HEX["SANDSTONE"]
RUST = palette_gd.HEX["RUST"]
COPPER = palette_gd.HEX["COPPER"]
CHARCOAL = palette_gd.HEX["CHARCOAL"]
VERDIGRIS = palette_gd.HEX["VERDIGRIS"]
AMBER = palette_gd.HEX["AMBER"]
MINT = palette_gd.HEX["ARC"]
BRASS = palette_gd.HEX["BRASS"]
STEEL = palette_gd.HEX["STEEL"]
ICE = palette_gd.HEX["ICE"]
HAZARD = palette_gd.HEX["HAZARD"]

METAL = "hydraulic"
ARC_GLOW = "field"
AMBER_GLOW = "cons_amber_rim"
HAZARD_GLOW = "hazard_core"

TRIS_CAP = 2000
VERTS_CAP = 4600
DRAWS_CAP = 2

ALONG_X = (0.0, math.pi / 2.0, 0.0)
ALONG_Y = (math.pi / 2.0, 0.0, 0.0)


def _register_slots():
    common.SLOTS[METAL] = {"vc": True, "rough": 0.36, "metal": 0.56}
    common.SLOTS[ARC_GLOW] = {"color": MINT, "rough": 0.28, "metal": 0.10, "emit": 1.45}
    common.SLOTS[AMBER_GLOW] = {"color": AMBER, "rough": 0.30, "metal": 0.14, "emit": 1.35}
    common.SLOTS[HAZARD_GLOW] = {"color": HAZARD, "rough": 0.28, "metal": 0.12, "emit": 1.85}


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


def build_cutting_torch_nozzle(p, root):
    """Redjaw Workshops plate-cutting torch nozzle: heavy mounting clamp sled, twin copper
    fuel-line manifolds, ribbed octagonal thermal shroud, bone ceramic collar, and glowing
    AMBER #e5a044 plasma-torch nozzle throat & pilot vents (zero HAZARD)."""
    # Mounting sled base
    p.box(METAL, (0.50, 0.58, 0.10), loc=(0.0, -0.06, 0.05), color=CHARCOAL)
    for sx in (-0.20, 0.20):
        p.box(METAL, (0.09, 0.44, 0.22), loc=(sx, -0.06, 0.18), color=RUST)
        # Rear fuel valve cylinder
        p.cyl(METAL, 0.075, 0.075, 0.36, segs=8, loc=(sx, -0.34, 0.26), rot=ALONG_Y, color=COPPER)
        p.ring(METAL, 0.065, 0.095, 0.05, segs=8, loc=(sx, -0.48, 0.26), rot=ALONG_Y, color=BRASS)
        # Curved fuel manifold elbow into shroud
        p.rod(METAL, (sx, -0.18, 0.26), (sx * 0.72, 0.08, 0.34), 0.042, segs=6, color=COPPER)

    # Central octagonal breech & thermal barrel along +Y
    p.cyl(METAL, 0.19, 0.17, 0.42, segs=8, loc=(0.0, 0.04, 0.32), rot=ALONG_Y, color=CHARCOAL)
    p.cyl(METAL, 0.17, 0.12, 0.36, segs=8, loc=(0.0, 0.40, 0.32), rot=ALONG_Y, color=RUST)

    # Ribbed copper cooling fins around barrel
    for y in (0.14, 0.26, 0.38):
        p.ring(METAL, 0.14, 0.23, 0.05, segs=8, loc=(0.0, y, 0.32), rot=ALONG_Y, color=COPPER)

    # Ceramic bone thermal guard collar & steel nozzle tip
    p.ring(METAL, 0.10, 0.16, 0.08, segs=8, loc=(0.0, 0.54, 0.32), rot=ALONG_Y, color=BONE)
    p.cyl(METAL, 0.11, 0.075, 0.14, segs=8, loc=(0.0, 0.64, 0.32), rot=ALONG_Y, color=STEEL)

    # Top brass regulator dial
    p.cyl(METAL, 0.08, 0.08, 0.07, segs=8, loc=(0.0, -0.06, 0.52), color=BRASS)

    # Glowing AMBER torch bore & side pilot slits
    p.cyl(AMBER_GLOW, 0.055, 0.042, 0.10, segs=8, loc=(0.0, 0.71, 0.32), rot=ALONG_Y)
    for sx in (-1.0, 1.0):
        p.box(AMBER_GLOW, (0.04, 0.22, 0.055), loc=(sx * 0.16, 0.36, 0.32))

    common.empty("SocketMuzzle", loc=(0.0, 0.76, 0.32), parent=root)


def build_glass_lance_spear(p, root):
    """Mind Glass piercing crystal lance spear: aerodynamic crystalline MINT #8bf0d3 blade
    head, brass-and-charcoal magnetic sabot collar, fluted verdigris shaft, and 3 swept
    tail stabilizer fins (grounded along +Y, zero HAZARD)."""
    # Low-profile cradle feet under sabot collar so grounded silhouette stays clean
    z0 = 0.26
    # Fluted shaft core along +Y
    p.cyl(METAL, 0.075, 0.095, 0.66, segs=8, loc=(0.0, -0.22, z0), rot=ALONG_Y, color=VERDIGRIS)
    p.cyl(METAL, 0.095, 0.065, 0.32, segs=8, loc=(0.0, 0.26, z0), rot=ALONG_Y, color=CHARCOAL)

    # Magnetic sabot collar & brass tuning rings
    p.ring(METAL, 0.085, 0.155, 0.14, segs=8, loc=(0.0, 0.08, z0), rot=ALONG_Y, color=CHARCOAL)
    for y in (-0.02, 0.18):
        p.ring(METAL, 0.085, 0.135, 0.05, segs=8, loc=(0.0, y, z0), rot=ALONG_Y, color=BRASS)

    # 3 swept stabilizer vanes at tail
    for k in range(3):
        a = k * math.tau / 3.0 + math.pi / 2.0
        fx, fz = math.cos(a), math.sin(a)
        p.box(METAL, (0.04, 0.34, 0.19),
              loc=(fx * 0.15, -0.44, z0 + fz * 0.15),
              rot=(0.0, a - math.pi / 2.0, 0.0), color=COPPER)
    # Tail end-cap
    p.cyl(METAL, 0.04, 0.075, 0.14, segs=8, loc=(0.0, -0.60, z0), rot=ALONG_Y, color=STEEL)

    # Faceted Mind-Glass spearhead blade (MINT ARC_GLOW)
    p.cyl(ARC_GLOW, 0.115, 0.015, 0.56, segs=4, loc=(0.0, 0.68, z0),
          rot=(math.pi / 2.0, math.pi / 4.0, 0.0))
    # Crystal shoulder barbs
    for sx in (-1.0, 1.0):
        p.box(ARC_GLOW, (0.14, 0.24, 0.05), loc=(sx * 0.11, 0.42, z0),
              rot=(0.0, 0.0, sx * math.radians(-20.0)))
    # Core spine crystal strip
    p.box(ARC_GLOW, (0.055, 0.28, 0.055), loc=(0.0, -0.18, z0 + 0.09))

    common.empty("SocketCore", loc=(0.0, 0.08, z0), parent=root)
    common.empty("SocketTip", loc=(0.0, 0.96, z0), parent=root)


def build_lift_pulse_coil(p, root):
    """Highdraft Roosts turbine lift-fan pulse coil: heavy circular verdigris intake shroud,
    4 bolted deck feet, 6 pitched bone-and-brass impeller blades, overhead arch guard, and
    glowing MINT #8bf0d3 updraft pulse coil ring + emitter dome (zero HAZARD)."""
    # Outer intake shroud ring
    p.ring(METAL, 0.44, 0.56, 0.26, segs=12, loc=(0.0, 0.0, 0.17), color=VERDIGRIS)
    p.ring(METAL, 0.48, 0.59, 0.07, segs=12, loc=(0.0, 0.0, 0.06), color=CHARCOAL)
    p.ring(METAL, 0.45, 0.57, 0.06, segs=12, loc=(0.0, 0.0, 0.30), color=COPPER)

    # 4 bolted deck feet
    for k in range(4):
        a = k * math.pi / 2.0 + math.pi / 4.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.24, 0.13, 0.12), loc=(fx * 0.56, fy * 0.56, 0.06),
              rot=(0.0, 0.0, a), color=STEEL)

    # Central copper dynamo hub
    p.cyl(METAL, 0.18, 0.14, 0.28, segs=10, loc=(0.0, 0.0, 0.18), color=COPPER)
    p.ring(METAL, 0.14, 0.20, 0.05, segs=10, loc=(0.0, 0.0, 0.32), color=BRASS)

    # 6 pitched turbine fan blades
    for k in range(6):
        a = k * math.tau / 6.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.28, 0.11, 0.04), loc=(fx * 0.30, fy * 0.30, 0.18),
              rot=(math.radians(24.0), 0.0, a), color=BONE)

    # Twin protective overhead arch struts
    for sx in (-1.0, 1.0):
        pts = [
            Vector((sx * 0.50, 0.0, 0.30)),
            Vector((sx * 0.36, 0.0, 0.56)),
            Vector((sx * 0.12, 0.0, 0.64)),
        ]
        for a_pt, b_pt in zip(pts, pts[1:]):
            p.rod(METAL, a_pt, b_pt, 0.042, segs=6, color=CHARCOAL)

    # Glowing MINT pulse coil ring & central apex emitter
    p.ring(ARC_GLOW, 0.38, 0.45, 0.06, segs=12, loc=(0.0, 0.0, 0.33))
    p.ico(ARC_GLOW, 0.13, subdiv=1, loc=(0.0, 0.0, 0.44))

    common.empty("SocketCore", loc=(0.0, 0.0, 0.44), parent=root)


def build_quake_knock_hammer(p, root):
    """Waking seismic pneumatic knock hammer: wide ribbed charcoal impact anvil foot, twin
    copper hydraulic piston columns, massive faceted rust drop-hammer head, and glowing
    AMBER #e5a044 kinetic charge core & shock-vent slits (zero HAZARD)."""
    # Ribbed seismic anvil base
    p.cyl(METAL, 0.54, 0.46, 0.16, segs=10, loc=(0.0, 0.0, 0.08), color=CHARCOAL)
    p.ring(METAL, 0.44, 0.56, 0.07, segs=10, loc=(0.0, 0.0, 0.18), color=STEEL)
    for k in range(4):
        a = k * math.pi / 2.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.22, 0.12, 0.16), loc=(fx * 0.48, fy * 0.48, 0.08),
              rot=(0.0, 0.0, a), color=RUST)

    # Central ram piston shaft
    p.cyl(METAL, 0.16, 0.16, 0.56, segs=10, loc=(0.0, 0.0, 0.44), color=STEEL)

    # Twin side copper pneumatic columns with brass collars
    for sx in (-0.32, 0.32):
        p.cyl(METAL, 0.08, 0.08, 0.62, segs=8, loc=(sx, 0.0, 0.46), color=COPPER)
        for rz in (0.30, 0.62):
            p.ring(METAL, 0.075, 0.11, 0.06, segs=8, loc=(sx, 0.0, rz), color=BRASS)

    # Heavy faceted drop-hammer crown block
    p.box(METAL, (0.82, 0.48, 0.34), loc=(0.0, 0.0, 0.88), color=RUST)
    p.box(METAL, (0.90, 0.38, 0.22), loc=(0.0, 0.0, 0.88), color=CHARCOAL)
    p.box(METAL, (0.56, 0.52, 0.10), loc=(0.0, 0.0, 1.08), color=STEEL)

    # Glowing AMBER kinetic charge core & base shock slits
    p.ico(AMBER_GLOW, 0.15, subdiv=1, loc=(0.0, 0.0, 1.18))
    for k in range(4):
        a = k * math.pi / 2.0 + math.pi / 4.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(AMBER_GLOW, (0.12, 0.055, 0.10), loc=(fx * 0.46, fy * 0.46, 0.14),
              rot=(0.0, 0.0, a))

    common.empty("SocketImpact", loc=(0.0, 0.0, 0.0), parent=root)
    common.empty("SocketCore", loc=(0.0, 0.0, 1.18), parent=root)


def build_scrap_rocket_pod(p, root):
    """Spillway Works 2x2 quad homing scrap rocket rack pod: bolted charcoal rail sled,
    4 angled verdigris/steel launch tubes bound in copper straps, brass side targeting vane,
    and 4 stubby bone-and-AMBER seeker rocket noses peeking from the muzzles (zero HAZARD)."""
    # Rail sled base
    p.box(METAL, (0.52, 0.62, 0.11), loc=(0.0, -0.02, 0.055), color=CHARCOAL)
    for sx in (-0.23, 0.23):
        p.box(METAL, (0.09, 0.46, 0.24), loc=(sx, -0.04, 0.20), color=RUST)

    # 2x2 quad launch tubes pitched slightly upward along +Y
    tilt = math.radians(14.0)
    dy = math.cos(tilt)
    dz = math.sin(tilt)
    center = Vector((0.0, 0.0, 0.42))
    offsets = [(-0.14, -0.13), (0.14, -0.13), (-0.14, 0.13), (0.14, 0.13)]
    for ox, oz in offsets:
        base_c = center + Vector((ox, 0.0, oz))
        tail = base_c - Vector((0.0, 0.34 * dy, 0.34 * dz))
        muzzle = base_c + Vector((0.0, 0.36 * dy, 0.36 * dz))
        p.rod(METAL, tail, muzzle, 0.105, segs=8, color=VERDIGRIS)
        # Stubby rocket warhead peeking out of muzzle
        nose_tip = muzzle + Vector((0.0, 0.12 * dy, 0.12 * dz))
        p.rod(METAL, muzzle - Vector((0.0, 0.04 * dy, 0.04 * dz)), nose_tip, 0.075, segs=8, r2=0.028, color=BONE)
        p.ico(AMBER_GLOW, 0.042, subdiv=1, loc=tuple(nose_tip))

    # Binding copper strap frames & rear exhaust plate
    p.box(METAL, (0.54, 0.10, 0.50), loc=(0.0, 0.14, 0.45), rot=(tilt, 0.0, 0.0), color=COPPER)
    p.box(METAL, (0.54, 0.10, 0.50), loc=(0.0, -0.16, 0.38), rot=(tilt, 0.0, 0.0), color=COPPER)
    p.box(METAL, (0.48, 0.06, 0.44), loc=(0.0, -0.35, 0.33), rot=(tilt, 0.0, 0.0), color=CHARCOAL)

    # Brass side targeting sensor vane
    p.box(METAL, (0.06, 0.24, 0.16), loc=(0.31, 0.06, 0.46), rot=(tilt, 0.0, 0.0), color=BRASS)

    common.empty("SocketMuzzle", loc=(0.0, 0.44, 0.52), parent=root)


def build_silo_battery_missile(p, root):
    """Fleet Surplus orbital/silo barrage artillery missile: upright (+Z) riveted verdigris
    and bone fuselage, 4 swept steel grid-fins around glowing AMBER thruster bell, copper
    umbilical bands, brass requisition collar, and glowing AMBER seeker nose (zero HAZARD)."""
    # Thruster nozzle skirt & glowing AMBER exhaust bell
    p.cyl(METAL, 0.22, 0.17, 0.16, segs=10, loc=(0.0, 0.0, 0.08), color=CHARCOAL)
    p.cyl(AMBER_GLOW, 0.14, 0.11, 0.10, segs=10, loc=(0.0, 0.0, 0.06))

    # 4 cruciform swept tail fins
    for k in range(4):
        a = k * math.pi / 2.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.28, 0.045, 0.34), loc=(fx * 0.25, fy * 0.25, 0.22),
              rot=(0.0, 0.0, a), color=STEEL)
        p.box(METAL, (0.07, 0.06, 0.28), loc=(fx * 0.37, fy * 0.37, 0.19),
              rot=(0.0, 0.0, a), color=CHARCOAL)

    # Main cylindrical fuselage stages (slight overlap/step avoids welded coplanar cap seams)
    p.cyl(METAL, 0.215, 0.23, 0.46, segs=12, loc=(0.0, 0.0, 0.37), color=VERDIGRIS)
    p.cyl(METAL, 0.225, 0.208, 0.40, segs=12, loc=(0.0, 0.0, 0.78), color=BONE)

    # Copper umbilical bands & brass requisition collar
    for rz in (0.34, 0.59):
        p.ring(METAL, 0.21, 0.26, 0.065, segs=12, loc=(0.0, 0.0, rz), color=COPPER)
    p.ring(METAL, 0.20, 0.255, 0.08, segs=12, loc=(0.0, 0.0, 0.94), color=BRASS)

    # Tapered warhead ogive & glowing AMBER target-lock seeker cone
    p.cyl(METAL, 0.202, 0.112, 0.26, segs=12, loc=(0.0, 0.0, 1.08), color=CHARCOAL)
    p.cyl(AMBER_GLOW, 0.106, 0.03, 0.20, segs=10, loc=(0.0, 0.0, 1.28))

    common.empty("SocketCore", loc=(0.0, 0.0, 0.66), parent=root)
    common.empty("SocketNose", loc=(0.0, 0.0, 1.38), parent=root)


def build_ordnance_lobber_mortar(p, root):
    """Hostile Lobber ribbed finned mortar shell (~0.75 m radius, centered at origin):
    heavy charcoal/rust cast-iron ribbed hull, 4 swept steel tail fins with stabilizer shroud,
    copper drive band, and glowing HAZARD #ff5a3c molten fuze nose & side charge vents."""
    # Central ribbed bomb hull along Z (centered around 0, ~0.75 m outer radius)
    p.cyl(METAL, 0.32, 0.54, 0.32, segs=12, loc=(0.0, 0.0, -0.20), color=CHARCOAL)
    p.cyl(METAL, 0.535, 0.52, 0.36, segs=12, loc=(0.0, 0.0, 0.11), color=RUST)
    p.cyl(METAL, 0.515, 0.25, 0.28, segs=12, loc=(0.0, 0.0, 0.41), color=CHARCOAL)

    # Copper equatorial obturator drive band
    p.ring(METAL, 0.50, 0.60, 0.11, segs=12, loc=(0.0, 0.0, 0.04), color=COPPER)

    # 6 longitudinal armored casing ribs
    for k in range(6):
        a = k * math.tau / 6.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.11, 0.08, 0.48), loc=(fx * 0.52, fy * 0.52, 0.11),
              rot=(0.0, 0.0, a), color=STEEL)

    # Tail stabilizer shroud ring & 4 cruciform steel fins at -Z
    p.ring(METAL, 0.36, 0.44, 0.16, segs=12, loc=(0.0, 0.0, -0.52), color=CHARCOAL)
    for k in range(4):
        a = k * math.pi / 2.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.32, 0.06, 0.32), loc=(fx * 0.25, fy * 0.25, -0.47),
              rot=(0.0, 0.0, a), color=STEEL)

    # Hostile HAZARD glowing impact fuze nose & 4 glowing charge vents
    p.cyl(HAZARD_GLOW, 0.24, 0.10, 0.16, segs=10, loc=(0.0, 0.0, 0.62))
    for k in range(4):
        a = k * math.pi / 2.0 + math.pi / 4.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(HAZARD_GLOW, (0.14, 0.10, 0.20), loc=(fx * 0.46, fy * 0.46, 0.31),
              rot=(0.0, 0.0, a))

    common.empty("SocketCenter", loc=(0.0, 0.0, 0.0), parent=root)


def build_ordnance_sticky_satchel(p, root):
    """Friendly Kest clamped demolition satchel puck (centered at origin, zero HAZARD):
    octagonal armored charcoal/rust casing, 4 angled steel magnetic grip-claws, crossed
    copper clamp handle straps, brass timer bezel, and glowing AMBER detonator dome & bands."""
    # Armored octagonal puck body centered at origin
    p.cyl(METAL, 0.34, 0.30, 0.20, segs=8, loc=(0.0, 0.0, 0.0), color=CHARCOAL)
    p.ring(METAL, 0.24, 0.36, 0.08, segs=8, loc=(0.0, 0.0, -0.02), color=RUST)

    # 4 angled magnetic steel clamp claws gripping downward
    for k in range(4):
        a = k * math.pi / 2.0 + math.pi / 4.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(METAL, (0.16, 0.10, 0.18), loc=(fx * 0.36, fy * 0.36, -0.05),
              rot=(0.0, math.radians(18.0), a), color=STEEL)

    # Crossed copper clamp straps over top
    for a in (0.0, math.pi / 2.0):
        p.box(METAL, (0.64, 0.08, 0.06), loc=(0.0, 0.0, 0.10),
              rot=(0.0, 0.0, a), color=COPPER)

    # Brass timer bezel ring
    p.ring(METAL, 0.15, 0.22, 0.06, segs=10, loc=(0.0, 0.0, 0.12), color=BRASS)

    # Glowing AMBER central detonator dome & 4 satchel charge pips
    p.ico(AMBER_GLOW, 0.13, subdiv=1, loc=(0.0, 0.0, 0.15))
    for k in range(4):
        a = k * math.pi / 2.0
        fx, fy = math.cos(a), math.sin(a)
        p.box(AMBER_GLOW, (0.09, 0.055, 0.055), loc=(fx * 0.32, fy * 0.32, 0.05),
              rot=(0.0, 0.0, a))

    common.empty("SocketCenter", loc=(0.0, 0.0, 0.0), parent=root)
    common.empty("SocketCore", loc=(0.0, 0.0, 0.16), parent=root)


def build_boss_shutter_vent(p, root):
    """Boss shuttered reactor-vent weak-point housing (grounded at minZ = 0):
    heavy cast-iron charcoal/rust bulkhead frame with corner bolts, copper side coolant
    pipes, twin hinged armored steel/brass blast shutters splayed open, and a recessed
    ribbed glowing HAZARD #ff5a3c reactor heat-exchanger core grille inside."""
    # Heavy bulkhead base collar frame (open center via 4 thick wall beams)
    p.box(METAL, (1.56, 0.24, 0.34), loc=(0.0, -0.48, 0.17), color=CHARCOAL)
    p.box(METAL, (1.56, 0.24, 0.34), loc=(0.0, 0.48, 0.17), color=CHARCOAL)
    p.box(METAL, (0.28, 0.76, 0.34), loc=(-0.64, 0.0, 0.17), color=RUST)
    p.box(METAL, (0.28, 0.76, 0.34), loc=(0.64, 0.0, 0.17), color=RUST)
    # Floor pan beneath reactor core
    p.box(METAL, (1.16, 0.84, 0.10), loc=(0.0, 0.0, 0.05), color=CHARCOAL)

    # Corner hex anchor bolts & brass hinge knuckles
    for sx in (-0.64, 0.64):
        for sy in (-0.48, 0.48):
            p.cyl(METAL, 0.075, 0.075, 0.10, segs=6, loc=(sx, sy, 0.36), color=STEEL)
        # Side copper coolant manifold pipe
        p.cyl(METAL, 0.075, 0.075, 0.86, segs=8, loc=(sx * 1.24, 0.0, 0.22), rot=ALONG_Y, color=COPPER)
        for sy in (-0.28, 0.28):
            p.ring(METAL, 0.07, 0.105, 0.06, segs=8, loc=(sx * 1.24, sy, 0.22), rot=ALONG_Y, color=BRASS)

    # Recessed glowing HAZARD reactor heat-exchanger core & louvered emitter fins
    p.box(HAZARD_GLOW, (0.96, 0.66, 0.18), loc=(0.0, 0.0, 0.18))
    for rx in (-0.32, 0.0, 0.32):
        p.box(METAL, (0.065, 0.68, 0.12), loc=(rx, 0.0, 0.28), color=CHARCOAL)
    for ry in (-0.18, 0.18):
        p.box(HAZARD_GLOW, (0.88, 0.08, 0.10), loc=(0.0, ry, 0.32))

    # Twin heavy armored blast shutters hinged open on left and right flanks
    for sx in (-1.0, 1.0):
        # Brass hinge barrel along X=+-0.58
        p.cyl(METAL, 0.065, 0.065, 0.72, segs=8, loc=(sx * 0.56, 0.0, 0.36), rot=ALONG_Y, color=BRASS)
        # Splayed shutter leaf angled upward/outward at 52 deg
        ang = sx * math.radians(-52.0)
        p.box(METAL, (0.48, 0.76, 0.09), loc=(sx * 0.72, 0.0, 0.56),
              rot=(0.0, ang, 0.0), color=STEEL)
        # Ribbed reinforcement bar on shutter back
        p.box(METAL, (0.36, 0.14, 0.12), loc=(sx * 0.74, 0.0, 0.58),
              rot=(0.0, ang, 0.0), color=RUST)

    common.empty("SocketCore", loc=(0.0, 0.0, 0.32), parent=root)


# (subdir, builder, ground, allow_hazard, polish_opts)
ASSETS = {
    "act_cutting_torch_nozzle": (
        "actives", build_cutting_torch_nozzle, True, False,
        {"detail": 1, "bevel": 0.007, "bevel_min": 0.08, "ao_strength": 0.34, "ao_reach": 0.26, "edge": 0.14},
    ),
    "act_glass_lance_spear": (
        "actives", build_glass_lance_spear, True, False,
        {"detail": 1, "bevel": 0.006, "bevel_min": 0.08, "ao_strength": 0.32, "ao_reach": 0.26, "edge": 0.14},
    ),
    "act_lift_pulse_coil": (
        "actives", build_lift_pulse_coil, True, False,
        {"detail": 1, "bevel": 0.007, "bevel_min": 0.08, "ao_strength": 0.34, "ao_reach": 0.28, "edge": 0.14},
    ),
    "act_quake_knock_hammer": (
        "actives", build_quake_knock_hammer, True, False,
        {"detail": 1, "bevel": 0.008, "bevel_min": 0.10, "ao_strength": 0.36, "ao_reach": 0.28, "edge": 0.14},
    ),
    "act_scrap_rocket_pod": (
        "actives", build_scrap_rocket_pod, True, False,
        {"detail": 1, "bevel": 0.006, "bevel_min": 0.08, "ao_strength": 0.34, "ao_reach": 0.26, "edge": 0.14},
    ),
    "act_silo_battery_missile": (
        "actives", build_silo_battery_missile, True, False,
        {"detail": 1, "bevel": 0.007, "bevel_min": 0.09, "ao_strength": 0.34, "ao_reach": 0.28, "edge": 0.14},
    ),
    "ordnance_lobber_mortar": (
        "vfx", build_ordnance_lobber_mortar, False, True,
        {"detail": 1, "bevel": 0.008, "bevel_min": 0.10, "ao_strength": 0.36, "ao_reach": 0.30, "edge": 0.14},
    ),
    "ordnance_sticky_satchel": (
        "vfx", build_ordnance_sticky_satchel, False, False,
        {"detail": 1, "bevel": 0.006, "bevel_min": 0.06, "ao_strength": 0.34, "ao_reach": 0.24, "edge": 0.14},
    ),
    "boss_shutter_vent": (
        "vfx", build_boss_shutter_vent, True, True,
        {"detail": 1, "bevel": 0.009, "bevel_min": 0.10, "ao_strength": 0.36, "ao_reach": 0.30, "edge": 0.14},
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
    opts = {"out_dir": None, "render": None}
    i = 0
    while i < len(argv):
        if argv[i] == "--out-dir" and i + 1 < len(argv):
            opts["out_dir"] = argv[i + 1]
            i += 2
        elif argv[i] == "--render" and i + 1 < len(argv):
            opts["render"] = argv[i + 1]
            i += 2
        else:
            i += 1
    return opts


def _render_contact_sheets(render_dir):
    os.makedirs(render_dir, exist_ok=True)
    yaws = (35, 125, 215, 305)
    group_rows = {"actives": [], "vfx": []}
    for name in ASSETS:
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
        group_rows[subdir].append(sheet)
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
    if opts["render"]:
        _render_contact_sheets(opts["render"])
        return
    for name in ASSETS:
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
