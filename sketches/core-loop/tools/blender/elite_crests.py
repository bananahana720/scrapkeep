"""Bake each elite's working equipment as one painted mesh on the same socket.

blender -b --factory-startup --python-exit-code 1 -P tools/blender/elite_crests.py
"""
from math import cos, pi, sin
from pathlib import Path
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common
from consumable_cartridges import build_prop, METAL, ALONG_Y
from field_tools import plate, SOOT, IRON, SLATE, BRASS, CHIP, RUST, CORAL, BONE, CERAMIC, TEAL

ICE, BLUE, MINT = "9fe6ed", "3c6fa8", "5de6ca"
SIDES = (-1, 1)


def socket(p):
    plate(p, .075, .54, .60, .15, .09, SOOT)
    plate(p, .18, .50, .55, .075, .08, BRASS)
    p.cyl(METAL, .217, .158, .283, 8, (0, 0, .295), color=IRON)


def panel(p, points, depth, color, edge=IRON, y=0):
    m = Matrix.Translation((0, y, 0)) @ Matrix.Rotation(pi / 2, 4, 'X')
    p.prism(METAL, points, depth, m, color, METAL, edge)


def axle(p, x, z, radius, depth, color, y=0):
    p.cyl(METAL, radius, radius, depth, 10, (x, y, z), ALONG_Y, color)


def stamp(p):
    p.beam(METAL, (0, .315, .437), (0, -.690, .937), .26, .28, BRASS)
    axle(p, 0, .436, .204, .66, RUST)
    for i, (w, h, col) in enumerate(((1.41, .414, CORAL), (1.53, .088, SOOT), (1.49, .094, CHIP))):
        z = (.991, .741, .651)[i]
        cut = min(.095, h * .36)
        panel(p, [(-w/2, z-h/2), (w/2, z-h/2), (w/2, z+h/2-cut),
                  (w/2-cut, z+h/2), (-w/2+cut, z+h/2), (-w/2, z+h/2-cut)], .57, col, RUST, -.599)
    for s in SIDES:
        p.box(METAL, (.13, .60, .438), (s*.443, -.599, .99), color=IRON)
        axle(p, s*.443, 1.01, .049, .635, CHIP, -.599)
    p.box(METAL, (.217, .37, .072), (0, -.596, 1.219), color=BONE)


def rail(p):
    p.box(METAL, (.462, .55, .531), (0, .089, .525), color=IRON)
    for s in SIDES:
        x = s*.173
        p.box(METAL, (.139, 2.108, .219), (x, -.34, .742), color=BRASS)
        p.box(METAL, (.078, 2.141, .072), (x, -.34, .885), color=CHIP)
        p.box(METAL, (.116, .493, .269), (x, .441, 1.047), (-.36, 0, 0), BLUE)
        for y in (-1.229, -.319, .356):
            p.box(METAL, (.190, .116, .335), (x, y, .779), color=SOOT)
    p.rod(METAL, (0, -.44, .768), (0, -1.675, .768), .098, 8, BONE, r2=.018)


def rearblast(p):
    # The bell mouths face away from the plate. Keep them hollow in a rear view.
    plate(p, .41, 1.038, .562, .256, .121, RUST)
    for s in SIDES:
        a = Vector((s*.245, -.07, .458))
        axis = Vector((s*.42, .95, .391)).normalized()
        angle = Vector((0, 0, 1)).rotation_difference(axis).to_euler()
        p.rod(METAL, a, a+axis*.84, .153, 12, IRON, r2=.331)
        for t, r, d, col in ((.19,.244,.125,BRASS),(.49,.307,.29,CORAL),(.685,.356,.125,RUST)):
            p.ring(METAL, r-.095, r, d, 12, a+axis*t, angle, col)
        p.rod(METAL, a+axis*.813, a+axis*.878, .359, 12, SOOT)
        for t, r, col in ((.82,.383,SLATE),(.929,.417,BRASS),(.995,.449,CHIP)):
            p.ring(METAL, r-.099, r, .121, 12, a+axis*t, angle, col)
        p.ring(METAL, .105, .184, .027, 12, a+axis*.882, angle, CORAL)


def arc_fence(p):
    plate(p, .404, 1.73, .484, .224, .094, TEAL)
    for s in SIDES:
        x = .654*s
        p.cyl(METAL, .126, .085, .927, 10, (x, 0, .924), color=SLATE)
        for z, r, top, h, col in ((.512,.247,.201,.177,IRON),(.649,.199,.148,.13,BRASS),
                                  (.796,.239,.129,.118,CERAMIC),(.951,.239,.129,.118,CERAMIC),
                                  (1.106,.239,.129,.118,CERAMIC),(1.274,.145,.145,.201,TEAL)):
            p.cyl(METAL, r, top, h, 12, (x, 0, z), color=col)
        p.rod(METAL, (x,0,1.364), (s*.294,0,1.238), .08, 8, CHIP)
        p.rod(METAL, (s*.371,0,1.265), (s*.166,0,1.193), .097, 8, MINT, r2=.048)
        p.ico(METAL, .117, 1, (x,0,1.412), color=MINT)


def slag_wake(p):
    p.ring(METAL, .554, .778, .329, 16, (0, 0, .977), ALONG_Y, RUST, arc=(pi, 2*pi))
    for s in SIDES:
        a = Vector((s*.523, -.155, .519))
        b = Vector((s*.853, .808, 1.115))
        p.rod(METAL, a, b, .24, 8, SOOT, r2=.159)
        for i in range(4):
            q = .18*i + .06
            p.rod(METAL, a.lerp(b,q), a.lerp(b,q+.12), .27-.02*i, 8, CORAL, r2=.19-.016*i)
        p.rod(METAL, a.lerp(b,.855), b, .187, 8, CHIP, r2=.213)
        p.rod(METAL, b, a.lerp(b,1.03), .139, 8, SOOT)
        p.rod(METAL, (s*.32,-.045,.32), (s*.61,-.045,.87), .062, 8, CHIP)


def pressure_surge(p):
    p.cyl(METAL, .141, .141, .61, 10, (0,0,.561), color=SLATE)
    for r, d, col in ((.662,.149,RUST),(.609,.198,CORAL)):
        p.ring(METAL, .493, r, d, 24, (0,0,.924), ALONG_Y, col)
    for i in range(5):
        a = i*2*pi/5 + pi/2
        p.rod(METAL, (0,0,.924), (.551*cos(a),0,.924+.551*sin(a)), .062, 8, CORAL)
        axle(p, .581*cos(a), .924+.581*sin(a), .098, .242, CHIP)
    axle(p, 0, .924, .204, .616, IRON)
    axle(p, 0, .924, .116, .679, BONE)
    # The return pipe makes the valve identifiable from the narrow side.
    p.rod(METAL, (0,.221,.924), (0,.615,.924), .14, 10, RUST)
    p.rod(METAL, (0,.615,.924), (0,.255,.28), .113, 10, BRASS)
    p.ico(METAL, .163, 1, (0,.615,.924), color=RUST)
    axle(p, 0, .924, .168, .107, SLATE, .472)

def cave_tremor(p):
    for z, color in ((.267,RUST), (.76,CHIP)):
        panel(p, [(0,z),(.922,z+.479),(.838,z+.795),(0,z+.417),(-.838,z+.795),(-.922,z+.479)], .343, color)
    for s in SIDES:
        x = .689*s
        p.cyl(METAL,.126,.099,.786,8,(x,0,.973),color=SOOT)
        for z in (.834,1.328):
            axle(p, x, z, .092, .444, SLATE)
            axle(p, x, z, .057, .481, BONE)
    axle(p, 0, .686, .147, .356, IRON)
    for s in SIDES:
        p.beam(METAL,(0,0,.396),(0,.48*s,.706),.24,.23,RUST)
        p.beam(METAL,(0,0,.876),(0,.48*s,1.186),.24,.23,CHIP)
        p.cyl(METAL,.093,.099,.469,8,(0,.419*s,.92),color=SLATE)


def burrow_ambush(p):
    p.cyl(METAL, .451, .376, .202, 12, (0,0,.392), color=IRON)
    p.cyl(METAL, .346, .018, 1.24, 12, (0,0,1.09), color=RUST)
    for i in range(32):
        def thread(t):
            r = .612 - .016*t
            return (r*cos(.537*t), r*sin(.537*t), .476 + t*.035)
        p.rod(METAL, thread(i), thread(i+1), .087-.0016*i, 6, CHIP)
        p.rod(METAL, (0,0,.449+i*.035), thread(i), .144-.003*i, 6, CORAL, r2=.081-.0015*i)
    p.cyl(METAL, .116, .006, .309, 8, (0,0,1.606), color=BONE)


def rubble_shell(p):
    plate(p, .412, 1.708, .595, .209, .089, SOOT)
    for x, y, z in ((-.616,0,.99),(.616,0,.99),(0,-.144,1.368)):
        def slab(inset, col, depth):
            w, bottom = .342-inset, .328+inset
            panel(p, [(x-w,bottom+.129),(x-w,z-.127-inset),(x-w*.48,z-inset),
                       (x+w*.58,z-inset),(x+w,z-.154-inset),(x+w,bottom+.094),
                       (x+w*.64,bottom),(x-w*.43,bottom)], depth, col, RUST, y)
        slab(0,SLATE,.421)
        slab(.071, BONE if not x else CHIP,.489)
        axle(p, x, z-.183, .065, .531, IRON, y)


def verb_brace(p):
    for s in SIDES:
        a, b = (-.713,0,.883-s*.573), (.713,0,.883+s*.573)
        p.beam(METAL, a, b, .267, .226, BLUE)
        for end in (a,b):
            p.box(METAL, (.194, .335, .434), end, (0,-s*.688,0), color=ICE)
            axle(p, end[0], end[2], .062, .383, IRON)
    axle(p, 0, .885, .279, .411, SOOT)
    axle(p, 0, .885, .218, .449, BRASS)
    axle(p, 0, .885, .132, .496, BONE)
    p.cyl(METAL, .139, .117, .507, 8, (0,0,.514), color=IRON)
    for s in SIDES:
        p.beam(METAL, (0,-.491,.88-s*.41), (0,.491,.88+s*.41), .167, .138, BLUE)
        for end in SIDES:
            p.cyl(METAL,.099,.099,.12,8,(0,end*.491,.88+s*end*.41),color=ICE)


def wind_shear(p):
    for s in SIDES:
        for i, color in enumerate((BLUE, TEAL, ICE)):
            h = .371 + .163*i
            reach = .927 + .287*i
            panel(p, [(0,h),(s*(reach-.359),h+.205),(s*reach,h+.534),
                      (s*(reach-.477),h+.435),(0,h+.239)], .348-i*.085, color, SLATE, .071*i)
        p.rod(METAL,(0,0,.472),(s*1.185,0,1.046),.046,6,BONE,r2=.02)
    p.rod(METAL,(0,.493,.49),(0,-.754,.76),.249,10,IRON,r2=.095)
    p.rod(METAL,(0,-.417,.687),(0,-.773,.766),.179,10,CHIP,r2=.025)
    axle(p, 0, .516, .158, .497, SLATE)
    fin = [(.237,.539),(.668,.493),(.914,1.156),(.685,1.069)]
    m = Matrix.Rotation(pi/2, 4, 'Z') @ Matrix.Rotation(pi/2, 4, 'X')
    p.prism(METAL, fin, .082, m, ICE, METAL, BLUE)
    p.rod(METAL,(0,.409,.476),(0,.799,.499),.089,8,SLATE,r2=.02)


def line_snare(p):
    axle(p, 0, .522, .29, .314, TEAL)
    for y in (-.191, .191):
        axle(p, 0, .522, .346, .096, IRON, y)
    axle(p, 0, .522, .173, .52, MINT)
    axle(p, 0, .522, .09, .569, BRASS)
    p.rod(METAL, (0,0,.739), (-.317,0,1.324), .099, 8, TEAL, r2=.128)
    p.ring(METAL, .286, .512, .25, 18, (.064,0,1.244), ALONG_Y, CHIP, arc=(-.677,pi+.313))
    panel(p, [(.223,1.233),(.507,1.067),(.387,.824),(.251,.869)], .268, BONE)
    p.rod(METAL, (-.116,0,.953), (-.22,0,1.146), .166, 8, SOOT)
    # A coil pays out over the front of the reel and meets the heel of the hook.
    cord = [(0,-.214,.5),(-.12,-.489,.599),(-.239,-.515,.889),
            (-.31,-.373,1.289),(-.343,-.072,1.493)]
    for a, b in zip(cord, cord[1:]):
        p.rod(METAL, a, b, .061, 8, MINT)
    for joint in cord[1:-1]:
        p.ico(METAL, .073, 1, joint, color=TEAL)


BUILDERS = (stamp, rail, rearblast, arc_fence, slag_wake, pressure_surge, cave_tremor,
            burrow_ambush, rubble_shell, verb_brace, wind_shear, line_snare)


def main():
    folder = Path(common.args()["out"] or Path(common.MODELS) / "elite_crests")
    for build in BUILDERS:
        def assemble(part, _root):
            socket(part)
            build(part)

        root = build_prop(build.__name__, assemble, {"detail": 1, "bevel": 0, "sharp_angle": 43,
                                                    "ao_strength": .56, "ao_reach": .28, "edge": 0})
        common.export(root, str(folder / (build.__name__ + ".glb")))


if __name__ == "__main__":
    main()
