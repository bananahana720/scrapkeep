"""Tarn's heft layers (PD-TARN): shell_tarn_c2.glb to shell_tarn_c5.glb, the detail shells the
loader shows up to the heft class (CUSTOMIZE section 6). Each layer has the base's top-level
Core and Pod split; each part is one mesh on the paint slot (one draw), so the equipped paint
reaches every panel. Thick bone and petrol slabs scored with claw marks hang from the Pod
just inside the lattice (outer face 0.92, 0.04 thick, ROSTER-LOOK sections 2 and 5); no panel
enters the sight cone, the front face gap or a claw arm's gap.

  II   the six lowest gaps, every panel below Z -0.35
  III  the side gaps, the claw hooks out to 0.70 m past the lattice, and (Core part) thicker
       tread-cap rims, so class III is two draws (registry exception); the hooks (here and at IV
       and V) are their own ClawHooks mesh under Pod, one more draw, so the carrier bank tilts
       them with the claw arms (hero_assets BRACKET_PARTS)
  IV   most remaining gaps (the crown stays open), hooks to 0.73 m, hinge guards on both claw
       arms and a slab skirt round the pull drum
  V    every remaining non-sight gap, the heavy hooks to 0.765 m (1.74 m from the centre) with a
       second tooth row

Concept: artifacts/local/alpha/push/w13/concepts/codex/tarn/sheet.png (GAP PANEL, heft I, III
and V) and hero.png.

  Run as shell_tarn.py's header shows, under the same 12 GiB prlimit address-space cap:
    blender --background --threads 2 --python-exit-code 1 \
    --python tools/blender/shell_tarn_plates.py -- [--outdir <dir>]
"""
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
SKETCH = HERE.parents[1]
sys.path.insert(0, str(HERE))
import common
from common import Part
import shell_base as sb
import shell_tarn as st

LAYER_CAP = (1500, 3000)
PANEL_OUT = 0.92
PANEL_IN = 0.88
PANEL_SHRINK = 0.80
LOW_Z = -0.35
CLAW_GAP = math.radians(24)
FRONT = Vector((0.0, 1.0, 0.12)).normalized()


def gap_diamonds():
    """(centre direction, four corner directions) per gap: the two five-way hubs on its long
    axis and the two three-way hubs on its short one."""
    hubs, _, gaps = sb.lattice_layout()
    out = []
    for g in gaps:
        five = sorted(hubs[:12], key=lambda h: -h.dot(g))[:2]
        three = sorted(hubs[12:], key=lambda h: -h.dot(g))[:2]
        out.append((g, [five[0], three[0], five[1], three[1]]))
    return out


def in_cone(p, head=sb.HEAD):
    d = Vector(p) - head
    if d.length < 1e-6:
        return False
    d.normalize()
    cos_half = math.cos(math.radians(sb.SIGHT_HALF_ANGLE))
    axes = [(e - head).normalized() for e in sb.CHASE_EYES] + [FRONT]
    return any(d.dot(a) > cos_half for a in axes)


def corners_at(g, corners, radius):
    out = []
    for c in corners:
        p = g + (c - g) * PANEL_SHRINK
        out.append(p.normalized() * radius)
    return out


def eligible():
    """Gap indices a panel may fill: not in the sight cone (chase eyes and the front face
    view), not on a claw arm's path."""
    claw_dirs = [st.claw_frame(s)[0] for s in (1, -1)]
    ok = []
    for i, (g, corners) in enumerate(gap_diamonds()):
        pts = corners_at(g, corners, PANEL_OUT) + [g * PANEL_OUT]
        if any(in_cone(p) for p in pts):
            continue
        if any(g.angle(d) < CLAW_GAP for d in claw_dirs):
            continue
        ok.append(i)
    return ok


def assign():
    """Gap indices per class, II to V, each gap in one class only."""
    diamonds = gap_diamonds()
    free = eligible()
    low = [i for i in free if all(p.z < LOW_Z for p in corners_at(*diamonds[i], PANEL_OUT))]
    c2 = sorted(low, key=lambda i: diamonds[i][0].z)[:6]
    rest = [i for i in free if i not in c2]
    c3 = [i for i in rest if abs(diamonds[i][0].x) > 0.55 and diamonds[i][0].z < 0.45]
    rest = [i for i in rest if i not in c3]
    c4 = [i for i in rest if diamonds[i][0].z < 0.55]
    c5 = [i for i in rest if i not in c4]
    return {2: c2, 3: c3, 4: c4, 5: c5}


def _closed_strip(p, quad, normal, depth, color):
    """Watertight flush plate detail: polygon on the face closed to a buried apex behind it."""
    n = Vector(normal).normalized()
    pts = [Vector(q) for q in quad]
    if (pts[1] - pts[0]).cross(pts[2] - pts[0]).dot(n) < 0:
        pts.reverse()
    rim = [p.bm.verts.new(q) for q in pts]
    tip = p.bm.verts.new(sum(pts, Vector()) / len(pts) - n * depth)
    k = len(rim)
    faces = [p.bm.faces.new(rim)] + [p.bm.faces.new((rim[(i + 1) % k], rim[i], tip)) for i in range(k)]
    return p.paint(faces, "paint", color)


def slab(p, g, corners, index, heft_class=2):
    """One thick watertight beveled armor slab: chamfered frustum face, closed claw scores
    and corner bolt studs escalating from c2 to c5."""
    in_pts = corners_at(g, corners, PANEL_IN)
    c_dir = g.normalized()
    top_pts = [(c_dir + (c.normalized() - c_dir) * 0.80).normalized() * PANEL_OUT
               for c in corners_at(g, corners, PANEL_OUT)]
    if (in_pts[1] - in_pts[0]).cross(in_pts[2] - in_pts[0]).dot(c_dir) < 0:
        in_pts.reverse()
        top_pts.reverse()
    top = [p.bm.verts.new(c) for c in top_pts]
    inner = [p.bm.verts.new(c) for c in in_pts]
    color = "petrol" if index % 3 == 0 else "bone"
    bevel_color = "charcoal" if heft_class >= 3 else color
    top_f = [p.bm.faces.new(top)]
    bevel_f = [p.bm.faces.new((inner[k], inner[(k + 1) % 4], top[(k + 1) % 4], top[k])) for k in range(4)]
    back_f = [p.bm.faces.new(list(reversed(inner)))]
    p.paint(top_f, "paint", color)
    p.paint(bevel_f, "paint", bevel_color)
    p.paint(back_f, "paint", "charcoal")
    centre = g * (PANEL_OUT + 0.0018)
    e_long = (corners[0] - corners[2]).normalized()
    e_long = (e_long - g * e_long.dot(g)).normalized()
    e_short = g.cross(e_long).normalized()
    across = (e_long * 0.55 + e_short).normalized()
    along = g.cross(across).normalized()
    score = "bone" if color == "petrol" else "charcoal"
    marks = (-0.5, 0.5) if heft_class <= 3 else (-1, 0, 1)
    for k in marks:
        mid = centre + along * (0.036 * k)
        a, b = mid - across * 0.068, mid + across * 0.068
        w = along * 0.0075
        _closed_strip(p, (a - w, b - w, b + w, a + w), g, 0.010, score)
    # Corner hex rivets on c3..c5 slabs.
    if heft_class >= 3:
        for v_pt in (top_pts[0], top_pts[2]):
            at = (centre + v_pt) * 0.5 + g * 0.0005
            sb._stud(p, at, g, 0.013, 0.008, "paint", "charcoal")


HOOK_OFFSET = 0.095
HOOK_THICK = 0.06
HOOK_HEIGHT = 2.6


def hook(p, side_sign, reach, teeth=False):
    """A fixed beveled hooked claw finger beside the jaws on the claw arm's bracket, out to
    reach past the lattice; teeth adds the second tooth row and dorsal rib spine (class V)."""
    d, axis, up, hinge, tip = st.claw_points(side_sign, reach)
    length = (tip - hinge).length
    base = hinge - axis * (side_sign * HOOK_OFFSET)
    pts = [(0.0, 0.0), (0.0, 0.032), (0.6 * length, 0.046), (0.92 * length, 0.032),
           (length, -0.005), (0.97 * length, -0.05), (0.90 * length, -0.012)]
    if teeth:
        for k in range(3):
            u0 = 0.78 * length - k * 0.16 * length
            pts += [(u0 - 0.04 * length, -0.03), (u0 - 0.08 * length, -0.004)]
    pts.append((0.1 * length, -0.004))
    pts = [(u, v * HOOK_HEIGHT) for u, v in pts]
    st._plane_prism(p, "paint", list(reversed(pts)), HOOK_THICK, base, d, up, color="bone")
    # Bolted charcoal reinforcement spine along the outer hook back.
    rib = [(0.12 * length, 0.024 * HOOK_HEIGHT), (0.58 * length, 0.048 * HOOK_HEIGHT),
           (0.86 * length, 0.034 * HOOK_HEIGHT), (0.84 * length, 0.018 * HOOK_HEIGHT),
           (0.14 * length, 0.014 * HOOK_HEIGHT)]
    st._plane_prism(p, "paint", list(reversed(rib)), HOOK_THICK + 0.014, base, d, up, color="charcoal")
    return tip


def thick_caps(p):
    """Class III: a closed watertight chamfered hexagonal rubber-dark tread cap over every hub,
    on paint charcoal, kept inside the core limit."""
    hubs, _, _ = sb.lattice_layout()
    r_out, r_top, lo, hi, sides = 0.088, 0.079, 0.950, 0.978, 6
    for d in hubs:
        e1, e2 = sb._frame(d)
        ring = [math.cos(k * math.tau / sides) * e1 + math.sin(k * math.tau / sides) * e2 for k in range(sides)]
        top = [p.bm.verts.new(d * hi + r_top * q) for q in ring]
        bot = [p.bm.verts.new(d * lo + r_out * q) for q in ring]
        faces = [p.bm.faces.new(top), p.bm.faces.new(list(reversed(bot)))]
        faces += [p.bm.faces.new((bot[k], bot[(k + 1) % sides], top[(k + 1) % sides], top[k]))
                  for k in range(sides)]
        bmesh.ops.recalc_face_normals(p.bm, faces=faces)
        p.paint(faces, "paint", "charcoal")


def guards(p, hooks):
    """Class IV: a petrol armored guard with end cuffs round each claw hinge (on ClawHooks so it
    banks against a wall), and a ribbed bone slab skirt under the drum on the Pod."""
    for sign in (1, -1):
        _, axis, up, hinge, _ = st.claw_points(sign, st.CLAW_REACH[0])
        hooks.rod("paint", hinge - axis * (st.BOSS[1] + 0.022), hinge + axis * (st.BOSS[1] + 0.022),
                  st.BOSS[0] + 0.025, 6, color="petrol")
        for s_end in (-1, 1):
            c0 = hinge + axis * (s_end * (st.BOSS[1] + 0.002))
            c1 = hinge + axis * (s_end * (st.BOSS[1] + 0.028))
            hooks.rod("paint", c0, c1, st.BOSS[0] + 0.032, 6, color="charcoal")
    c = st.DRUM_CENTRE
    p.ring("paint", st.DRUM_RADIUS + 0.018, st.DRUM_RADIUS + 0.032, 2 * st.DRUM_HALF + 0.04, 6,
           loc=tuple(c), rot=(0, math.pi / 2, 0), arc=(math.pi * 0.35, math.pi * 1.25), color="bone")
    for sx in (-1, 1):
        p.ring("paint", st.DRUM_RADIUS + 0.020, st.DRUM_RADIUS + 0.038, 0.024, 6,
               loc=(c.x + sx * (st.DRUM_HALF + 0.012), c.y, c.z), rot=(0, math.pi / 2, 0),
               arc=(math.pi * 0.35, math.pi * 1.25), color="petrol")


def layer(n, gaps):
    root = common.empty("ShellTarnC%d" % n)
    diamonds = gap_diamonds()
    pod = Part("Pod")
    for i in gaps:
        slab(pod, diamonds[i][0], diamonds[i][1], i, n)
    reach = st.CLAW_REACH[n - 1]
    tips = []
    if n >= 3:
        hooks = Part("ClawHooks")
        for sign in (1, -1):
            tips.append(hook(hooks, sign, reach, teeth=(n == 5)))
    if n == 4:
        guards(pod, hooks)
    sb._sharpen(pod)
    if n == 3:
        core = Part("Core")
        thick_caps(core)
        sb._sharpen(core)
        core_obj = core.to_object((0, 0, 0), root)
    else:
        core_obj = common.empty("Core", (0, 0, 0), root)
    pod_obj = pod.to_object((0, 0, 0), root)
    if n >= 3:
        sb._sharpen(hooks)
        hooks.to_object((0, 0, 0), pod_obj)
    return root, core_obj, pod_obj, tips


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    outdir = Path(argv[argv.index("--outdir") + 1]) if "--outdir" in argv else SKETCH / "assets/models/world_one"
    plan = assign()
    print("GAPS eligible %d of 30: %s" % (len(eligible()), {k: len(v) for k, v in plan.items()}))
    ok = True
    for n in (2, 3, 4, 5):
        common.reset()
        root, core, pod, tips = layer(n, plan[n])

        bpy.context.view_layer.update()
        tris = common.tri_total(root)
        verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
        draws = sum(1 for o in common.tree(root) if o.type == "MESH")
        cone = sb.sight_cone_hits(pod)
        low = sb.low_reach(pod)
        core_r = common.max_radius(core) if core.type == "MESH" else 0.0
        reach = max((t.length - sb.LATTICE_OUTER for t in tips), default=st.CLAW_REACH[0])
        far = max(common.max_radius(o) for o in common.tree(root) if o.type == "MESH")
        below = all(t.z > sb.LOW_Z for t in tips)
        good = (tris <= LAYER_CAP[0] and cone == 0 and low == 0 and core_r <= sb.CORE_LIMIT + 1e-4
                and abs(reach - st.CLAW_REACH[n - 1]) < 0.005 and far <= st.REACH_CAP and below)
        print("LAYER c%d panels=%d tris=%d verts=%d draws=%d cone=%d low=%d core_r=%.4f claw_reach=%.3f max_r=%.3f %s"
              % (n, len(plan[n]), tris, verts, draws, cone, low, core_r, reach, far, "ok" if good else "OUT"))
        ok &= good
        common.export(root, str(outdir / ("shell_tarn_c%d.glb" % n)))
    if not ok:
        raise SystemExit("Tarn layer checks failed")
    print("TARN_PLATES: PASS")


if __name__ == "__main__":
    main()
