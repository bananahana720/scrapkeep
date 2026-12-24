"""World 3 Highdraft Islands Warden pieces #4, #5, #6, #7:
  - iw_tie.glb          : 9 m upper splice throat around forged rock-driven iron eye (origin mid-Y)
  - iw_whip.glb         : 165 m × Ø5.6 m fast-moving torn strand, hinge at foot (0,0,0)
  - iw_ballast.glb      : 7 m × 5 m netted stone & scrap ballast with waist Band node (centre pivot)
  - iw_ballast_burst.glb: burst net & spilled boulders with snapped Band (centre pivot)
  - iw_eye_ring_26.glb, iw_eye_ring_22.glb, iw_eye_ring_18.glb: forged iron eyes (thickness 1.5 m,
                          normal along +Z, bright wear inside the throat where rope rubbed)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_three/iw_rig_extras.py
"""
import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, hn, mix3, mul3, g  # noqa: E402
import common  # noqa: E402

C_TAR = (0.64, 0.60, 0.56)
C_HEMP = (0.94, 0.90, 0.80)
C_HEMP_PALE = (1.00, 0.98, 0.92)
C_CABLE = (0.78, 0.86, 0.96)
C_IRON = (0.58, 0.64, 0.72)
C_IRON_LT = (0.76, 0.82, 0.88)
C_IRON_WORN = (0.96, 0.98, 1.00)
C_RUST = (0.90, 0.34, 0.22)
C_STONE = (0.90, 0.86, 0.80)
C_NET = (0.86, 0.80, 0.68)


def _setup_slots():
    w3.setup_w3_slots()
    common.SLOTS["tarred_rope"] = {"vc": True, "rough": 0.90, "metal": 0.02}
    common.SLOTS["cast_bronze"] = {"vc": True, "rough": 0.64, "metal": 0.44}
    common.SLOTS["net"] = {"vc": True, "rough": 0.92, "metal": 0.0}
    common.SLOTS["canvas"] = {"vc": True, "rough": 0.94, "metal": 0.0}


def _tube(part, slot, pts_g, radii, segs, col):
    uv_layer = part.bm.loops.layers.uv.verify()
    pts = [Vector(g(*p)) for p in pts_g]
    rings = []
    arc = [0.0]
    for i in range(1, len(pts)):
        arc.append(arc[-1] + (pts[i] - pts[i - 1]).length)
    for i, pt in enumerate(pts):
        if i == 0:
            tan = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            tan = (pts[-1] - pts[-2]).normalized()
        else:
            tan = (pts[i + 1] - pts[i - 1]).normalized()
        ref = Vector((1, 0, 0)) if abs(tan.x) < 0.8 else Vector((0, 1, 0))
        side = tan.cross(ref).normalized()
        ortho = side.cross(tan).normalized()
        r = radii[i]
        rings.append([part.bm.verts.new(pt + (side * math.cos(k * math.tau / segs) + ortho * math.sin(k * math.tau / segs)) * r)
                      for k in range(segs)])
    c0 = part.bm.faces.new(tuple(reversed(rings[0])))
    c1 = part.bm.faces.new(tuple(rings[-1]))
    part.paint([c0, c1], slot, col)
    for ff in (c0, c1):
        for lp in ff.loops:
            lp[uv_layer].uv = (0.45, 0.55)
    s_idx = part._slot(slot)
    for i in range(len(rings) - 1):
        ra, rb = rings[i], rings[i + 1]
        va, vb = arc[i] * 0.4, arc[i + 1] * 0.4
        for k in range(segs):
            kn = (k + 1) % segs
            f = part.bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
            f.material_index = s_idx
            f.smooth = True
            f.loops[0][uv_layer].uv = (k / float(segs), va)
            f.loops[1][uv_layer].uv = ((k + 1) / float(segs), va)
            f.loops[2][uv_layer].uv = ((k + 1) / float(segs), vb)
            f.loops[3][uv_layer].uv = (k / float(segs), vb)
            for lp in f.loops:
                lp[part.col] = common.rgba(col)


def _export_w3_iw(root, name, max_tris):
    tris = common.tri_total(root)
    mats = set()
    for o in common.tree(root):
        if o.type == "MESH":
            for m in o.data.materials:
                if m:
                    mats.add(m.name)
    print(f"IW_EXTRA {name}: {tris} tris / {len(mats)} mats {sorted(mats)}")
    if tris > max_tris or len(mats) > 3:
        raise SystemExit(f"{name} exceeded budget: {tris} T / {len(mats)} mats")
    dst = os.path.join(common.MODELS, "world_three", name + ".glb")
    common.export(root, dst, recalc_closed=True)


def build_tie():
    """Ø9.0 m upper splice: massive teardrop rope loop seizing around a rock-driven forged iron eye."""
    _setup_slots()
    root = common.empty("IWTie")
    part = Part("Tie")

    # Teardrop iron eye / rock-anchor shank at top (Y = -2.0 .. +6.2 m, centered Y = 0)
    eye_segs = 18
    r_eye_in, r_eye_out = 1.95, 2.95
    thick = 1.25
    ib, ob, it, ot = [], [], [], []
    for s in range(eye_segs):
        a = s * (math.tau / eye_segs)
        ca, sa = math.cos(a), math.sin(a)
        ib.append(part.bm.verts.new(g(ca * r_eye_in, 1.4 + sa * r_eye_in, -thick * 0.5)))
        ob.append(part.bm.verts.new(g(ca * r_eye_out, 1.4 + sa * r_eye_out, -thick * 0.5)))
        it.append(part.bm.verts.new(g(ca * r_eye_in, 1.4 + sa * r_eye_in, thick * 0.5)))
        ot.append(part.bm.verts.new(g(ca * r_eye_out, 1.4 + sa * r_eye_out, thick * 0.5)))
    for s in range(eye_segs):
        ns = (s + 1) % eye_segs
        part.paint([part.bm.faces.new((ib[ns], ib[s], ob[s], ob[ns])),
                    part.bm.faces.new((it[s], ot[s], ot[ns], it[ns]))], "cast_bronze", C_IRON)
        part.paint([part.bm.faces.new((ib[s], ib[ns], it[ns], it[s]))], "cast_bronze", C_IRON_WORN)
        part.paint([part.bm.faces.new((ob[ns], ob[s], ot[s], ot[ns]))], "cast_bronze", C_RUST if s % 4 == 0 else C_IRON_LT)
    # Forged flanged rock-anchor plate & twin bolt heads atop iron eye
    part.box("cast_bronze", (3.2, 1.85, 0.55), loc=g(0.0, 4.45, 0.0), color=C_IRON_LT)
    part.box("cast_bronze", (2.4, 1.55, 2.35), loc=g(0.0, 5.45, 0.0), color=C_IRON)
    for bx in (-1.05, 1.05):
        part.cyl("cast_bronze", 0.24, 0.24, 0.35, segs=6, loc=g(bx, 4.78, 0.0), color=C_IRON_WORN)
    part.cyl("cast_bronze", 1.15, 1.15, 2.4, segs=10, loc=g(0.0, 1.4, 0.0), rot=(math.pi * 0.5, 0.0, 0.0), color=C_IRON_WORN)
    for sz in (-0.95, 0.95):
        part.box("cast_bronze", (5.4, 0.42, 1.45), loc=g(0.0, 1.4, sz), color=C_IRON_LT)

    # Thick rope collar loop wrapping tightly around the iron eye & converging into Ø9 m throat!
    for k in range(3):
        ang_off = (k - 1) * 0.72
        pts = []
        rads = []
        for i in range(17):
            t = i / 16.0
            a = -math.pi * 0.85 + t * math.pi * 1.70
            rx = math.sin(a) * (3.35 + (0.35 if k == 1 else 0.0))
            ry = 1.4 + math.cos(a) * 3.35 - (1.8 if abs(a) > 1.8 else 0.0)
            pts.append((rx, ry, ang_off))
            rads.append(1.12 if k == 1 else 0.92)
        _tube(part, "tarred_rope", pts, rads, 7, C_HEMP if k == 1 else C_TAR)

    # Heavy seized rope throat & twin riveted steel clamping bands (Y = -6.0 .. -1.4)
    _tube(part, "tarred_rope", [(0.0, -6.0, 0.0), (0.0, -3.7, 0.0), (0.0, -1.4, 0.0)],
          [4.15, 4.30, 4.45], 16, C_TAR)
    for by in (-5.0, -2.5):
        part.cyl("cast_bronze", 4.62, 4.62, 0.72, segs=16, loc=g(0.0, by, 0.0), color=C_IRON_LT)

    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    _export_w3_iw(root, "iw_tie", max_tris=6000)


def build_whip():
    """165 m long × Ø5.6 m fast-moving torn strand, hinge at foot (0, 0, 0)."""
    _setup_slots()
    root = common.empty("IWWhip")
    part = Part("Whip")

    segs = 20
    # Core + 8 outer twisted ropes (total Ø5.6 m -> ring r = 2.05 + rope r = 0.75 = 2.80!)
    core_pts = [(0.0, 152.0 * i / segs, 0.0) for i in range(segs + 1)]
    _tube(part, "tarred_rope", core_pts, [1.25] * (segs + 1), 5, C_TAR)
    for k in range(8):
        th0 = k * (math.tau / 8.0)
        end_y = 148.0 + 17.0 * hn(k, 1, 13)
        col = C_HEMP if k % 3 == 0 else (C_CABLE if k % 4 == 1 else C_TAR)
        pts = []
        rads = []
        for i in range(segs + 1):
            t = i / float(segs)
            y = end_y * t
            flare = 0.0 if t < 0.82 else ((t - 0.82) / 0.18) ** 1.6 * (2.6 + 2.2 * hn(k, 2, 19))
            ang = th0 + 1.5 * math.tau * t
            rr = 2.05 + flare
            pts.append((math.sin(ang) * rr, y, math.cos(ang) * rr))
            rads.append(0.74 * (1.0 - 0.45 * max(0.0, (t - 0.82) / 0.18)))
        _tube(part, "tarred_rope", pts, rads, 5, col)

    # Steel lashing bands every ~24 m
    for by in (12.0, 38.0, 64.0, 90.0, 116.0, 140.0):
        part.cyl("cast_bronze", 2.92, 2.92, 1.35, segs=10, loc=g(0.0, by, 0.0), color=C_RUST if by > 100 else C_IRON_LT)

    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    _export_w3_iw(root, "iw_whip", max_tris=4000)


def build_ballast(burst=False):
    """Ø7.0 m × 5.0 m netted stone & scrap ballast with waist Band node (centre pivot)."""
    _setup_slots()
    name = "iw_ballast_burst" if burst else "iw_ballast"
    root = common.empty("IWBallastBurst" if burst else "IWBallast")
    bag = Part("Ballast")
    band = Part("Band")

    # Bulging cargo net sack (canvas/net) OR split sagging open net
    if not burst:
        bag.uv("net", 1.0, u=14, v=8, loc=g(0.0, 0.0, 0.0), scale=(3.42, 3.42, 2.35), color=C_NET)
    else:
        bag.uv("net", 1.0, u=14, v=6, loc=g(0.0, -0.55, 0.0), scale=(3.85, 3.85, 1.75), color=C_NET)

    # Heavy pale cloud-stone boulders tucked inside net (or spilled quarry boulders when burst!)
    n_stones = 10 if not burst else 14
    for i in range(n_stones):
        a = i * (math.tau / n_stones) + hn(i, 1, 7) * 0.4
        rr = (1.15 + 1.10 * hn(i, 2, 11)) if not burst else (1.9 + 2.7 * hn(i, 2, 11))
        yy = (hn(i, 3, 13) - 0.5) * 2.4 if not burst else (-1.9 + 1.05 * hn(i, 3, 13))
        sr = 0.68 + 0.42 * hn(i, 4, 17)
        bag.ico("canvas", sr, subdiv=1, loc=g(math.sin(a) * rr, yy, math.cos(a) * rr),
                rot=(hn(i, 7, 31) * 3.1, hn(i, 8, 37) * 3.1, hn(i, 9, 41) * 3.1),
                scale=(1.22, 0.74 + 0.30 * hn(i, 5, 23), 0.92 + 0.22 * hn(i, 10, 43)),
                color=mix3(C_STONE, C_NET, 0.22 * hn(i, 6, 29)))
    # Scrap iron I-beams poking out visibly for human-scale silhouette
    for k in range(3):
        a = k * (math.tau / 3.0) + 0.4
        bag.beam("cast_bronze",
                 g(math.sin(a) * 0.8, -0.6 if not burst else -1.8, math.cos(a) * 0.8),
                 g(math.sin(a) * (3.9 if not burst else 4.4), 1.4 if not burst else -0.6, math.cos(a) * (3.9 if not burst else 4.4)),
                 0.38, h=0.22, color=C_RUST if k == 0 else C_IRON_LT)
    # Top lifting eye shackle
    bag.ring("cast_bronze", 0.45, 0.82, 0.28, segs=10, loc=g(0.0, 2.35 if not burst else 1.45, 0.0),
             rot=(math.pi * 0.5, 0.0, 0.0), color=C_IRON_LT)

    # Separate waist `Band` node (Ø7.0 m mid-height ring; snapped & sprung open on burst!)
    segs = 20
    r_in, r_out, h = 3.38, 3.70, 0.54
    a0, a1 = (0.45, math.tau - 0.45) if burst else (0.0, math.tau)
    closed = not burst
    steps = segs if closed else segs + 1
    ib, ob, it, ot = [], [], [], []
    for s in range(steps):
        frac = s / float(segs)
        a = a0 + (a1 - a0) * frac
        flare = (0.85 * (1.0 - min(frac, 1.0 - frac) / 0.20) ** 1.3) if (burst and min(frac, 1.0 - frac) < 0.20) else 0.0
        ca, sa = math.cos(a), math.sin(a)
        ib.append(band.bm.verts.new(g(ca * (r_in + flare), -h * 0.5, sa * (r_in + flare))))
        ob.append(band.bm.verts.new(g(ca * (r_out + flare), -h * 0.5, sa * (r_out + flare))))
        it.append(band.bm.verts.new(g(ca * (r_in + flare), h * 0.5, sa * (r_in + flare))))
        ot.append(band.bm.verts.new(g(ca * (r_out + flare), h * 0.5, sa * (r_out + flare))))
    for s in range(segs):
        ns = (s + 1) % segs if closed else s + 1
        band.paint([
            band.bm.faces.new((ib[ns], ib[s], ob[s], ob[ns])),
            band.bm.faces.new((it[s], ot[s], ot[ns], it[ns])),
            band.bm.faces.new((ib[s], ib[ns], it[ns], it[s])),
            band.bm.faces.new((ob[ns], ob[s], ot[s], ot[ns])),
        ], "cast_bronze", C_RUST if not burst else C_IRON_WORN)
    if not closed:
        band.paint([
            band.bm.faces.new((ib[0], it[0], ot[0], ob[0])),
            band.bm.faces.new((ob[-1], ot[-1], it[-1], ib[-1])),
        ], "cast_bronze", C_IRON_WORN)

    bmesh.ops.recalc_face_normals(bag.bm, faces=bag.bm.faces[:])
    bmesh.ops.recalc_face_normals(band.bm, faces=band.bm.faces[:])
    bag.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    band.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    _export_w3_iw(root, name, max_tris=4000)


def build_eye_ring(outer_d):
    """Forged (not turned!) iron eye ring, normal along local +Z, bright wear inside throat."""
    _setup_slots()
    name = f"iw_eye_ring_{outer_d}"
    root = common.empty(f"IWEyeRing{outer_d}")
    part = Part("EyeRing")

    r_out = outer_d * 0.5
    thick = 1.50
    r_in = r_out - thick
    depth = 1.45
    segs = 28
    # Build in Godot X-Y plane (normal along +Z!) -> Blender X-Z plane (normal along -Y)
    ib, ob, it, ot = [], [], [], []
    for s in range(segs):
        a = s * (math.tau / segs)
        # Subtle hand-forged organic hammer irregularity
        jit = (hn(s, outer_d, 7) - 0.5) * 0.14
        ro = r_out + jit
        ri = r_in + jit * 0.6
        ca, sa = math.cos(a), math.sin(a)
        ib.append(part.bm.verts.new(g(ca * ri, sa * ri, -depth * 0.5)))
        ob.append(part.bm.verts.new(g(ca * ro, sa * ro, -depth * 0.5)))
        it.append(part.bm.verts.new(g(ca * ri, sa * ri, depth * 0.5)))
        ot.append(part.bm.verts.new(g(ca * ro, sa * ro, depth * 0.5)))
    for s in range(segs):
        ns = (s + 1) % segs
        # Flat faces (+Z/-Z) = weathered forged iron with subtle organic rust (no zebra stripes!)
        a = s * (math.tau / segs)
        rust_w = 0.14 + 0.24 * max(0.0, -math.sin(a)) * hn(s, outer_d, 11)
        part.paint([part.bm.faces.new((ib[ns], ib[s], ob[s], ob[ns])),
                    part.bm.faces.new((it[s], ot[s], ot[ns], it[ns]))],
                   "cast_bronze", mix3(C_IRON, C_RUST, rust_w))
        f_in = part.bm.faces.new((ib[s], ib[ns], it[ns], it[s]))
        f_out = part.bm.faces.new((ob[ns], ob[s], ot[s], ot[ns]))
        part.paint([f_in], "cast_bronze", C_IRON_WORN)
        part.paint([f_out], "cast_bronze", C_IRON_LT)
        f_in.smooth = True
        f_out.smooth = True

    # Riveted lap-joint forged gusset plates & 4 mounting lugs around outer rim
    for k in range(4):
        a = k * (math.pi * 0.5) + math.pi * 0.25
        ca, sa = math.cos(a), math.sin(a)
        sub = bmesh.new()
        bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((1.75, depth + 0.32, 2.05, 1.0)))
        xf = Matrix.Translation(g(ca * (r_out - 0.55), sa * (r_out - 0.55), 0.0)) @ Matrix.Rotation(a, 4, "Y")
        vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
        part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces], "cast_bronze", C_IRON_LT)
        sub.free()

    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    _export_w3_iw(root, name, max_tris=2000)


if __name__ == "__main__":
    build_tie()
    build_whip()
    build_ballast(burst=False)
    build_ballast(burst=True)
    for d in (26, 22, 18):
        build_eye_ring(d)
