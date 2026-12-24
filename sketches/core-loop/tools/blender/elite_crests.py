"""Bake each elite's working equipment as one painted mesh on the same socket.

Only the primary beam / working plate is tagged PAINTED (kind 0, carrying the
crest colour and worn edges); straps, posts, wheels, sockets and fittings stay
unpainted iron, leather, timber, brass or ceramic.

UV1 (UVMap): metres along each face for worn_ah / worn_nr scans.
UV2 (Bake):  x = (kind + 0.5) / 8.0, y = edge wear (0 flat centre, 1 sharp rim).
COLOR_0:     r = edge wear, g = 24-ray AO, b = low-height dust weight, a = 1.

blender -b --factory-startup --python-exit-code 1 -P tools/blender/elite_crests.py
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common
import polish
from consumable_cartridges import _register_slots, _ground_root, METAL, ALONG_Y
from field_tools import plate, SOOT, IRON, SLATE, BRASS, CHIP, RUST, CORAL, BONE, CERAMIC, TEAL

ICE, BLUE, MINT = "9fe6ed", "3c6fa8", "5de6ca"
SIDES = (-1, 1)

# Must match assets/shaders/worn_crest.gdshader.
PAINTED = 0
STEEL = 1
CAST = 2
RUST_M = 3
LEATHER = 4
TIMBER = 5
BRASS_M = 6
CERAMIC_M = 7


class CrestPart(common.Part):
    """Part wrapper that tags every created face with its worn_crest material kind."""

    def __init__(self, name):
        super().__init__(name)
        self.meta_layer = self.bm.loops.layers.uv.new("crest_meta")
        self.default_kind = CAST

    def _stamp_new(self, kind):
        # Use (kind + 1.5) / 16.0 so an untouched (0, 0) UV can never collide with PAINTED (0).
        u = (kind + 1.5) / 16.0
        for f in self.bm.faces:
            for lp in f.loops:
                if lp[self.meta_layer].uv.y == 0.0:
                    lp[self.meta_layer].uv = (u, 1.0)

    def _face_kind(self, f):
        u = f.loops[0][self.meta_layer].uv.x
        return max(0, min(7, int(u * 16.0 - 1.0))) if u > 0.03 else CAST

    def as_kind(self, kind):
        return _KindScope(self, kind)

    def box(self, *a, **kw):
        k = kw.pop("kind", self.default_kind)
        super().box(*a, **kw)
        self._stamp_new(k)

    def beam(self, *a, **kw):
        k = kw.pop("kind", self.default_kind)
        super().beam(*a, **kw)
        self._stamp_new(k)

    def cyl(self, *a, **kw):
        k = kw.pop("kind", self.default_kind)
        super().cyl(*a, **kw)
        self._stamp_new(k)

    def rod(self, *a, **kw):
        k = kw.pop("kind", self.default_kind)
        super().rod(*a, **kw)
        self._stamp_new(k)

    def ring(self, *a, **kw):
        k = kw.pop("kind", self.default_kind)
        super().ring(*a, **kw)
        self._stamp_new(k)

    def prism(self, *a, **kw):
        k = kw.pop("kind", self.default_kind)
        super().prism(*a, **kw)
        self._stamp_new(k)

    def ico(self, *a, **kw):
        k = kw.pop("kind", self.default_kind)
        super().ico(*a, **kw)
        self._stamp_new(k)


class _KindScope:
    def __init__(self, part, kind):
        self.part = part
        self.kind = kind
        self.prev = None

    def __enter__(self):
        self.prev = self.part.default_kind
        self.part.default_kind = self.kind
        return self.part

    def __exit__(self, *_):
        self.part.default_kind = self.prev


def socket(p):
    with p.as_kind(CAST):
        plate(p, .075, .54, .60, .15, .09, SOOT)
    with p.as_kind(BRASS_M):
        plate(p, .18, .50, .55, .075, .08, BRASS)
    p.cyl(METAL, .217, .158, .283, 8, (0, 0, .295), color=IRON, kind=CAST)


def panel(p, points, depth, color, edge=IRON, y=0, kind=None):
    m = Matrix.Translation((0, y, 0)) @ Matrix.Rotation(pi / 2, 4, 'X')
    k = p.default_kind if kind is None else kind
    p.prism(METAL, points, depth, m, color, METAL, edge, kind=k)


def axle(p, x, z, radius, depth, color, y=0, kind=None):
    k = p.default_kind if kind is None else kind
    p.cyl(METAL, radius, radius, depth, 10, (x, y, z), ALONG_Y, color, kind=k)


def stamp(p):
    # Painted ONLY on the top octagonal beam; post is weathered timber, wheel & socket cast iron,
    # straps dark oiled leather with steel pins, lower trims cast/rust iron, latch brass.
    p.beam(METAL, (0, .315, .437), (0, -.690, .937), .26, .28, BRASS, kind=TIMBER)
    axle(p, 0, .436, .204, .66, RUST, kind=CAST)
    for i, (w, h, col) in enumerate(((1.41, .414, BLUE), (1.53, .088, SOOT), (1.49, .094, CHIP))):
        z = (.991, .741, .651)[i]
        cut = min(.095, h * .36)
        k = PAINTED if i == 0 else (CAST if i == 1 else RUST_M)
        panel(p, [(-w/2, z-h/2), (w/2, z-h/2), (w/2, z+h/2-cut),
                  (w/2-cut, z+h/2), (-w/2+cut, z+h/2), (-w/2, z+h/2-cut)], .57, col, RUST, -.599, kind=k)
    for s in SIDES:
        p.box(METAL, (.13, .60, .438), (s*.443, -.599, .99), color=IRON, kind=LEATHER)
        axle(p, s*.443, 1.01, .049, .635, CHIP, -.599, kind=STEEL)
    p.box(METAL, (.217, .37, .072), (0, -.596, 1.219), color=BONE, kind=BRASS_M)


def rail(p):
    p.box(METAL, (.462, .55, .531), (0, .089, .525), color=IRON, kind=CAST)
    for s in SIDES:
        x = s*.173
        p.box(METAL, (.139, 2.108, .219), (x, -.34, .742), color=BRASS, kind=PAINTED)
        p.box(METAL, (.078, 2.141, .072), (x, -.34, .885), color=CHIP, kind=STEEL)
        p.box(METAL, (.116, .493, .269), (x, .441, 1.047), (-.36, 0, 0), BLUE, kind=PAINTED)
        for y in (-1.229, -.319, .356):
            p.box(METAL, (.190, .116, .335), (x, y, .779), color=SOOT, kind=CAST)
    p.rod(METAL, (0, -.44, .768), (0, -1.675, .768), .098, 8, BONE, r2=.018, kind=STEEL)


def rearblast(p):
    # The bell mouths face away from the plate. Keep them hollow in a rear view.
    with p.as_kind(CAST):
        plate(p, .41, 1.038, .562, .256, .121, RUST)
    for s in SIDES:
        a = Vector((s*.245, -.07, .458))
        axis = Vector((s*.42, .95, .391)).normalized()
        angle = Vector((0, 0, 1)).rotation_difference(axis).to_euler()
        p.rod(METAL, a, a+axis*.84, .153, 12, IRON, r2=.331, kind=PAINTED)
        for t, r, d, col, k in ((.19, .244, .125, BRASS, CAST), (.49, .307, .29, CORAL, PAINTED), (.685, .356, .125, RUST, CAST)):
            p.ring(METAL, r-.095, r, d, 12, a+axis*t, angle, col, kind=k)
        p.rod(METAL, a+axis*.813, a+axis*.878, .359, 12, SOOT, kind=CAST)
        for t, r, col, k in ((.82, .383, SLATE, CAST), (.929, .417, BRASS, BRASS_M), (.995, .449, CHIP, STEEL)):
            p.ring(METAL, r-.099, r, .121, 12, a+axis*t, angle, col, kind=k)
        p.ring(METAL, .105, .184, .027, 12, a+axis*.882, angle, CORAL, kind=CAST)


def arc_fence(p):
    with p.as_kind(CAST):
        plate(p, .404, 1.73, .484, .224, .094, TEAL)
    for s in SIDES:
        x = .654*s
        p.cyl(METAL, .126, .085, .927, 10, (x, 0, .924), color=SLATE, kind=PAINTED)
        for z, r, top, h, col, k in (
            (.512, .247, .201, .177, IRON, CAST),
            (.649, .199, .148, .13, BRASS, CAST),
            (.796, .239, .129, .118, CERAMIC, CERAMIC_M),
            (.951, .239, .129, .118, CERAMIC, CERAMIC_M),
            (1.106, .239, .129, .118, CERAMIC, CERAMIC_M),
            (1.274, .145, .145, .201, TEAL, PAINTED),
        ):
            p.cyl(METAL, r, top, h, 12, (x, 0, z), color=col, kind=k)
        p.rod(METAL, (x, 0, 1.364), (s*.294, 0, 1.238), .08, 8, CHIP, kind=PAINTED)
        p.rod(METAL, (s*.371, 0, 1.265), (s*.166, 0, 1.193), .097, 8, MINT, r2=.048, kind=PAINTED)
        p.ico(METAL, .117, 1, (x, 0, 1.412), color=MINT, kind=PAINTED)


def slag_wake(p):
    p.ring(METAL, .554, .778, .329, 16, (0, 0, .977), ALONG_Y, RUST, arc=(pi, 2*pi), kind=PAINTED)
    for s in SIDES:
        a = Vector((s*.523, -.155, .519))
        b = Vector((s*.853, .808, 1.115))
        p.rod(METAL, a, b, .24, 8, SOOT, r2=.159, kind=CAST)
        for i in range(4):
            q = .18*i + .06
            p.rod(METAL, a.lerp(b, q), a.lerp(b, q+.12), .27-.02*i, 8, CORAL, r2=.19-.016*i,
                  kind=PAINTED if i in (0, 1, 2) else CAST)
        p.rod(METAL, a.lerp(b, .855), b, .187, 8, CHIP, r2=.213, kind=CAST)
        p.rod(METAL, b, a.lerp(b, 1.03), .139, 8, SOOT, kind=CAST)
        p.rod(METAL, (s*.32, -.045, .32), (s*.61, -.045, .87), .062, 8, CHIP, kind=STEEL)


def pressure_surge(p):
    p.cyl(METAL, .141, .141, .61, 10, (0, 0, .561), color=SLATE, kind=CAST)
    for r, d, col, k in ((.662, .149, RUST, CAST), (.609, .198, CORAL, PAINTED)):
        p.ring(METAL, .493, r, d, 24, (0, 0, .924), ALONG_Y, col, kind=k)
    for i in range(5):
        a = i*2*pi/5 + pi/2
        p.rod(METAL, (0, 0, .924), (.551*cos(a), 0, .924+.551*sin(a)), .062, 8, CORAL, kind=PAINTED)
        axle(p, .581*cos(a), .924+.581*sin(a), .098, .242, CHIP, kind=CAST)
    axle(p, 0, .924, .204, .616, IRON, kind=CAST)
    axle(p, 0, .924, .116, .679, BONE, kind=STEEL)
    # The return pipe makes the valve identifiable from the narrow side.
    p.rod(METAL, (0, .221, .924), (0, .615, .924), .14, 10, RUST, kind=PAINTED)
    p.rod(METAL, (0, .615, .924), (0, .255, .28), .113, 10, BRASS, kind=CAST)
    p.ico(METAL, .163, 1, (0, .615, .924), color=RUST, kind=CAST)
    axle(p, 0, .924, .168, .107, SLATE, .472, kind=STEEL)


def cave_tremor(p):
    for z, color, k in ((.267, RUST, CAST), (.76, CHIP, PAINTED)):
        panel(p, [(0, z), (.922, z+.479), (.838, z+.795), (0, z+.417), (-.838, z+.795), (-.922, z+.479)], .343, color, kind=k)
    for s in SIDES:
        x = .689*s
        p.cyl(METAL, .126, .099, .786, 8, (x, 0, .973), color=SOOT, kind=CAST)
        for z in (.834, 1.328):
            axle(p, x, z, .092, .444, SLATE, kind=CAST)
            axle(p, x, z, .057, .481, BONE, kind=STEEL)
    axle(p, 0, .686, .147, .356, IRON, kind=CAST)
    for s in SIDES:
        p.beam(METAL, (0, 0, .396), (0, .48*s, .706), .24, .23, RUST, kind=TIMBER)
        p.beam(METAL, (0, 0, .876), (0, .48*s, 1.186), .24, .23, CHIP, kind=CAST)
        p.cyl(METAL, .093, .099, .469, 8, (0, .419*s, .92), color=SLATE, kind=STEEL)


def burrow_ambush(p):
    p.cyl(METAL, .451, .376, .202, 12, (0, 0, .392), color=IRON, kind=CAST)
    p.cyl(METAL, .346, .018, 1.24, 12, (0, 0, 1.09), color=RUST, kind=PAINTED)
    for i in range(32):
        def thread(t):
            r = .612 - .016*t
            return (r*cos(.537*t), r*sin(.537*t), .476 + t*.035)
        p.rod(METAL, thread(i), thread(i+1), .087-.0016*i, 6, CHIP, kind=CAST)
        p.rod(METAL, (0, 0, .449+i*.035), thread(i), .144-.003*i, 6, CORAL, r2=.081-.0015*i, kind=PAINTED)
    p.cyl(METAL, .116, .006, .309, 8, (0, 0, 1.606), color=BONE, kind=STEEL)


def rubble_shell(p):
    with p.as_kind(CAST):
        plate(p, .412, 1.708, .595, .209, .089, SOOT)
    for x, y, z in ((-.616, 0, .99), (.616, 0, .99), (0, -.144, 1.368)):
        def slab(inset, col, depth, k):
            w, bottom = .342-inset, .328+inset
            panel(p, [(x-w, bottom+.129), (x-w, z-.127-inset), (x-w*.48, z-inset),
                      (x+w*.58, z-inset), (x+w, z-.154-inset), (x+w, bottom+.094),
                      (x+w*.64, bottom), (x-w*.43, bottom)], depth, col, RUST, y, kind=k)
        slab(0, SLATE, .421, CAST)
        # Paint the thick side walls of each outer slab so rubble_shell reads in colour from the side.
        u_paint = (PAINTED + 1.5) / 16.0
        for f in p.bm.faces:
            if p._face_kind(f) == CAST and f.calc_center_median().z > 0.45 and abs(f.normal.x) > 0.7:
                for lp in f.loops:
                    lp[p.meta_layer].uv = (u_paint, 1.0)
        slab(.071, BONE if not x else CHIP, .489, PAINTED)
        axle(p, x, z-.183, .065, .531, IRON, y, kind=STEEL)


def verb_brace(p):
    for s in SIDES:
        a, b = (-.713, 0, .883-s*.573), (.713, 0, .883+s*.573)
        p.beam(METAL, a, b, .267, .226, BLUE, kind=PAINTED)
        for end in (a, b):
            p.box(METAL, (.194, .335, .434), end, (0, -s*.688, 0), color=ICE, kind=CAST)
            axle(p, end[0], end[2], .062, .383, IRON, kind=STEEL)
    axle(p, 0, .885, .279, .411, SOOT, kind=CAST)
    axle(p, 0, .885, .218, .449, BRASS, kind=BRASS_M)
    axle(p, 0, .885, .132, .496, BONE, kind=STEEL)
    p.cyl(METAL, .139, .117, .507, 8, (0, 0, .514), color=IRON, kind=CAST)
    for s in SIDES:
        p.beam(METAL, (0, -.491, .88-s*.41), (0, .491, .88+s*.41), .167, .138, BLUE, kind=PAINTED)
        for end in SIDES:
            p.cyl(METAL, .099, .099, .12, 8, (0, end*.491, .88+s*end*.41), color=ICE, kind=CAST)


def wind_shear(p):
    for s in SIDES:
        for i, (color, k) in enumerate(((BLUE, CAST), (TEAL, PAINTED), (ICE, PAINTED))):
            h = .371 + .163*i
            reach = .927 + .287*i
            panel(p, [(0, h), (s*(reach-.359), h+.205), (s*reach, h+.534),
                      (s*(reach-.477), h+.435), (0, h+.239)], .348-i*.085, color, SLATE, .071*i, kind=k)
        p.rod(METAL, (0, 0, .472), (s*1.185, 0, 1.046), .046, 6, BONE, r2=.02, kind=STEEL)
    p.rod(METAL, (0, .493, .49), (0, -.754, .76), .249, 10, IRON, r2=.095, kind=CAST)
    p.rod(METAL, (0, -.417, .687), (0, -.773, .766), .179, 10, CHIP, r2=.025, kind=STEEL)
    axle(p, 0, .516, .158, .497, SLATE, kind=CAST)
    fin = [(.237, .539), (.668, .493), (.914, 1.156), (.685, 1.069)]
    m = Matrix.Rotation(pi/2, 4, 'Z') @ Matrix.Rotation(pi/2, 4, 'X')
    p.prism(METAL, fin, .082, m, ICE, METAL, BLUE, kind=STEEL)
    p.rod(METAL, (0, .409, .476), (0, .799, .499), .089, 8, SLATE, r2=.02, kind=STEEL)


def line_snare(p):
    axle(p, 0, .522, .29, .314, TEAL, kind=PAINTED)
    for y in (-.191, .191):
        axle(p, 0, .522, .346, .096, IRON, y, kind=CAST)
    axle(p, 0, .522, .173, .52, MINT, kind=STEEL)
    axle(p, 0, .522, .09, .569, BRASS, kind=BRASS_M)
    p.rod(METAL, (0, 0, .739), (-.317, 0, 1.324), .099, 8, TEAL, r2=.128, kind=PAINTED)
    p.ring(METAL, .286, .512, .25, 18, (.064, 0, 1.244), ALONG_Y, CHIP, arc=(-.677, pi+.313), kind=PAINTED)
    panel(p, [(.223, 1.233), (.507, 1.067), (.387, .824), (.251, .869)], .268, BONE, kind=STEEL)
    p.rod(METAL, (-.116, 0, .953), (-.22, 0, 1.146), .166, 8, SOOT, kind=CAST)
    # A coil pays out over the front of the reel and meets the heel of the hook.
    cord = [(0, -.214, .5), (-.12, -.489, .599), (-.239, -.515, .889),
            (-.31, -.373, 1.289), (-.343, -.072, 1.493)]
    for a, b in zip(cord, cord[1:]):
        p.rod(METAL, a, b, .061, 8, MINT, kind=LEATHER)
    for joint in cord[1:-1]:
        p.ico(METAL, .073, 1, joint, color=TEAL, kind=CAST)


BUILDERS = (stamp, rail, rearblast, arc_fence, slag_wake, pressure_surge, cave_tremor,
            burrow_ambush, rubble_shell, verb_brace, wind_shear, line_snare)


def _pack_crest_attributes(obj):
    """Write UVMap (real metres), UV2 ((kind + 0.5)/8, corner_wear), COLOR (corner, ao, low, 1).

    corner_wear is high ONLY at true 3D corners (3+ distinct sharp-edge directions) and
    where a painted face meets hardware (straps, clamps, flanges) — never along straight edges.
    """
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    sharp_cos = cos(radians(36.0))
    sharp_dirs = [[] for _ in me.vertices]
    for e in bm.edges:
        v0, v1 = e.verts[0], e.verts[1]
        is_sharp = len(e.link_faces) != 2
        if not is_sharp:
            n0, n1 = e.link_faces[0].normal, e.link_faces[1].normal
            is_sharp = n0.length > 1e-6 and n1.length > 1e-6 and n0.dot(n1) < sharp_cos
        if is_sharp:
            d = (v1.co - v0.co)
            if d.length > 1e-5:
                dn = d.normalized()
                if all(abs(dn.dot(prev)) < 0.88 for prev in sharp_dirs[v0.index]):
                    sharp_dirs[v0.index].append(dn)
                if all(abs(dn.dot(prev)) < 0.88 for prev in sharp_dirs[v1.index]):
                    sharp_dirs[v1.index].append(-dn)
    bm.free()

    bake_uv = me.uv_layers.get("Bake")
    assert bake_uv is not None, f"Bake UV layer missing after polish: {[l.name for l in me.uv_layers]}"
    meta = me.uv_layers.get("crest_meta")
    assert meta is not None, f"crest_meta UV layer lost during polish: {[l.name for l in me.uv_layers]}"
    col = me.color_attributes.get("Color")
    if col is None:
        col = me.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")

    zs = [v.co.z for v in me.vertices]
    z_min, z_max = min(zs), max(zs)
    z_span = max(0.01, z_max - z_min)

    # Mark vertices where hardware sits close to painted steel (strap & clamp rub spots).
    hw_pts = []
    poly_kinds = []
    for poly in me.polygons:
        best_u = 0.0
        for li in poly.loop_indices:
            u = meta.data[li].uv[0]
            v = meta.data[li].uv[1]
            if v > 0.5 and u > 0.03:
                best_u = u
                break
        poly_kinds.append(max(0, min(7, int(best_u * 16.0 - 1.0))) if best_u > 0.03 else -1)

    # Any cap polygon whose custom UV was reset to (0, 0) during polish inherits
    # the majority kind from its own connected solid (shared vertex positions).
    if -1 in poly_kinds:
        pos_to_polys = {}
        poly_keys = []
        for pi_idx, poly in enumerate(me.polygons):
            keys = [tuple(round(c, 4) for c in me.vertices[me.loops[li].vertex_index].co) for li in poly.loop_indices]
            poly_keys.append(keys)
            for key in keys:
                pos_to_polys.setdefault(key, []).append(pi_idx)
        for pi_idx in range(len(poly_kinds)):
            if poly_kinds[pi_idx] != -1:
                continue
            votes = {}
            seen = {pi_idx}
            frontier = [pi_idx]
            while frontier:
                cur = frontier.pop()
                for key in poly_keys[cur]:
                    for nb in pos_to_polys[key]:
                        if nb in seen:
                            continue
                        seen.add(nb)
                        if poly_kinds[nb] != -1:
                            votes[poly_kinds[nb]] = votes.get(poly_kinds[nb], 0) + 1
                        else:
                            frontier.append(nb)
            poly_kinds[pi_idx] = max(votes, key=votes.get) if votes else CAST

    for poly, k in zip(me.polygons, poly_kinds):
        if k != PAINTED:
            for li in poly.loop_indices:
                hw_pts.append(me.vertices[me.loops[li].vertex_index].co)

    rub_verts = set()
    for poly, k in zip(me.polygons, poly_kinds):
        if k != PAINTED:
            continue
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            pt = me.vertices[vi].co
            if any((pt - hp).length_squared < 0.0016 for hp in hw_pts):
                rub_verts.add(vi)

    counts = [0] * 8
    uv1_vals = [None] * len(me.loops)
    uv2_vals = [None] * len(me.loops)
    for poly, kind in zip(me.polygons, poly_kinds):
        nx, ny, nz = abs(poly.normal.x), abs(poly.normal.y), abs(poly.normal.z)
        counts[kind] += 1
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            pt = me.vertices[vi].co
            if nz >= nx and nz >= ny:
                uv1_vals[li] = (pt.x + 0.5, pt.y + 0.5)
            elif ny >= nx:
                uv1_vals[li] = (pt.x + 0.5, pt.z + 0.5)
            else:
                uv1_vals[li] = (pt.y + 0.5, pt.z + 0.5)
            ao = max(0.0, min(1.0, bake_uv.data[li].uv[0]))
            # Encode ONLY real strap/clamp contact proximity (never blanket-mark all box vertices).
            # Hardware keeps 3D corner valence for subtle edge glints.
            wear = (1.0 if vi in rub_verts else 0.0) if kind == PAINTED else (1.0 if len(sharp_dirs[vi]) >= 3 else 0.0)
            low = 1.0 - max(0.0, min(1.0, (pt.z - z_min) / z_span))
            # glTF flips V on export, so store 1.0 - wear for UV2.y == wear in Godot.
            uv2_vals[li] = ((kind + 0.5) / 8.0, 1.0 - wear)
            col.data[li].color = (wear, ao, low, 1.0)
    uv0 = me.uv_layers[0]
    uv1 = me.uv_layers[1]
    uv0.name = "UVMap"
    uv1.name = "Bake"
    for li in range(len(me.loops)):
        uv0.data[li].uv = uv1_vals[li]
        uv1.data[li].uv = uv2_vals[li]
    me.uv_layers.active_index = 0
    me.update()
    return counts


def _build_crest(build):
    name = build.__name__
    common.reset()
    _register_slots()
    polish.enable(detail=1, bevel=0, sharp_angle=43, ao_strength=.56, ao_reach=.28, edge=0)
    root = common.empty(name)
    part = CrestPart(name + "_mesh")
    socket(part)
    build(part)
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    obj = part.to_object(parent=root)
    _ground_root(root)
    # Leave only crest_meta so polish.bake() creates "Bake" containing the 24-ray AO.
    if common.POLISH is not None:
        polish.bake(root, common.POLISH)
    counts = _pack_crest_attributes(obj)
    tris = common.tris(obj)
    verts = len(obj.data.vertices)
    print(f"CREST {name:16s} {tris:4d}T {verts:4d}V draws={len(obj.data.materials)} kinds={counts}")
    assert len(obj.data.materials) == 1, f"{name}: expected 1 draw, got {len(obj.data.materials)}"
    assert counts[PAINTED] > 0, f"{name}: zero PAINTED faces"
    return root


def main():
    folder = Path(common.args()["out"] or Path(common.MODELS) / "elite_crests")
    folder.mkdir(parents=True, exist_ok=True)
    for build in BUILDERS:
        root = _build_crest(build)
        # Bake already ran inside _build_crest before packing UV2.
        saved_polish = common.POLISH
        common.POLISH = None
        try:
            common.export(root, str(folder / (build.__name__ + ".glb")))
        finally:
            common.POLISH = saved_polish


if __name__ == "__main__":
    main()
