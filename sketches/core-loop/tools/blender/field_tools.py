"""Rebuild the three pieces of hardware recovered at the optional park sites.

blender -b --factory-startup --python-exit-code 1 -P tools/blender/field_tools.py
"""
from math import cos, pi, sin
from pathlib import Path
import sys

from mathutils import Matrix

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common
from consumable_cartridges import build_prop, METAL, MINT_RING, ALONG_Y

SOOT, IRON, SLATE = "1c2428", "333d45", "63757a"
CHIP, BRASS, RUST, CORAL = "f2c177", "c28135", "743723", "cc562c"
BONE, SHADE, CERAMIC = "f9e4b6", "c8af84", "f8f2d9"
SEA, TEAL = "286762", "459b8f"


def plate(p, z, w, d, h, cut, color):
    x, y = w / 2, d / 2
    path = [(-x+cut, -y), (x-cut, -y), (x, -y+cut), (x, y-cut),
            (x-cut, y), (-x+cut, y), (-x, y-cut), (-x, -y+cut)]
    p.prism(METAL, path, h, Matrix.Translation((0, 0, z)), color)


def shoe(p):
    plate(p, .058, 1.30, .69, .116, .095, SOOT)
    plate(p, .126, 1.23, .64, .064, .090, BRASS)
    for side in (-1, 1):
        p.box(METAL, (.18, .718, .106), (side*.422, 0, .091), color=IRON)
        for y in (-.368, .368):
            p.cyl(METAL, .036, .033, .022, 6, (side*.422, y, .093), ALONG_Y, CHIP)


def pump(p):
    # The two porcelain towers leave the broken contact visible against the sky.
    plate(p, .292, 1.22, .62, .279, .095, SEA)
    plate(p, .424, 1.28, .65, .063, .102, SLATE)
    for side in (-1, 1):
        x = .422 * side
        for z, r, top, height, col in [
            (.50, .181, .164, .099, IRON), (.557, .159, .149, .051, BRASS),
            (.723, .095, .092, .37, SHADE), (.897, .119, .113, .077, RUST),
            (.972, .124, .107, .107, CHIP), (1.045, .071, .045, .058, IRON),
        ]:
            p.cyl(METAL, r, top, height, 12, (x, .022, z), color=col)
        for z in (.606, .708, .81):
            p.cyl(METAL, .16, .10, .073, 12, (x, .022, z), color=CERAMIC)
        p.box(METAL, (.123, .646, .256), (x, 0, .288), color=RUST)
        for z in (.217, .321):
            p.box(METAL, (.147, .671, .041), (x, 0, z), color=BRASS)
        p.rod(METAL, (x, .022, .973), (.136*side, .022, .973), .048, 8, BRASS)
        p.rod(MINT_RING, (.176*side, .022, .973), (.10*side, .022, .973), .068, 8, r2=.043)
    # A white enamel meter with a physical needle, and a fuse accessible from the back.
    for y, r, depth, color in [(-.063,.298,.59,SOOT),(-.36,.275,.072,BRASS),
                               (-.402,.243,.044,RUST),(-.423,.227,.024,BONE)]:
        p.cyl(METAL, r, r, depth, 24, (0, y, .428), ALONG_Y, color)
    for i in range(9):
        a = (i - 4) * .426
        tip = (.187*sin(a), -.439, .428 + .187*cos(a))
        p.box(METAL, (.023, .012, .062 if i%2==0 else .036), tip, (0, a, 0), SOOT if i < 7 else CORAL)
    p.beam(METAL, (-.022, -.458, .35), (.06, -.458, .585), .031, .018, CORAL)
    p.cyl(METAL, .043, .043, .029, 8, (0, -.474, .415), ALONG_Y, IRON)
    p.box(METAL, (.40, .118, .136), (0, .32, .303), color=IRON)
    p.rod(MINT_RING, (-.13, .387, .307), (.13, .387, .307), .039, 8)
    for x in (-.145, .145):
        p.box(METAL, (.061, .112, .122), (x, .357, .305), color=CHIP)


def bellows(p):
    # Five folded leather gussets fan out from a single hinge beside the vent.
    p.box(METAL, (1.10, .62, .10), (0, 0, .20), color=IRON)
    mat = Matrix.Rotation(pi*.5, 4, 'X')
    for i in range(5):
        z = .236 + .120*i
        hinge = .27 + .028*i
        fold = [(-.52, z), (.348, hinge), (.39, hinge + .028),
                (.324, hinge + .038), (-.509, z + .126), (-.585, z + .062)]
        p.prism(METAL, fold, .582, mat, RUST, METAL, CORAL)
        p.beam(METAL, (-.56, -.304, z+.065), (.354, -.304, hinge+.022), .031, .036, CHIP)
        p.beam(METAL, (-.56, .304, z+.065), (.354, .304, hinge+.022), .031, .036, CHIP)
    p.beam(METAL, (-.657,0,.948), (.39,0,.421), .118, .644, IRON)
    for y in (-.317, .317):
        p.beam(METAL, (-.657,y,.948), (.39,y,.421), .057, .036, BRASS)
        p.beam(METAL, (-.48,y,.249), (.088,y,.588), .046, .073, SOOT)
        p.beam(METAL, (-.403,y*1.13,.82), (.103,y*1.13,.233), .046, .073, SOOT)
        for x, z in ((-.483,.257),(-.393,.808),(-.18,.548),(.1,.558),(.098,.244)):
            p.cyl(METAL, .044, .044, .126, 8, (x, y*1.067, z), ALONG_Y, CHIP)
    p.rod(METAL, (-.577, -.363, .99), (-.577, .363, .99), .080, 12, BRASS)
    p.rod(METAL, (-.577, -.26, .99), (-.577, .26, .99), .086, 12, SOOT)
    for z,r,tip,height,col in [
        (.356,.225,.207,.398,IRON), (.544,.24,.23,.086,BRASS), (.646,.18,.162,.162,SLATE),
        (.79,.156,.156,.189,SOOT), (.9,.169,.289,.20,BRASS), (1.,.307,.307,.082,IRON),
        (1.043,.252,.252,.016,SOOT),
    ]:
        p.cyl(METAL,r,tip,height,16,(.433,0,z),color=col)
    p.cyl(MINT_RING,.172,.171,.053,16,(.433,0,.727))
    p.ring(METAL,.255,.31,.041,16,(.433,0,1.054),color=CHIP)
    for i in range(-2,3):
        p.box(METAL,(.037, .51-.053*i*i, .026),(.433+i*.091,0,1.062), color=SLATE)


def reel(p):
    # The exposed drum, its handle and the hanging hook have distinct silhouettes.
    x, z = -.094, .734
    for y in (-.132, .132):
        for foot in (-.534, .28):
            p.beam(METAL, (foot,y,.159), (x,y,z), .087, .079, IRON)
        p.box(METAL, (.97, .106, .121), (-.08, y, .203), color=SEA)
    p.cyl(METAL, .233,.233,.70,16,(x,0,z),ALONG_Y,IRON)
    for i in range(4):
        p.cyl(METAL, .321, .322, .098, 16, (x, (i-1.5)*.11, z), ALONG_Y, TEAL)
    for side in (-1,1):
        y = .274*side
        p.ring(METAL,.374,.51,.088,20,(x,y,z),ALONG_Y,BRASS)
        p.ring(METAL,.47,.519,.047,20,(x,y*1.133,z),ALONG_Y,CHIP)
        for i in range(3):
            a = pi*(i+.12)/3
            dx, dz = .42*cos(a), .42*sin(a)
            p.beam(METAL, (x-dx,y,z-dz), (x+dx,y,z+dz),.09,.11,BRASS)
        p.cyl(METAL, .18,.18,.119,12,(x,y*1.08,z),ALONG_Y,IRON)
        p.cyl(MINT_RING, .129,.129,.06,12,(x,y*1.31,z),ALONG_Y)
        p.cyl(METAL, .091,.091,.095,6,(x,y*1.32,z),ALONG_Y,CHIP)
    # A folded crank and a steel hook on the free end of the line.
    p.beam(METAL, (x,-.42,z), (-.352,-.42,.530), .068, .088, SOOT)
    p.cyl(METAL, .065,.057,.223,10,(-.352,-.504,.53), ALONG_Y, RUST)
    p.cyl(METAL, .065,.065,.036,8,(-.352,-.612,.53), ALONG_Y, CHIP)
    cord = [(x,.044,1.045),(.425,0,1.089),(.525,0,1.061),(.585,0,.998),(.589,0,.698)]
    for start, end in zip(cord, cord[1:]):
        p.rod(METAL, start, end, .039, 8, TEAL)
    for turn in cord[1:-1]:
        p.ico(METAL, .045, 1, turn, color=TEAL)
    p.cyl(METAL,.076,.066,.132,8,(.589,0,.736),color=RUST)
    p.ring(METAL,.097,.171,.096,11,(.589,0,.514),ALONG_Y,CHIP,arc=(pi*.51,2*pi+.14))
    p.rod(METAL,(.722,0,.505),(.708,0,.625),.061,6,BONE,r2=.009)


BUILDERS = {"pump_relay": pump, "quarry_bellows": bellows, "mooring_reel": reel}


def main():
    folder = Path(common.args()["out"] or Path(common.MODELS) / "field_tools")
    for name, build in BUILDERS.items():
        def assemble(part, _root):
            shoe(part)
            build(part)

        root = build_prop(name, assemble, {"detail": 1, "bevel": 0, "sharp_angle": 43,
                                          "ao_strength": .56, "ao_reach": .28, "edge": 0})
        common.export(root, str(folder / (name + ".glb")))


if __name__ == "__main__":
    main()
