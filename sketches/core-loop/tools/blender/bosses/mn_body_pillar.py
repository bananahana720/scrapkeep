"""Build mn_body.glb and mn_pillar.glb — The Mind's walking punch-clock counter, gauges, and pillar/seats.

Contract (mind-parts-list.md + warning-lamp.md + mind_dress.gd):
  - mn_body.glb: 6.5 x 4.3 x 6.1 (z=2.04..6.36 in Blender), pivot (0,0,0) on floor.
    Card slot at Godot -Z (Blender +Y). Front slat bay at Godot +Z (Blender -Y, under dial!).
    Nodes: Counter, Roof, Slot, Gauges_0..3, Shutter0..5, PulseLip, WorksCogs, WeakLamp, WarningLamp, WarningLamp2.
    Clips: open (0.5s), shut (0.5s), stagger_open (0.5s), pulse_warn (2.0s), pulse (0.3s).
  - mn_pillar.glb: bell foot <= 1.1 m high (5.7 across), post <= 1.6 across between 1.2..6.4 up, rises to 22.
    4 folding iron theatre seats Seat_1..4 (Seat_1 at Godot -Z / Blender +Y), 2.9..4.0 out, <= 1.1 high.
    Nodes: Post, Seat_1..4, Bearing_whole, Bearing_torn.
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mind_parts_common as C


def _make_nla_clip(clip_name, obj_kfs):
    """Add named NLA track `clip_name` across multiple objects so glTF merges them into one animation."""
    for obj, kfs in obj_kfs.items():
        if obj.animation_data is None:
            obj.animation_data_create()
        act = bpy.data.actions.new(name=f"{obj.name}_{clip_name}")
        obj.animation_data.action = act
        for frame, loc, rot in kfs:
            if loc is not None:
                obj.location = loc
                obj.keyframe_insert(data_path="location", frame=frame)
            if rot is not None:
                obj.rotation_euler = rot
                obj.keyframe_insert(data_path="rotation_euler", frame=frame)
        track = obj.animation_data.nla_tracks.new()
        track.name = clip_name
        strip = track.strips.new(clip_name, int(kfs[0][0]), act)
        strip.name = clip_name
        obj.animation_data.action = None


def build_body():
    C.clear_scene()
    # Counter: round Bundy time-clock drum (z=2.04..5.45, R=2.86) with a REAL open front bay on Blender -Y (= Godot +Z, under the clock dial!)
    bm_c = bmesh.new()
    # Build C-shaped drum wall leaving front bay (-0.48..+0.48 rad around -Y = -pi/2) open for clockworks & green weak lamp!
    a_start = -math.pi * 0.5 + 0.48
    a_end = math.pi * 1.5 - 0.48
    segs = 26
    r_out, r_in = 2.86, 2.58
    z0, z1 = 2.12, 5.36
    rings = []
    for i in range(segs + 1):
        a = a_start + (a_end - a_start) * (i / segs)
        ca, sa = math.cos(a), math.sin(a)
        rings.append((
            bm_c.verts.new((ca * r_in, sa * r_in, z0)),
            bm_c.verts.new((ca * r_out, sa * r_out, z0)),
            bm_c.verts.new((ca * r_out, sa * r_out, z1)),
            bm_c.verts.new((ca * r_in, sa * r_in, z1)),
        ))
    for i in range(segs):
        a0, a1, a2, a3 = rings[i]
        b0, b1, b2, b3 = rings[i + 1]
        for q in ((a0, b0, b1, a1), (a1, b1, b2, a2), (a2, b2, b3, a3), (a3, b3, b0, a0)):
            bm_c.faces.new(q)
    bm_c.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0]))
    bm_c.faces.new((rings[-1][0], rings[-1][1], rings[-1][2], rings[-1][3]))
    # Bottom flange rim & upper cornice (full rings sealing top/bottom of drum)
    C.add_cyl(bm_c, (0, 0, 2.18), 3.04, 2.92, 0.28, 32)
    C.add_cyl(bm_c, (0, 0, 5.26), 2.96, 3.08, 0.30, 32)
    # Recessed bay backing wall, lintel & sill inside Counter (shallow frame ends at y=-2.52 so 60 deg L/R sees full lamp!)
    C.add_box(bm_c, (0.0, -1.72, 3.74), (2.78, 0.22, 2.86))
    C.add_box(bm_c, (0.0, -2.14, 5.02), (2.82, 0.86, 0.24))
    C.add_box(bm_c, (0.0, -2.14, 2.46), (2.82, 0.86, 0.24))
    for sx in (-1.38, 1.38):
        C.add_box(bm_c, (sx, -2.14, 3.74), (0.18, 0.86, 2.74), bevel=0.02)
    # Thin dark iron cross-cage bars right in front of WeakLamp (anchored solidly into bay walls, clear of closed shutters!)
    for cz in (3.44, 4.04):
        C.add_box(bm_c, (0.0, -2.62, cz), (2.68, 0.05, 0.05))
    for cx in (-0.30, 0.30):
        C.add_box(bm_c, (cx, -2.62, 3.74), (0.05, 0.05, 2.58))
    # 7 vertical riveted iron pilasters around the sides & back of the drum (skip front bay!)
    for k in range(8):
        a = math.tau * k / 8.0 + math.pi / 8.0
        if abs(math.atan2(math.sin(a + math.pi * 0.5), math.cos(a + math.pi * 0.5))) < 0.58:
            continue
        C.add_box(bm_c, (math.cos(a) * 2.90, math.sin(a) * 2.90, 3.74), (0.34, 0.26, 3.10), bevel=0.03, rot_euler=(0, 0, a))
        for rz in (2.55, 3.35, 4.15, 4.90):
            C.add_box(bm_c, (math.cos(a) * 3.05, math.sin(a) * 3.05, rz), (0.06, 0.06, 0.06), rot_euler=(0, 0, a))
    # Steam manifold pipes seated solidly against drum wall & flanges flanking the front bay
    for sx in (-1.52, 1.52):
        C.add_cyl(bm_c, (sx, -2.44, 3.72), 0.14, 0.14, 3.06, 10)
    counter = C.make_obj("Counter", bm_c, "mn_iron")

    # Lit internal brass clockworks visible behind WeakLamp when shutters fold flat beside the bay!
    bm_cw = bmesh.new()
    for gx, gz, r in ((-0.80, 4.28, 0.62), (0.80, 4.20, 0.56), (-0.74, 3.06, 0.46), (0.74, 3.08, 0.46)):
        C.add_cyl(bm_cw, (gx, -2.18, gz), r, r, 0.14, 16, rot_euler=(math.pi * 0.5, 0, 0))
        C.add_cyl(bm_cw, (gx, -2.26, gz), r * 0.32, r * 0.32, 0.16, 10, rot_euler=(math.pi * 0.5, 0, 0))
        for t in range(10):
            ta = math.tau * t / 10.0
            C.add_box(bm_cw, (gx + math.cos(ta) * (r + 0.06), -2.18, gz + math.sin(ta) * (r + 0.06)),
                      (0.11, 0.13, 0.12), rot_euler=(0, ta, 0))
    works_cogs = C.make_obj("WorksCogs", bm_cw, "mn_brass", parent=counter)

    # ONLY green on the machine: weak-point signal lamp moved forward to y=-2.50 (inside body, full disc visible 60 deg L/R!)
    bm_wl = bmesh.new()
    C.add_cyl(bm_wl, (0.0, -2.50, 3.74), 0.74, 0.74, 0.22, 24, rot_euler=(math.pi * 0.5, 0, 0))
    weak_lamp = C.make_obj("WeakLamp", bm_wl, "mn_weak_green", parent=counter)

    # 6 articulated front louver slats (Shutter0..5) folding FLAT into two stacks (3 left, 3 right) against the drum outside!
    # Rest pose = CLOSED (0 deg). `open` / `stagger_open` (0.5 s) folds & slides them flat beside the bay (+/-158 deg)!
    shutters = []
    slat_w = 0.44
    slat_h = 2.42
    for idx in range(6):
        left = idx < 3
        if left:
            px = -1.32 + idx * 0.44
            cx_local = slat_w * 0.5
        else:
            px = 1.32 - (5 - idx) * 0.44
            cx_local = -slat_w * 0.5
        bm_sh = bmesh.new()
        # Slightly wider overlapped slats (0.06 thick, staggered Y by 0.015 on odd/even) — zero gaps/flash when shut!
        C.add_box(bm_sh, (cx_local, 0.0, 0.0), (slat_w + 0.04, 0.06, slat_h), bevel=0.012)
        C.add_box(bm_sh, (0.0, 0.0, slat_h * 0.32), (0.055, 0.085, 0.20))
        C.add_box(bm_sh, (0.0, 0.0, -slat_h * 0.32), (0.055, 0.085, 0.20))
        y_stagger = -2.74 - (0.018 if (idx % 2 == 1) else 0.0)
        closed_loc = (px, y_stagger, 3.74)
        # Open stack lies FLAT against outer drum curve beside bay (+/-158 deg, leaving >=90% of lamp disc clear at 60 deg L/R!)
        stack_i = idx if left else (5 - idx) # 0 = innermost against drum, 2 = outermost in stack
        open_loc = (
            (-1.38 - stack_i * 0.03) if left else (1.38 + stack_i * 0.03),
            -2.62 - stack_i * 0.075,
            3.74,
        )
        open_rot_z = math.radians(158.0 if left else -158.0)
        sh_obj = C.make_obj(f"Shutter{idx}", bm_sh, "mn_iron", parent=counter, loc=closed_loc)
        shutters.append((sh_obj, closed_loc, open_loc, open_rot_z))

    # Roof ring (z=5.45..6.36, 6.5 across => R=3.25)
    bm_r = bmesh.new()
    C.add_cyl(bm_r, (0, 0, 5.88), 3.25, 3.12, 0.56, 32)
    C.add_cyl(bm_r, (0, 0, 6.24), 3.08, 2.75, 0.24, 32)
    # 12 brass cap bolts around roof rim
    for k in range(12):
        a = math.tau * k / 12.0
        C.add_cyl(bm_r, (math.cos(a) * 3.12, math.sin(a) * 3.12, 6.18), 0.09, 0.07, 0.14, 6)
    C.make_obj("Roof", bm_r, "mn_brass")

    # PulseLip: wide yellow-brass collar under the head that rises 0.6 m on 4 oiled-iron rods!
    # Clips: pulse_warn (2.0 s, rise 0 -> +0.6 m), pulse (0.3 s, slam +0.6 -> 0 m)!
    bm_pl = bmesh.new()
    # Wide stepped flared brass ring sitting right above Roof (z=6.36..6.78 => world clearance below WorksFrame at 7.80!)
    C.add_cyl(bm_pl, (0, 0, 0.20), 3.55, 3.38, 0.36, 36, mat_idx=0)
    C.add_cyl(bm_pl, (0, 0, 0.42), 3.42, 3.18, 0.14, 36, mat_idx=0)
    # 4 vertical steel guide rods descending into Roof (stay seated even at +0.60 m lift!)
    for k in range(4):
        ra = math.pi * 0.25 + math.pi * 0.5 * k
        C.add_cyl(bm_pl, (math.cos(ra) * 2.45, math.sin(ra) * 2.45, -0.35), 0.14, 0.14, 1.15, 10, mat_idx=1)
    pulse_lip = C.make_obj("PulseLip", bm_pl, loc=(0.0, 0.0, 6.38))
    pulse_lip.data.materials.append(C.mat("mn_brass"))
    pulse_lip.data.materials.append(C.mat("mn_oiled_iron"))

    # Card slot housing at Godot -Z (Blender +Y)
    bm_s = bmesh.new()
    C.add_box(bm_s, (0, 3.02, 3.82), (1.42, 0.42, 1.88), bevel=0.06)
    C.add_box(bm_s, (0, 3.24, 3.86), (0.86, 0.10, 0.14), bevel=0.01) # slot mouth lip
    C.add_cyl(bm_s, (0, 3.26, 3.22), 0.18, 0.18, 0.12, 14, rot_euler=(math.pi * 0.5, 0, 0)) # keyhole escutcheon
    C.make_obj("Slot", bm_s, "mn_enamel")

    # 4 glass gauge ring states (Gauges_0 whole .. Gauges_3 all broken; z=1.2..2.2, r=2.3)
    for state in range(4):
        parent = C.new_empty(f"Gauges_{state}")
        bm_frame = bmesh.new()
        bm_glass = bmesh.new()
        bm_dial = bmesh.new()
        for g_i in range(8):
            a = math.tau * g_i / 8.0
            gx, gy, gz = math.cos(a) * 2.30, math.sin(a) * 2.30, 1.72
            broken = g_i < state * 2 + (1 if state == 3 else 0)
            if state == 3:
                broken = True
            C.add_cyl(bm_frame, (gx, gy, gz), 0.42, 0.42, 0.24, 14, rot_euler=(math.pi * 0.5, 0, a - math.pi * 0.5))
            C.add_cyl(bm_frame, (gx, gy, 2.02), 0.10, 0.10, 0.42, 8)
            if not broken:
                C.add_cyl(bm_dial, (math.cos(a) * 2.40, math.sin(a) * 2.40, gz), 0.34, 0.34, 0.04, 12,
                          rot_euler=(math.pi * 0.5, 0, a - math.pi * 0.5))
                C.add_cyl(bm_glass, (math.cos(a) * 2.44, math.sin(a) * 2.44, gz), 0.35, 0.35, 0.04, 12,
                          rot_euler=(math.pi * 0.5, 0, a - math.pi * 0.5))
                C.add_box(bm_frame, (math.cos(a) * 2.46, math.sin(a) * 2.46, gz + 0.04), (0.04, 0.04, 0.24), rot_euler=(0, 0.45, a))
            else:
                for sp in range(3):
                    sa = math.tau * sp / 3.0 + 0.4
                    sx = gx + math.cos(sa) * 0.28 * (-math.sin(a))
                    sy = gy + math.cos(sa) * 0.28 * math.cos(a)
                    C.add_box(bm_glass, (sx, sy, gz + math.sin(sa) * 0.28), (0.14, 0.06, 0.05), rot_euler=(sa, 0.4, a))
        C.make_obj(f"Gauges_{state}_Frame", bm_frame, "mn_brass", parent=parent)
        C.make_obj(f"Gauges_{state}_Glass", bm_glass, "mn_glass", parent=parent)
        if len(bm_dial.verts) > 0:
            C.make_obj(f"Gauges_{state}_Dial", bm_dial, "mn_lamp_lit", parent=parent)
        else:
            bm_dial.free()

    # Two 1.2 m caged boss warning lamps on fixed body above root of attacking tools (warning-lamp.md)
    C.add_warning_lamp(counter, (0.0, 2.95, 5.75), name="WarningLamp", diameter=1.2, facing_godot_neg_z=True)
    C.add_warning_lamp(counter, (2.2, 1.95, 5.75), name="WarningLamp2", diameter=1.2, facing_godot_neg_z=True)

    # Body combat clips (exact durations from boss_mind_kit.glb!):
    #   open (0.5 s = 15f), shut (0.5 s = 15f), stagger_open (0.5 s = 15f alias for open!)
    #   pulse_warn (2.0 s = 60f: collar lifts +0.60 m on rods), pulse (0.3 s = 9f: collar slams down!)
    for cname, open_a, open_b in (("open", False, True), ("stagger_open", False, True), ("shut", True, False)):
        d = {}
        for sh, c_loc, o_loc, o_rz in shutters:
            la = o_loc if open_a else c_loc
            lb = o_loc if open_b else c_loc
            ra = o_rz if open_a else 0.0
            rb = o_rz if open_b else 0.0
            lm = tuple(la[k] + (lb[k] - la[k]) * 0.55 for k in range(3))
            d[sh] = [(0, la, (0.0, 0.0, ra)), (7, lm, (0.0, 0.0, (ra + rb) * 0.55)), (15, lb, (0.0, 0.0, rb))]
        # Tiny counter-rotation of brass WorksCogs while bay is opening/open!
        d[works_cogs] = [(0, None, (0.0, 0.0, 0.0)), (15, None, (0.0, 0.0, 0.001))]
        _make_nla_clip(cname, d)

    _make_nla_clip("pulse_warn", {
        pulse_lip: [
            (0,  (0.0, 0.0, 6.38), None),
            (30, (0.0, 0.0, 6.66), None),
            (54, (0.0, 0.0, 6.98), None), # full +0.60 m lift!
            (60, (0.0, 0.0, 6.98), None),
        ]
    })
    _make_nla_clip("pulse", {
        pulse_lip: [
            (0, (0.0, 0.0, 6.98), None),
            (3, (0.0, 0.0, 6.38), None), # sharp slam back down onto Roof!
            (6, (0.0, 0.0, 6.44), None), # slight heavy iron rebound
            (9, (0.0, 0.0, 6.38), None),
        ]
    })

    C.export_glb("mn_body.glb", export_anims=True)


def build_pillar():
    C.clear_scene()
    # Post: bell foot <= 1.1 m high (5.7 across => R=2.85), post <= 1.6 across (R<=0.8) from z=1.2..6.4, rises to 22!
    bm_p = bmesh.new()
    C.add_cyl(bm_p, (0, 0, 0.24), 2.85, 2.45, 0.48, 32)
    C.add_cyl(bm_p, (0, 0, 0.76), 2.25, 1.12, 0.56, 32) # <= 1.04 m high total!
    # Turned cast-iron factory column shaft (diameter 1.48 => R=0.74 < 0.80 limit!)
    C.add_cyl(bm_p, (0, 0, 11.4), 0.74, 0.68, 21.2, 24)
    # Fluted ring collars above z=6.4 up to crown at 22
    for cz in (7.8, 11.8, 16.0, 20.4):
        C.add_cyl(bm_p, (0, 0, cz), 0.96, 0.96, 0.36, 20)
    # Top capital flange meeting the existing CrownFrame
    C.add_cyl(bm_p, (0, 0, 21.7), 1.02, 1.85, 0.65, 24)
    C.make_obj("Post", bm_p, "mn_iron")

    # Four folding iron theatre seats (Seat_1 at Godot -Z = Blender +Y), 2.9..4.0 from center, <= 1.1 high!
    for i in range(4):
        a = math.radians(i * 90.0) # 0 = +Y in Blender = -Z in Godot
        r = 3.42
        sx, sy = -math.sin(a) * r, math.cos(a) * r
        # Origin sits cleanly on the fold hinge at the floor (z=0)!
        bm_s = bmesh.new()
        # Twin pressed-iron cheek brackets
        for x_off in (-0.42, 0.42):
            C.add_box(bm_s, (x_off, 0.0, 0.44), (0.09, 0.52, 0.88), bevel=0.02)
        # Folding seat pan (<= 0.14 thick when folded down flat!)
        C.add_box(bm_s, (0.0, 0.16, 0.52), (0.86, 0.56, 0.10), bevel=0.02)
        # Backrest (total height 1.06 <= 1.10 m)
        C.add_box(bm_s, (0.0, -0.22, 0.84), (0.88, 0.10, 0.46), bevel=0.02, rot_euler=(-0.12, 0, 0))
        slot = "mn_leather" if i == 0 else "mn_iron" # one padded in patched leather per brief!
        C.make_obj(f"Seat_{i + 1}", bm_s, slot, loc=(sx, sy, 0.0), rot=(0.0, 0.0, a))

    # Bearing_whole (phases 1-3: clean crane slewing ring at z=6.35, rollers & bolt circle)
    bm_bw = bmesh.new()
    C.add_cyl(bm_bw, (0, 0, 6.38), 1.55, 1.55, 0.34, 28)
    for k in range(16):
        ka = math.tau * k / 16.0
        C.add_cyl(bm_bw, (math.cos(ka) * 1.42, math.sin(ka) * 1.42, 6.40), 0.11, 0.11, 0.42, 8)
    C.make_obj("Bearing_whole", bm_bw, "mn_brass")

    # Bearing_torn (phase 4: sheared bolts, oil-black bright ring where body turned, snapped cable stubs!)
    bm_bt = bmesh.new()
    C.add_cyl(bm_bt, (0, 0, 6.34), 1.48, 1.38, 0.24, 24)
    for k in range(9):
        ka = math.tau * k / 9.0 + 0.3
        C.add_box(bm_bt, (math.cos(ka) * 1.35, math.sin(ka) * 1.35, 6.50), (0.14, 0.14, 0.28), rot_euler=(0.4, 0.3 * k, ka))
    C.make_obj("Bearing_torn", bm_bt, "mn_oiled_iron")

    C.export_glb("mn_pillar.glb", export_anims=False)


def main():
    build_body()
    build_pillar()


if __name__ == "__main__":
    main()
