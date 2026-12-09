import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))

import bmesh
import bpy
import common
import shell_base as sb
from common import Part, Vector
from mathutils.bvhtree import BVHTree

VANE_BETA = math.radians(70.0)
VANE_ALPHA = math.radians(10.0)
VANE_RH = 0.90
VANE_Y = -0.05
VANE_DEPTH = 0.03
SLAT_SPAN = 0.06
SLAT_GAP = 0.015
SLAT_SWEEP = 0.06
SLAT_W = (-0.06, 0.11)
SLAT_ROOT = 0.03
SLAT_COLORS = ("oxide", "oxide", "bone")
VANE_CLEAR = 0.15
SLIT_DEPTH = 0.008


def vane_hinge(side):
    return Vector((side * VANE_RH * math.sin(VANE_BETA), VANE_Y, VANE_RH * math.cos(VANE_BETA)))


def vane_frame(side):
    """(span, across) unit vectors of the folded slats, Blender axes."""
    span = Vector((side * math.sin(VANE_ALPHA), 0.0, math.cos(VANE_ALPHA)))
    across = Vector((-side * math.cos(VANE_ALPHA), 0.0, math.sin(VANE_ALPHA)))
    return span, across


def vane_part(name, side):
    """One vent, built in place around its hinge; the caller makes the object with the hinge as
    its origin, so the node turns about the hinge."""
    p = Part(name)
    h = vane_hinge(side)
    span, across = vane_frame(side)
    y = Vector((0, 1, 0))
    for k, color in enumerate(SLAT_COLORS):
        s0 = SLAT_ROOT + k * (SLAT_SPAN + SLAT_GAP)
        outline = [(s0, SLAT_W[0]), (s0 + SLAT_SPAN, SLAT_W[0]),
                   (s0 + SLAT_SPAN + SLAT_SWEEP, SLAT_W[1]), (s0 + SLAT_SWEEP, SLAT_W[1])]
        corners = [h + span * s + across * w for s, w in outline]
        # Tapered louver blade: crisp chamfered outer cap for specular highlight read.
        mid_s = sum(s for s, _ in outline) / 4.0
        mid_w = sum(w for _, w in outline) / 4.0
        inset = [
            h + span * (s + (mid_s - s) * 0.12) + across * (w + (mid_w - w) * 0.08)
            for s, w in outline
        ]
        lo = [p.bm.verts.new(c - y * (VANE_DEPTH / 2)) for c in corners]
        hi = [p.bm.verts.new(c + y * (VANE_DEPTH / 2)) for c in inset]
        faces = [p.bm.faces.new(list(reversed(lo))), p.bm.faces.new(hi)]
        faces += [p.bm.faces.new((lo[i], lo[(i + 1) % 4], hi[(i + 1) % 4], hi[i])) for i in range(4)]
        bmesh.ops.recalc_face_normals(p.bm, faces=faces)
        p.paint(faces, "paint", color)

        def at(w, ds):
            s = s0 + SLAT_SPAN / 2 + SLAT_SWEEP * (w - SLAT_W[0]) / (SLAT_W[1] - SLAT_W[0]) + ds
            return h + span * s + across * w
        wa, wb = SLAT_W[0] + 0.03, SLAT_W[1] - 0.03
        for face_y in (-1, 1):
            off = y * face_y * (VANE_DEPTH / 2 + 0.002)
            quad = [at(wa, -0.012) + off, at(wa, 0.012) + off, at(wb, 0.012) + off, at(wb, -0.012) + off]
            if (quad[1] - quad[0]).cross(quad[3] - quad[0]).dot(y * face_y) < 0:
                quad.reverse()
            rim = [p.bm.verts.new(v) for v in quad]
            tip = p.bm.verts.new(sum(quad, Vector()) / 4 - y * face_y * SLIT_DEPTH)
            slit = [p.bm.faces.new(rim)] + [p.bm.faces.new((rim[(i + 1) % 4], rim[i], tip)) for i in range(4)]
            p.paint(slit, "paint", "charcoal")
    # Stepped riveted hinge barrel with twin end collars.
    p.rod("paint", h - y * 0.072, h + y * 0.072, 0.026, 6, color="charcoal")
    for sy in (-0.048, 0.048):
        p.rod("paint", h + y * (sy - 0.014), h + y * (sy + 0.014), 0.033, 6, color="bone")
    return p


PANEL_OUT = 0.92
PANEL_IN = 0.88
PANEL_SHRINK = 0.80
HOLE = 0.022
CAP_RIM = (sb.CAP_WIDTH / 2, sb.CAP_WIDTH / 2 + 0.018, 0.955, 0.9805)
FRONT_EYES = tuple(Vector((e.x, -e.y, e.z)) for e in sb.CHASE_EYES)
LOW_Z = -0.35
SIDE_Z = (-0.6, 0.45)
SPLIT_Z = 0.35
SATCHEL4_CLOCK = 225.0
SATCHEL_INNER = 1.082
BAND_COLOR = common.mix("amber", "oxide", 0.3)


PILOT_GLB = os.path.join(common.MODELS, "pilot_kest_anim.glb")
_PILOT = []


def pilot_tree():
    """BVH of the pilot body, built once (imports the rig into the current scene)."""
    if _PILOT:
        return _PILOT[0]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=PILOT_GLB)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == "ARMATURE":
            o.data.pose_position = "REST"
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    verts, polys = [], []
    for o in new:
        if o.type != "MESH" or o.parent is None or o.parent.type != "ARMATURE":
            continue
        ev = o.evaluated_get(dg)
        m = ev.to_mesh()
        base = len(verts)
        verts += [o.matrix_world @ v.co for v in m.vertices]
        polys += [[base + i for i in p.vertices] for p in m.polygons]
        ev.to_mesh_clear()
    for o in new:
        bpy.data.objects.remove(o)
    _PILOT.append(BVHTree.FromPolygons(verts, polys))
    return _PILOT[0]


def hides_pilot(points, eyes=sb.CHASE_EYES + FRONT_EYES):
    """True when a ray from an eye through any point goes on to hit the pilot body."""
    tree = pilot_tree()
    for e in eyes:
        for p in points:
            d = p - e
            dist = d.length
            hit = tree.ray_cast(e, d / dist)
            if hit[0] is not None and hit[3] > dist:
                return True
    return False


def samples(corners, n=4):
    """Barycentric grid over a triangle, corners and edges included."""
    a, b, c = corners
    return [a * (i / n) + b * (j / n) + c * ((n - i - j) / n) for i in range(n + 1) for j in range(n + 1 - i)]


def _cone_hit(p, eyes):
    cos_half = math.cos(math.radians(sb.SIGHT_HALF_ANGLE))
    d = p - sb.HEAD
    if d.length < 1e-6:
        return False
    d.normalize()
    return any(d.dot((e - sb.HEAD).normalized()) > cos_half for e in eyes)


def gap_corners():
    """Per gap: (centre, [five_a, five_b], [three_c, three_d]) unit directions."""
    hubs, _, gaps = sb.lattice_layout()
    five, three = hubs[:12], hubs[12:]
    out = []
    for g in gaps:
        f = sorted(five, key=lambda h: -h.dot(g))[:2]
        t = sorted(three, key=lambda h: -h.dot(g))[:2]
        out.append((g, f, t))
    return out


def _triangle(corners):
    """Outer-face points of one shrunk triangle at PANEL_OUT."""
    c = sum(corners, Vector()) / 3
    return [(c + (v - c) * PANEL_SHRINK).normalized() for v in corners]


def panels_for_gap(g):
    _, (a, b), (c, d) = g
    return [_triangle([a, c, d]), _triangle([b, d, c])]


def panel_points(tri):
    return [v * PANEL_OUT for v in tri] + [v * PANEL_IN for v in tri]


def classify():
    """({class: [triangle]}, excluded count). Each gap's two triangles are judged on their own:
    one with a vertex in a sight cone or within VANE_CLEAR of a hinge stays open."""
    hinges = [vane_hinge(s) for s in (-1, 1)]
    by_class = {2: [], 3: [], 4: [], 5: []}
    excluded = 0
    gaps = gap_corners()
    low_gaps = [g for g in gaps if g[0].z < 0 and max(p.z for t in panels_for_gap(g) for p in panel_points(t)) < LOW_Z]
    low_gaps = sorted(low_gaps, key=lambda g: g[0].z)[:6]
    for g in gaps:
        c = g[0]
        if any(g is lg for lg in low_gaps):
            n = 2
        elif SIDE_Z[0] <= c.z <= SIDE_Z[1] and abs(c.x) >= abs(c.y):
            n = 3
        elif c.z < SPLIT_Z:
            n = 4
        else:
            n = 5
        for tri in panels_for_gap(g):
            pts = panel_points(tri)
            if any(_cone_hit(p, sb.CHASE_EYES) or _cone_hit(p, FRONT_EYES) for p in pts) \
                    or any((p - h).length < VANE_CLEAR for p in pts for h in hinges) \
                    or hides_pilot(samples([v * PANEL_OUT for v in tri], 10) + pts[3:]):
                excluded += 1
            else:
                by_class[n].append(tri)
    return by_class, excluded


def _closed_plug(p, quad, normal, depth, color):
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


def _panel(p, tri, heft_class=2):
    """Escalating watertight beveled triangular armor plate (c2..c5) with closed corner rivets
    and class-stepped reinforcement ribs."""
    n = sum(tri, Vector()).normalized()
    pts = list(tri)
    if (pts[1] - pts[0]).cross(pts[2] - pts[0]).dot(n) < 0:
        pts.reverse()
    c_dir = sum(pts, Vector()).normalized()
    bevel_dirs = [(c_dir + (v - c_dir) * 0.82).normalized() for v in pts]
    top = [p.bm.verts.new(v * PANEL_OUT) for v in bevel_dirs]
    inner = [p.bm.verts.new(v * PANEL_IN) for v in pts]
    base_color = "bone" if heft_class in (2, 3) else ("petrol" if heft_class == 4 else "bone")
    edge_color = "petrol" if heft_class == 5 else ("charcoal" if heft_class >= 3 else "bone")
    top_f = [p.bm.faces.new(top)]
    bevel_f = [p.bm.faces.new((inner[i], inner[(i + 1) % 3], top[(i + 1) % 3], top[i])) for i in range(3)]
    back_f = [p.bm.faces.new(list(reversed(inner)))]
    p.paint(top_f, "paint", base_color)
    p.paint(bevel_f, "paint", edge_color)
    p.paint(back_f, "paint", "charcoal")
    # Escalating watertight recessed/raised corner rivet bosses (c2: 1 center, c3: 2, c4..c5: 3).
    c = sum((v.co for v in top), Vector()) / 3
    rivet_pts = [c] if heft_class == 2 else [c + (v.co - c) * 0.54 for v in top[:(2 if heft_class == 3 else 3)]]
    for at in rivet_pts:
        nn = at.normalized()
        sb._stud(p, at - nn * 0.001, nn, HOLE * 0.85, 0.003, "paint", "charcoal")
    # Escalating armor rib strap on c4..c5 (staying strictly inside PANEL_OUT + 0.002).
    if heft_class >= 4:
        m0 = (top[0].co + top[1].co) * 0.5
        m1 = (top[0].co + top[2].co) * 0.5
        rib_u = (m1 - m0).normalized()
        rib_n = ((m0 + m1) * 0.5).normalized()
        rib_v = rib_n.cross(rib_u).normalized()
        mid = (m0 + m1) * 0.5 + rib_n * 0.0016
        half_l = (m1 - m0).length * 0.44
        half_w = 0.022 if heft_class == 4 else 0.028
        rib_quad = [
            mid - rib_u * half_l - rib_v * half_w,
            mid + rib_u * half_l - rib_v * half_w,
            mid + rib_u * half_l + rib_v * half_w,
            mid - rib_u * half_l + rib_v * half_w,
        ]
        _closed_plug(p, rib_quad, rib_n, 0.012, "oxide")


def satchel(p, clock_deg, radius=1.14, z=-0.025):
    """One canvas satchel strapped flat to the ring row: beveled oxide body, stepped petrol flap
    with buckle studs, and a horizontal ochre band (indexed in UV2 by shell_kest.band_attributes)."""
    a = math.radians(clock_deg)
    out = Vector((math.sin(a), math.cos(a), 0))
    tang = Vector((math.cos(a), -math.sin(a), 0))
    yaw = -a
    loc = out * radius + Vector((0, 0, z))
    body = p.box("paint", (0.214, 0.106, 0.124), loc=loc, rot=(0, 0, yaw), color="oxide")
    # Stepped petrol top flap with twin charcoal buckle clasps.
    flap = p.box("paint", (0.224, 0.114, 0.044), loc=loc + out * 0.008 + Vector((0, 0, 0.044)), rot=(0, 0, yaw), color="petrol")
    for sx in (-0.068, 0.068):
        flap += sb._stud(p, loc + out * 0.064 + tang * sx + Vector((0, 0, 0.036)), out, 0.016, 0.010, "paint", "charcoal")
    # Horizontal ochre charge band (stays cleanly inside y in [-0.125, +0.055]).
    p.box("paint", (0.228, 0.118, 0.030), loc=loc + Vector((0, 0, -0.025)), rot=(0, 0, yaw), color=BAND_COLOR)
    return body + flap


def layer(n, by_class):
    root = common.empty("ShellKestC%d" % n)
    pod = Part("Pod")
    for tri in by_class[n]:
        _panel(pod, tri, n)
    sb._sharpen(pod)
    if n == 3:
        core = Part("Core")
        hubs, _, _ = sb.lattice_layout()
        skipped = []
        _, r_out, lo, hi = CAP_RIM
        r_top = r_out - 0.008
        sides = 6
        for d in hubs:
            e1, e2 = sb._frame(d)
            ring = [math.cos(k * math.tau / sides) * e1 + math.sin(k * math.tau / sides) * e2 for k in range(sides)]
            if hides_pilot([d * z + r_out * q for q in ring for z in (lo, hi)]):
                skipped.append(d)
                continue
            top = [core.bm.verts.new(d * hi + r_top * q) for q in ring]
            bot = [core.bm.verts.new(d * lo + r_out * q) for q in ring]
            # Closed watertight chamfered hexagonal tread cap (20 tris per hub, 0 open edges).
            faces = [core.bm.faces.new(top), core.bm.faces.new(list(reversed(bot)))]
            faces += [core.bm.faces.new((bot[k], bot[(k + 1) % sides], top[(k + 1) % sides], top[k]))
                      for k in range(sides)]
            bmesh.ops.recalc_face_normals(core.bm, faces=faces)
            core.paint(faces, "rubber")
        print("RIMS Kest c3 %d of %d hubs get a rim; %d stay bare in front of the pilot (C6)"
              % (len(hubs) - len(skipped), len(hubs), len(skipped)))
        sb._sharpen(core)
        core_obj = core.to_object((0, 0, 0), root)
    else:
        core_obj = common.empty("Core", (0, 0, 0), root)
    pod_obj = pod.to_object((0, 0, 0), root)
    return root, core_obj, pod_obj


def main():
    common.reset()
    outdir = None
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--outdir" in argv:
        outdir = argv[argv.index("--outdir") + 1]
    outdir = outdir or os.path.join(common.MODELS, "world_one")
    by_class, excluded = classify()
    print("PLATES Kest %d of 60 gap triangles stay open (sight cones, vent hinges or in front of the pilot)" % excluded)
    ok = True
    for n in (2, 3, 4, 5):
        common.reset()
        root, core_obj, pod_obj = layer(n, by_class)
        tris = common.tri_total(root)
        far = max(((pod_obj.matrix_world @ v.co).length for v in pod_obj.data.vertices), default=0.0)
        panel_far = max((v.co.length for v in pod_obj.data.vertices if v.co.length < 1.0), default=0.0)
        low = sb.low_reach(pod_obj)
        cone = sb.sight_cone_hits(pod_obj)
        core_far = common.max_radius(core_obj) if core_obj.type == "MESH" else 0.0
        slots = sum(len({p.material_index for p in o.data.polygons}) for o in common.tree(root) if o.type == "MESH")
        good = tris <= 1500 and low == 0 and cone == 0 and panel_far <= PANEL_OUT + 0.0021 and core_far <= sb.CORE_LIMIT + 1e-4
        ok = ok and good
        print("LAYER Kest c%d panels=%d tris=%d draws=%d panel_r=%.4f pod_far=%.3f core_r=%.4f low=%d cone=%d %s"
              % (n, len(by_class[n]), tris, slots, panel_far, far, core_far, low, cone, "ok" if good else "OUT"))
        common.export(root, os.path.join(outdir, "shell_kest_c%d.glb" % n))
    if not ok:
        raise SystemExit("Kest layer checks failed")


if __name__ == "__main__":
    main()
