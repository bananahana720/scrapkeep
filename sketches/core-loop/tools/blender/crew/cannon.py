"""Cannon. Cast ceramic shells with joint clearance, enamel inlays and an iris of sliding vanes."""

import math

from mathutils import Vector
from surface import BRASS, GLINT, X, Y, Z

SALT, IVORY, BISQUE, WEAR, SILT = "fff3d3", "ebd6ab", "cfba94", "937763", "665451"
PATINA, JADE, DEEP, MOSS = "5e958b", "306160", "193138", "488180"
SEAL, RUBBER, LIME = "1b242b", "2a272d", "bafa7f"


def turn(m, bone, center, axis, rows, n=10):
    d = Vector(center)
    u = Vector(axis).normalized()
    m.loft(
        bone, IVORY, [(*(d + u * at), r, r, paint) for at, r, paint in rows], n, axis=u, side=X if abs(u.x) < 0.9 else Y
    )


def face(m):
    def glaze(p, c, i, a, b):
        if b < -0.48 and i < 4:
            c = WEAR
        if b > 0.60 and i in (4, 5, 6):
            c = SALT
        return p, c

    m.loft(
        "head",
        IVORY,
        [
            (0, y, z, w, d, c)
            for y, z, w, d, c in [
                (24, 132, 55, 49, SILT),
                (28, 155, 99, 97, WEAR),
                (32, 202, 149, 137, BISQUE),
                (37, 251, 170, 154, IVORY),
                (39, 296, 172, 159, IVORY),
                (39, 352, 157, 147, BISQUE),
                (33, 400, 129, 119, IVORY),
                (32, 431, 84, 83, IVORY),
                (26, 447, 32, 34, SALT),
            ]
        ],
        16,
        form=glaze,
    )
    for s in (-1, 1):
        # The raised eye sockets and their inset shutter plates move independently.
        eye = (111 * s, 163, 303)
        normal = Vector((s * 0.42, 0.90, 0.03)).normalized()
        m.region = "rim"
        turn(
            m,
            "head",
            eye,
            normal,
            [(-23, 53, WEAR), (-7, 56, IVORY), (3, 53, SALT), (6, 45, WEAR), (6, 40, BISQUE), (1, 35, IVORY)],
            12,
        )
        m.region = "pupil"
        m.ovoid("head", SEAL, (s * 114, 166, 303), (35, 39, 23), 10, 4, axis=normal)
        m.ovoid("head", GLINT, (s * 120 - 7, 188, 318), (7, 8, 5), 6, 3, axis=normal)
        m.region = ""
        m.cord(
            "head",
            WEAR,
            [
                (s * x, y, z, r)
                for x, y, z, r in [(59, 51, 436, 2), (76, 125, 404, 4), (78, 168, 366, 3), (92, 170, 350, 2)]
            ],
            4,
            side=X,
        )
        m.plate("head", WEAR, [(s * 128, 141, 246), (s * 152, 115, 230), (s * 130, 141, 236), (s * 112, 163, 248)], 5)
        m.plate("head", WEAR, [(s * 98, 160, 372), (s * 109, 159, 356), (s * 132, 137, 362)], 4)
    m.region = "collar"
    turn(
        m,
        "jaw",
        (0, 166, 250),
        Y,
        [
            (-63, 78, WEAR),
            (0, 92, BISQUE),
            (17, 94, IVORY),
            (23, 87, WEAR),
            (26, 74, SEAL),
            (56, 71, SILT),
            (65, 75, SALT),
            (94, 74, BISQUE),
            (110, 67, SALT),
            (115, 58, WEAR),
            (115, 51, SEAL),
            (100, 47, DEEP),
        ],
        14,
    )
    m.region = "vane"
    for j in range(6):

        def point(x, r, z, j=j):
            angle = (j + x) * math.tau / 6
            return (math.cos(angle) * r, z, 250 + math.sin(angle) * r)

        m.plate(
            "snout",
            BRASS if j % 2 else BISQUE,
            [point(0, 58, 282), point(0.85, 57, 285), point(1.18, 36, 285), point(0.46, 34, 284)],
            9,
        )
    m.region = "heart"
    turn(m, "snout", (0, 267, 250), Y, [(0, 36, PATINA), (12, 33, "79a554"), (18, 27, LIME)], 10)
    m.region = ""


def shell(m):
    m.loft(
        "spine_01",
        JADE,
        [
            (0, y, z, w, d, c)
            for y, z, w, d, c in [
                (-16, -358, 104, 88, DEEP),
                (-9, -329, 192, 162, SEAL),
                (-8, -257, 229, 178, MOSS),
                (-5, -156, 241, 187, JADE),
                (0, -80, 233, 191, JADE),
                (0, -10, 191, 155, MOSS),
                (0, 27, 132, 116, SEAL),
                (0, 42, 96, 81, PATINA),
            ]
        ],
        14,
    )
    m.loft(
        "spine_02",
        DEEP,
        [
            (0, 20, z, r, r * 0.83, c)
            for z, r, c in [
                (-7, 115, DEEP),
                (26, 125, JADE),
                (43, 121, PATINA),
                (49, 115, SEAL),
                (76, 91, DEEP),
                (105, 94, MOSS),
                (122, 108, JADE),
                (143, 103, PATINA),
                (159, 76, DEEP),
            ]
        ],
        12,
    )
    m.loft(
        "neck",
        JADE,
        [
            (0, 30, z, r, r * 0.82, c)
            for z, r, c in [(95, 86, DEEP), (128, 100, MOSS), (136, 101, PATINA), (163, 80, SEAL)]
        ],
        10,
    )
    m.loft(
        "spine_01",
        JADE,
        [
            (0, y, -102, w, d, c)
            for y, w, d, c in [
                (-273, 70, 74, DEEP),
                (-259, 150, 176, MOSS),
                (-219, 249, 265, JADE),
                (-170, 298, 310, MOSS),
                (-142, 305, 316, PATINA),
                (-112, 302, 319, DEEP),
                (-101, 300, 311, JADE),
                (-87, 291, 298, PATINA),
                (-50, 238, 255, DEEP),
            ]
        ],
        16,
        axis=Y,
    )
    for s in (-1, 1):
        m.plate(
            "spine_02",
            MOSS,
            [
                (s * x, y, z)
                for x, y, z in [
                    (8, 156, -33),
                    (78, 152, -46),
                    (159, 117, -5),
                    (204, 87, -86),
                    (152, 165, -182),
                    (12, 211, -118),
                ]
            ],
            31,
        )
        m.plate(
            "spine_02",
            JADE,
            [
                (s * x, y, z)
                for x, y, z in [(7, 213, -132), (132, 178, -183), (102, 197, -231), (50, 170, -302), (5, 192, -287)]
            ],
            23,
        )
        m.cord(
            "spine_01",
            DEEP,
            [(s * x, y, -110, w) for x, y, w in [(0, -275, 9), (130, -270, 11), (238, -230, 10), (296, -180, 7)]],
            5,
            side=Z,
        )
    m.cord("tail.01", IVORY, [(0, -205, -278, 33), (0, -261, -282, 22), (0, -337, -290, 5)], 8)
    m.plate(
        "spine_01",
        PATINA,
        [(-25, -288, -103), (-11, -289, -135), (16, -289, -130), (29, -288, -103), (0, -288, -75)],
        10,
        normal=-Y,
    )
    m.plate("spine_02", BRASS, [(-11, 217, -127), (0, 216, -150), (13, 217, -127), (0, 217, -99)], 10)


def limbs(m, s, side):
    up, low, hand, curl = [part + "." + side for part in ("upper_arm", "lower_arm", "hand", "curl")]

    def limb(bone, p, q, r):
        axis = Vector(q) - Vector(p)
        length = axis.length
        turn(
            m,
            bone,
            p,
            axis,
            [
                (0, r * 0.68, WEAR),
                (12, r * 0.98, BISQUE),
                (28, r, SALT),
                (length - 32, r * 0.91, BISQUE),
                (length - 17, r * 0.94, IVORY),
                (length, r * 0.76, WEAR),
            ],
            8,
        )

    limb(up, (s * 236, 54, -84), (s * 347, 199, -116), 72)
    limb(low, (s * 354, 264, -88), (s * 321, 368, 11), 74)
    limb("pelvis", (s * 123, 23, -266), (s * 180, 166, -275), 98)
    limb("pelvis", (s * 185, 247, -320), (s * 192, 357, -415), 88)
    turn(
        m,
        "pelvis",
        (s * 183, 244, -274),
        (0, 1, 0.32),
        [(0, 78, SEAL), (43, 72, IVORY), (54, 64, SALT), (56, 54, WEAR), (55, 52, IVORY)],
        9,
    )
    m.loft(
        hand,
        IVORY,
        [
            (s * 320, y, z, w, d, c)
            for y, z, w, d, c in [
                (333, 26, 50, 49, WEAR),
                (374, 42, 78, 61, BISQUE),
                (432, 51, 81, 61, IVORY),
                (455, 65, 74, 44, SALT),
            ]
        ],
        8,
        axis=Y,
    )
    for i in range(3):
        x = s * (267 + 53 * i)
        m.loft(
            curl,
            IVORY,
            [
                (x, 427, z, r, d, c)
                for z, r, d, c in [
                    (19, 24, 44, WEAR),
                    (38, 29, 55, BISQUE),
                    (90, 29, 55, IVORY),
                    (116 - 6 * abs(i - 1), 25, 37, SALT),
                ]
            ],
            6,
            phase=0.524,
        )

    def chip(bone, c, path, depth):
        m.plate(bone, c, [(x * s, y, z) for x, y, z in path], depth)

    chip(
        "pelvis",
        IVORY,
        [(119, 372, -368), (139, 373, -338), (188, 381, -328), (243, 371, -335), (257, 378, -370), (184, 398, -354)],
        26,
    )
    chip(
        "pelvis",
        SILT,
        [(111, 467, -443), (139, 497, -440), (223, 497, -440), (260, 473, -443), (223, 497, -457), (138, 497, -457)],
        10,
    )
    chip(
        hand,
        BISQUE,
        [(240, 393, 25), (225, 405, 53), (226, 430, 91), (244, 454, 88), (261, 455, 40), (249, 446, 13)],
        31,
    )
    chip(up, IVORY, [(191, 97, -29), (201, 74, -4), (246, 67, 1), (286, 59, -23), (287, 87, -49), (227, 117, -67)], 28)
    chip("pelvis", WEAR, [(119, 387, -355), (144, 386, -334), (155, 387, -340), (148, 386, -345)], 6)
    chip(low, WEAR, [(357, 373, -66), (377, 359, -84), (355, 367, -93)], 9)


def seals(m, s, side):
    for bone, p, r in [("lower_arm." + side, (357 * s, 231, -110), 58), ("pelvis", (s * 183, 188, -276), 84)]:
        m.ovoid(bone, SEAL, p, (r, r, r), 8, 4)
    m.loft(
        "pelvis",
        RUBBER,
        [
            (s * 190, y, z, w, d)
            for y, z, w, d in [
                (325, -449, 50, 44),
                (366, -457, 79, 69),
                (408, -456, 91, 73),
                (468, -431, 87, 72),
                (487, -425, 77, 61),
                (492, -420, 59, 45),
            ]
        ],
        10,
        axis=Y,
    )
    turn(
        m,
        "upper_arm." + side,
        (s * 231, 18, -74),
        (s, 0, 0),
        [(-61, 75, RUBBER), (-12, 78, SEAL), (30, 72, RUBBER), (52, 53, RUBBER)],
        8,
    )
    turn(m, "hand." + side, (s * 320, 375, 31), Y, [(-32, 55, SEAL), (-11, 56, RUBBER), (17, 48, SEAL)], 7)


def sculpt(m):
    m.material("ancient_enamel")
    face(m)
    shell(m)
    for s, side in [(-1, "L"), (1, "R")]:
        limbs(m, s, side)
    m.material("rubber")
    for s, side in [(-1, "L"), (1, "R")]:
        seals(m, s, side)
    m.material("ancient_light")
    m.region = "heart"
    m.loft("snout", LIME, [(0, 282, 250, 27, 27), (0, 290, 250, 20, 20)], 5, axis=Y)
    m.region = ""
    last = []
    for y, z in [
        (-190, -401),
        (-230, -351),
        (-267, -279),
        (-280, -207),
        (-288, -105),
        (-280, 0),
        (-269, 83),
        (-235, 154),
        (-188, 206),
    ]:
        row = [m.vertex((x, y, z), LIME, "spine_01") for x in [-5, 5]]
        if last:
            m.faces.append((last[0], last[1], row[1], row[0]))
        last = row


def expressions(m, obj):
    def close(p, r, s):
        p.z = 303 + (p.z - 303) * 0.15
        p.y -= max(0, p.y - 180)

    def narrow(p, r, s):
        p.z = 300 + (p.z - 303) * 0.38 + (abs(p.x) - 113) * 0.27
        p.y -= max(0, p.y - 180) * 0.9

    def smile(p, r, s):
        p.z = 319 + (p.z - 303) * 0.18 - (abs(p.x) - 114) ** 2 * 0.013
        p.y -= max(0, p.y - 180)

    def guard(p, r, s):
        p.z = 299 + (p.z - 303) * 0.55 + (abs(p.x) - 111) * 0.46
        p.x += s * 5

    def move(p, r, s, k):
        radius = math.hypot(p.x, p.z - 250)
        dist = max(0, (p.y - 185) / 111)
        if r == "vane":
            f = (1.0 - max(0, (radius - 34) / 24)) * k
            p.x *= 1.0 + f
            p.z = 250 + (p.z - 250) * (1.0 + f)
        elif r == "heart":
            p.x *= 1.0 + k
            p.z = 250 + (p.z - 250) * (1.0 + k)
        p.y += dist * k * 23

    def recoil(p, r, s):
        if r == "rim":
            p.x += s * 10
            p.z += 6
        else:
            p.y -= (p.y - 184) * 0.33

    iris = ["vane", "heart"]
    m.pose(obj, "blink", ["pupil"], close)
    m.pose(obj, "wince_squint", ["pupil"], narrow)
    m.pose(obj, "cheer_grin", ["pupil"], smile)
    m.pose(obj, "brace_grimace", ["pupil"], guard)
    m.pose(obj, "shout_open", ["collar"] + iris, lambda p, r, s: move(p, r, s, 0.45))
    m.pose(obj, "species_quirk", ["collar", "rim"] + iris, recoil)
    m.pose(obj, "aperture_iris", iris, lambda p, r, s: move(p, r, s, -0.54))
