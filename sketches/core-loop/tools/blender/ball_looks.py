import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh
from mathutils import Matrix, Vector

import common
import shell_base as sb
from common import Part

AXES = {"x": (0, math.pi / 2, 0), "y": (math.pi / 2, 0, 0), "z": (0, 0, 0)}


def _on_ring(axis, angle, radius):
    c, s = math.cos(angle) * radius, math.sin(angle) * radius
    return {"x": Vector((0, c, s)), "y": Vector((c, 0, s)), "z": Vector((c, s, 0))}[axis]


def hoop(part, axis, r_in, r_out, width, slot, color=None, marks=0, mark_slot="class_accent", mark_color=None):
    """A great-circle hoop about one axis, with blocks on its sides that show the turn."""
    part.ring(slot, r_in, r_out, width, 48, rot=AXES[axis], color=color)
    for k in range(marks):
        a = (k + 0.5) * math.tau / marks
        mid = _on_ring(axis, a, (r_in + r_out) / 2 - 0.004)
        rot = {"x": (a, 0, 0), "y": (0, -a, 0), "z": (0, 0, a)}[axis]
        size = {"x": (width + 0.03, 0.16, r_out - r_in - 0.012), "y": (r_out - r_in - 0.012, width + 0.03, 0.16),
                "z": (r_out - r_in - 0.012, 0.16, width + 0.03)}[axis]
        part.box(mark_slot, size, loc=mid, rot=rot, color=mark_color)


def hub(part, direction, r_in, r_out, radius=0.11):
    """A stepped beveled copper drum with a bolt circle and axle boss where hoops cross:
    watertight closed geometry on existing Core slots."""
    n = Vector(direction).normalized()
    mid_r = r_in + (r_out - r_in) * 0.65
    sb._drum(part, n, radius, r_in, mid_r, 8, "copper")
    sb._drum(part, n, radius * 0.86, mid_r - 0.002, r_out, 8, "copper")
    sb._drum(part, n, radius * 0.36, r_out - 0.004, r_out + 0.003, 6, "rubber")
    e1, e2 = sb._frame(n)
    for k in range(4):
        a = k * math.tau / 4 + 0.4
        part.bolt(n * r_out + (e1 * math.cos(a) + e2 * math.sin(a)) * radius * 0.62, n, r=0.017, h=0.010, slot="rubber")


def assemble(name, core_part, pod_part, extras=(), weapon_ring=True):
    root = common.empty("BallLook" + name)
    far = max(v.co.length for v in core_part.bm.verts)
    if far > sb.CORE_LIMIT:
        for v in core_part.bm.verts:
            v.co *= sb.CORE_LIMIT / far
    core = core_part.to_object((0, 0, 0), root)
    pod = pod_part.to_object((0, 0, 0), root)
    for item in extras:
        item.to_object((0, 0, 0), pod)
    if weapon_ring:
        ring = sb.weapon_ring().to_object((0, 0, 0), pod)
        common.empty("WeaponMount", (0, sb.RING_BAND[1] + 0.13, sb.RING_BAND[3]), ring)
    for cname, point in sb.CONTROLS.items():
        common.empty("Control." + cname, point, pod)
    lap = sb.bpy_object(pod, "Control.LapBar")
    for hname, point in sb.LAP_HANDS.items():
        common.empty(hname, point, lap)
    for cname, point in zip(("Slot2", "Slot3"), sb.BANK):
        common.empty("Control." + cname, point, pod)
    dome = common.empty("Dome", (0, 0, 0), pod)
    common.empty("Pilot", (0, 0, 0), dome)
    return root, core


def gyro():
    """A fairground gyro ride the crews kept running: three hoops, widest outermost."""
    core = Part("Core")
    hoop(core, "x", 0.875, 0.985, 0.20, "rubber", marks=8)
    hoop(core, "x", 0.80, 0.875, 0.24, "paint", color="bone")
    hoop(core, "y", 0.86, 0.975, 0.11, "paint", color="petrol", marks=6, mark_slot="paint", mark_color="bone")
    hoop(core, "z", 0.86, 0.965, 0.07, "copper")
    for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)):
        hub(core, d, 0.84, 0.985)
    twist = Matrix.Rotation(math.radians(45), 4, "Z")
    for v in core.bm.verts:
        v.co = twist @ v.co
    sb._sharpen(core)
    return assemble("Gyro", core, sb.cockpit("bone"))


def _solid_sphere_shell(part, slot, keep, r_outer, r_inner, rot=(0, 0, 0), outer_color=None, inner_color=None,
                        u=32, v=16):
    """Watertight thick curved shell patch on a sphere: outer faces at r_outer, inner faces at
    r_inner, and closed perimeter wall quads along every boundary edge (0 open edges).
    outer_color may be a colour string/None or a callable(unit_normal) -> colour."""
    tmp = bmesh.new()
    bmesh.ops.create_uvsphere(tmp, u_segments=u, v_segments=v, radius=1.0, matrix=common.mtx((0, 0, 0), rot))
    drop = [f for f in tmp.faces if not keep(f.calc_center_median().normalized())]
    if drop:
        bmesh.ops.delete(tmp, geom=drop, context="FACES")
    loose = [vt for vt in tmp.verts if not vt.link_faces]
    if loose:
        bmesh.ops.delete(tmp, geom=loose, context="VERTS")
    tmp.verts.ensure_lookup_table()
    v_out = {vt: part.bm.verts.new(vt.co.normalized() * r_outer) for vt in tmp.verts}
    v_in = {vt: part.bm.verts.new(vt.co.normalized() * r_inner) for vt in tmp.verts}
    out_faces, in_faces, wall_faces = [], [], []
    for f in tmp.faces:
        c = f.calc_center_median().normalized()
        of = part.bm.faces.new([v_out[vt] for vt in f.verts])
        inf = part.bm.faces.new([v_in[vt] for vt in reversed(f.verts)])
        oc = outer_color(c) if callable(outer_color) else outer_color
        ic = inner_color(c) if callable(inner_color) else (inner_color if inner_color is not None else oc)
        part.paint([of], slot, oc)
        part.paint([inf], slot, ic)
        out_faces.append(of)
        in_faces.append(inf)
    for e in tmp.edges:
        if len(e.link_faces) == 1:
            f = e.link_faces[0]
            loops = list(f.loops)
            for idx, lp in enumerate(loops):
                if lp.edge == e:
                    u_v = lp.vert
                    w_v = loops[(idx + 1) % len(loops)].vert
                    wf = part.bm.faces.new((v_out[w_v], v_out[u_v], v_in[u_v], v_in[w_v]))
                    c = ((u_v.co + w_v.co) * 0.5).normalized()
                    oc = outer_color(c) if callable(outer_color) else outer_color
                    part.paint([wf], slot, oc)
                    wall_faces.append(wf)
                    break
    all_faces = out_faces + in_faces + wall_faces
    bmesh.ops.recalc_face_normals(part.bm, faces=all_faces)
    tmp.free()
    return all_faces


def bell():
    """The dam's inspection bell: a level watertight hull with a painted prow and a solid glass dome."""
    core = Part("Core")
    for axis in ("x", "y", "z"):
        hoop(core, axis, 0.915, 0.985, 0.13, "rubber", marks=6)
    for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)):
        hub(core, d, 0.90, 0.985, 0.10)
    twist = Matrix.Rotation(math.radians(45), 4, "Z")
    for v in core.bm.verts:
        v.co = twist @ v.co
    sb._sharpen(core)
    hull = Part("Hull")
    radius = 0.86
    port = Vector((0, 0.94, 0.34)).normalized()
    is_glass = lambda c: c.y < -0.02 or c.dot(port) > math.cos(math.radians(27))

    def hull_color(c):
        if abs(c.z + 0.12) < 0.10:
            return "bone"
        if c.z < -0.62:
            return "oxide"
        return "petrol"

    # Watertight solid painted prow shell + separate watertight solid glass canopy shell (0 open edges).
    _solid_sphere_shell(hull, "paint", lambda c: not is_glass(c), radius, radius - 0.015,
                        outer_color=hull_color, inner_color="bone")
    _solid_sphere_shell(hull, "glass", is_glass, radius - 0.002, radius - 0.012)
    hull.ring("copper", radius - 0.01, radius + 0.035, 0.07, 40, loc=(0, -0.02, 0), rot=AXES["y"])
    for k in range(16):
        a = k * math.tau / 16
        n = Vector((math.cos(a), 0, math.sin(a)))
        hull.bolt(n * (radius + 0.035) + Vector((0, -0.02, 0)), n, r=0.02, h=0.014, slot="copper")
    e1, e2 = sb._frame(port)
    ring_r = radius * math.sin(math.radians(27))
    ring_at = port * radius * math.cos(math.radians(27))
    for k in range(20):
        a0, a1 = k * math.tau / 20, (k + 1) * math.tau / 20
        hull.beam("copper", ring_at + (e1 * math.cos(a0) + e2 * math.sin(a0)) * ring_r + port * 0.015,
                  ring_at + (e1 * math.cos(a1) + e2 * math.sin(a1)) * ring_r + port * 0.015, 0.05)
    hull.rod("copper", (0, 0.1, radius - 0.01), (0, 0.1, radius + 0.03), 0.03, 8)
    hull.bm.normal_update()
    for f in hull.bm.faces:
        f.smooth = len(f.verts) <= 4 and abs(f.calc_center_median().length - radius) < 0.03
    return assemble("Bell", core, sb.cockpit("bone"), extras=[hull], weapon_ring=False)


def cutaway():
    """A solid plated ball: petrol gores, a bone belt, oxide caps, chamfered tread pads and bolted
    equatorial cleats. An equipped paint takes the petrol gores only, so the dark gores, belt and
    caps keep the pattern."""
    core = Part("Core")
    faces = core.uv("paint", 0.965, 32, 16, rot=AXES["x"], color="petrol")
    dark = common.mix("petrol", "charcoal", 0.45)
    for f in faces:
        c = f.calc_center_median().normalized()
        gore = int((math.atan2(c.y, c.z) + math.pi) / math.tau * 8) % 2
        if abs(c.x) > 0.80:
            core.paint([f], "paint", "oxide", alpha=0.0)
        elif abs(c.x) < 0.14:
            core.paint([f], "paint", "bone", alpha=0.0)
        elif gore:
            core.paint([f], "paint", dark, alpha=0.0)
    for side in (-1, 1):
        hub(core, (side, 0, 0), 0.95, 0.984, 0.16)
        for k in range(8):
            a = (k + 0.5) * math.tau / 8
            n = Vector((side * 0.52, math.cos(a) * 0.854, math.sin(a) * 0.854)).normalized()
            # Watertight chamfered hexagonal rubber tread lug.
            e1, e2 = sb._frame(n)
            ring = [math.cos(j * math.tau / 6) * e1 + math.sin(j * math.tau / 6) * e2 for j in range(6)]
            top = [core.bm.verts.new(n * 0.984 + 0.066 * q) for q in ring]
            bot = [core.bm.verts.new(n * 0.955 + 0.076 * q) for q in ring]
            f_lug = [core.bm.faces.new(top), core.bm.faces.new(list(reversed(bot)))]
            f_lug += [core.bm.faces.new((bot[j], bot[(j + 1) % 6], top[(j + 1) % 6], top[j])) for j in range(6)]
            bmesh.ops.recalc_face_normals(core.bm, faces=f_lug)
            core.paint(f_lug, "rubber")
    for k in range(8):
        a = k * math.tau / 8
        n = Vector((0, math.cos(a), math.sin(a)))
        core.box("paint", (0.20, 0.10, 0.026), loc=n * 0.968, rot=(a - math.pi / 2, 0, 0), color="oxide")
        core.box("paint", (0.16, 0.072, 0.014), loc=n * 0.978, rot=(a - math.pi / 2, 0, 0), color="charcoal", alpha=0.0)
    sb._sharpen(core)
    return assemble("Cutaway", core, sb.cockpit("bone"))


PLATE_RADIUS = 0.982
PLATE_INNER = 0.966


def _patch(part, slot, keep, color=None, r_outer=PLATE_RADIUS, r_inner=PLATE_INNER):
    """Watertight thick 3D armor plating a finger above the ball's own (0 open edges)."""
    return _solid_sphere_shell(part, slot, keep, r_outer, r_inner, rot=AXES["x"], outer_color=color, inner_color=color)


def _gore(c):
    return int((math.atan2(c.y, c.z) + math.pi) / math.tau * 8) % 2


def cutaway_heft(n):
    """Escalating watertight bolted heft plating (c2..c5, matching heft_plates_c2_c5_ref.png),
    one slot per class and strictly inside CORE_LIMIT: II riveted copper hoops, III riveted
    bare_metal gore armour plates, IV ribbed rubber belt cleats, V copper polar caps & stud crown."""
    core = Part("Core")
    if n == 2:
        _patch(core, "copper", lambda c: 0.38 < abs(c.x) < 0.56, r_outer=0.979, r_inner=0.966)
        for side in (-1, 1):
            for k in range(8):
                a = k * math.tau / 8
                n_ = Vector((side * 0.47, math.cos(a) * 0.882, math.sin(a) * 0.882)).normalized()
                core.bolt(n_ * 0.977, n_, r=0.020, h=0.007, segs=6, slot="copper")
    elif n == 3:
        _patch(core, "bare_metal", lambda c: 0.56 < abs(c.x) < 0.80 and _gore(c) == 1, r_outer=0.979, r_inner=0.966)
        for side in (-1, 1):
            for g in range(4):
                a = (2 * g + 1.5) * math.tau / 8 - math.pi
                for x_off in (0.63, 0.74):
                    r_yz = math.sqrt(1.0 - x_off * x_off)
                    n_ = Vector((side * x_off, math.sin(a) * r_yz, math.cos(a) * r_yz)).normalized()
                    core.bolt(n_ * 0.977, n_, r=0.018, h=0.007, segs=6, slot="bare_metal")
    elif n == 4:
        _patch(core, "rubber", lambda c: abs(c.x) < 0.14 and int((math.atan2(c.y, c.z) + math.pi) / math.tau * 16) % 2 == 0,
               r_outer=0.980, r_inner=0.966)
        for k in range(8):
            a = (2 * k + 0.5) * math.tau / 16 - math.pi
            n_ = Vector((0.0, math.sin(a), math.cos(a))).normalized()
            core.box("rubber", (0.17, 0.042, 0.012), loc=n_ * 0.974, rot=(-a, 0, 0))
    else:
        _patch(core, "copper", lambda c: abs(c.x) > 0.90, r_outer=0.980, r_inner=0.966)
        for side in (-1, 1):
            for k in range(8):
                a = k * math.tau / 8
                n_ = Vector((side * 0.82, math.cos(a) * 0.572, math.sin(a) * 0.572)).normalized()
                e1, e2 = sb._frame(n_)
                ring = [math.cos(j * math.tau / 6) * e1 + math.sin(j * math.tau / 6) * e2 for j in range(6)]
                top = [core.bm.verts.new(n_ * 0.983 + 0.038 * q) for q in ring]
                bot = [core.bm.verts.new(n_ * 0.960 + 0.046 * q) for q in ring]
                f_stud = [core.bm.faces.new(top), core.bm.faces.new(list(reversed(bot)))]
                f_stud += [core.bm.faces.new((bot[j], bot[(j + 1) % 6], top[(j + 1) % 6], top[j])) for j in range(6)]
                bmesh.ops.recalc_face_normals(core.bm, faces=f_stud)
                core.paint(f_stud, "copper")
    sb._sharpen(core)
    root = common.empty("BallLookCutawayC%d" % n)
    return root, core.to_object((0, 0, 0), root)


def cutaway_cockpit():
    """What the window shows around the pilot: a ribbed floor pan on a bolted cradle ring, a beveled
    dash with three hooded copper-bezeled gauges and guarded switch row ahead of the yokes, a left
    knee console, and clamped cable looms. Strictly inside PLATING_RADIUS (0.965); 2 surfaces."""
    c = Part("Cockpit")
    keep = dict(alpha=0.0)
    dark = common.mix("petrol", "charcoal", 0.6)
    steel = common.mix("bone", "charcoal", 0.35)
    c.paint(c.cyl("paint", 0.60, 0.56, 0.03, 12, loc=(0, 0, -0.685)), "paint", "charcoal", alpha=0.0)
    for y in (-0.30, -0.10, 0.10, 0.30):
        c.box("paint", (0.62, 0.05, 0.014), loc=(0, y, -0.667), color=steel, **keep)
    c.paint(c.ring("paint", 0.80, 0.85, 0.035, 24, loc=(0, 0, -0.42)), "paint", steel, alpha=0.0)
    for k in range(4):
        a = (k + 0.5) * math.tau / 4
        c.rod("paint", (math.cos(a) * 0.82, math.sin(a) * 0.82, -0.43), (math.cos(a) * 0.55, math.sin(a) * 0.55, -0.67), 0.022, 6, color="charcoal", **keep)
        c.box("paint", (0.044, 0.044, 0.046), loc=(math.cos(a) * 0.82, math.sin(a) * 0.82, -0.42), rot=(0, 0, a), color="copper", **keep)
    c.box("paint", (0.58, 0.09, 0.19), loc=(0, 0.66, -0.10), rot=(-0.30, 0, 0), color=dark, **keep)
    c.box("paint", (0.62, 0.13, 0.03), loc=(0, 0.655, 0.005), rot=(-0.30, 0, 0), color="oxide", **keep)
    # Stepped bevel brow trim along the oxide dash cowl.
    c.box("paint", (0.60, 0.03, 0.022), loc=(0, 0.598, 0.015), rot=(-0.30, 0, 0), color="charcoal", **keep)
    for i, x in enumerate((-0.18, 0.0, 0.18)):
        c.paint(c.cyl("paint", 0.062, 0.062, 0.02, 10, loc=(x, 0.605, -0.075), rot=(math.pi / 2 - 0.30, 0, 0)), "paint", "bone", alpha=0.0)
        c.paint(c.cyl("paint", 0.074, 0.070, 0.014, 10, loc=(x, 0.612, -0.077), rot=(math.pi / 2 - 0.30, 0, 0)), "paint", "copper", alpha=0.0)
        c.paint(c.cyl("paint", 0.048, 0.048, 0.008, 10, loc=(x, 0.598, -0.072), rot=(math.pi / 2 - 0.30, 0, 0)), "paint", "charcoal", alpha=0.0)
        lean = (-0.7, 0.2, 0.9)[i]
        c.box("class_accent", (0.010, 0.012, 0.050), loc=(x + math.sin(lean) * 0.018, 0.592, -0.066), rot=(-0.30, lean, 0))
    for k in range(5):
        c.box("paint", (0.03, 0.02, 0.035), loc=(-0.16 + k * 0.08, 0.625, -0.165), rot=(-0.30, 0, 0), color="copper" if k % 2 else "bone", **keep)
    c.box("paint", (0.10, 0.30, 0.07), loc=(-0.52, 0.24, -0.29), color=dark, **keep)
    c.box("paint", (0.11, 0.31, 0.016), loc=(-0.52, 0.24, -0.328), color="charcoal", **keep)
    c.paint(c.cyl("paint", 0.035, 0.035, 0.03, 8, loc=(-0.52, 0.32, -0.245)), "paint", "copper", alpha=0.0)
    c.paint(c.cyl("paint", 0.028, 0.028, 0.03, 8, loc=(-0.52, 0.22, -0.245)), "paint", "bone", alpha=0.0)
    c.box("class_accent", (0.05, 0.03, 0.012), loc=(-0.52, 0.13, -0.252))
    for side in (-1, 1):
        c.rod("paint", (side * 0.22, 0.66, -0.20), (side * 0.30, 0.56, -0.50), 0.02, 6, color="charcoal", **keep)
        c.rod("paint", (side * 0.30, 0.56, -0.50), (side * 0.36, 0.40, -0.67), 0.02, 6, color="charcoal", **keep)
        c.paint(c.cyl("paint", 0.028, 0.028, 0.024, 6, loc=(side * 0.30, 0.56, -0.50)), "paint", "copper", alpha=0.0)
        c.rod("paint", (side * 0.12, 0.67, -0.20), (side * 0.14, 0.58, -0.66), 0.012, 5, color="copper", **keep)
        c.rod("paint", (side * 0.17, -0.20, -0.42), (side * 0.40, -0.36, -0.52), 0.02, 6, color="charcoal", **keep)
        c.rod("paint", (side * 0.40, -0.36, -0.52), (side * 0.60, -0.52, -0.43), 0.02, 6, color="charcoal", **keep)
    c.rod("paint", (-0.52, 0.10, -0.32), (-0.50, -0.05, -0.60), 0.012, 5, color="copper", **keep)
    c.rod("paint", (-0.50, -0.05, -0.60), (-0.30, -0.20, -0.67), 0.012, 5, color="copper", **keep)
    sb._sharpen(c)
    root = common.empty("BallLookCutawayCockpit")
    return root, c.to_object((0, 0, 0), root)


LOOKS = {"gyro": gyro, "bell": bell, "cutaway": cutaway, "cutaway_cockpit": cutaway_cockpit}
for _n in (2, 3, 4, 5):
    LOOKS["cutaway_c%d" % _n] = lambda n=_n: cutaway_heft(n)


def main():
    a = common.args()
    out = a["out"] or os.path.join(common.MODELS, "world_one")
    for look, build in LOOKS.items():
        common.reset()
        root, core = build()
        radius = common.max_radius(core)
        print("BALL_LOOK %s core radius %.4f limit %.3f triangles %d" % (look, radius, sb.CORE_LIMIT, common.tri_total(root)))
        if radius > sb.CORE_LIMIT + 1e-4:
            raise SystemExit("core out of the collider for " + look)
        common.export(root, os.path.join(out, "ball_look_%s.glb" % look))


main()
