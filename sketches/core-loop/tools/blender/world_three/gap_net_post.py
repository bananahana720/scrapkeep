"""The gap net's rim post (GapNetPost), shared by the strung net (enemy_gap_net.py) and the
mid-gap curtain (enemy_gap_net_curtain.py): chamfered charcoal baseplate with bolted hazard
corner clamps, riveted rust-steel davit girder with bolted splice plates and cream lower wrap,
stay-rod with ribbed hazard cut sleeve, circular speed sign with squared-C glyph, tapered
3-stripe windsock, wound-cable vertical capstan, and goggled operator in leather apron & scarf.
"""
import math

from mathutils import Vector

import fleet_crew

FLOOR = -1.1
STEEL = "53686d"
WORN = "a8aaa3"
CHAR = "charcoal"
OXIDE = "9b513a"
BRASS = "brass"


def g(x, y, z):
    return (x, -z, y)


def G(*p):
    return Vector(g(*p))


def build(post, mast, outrigger=None, net_low=None):
    # Chamfered charcoal rim baseplate with bolted hazard corner clamps + rear anchor lugs.
    post.box("fleet_paint", (2.06, 1.36, 0.16), loc=g(0.05, FLOOR + 0.08, 0), color=CHAR)
    for dz in (-0.52, 0.52):
        post.box("fleet_paint", (0.34, 0.34, 0.44), loc=g(0.95, FLOOR + 0.22, dz), color="hazard")
        with post.region(bevel=0, subsurf=0, detail=1):
            post.box("fleet_paint", (0.38, 0.38, 0.08), loc=g(0.95, FLOOR + 0.42, dz), color=CHAR)
            post.cyl("fleet_paint", 0.045, 0.045, 0.05, segs=6, loc=g(0.95, FLOOR + 0.47, dz), color=WORN)
            post.box("fleet_paint", (0.22, 0.22, 0.14), loc=g(-0.82, FLOOR + 0.22, dz), color=WORN)
            post.cyl("fleet_paint", 0.04, 0.04, 0.05, segs=6, loc=g(-0.82, FLOOR + 0.30, dz), color=CHAR)

    # Heavy mast foot gusset collar
    with post.region(bevel=0, subsurf=0, detail=1):
        post.box("fleet_paint", (0.52, 0.52, 0.22), loc=g(0.0, FLOOR + 0.26, 0), color=STEEL)
        for sx in (-0.20, 0.20):
            for sz in (-0.20, 0.20):
                post.cyl("fleet_paint", 0.032, 0.032, 0.04, segs=5, loc=g(sx, FLOOR + 0.38, sz), color=WORN)

    # Riveted rust-steel davit girder with bolted splice plates and crisp cream lower wrap.
    for (a, b), w in zip(zip(mast, mast[1:]), (0.38, 0.34, 0.28, 0.22)):
        post.beam("fleet_paint", G(*a), G(*b), w, w, color=OXIDE)
    with post.region(bevel=0, subsurf=0, detail=1):
        post.beam("fleet_paint", G(0.0, 0.22, 0), G(0.0, 0.58, 0), 0.43, 0.43, color="bone")
        for yy in (0.22, 0.58):
            post.box("fleet_paint", (0.46, 0.46, 0.065), loc=g(0.0, yy, 0), color=CHAR)
        for joint in mast[1:4]:
            post.box("fleet_paint", (0.42, 0.42, 0.34), loc=g(*joint), color=OXIDE)
            post.box("fleet_paint", (0.45, 0.45, 0.075), loc=g(joint[0], joint[1] + 0.10, joint[2]), color=CHAR)
            post.box("fleet_paint", (0.45, 0.45, 0.075), loc=g(joint[0], joint[1] - 0.10, joint[2]), color=CHAR)

    if outrigger is not None:
        post.beam("fleet_paint", G(0.0, -0.30, 0), G(outrigger, net_low, 0), 0.17, 0.17, color=STEEL)

    # Stay-rod + counterweight anchor block + ribbed hazard cut sleeve (post_cut).
    stay_top = Vector(mast[2])
    stay_foot = Vector((-1.75, FLOOR + 0.16, 0))
    cut = stay_top.lerp(stay_foot, 0.55)
    d = (stay_foot - stay_top).normalized()
    with post.region(bevel=0, subsurf=0, detail=1):
        post.rod("fleet_paint", G(*stay_top), G(*stay_foot), 0.048, segs=6, color=BRASS)
        post.rod("fleet_paint", G(*(cut - d * 0.24)), G(*(cut + d * 0.24)), 0.115, segs=8, color="hazard")
        for off in (-0.22, 0.22):
            post.rod("fleet_paint", G(*(cut + d * (off - 0.03))), G(*(cut + d * (off + 0.03))),
                     0.132, segs=8, color=CHAR)
    post.box("fleet_paint", (0.44, 0.44, 0.28), loc=g(-1.75, FLOOR + 0.14, 0), color=STEEL)
    with post.region(bevel=0, subsurf=0, detail=1):
        post.box("fleet_paint", (0.50, 0.50, 0.07), loc=g(-1.75, FLOOR + 0.035, 0), color=CHAR)

    # Circular hazard-rimmed cream speed sign with bold charcoal squared-C glyph.
    sign = Vector((-0.02, 1.25, 0.34))
    with post.region(bevel=0, subsurf=0, detail=1):
        post.box("fleet_paint", (0.14, 0.24, 0.14), loc=g(sign.x, sign.y, sign.z - 0.16), color=CHAR)
        post.cyl("fleet_paint", 0.50, 0.50, 0.065, segs=12, loc=g(*sign), rot=(math.pi / 2, 0, 0), color="hazard")
        post.cyl("fleet_paint", 0.38, 0.38, 0.075, segs=12, loc=g(sign.x, sign.y, sign.z + 0.01),
                 rot=(math.pi / 2, 0, 0), color="bone")
        for dy in (-0.11, 0.11):
            post.box("fleet_paint", (0.44, 0.085, 0.085), loc=g(sign.x, sign.y + dy, sign.z + 0.052), color=CHAR)
        post.box("fleet_paint", (0.085, 0.085, 0.30), loc=g(sign.x + 0.20, sign.y, sign.z + 0.052), color=CHAR)

    # Tapered 3-stripe windsock on collared mast finial.
    sx, sy = mast[3][0], mast[3][1]
    with post.region(bevel=0, subsurf=0, detail=1):
        post.rod("fleet_paint", G(sx, sy, 0), G(sx - 0.2, sy + 0.80, 0), 0.042, segs=6, color=CHAR)
        post.cyl("fleet_paint", 0.07, 0.07, 0.07, segs=6, loc=g(sx - 0.2, sy + 0.81, 0), color=WORN)
        for k in range(3):
            r0, r1 = 0.24 - 0.05 * k, 0.19 - 0.05 * k
            a = Vector((sx - 0.2 - 0.36 * k, sy + 0.70, 0.0))
            b = a + Vector((-0.36, -0.08, 0.0))
            post.rod("fleet_paint", G(*a), G(*b), r0, segs=8, color="hazard" if k % 2 == 0 else "bone", r2=r1)

    # Wound-cable vertical capstan drum with pale crank handle & flanged head.
    with post.region(bevel=0, subsurf=0, detail=1):
        post.cyl("fleet_paint", 0.22, 0.25, 0.56, segs=8, loc=g(-0.55, FLOOR + 0.44, 0.25), color=STEEL)
        for k in range(3):
            post.ring("fleet_paint", 0.22, 0.265, 0.065, segs=8,
                      loc=g(-0.55, FLOOR + 0.32 + k * 0.12, 0.25), color=BRASS)
        post.cyl("fleet_paint", 0.33, 0.33, 0.065, segs=10, loc=g(-0.55, FLOOR + 0.73, 0.25), color=CHAR)
        post.rod("fleet_paint", G(-0.55, FLOOR + 0.76, 0.25), G(-0.05, FLOOR + 0.83, 0.62), 0.042, segs=6, color=WORN)
        post.cyl("fleet_paint", 0.065, 0.065, 0.12, segs=6, loc=g(-0.05, FLOOR + 0.88, 0.62), color="hazard")

    # Goggled russet operator in leather apron, slate neck yoke, boots & streaming scarf.
    crew = Vector((-0.05, 0.25, 0.85))
    with post.region(bevel=0, subsurf=2, detail=1):
        post.cyl("fleet_paint", 0.36, 0.30, 0.95, segs=8, loc=g(crew.x, FLOOR + 0.62, crew.z), color=OXIDE)
    with post.region(bevel=0.010, detail=1):
        post.box("fleet_paint", (0.64, 0.44, 0.16), loc=g(crew.x, FLOOR + 1.02, crew.z), color="petrol")
    with post.region(bevel=0, subsurf=0, detail=1):
        post.box("fleet_paint", (0.44, 0.10, 0.54), loc=g(crew.x, FLOOR + 0.56, crew.z + 0.30), color=CHAR)
        for side in (-1, 1):
            post.box("fleet_paint", (0.24, 0.34, 0.16), loc=g(crew.x + side * 0.19, FLOOR + 0.08, crew.z + 0.04),
                     color=CHAR)
        post.beam("fleet_paint", G(crew.x - 0.15, -0.22, crew.z - 0.25),
                  G(crew.x - 0.96, -0.14, crew.z - 0.65), 0.24, 0.05, color="bone")
    fleet_crew.head(post, crew, r=0.30, facing=(0.0, 1.0), hat="goggles")
    with post.region(bevel=0, subsurf=1, detail=1):
        for side in (-1, 1):
            post.rod("fleet_paint", G(crew.x + side * 0.32, -0.22, crew.z),
                     G(crew.x + side * 0.20, -0.55, crew.z - 0.35), 0.072, segs=5, color=OXIDE)
    return {"post_cut": cut, "sign": sign, "crew_head": crew}
