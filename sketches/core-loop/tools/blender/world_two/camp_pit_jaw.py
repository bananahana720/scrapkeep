"""World 2 Enemy Camp #4: pit_jaw — Jaw Crusher (6.8 x 6.4 x 5.6 m).

Crushed ore small enough for the skip; now disgorges pit_jaw enemies between ribbed V plates.
Silhouette: heavy ribbed iron V-jaws beneath a flaring square-timber ore hopper strapped
with steel bands, one massive 3.0 m spoked cast-iron flywheel on its +X side.

Nodes (camp_pit_jaw.glb):
  Base (2 draws: timber + steel)
  Part_1..Part_5 (1 draw each, pivot at own CoM)
  Door (moving ribbed iron jaw plate, hinged at top (0.0, 3.60, 1.05), axis Godot +X)
  Spin (3.0 m spoked cast-iron flywheel, pivot at axle (2.68, 2.55, -0.15), axis Godot +X)
  Lamp (caged amber beacon over jaw throat)
  Empties: Mouth (0.0, 0.2, 3.15), Smoke (0.0, 6.38, 0.0)

Remains (camp_pit_jaw_remains.glb, <= 2000 tris, 2 draws: steel + timber):
  Shut iron jaws >= 1.8 m high (solid 2.2 m cover wall!) + collapsed flywheel rim & hopper timbers.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/camp_pit_jaw.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbox, gcyl, gbeam, ring_g, rod_g, g  # noqa: E402
import common  # noqa: E402

FLYWHEEL_G = (2.76, 2.55, -0.15)


def _add_spoked_flywheel(part, slot, center_g, r_out=1.50, r_in=1.22, depth=0.46, spokes=6):
    """Massive 3.0 m diameter spoked cast-iron flywheel rotating around Godot +X."""
    cx, cy, cz = center_g
    # Deep cast-iron outer rim
    ring_g(part, slot, r_in, r_out, depth, segs=24, at=center_g, rot=(0.0, math.pi * 0.5, 0.0), color=w2.C_IRON_DK)
    # Turned bright lip flange edges so rotation catches light at 30 m (offset slightly to stay cleanly manifold)
    ring_g(part, slot, r_in - 0.03, r_out + 0.02, 0.065, segs=24, at=(cx + depth * 0.48 + 0.012, cy, cz), rot=(0.0, math.pi * 0.5, 0.0), color=w2.C_IRON_LT)
    ring_g(part, slot, r_in - 0.03, r_out + 0.02, 0.065, segs=24, at=(cx - depth * 0.48 - 0.012, cy, cz), rot=(0.0, math.pi * 0.5, 0.0), color=w2.C_IRON_LT)
    # Heavy flanged hub
    gcyl(part, slot, 0.42, 0.42, depth + 0.16, center_g, w2.C_RUST_DK, segs=12, rot=(0.0, math.pi * 0.5, 0.0))
    gcyl(part, slot, 0.18, 0.18, depth + 0.34, center_g, w2.C_IRON_LT, segs=8, rot=(0.0, math.pi * 0.5, 0.0))
    # 6 heavy radial spokes (start inside hub radius so spoke ends never share coincident center vertices)
    for k in range(spokes):
        a = k * math.tau / spokes
        p0 = (cx, cy + math.sin(a) * 0.28, cz + math.cos(a) * 0.28)
        p1 = (cx, cy + math.sin(a) * (r_in * 0.96), cz + math.cos(a) * (r_in * 0.96))
        col = w2.C_SAFETY_YELLOW if k == 0 else w2.C_IRON
        gbeam(part, slot, p0, p1, 0.22, col, h=0.22)
    # Cast counterweight crescent across one arc so spin reads instantly!
    ring_g(part, slot, r_in - 0.24, r_in - 0.02, depth * 0.68, segs=10,
           at=center_g, rot=(0.0, math.pi * 0.5, 0.0), color=w2.C_RUST, arc=(0.0, math.pi * 0.48))


def _add_ribbed_jaw(part, slot, width, height, thick, center_g, tilt_x=0.0, color=w2.C_IRON):
    """Heavy cast-iron jaw plate with vertical crushing tooth ribs facing outward."""
    cx, cy, cz = center_g
    cbox(part, slot, (width, height, thick), center_g, color, ch=0.03, rot=(tilt_x, 0.0, 0.0))
    # 7 vertical crushing tooth ribs across face
    for i in range(7):
        rx = cx + (i - 3.0) * (width * 0.13)
        cbox(part, slot, (0.16, height * 0.92, thick + 0.20), (rx, cy, cz), w2.C_IRON_DK if i % 2 == 0 else w2.C_RUST, ch=0.02, rot=(tilt_x, 0.0, 0.0))


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("CampPitJaw")

    # ------------------------------------------------------------------ Base (timber + steel = 2 draws)
    base = Part("Base")
    # Heavy criss-crossed square-timber crib foundation (y = 0..0.96)
    for sx in (-1.65, 0.0, 1.65):
        cbox(base, "timber", (0.48, 0.48, 5.10), (sx, 0.24, 0.0), w2.C_TIMBER_DK, ch=0.035)
    for sz in (-2.05, -0.68, 0.68, 2.05):
        cbox(base, "timber", (4.65, 0.48, 0.48), (0.0, 0.72, sz), w2.C_TIMBER, ch=0.035)
    # Side timber corner wedges anchoring steel cheek plates
    for sx in (-1.0, 1.0):
        w2.wedge(base, "timber", (0.42, 0.34, 0.65), (sx * 2.18, 1.12, -1.25), color=w2.C_TIMBER_DK)
        w2.wedge(base, "timber", (0.42, 0.34, 0.65), (sx * 2.18, 1.12, 1.25), rot=(0.0, 0.0, math.pi), color=w2.C_TIMBER_DK)
    # Side timber mounting sill carrying flywheel outboard bearing
    cbox(base, "timber", (0.68, 0.98, 2.25), (2.78, 0.96, -0.15), w2.C_TIMBER_DK, ch=0.03)

    # Heavy cast-iron crusher cheek side-plates flanking the V jaws
    for sx in (-1.0, 1.0):
        cbox(base, "steel", (0.44, 2.85, 3.85), (sx * 1.76, 2.38, -0.12), w2.C_IRON_DK, ch=0.04)
        # External vertical buttress ribs along cheek plates
        for bz in (-1.45, -0.15, 1.15):
            cbox(base, "steel", (0.28, 2.55, 0.32), (sx * 2.04, 2.26, bz), w2.C_RUST, ch=0.025)
    # Eccentric main shaft pillow-block bearings protruding on both sides
    gcyl(base, "steel", 0.34, 0.34, 6.20, (0.05, 2.55, -0.15), w2.C_IRON_LT, segs=12, rot=(0.0, math.pi * 0.5, 0.0))
    cbox(base, "steel", (0.52, 0.72, 0.92), (1.98, 2.55, -0.15), w2.C_RUST_DK, ch=0.03)
    cbox(base, "steel", (0.52, 0.72, 0.92), (-1.98, 2.55, -0.15), w2.C_RUST_DK, ch=0.03)
    # Fixed REAR ribbed iron jaw plate angled inward to form unmistakable V with Door!
    _add_ribbed_jaw(base, "steel", 3.05, 2.68, 0.34, (0.0, 2.32, -1.05), tilt_x=math.radians(-18.0), color=w2.C_IRON_DK)
    # Floor steel discharge chute apron beneath the jaws
    cbox(base, "steel", (2.98, 0.22, 1.95), (0.0, 0.88, 1.48), w2.C_IRON, ch=0.025, rot=(math.radians(14.0), 0.0, 0.0))
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=2.4)

    # ------------------------------------------------------------------ Part_1: Flaring square-timber ore hopper (timber)
    p1 = Part("Part_1")
    # 4 splayed thick timber plank walls with a crisp hourglass waist above the V-jaws!
    bot_x, bot_z, bot_y = 1.56, 1.28, 3.88
    top_x, top_z, top_y = 2.68, 2.18, 6.24
    t_wall = 0.24
    # Front wall (+Z)
    w2.slab_quad(p1, "timber", (-bot_x, bot_y, bot_z), (bot_x, bot_y, bot_z), (top_x, top_y, top_z), (-top_x, top_y, top_z), t_wall, w2.C_TIMBER)
    # Back wall (-Z)
    w2.slab_quad(p1, "timber", (bot_x, bot_y, -bot_z), (-bot_x, bot_y, -bot_z), (-top_x, top_y, -top_z), (top_x, top_y, -top_z), t_wall, w2.C_TIMBER_DK)
    # Left wall (-X)
    w2.slab_quad(p1, "timber", (-bot_x, bot_y, -bot_z), (-bot_x, bot_y, bot_z), (-top_x, top_y, top_z), (-top_x, top_y, -top_z), t_wall, w2.C_TIMBER_LT)
    # Right wall (+X)
    w2.slab_quad(p1, "timber", (bot_x, bot_y, bot_z), (bot_x, bot_y, -bot_z), (top_x, top_y, -top_z), (top_x, top_y, top_z), t_wall, w2.C_TIMBER)
    # Exterior vertical square timber battens around hopper
    for sx in (-1.0, 1.0):
        for bx in (-1.05, 0.0, 1.05):
            gbeam(p1, "timber", (bx * 1.15, bot_y, sx * (bot_z + 0.16)), (bx * 1.65, top_y, sx * (top_z + 0.16)), 0.22, w2.C_TIMBER_DK)
    w2.finish_part_com(p1, parent=root)

    # ------------------------------------------------------------------ Part_2: Steel corner straps, tie-rods & rim collar on hopper (steel)
    p2 = Part("Part_2")
    # Heavy bolted steel collar banding top mouth & mid height of flaring timber hopper (spaced cleanly at corners!)
    for frac, col in ((0.96, w2.C_IRON_DK), (0.50, w2.C_RUST), (0.04, w2.C_IRON_DK)):
        hx = bot_x + (top_x - bot_x) * frac + 0.19
        hz = bot_z + (top_z - bot_z) * frac + 0.19
        hy = bot_y + (top_y - bot_y) * frac
        cbox(p2, "steel", (hx * 2.0 + 0.16, 0.20, 0.18), (0.0, hy, hz), col, ch=0.02)
        cbox(p2, "steel", (hx * 2.0 + 0.16, 0.20, 0.18), (0.0, hy, -hz), col, ch=0.02)
        cbox(p2, "steel", (0.18, 0.18, max(0.4, hz * 2.0 - 0.24)), (hx + 0.02, hy, 0.0), col, ch=0.02)
        cbox(p2, "steel", (0.18, 0.18, max(0.4, hz * 2.0 - 0.24)), (-hx - 0.02, hy, 0.0), col, ch=0.02)
    # 4 corner iron angle straps linking bottom to top
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            gbeam(p2, "steel", (sx * (bot_x + 0.12), bot_y, sz * (bot_z + 0.12)),
                  (sx * (top_x + 0.12), top_y, sz * (top_z + 0.12)), 0.24, w2.C_IRON_DK)
    # Cap-lamp yellow painted number plaque on front hopper face
    cbox(p2, "steel", (0.88, 0.56, 0.10), (0.0, 5.15, 2.06), w2.C_SAFETY_YELLOW, ch=0.015, rot=(math.radians(18.0), 0.0, 0.0))
    # Lamp cage bezel centered directly above jaw throat
    w2.add_caged_lamp_box(p2, (0.0, 3.85, 1.72), 0.88, 0.36, 0.16)
    w2.finish_part_com(p2, parent=root, verdigris_y=4.8)

    # ------------------------------------------------------------------ Part_3: Left-side secondary belt pulley & drive housing (steel)
    p3 = Part("Part_3")
    ring_g(p3, "steel", 0.72, 0.96, 0.42, segs=18, at=(-2.68, 2.55, -0.15), rot=(0.0, math.pi * 0.5, 0.0), color=w2.C_RUST)
    gcyl(p3, "steel", 0.74, 0.74, 0.16, (-2.68, 2.55, -0.15), w2.C_IRON_DK, segs=16, rot=(0.0, math.pi * 0.5, 0.0))
    cbox(p3, "steel", (0.88, 1.12, 1.38), (-2.68, 1.38, -0.78), w2.C_IRON_DK, ch=0.03)
    w2.finish_part_com(p3, parent=root, verdigris_y=2.0)

    # ------------------------------------------------------------------ Part_4: Rear toggle block, tension spring & discharge lip (steel)
    p4 = Part("Part_4")
    cbox(p4, "steel", (2.65, 0.88, 0.72), (0.0, 1.55, -1.85), w2.C_IRON_DK, ch=0.03)
    # Massive dual tension springs behind crusher frame
    for sx in (-0.82, 0.82):
        rod_g(p4, "steel", (sx, 1.55, -2.55), (sx, 1.55, -0.85), 0.12, segs=8, color=w2.C_IRON_LT)
        for ri in range(4):
            ring_g(p4, "steel", 0.15, 0.25, 0.08, segs=10, at=(sx, 1.55, -1.85 - ri * 0.16), rot=(math.pi * 0.5, 0.0, 0.0), color=w2.C_RUST)
    # Front jaw frame steel apron cheeks
    for sx in (-1.0, 1.0):
        cbox(p4, "steel", (0.34, 1.35, 1.05), (sx * 1.62, 1.62, 1.48), w2.C_RUST_DK, ch=0.025)
    w2.finish_part_com(p4, parent=root, verdigris_y=1.6)

    # ------------------------------------------------------------------ Part_5: Hopper grizzly grate bars & yellow handrail (steel)
    p5 = Part("Part_5")
    # Heavy iron grizzly bars spanning across hopper mouth at y = 6.26
    for gx in (-2.0, -1.2, -0.4, 0.4, 1.2, 2.0):
        gbeam(p5, "steel", (gx, 6.26, -2.22), (gx, 6.26, 2.22), 0.14, w2.C_IRON_DK, h=0.18)
    for gz in (-1.10, 1.10):
        gbeam(p5, "steel", (-2.68, 6.28, gz), (2.68, 6.28, gz), 0.14, w2.C_RUST, h=0.14)
    # Side cap-lamp yellow access handrail near rear of crusher
    for hx in (-2.25, 2.25):
        rod_g(p5, "steel", (hx, 3.72, -1.55), (hx, 4.45, -1.55), 0.05, segs=6, color=w2.C_SAFETY_YELLOW)
    rod_g(p5, "steel", (-2.28, 4.45, -1.55), (2.28, 4.45, -1.55), 0.055, segs=8, color=w2.C_SAFETY_YELLOW)
    w2.finish_part_com(p5, parent=root, verdigris_y=6.1)

    # ------------------------------------------------------------------ Spin: Massive 3.0 m spoked flywheel (steel)
    spin = Part("Spin")
    _add_spoked_flywheel(spin, "steel", FLYWHEEL_G, r_out=1.50, r_in=1.22, depth=0.46, spokes=6)
    w2.finish_pivot(spin, FLYWHEEL_G, parent=root, verdigris_y=2.55)

    # ------------------------------------------------------------------ Door: Moving ribbed jaw plate hinged at top (steel)
    door = Part("Door")
    # Slanted gently inward at bottom to meet the fixed rear jaw in a fierce V!
    _add_ribbed_jaw(door, "steel", 2.98, 2.52, 0.32, (0.0, 2.38, 0.88), tilt_x=math.radians(15.0), color=w2.C_IRON)
    # Top eccentric hinge barrel across top of moving jaw
    gcyl(door, "steel", 0.24, 0.24, 3.22, (0.0, 3.58, 1.05), w2.C_RUST_DK, segs=12, rot=(0.0, math.pi * 0.5, 0.0))
    # Cap-lamp yellow bottom wear bar so players read the moving jaw edge clearly
    cbox(door, "steel", (2.92, 0.20, 0.38), (0.0, 1.24, 0.56), w2.C_SAFETY_YELLOW, ch=0.02, rot=(math.radians(15.0), 0.0, 0.0))
    w2.finish_pivot(door, (0.0, 3.60, 1.05), parent=root, verdigris_y=2.4)

    # ------------------------------------------------------------------ Lamp: Throat beacon lamp (lamp)
    lamp = Part("Lamp")
    w2.add_crowned_lamp(lamp, (0.0, 3.85, 1.72), shape="box", w=0.82, h=0.32, depth=0.14)
    w2.finish_pivot(lamp, (0.0, 3.85, 1.72), parent=root, weather=False)

    w2.empty_g("Mouth", (0.0, 0.2, 3.15), parent=root)
    w2.empty_g("Smoke", (0.0, 6.38, 0.0), parent=root)

    print("AXIS camp_pit_jaw Door hinge=(0.0, 3.60, 1.05) axis_godot=(1.0, 0.0, 0.0)")
    print(f"AXIS camp_pit_jaw Spin pivot={FLYWHEEL_G} axis_godot=(1.0, 0.0, 0.0)")
    w2.export_w2_camp(root, "camp_pit_jaw", is_remains=False)


def build_remains():
    """Shut jaws >= 1.8 m high (solid 2.25 m tall cover wall!). <= 2000 tris, 2 draws."""
    w2.setup_w2_slots()
    root = common.empty("CampPitJawRemains")

    steel = Part("RemainsSteel")
    # Two massive thick iron jaws locked SHUT at 2.28 m height (real readable combat cover!)
    _add_ribbed_jaw(steel, "steel", 3.18, 2.28, 0.38, (0.0, 1.14, 0.28), tilt_x=math.radians(10.0), color=w2.C_IRON)
    _add_ribbed_jaw(steel, "steel", 3.18, 2.22, 0.38, (0.0, 1.11, -0.34), tilt_x=math.radians(-10.0), color=w2.C_IRON_DK)
    # Heavy cheek side-plates locking the shut jaws into one bunker block
    for sx in (-1.0, 1.0):
        cbox(steel, "steel", (0.46, 2.20, 1.85), (sx * 1.76, 1.10, -0.02), w2.C_IRON_DK, ch=0.03)
    # Fallen buckled flywheel leaning against the +X side (seated flush on ground)
    ring_g(steel, "steel", 1.18, 1.44, 0.42, segs=18, at=(2.35, 1.38, 0.25), rot=(math.radians(74.0), math.radians(16.0), 0.12), color=w2.C_RUST)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, weather=True, verdigris_y=1.2)

    timber = Part("RemainsTimber")
    # Low timber crib base & snapped hopper planks resting flush on the ground
    cbox(timber, "timber", (4.35, 0.36, 2.65), (0.0, 0.18, 0.0), w2.C_TIMBER_DK, ch=0.03)
    cbox(timber, "timber", (2.85, 0.24, 0.38), (-0.45, 0.12, 1.56), w2.C_TIMBER, ch=0.02, rot=(0.0, 0.18, 0.0))
    cbox(timber, "timber", (3.10, 0.24, 0.44), (0.35, 0.12, -1.58), w2.C_TIMBER_DK, ch=0.02, rot=(0.0, -0.14, 0.0))
    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root, weather=True)

    w2.export_w2_camp(root, "camp_pit_jaw_remains", is_remains=True)


if __name__ == "__main__":
    build_whole()
    build_remains()
