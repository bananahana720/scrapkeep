"""World 2 Enemy Camp #3: drill_crew — Mining Drill Jumbo (6.2 x 5.6 x 8.4 m).

Bored blasting holes; now rolls drill crews out of the carriage front.
Silhouette: flanged steel mine wheels on a short length of rail, three long drill arms
pointing forward (+Z) and fanned slightly apart, a big horizontal compressed-air tank
on its back, overhead canopy roll-frame, and tall rear manifold stack.

Nodes (camp_drill_crew.glb):
  Base (2 draws: steel + timber)
  Part_1..Part_5 (1 draw each, steel, pivot at own CoM)
  Door (front armor plate between drill arms, pivot at top hinge (0.0, 1.98, 1.05), axis Godot +X)
  Spin (middle fluted drill bit, pivot at chuck (0.0, 2.38, 1.35), axis Godot +Z)
  Lamp (twin caged yellow miner headlamps on canopy brow)
  Empties: Mouth (0.0, 0.2, 4.55), Smoke (0.0, 5.58, -1.95)

Remains (camp_drill_crew_remains.glb, <= 2000 tris, 2 draws: steel + timber):
  Carriage flipped on its back, four flanged wheels pointing straight up into the air,
  three drill arms folded tucked underneath it.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/camp_drill_crew.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbox, gcyl, gbeam, ring_g, rod_g, g  # noqa: E402
import common  # noqa: E402

BIT_PIVOT = (0.0, 2.38, 1.35)


def _add_flanged_wheel(part, slot, center_g, r_tread=0.46, r_flange=0.58, width=0.22, inner_side=1.0):
    """Heavy flanged steel mine wheel rotating around Godot X axle."""
    cx, cy, cz = center_g
    gcyl(part, slot, r_tread, r_tread, width, center_g, w2.C_IRON_DK, segs=16, rot=(0.0, math.pi * 0.5, 0.0))
    gcyl(part, slot, r_flange, r_flange, 0.06, (cx + inner_side * (width * 0.42), cy, cz), w2.C_IRON_LT, segs=16, rot=(0.0, math.pi * 0.5, 0.0))
    gcyl(part, slot, 0.16, 0.16, width + 0.12, center_g, w2.C_RUST, segs=8, rot=(0.0, math.pi * 0.5, 0.0))


def _add_drill_arm(part, slot, base_g, tip_g, with_bit=True, color=w2.C_IRON):
    """Heavy hydraulic boom + feed beam channel + drifter hammer (+ optional fixed drill bit)."""
    bx, by, bz = base_g
    tx, ty, tz = tip_g
    v0, v1 = Vector(base_g), Vector(tip_g)
    d = (v1 - v0).normalized()
    # Mid point where drifter hammer sits
    p_ham = v0.lerp(v1, 0.34)
    p_nose = v0.lerp(v1, 0.90)
    # Articulated shoulder knuckle
    gcyl(part, slot, 0.24, 0.24, 0.34, base_g, w2.C_IRON_DK, segs=10, rot=(0.0, math.pi * 0.5, 0.0))
    # Heavy box feed beam channel
    gbeam(part, slot, base_g, (p_nose.x, p_nose.y, p_nose.z), 0.28, w2.C_IRON_DK, h=0.26)
    # Upper drifter hammer body + hydraulic cylinder underneath
    gbeam(part, slot, (p_ham.x - d.x * 0.45, p_ham.y + 0.18, p_ham.z - d.z * 0.45),
          (p_ham.x + d.x * 0.65, p_ham.y + 0.18, p_ham.z + d.z * 0.65), 0.36, color, h=0.34)
    rod_g(part, slot, (bx, by - 0.22, bz), (p_ham.x + d.x * 0.5, p_ham.y - 0.20, p_ham.z + d.z * 0.5), 0.09, segs=8, color=w2.C_IRON_LT)
    # Front centralizer guide ring collar
    p_guide = v0.lerp(v1, 0.86)
    gbeam(part, slot, (p_guide.x, p_guide.y - 0.12, p_guide.z), (p_guide.x, p_guide.y + 0.24, p_guide.z), 0.32, w2.C_RUST, h=0.26)
    if with_bit:
        p_bit0 = v0.lerp(v1, 0.40)
        rod_g(part, slot, (p_bit0.x, p_bit0.y + 0.16, p_bit0.z), (tx, ty + 0.16, tz), 0.095, segs=8, color=w2.C_IRON_LT)
        # Fluted carbide star bit tip
        rod_g(part, slot, (tx - d.x * 0.32, ty + 0.16 - d.y * 0.32, tz - d.z * 0.32),
              (tx + d.x * 0.14, ty + 0.16 + d.y * 0.14, tz + d.z * 0.14), 0.21, segs=6, color=w2.C_RUST, r2=0.06)


def _add_fluted_bit(part, slot, pivot_g, length=2.82):
    """Spinning middle drill steel with continuous helical cutting flutes and chunky star bit head."""
    px, py, pz = pivot_g
    # Core hexagonal-style steel rod extending straight along Godot +Z
    rod_g(part, slot, (px, py, pz - 0.10), (px, py, pz + length - 0.22), 0.105, segs=6, color=w2.C_IRON_LT)
    # Two opposing continuous closed helical flute tubes along the steel shaft
    steps = 28
    for strand in (0.0, math.pi):
        pts = []
        for i in range(steps + 1):
            t = i / float(steps)
            z = pz + 0.12 + t * (length - 0.50)
            a = strand + t * 3.5 * math.tau
            pts.append((px + math.cos(a) * 0.118, py + math.sin(a) * 0.118, z))
        w2.cable_tube(part, slot, pts, r=0.042, segs=5, color=w2.C_IRON if strand == 0.0 else w2.C_IRON_DK)
    # Chunky 4-wing mining carbide bit crown at the nose (2 perpendicular closed blades, slightly offset)
    z_tip = pz + length - 0.14
    gcyl(part, slot, 0.24, 0.18, 0.28, (px, py, z_tip), w2.C_RUST, segs=8, rot=(math.pi * 0.5, 0.0, 0.0))
    cbox(part, slot, (0.54, 0.10, 0.24), (px, py, z_tip + 0.035), w2.C_IRON_LT, ch=0.015)
    cbox(part, slot, (0.10, 0.54, 0.24), (px, py, z_tip + 0.045), w2.C_IRON_LT, ch=0.015)
    rod_g(part, slot, (px, py, z_tip + 0.10), (px, py, z_tip + 0.34), 0.12, segs=6, color=w2.C_IRON_LT, r2=0.03)


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("CampDrillCrew")

    # ------------------------------------------------------------------ Base (timber + steel = 2 draws)
    base = Part("Base")
    # Short length of mine rail track: 7 square timber sleepers/ties seated flat at y = 0..0.22
    for zt in (-3.65, -2.55, -1.45, -0.35, 0.75, 1.85, 2.95):
        cbox(base, "timber", (4.10, 0.22, 0.32), (0.0, 0.11, zt), w2.C_TIMBER_DK, ch=0.025)
    # Timber wheel chocks wedged behind rear & front flanged wheels
    for sx in (-1.0, 1.0):
        w2.wedge(base, "timber", (0.34, 0.26, 0.36), (sx * 1.42, 0.42, -2.95), color=w2.C_TIMBER)
        w2.wedge(base, "timber", (0.34, 0.26, 0.36), (sx * 1.42, 0.42, 1.55), rot=(0.0, 0.0, math.pi), color=w2.C_TIMBER)
    # Timber end bumper tie at rear rail end
    cbox(base, "timber", (3.65, 0.38, 0.34), (0.0, 0.42, -3.72), w2.C_TIMBER, ch=0.025)

    # Twin steel I-profile mine rails running z = -3.95..+3.25
    for sx in (-1.0, 1.0):
        rx = sx * 1.42
        cbox(base, "steel", (0.28, 0.06, 7.20), (rx, 0.25, -0.35), w2.C_RUST_DK, ch=0.01)
        cbox(base, "steel", (0.10, 0.16, 7.20), (rx, 0.34, -0.35), w2.C_IRON_DK, ch=0.01)
        cbox(base, "steel", (0.18, 0.08, 7.20), (rx, 0.44, -0.35), w2.C_IRON_LT, ch=0.01)
        # Flanged steel wheels standing squarely on rail tops (tread bottom = 0.48)
        _add_flanged_wheel(base, "steel", (rx, 0.94, -1.95), inner_side=-sx)
        _add_flanged_wheel(base, "steel", (rx, 0.94, 0.55), inner_side=-sx)
    # Axles joining left & right wheels
    for az in (-1.95, 0.55):
        rod_g(base, "steel", (-1.56, 0.94, az), (1.56, 0.94, az), 0.11, segs=8, color=w2.C_IRON_DK)
    # Heavy riveted carriage chassis frame deck (y = 1.02..1.55)
    cbox(base, "steel", (3.45, 0.42, 4.35), (0.0, 1.24, -0.92), w2.C_IRON_DK, ch=0.04)
    # Front carriage armor cowling framing the hinged Door opening
    for sx in (-1.0, 1.0):
        cbox(base, "steel", (0.72, 1.38, 0.48), (sx * 1.24, 1.62, 0.96), w2.C_IRON, ch=0.03)
    cbox(base, "steel", (3.20, 0.32, 0.52), (0.0, 2.15, 0.96), w2.C_IRON_DK, ch=0.03)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=1.3)

    # ------------------------------------------------------------------ Part_1: Horizontal compressed-air receiver tank on back (steel)
    p1 = Part("Part_1")
    gcyl(p1, "steel", 0.92, 0.92, 3.35, (0.0, 2.75, -2.28), w2.C_IRON, segs=18, rot=(0.0, math.pi * 0.5, 0.0))
    # Domed end caps
    for sx in (-1.0, 1.0):
        gcyl(p1, "steel", 0.92, 0.52, 0.34, (sx * 1.84, 2.75, -2.28), w2.C_RUST, segs=18, rot=(0.0, sx * math.pi * 0.5, 0.0))
        gcyl(p1, "steel", 0.52, 0.16, 0.16, (sx * 2.08, 2.75, -2.28), w2.C_IRON_DK, segs=12, rot=(0.0, sx * math.pi * 0.5, 0.0))
    # Heavy saddle cradle bands strapping tank solidly onto chassis deck
    for tx in (-1.15, 1.15):
        ring_g(p1, "steel", 0.90, 1.02, 0.22, segs=18, at=(tx, 2.75, -2.28), rot=(0.0, math.pi * 0.5, 0.0), color=w2.C_IRON_DK)
        cbox(p1, "steel", (0.28, 0.85, 1.48), (tx, 1.72, -2.28), w2.C_RUST_DK, ch=0.025)
    # Pressure relief valve & cap-lamp yellow tank band
    gcyl(p1, "steel", 0.14, 0.14, 0.42, (0.75, 3.82, -2.28), w2.C_SAFETY_YELLOW, segs=8)
    ring_g(p1, "steel", 0.91, 0.97, 0.18, segs=18, at=(0.0, 2.75, -2.28), rot=(0.0, math.pi * 0.5, 0.0), color=w2.C_SAFETY_YELLOW)
    w2.finish_part_com(p1, parent=root, verdigris_y=2.7)

    # ------------------------------------------------------------------ Part_2: Left outer drill boom & arm (steel)
    p2 = Part("Part_2")
    _add_drill_arm(p2, "steel", (-1.52, 1.82, 0.92), (-2.92, 1.72, 4.10), with_bit=True, color=w2.C_RUST)
    w2.finish_part_com(p2, parent=root, verdigris_y=2.0)

    # ------------------------------------------------------------------ Part_3: Right outer drill boom & arm (steel)
    p3 = Part("Part_3")
    _add_drill_arm(p3, "steel", (1.52, 1.82, 0.92), (2.92, 1.72, 4.10), with_bit=True, color=w2.C_RUST)
    w2.finish_part_com(p3, parent=root, verdigris_y=2.0)

    # ------------------------------------------------------------------ Part_4: Center boom cradle, roll-bar canopy & manifold stack (steel)
    p4 = Part("Part_4")
    _add_drill_arm(p4, "steel", (0.0, 2.28, 0.92), (0.0, 2.28, 3.85), with_bit=False, color=w2.C_IRON)
    # Protective overhead steel roll-bar canopy over operator bay
    for sx in (-1.0, 1.0):
        gbeam(p4, "steel", (sx * 1.48, 1.45, -0.95), (sx * 1.38, 3.92, -0.65), 0.16, w2.C_IRON_DK)
        gbeam(p4, "steel", (sx * 1.48, 1.45, 0.65), (sx * 1.38, 3.92, 0.45), 0.16, w2.C_IRON_DK)
        gbeam(p4, "steel", (sx * 1.38, 3.92, -0.65), (sx * 1.38, 3.92, 0.45), 0.18, w2.C_IRON)
    # Thick sloped steel canopy roof shield
    w2.slab_quad(p4, "steel", (-1.58, 3.98, -0.78), (1.58, 3.98, -0.78), (1.58, 3.92, 0.62), (-1.58, 3.92, 0.62), 0.12, w2.C_RUST_DK)
    # Cap-lamp yellow grab rail along canopy front brow
    rod_g(p4, "steel", (-1.42, 3.95, 0.68), (1.42, 3.95, 0.68), 0.055, segs=8, color=w2.C_SAFETY_YELLOW)
    # Tall vertical air exhaust manifold rising cleanly to y = 5.58 (matches Smoke empty!)
    rod_g(p4, "steel", (0.0, 3.55, -2.15), (0.0, 5.52, -1.95), 0.22, segs=10, color=w2.C_IRON_DK)
    ring_g(p4, "steel", 0.20, 0.34, 0.12, segs=10, at=(0.0, 5.52, -1.95), color=w2.C_RUST)
    # Twin lamp bezels mounted on canopy brow (frame Lamp)
    for sx in (-1.0, 1.0):
        w2.add_caged_lamp_round(p4, (sx * 0.96, 3.68, 0.62), 0.22, 0.14, facing_z=True)
    w2.finish_part_com(p4, parent=root, verdigris_y=3.9)

    # ------------------------------------------------------------------ Part_5: Control console, air hoses & side counterweights (steel)
    p5 = Part("Part_5")
    cbox(p5, "steel", (1.28, 1.12, 0.72), (0.0, 2.02, -0.22), w2.C_IRON_DK, ch=0.025)
    for lx in (-0.42, 0.0, 0.42):
        rod_g(p5, "steel", (lx, 2.58, -0.18), (lx, 3.05, 0.05), 0.038, segs=6, color=w2.C_SAFETY_YELLOW)
    # Thick solid compressed-air supply hoses sweeping from tank to outer booms
    for sx in (-1.0, 1.0):
        w2.cable_tube(p5, "steel", [(sx * 1.15, 2.72, -1.42), (sx * 1.58, 2.38, -0.35), (sx * 1.52, 2.06, 1.18)], r=0.08, segs=8, color=w2.C_CHAIN)
        # Side tool/counterweight bumper boxes on carriage flanks
        cbox(p5, "steel", (0.58, 0.66, 2.05), (sx * 1.98, 1.38, -0.82), w2.C_RUST, ch=0.025)
    w2.finish_part_com(p5, parent=root, verdigris_y=2.2)

    # ------------------------------------------------------------------ Spin: Middle fluted drill bit (steel)
    spin = Part("Spin")
    _add_fluted_bit(spin, "steel", BIT_PIVOT, length=2.82)
    w2.finish_pivot(spin, BIT_PIVOT, parent=root, verdigris_y=2.4)

    # ------------------------------------------------------------------ Door: Front armor plate between arms (steel)
    door = Part("Door")
    cbox(door, "steel", (1.68, 1.02, 0.14), (0.0, 1.46, 1.10), w2.C_IRON, ch=0.025)
    cbox(door, "steel", (1.58, 0.16, 0.20), (0.0, 1.04, 1.16), w2.C_SAFETY_YELLOW, ch=0.015)
    for sx in (-0.65, 0.65):
        gcyl(door, "steel", 0.09, 0.09, 0.24, (sx, 1.98, 1.08), w2.C_RUST_DK, segs=8, rot=(0.0, math.pi * 0.5, 0.0))
    w2.bolt_row(door, "steel", (-0.66, 1.82, 1.18), (0.66, 1.82, 1.18), (0, 0, 1), 4, r=0.038, h=0.026)
    w2.finish_pivot(door, (0.0, 1.98, 1.05), parent=root, verdigris_y=1.5)

    # ------------------------------------------------------------------ Lamp: Twin miner headlamps (lamp)
    lamp = Part("Lamp")
    for sx in (-1.0, 1.0):
        w2.add_crowned_lamp(lamp, (sx * 0.96, 3.68, 0.62), shape="cyl", r=0.19, depth=0.12)
    w2.finish_pivot(lamp, (0.0, 3.68, 0.62), parent=root, weather=False)

    w2.empty_g("Mouth", (0.0, 0.2, 4.55), parent=root)
    w2.empty_g("Smoke", (0.0, 5.58, -1.95), parent=root)

    print("AXIS camp_drill_crew Door hinge=(0.0, 1.98, 1.05) axis_godot=(1.0, 0.0, 0.0)")
    print(f"AXIS camp_drill_crew Spin pivot={BIT_PIVOT} axis_godot=(0.0, 0.0, 1.0)")
    w2.export_w2_camp(root, "camp_drill_crew", is_remains=False)


def build_remains():
    """Carriage on its back, flanged wheels straight up in the air, arms folded under it."""
    w2.setup_w2_slots()
    root = common.empty("CampDrillCrewRemains")

    steel = Part("RemainsSteel")
    # Flipped carriage chassis lying on top of folded arms (deck at y = 0.85..1.35)
    cbox(steel, "steel", (3.35, 0.44, 4.25), (0.0, 1.08, -0.15), w2.C_IRON_DK, ch=0.03, rot=(0.05, 0.04, 0.08))
    # Crushed air tank peeking out from beneath the rear
    gcyl(steel, "steel", 0.78, 0.78, 3.10, (0.0, 0.56, -1.55), w2.C_RUST_DK, segs=12, rot=(0.08, math.pi * 0.5, 0.05))
    # All four flanged wheels pointing straight UP in the air!
    for sx in (-1.0, 1.0):
        for az in (-1.35, 0.95):
            _add_flanged_wheel(steel, "steel", (sx * 1.42, 1.72, az), r_tread=0.44, r_flange=0.56, width=0.22, inner_side=-sx)
    for az in (-1.35, 0.95):
        rod_g(steel, "steel", (-1.56, 1.72, az), (1.56, 1.72, az), 0.10, segs=8, color=w2.C_IRON)
    # Three bent drill arms folded tucked underneath the overturned carriage (seated into chassis & ground)
    gbeam(steel, "steel", (-1.35, 0.96, 1.15), (-0.75, 0.14, 3.35), 0.26, w2.C_RUST, h=0.22)
    gbeam(steel, "steel", (1.35, 0.96, 1.15), (0.72, 0.14, 3.25), 0.26, w2.C_RUST, h=0.22)
    gbeam(steel, "steel", (0.0, 0.96, 1.25), (0.18, 0.14, 3.55), 0.24, w2.C_IRON_LT, h=0.22)
    # Twisted short steel rail stubs on the ground
    for sx in (-1.0, 1.0):
        cbox(steel, "steel", (0.20, 0.18, 5.20), (sx * 1.65, 0.22, -0.25), w2.C_IRON_DK, ch=0.015, rot=(0.0, sx * 0.08, 0.0))
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, weather=True, verdigris_y=1.1)

    timber = Part("RemainsTimber")
    for zt, yaw in ((-2.85, 0.08), (-1.45, -0.10), (0.25, 0.06), (2.15, -0.14)):
        cbox(timber, "timber", (4.05, 0.22, 0.32), (0.0, 0.11, zt), w2.C_TIMBER_DK, ch=0.02, rot=(0.0, yaw, 0.0))
    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root, weather=True)

    w2.export_w2_camp(root, "camp_drill_crew_remains", is_remains=True)


if __name__ == "__main__":
    build_whole()
    build_remains()
