"""World 2 Enemy Camp #2: prop_crew — Prop Saw Bench (7.4 x 4.8 x 5.2 m).

Cut pit props to length; now pushes prop crews out of the log feed.
Silhouette: heavy square-timber bench table with a giant 2.6 m round toothed saw blade
standing up through it under a pitched iron hood, a rick of pit-prop logs piled on the
uphill (+X) side held back by two chained vertical stakes.

Nodes (camp_prop_crew.glb):
  Base (2 draws: timber + steel)
  Part_1..Part_5 (1 draw each, pivot at own CoM)
  Door (slatted timber log-feed gate, pivot at left hinge (0.35, 1.25, 1.72), axis Godot +Y)
  Spin (2.6 m round saw blade, pivot at arbor center (-1.15, 1.85, 0.0), axis Godot +Z)
  Lamp (caged amber work lamp under pitched hood brow)
  Empties: Mouth (0.95, 0.2, 3.05), Smoke (-1.15, 4.74, -1.05)

Remains (camp_prop_crew_remains.glb, <= 2000 tris, 2 draws: timber + steel):
  Saw bench with bent, stopped blade and snapped hood/stakes.

Extra rolling hazard log (camp_prop_crew_log.glb, <= 200 tris, 1 draw: timber):
  0.55 m diameter, 3.6 m long, lying along X, origin at centre.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/camp_prop_crew.py
"""
import math
import os
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbox, gcyl, gbeam, ring_g, rod_g, g  # noqa: E402
import common  # noqa: E402

ARBOR_G = (-1.15, 1.98, 0.0)


def _add_saw_blade(part, slot, center_g, r_body=1.12, r_tip=1.30, teeth=24, thick=0.085):
    """Closed manifold 2.6 m diameter circular saw blade with hooked rip teeth facing Godot +Z."""
    # Profile lies in XY plane (Godot X,Y), extruded along Godot Z (Blender Y)
    outline = []
    for i in range(teeth):
        a0 = i * math.tau / teeth
        a1 = (i + 0.34) * math.tau / teeth
        a2 = (i + 0.62) * math.tau / teeth
        outline.append((math.cos(a0) * r_body, math.sin(a0) * r_body))
        outline.append((math.cos(a1) * r_tip, math.sin(a1) * r_tip))
        outline.append((math.cos(a2) * (r_body * 0.96), math.sin(a2) * (r_body * 0.96)))
    # Rotate prism so local Z maps to Godot +Z (Blender -Y)
    m = common.mtx(g(*center_g), (math.pi * 0.5, 0.0, 0.0))
    part.prism(slot, outline, thick, matrix=m, color=w2.C_IRON_LT, side_slot=slot, side_color=w2.C_IRON)
    # Bolted steel arbor clamping flange collars + full steel axle running into both Base pillow blocks (z=±0.42)!
    gcyl(part, slot, 0.36, 0.36, thick + 0.14, center_g, w2.C_RUST_DK, segs=12, rot=(math.pi * 0.5, 0.0, 0.0))
    gcyl(part, slot, 0.16, 0.16, 1.18, center_g, w2.C_IRON_DK, segs=10, rot=(math.pi * 0.5, 0.0, 0.0))
    for k in range(6):
        a = k * math.tau / 6.0
        fx = center_g[0] + math.cos(a) * 0.25
        fy = center_g[1] + math.sin(a) * 0.25
        w2.hex_bolt(part, slot, (fx, fy, center_g[2] + thick * 0.5 + 0.08), (0, 0, 1), r=0.032, h=0.022)
        w2.hex_bolt(part, slot, (fx, fy, center_g[2] - thick * 0.5 - 0.08), (0, 0, -1), r=0.032, h=0.022)


def _add_pit_log(part, slot, center_g, length=3.45, radius=0.275, segs=10, color=w2.C_TIMBER):
    """Barked pit-prop log lying along Godot Z with lighter flat heartwood end caps."""
    faces = part.cyl(slot, radius, radius * 0.96, length, segs=segs, loc=g(*center_g), rot=(math.pi * 0.5, 0.0, 0.0), color=color)
    # Paint the two end-cut faces brighter heartwood
    for f in faces:
        if abs(f.normal.y) > 0.8:
            part.paint([f], slot, w2.C_TIMBER_END)
    return faces


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("CampPropCrew")

    # ------------------------------------------------------------------ Base (timber + steel = 2 draws)
    base = Part("Base")
    # Heavy longitudinal foundation skids running full 7.4 m width
    for sz in (-1.62, 1.62):
        cbox(base, "timber", (7.28, 0.30, 0.38), (0.0, 0.15, sz), w2.C_TIMBER_DK, ch=0.03)
    # Cross tie beams tying front & back skids
    for tx in (-3.35, -1.85, -0.35, 1.15, 3.25):
        cbox(base, "timber", (0.34, 0.24, 3.56), (tx, 0.22, 0.0), w2.C_TIMBER_DK, ch=0.025)

    # Heavy square-timber saw table frame (x = -3.45..+0.45, deck top y = 1.44)
    for lx in (-3.25, -2.15, -0.15):
        for lz in (-1.58, 1.58):
            cbox(base, "timber", (0.30, 1.24, 0.30), (lx, 0.82, lz), w2.C_TIMBER, ch=0.025)
    # Diagonal leg knee braces + wedges
    for lz in (-1.58, 1.58):
        gbeam(base, "timber", (-3.15, 0.35, lz), (-2.25, 1.26, lz), 0.16, w2.C_TIMBER_DK)
        gbeam(base, "timber", (-0.25, 0.35, lz), (-1.15, 1.26, lz), 0.16, w2.C_TIMBER_DK)
    # Split table top slabs leaving a clean open saw kerf slot along X/Z for the 2.6 m blade!
    cbox(base, "timber", (4.10, 0.22, 1.38), (-1.45, 1.44, -0.96), w2.C_TIMBER, ch=0.025)
    cbox(base, "timber", (4.10, 0.22, 1.38), (-1.45, 1.44, 0.96), w2.C_TIMBER, ch=0.025)
    # Uphill log-rack cradle skids (+X side: x = +0.55..+3.55, gently angled downhill toward saw!)
    for lz in (-1.35, 1.35):
        gbeam(base, "timber", (0.45, 1.22, lz), (3.45, 1.56, lz), 0.26, w2.C_TIMBER_DK)
        cbox(base, "timber", (0.28, 1.38, 0.28), (3.32, 0.88, lz), w2.C_TIMBER, ch=0.025)
        cbox(base, "timber", (0.28, 1.12, 0.28), (0.62, 0.72, lz), w2.C_TIMBER, ch=0.025)

    # Steel axle pillow blocks, wear strips along kerf slot, stake shoes & corner straps
    for sz in (-0.42, 0.42):
        cbox(base, "steel", (0.58, 0.62, 0.26), (ARBOR_G[0], 1.66, sz), w2.C_IRON_DK, ch=0.02)
        gcyl(base, "steel", 0.22, 0.22, 0.34, (ARBOR_G[0], ARBOR_G[1], sz), w2.C_RUST, segs=10, rot=(math.pi * 0.5, 0.0, 0.0))
    for sz in (-0.28, 0.28):
        cbox(base, "steel", (3.85, 0.08, 0.14), (-1.45, 1.58, sz), w2.C_IRON, ch=0.01)
    # Stake anchor iron shoes on front & rear uphill edges
    for sx in (1.28, 3.18):
        cbox(base, "steel", (0.42, 0.42, 0.42), (sx, 0.40, 1.72), w2.C_IRON_DK, ch=0.02)
        cbox(base, "steel", (0.42, 0.42, 0.42), (sx, 0.40, -1.72), w2.C_IRON_DK, ch=0.02)
    # Hinge post iron straps on front log-feed gate post
    cbox(base, "steel", (0.18, 1.15, 0.18), (0.35, 1.18, 1.70), w2.C_RUST_DK, ch=0.015)
    # Corner timber tie-straps with flat hex bolts
    for cx in (-3.25, -0.15):
        cbox(base, "steel", (0.38, 0.18, 0.38), (cx, 1.38, 1.58), w2.C_IRON_DK, ch=0.012)
        w2.hex_bolt(base, "steel", (cx, 1.38, 1.78), (0, 0, 1), r=0.036, h=0.024)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=1.5)

    # ------------------------------------------------------------------ Part_1: Pitched iron saw hood + sawdust chute (steel)
    p1 = Part("Part_1")
    # Two thick pitched iron roof planes arching slightly higher over the upper arc of the 2.6 m blade
    w2.slab_quad(p1, "steel", (-2.75, 2.75, -0.78), (-1.15, 3.92, -0.78), (-1.15, 3.92, 0.78), (-2.75, 2.75, 0.78), 0.12, w2.C_RUST)
    w2.slab_quad(p1, "steel", (-1.15, 3.92, -0.78), (0.45, 2.75, -0.78), (0.45, 2.75, 0.78), (-1.15, 3.92, 0.78), 0.12, w2.C_RUST_DK)
    # Ridge cap & rear backing plate (front side stays OPEN so the saw teeth are unmistakably readable!)
    cbox(p1, "steel", (0.28, 0.16, 1.68), (-1.15, 3.98, 0.0), w2.C_IRON_DK, ch=0.025)
    cbox(p1, "steel", (2.88, 0.92, 0.14), (-1.15, 3.15, -0.72), w2.C_IRON_DK, ch=0.02)
    # Twin vertical iron hood support struts welded straight down to the bench corners
    for sx in (-2.62, 0.32):
        gbeam(p1, "steel", (sx, 1.50, -0.70), (sx, 2.78, -0.70), 0.16, w2.C_IRON_DK)
        gbeam(p1, "steel", (sx, 1.50, 0.70), (sx, 2.78, 0.70), 0.16, w2.C_IRON_DK)
    # Sawdust discharge stack rising from back of hood to y = 4.74 (matches Smoke empty!)
    gcyl(p1, "steel", 0.24, 0.20, 1.18, (-1.15, 4.12, -1.05), w2.C_IRON_DK, segs=10)
    ring_g(p1, "steel", 0.20, 0.32, 0.10, segs=10, at=(-1.15, 4.69, -1.05), color=w2.C_RUST)
    # Cap-lamp yellow safety lip aligned cleanly along front pitched hood eave (Blender Y rotation!)
    cbox(p1, "steel", (1.65, 0.10, 0.08), (-1.92, 3.32, 0.80), w2.C_SAFETY_YELLOW, ch=0.01, rot=(0.0, math.radians(-36.0), 0.0))
    # Lamp cage bezel suspended under hood brow
    w2.add_caged_lamp_box(p1, (-1.15, 3.58, 0.82), 0.68, 0.26, 0.14)
    w2.finish_part_com(p1, parent=root, verdigris_y=3.0)

    # ------------------------------------------------------------------ Part_2: Rick of stacked pit-prop logs (timber)
    p2 = Part("Part_2")
    # 6 stacked logs piled against the uphill stakes (x = 1.25..3.15, y = 1.62..2.85)
    log_spots = [
        (1.48, 1.68, 0.0, w2.C_TIMBER),
        (2.08, 1.74, 0.0, w2.C_TIMBER_DK),
        (2.68, 1.80, 0.0, w2.C_TIMBER_LT),
        (1.78, 2.20, 0.0, w2.C_TIMBER_LT),
        (2.38, 2.26, 0.0, w2.C_TIMBER),
        (2.08, 2.72, 0.0, w2.C_TIMBER_DK),
    ]
    for lx, ly, lz, col in log_spots:
        _add_pit_log(p2, "timber", (lx, ly, lz), length=3.55, radius=0.275, segs=10, color=col)
    w2.finish_part_com(p2, parent=root)

    # ------------------------------------------------------------------ Part_3: Two chained vertical stakes (timber)
    p3 = Part("Part_3")
    for sx in (1.28, 3.18):
        # Front and back stout stakes flanking the log rick
        cbox(p3, "timber", (0.28, 3.55, 0.28), (sx, 1.98, 1.72), w2.C_TIMBER_DK, ch=0.025)
        cbox(p3, "timber", (0.28, 3.55, 0.28), (sx, 1.98, -1.72), w2.C_TIMBER_DK, ch=0.025)
        # Diagonal brace pushing outward
        gbeam(p3, "timber", (sx, 1.95, 1.80), (sx, 0.35, 2.40), 0.16, w2.C_TIMBER)
        gbeam(p3, "timber", (sx, 1.95, -1.80), (sx, 0.35, -2.40), 0.16, w2.C_TIMBER)
    # Crossbar tie clamping top of uphill pair
    cbox(p3, "timber", (2.25, 0.22, 0.22), (2.23, 3.45, -1.72), w2.C_TIMBER, ch=0.02)
    w2.finish_part_com(p3, parent=root)

    # ------------------------------------------------------------------ Part_4: Heavy forged chains wrapping stakes & rick (steel)
    p4 = Part("Part_4")
    # Twin forged chains draped tightly across the front & back log faces between the two stakes
    w2.chain_sag(p4, "steel", (1.28, 2.85, 1.86), (3.18, 2.85, 1.86), sag=0.18, links=9, r=0.056)
    w2.chain_sag(p4, "steel", (1.28, 2.25, 1.86), (3.18, 2.25, 1.86), sag=0.14, links=9, r=0.052)
    w2.chain_sag(p4, "steel", (1.28, 2.75, -1.86), (3.18, 2.75, -1.86), sag=0.18, links=9, r=0.056)
    # Overhead diagonal tie chains over top of log stack
    w2.chain_sag(p4, "steel", (1.28, 3.25, 1.72), (1.28, 3.25, -1.72), sag=0.32, links=11, r=0.050)
    w2.chain_sag(p4, "steel", (3.18, 3.25, 1.72), (3.18, 3.25, -1.72), sag=0.32, links=11, r=0.050)
    # Iron stake bands clamping top of stakes
    for sx in (1.28, 3.18):
        for sz in (-1.72, 1.72):
            cbox(p4, "steel", (0.34, 0.16, 0.34), (sx, 3.45, sz), w2.C_IRON_DK, ch=0.015)
    w2.finish_part_com(p4, parent=root, verdigris_y=2.6)

    # ------------------------------------------------------------------ Part_5: Drive gearbox, belt wheel & yellow guide rail (steel)
    p5 = Part("Part_5")
    # Drive motor box bolted on -X end of saw table
    cbox(p5, "steel", (1.12, 1.15, 1.48), (-3.05, 0.88, -0.15), w2.C_IRON_DK, ch=0.03)
    # Belt drive flywheel & guard box linking motor up to arbor
    gcyl(p5, "steel", 0.56, 0.56, 0.28, (-3.05, 1.85, 0.58), w2.C_RUST, segs=14, rot=(math.pi * 0.5, 0.0, 0.0))
    cbox(p5, "steel", (2.10, 0.42, 0.22), (-2.12, 1.85, 0.58), w2.C_IRON, ch=0.02)
    # Cap-lamp yellow operator push-rail along front table edge
    for rx in (-2.95, -1.45, -0.25):
        rod_g(p5, "steel", (rx, 1.54, 1.62), (rx, 2.02, 1.62), 0.048, segs=6, color=w2.C_SAFETY_YELLOW)
    rod_g(p5, "steel", (-2.98, 2.02, 1.62), (-0.22, 2.02, 1.62), 0.055, segs=8, color=w2.C_SAFETY_YELLOW)
    # Painted number tag hanging on front skid
    cbox(p5, "steel", (0.52, 0.38, 0.08), (-2.45, 0.92, 1.72), w2.C_SAFETY_YELLOW, ch=0.01)
    w2.finish_part_com(p5, parent=root, verdigris_y=1.6)

    # ------------------------------------------------------------------ Spin: 2.6 m circular saw blade (steel)
    spin = Part("Spin")
    _add_saw_blade(spin, "steel", ARBOR_G, r_body=1.12, r_tip=1.30, teeth=24, thick=0.085)
    w2.finish_pivot(spin, ARBOR_G, parent=root, verdigris_y=1.85)

    # ------------------------------------------------------------------ Door: Slatted timber log-feed gate (timber)
    door = Part("Door")
    for gy in (0.68, 1.12, 1.56):
        cbox(door, "timber", (1.62, 0.24, 0.12), (1.16, gy, 1.72), w2.C_TIMBER, ch=0.018)
    for gx in (0.48, 1.84):
        cbox(door, "timber", (0.18, 1.24, 0.16), (gx, 1.12, 1.74), w2.C_TIMBER_DK, ch=0.015)
    gbeam(door, "timber", (0.48, 0.62, 1.78), (1.84, 1.62, 1.78), 0.12, w2.C_TIMBER_LT)
    w2.finish_pivot(door, (0.35, 1.12, 1.72), parent=root)

    # ------------------------------------------------------------------ Lamp: Work lamp under hood brow (lamp)
    lamp = Part("Lamp")
    w2.add_crowned_lamp(lamp, (-1.15, 3.58, 0.82), shape="box", w=0.62, h=0.22, depth=0.14)
    w2.finish_pivot(lamp, (-1.15, 3.58, 0.82), parent=root, weather=False)

    w2.empty_g("Mouth", (1.05, 0.2, 3.05), parent=root)
    w2.empty_g("Smoke", (-1.15, 4.74, -1.05), parent=root)

    print("AXIS camp_prop_crew Door hinge=(0.35, 1.12, 1.72) axis_godot=(0.0, 1.0, 0.0)")
    print(f"AXIS camp_prop_crew Spin pivot={ARBOR_G} axis_godot=(0.0, 0.0, 1.0)")
    w2.export_w2_camp(root, "camp_prop_crew", is_remains=False)


def build_remains():
    """Saw bench with bent, stopped blade; <= 2000 tris, 2 draws (timber + steel)."""
    w2.setup_w2_slots()
    root = common.empty("CampPropCrewRemains")

    timber = Part("RemainsTimber")
    # Slumped saw table deck tilting gently toward +X
    cbox(timber, "timber", (4.20, 0.24, 1.38), (-1.20, 0.96, -0.92), w2.C_TIMBER_DK, ch=0.02, rot=(0.0, 0.0, -0.09))
    cbox(timber, "timber", (4.20, 0.24, 1.38), (-1.20, 0.96, 0.92), w2.C_TIMBER_DK, ch=0.02, rot=(0.0, 0.0, -0.09))
    for lx in (-2.95, -0.15):
        for lz in (-1.45, 1.45):
            cbox(timber, "timber", (0.28, 0.96, 0.28), (lx, 0.48, lz), w2.C_TIMBER, ch=0.02)
    # Two snapped stake stubs resting flush at ground level (no buried corner skewing file base!)
    cbox(timber, "timber", (0.26, 1.32, 0.26), (1.35, 0.66, 1.55), w2.C_TIMBER_DK, ch=0.02, rot=(0.0, 0.0, -0.12))
    cbox(timber, "timber", (2.40, 0.26, 0.26), (2.45, 0.13, -0.55), w2.C_TIMBER, ch=0.02, rot=(0.0, 0.0, 0.34))
    # Half a splintered log butt resting flush on ground beside bench
    _add_pit_log(timber, "timber", (2.15, 0.26, 0.95), length=1.65, radius=0.26, segs=10, color=w2.C_TIMBER_DK)
    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root, weather=True)

    # ------------------------------------------------------------------ RemainsSteel
    steel = Part("RemainsSteel")
    # Bent, stopped saw blade leaning crooked in its kerf slot (kept above ground y>=0!)
    m_blade = common.mtx(g(-1.05, 1.54, 0.05), (math.pi * 0.5, math.radians(22.0), math.radians(-14.0)))
    outline = []
    for i in range(18):
        a0 = i * math.tau / 18.0
        a1 = (i + 0.4) * math.tau / 18.0
        outline.append((math.cos(a0) * 1.05, math.sin(a0) * 1.05))
        outline.append((math.cos(a1) * 1.24, math.sin(a1) * 1.24))
    steel.prism("steel", outline, 0.09, matrix=m_blade, color=w2.C_IRON_DK)
    # Fallen crushed saw hood lying solidly on the ground beside the bench (horizontal yaw around Blender Z!)
    cbox(steel, "steel", (2.25, 0.14, 1.55), (-1.45, 0.07, -1.72), w2.C_RUST, ch=0.02, rot=(0.0, 0.0, 0.14))
    # Snapped forged chain heap resting flat on the ground beside the bench
    w2.chain_sag(steel, "steel", (1.20, 0.05, 1.45), (2.75, 0.05, 1.85), sag=0.0, links=7, r=0.052)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, weather=True, verdigris_y=1.0)

    w2.export_w2_camp(root, "camp_prop_crew_remains", is_remains=True)


def build_log():
    """Standalone rolling pit-prop log: 0.55 m thick, 3.6 m long along X, origin at centre.

    <= 200 tris, 1 draw (`timber`). Built as a single closed 12-sided chamfered lathe (164 tris).
    """
    w2.setup_w2_slots()
    root = common.empty("CampPropCrewLog")
    p = Part("Log")
    segs = 10
    # Stations along X: (x, radius) with chamfered cut ends and subtle bark swell/notches
    stations = [
        (-1.80, 0.245),
        (-1.72, 0.275),
        (-1.02, 0.275),
        (-0.96, 0.262),
        (0.00, 0.275),
        (0.96, 0.262),
        (1.02, 0.275),
        (1.72, 0.275),
        (1.80, 0.245),
    ]
    rings = []
    for x, r in stations:
        ring = []
        for k in range(segs):
            a = k * math.tau / segs
            ring.append(p.bm.verts.new(Vector((x, math.cos(a) * r, math.sin(a) * r))))
        rings.append(ring)
    # Heartwood end caps
    f_lo = p.bm.faces.new(list(reversed(rings[0])))
    f_hi = p.bm.faces.new(rings[-1])
    p.paint([f_lo, f_hi], "timber", w2.C_TIMBER_END)
    for i in range(len(rings) - 1):
        ra, rb = rings[i], rings[i + 1]
        is_cut = i in (0, len(rings) - 2)
        for k in range(segs):
            kn = (k + 1) % segs
            f = p.bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
            if is_cut:
                p.paint([f], "timber", w2.C_TIMBER_END)
            elif i in (2, 5):
                p.paint([f], "timber", w2.C_TIMBER_DK)
            else:
                p.paint([f], "timber", w2.C_TIMBER if k % 2 == 0 else w2.C_TIMBER_DK)
    w2.finish_pivot(p, (0.0, 0.0, 0.0), parent=root, weather=False)
    w2.export_w2_camp(root, "camp_prop_crew_log", is_remains=True, max_tris=200, max_draws=1)


if __name__ == "__main__":
    build_whole()
    build_remains()
    build_log()
