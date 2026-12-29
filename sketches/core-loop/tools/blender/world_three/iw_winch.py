"""World 3 Highdraft Islands Warden piece #3: iw_winch.glb, _one_broken.glb, _both_broken.glb.

Massive mooring winch drum that holds a Ø22.3 m rope bundle:
  - Drum: Ø22.3 m (barrel r ~10.0 m, rope layers out to r ~11.15 m), 5.0 m tall, center at (0,0,0)
    so ground deck sits at Y = -2.0 m (drum center 2 m above deck per parts.md!).
  - Separate nodes: `Bed` (timber & iron bed + brake band + pawl + giant side bull-gear),
    `Drum` (flanged drum + stacked twisted rope turns), `Tooth` (Y = -1.25 m), `Tooth2` (Y = +1.75 m).
  - Bands (`Tooth`, `Tooth2`): dark weathered iron, bright stretched metal near split tension lugs,
    visibly pulled hex bolts.

Variants:
  - iw_winch.glb             : whole, ready to break (nodes Bed, Drum, Tooth, Tooth2)
  - iw_winch_one_broken.glb  : Tooth snapped & sprung open, Drum tipped 20 deg!
  - iw_winch_both_broken.glb : both bands snapped open, Drum tipped 20 deg & slumped!

Budget: <= 16,000 tris, 3 materials (tarred_rope, cast_bronze, ash_beam).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_three/iw_winch.py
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

# These only shade the pictures of ash, iron and hemp that assets/shaders/island_winch.gdshader lays on them.
C_TIMBER = (0.80, 0.74, 0.64)
C_TIMBER_DK = (0.58, 0.52, 0.44)
C_IRON = (0.24, 0.243, 0.25)
C_IRON_LT = (0.32, 0.323, 0.33)
C_WORN = (0.20, 0.203, 0.21)         # dark weathered iron: red and orange mean danger here
C_STRETCH = (0.46, 0.465, 0.475)      # bright stretched steel lips & pulled bolts
C_STRAP = (0.32, 0.262, 0.172)        # old bronze, as on the wheel cables' ash rings
C_ROPE_A = (0.78, 0.73, 0.66)
C_ROPE_B = (0.94, 0.88, 0.76)
C_ROPE_TAR = (0.36, 0.32, 0.28)     # a tarred turn, like the bands on the great ropes


def _setup_slots():
    w3.setup_w3_slots()
    common.SLOTS["tarred_rope"] = {"vc": True, "rough": 0.90, "metal": 0.02}
    common.SLOTS["cast_bronze"] = {"vc": True, "rough": 0.64, "metal": 0.44}
    common.SLOTS["ash_beam"] = {"vc": True, "rough": 0.84, "metal": 0.02}


def _layers(part):
    """UVMap in metres, U along the grain. Edge: from -1 to 1 across a face, so its edges are known; 0 where it has none.
    On a rim Edge.x is over 2 and counts its bolts, one in the middle of each unit."""
    uv = part.bm.loops.layers.uv
    return uv["UVMap"], uv["Edge"]


def _part(name):
    """A part with its layers from the start: Blender forgets the faces it has when a layer is added."""
    part = Part(name)
    for layer in ("UVMap", "Edge"):
        part.bm.loops.layers.uv.new(layer)
    part.bm.faces.layers.int.new("laid")
    return part


def _laid(part):
    return part.bm.faces.layers.int["laid"]


def _lay(part, face, spots):
    uv, edge = _layers(part)
    for loop in face.loops:
        loop[uv].uv, loop[edge].uv = spots[loop.vert]
    face[_laid(part)] = 1


def _lay_grain(part):
    """Every beam, plate and rod that has no UVs yet: its grain runs along it, and no two show the same piece of it."""
    laid = _laid(part)
    # Round caps as triangles from here on, in the order Part.to_object would cut them: it keeps no UVs.
    for face in [f for f in part.bm.faces if len(f.verts) > 4]:
        vs, color, slot = [lp.vert for lp in face.loops], tuple(face.loops[0][part.col]), face.material_index
        part.bm.faces.remove(face)
        for i in range(1, len(vs) - 1):
            cut = part.bm.faces.new((vs[0], vs[i], vs[i + 1]))
            cut.material_index = slot
            for lp in cut.loops:
                lp[part.col] = color
    part.bm.normal_update()
    wood = part.slots.index("ash_beam") if "ash_beam" in part.slots else -1
    seen, count = set(), 0
    for first in list(part.bm.faces):
        if first[laid] or first in seen:
            continue
        piece, todo = [], [first]
        seen.add(first)
        while todo:
            face = todo.pop()
            piece.append(face)
            for e in face.edges:
                for other in e.link_faces:
                    if other not in seen and not other[laid]:
                        seen.add(other)
                        todo.append(other)
        count += 1
        cube = all(len(f.verts) == 4 for f in piece)
        edges = {e for f in piece for e in f.edges}
        if cube:
            long = max(edges, key=lambda e: round(e.calc_length(), 4))
            axis = (long.verts[1].co - long.verts[0].co).normalized()
        else:
            axis = next(f for f in piece if len(f.verts) == 3).normal.copy()
        verts = {v for f in piece for v in f.verts}
        middle = sum((v.co for v in verts), Vector()) / len(verts)
        shift = (7.0 * hn(count, 3, 5), 7.0 * hn(count, 9, 2))
        for k, face in enumerate(piece):
            end = abs(face.normal.dot(axis)) > 0.7
            u = axis
            if end:
                e = max(face.edges, key=lambda e: round(e.calc_length(), 4))
                u = (e.verts[1].co - e.verts[0].co).normalized()
            v = face.normal.cross(u).normalized()
            at = {w: ((w.co - middle).dot(u), (w.co - middle).dot(v)) for w in face.verts}
            spots = {}
            for w, (a, b) in at.items():
                sides = [0.0, 0.0]
                if len(face.verts) == 4:
                    for i in (0, 1):
                        lo, hi = min(q[i] for q in at.values()), max(q[i] for q in at.values())
                        sides[i] = (at[w][i] - (lo + hi) / 2) / max((hi - lo) / 2, 1e-6)
                    if not cube:
                        sides[1] = 0.0
                spots[w] = ((a + shift[0], b + shift[1] + 0.37 * k), tuple(sides))
            _lay(part, face, spots)
            if end and face.material_index == wood:
                # The end of a beam drinks more and is darker.
                for lp in face.loops:
                    lp[part.col] = (*(c * 0.62 for c in lp[part.col][:3]), 1.0)


def _ring_band(part, slot, r_in, r_out, y_c, h, segs, col, open_gap=0.0, stretch_col=None,
               bolt_count=0, pulled=False, xf=None, flare_ends=False):
    """Closed manifold cylindrical ring (or open arc; only broken bands flare outward at tips)."""
    hh = h * 0.5
    a0 = open_gap * 0.5
    a1 = math.tau - open_gap * 0.5
    closed = open_gap <= 1e-4
    steps = segs if closed else segs + 1
    m = xf if xf is not None else Matrix.Identity(4)

    ib, ob, it, ot = [], [], [], []
    for s in range(steps):
        frac = s / float(segs)
        a = a0 + (a1 - a0) * frac
        flare = 0.0
        if (not closed) and flare_ends:
            edge_d = min(frac, 1.0 - frac)
            if edge_d < 0.22:
                flare = 1.15 * ((1.0 - edge_d / 0.22) ** 1.35)
        ca, sa = math.cos(a), math.sin(a)
        ri, ro = r_in + flare, r_out + flare
        ib.append(part.bm.verts.new(m @ Vector((ca * ri, sa * ri, y_c - hh))))
        ob.append(part.bm.verts.new(m @ Vector((ca * ro, sa * ro, y_c - hh))))
        it.append(part.bm.verts.new(m @ Vector((ca * ri, sa * ri, y_c + hh))))
        ot.append(part.bm.verts.new(m @ Vector((ca * ro, sa * ro, y_c + hh))))
    for s in range(segs):
        ns = (s + 1) % segs if closed else s + 1
        frac = s / float(segs)
        c_use = col
        if stretch_col is not None and (frac < 0.08 or frac > 0.92 or (closed and abs(frac - 0.5) < 0.06)):
            c_use = stretch_col
        f_bot = part.bm.faces.new((ib[ns], ib[s], ob[s], ob[ns]))
        f_top = part.bm.faces.new((it[s], ot[s], ot[ns], it[ns]))
        f_in = part.bm.faces.new((ib[s], ib[ns], it[ns], it[s]))
        f_out = part.bm.faces.new((ob[ns], ob[s], ot[s], ot[ns]))
        part.paint([f_bot, f_top, f_in, f_out], slot, c_use)
        f_in.smooth = True
        f_out.smooth = True
        turn = [a0 + (a1 - a0) * (s + e) / segs for e in (0, 1)]
        bolts = [3.0 + bolt_count * (s + e) / segs if bolt_count else 0.0 for e in (0, 1)]
        def lay(face, low, high, r_low, r_high, v_low, v_high, bolted):
            spots = {}
            for e, k in ((0, s), (1, ns)):
                spots[low[k]] = ((turn[e] * r_low, v_low), (bolts[e] * bolted, -1.0))
                spots[high[k]] = ((turn[e] * r_high, v_high), (bolts[e] * bolted, 1.0))
            _lay(part, face, spots)
        lay(f_out, ob, ot, r_out, r_out, 0.0, h, 1)
        lay(f_in, ib, it, r_in, r_in, 0.0, h, 0)
        lay(f_top, it, ot, r_out, r_out, r_in, r_out, 0)
        lay(f_bot, ib, ob, r_out, r_out, r_in, r_out, 0)
        if stretch_col is not None:
            # The iron grows lighter towards where it is stretched, without a border.
            for k, e in ((s, 0), (ns, 1)):
                at = (s + e) / segs
                near = min(at, 1.0 - at, abs(at - 0.5) + 0.02 if closed else 1.0)
                shade = common.rgba(mix3(stretch_col, col, min(1.0, near / 0.13)))
                for f in (f_bot, f_top, f_in, f_out):
                    for lp in f.loops:
                        if lp.vert in (ib[k], ob[k], it[k], ot[k]):
                            lp[part.col] = shade
    if not closed:
        part.paint([
            part.bm.faces.new((ib[0], it[0], ot[0], ob[0])),
            part.bm.faces.new((ob[-1], ot[-1], it[-1], ib[-1])),
        ], slot, C_STRETCH)
    if bolt_count > 0:
        for bi in range(bolt_count):
            frac = (bi + 0.5) / float(bolt_count)
            a = a0 + (a1 - a0) * frac
            ca, sa = math.cos(a), math.sin(a)
            ext = 0.48 if pulled else 0.24
            p0 = m @ Vector((ca * (r_out - 0.08), sa * (r_out - 0.08), y_c))
            p1 = m @ Vector((ca * (r_out + ext), sa * (r_out + ext), y_c))
            part.rod(slot, p0, p1, 0.14, segs=6, color=C_STRETCH if pulled else C_IRON_LT)


def _rope_turn(part, y_c, r_major, r_tube, segs=40, col=C_ROPE_A, loose=0.0, phase=0.0):
    """One closed manifold helical rope wrap lying snugly (or slightly loose) around the winch drum."""
    uv_layer, _edge = _layers(part)
    tube_segs = 6
    rings = []
    for i in range(segs):
        a = i * (math.tau / segs)
        ca, sa = math.cos(a), math.sin(a)
        rad = Vector((ca, sa, 0.0))
        r_var = r_major + loose * (0.14 * math.sin(a * 2.0 + phase) + 0.08 * math.cos(a * 3.0 - phase))
        y_var = y_c + math.sin(a * 2.0) * 0.03 + loose * 0.24 * math.sin(a + phase * 1.7)
        c = Vector((ca * r_var, sa * r_var, y_var))
        row = []
        for k in range(tube_segs):
            b = k * (math.tau / tube_segs)
            row.append(part.bm.verts.new(c + (rad * math.cos(b) + Vector((0, 0, math.sin(b)))) * r_tube))
        rings.append(row)
    s_idx = part._slot("tarred_rope")
    col_layer = part.col
    for i in range(segs):
        ni = (i + 1) % segs
        u0, u1 = i * 0.5, (i + 1) * 0.5
        for k in range(tube_segs):
            nk = (k + 1) % tube_segs
            f = part.bm.faces.new((rings[i][k], rings[i][nk], rings[ni][nk], rings[ni][k]))
            f.material_index = s_idx
            f.smooth = True
            f.loops[0][uv_layer].uv = (k / float(tube_segs), u0)
            f.loops[1][uv_layer].uv = ((k + 1) / float(tube_segs), u0)
            f.loops[2][uv_layer].uv = ((k + 1) / float(tube_segs), u1)
            f.loops[3][uv_layer].uv = (k / float(tube_segs), u1)
            for lp in f.loops:
                lp[col_layer] = common.rgba(col)


def _build_skirt(part):
    """Timbering under the raft, from its underside down into the ground, which falls away on the outer side.

    It stays inside the solid of src/combat/island_winch.gd, which goes 2.2 m deep there too, and out of sight on a flat floor."""
    foot = -4.15
    # The cross timbers lie higher than the long ones: the boards under them go up into them.
    def post(x0, x1, z0, z1, color, top=-1.9):
        part.box("ash_beam", (x1 - x0, z1 - z0, top - foot), loc=g((x0 + x1) * 0.5, (top + foot) * 0.5, (z0 + z1) * 0.5), color=color)
    boards = 7
    for side in (-1.0, 1.0):
        for k in range(boards):
            # Every other board stands back a little, so that the wall reads as timbers and not as one sheet.
            back = 0.12 * (k % 2)
            color = mul3(C_TIMBER_DK, 0.86 + 0.14 * ((k * 3) % 5) / 4.0)
            lo, hi = (-11.4 + 22.8 * (k + e) / boards for e in (0, 1))
            x0, x1 = sorted((side * (11.0 - back), side * (11.45 - back)))
            post(x0, x1, lo, hi - 0.06, color)
            z0, z1 = sorted((side * (10.8 - back), side * (11.2 - back)))
            post(lo, hi - 0.06, z0, z1, color, top=-1.6)
        # Under the ends of the four long timbers, which stand out over the wall.
        for x in (-10.8, -5.2, 5.2, 10.8):
            post(x - 0.6, x + 0.6, *sorted((side * 11.2, side * 12.0)), C_TIMBER)
    # Under the foot of the gear's bearing.
    post(11.45, 12.9, -1.5, 1.5, C_TIMBER)


def _build_bed(part):
    """Heavy timber & iron winch bed (Y = -2.0 .. -0.35), brake band, pawl, and giant side bull-gear."""
    # Twin massive parallel ash timber skids resting flush on deck Y = -2.0
    for sx in (-10.8, -5.2, 5.2, 10.8):
        sub = bmesh.new()
        bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((1.45, 24.4, 0.92, 1.0)))
        xf = Matrix.Translation(g(sx, -1.54, 0.0))
        vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
        part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces], "ash_beam", C_TIMBER)
        sub.free()
    # Cross-sills tying skids into one rigid iron-bolted base
    for sz in (-10.6, -4.5, 4.5, 10.6):
        sub = bmesh.new()
        bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((23.8, 1.35, 0.85, 1.0)))
        xf = Matrix.Translation(g(0.0, -1.32, sz))
        vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
        part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces], "ash_beam", C_TIMBER_DK)
        sub.free()
    _build_skirt(part)
    # Heavy circular iron bearing curb ring seated UNDER drum barrel so lower Tooth band stays 100% visible!
    _ring_band(part, "cast_bronze", 8.2, 10.65, -1.35, 0.72, 28, C_IRON, bolt_count=0, pulled=False)
    # Four iron tie-down corner shoes bolted to deck
    for sx in (-10.8, 10.8):
        for sz in (-10.6, 10.6):
            part.box("cast_bronze", (2.1, 2.1, 1.15), loc=g(sx, -1.42, sz), color=C_STRAP)
            part.cyl("cast_bronze", 0.28, 0.28, 0.42, segs=6, loc=g(sx, -0.78, sz), color=C_STRETCH)

    # Brake band + tension lever anchored solidly into -X skid (-10.8)
    _ring_band(part, "cast_bronze", 11.25, 11.65, -0.35, 0.56, 20, C_IRON_LT, open_gap=2.2, xf=Matrix.Rotation(math.pi, 4, "Z"))
    part.box("cast_bronze", (1.6, 1.4, 0.72), loc=g(-11.15, -1.42, -3.5), color=C_IRON)
    part.beam("cast_bronze", g(-11.35, -1.5, -3.5), g(-13.1, 2.1, -3.5), 0.34, h=0.42, color=C_IRON_LT)
    part.beam("cast_bronze", g(-11.30, -0.35, -3.5), g(-12.4, 0.8, -3.5), 0.24, color=C_WORN)

    # Giant bull-gear, ratchet & pawl on +X side
    gear_x, gear_y, gear_z = 11.6, 0.9, 0.0
    gear_xf = Matrix.Translation(g(gear_x, gear_y, gear_z)) @ Matrix.Rotation(math.pi * 0.5, 4, "Y")
    # Tapered cast-iron A-frame journal pedestal housing anchored down into bed Y = -1.9
    part.box("cast_bronze", (2.0, 3.8, 0.55), loc=g(gear_x + 0.65, -1.72, gear_z), color=C_IRON_LT)
    part.beam("cast_bronze", g(gear_x + 0.65, -1.6, -1.45), g(gear_x + 0.65, 0.9, -0.35), 0.72, h=0.68, color=C_IRON)
    part.beam("cast_bronze", g(gear_x + 0.65, -1.6, 1.45), g(gear_x + 0.65, 0.9, 0.35), 0.72, h=0.68, color=C_IRON)
    part.cyl("cast_bronze", 1.15, 1.15, 1.25, segs=12, loc=g(gear_x + 0.62, gear_y, gear_z),
             rot=(0.0, math.pi * 0.5, 0.0), color=C_IRON_LT)
    # Gear rim + 24 bold teeth
    _ring_band(part, "cast_bronze", 2.05, 2.95, 0.0, 0.62, 24, C_WORN, xf=gear_xf)
    for ti in range(24):
        a = ti * (math.tau / 24.0)
        tx, ty = math.cos(a) * 3.18, math.sin(a) * 3.18
        sub = bmesh.new()
        bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((0.52, 0.42, 0.56, 1.0)))
        xf = gear_xf @ Matrix.Translation((tx, ty, 0.0)) @ Matrix.Rotation(a, 4, "Z")
        vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
        part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces], "cast_bronze", C_STRETCH if ti % 4 == 0 else C_IRON_LT)
        sub.free()
    # Curved half-shroud steel guard hood over top of bull-gear (crisp circular arc, NO flared ends!)
    _ring_band(part, "cast_bronze", 3.56, 3.80, 0.0, 0.96, 18, C_WORN, open_gap=math.pi * 1.05,
               xf=gear_xf @ Matrix.Rotation(math.pi * 0.5, 4, "Z"), flare_ends=False)
    # Ratchet pawl bar anchored to bed engaging gear teeth
    part.beam("cast_bronze", g(gear_x + 0.2, -1.3, 3.8), g(gear_x + 0.0, 0.35, 3.15), 0.32, h=0.28, color=C_IRON_LT)
    # Gear hub & spokes
    part.cyl("cast_bronze", 0.85, 0.85, 0.95, segs=12, loc=g(gear_x, gear_y, gear_z), rot=(0.0, math.pi * 0.5, 0.0), color=C_IRON_LT)
    for sk in range(6):
        a = sk * (math.tau / 6.0)
        part.beam("cast_bronze",
                  gear_xf @ Vector((math.cos(a) * 0.52, math.sin(a) * 0.52, 0)),
                  gear_xf @ Vector((math.cos(a) * 2.25, math.sin(a) * 2.25, 0)),
                  0.32, h=0.38, color=C_IRON)


def _build_drum(part, tip_deg=0.0):
    """Open spoked/ribbed Ø22.3 m × 5 m drum with 3 real layers of rope wraps (last turns loose)."""
    tip_xf = Matrix.Rotation(math.radians(tip_deg), 4, "X")
    # Heavy solid drum barrel core (r = 9.55, height 4.8 m)
    _ring_band(part, "cast_bronze", 8.80, 9.55, 0.0, 4.85, 36, C_IRON, xf=tip_xf)
    # OPEN spoked/ribbed steel flanges at Y = -2.28 and +2.28 (Ø22.3 m -> r = 11.15 m!)
    for fy in (-2.28, 2.28):
        # Outer rim ring with rivet bolts
        _ring_band(part, "cast_bronze", 9.65, 11.15, fy, 0.46, 48, C_IRON_LT, bolt_count=16, pulled=False, xf=tip_xf)
        # Mid concentric stiffening ring connecting all 12 spokes
        _ring_band(part, "cast_bronze", 6.65, 7.22, fy, 0.34, 36, C_IRON, xf=tip_xf)
        # Inner cast hub ring
        _ring_band(part, "cast_bronze", 2.05, 4.35, fy, 0.52, 28, C_IRON_LT, xf=tip_xf)
        # 12 sculpted radial cast-iron spokes with daylight open gaps between them!
        for sk in range(12):
            a = sk * (math.tau / 12.0)
            p_in = tip_xf @ Vector((math.cos(a) * 3.95, math.sin(a) * 3.95, fy))
            p_out = tip_xf @ Vector((math.cos(a) * 10.05, math.sin(a) * 10.05, fy))
            part.beam("cast_bronze", p_in, p_out, 0.52, h=0.38, color=C_IRON if sk % 2 == 0 else C_IRON_LT)
            # Vertical top/bottom cast rib flange along each spoke
            if fy > 0:
                p_ri = tip_xf @ Vector((math.cos(a) * 4.25, math.sin(a) * 4.25, fy + 0.24))
                p_ro = tip_xf @ Vector((math.cos(a) * 9.85, math.sin(a) * 9.85, fy + 0.20))
                part.beam("cast_bronze", p_ri, p_ro, 0.22, h=0.22, color=C_IRON_LT)
    # Heavy central vertical kingpin axle + raised collar boss
    part.cyl("cast_bronze", 1.95, 1.95, 5.45, segs=18, loc=tip_xf @ Vector((0, 0, 0)), color=C_IRON)
    _ring_band(part, "cast_bronze", 1.85, 2.55, 2.60, 0.32, 20, C_IRON_LT, xf=tip_xf)
    for sk in range(8):
        a = sk * (math.tau / 8.0)
        for dy in (-1.2, 1.2):
            part.beam("cast_bronze",
                      tip_xf @ Vector((math.cos(a) * 1.4, math.sin(a) * 1.4, dy)),
                      tip_xf @ Vector((math.cos(a) * 9.0, math.sin(a) * 9.0, dy)),
                      0.44, h=0.46, color=C_IRON)
    # Three real layers of rope wraps: 13 tight + 10 mid + 4 slightly loose riding turns!
    tmp = _part("_rope")
    for li, (r_maj, r_tube, n_turns, y_lo, y_hi, loose_amt) in enumerate((
        (9.74, 0.19, 13, -1.90, 1.90, 0.0),
        (10.10, 0.19, 10, -1.82, 1.18, 0.12),
        (10.48, 0.20, 4, -0.85, 0.62, 1.0),
    )):
        for ti in range(n_turns):
            yy = y_lo + (y_hi - y_lo) * ti / float(max(1, n_turns - 1))
            col = C_ROPE_TAR if (li == 0 and ti % 4 == 1) else (C_ROPE_A if (ti + li) % 2 == 0 else C_ROPE_B)
            _rope_turn(tmp, yy, r_maj, r_tube, segs=36, col=col, loose=loose_amt, phase=ti * 1.45)
    # Copy tmp transformed by tip_xf into part
    vmap = {v: part.bm.verts.new(tip_xf @ v.co) for v in tmp.bm.verts}
    uv_src, uv_dst = _layers(tmp)[0], _layers(part)[0]
    s_idx = part._slot("tarred_rope")
    for f in tmp.bm.faces:
        nf = part.bm.faces.new([vmap[v] for v in f.verts])
        nf.material_index = s_idx
        nf.smooth = f.smooth
        nf[_laid(part)] = 1
        for lp_s, lp_d in zip(f.loops, nf.loops):
            lp_d[part.col] = lp_s[tmp.col]
            lp_d[uv_dst].uv = lp_s[uv_src].uv
    tmp.bm.free()


def _build_tooth_band(part, y_c, broken=False, tip_deg=0.0):
    """Weak-point steel band at Y = -1.25 (Tooth) or +1.75 (Tooth2)."""
    tip_xf = Matrix.Rotation(math.radians(tip_deg), 4, "X")
    # Rotate broken open gap toward front (-Z) so snapped state reads instantly!
    band_xf = tip_xf @ (Matrix.Rotation(math.pi * 0.5, 4, "Z") if broken else Matrix.Identity(4))
    _ring_band(part, "cast_bronze", 11.02, 11.58, y_c, 0.58, 28, C_WORN,
               open_gap=1.15 if broken else 0.0,
               stretch_col=C_STRETCH,
               bolt_count=12 if not broken else 8,
               pulled=True, xf=band_xf, flare_ends=broken)
    # Twin bold split-flange clamp lugs (weak point silhouette!)
    if not broken:
        for side in (-1.0, 1.0):
            ang = 0.0 + side * 0.06
            p_lug = tip_xf @ Vector((math.sin(ang) * 11.55, math.cos(ang) * 11.55, y_c))
            part.box("cast_bronze", (0.72, 0.96, 0.88), loc=p_lug, color=C_STRETCH)
        part.rod("cast_bronze",
                 tip_xf @ Vector((-0.65, 11.65, y_c)),
                 tip_xf @ Vector((0.65, 11.65, y_c)),
                 0.18, segs=6, color=C_STRETCH)


def build_winch(state="whole"):
    _setup_slots()
    suffix = "" if state == "whole" else ("_one_broken" if state == "one_broken" else "_both_broken")
    name = f"iw_winch{suffix}"
    tip = 0.0 if state == "whole" else 20.0
    root = common.empty("IWWinch" + state.replace("_", " ").title().replace(" ", ""))

    bed = _part("Bed")
    _build_bed(bed)
    bmesh.ops.recalc_face_normals(bed.bm, faces=bed.bm.faces[:])
    _lay_grain(bed)
    bed.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    drum = _part("Drum")
    _build_drum(drum, tip_deg=tip)
    bmesh.ops.recalc_face_normals(drum.bm, faces=drum.bm.faces[:])
    _lay_grain(drum)
    drum.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    t1 = _part("Tooth")
    _build_tooth_band(t1, -1.25, broken=(state != "whole"), tip_deg=tip)
    bmesh.ops.recalc_face_normals(t1.bm, faces=t1.bm.faces[:])
    _lay_grain(t1)
    t1.to_object(origin=g(0.0, -1.25, 0.0), parent=root)

    t2 = _part("Tooth2")
    _build_tooth_band(t2, 1.75, broken=(state == "both_broken"), tip_deg=tip)
    bmesh.ops.recalc_face_normals(t2.bm, faces=t2.bm.faces[:])
    _lay_grain(t2)
    t2.to_object(origin=g(0.0, 1.75, 0.0), parent=root)

    tris = common.tri_total(root)
    mats = set()
    for o in common.tree(root):
        if o.type == "MESH":
            for m in o.data.materials:
                if m:
                    mats.add(m.name)
    print(f"IW_WINCH {name}: {tris} tris / {len(mats)} mats {sorted(mats)}")
    if tris > 19000 or len(mats) > 3:
        raise SystemExit(f"{name} exceeded budget: {tris} T / {len(mats)} mats")

    dst = os.path.join(common.MODELS, "world_three", name + ".glb")
    common.export(root, dst, recalc_closed=True)


if __name__ == "__main__":
    build_winch("whole")
    build_winch("one_broken")
    build_winch("both_broken")
