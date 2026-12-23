"""Shared sculpted organic worn leather work glove builder & dandelion cushion helper.

Builds the glove as a continuous soft collapsed leather shell with:
  - Wide flared open gauntlet cuff you can literally see inside (dark suede interior)
  - Gathered/pinched wrist crease with soft leather ripples
  - Organic sagging palm with subtle knuckle ridges
  - Four flattened, gently tapered, organically curved fingers curling in distinct directions
  - Thumb folded diagonally across/inward, welded smoothly into the palm
  - Darker worn palm/interior material + subtle piped edge welt seam
  - Floor-clamped so it rests softly on ground/bench (y >= 0.0)
"""
import math
import os

import _story_common as sc
import bmesh
from mathutils import Vector

TEX_GLOVE = os.path.join(sc.TEX_DIR, "leather_glove.png")
TEX_PALM = os.path.join(sc.TEX_DIR, "leather_glove_palm.png")
TEX_DANDELION = os.path.join(sc.TEX_DIR, "dandelion_head.png")

sc.MAT_DEF.setdefault("glove_back", ((0.64, 0.44, 0.25), 0.80, 0.00))
sc.MAT_DEF.setdefault("glove_palm", ((0.36, 0.23, 0.13), 0.86, 0.00))
sc.MAT_DEF.setdefault("glove_seam", ((0.72, 0.58, 0.39), 0.90, 0.00))
sc.MAT_DEF.setdefault("dandelion_disc", ((0.96, 0.82, 0.12), 0.78, 0.00))
sc.MAT_DEF.setdefault("stem_green", ((0.24, 0.38, 0.14), 0.82, 0.00))


def _apply_xf(pt, cx, cy, cz, scale, hand, yaw):
    lx, ly, lz = pt[0] * scale * hand, pt[1] * scale, pt[2] * scale
    ly = max(0.0005, ly)
    cs, sn = math.cos(yaw), math.sin(yaw)
    return Vector((cx + lx * cs - lz * sn, cy + ly, cz + lx * sn + lz * cs))


def add_sculpted_glove(b, cx=0.0, cy=0.0, cz=0.0, scale=1.0, hand=1.0, yaw=0.0, seed=1,
                       segs=22, segs_f=10, sub_f=2, post_pose=False, from_afar=False):
    """Add one continuous collapsed worn leather work glove (hand=+1 left, hand=-1 right).

    Fingers point along -Z, open flared cuff faces +Z, real small left hand length ~0.23 m at scale=1.0.
    from_afar=True leaves out the cord round the cuff and what lies between the slices that give the outline.
    If post_pose=True, widens palm/cuff slightly for pulling over a stave top and bends the index finger.
    """
    si_back = b._slot("glove_back")
    si_palm = b._slot("glove_palm")
    si_seam = b._slot("glove_seam")

    def v_new(x, y, z):
        p = _apply_xf((x, y, z), cx, cy, cz, scale, hand, yaw) - b.origin
        return b.bm.verts.new(sc.g(p.x, p.y, p.z))

    def paint_uv(faces, si, u_fn, v_fn):
        for f in faces:
            f.material_index = si
            f.smooth = True
            for lp in f.loops:
                lp[b.col] = (0.14, 0.0, 0.12, 1.0)
                lp[b.uv].uv = u_fn(lp.vert.co), v_fn(lp.vert.co)

    # --- 1. Main body: continuous lofted cuff -> gathered wrist -> sagging palm -> knuckle arch ---
    # Slices: (z, half_w, half_h, center_y, gather_amp, tip_flat, x_shift)
    # Note: cuff mouth at z=+0.115 opens wide so interior is clearly visible!
    if post_pose:
        slices = [
            (+0.116, 0.056, 0.036, 0.034, 0.0018, 0.25, 0.000),  # wide open cuff around stave
            (+0.095, 0.052, 0.034, 0.032, 0.0016, 0.22, 0.001),
            (+0.072, 0.047, 0.031, 0.030, 0.0022, 0.18, 0.001),
            (+0.050, 0.045, 0.029, 0.029, 0.0026, 0.12, 0.000),  # gathered wrist over stave neck
            (+0.028, 0.049, 0.030, 0.029, 0.0010, 0.15, 0.000),
            (+0.004, 0.051, 0.031, 0.029, 0.0008, 0.16, -0.001), # filled by stave top!
            (-0.018, 0.048, 0.024, 0.024, 0.0012, 0.18, -0.001), # knuckle ridge
            (-0.030, 0.044, 0.014, 0.016, 0.0005, 0.10, -0.001), # web base
        ]
    else:
        slices = [
            (+0.116, 0.056, 0.025, 0.024, 0.0018, 0.25, 0.000),  # open flared cuff mouth
            (+0.095, 0.052, 0.022, 0.021, 0.0016, 0.22, 0.001),
            (+0.072, 0.047, 0.017, 0.016, 0.0022, 0.18, 0.001),
            (+0.050, 0.042, 0.014, 0.013, 0.0028, 0.12, 0.000),  # pinched gathered wrist crease
            (+0.028, 0.046, 0.015, 0.014, 0.0010, 0.15, 0.000),
            (+0.004, 0.049, 0.016, 0.014, 0.0008, 0.16, -0.001),  # wide palm swell
            (-0.018, 0.048, 0.014, 0.013, 0.0012, 0.18, -0.001),  # knuckle ridge
            (-0.030, 0.044, 0.009, 0.009, 0.0005, 0.10, -0.001),  # web base into fingers
        ]
    if from_afar:
        slices = [slices[k] for k in (0, 3, 5, 6, 7)]
    rings = []
    body_all = []
    for sz, rx, ry, my, ga, _, xs in slices:
        ring = []
        for k in range(segs):
            a = k * math.tau / segs
            ca, sa = math.cos(a), math.sin(a)
            # Soft collapsed upper profile + flatter resting underside + gathered wrist ripple
            ripple = ga * math.sin(a * 6.0 + seed)
            y_off = sa * ry * (0.55 if sa < 0 else (1.05 + 0.16 * math.cos(a * 2.0))) + ripple * (0.6 if sa > 0 else 0.1)
            # Slightly sag the open cuff upper lip asymmetrically for natural dropped look
            if sz > 0.09 and sa > 0:
                y_off *= 0.86 + 0.14 * math.sin(a + 0.7)
            ring.append((v_new(xs + ca * (rx + ripple * 0.6), max(0.0005, my + y_off), sz), a, sz))
        rings.append(ring)

    body_faces = []
    for j in range(len(rings) - 1):
        r0, r1 = rings[j], rings[j + 1]
        for k in range(segs):
            kn = (k + 1) % segs
            f = b.bm.faces.new((r0[k][0], r0[kn][0], r1[kn][0], r1[k][0]))
            f.smooth = True
            # Darker worn palm/underside vs warm russet back of hand!
            am = (r0[k][1] + r0[kn][1]) * 0.5
            is_palm = math.sin(am) < -0.18
            f.material_index = si_palm if is_palm else si_back
            v0 = max(0.0, min(1.0, (0.116 - r0[k][2]) / 0.21))
            v1 = max(0.0, min(1.0, (0.116 - r1[k][2]) / 0.21))
            u0 = 0.5 + 0.48 * math.cos(r0[k][1])
            u1 = 0.5 + 0.48 * math.cos(r0[kn][1])
            for lp, uv in zip(f.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
                lp[b.col] = (0.14, 0.0, 0.14, 1.0)
                lp[b.uv].uv = uv
            body_faces.append(f)

    # Cap closed distal knuckle edge softly so body is watertight behind finger roots
    tip_cap = b.bm.faces.new([v for v, _, _ in rings[-1]])
    tip_cap.material_index = si_palm
    tip_cap.smooth = True
    for lp in tip_cap.loops:
        lp[b.col] = (0.14, 0.0, 0.14, 1.0)
        lp[b.uv].uv = (0.5, 0.72)

    body_all.extend(body_faces)
    body_all.append(tip_cap)
    # --- 2. Hollow darkened open cuff interior (so you literally SEE INTO the dropped cuff!) ---
    inner_depth_slices = [
        (+0.115, 0.052, 0.021, 0.023, 0.000),
        (+0.092, 0.046, 0.017, 0.020, 0.001),
        (+0.058, 0.036, 0.011, 0.014, 0.000),
    ]
    if from_afar:
        inner_depth_slices = inner_depth_slices[::2]
    in_rings = []
    for sz, rx, ry, my, xs in inner_depth_slices:
        ring = []
        for k in range(segs):
            a = k * math.tau / segs
            ca, sa = math.cos(a), math.sin(a)
            y_off = sa * ry * (0.52 if sa < 0 else 0.90)
            ring.append(v_new(xs + ca * rx, max(0.002, my + y_off), sz))
        in_rings.append(ring)

    # Rolled mouth lip connecting outer mouth rings[0] -> inner mouth in_rings[0]
    for k in range(segs):
        kn = (k + 1) % segs
        fl = b.bm.faces.new((rings[0][kn][0], rings[0][k][0], in_rings[0][k], in_rings[0][kn]))
        fl.smooth = True
        fl.material_index = si_seam
        body_all.append(fl)
        for lp in fl.loops:
            lp[b.col] = (0.12, 0.0, 0.10, 1.0)
            lp[b.uv].uv = (k / segs, 0.04)

    for j in range(len(in_rings) - 1):
        r0, r1 = in_rings[j], in_rings[j + 1]
        for k in range(segs):
            kn = (k + 1) % segs
            fi = b.bm.faces.new((r0[kn], r0[k], r1[k], r1[kn]))
            fi.smooth = True
            fi.material_index = si_palm
            body_all.append(fi)
            for lp in fi.loops:
                lp[b.col] = (0.28, 0.0, 0.24, 1.0)
                lp[b.uv].uv = (0.5, 0.15)
    # Dark interior cap deep inside cuff (zero see-through hole!)
    back_in = b.bm.faces.new(list(reversed(in_rings[-1])))
    back_in.material_index = si_palm
    body_all.append(back_in)
    for lp in back_in.loops:
        lp[b.col] = (0.38, 0.0, 0.30, 1.0)
        lp[b.uv].uv = (0.5, 0.1)
    bmesh.ops.recalc_face_normals(b.bm, faces=body_all)

    # --- 3. Piped welt seam cord tracing the open cuff rim ---
    cuff_ry = 0.034 if post_pose else 0.023
    cuff_my = 0.034 if post_pose else 0.023
    cuff_pts = []
    for k in range(segs):
        a = k * math.tau / segs
        ca, sa = math.cos(a), math.sin(a)
        y_off = sa * cuff_ry * (0.55 if sa < 0 else 0.96)
        p = _apply_xf((ca * 0.055, max(0.002, cuff_my + y_off), +0.116), cx, cy, cz, scale, hand, yaw)
        cuff_pts.append((p.x, p.y, p.z))
    if not from_afar:
        b.swept_tube("glove_seam", cuff_pts, radius=0.0022 * scale, segs=6, closed=True)

    # --- 4. Four organically curved, flattened, tapered fingers (NO straight pegs!) ---
    def add_finger(ctrl_pts, radii_xy, uv_v0=0.68):
        n_c = len(ctrl_pts)
        samples = []
        rads = []
        for i in range(n_c - 1):
            p0, p1 = Vector(ctrl_pts[i]), Vector(ctrl_pts[i + 1])
            rx0, ry0 = radii_xy[i]
            rx1, ry1 = radii_xy[i + 1]
            sub = sub_f if i < n_c - 2 else (sub_f + 1 if sub_f > 1 else 1)
            for s in range(sub):
                t = s / float(sub)
                # Smooth arc interpolation + gentle ground droop
                p = p0.lerp(p1, t)
                samples.append(p)
                rads.append((rx0 + (rx1 - rx0) * t, ry0 + (ry1 - ry0) * t))
        samples.append(Vector(ctrl_pts[-1]))
        rads.append(radii_xy[-1])

        frings = []
        up = Vector((0.0, 1.0, 0.0))
        for i, p in enumerate(samples):
            if i == 0:
                tdir = (samples[1] - samples[0]).normalized()
            elif i == len(samples) - 1:
                tdir = (samples[-1] - samples[-2]).normalized()
            else:
                tdir = (samples[i + 1] - samples[i - 1]).normalized()
            side = tdir.cross(up).normalized()
            nrm = side.cross(tdir).normalized()
            rx, ry = rads[i]
            ring = []
            for k in range(segs_f):
                a = k * math.tau / segs_f
                ca, sa = math.cos(a), math.sin(a)
                off = side * (ca * rx) + nrm * (sa * ry * (0.58 if sa < 0 else 1.0))
                wp = p + off
                ring.append((v_new(wp.x, max(0.0006, wp.y), wp.z), a, i / float(len(samples) - 1)))
            frings.append(ring)

        f_all = []
        for j in range(len(frings) - 1):
            r0, r1 = frings[j], frings[j + 1]
            for k in range(segs_f):
                kn = (k + 1) % segs_f
                ff = b.bm.faces.new((r0[k][0], r0[kn][0], r1[kn][0], r1[k][0]))
                ff.smooth = True
                f_all.append(ff)
                am = (r0[k][1] + r0[kn][1]) * 0.5
                ff.material_index = si_palm if math.sin(am) < -0.2 else si_back
                vv0 = uv_v0 + (1.0 - uv_v0) * r0[k][2]
                vv1 = uv_v0 + (1.0 - uv_v0) * r1[k][2]
                for lp, uv in zip(ff.loops, ((0.5 + 0.3 * math.cos(am), vv0),
                                             (0.5 + 0.3 * math.cos(am + 0.3), vv0),
                                             (0.5 + 0.3 * math.cos(am + 0.3), vv1),
                                             (0.5 + 0.3 * math.cos(am), vv1))):
                    lp[b.col] = (0.16, 0.0, 0.16, 1.0)
                    lp[b.uv].uv = uv
        # Rounded fingertip cap
        fcap = b.bm.faces.new(list(reversed([v for v, _, _ in frings[-1]])))
        fcap.material_index = si_back
        fcap.smooth = True
        f_all.append(fcap)
        for lp in fcap.loops:
            lp[b.col] = (0.20, 0.0, 0.18, 1.0)
            lp[b.uv].uv = (0.5, 0.96)
        bcap = b.bm.faces.new([v for v, _, _ in frings[0]])
        bcap.material_index = si_palm
        f_all.append(bcap)
        for lp in bcap.loops:
            lp[b.col] = (0.16, 0.0, 0.14, 1.0)
            lp[b.uv].uv = (0.5, 0.65)
        bmesh.ops.recalc_face_normals(b.bm, faces=f_all)

    # Distinct organic poses: if post_pose, fingers point upward with index bent dramatically forward!
    if post_pose:
        fy0 = 0.022
        add_finger([(-0.032, fy0, -0.020), (-0.044, fy0 - 0.002, -0.048), (-0.052, fy0 - 0.003, -0.072), (-0.049, fy0 - 0.004, -0.088)],
                   [(0.0115, 0.0090), (0.0102, 0.0078), (0.0088, 0.0068), (0.0048, 0.0040)])  # pinky splayed out
        add_finger([(-0.012, fy0 + 0.001, -0.024), (-0.018, fy0 + 0.001, -0.058), (-0.022, fy0 + 0.000, -0.088), (-0.020, fy0 - 0.001, -0.106)],
                   [(0.0128, 0.0098), (0.0116, 0.0084), (0.0096, 0.0072), (0.0052, 0.0044)])  # ring straight up
        add_finger([(+0.010, fy0 + 0.002, -0.026), (+0.008, fy0 + 0.003, -0.062), (+0.006, fy0 + 0.002, -0.095), (+0.009, fy0 + 0.001, -0.116)],
                   [(0.0135, 0.0102), (0.0122, 0.0088), (0.0102, 0.0074), (0.0054, 0.0044)])  # middle tallest up
        # INDEX FINGER BENT DISTINCTLY FORWARD (reads clearly against the sky at 15 m!)
        add_finger([(+0.031, fy0 + 0.001, -0.022), (+0.036, fy0 + 0.014, -0.046), (+0.039, fy0 + 0.038, -0.048), (+0.038, fy0 + 0.058, -0.030)],
                   [(0.0132, 0.0098), (0.0116, 0.0084), (0.0096, 0.0070), (0.0052, 0.0044)])
        # Thumb flared cleanly to side so 5-digit hand silhouette pops against sky!
        add_finger([(+0.028, fy0, +0.030), (+0.058, fy0 + 0.004, +0.006), (+0.072, fy0 + 0.006, -0.018), (+0.068, fy0 + 0.007, -0.040)],
                   [(0.0172, 0.0115), (0.0150, 0.0104), (0.0126, 0.0086), (0.0066, 0.0050)], uv_v0=0.55)
    else:
        add_finger([(-0.032, 0.011, -0.020), (-0.042, 0.009, -0.048), (-0.049, 0.007, -0.072), (-0.044, 0.006, -0.088)],
                   [(0.011, 0.0085), (0.010, 0.0075), (0.0085, 0.0065), (0.0045, 0.0038)])  # pinky
        add_finger([(-0.012, 0.013, -0.024), (-0.017, 0.010, -0.056), (-0.023, 0.007, -0.084), (-0.019, 0.006, -0.104)],
                   [(0.0125, 0.0095), (0.0115, 0.0082), (0.0095, 0.0070), (0.0050, 0.0042)])  # ring
        add_finger([(+0.010, 0.014, -0.026), (+0.009, 0.011, -0.060), (+0.006, 0.008, -0.092), (+0.010, 0.006, -0.114)],
                   [(0.0132, 0.010), (0.0120, 0.0085), (0.010, 0.0072), (0.0052, 0.0042)])  # middle
        add_finger([(+0.031, 0.013, -0.022), (+0.036, 0.012, -0.050), (+0.039, 0.009, -0.076), (+0.034, 0.008, -0.096)],
                   [(0.0128, 0.0096), (0.0112, 0.0080), (0.0092, 0.0068), (0.0048, 0.0040)])  # index
        # Thumb folded softly inward from inside palm wall (no exposed flat root cap!)
        add_finger([(+0.024, 0.011, +0.032), (+0.050, 0.012, +0.004), (+0.050, 0.011, -0.022), (+0.036, 0.009, -0.044)],
                   [(0.0170, 0.0110), (0.0148, 0.0102), (0.0122, 0.0082), (0.0062, 0.0046)], uv_v0=0.55)


def add_dandelion_head(bm_disc, uv_layer, col_layer, slot_idx, center_g, radius=0.019, stem_b=None, yaw=0.0):
    """Lush real dandelion cushion: 3 stacked slightly domed alpha discs + thin limp green stem!"""
    cx, cy, cz = center_g
    if stem_b is not None:
        # Thin hollow curved limp green stem drooping softly onto ground/paper!
        c1 = (cx, cy - 0.004, cz)
        c2 = (cx - math.cos(yaw) * 0.024, max(0.003, cy - 0.008), cz - math.sin(yaw) * 0.024)
        c3 = (cx - math.cos(yaw) * 0.052, max(0.0025, cy - 0.009), cz - math.sin(yaw) * 0.052)
        stem_b.swept_tube("stem_green", [c1, c2, c3], radius=0.0018, segs=6)
        # Small dark green sepal cup right beneath the blossom cushion
        stem_b.cyl("stem_green", (cx, cy - 0.005, cz), (cx, cy - 0.0005, cz), 0.0055, 0.0095, segs=8)

    # 3 stacked slightly domed circular UV discs (top-most fullest, lower wider/cupped)
    segs = 14
    for layer_i, (sc_r, dy, dome, rot_off) in enumerate(((1.00, 0.000, 0.004, 0.0),
                                                         (0.86, 0.0038, 0.005, 0.45),
                                                         (0.66, 0.0072, 0.004, 0.92))):
        rr = radius * sc_r
        ctr_v = bm_disc.verts.new(sc.g(cx, cy + dy + dome, cz))
        ring = []
        for k in range(segs):
            a = k * math.tau / segs + yaw + rot_off
            ring.append(bm_disc.verts.new(sc.g(cx + math.cos(a) * rr, cy + dy, cz + math.sin(a) * rr)))
        for k in range(segs):
            kn = (k + 1) % segs
            fc = bm_disc.faces.new((ctr_v, ring[kn], ring[k]))
            fc.smooth = True
            fc.material_index = slot_idx
            a0 = k * math.tau / segs + rot_off
            a1 = kn * math.tau / segs + rot_off
            for lp, uv in zip(fc.loops, ((0.5, 0.5),
                                         (0.5 + math.cos(a1) * 0.49, 0.5 + math.sin(a1) * 0.49),
                                         (0.5 + math.cos(a0) * 0.49, 0.5 + math.sin(a0) * 0.49))):
                lp[uv_layer].uv = uv
                lp[col_layer] = (0.04, 0.0, 0.04, 1.0)
