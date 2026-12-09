"""Tarn's Hoberman mecha (PD-TARN): the shared base from shell_base.hoberman() in one iron
oxide lattice enamel, a bone seat, two hooked claw arms out to the sides just below 3 and 9 o'clock,
two curved claw blades on the WeaponRing's front arc at 11 and 1 o'clock, and a rope pull
drum low at the rear. Heft layers come from shell_tarn_plates.py.
Concept: artifacts/local/alpha/push/w13/concepts/codex/tarn/hero.png, chase.png and sheet.png
with concepts/codex/base/base-hero.png and mechanism.png (the approved set, docs/decisions.tsv
w13-look rows of 2026-10-10). Where a picture and ROSTER-LOOK disagree the sheet wins: oxide
goes on the lattice struts only (section 6, "Tarn's colour clash"), so the blade housings that
the picture paints oxide are petrol here.

  Under the 12 GiB prlimit address-space cap of tools/blender/PILOT-RIG.md:72:
    blender --background --threads 2 --python-exit-code 1 \
    --python tools/blender/shell_tarn.py -- [--out <file.glb>] [--variant teeth] [--count-only]

--variant teeth builds the earned Redjaw Teeth shell (CUSTOMIZE section 8,
shell_tarn_redjaw_teeth): the same machinery, sockets and sight cone; only the hub tread caps
change, to ten-sided toothed caps whose rims alternate long and short teeth.

Draws: 17, a documented exception to the 16-draw cap for Hoberman pilot mechas (cap:
docs/decisions.tsv 2026-10-10 w13-PD; exception: docs/decisions.tsv 2026-10-11 w13-PD, Tarn
17). The four claw jaws are each their own mesh so code can hinge them, each a bone paint body
plus a toothed class_accent strip along its biting edge (the tooth edges are the working
device, the only class_accent): 8. ClawHooks, the claw mounts in copper (arms, shoulders,
hinge bosses, ram sleeves), its own mesh so the carrier bank tilts it with the jaws: 1. Gyro and
GyroInner: 2. Core 2 (paint, copper; the rubber tread caps fold into paint in charcoal vertex
colour). Pod 2 (paint, copper): the copper lap bar is the ultimate control on every pilot, so
its copper keeps its own slot and never takes a paint tint (ROSTER-LOOK section 6; fix round 3
restores the slot that round 2 folded); its rubber folds into paint in charcoal. WeaponRing 2
(paint, and bare_metal for the two blades joined into it, since no clip swings them; its
rubber folds into paint in charcoal, as shell_tally.py does). The pull drum and its wraps
are rotationally symmetric and untextured, so they ride the Pod mesh and PullDrum is an empty
at the axle. check() prints COPPER and fails the build if copper slips under paint.

Rig (wave 46 E2-04, OPUS-FULL-3D-VISUAL-REVIEW section 1.5). Each jaw's origin is its hinge
pin and its local X is the pin (the right arm's hinge axis, the left arm's reversed, so the two
sides mirror): a clip row's turn about axis x swings the jaw cleanly about the pin, and a
negative angle opens the left upper jaw as a positive one opens the right (clips/tarn.json).
Each upper jaw drives a brass ram curved about its own hinge pin: the rod rides the jaw (paint
in brass, which an equipped paint tints as it tints the jaw; paint_mask_scan_test keeps the
alpha-0 take mask to two named parts) and the sleeve hangs off the copper hinge boss
on the Pod (copper), so the rod slides along the sleeve at any jaw angle without code and keeps
at least RAM_MIN_OVERLAP of its length inside from rest to RAM_OPEN degrees open. No new draw:
the rod is on the jaw's paint surface and the sleeve on the Pod's copper. The tooth strip is its
own closed island sunk into the jaw body and a little thinner than it, never welded to it, so
every jaw is watertight (review section 1.4).

Claw reach by class (CLAW_REACH) is not carried on the jaws: the base GLB's jaws and ClawTip
sit at class I reach and the layers' bone hooks show the longer reach. Moving the reach onto
the jaws needs loader or clip code outside this recipe (P-UNITS PD-TARN review, 2026-10-10).
"""
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
SKETCH = HERE.parents[1]
sys.path.insert(0, str(HERE))
import common
from common import Part
import polish
import shell_base as sb

SHELL_BAND = (3000, 11000)
TARGET_TRIS = 7376
VERT_CAP = 11600
RING_SEGS = 24
REACH_CAP = 1.75

BANK = (("ClampLever", "lever"), ("DrumLever", "lever"))
CONTROLS = dict(sb.CONTROLS)
CONTROLS.update({name: point for (name, _), point in zip(BANK, sb.BANK)})

CLAW_REACH = (0.675, 0.675, 0.70, 0.73, 0.765)
CLAW_CLOCK = math.radians(-25)
CLAW_LEAN = math.radians(0)
HINGE_RADIUS = 1.16
JAW_HEIGHT = 3.0
JAW_THICK = 0.10
BRACKET_R = 0.05
BRACKET_SIDE = 0.12
ARM_ROOT = 0.80
SHOULDER = (0.30, 0.34, 0.12)
BOSS = (0.085, 0.18)
TOOTH_BITE = 1.6
RAM_RADIUS = 0.30
RAM_OFFSET = 0.12
RAM_ROD_SECTION = 0.07
RAM_SLEEVE_SECTION = 0.11
RAM_ATTACH = 15.0
RAM_GAP = 8.0
RAM_ROD = 115.0
RAM_SLEEVE = 110.0
RAM_OPEN = 85.0
RAM_MIN_OVERLAP = 0.15
RAM_SEGS = 5
TOOTH_SINK = 0.008
TOOTH_DEPTH = 0.75
BLADE_X = 0.53
BLADE_THICK = 0.026
DRUM_CENTRE = Vector((0.0, -0.44, -0.54))
DRUM_RADIUS = 0.10
DRUM_HALF = 0.17


def claw_frame(sign):
    """(direction, hinge axis, opening direction) for the claw arm on side sign (+1 right)."""
    d = Vector((sign * math.cos(CLAW_LEAN) * math.cos(CLAW_CLOCK), math.sin(CLAW_LEAN),
                -math.cos(CLAW_LEAN) * math.sin(CLAW_CLOCK))).normalized()
    axis = d.cross(Vector((0, 0, 1))).normalized()
    up = axis.cross(d).normalized()
    if up.z < 0:
        axis, up = -axis, -up
    return d, axis, up


TOOTH_TOP = 0.014


def jaw_outlines(length, sign_v):
    """A jaw plate from the hinge (u 0) to its hooked tip (u length) as two outlines: the bone
    body (back and hook) down to the seam at v TOOTH_TOP, and the toothed strip along its biting
    edge, the only class_accent (P-UNITS PD-TARN; pilots/tarn.md section 5). The strip's top
    edge sits TOOTH_SINK inside the body, so the two are separate closed pieces that overlap
    rather than share the seam (a shared seam welds into non-manifold edges). sign_v +1 is the
    upper jaw, teeth on its lower edge. (u, v) pairs, counter-clockwise either way."""
    body = [(0.0, 0.0), (0.0, 0.045), (0.55 * length, 0.060), (0.86 * length, 0.048),
            (length, 0.006), (0.95 * length, -0.034), (0.88 * length, -0.004),
            (0.86 * length, TOOTH_TOP), (0.12 * length, TOOTH_TOP)]
    top = TOOTH_TOP + TOOTH_SINK
    teeth = [(0.12 * length, top), (0.86 * length, top), (0.88 * length, -0.004)]
    for k in range(4):
        u0 = 0.80 * length - k * 0.15 * length
        teeth.append((u0 - 0.04 * length, -0.024 * TOOTH_BITE))
        teeth.append((u0 - 0.075 * length, 0.004))
    teeth.append((0.12 * length, 0.004))
    out = []
    for pts in (body, teeth):
        pts = [(u, v * JAW_HEIGHT) for u, v in pts]
        out.append([(u, -v) for u, v in pts] if sign_v < 0 else list(reversed(pts)))
    return out


def claw_points(sign, reach):
    d, axis, up = claw_frame(sign)
    hinge = d * HINGE_RADIUS
    tip = d * (sb.LATTICE_OUTER + reach)
    return d, axis, up, hinge, tip


def socket(name, location, parent, direction=(0, 1, 0)):
    node = common.empty(name, location, parent)
    node.rotation_euler = Vector((0, 1, 0)).rotation_difference(Vector(direction)).to_euler()
    return node


def jaw_frame(sign):
    """The jaw's local X in Pod space: the hinge axis on the right, reversed on the left, so a
    positive turn opens the right upper jaw and a negative one the left (mirrored)."""
    _, axis, _ = claw_frame(sign)
    return axis * sign


def ram_overlap(open_deg):
    """The share of the ram rod's length inside its sleeve with the jaw open_deg open."""
    rod = (RAM_ATTACH - RAM_ROD + open_deg, RAM_ATTACH + open_deg)
    sleeve = (RAM_ATTACH - RAM_GAP - RAM_SLEEVE, RAM_ATTACH - RAM_GAP)
    return max(0.0, min(rod[1], sleeve[1]) - max(rod[0], sleeve[0])) / RAM_ROD


def _swing_matrix(hinge, d, up, axis, phi_deg=0.0, offset=0.0):
    """A frame at the hinge pin (offset along it) whose X points phi_deg round from d toward up
    in the jaw's swing plane, Y the tangent, Z the pin axis."""
    phi = math.radians(phi_deg)
    eu = d * math.cos(phi) + up * math.sin(phi)
    ev = up * math.cos(phi) - d * math.sin(phi)
    o = hinge + axis * offset
    return Matrix(((eu.x, ev.x, axis.x, o.x), (eu.y, ev.y, axis.y, o.y), (eu.z, ev.z, axis.z, o.z), (0, 0, 0, 1)))


def _arc_bar(part, slot, frame, radius, section, phi0, phi1, segs, color=None, alpha=1.0):
    """A closed square-section bar curved about the frame's Z from phi0 to phi1 degrees at
    radius, capped at both ends (8 segs + 4 triangles)."""
    h = section / 2
    quad = [(radius - h, -h), (radius + h, -h), (radius + h, h), (radius - h, h)]
    rows = []
    for k in range(segs + 1):
        a = math.radians(phi0 + (phi1 - phi0) * k / segs)
        ca, sa = math.cos(a), math.sin(a)
        rows.append([part.bm.verts.new(frame @ Vector((r * ca, r * sa, z))) for r, z in quad])
    faces = []
    for k in range(segs):
        a, b = rows[k], rows[k + 1]
        for i in range(4):
            j = (i + 1) % 4
            faces.append(part.bm.faces.new((a[i], b[i], b[j], a[j])))
    faces.append(part.bm.faces.new(list(reversed(rows[0]))))
    faces.append(part.bm.faces.new(rows[-1]))
    return part.paint(faces, slot, color, alpha)


def _block(part, slot, frame, centre, size, color=None, alpha=1.0):
    """A box in frame coordinates: centre and size along the frame's X, Y and Z."""
    m = frame @ Matrix.Translation(Vector(centre)) @ Matrix.Diagonal((*size, 1.0))
    r = bmesh.ops.create_cube(part.bm, size=1.0, matrix=m)
    return part.paint(part._faces(r["verts"]), slot, color, alpha)


def ram(jaw, pod_part, hinge, d, up, axis, side_sign):
    """The upper jaw's ram: the brass rod and its tie lug on the jaw, the copper sleeve with
    flanged cuff collars and rivets on the claw mounts. Both arcs are concentric with the hinge
    pin, so the rod slides along the sleeve as the jaw opens and never leaves it."""
    off = side_sign * RAM_OFFSET
    flat = _swing_matrix(hinge, d, up, axis, 0.0, off)
    _arc_bar(jaw, "paint", flat, RAM_RADIUS, RAM_ROD_SECTION, RAM_ATTACH - RAM_ROD, RAM_ATTACH, RAM_SEGS,
             color="brass")
    lug = _swing_matrix(hinge, d, up, axis, RAM_ATTACH, 0.0)
    _block(jaw, "paint", lug, (RAM_RADIUS, 0.0, off / 2), (0.092, 0.072, abs(off) + RAM_ROD_SECTION / 2),
           color="brass")
    # Clevis fastener boss on the brass tie lug.
    _block(jaw, "paint", lug, (RAM_RADIUS + 0.044, 0.0, off * 0.5), (0.022, 0.042, 0.042), color="charcoal")
    bottom = RAM_ATTACH - RAM_GAP - RAM_SLEEVE
    top_phi = RAM_ATTACH - RAM_GAP
    _arc_bar(pod_part, "copper", flat, RAM_RADIUS, RAM_SLEEVE_SECTION, bottom, top_phi, RAM_SEGS)
    # Stepped hydraulic sleeve gland collars (top & bottom) with hex bolt rivets.
    for cuff_phi, thick in ((bottom + 3.0, 0.136), (top_phi - 3.0, 0.140)):
        cuff = _swing_matrix(hinge, d, up, axis, cuff_phi, off)
        _block(pod_part, "copper", cuff, (RAM_RADIUS, 0.0, 0.0), (thick, 0.046, thick))
        for side_z in (-1, 1):
            at = cuff @ Vector((RAM_RADIUS, 0.0, side_z * (thick * 0.5 + 0.002)))
            sb._stud(pod_part, at, axis * side_z, 0.014, 0.010, "copper")
    spoke = _swing_matrix(hinge, d, up, axis, bottom + 4.0, off)
    inner = BOSS[0] - 0.01
    outer = RAM_RADIUS - RAM_SLEEVE_SECTION / 2 + 0.008
    _block(pod_part, "copper", spoke, ((inner + outer) / 2, 0.0, 0.0), (outer - inner, 0.064, 0.064))


def _plane_prism(part, slot, outline, depth, origin, eu, ev, color=None):
    """part.prism with a frame: outline (u, v) in the plane spanned by eu and ev at origin."""
    ew = eu.cross(ev).normalized()
    m = Matrix((
        (eu.x, ev.x, ew.x, origin.x),
        (eu.y, ev.y, ew.y, origin.y),
        (eu.z, ev.z, ew.z, origin.z),
        (0, 0, 0, 1)))
    return part.prism(slot, outline, depth, matrix=m, color=color)


def claws(pod):
    """The claw mounts (arms, bolted knuckle gussets, shoulders, hinge bosses and riveted ram
    sleeves) as one copper mesh, ClawHooks, under the Pod; four two-surface jaws hinged at the arm
    ends; ClawPivot and ClawTip sockets."""
    extra = Part("ClawHooks")
    points = {}
    for side, sign in (("R", 1), ("L", -1)):
        d, axis, up, hinge, tip = claw_points(sign, CLAW_REACH[0])
        side_off = -sign * BRACKET_SIDE
        root = d * ARM_ROOT + axis * side_off
        extra.rod("copper", root, hinge - d * 0.03 + axis * side_off, BRACKET_R, 6)
        sh_frame = _swing_matrix(hinge, d, up, axis, 0.0, side_off)
        with extra.region(bevel=0.007, subsurf=0):
            _block(extra, "copper", sh_frame, (1.0 - HINGE_RADIUS, 0.0, 0.0), SHOULDER)
        # Heavy bolted knuckle gusset cheek plates framing the shoulder and hinge clevis.
        for g_off in (-0.095, 0.095):
            gf = _swing_matrix(hinge, d, up, axis, 0.0, side_off + g_off)
            _block(extra, "copper", gf, (1.0 - HINGE_RADIUS + 0.055, 0.0, 0.0), (0.22, 0.24, 0.036))
            for by in (-0.07, 0.07):
                bolt_at = gf @ Vector((1.0 - HINGE_RADIUS + 0.06, by, (0.018 if g_off > 0 else -0.018)))
                sb._stud(extra, bolt_at, axis * (1 if g_off > 0 else -1), 0.017, 0.012, "copper")
        extra.rod("copper", hinge - axis * BOSS[1], hinge + axis * BOSS[1], BOSS[0], 8)
        # Stepped outer knuckle pivot caps on both ends of the hinge axle.
        for cap_s in (-1, 1):
            extra.rod("copper", hinge + axis * (cap_s * (BOSS[1] - 0.01)),
                      hinge + axis * (cap_s * (BOSS[1] + 0.024)), BOSS[0] * 0.72, 6)
        length = (tip - hinge).length
        x_axis = jaw_frame(sign)
        yaw = math.atan2(x_axis.y, x_axis.x)
        for label, sign_v in (("Upper", 1), ("Lower", -1)):
            jaw = Part("Claw" + label + "." + side)
            body, teeth = jaw_outlines(length, sign_v)
            _plane_prism(jaw, "paint", body, JAW_THICK, hinge, d, up, color="bone")
            # Chamfered charcoal dorsal armor spine and bolted knuckle cheek plate on each jaw.
            spine = [(0.14 * length, sign_v * 0.044 * JAW_HEIGHT), (0.56 * length, sign_v * 0.064 * JAW_HEIGHT),
                     (0.84 * length, sign_v * 0.052 * JAW_HEIGHT), (0.82 * length, sign_v * 0.034 * JAW_HEIGHT),
                     (0.16 * length, sign_v * 0.028 * JAW_HEIGHT)]
            if sign_v > 0:
                spine = list(reversed(spine))
            _plane_prism(jaw, "paint", spine, JAW_THICK + 0.016, hinge, d, up, color="charcoal")
            jf = _swing_matrix(hinge, d, up, axis, 0.0, 0.0)
            _block(jaw, "paint", jf, (0.09 * length, sign_v * 0.025 * JAW_HEIGHT, 0.0),
                   (0.11, 0.09, JAW_THICK + 0.022), color="petrol")
            _plane_prism(jaw, "class_accent", teeth, JAW_THICK * TOOTH_DEPTH, hinge, d, up)
            if sign_v > 0:
                ram(jaw, extra, hinge, d, up, axis, sign)
            bmesh.ops.rotate(jaw.bm, cent=hinge, matrix=Matrix.Rotation(-yaw, 3, "Z"), verts=jaw.bm.verts[:])
            sb._sharpen(jaw)
            obj = jaw.to_object(tuple(hinge), pod)
            obj.rotation_euler = (0.0, 0.0, yaw)
        socket("ClawPivot." + side, tuple(hinge), pod, tuple(axis))
        socket("ClawTip." + side, tuple(tip), pod, tuple(d))
        points[side] = {"pivot": hinge, "tip": tip, "dir": d}
    sb._sharpen(extra)
    return extra, points


def drum_parts(pod):
    """The rope pull drum, its stepped flanged copper cheeks, bolted side stays, and cable wraps
    on the Pod mesh; PullDrum is an empty at the axle and PullExit the socket at the rope mouth."""
    extra = Part("TarnPodDrum")
    c = DRUM_CENTRE
    for sx in (-1, 1):
        extra.cyl("copper", 0.132, 0.126, 0.022, 8, loc=(sx * (DRUM_HALF + 0.012), c.y, c.z), rot=(0, math.pi / 2, 0))
        extra.cyl("copper", 0.064, 0.056, 0.036, 6, loc=(sx * (DRUM_HALF + 0.026), c.y, c.z), rot=(0, math.pi / 2, 0))
        extra.rod("rubber", (sx * 0.15, -0.10, -0.40), (sx * (DRUM_HALF + 0.012), c.y, c.z), 0.020, 6)
        extra.box("copper", (0.024, 0.055, 0.055), loc=(sx * (DRUM_HALF + 0.024), c.y + 0.04, c.z + 0.04))
    extra.cyl("rubber", DRUM_RADIUS, DRUM_RADIUS, 2 * DRUM_HALF, 10, loc=tuple(c), rot=(0, math.pi / 2, 0))
    for k in (-1.0, 0.0, 1.0):
        extra.ring("rubber", DRUM_RADIUS - 0.002, DRUM_RADIUS + 0.013, 0.032, 10, loc=(c.x + k * 0.088, c.y, c.z),
                   rot=(0, math.pi / 2, 0))
    drum_obj = common.empty("PullDrum", tuple(c), pod)
    drum_obj["world_origin"] = list(c)
    exit_point = c + Vector((0, -(DRUM_RADIUS + 0.012), 0))
    socket("PullExit", tuple(exit_point), pod, (0, -1, 0))
    sb._sharpen(extra)
    return extra, exit_point


def blade_outline():
    """A sickle in (forward u, vertical v) from the root at the band: outer edge forward."""
    return list(reversed([(0.0, 0.038), (0.075, 0.032), (0.130, -0.012), (0.156, -0.082), (0.142, -0.172),
                          (0.105, -0.252), (0.082, -0.256), (0.096, -0.168), (0.088, -0.092), (0.058, -0.042),
                          (0.0, -0.036)]))


def blades(ring):
    """Two beveled curved claw blades in bare_metal and their riveted petrol housings on the
    ring's paint, plus rear yoke mounting cleats, all joined into the WeaponRing mesh."""
    housing = Part("TarnRingHousing")
    for side, sign in (("R", 1), ("L", -1)):
        x = sign * BLADE_X
        y0 = math.sqrt(sb.RING_BAND[1] ** 2 - x * x) - 0.012
        housing.box("paint", (0.112, 0.068, 0.112), loc=(x, y0 + 0.012, sb.RING_BAND[3]), color="petrol")
        housing.box("paint", (0.120, 0.032, 0.026), loc=(x, y0 + 0.022, sb.RING_BAND[3] + 0.048), color="charcoal")
        housing.box("paint", (0.120, 0.032, 0.026), loc=(x, y0 + 0.022, sb.RING_BAND[3] - 0.048), color="charcoal")
        root = Vector((x, y0 + 0.035, sb.RING_BAND[3]))
        _plane_prism(housing, "bare_metal", blade_outline(), BLADE_THICK, root,
                     Vector((0, 1, 0)), Vector((0, 0, 1)))
        # Thickened dorsal spine bevel along the sickle blade root.
        spine = [(0.0, 0.030), (0.072, 0.026), (0.120, -0.010), (0.132, -0.065),
                 (0.106, -0.065), (0.085, -0.015), (0.0, -0.014)]
        _plane_prism(housing, "bare_metal", list(reversed(spine)), BLADE_THICK + 0.012, root,
                     Vector((0, 1, 0)), Vector((0, 0, 1)))
    # Twin rear mounting prongs on the equatorial ring (matching shell_tarn_ref rear view).
    b_out = sb.RING_BAND[1]
    for sx in (-0.42, 0.42):
        ry = -math.sqrt(b_out ** 2 - sx * sx)
        housing.box("paint", (0.048, 0.034, 0.105), loc=(sx, ry - 0.004, sb.RING_BAND[3] - 0.012), color="petrol")
        housing.box("paint", (0.028, 0.024, 0.075), loc=(sx, ry - 0.018, sb.RING_BAND[3] - 0.072), color="charcoal")
    sb._sharpen(housing)
    return housing


def tarn_ring(enamel_band="bone"):
    """24-segment equatorial band with riveted clamp blocks and dark stud collar (no neutral seat)."""
    r = Part("WeaponRing")
    b_in, b_out, b_h, b_z = sb.RING_BAND
    r.ring("paint", b_in, b_out, b_h, RING_SEGS, loc=(0, 0, b_z), color=enamel_band)
    for k in range(10):
        a = (k + 0.5) * math.tau / 10
        r.box("rubber", (0.062, b_out - b_in + 0.014, b_h + 0.014), loc=((b_in + b_out) / 2 * math.cos(a),
              (b_in + b_out) / 2 * math.sin(a), b_z), rot=(0, 0, a + math.pi / 2))
    c_in, c_out, c_h, c_z = sb.RING_COLLAR
    r.ring("rubber", c_in, c_out, c_h, 20, loc=(0, 0, c_z))
    for k in range(12):
        a = k * math.tau / 12 + 0.13
        n = Vector((math.cos(a), math.sin(a), 0))
        sb._stud(r, n * (c_out + 0.002) + Vector((0, 0, c_z)), n, 0.012, 0.006, "rubber")
    sb._sharpen(r)
    return r


def tarn_gimbal():
    """20-segment nested gimbal rings inside the cage."""
    outer = Part("Gyro")
    outer.ring("rubber", sb.GIMBAL_OUTER[0], sb.GIMBAL_OUTER[1], sb.GIMBAL_DEPTH, 20, rot=(math.pi / 2, 0, 0))
    sb._sharpen(outer)
    inner = Part("GyroInner")
    inner.ring("rubber", sb.GIMBAL_INNER[0], sb.GIMBAL_INNER[1], sb.GIMBAL_DEPTH, 20, rot=(math.pi / 2, 0, 0))
    for side in (-1, 1):
        inner.box("rubber", (0.05, sb.GIMBAL_DEPTH + 0.02, sb.GIMBAL_OUTER[1] - sb.GIMBAL_INNER[0]),
                  loc=(0, 0, side * (sb.GIMBAL_INNER[0] + sb.GIMBAL_OUTER[1]) / 2))
    sb._sharpen(inner)
    return outer, inner


def join_into(target, part_obj):
    """Joins part_obj's mesh into target's and folds duplicate material slots, so the target
    keeps one surface per slot (one draw each)."""
    bpy.ops.object.select_all(action="DESELECT")
    part_obj.select_set(True)
    target.select_set(True)
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.join()
    mesh = target.data
    first = {}
    remap = {}
    for i, mat in enumerate(mesh.materials):
        first.setdefault(mat.name, i)
        remap[i] = first[mat.name]
    for poly in mesh.polygons:
        poly.material_index = remap[poly.material_index]
    for i in reversed(range(len(mesh.materials))):
        if remap[i] != i:
            mesh.materials.pop(index=i)
    order = sorted(set(remap.values()))
    if order != list(range(len(order))):
        dense = {old: new for new, old in enumerate(order)}
        for poly in mesh.polygons:
            poly.material_index = dense[poly.material_index]


def fold_slot(obj, slot, color):
    """Moves obj's faces on slot onto its paint surface in color (vertex colour) and drops the
    slot, so obj spends one draw fewer (shell_tally.py fold_rubber, generalised). Returns the
    faces moved."""
    names = [m.name for m in obj.data.materials]
    if slot not in names or "paint" not in names:
        return 0
    src, pai = names.index(slot), names.index("paint")
    rgba = common.rgba(color)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    col = bm.loops.layers.float_color.get("Color")
    moved = 0
    for f in bm.faces:
        if f.material_index == src:
            f.material_index = pai
            for loop in f.loops:
                loop[col] = rgba
            moved += 1
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.pop(index=src)
    return moved


def drop_neutral_seat(ring):
    """Removes PD-0's neutral weapon seat (box and rod at 12 o'clock past the band); Tarn's
    blades take the front arc. The 12 o'clock clamp block on the band stays."""
    bm = bmesh.new()
    bm.from_mesh(ring.data)
    gone = [v for v in bm.verts if v.co.y > sb.RING_BAND[1] + 0.01 and abs(v.co.x) < 0.08]
    bmesh.ops.delete(bm, geom=gone, context="VERTS")
    seen = set()
    remnants = []
    for f in bm.faces:
        if f in seen:
            continue
        island, todo = [], [f]
        seen.add(f)
        while todo:
            g = todo.pop()
            island.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h)
                        todo.append(h)
        if any(e.is_boundary for g in island for e in g.edges):
            remnants.extend(island)
    bmesh.ops.delete(bm, geom=remnants, context="FACES_ONLY")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(ring.data)
    bm.free()


def toothed_caps(core):
    """Redjaw Teeth: every hub's ten-sided tread cap alternates long and short teeth."""
    hubs, _, _ = sb.lattice_layout()
    rubber = [i for i, m in enumerate(core.data.materials) if m.name == "rubber"][0]
    bm = bmesh.new()
    bm.from_mesh(core.data)
    cap_verts = {v for f in bm.faces if f.material_index == rubber for v in f.verts}
    groups = {}
    for v in cap_verts:
        n = v.co.normalized()
        h = max(range(len(hubs)), key=lambda i: n.dot(hubs[i]))
        groups.setdefault(h, []).append(v)
    for h, verts in groups.items():
        d = hubs[h]
        e1, e2 = sb._frame(d)
        angles = sorted({round(math.atan2((v.co - d * v.co.dot(d)).dot(e2), (v.co - d * v.co.dot(d)).dot(e1)), 4) for v in verts})
        rank = {a: i for i, a in enumerate(angles)}
        for v in verts:
            along = d * v.co.dot(d)
            off = v.co - along
            a = round(math.atan2(off.dot(e2), off.dot(e1)), 4)
            if rank[a] % 2:
                v.co = along + off * 0.62
    bm.to_mesh(core.data)
    bm.free()
    return len(groups)


def smooth_studs(core):
    """Shades the Core's closed pin studs (shell_base._stud: four triangles round four corners)
    smooth, so the exporter writes each with 4 vertices instead of 12. E1-03's closed lattice
    (72469a0ff) faceted them and lifted a rebuilt Tarn to 12,684 split vertices, past the shell
    class's 11,600; this keeps Tarn inside it until the base's _stud shades them itself (a no-op
    then). Returns the studs shaded."""
    bm = bmesh.new()
    bm.from_mesh(core.data)
    seen = set()
    count = 0
    for f in bm.faces:
        if f in seen:
            continue
        island, todo = [], [f]
        seen.add(f)
        while todo:
            g = todo.pop()
            island.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h)
                        todo.append(h)
        verts = {v for g in island for v in g.verts}
        if len(island) == 4 and len(verts) == 4 and all(len(g.verts) == 3 for g in island):
            for g in island:
                g.smooth = True
                for e in g.edges:
                    e.smooth = True
            count += 1
    bm.to_mesh(core.data)
    bm.free()
    return count


def build_shell(variant=""):
    common.SLOTS["class_accent"] = {"color": "oxide", "emit": 0.5, "rough": 0.5}
    sides = 10 if variant == "teeth" else 6
    saved = (sb.weapon_ring, sb.gimbal)
    polish.enable(detail=1, bevel=0.0, sharp_angle=65.0, subsurf=0, ao=False, edge=0.0)
    sb.weapon_ring, sb.gimbal = tarn_ring, tarn_gimbal
    try:
        shell = sb.hoberman("Tarn", enamel="oxide", seat="bone", bank=BANK, hub_sides=6, cap_sides=sides)
        root, pod, ring, core = shell["root"], shell["pod"], shell["ring"], shell["core"]
        if variant == "teeth":
            print("TEETH caps toothed on %d hubs" % toothed_caps(core))
        print("STUDS shaded smooth: %d" % smooth_studs(core))
        mounts, points = claws(pod)
        mounts.to_object((0, 0, 0), pod)
        drum_extra, exit_point = drum_parts(pod)
        join_into(pod, drum_extra.to_object((0, 0, 0), pod))
        join_into(ring, blades(ring).to_object((0, 0, 0), ring))
        folds = {
            "Core rubber": fold_slot(core, "rubber", "charcoal"),
            "Pod rubber": fold_slot(pod, "rubber", "charcoal"),
            "WeaponRing rubber": fold_slot(ring, "rubber", "charcoal"),
        }
        print("FOLDS " + ", ".join("%s %d faces" % kv for kv in folds.items()))
        socket("RendContact", (0, 0.23, -0.79), pod, (0, 0, -1))
        bpy.context.view_layer.update()
        return shell, points, exit_point
    finally:
        sb.weapon_ring, sb.gimbal = saved
        common.POLISH = None
        common.DETAIL = 1


def counts(root, skip):
    tris = verts = draws = 0
    for o in common.tree(root):
        if o.type != "MESH" or o.name in skip:
            continue
        tris += common.tris(o)
        verts += len(o.data.vertices)
        draws += len({p.material_index for p in o.data.polygons})
    return tris, verts, draws


def check(shell, points):
    """Tarn's own checks on top of finish(): claw reach and clock, every mesh inside the reach
    cap, the jaws single-material, oxide only on the lattice."""
    ok = True
    for side, p in points.items():
        reach = p["tip"].length - sb.LATTICE_OUTER
        clock = math.degrees(math.atan2(-p["dir"].z, abs(p["dir"].x)))
        print("CLAW %s tip reach %.3f past the lattice at radius %.3f, Z %.3f, %.1f degrees from 3/9 o'clock, negative above"
              % (side, reach, p["tip"].length, p["tip"].z, clock))
        ok &= abs(reach - CLAW_REACH[0]) < 0.005 and p["tip"].z > sb.LOW_Z
    for side, sign in (("R", 1), ("L", -1)):
        want = jaw_frame(sign)
        for label in ("Upper", "Lower"):
            o = bpy.data.objects["Claw%s.%s" % (label, side)]
            pivot = bpy.data.objects["ClawPivot." + side]
            x = o.matrix_world.to_3x3() @ Vector((1, 0, 0))
            at = (o.matrix_world.translation - pivot.matrix_world.translation).length
            good = (x - want).length < 1e-5 and at < 1e-6
            print("HINGE %s.%s origin %.6f from ClawPivot, local X off the pin by %.6f %s"
                  % (label, side, at, (x - want).length, "ok" if good else "BAD"))
            ok &= good
    shares = {deg: ram_overlap(deg) for deg in (0.0, 55.0, 70.0, 80.0, RAM_OPEN)}
    print("RAM rod inside its sleeve: " + ", ".join("%.0f deg open %.0f%%" % (k, 100 * v) for k, v in shares.items())
          + "; minimum %.0f%%" % (100 * RAM_MIN_OVERLAP))
    ok &= min(shares.values()) >= RAM_MIN_OVERLAP and ram_overlap(-1.0) <= 1.0
    far = max(common.max_radius(o) for o in common.tree(shell["root"]) if o.type == "MESH" and o.name != shell["pilot"].name)
    print("REACH max radius %.3f cap %.2f %s" % (far, REACH_CAP, "ok" if far <= REACH_CAP else "OUT"))
    ok &= far <= REACH_CAP
    for o in common.tree(shell["pod"]):
        if o.name.startswith(("ClawUpper", "ClawLower")) and o.type == "MESH":
            names = sorted(m.name for m in o.data.materials)
            used = {o.data.materials[p.material_index].name for p in o.data.polygons}
            ok &= names == ["class_accent", "paint"] and used == {"class_accent", "paint"}
    oxide = Vector(common.rgba("oxide")[:3])
    for o in common.tree(shell["root"]):
        if o.type != "MESH" or o == shell["core"] or not o.data.color_attributes:
            continue
        col = o.data.color_attributes["Color"]
        paint = [i for i, m in enumerate(o.data.materials) if m.name == "paint"]
        for poly in o.data.polygons:
            if poly.material_index in paint:
                c = Vector(col.data[poly.loop_indices[0]].color[:3])
                if (c - oxide).length < 0.01:
                    print("OXIDE off the lattice on", o.name)
                    ok = False
                    break
    copper = Vector(common.rgba("copper")[:3])
    for o in (shell["pod"], shell["core"]):
        mats = [m.name for m in o.data.materials]
        used = {mats[p.material_index] for p in o.data.polygons}
        metal = o.data.materials[mats.index("copper")].node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value \
            if "copper" in mats else -1.0
        good = "copper" in used and abs(metal - 0.6) < 1e-6
        print("COPPER %s slot %s, metallic %.2f %s" % (o.name, "used" if "copper" in used else "MISSING", metal, "ok" if good else "BAD"))
        ok &= good
    for o in common.tree(shell["root"]):
        if o.type != "MESH" or o.name == shell["pilot"].name or not o.data.color_attributes:
            continue
        col = o.data.color_attributes["Color"]
        paint = [i for i, m in enumerate(o.data.materials) if m.name == "paint"]
        for poly in o.data.polygons:
            if poly.material_index in paint:
                c = Vector(col.data[poly.loop_indices[0]].color[:3])
                if (c - copper).length < 0.01:
                    print("COPPER under paint on", o.name)
                    ok = False
                    break
    return ok


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    variant = argv[argv.index("--variant") + 1] if "--variant" in argv else ""
    common.reset()
    shell, points, _ = build_shell(variant)
    tris, verts, draws = counts(shell["root"], (shell["pilot"].name,))
    print("HOBERMAN Tarn%s tris=%d verts=%d draws=%d target=%d %s; vert cap %d %s"
          % (" teeth" if variant else "", tris, verts, draws, TARGET_TRIS,
             "fits" if tris <= TARGET_TRIS else "over target", VERT_CAP, "ok" if verts <= VERT_CAP else "OUT"))
    ok = check(shell, points)
    if "--count-only" in argv:
        return
    default = "shell_tarn_redjaw_teeth.glb" if variant == "teeth" else "shell_tarn.glb"
    out = common.args()["out"] or str(SKETCH / "assets/models/world_one" / default)
    sb.finish("Tarn", shell["root"], shell["core"], shell["pilot"], shell_band=SHELL_BAND,
              pod_obj=shell["pod"], out=out)
    if not ok or verts > VERT_CAP:
        raise SystemExit("Tarn shell checks failed")
    print("TARN_SHELL: PASS", tris, "triangles", verts, "vertices", draws, "draws")


if __name__ == "__main__":
    main()
