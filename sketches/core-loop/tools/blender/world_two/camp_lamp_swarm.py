"""World 2 Enemy Camp #5: lamp_swarm — Lamp Charging Cabin (6.0 x 5.4 x 4.4 m).

Charged the shift's cap-lamps overnight; now swarms spill over its counter flap.
Silhouette: open-fronted rusty corrugated-iron shed framed on stout square timber posts,
pitched gable roof with deep eaves, rows of iron hooks inside holding glowing yellow
cap-lamps, a short mast with drooping power cables, and a gable exhaust fan spinning.

Nodes (camp_lamp_swarm.glb):
  Base (2 draws: timber + steel)
  Part_1..Part_5 (1 draw each, steel, pivot at own CoM)
  Door (timber counter flap under the hooks, pivot at top edge (0.0, 1.24, 0.88), axis Godot +X)
  Spin (gable exhaust fan, pivot at hub (0.0, 3.60, 1.68), axis Godot +Z)
  Lamp (12 glowing cap-lamp lenses on hooks + hooded eave lamp)
  Empties: Mouth (0.0, 0.2, 2.55), Smoke (1.68, 5.38, -0.35)

Remains (camp_lamp_swarm_remains.glb, <= 2000 tris, 2 draws: steel + lamp):
  Flat tangled heap of thick corrugated iron sheets with 6 lamps still lit among them.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/camp_lamp_swarm.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbox, gcyl, gbeam, ring_g, rod_g, g  # noqa: E402
import common  # noqa: E402

FAN_G = (0.0, 3.60, 1.68)


def _add_gable_fan(part, slot, center_g, r_tip=0.58, blades=6):
    """Multi-blade circular exhaust fan spinning inside the front gable duct (axis Godot +Z).

    Every blade runs solidly from inside the central hub to the outer tie ring so no blade floats.
    """
    cx, cy, cz = center_g
    gcyl(part, slot, 0.19, 0.16, 0.22, center_g, w2.C_RUST_DK, segs=12, rot=(math.pi * 0.5, 0.0, 0.0))
    for k in range(blades):
        a = k * math.tau / blades
        p0 = (cx + math.cos(a) * 0.10, cy + math.sin(a) * 0.10, cz)
        p1 = (cx + math.cos(a) * (r_tip - 0.02), cy + math.sin(a) * (r_tip - 0.02), cz)
        gbeam(part, slot, p0, p1, 0.17, w2.C_IRON_LT if k % 2 == 0 else w2.C_IRON, h=0.065)
    # Outer blade tip tie ring uniting all blades solidly into one spinning rotor
    ring_g(part, slot, r_tip - 0.055, r_tip + 0.015, 0.075, segs=18, at=center_g, rot=(math.pi * 0.5, 0.0, 0.0), color=w2.C_SAFETY_YELLOW)


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("CampLampSwarm")

    # ------------------------------------------------------------------ Base (timber + steel = 2 draws)
    base = Part("Base")
    # Planked floor deck resting on cribbing sills (y = 0..0.34)
    for sz in (-1.55, 0.0, 1.55):
        cbox(base, "timber", (5.45, 0.20, 0.34), (0.0, 0.10, sz), w2.C_TIMBER_DK, ch=0.025)
    cbox(base, "timber", (5.52, 0.14, 3.68), (0.0, 0.27, 0.0), w2.C_TIMBER, ch=0.02)

    # Four stout square corner timber posts + rear center post
    for sx in (-1.0, 1.0):
        for sz in (-1.62, 1.62):
            cbox(base, "timber", (0.30, 2.75, 0.30), (sx * 2.52, 1.70, sz), w2.C_TIMBER, ch=0.025)
        # Top wall-plate eaves beam along Z
        cbox(base, "timber", (0.32, 0.28, 3.92), (sx * 2.52, 3.04, 0.0), w2.C_TIMBER_DK, ch=0.025)
        # Diagonal knee braces with wedges under front eave beam
        gbeam(base, "timber", (sx * 2.46, 2.15, 1.62), (sx * 1.72, 2.98, 1.62), 0.16, w2.C_TIMBER_DK)
        w2.wedge(base, "timber", (0.24, 0.18, 0.26), (sx * 2.38, 2.86, 1.62), color=w2.C_TIMBER_LT)
    # Front & rear header lintels + gable rafters
    for sz in (-1.62, 1.62):
        cbox(base, "timber", (5.38, 0.28, 0.30), (0.0, 3.04, sz), w2.C_TIMBER_DK, ch=0.025)
        gbeam(base, "timber", (-2.68, 3.08, sz), (0.0, 4.35, sz), 0.24, w2.C_TIMBER)
        gbeam(base, "timber", (2.68, 3.08, sz), (0.0, 4.35, sz), 0.24, w2.C_TIMBER)
    # Ridge pole running Z
    cbox(base, "timber", (0.28, 0.26, 4.25), (0.0, 4.32, 0.0), w2.C_TIMBER_DK, ch=0.025)
    # Interior charging counter frame (open front bay beneath Door flap)
    cbox(base, "timber", (4.72, 0.16, 1.12), (0.0, 1.32, 0.62), w2.C_TIMBER_LT, ch=0.02)
    for sx in (-1.0, 1.0):
        cbox(base, "timber", (0.98, 0.94, 0.88), (sx * 1.92, 0.80, 0.62), w2.C_TIMBER_DK, ch=0.02)

    # Thick corrugated iron back & side walls (real rib depth & closed manifold thickness!)
    w2.corrugated_panel(base, "steel", (0.0, 1.68, -1.68), (1.0, 0.0, 0.0), (0.0, 1.0, 0.0), 4.92, 2.70, waves=9, amp=0.05, thick=0.075, color=w2.C_RUST, color_alt=w2.C_IRON_DK)
    for sx in (-1.0, 1.0):
        w2.corrugated_panel(base, "steel", (sx * 2.58, 1.68, 0.0), (0.0, 0.0, 1.0), (0.0, 1.0, 0.0), 3.20, 2.70, waves=6, amp=0.05, thick=0.075, color=w2.C_IRON_DK, color_alt=w2.C_RUST_DK)
        # Iron post anchor shoes on floor deck
        for sz in (-1.62, 1.62):
            cbox(base, "steel", (0.38, 0.24, 0.38), (sx * 2.52, 0.44, sz), w2.C_IRON_DK, ch=0.015)
    # Twin horizontal steel hook-rack mounting rails bolted firmly into corrugated back wall (-1.68..-1.56)
    for ry in (2.05, 2.68):
        cbox(base, "steel", (4.56, 0.16, 0.22), (0.0, ry, -1.56), w2.C_IRON_DK, ch=0.015)
        for bx in (-2.0, 0.0, 2.0):
            cbox(base, "steel", (0.14, 0.22, 0.28), (bx, ry, -1.62), w2.C_RUST_DK, ch=0.01)
    # Front eave hooded lamp bezel housing
    w2.add_caged_lamp_box(base, (0.0, 2.86, 1.72), 0.86, 0.24, 0.16)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=2.2)

    # ------------------------------------------------------------------ Part_1: Pitched corrugated iron roof slopes (steel)
    p1 = Part("Part_1")
    # Left & right thick pitched corrugated slopes with deep overhanging eaves (width = 6.0 m, depth = 4.4 m!)
    w2.corrugated_panel(p1, "steel", (-1.50, 3.74, 0.0), (0.0, 0.0, 1.0), (0.895, 0.446, 0.0), 4.28, 3.24, waves=8, amp=0.055, thick=0.085, color=w2.C_RUST, color_alt=w2.C_IRON_DK)
    w2.corrugated_panel(p1, "steel", (1.50, 3.74, 0.0), (0.0, 0.0, 1.0), (-0.895, 0.446, 0.0), 4.28, 3.24, waves=8, amp=0.055, thick=0.085, color=w2.C_RUST_DK, color_alt=w2.C_IRON)
    # Rolled steel ridge cap sealing peak
    cbox(p1, "steel", (0.36, 0.18, 4.34), (0.0, 4.52, 0.0), w2.C_IRON_DK, ch=0.03)
    # Cap-lamp yellow fascia trim strip aligned cleanly along the pitched front roof eaves (rotate around Blender Y!)
    roof_pitch = math.atan2(1.30, 2.68)
    for sx in (-1.0, 1.0):
        cbox(p1, "steel", (2.82, 0.12, 0.08), (sx * 1.44, 3.78, 2.12), w2.C_SAFETY_YELLOW, ch=0.01, rot=(0.0, sx * roof_pitch, 0.0))
    w2.finish_part_com(p1, parent=root, verdigris_y=3.6)

    # ------------------------------------------------------------------ Part_2: Front & back gable infill + fan duct ring (steel)
    p2 = Part("Part_2")
    # Solid back gable triangle
    m_bg = common.mtx(g(0.0, 3.12, -1.68), (math.pi * 0.5, 0.0, 0.0))
    p2.prism("steel", [(-2.60, 0.0), (2.60, 0.0), (0.0, 1.24)], 0.12, matrix=m_bg, color=w2.C_RUST_DK)
    # Front gable flanking wing cheeks leaving a clean circular fan duct opening in the center!
    m_fg = common.mtx(g(0.0, 3.12, 1.66), (math.pi * 0.5, 0.0, 0.0))
    p2.prism("steel", [(-2.60, 0.0), (-0.70, 0.0), (-0.70, 0.88)], 0.12, matrix=m_fg, color=w2.C_IRON_DK)
    p2.prism("steel", [(0.70, 0.0), (2.60, 0.0), (0.70, 0.88)], 0.12, matrix=m_fg, color=w2.C_IRON_DK)
    # Heavy circular flanged fan shroud ring around Spin
    ring_g(p2, "steel", 0.62, 0.80, 0.34, segs=20, at=FAN_G, rot=(math.pi * 0.5, 0.0, 0.0), color=w2.C_IRON_DK)
    # Protective cross-wire fan guard bars in front of spinning blades
    gbeam(p2, "steel", (-0.64, FAN_G[1], FAN_G[2] + 0.16), (0.64, FAN_G[1], FAN_G[2] + 0.16), 0.036, w2.C_RUST)
    gbeam(p2, "steel", (0.0, FAN_G[1] - 0.64, FAN_G[2] + 0.16), (0.0, FAN_G[1] + 0.64, FAN_G[2] + 0.16), 0.036, w2.C_RUST)
    w2.finish_part_com(p2, parent=root, verdigris_y=3.5)

    # ------------------------------------------------------------------ Part_3: Short cable mast & drooping power cables (steel)
    p3 = Part("Part_3")
    mx, mz = 1.68, -0.35
    rod_g(p3, "steel", (mx, 3.82, mz), (mx, 5.36, mz), 0.095, segs=8, color=w2.C_IRON_DK)
    # Crossarm with porcelain-style steel insulators
    cbox(p3, "steel", (1.28, 0.12, 0.12), (mx, 5.10, mz), w2.C_RUST, ch=0.015)
    for ix in (-0.48, 0.0, 0.48):
        gcyl(p3, "steel", 0.09, 0.07, 0.18, (mx + ix, 5.22, mz), w2.C_IRON_LT, segs=8)
    # Three thick drooping power cables swooping from mast crossarm down to side junction box
    w2.cable_tube(p3, "steel", [(mx - 0.48, 5.18, mz), (2.28, 4.42, 0.25), (2.80, 3.45, 0.68), (2.78, 2.38, 0.62)], r=0.048, segs=6, color=w2.C_CHAIN)
    w2.cable_tube(p3, "steel", [(mx, 5.18, mz), (2.42, 4.35, 0.12), (2.92, 3.25, 0.55), (2.82, 2.32, 0.42)], r=0.048, segs=6, color=w2.C_CHAIN)
    w2.cable_tube(p3, "steel", [(mx + 0.48, 5.18, mz), (2.56, 4.25, -0.05), (2.98, 3.05, 0.38), (2.82, 2.26, 0.22)], r=0.048, segs=6, color=w2.C_CHAIN)
    w2.finish_part_com(p3, parent=root, verdigris_y=4.8)

    # ------------------------------------------------------------------ Part_4: Rows of charging hooks & iron cap-lamp housings (steel)
    p4 = Part("Part_4")
    lamp_positions = []
    for ry in (2.05, 2.68):
        for i in range(6):
            hx = -1.85 + i * 0.74
            # Forged J-hook seated deep inside wall rail at z=-1.56
            gbeam(p4, "steel", (hx, ry, -1.56), (hx, ry, -1.24), 0.055, w2.C_IRON_LT)
            gbeam(p4, "steel", (hx, ry, -1.24), (hx, ry - 0.16, -1.24), 0.05, w2.C_IRON_LT)
            # Cylindrical metal cap-lamp battery body/cup hanging on hook (lamp lens nests inside!)
            gcyl(p4, "steel", 0.16, 0.15, 0.18, (hx, ry - 0.24, -1.24), w2.C_IRON_DK, segs=10, rot=(math.pi * 0.5, 0.0, 0.0))
            lamp_positions.append((hx, ry - 0.24, -1.16))
    w2.finish_part_com(p4, parent=root, verdigris_y=2.3)

    # ------------------------------------------------------------------ Part_5: Side electrical junction box, conduit & yellow plaque (steel)
    p5 = Part("Part_5")
    cbox(p5, "steel", (0.36, 0.92, 0.72), (2.78, 2.02, 0.42), w2.C_IRON_DK, ch=0.025)
    cbox(p5, "steel", (0.08, 0.80, 0.60), (2.97, 2.02, 0.42), w2.C_SAFETY_YELLOW, ch=0.012)
    # Conduit pipes feeding down post into counter
    rod_g(p5, "steel", (2.76, 1.56, 0.42), (2.76, 0.42, 0.42), 0.055, segs=6, color=w2.C_RUST)
    # Exterior warning plaque on left post
    cbox(p5, "steel", (0.48, 0.52, 0.08), (-2.52, 2.22, 1.79), w2.C_SAFETY_YELLOW, ch=0.012)
    # Hinges & latch bar for counter flap
    for hx in (-1.05, 1.05):
        gcyl(p5, "steel", 0.075, 0.075, 0.22, (hx, 1.24, 0.92), w2.C_RUST_DK, segs=8, rot=(0.0, math.pi * 0.5, 0.0))
    w2.finish_part_com(p5, parent=root, verdigris_y=2.0)

    # ------------------------------------------------------------------ Spin: Gable exhaust fan (steel)
    spin = Part("Spin")
    _add_gable_fan(spin, "steel", FAN_G, r_tip=0.58, blades=6)
    w2.finish_pivot(spin, FAN_G, parent=root, verdigris_y=3.6)

    # ------------------------------------------------------------------ Door: Timber counter flap under the hooks (timber)
    door = Part("Door")
    cbox(door, "timber", (2.82, 0.86, 0.12), (0.0, 0.80, 0.94), w2.C_TIMBER, ch=0.018)
    for sx in (-1.05, 0.0, 1.05):
        cbox(door, "timber", (0.18, 0.78, 0.16), (sx, 0.80, 0.96), w2.C_TIMBER_DK, ch=0.012)
    w2.finish_pivot(door, (0.0, 1.24, 0.88), parent=root)

    # ------------------------------------------------------------------ Lamp: 12 cap lamps on hooks + front eave lamp (lamp)
    lamp = Part("Lamp")
    for lp in lamp_positions:
        w2.add_crowned_lamp(lamp, lp, shape="cyl", r=0.135, depth=0.10)
    w2.add_crowned_lamp(lamp, (0.0, 2.86, 1.72), shape="box", w=0.80, h=0.20, depth=0.14)
    w2.finish_pivot(lamp, (0.0, 2.40, -0.50), parent=root, weather=False)

    w2.empty_g("Mouth", (0.0, 0.2, 2.55), parent=root)
    w2.empty_g("Smoke", (1.68, 5.38, -0.35), parent=root)

    print("AXIS camp_lamp_swarm Door hinge=(0.0, 1.24, 0.88) axis_godot=(1.0, 0.0, 0.0)")
    print(f"AXIS camp_lamp_swarm Spin pivot={FAN_G} axis_godot=(0.0, 0.0, 1.0)")
    w2.export_w2_camp(root, "camp_lamp_swarm", is_remains=False)


def build_remains():
    """Flat tangled heap of thick corrugated iron sheets with 6 lamps still lit among them.

    <= 2000 tris, 2 draws (steel + lamp).
    """
    w2.setup_w2_slots()
    root = common.empty("CampLampSwarmRemains")

    steel = Part("RemainsSteel")
    # Tangled flat overlapping thick corrugated iron roof/wall sheets (height <= 0.95 m)
    w2.corrugated_panel(steel, "steel", (-0.65, 0.22, -0.25), (0.98, 0.14, 0.12), (0.0, 0.0, 1.0), 3.10, 2.95, waves=6, amp=0.05, thick=0.08, color=w2.C_RUST, color_alt=w2.C_IRON_DK)
    w2.corrugated_panel(steel, "steel", (0.88, 0.34, 0.18), (0.95, -0.24, -0.18), (0.18, 0.0, 0.98), 2.85, 2.75, waves=6, amp=0.05, thick=0.08, color=w2.C_IRON_DK, color_alt=w2.C_RUST_DK)
    w2.corrugated_panel(steel, "steel", (0.05, 0.12, 0.72), (0.98, 0.04, 0.20), (-0.20, 0.0, 0.98), 3.60, 1.85, waves=5, amp=0.045, thick=0.075, color=w2.C_IRON, color_alt=w2.C_RUST)
    # Fallen bent mast tube & twisted fan ring resting on top
    rod_g(steel, "steel", (-1.85, 0.28, -1.25), (1.35, 0.62, -0.45), 0.09, segs=8, color=w2.C_IRON_DK)
    ring_g(steel, "steel", 0.56, 0.72, 0.22, segs=14, at=(-0.15, 0.46, 0.92), rot=(math.radians(22.0), math.radians(-12.0), 0.0), color=w2.C_IRON_DK)

    # 6 cap-lamp metal cups seated among the sheets so the lit lenses never float naked!
    lit_spots = [
        (-1.55, 0.36, 0.85),
        (-0.52, 0.48, 0.18),
        (0.45, 0.46, 0.98),
        (1.42, 0.36, 0.45),
        (0.72, 0.46, -0.92),
        (-0.92, 0.42, -0.82),
    ]
    for lx, ly, lz in lit_spots:
        gcyl(steel, "steel", 0.17, 0.15, 0.16, (lx, ly - 0.08, lz), w2.C_IRON_DK, segs=10)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, weather=True, verdigris_y=0.4)

    lamp = Part("RemainsLamp")
    for lx, ly, lz in lit_spots:
        w2.add_crowned_lamp(lamp, (lx, ly + 0.02, lz), shape="cyl", r=0.14, depth=0.10, rot=(0.0, 0.0, 0.0))
    w2.finish_pivot(lamp, (0.0, 0.0, 0.0), parent=root, weather=False)

    w2.export_w2_camp(root, "camp_lamp_swarm_remains", is_remains=True)


if __name__ == "__main__":
    build_whole()
    build_remains()
