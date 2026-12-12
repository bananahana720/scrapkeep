"""Rivet. A tunnel runner with a piped work shirt and a pair of welder's eyes."""

from mathutils import Vector
from outfit import legs, sleeve
from surface import BOOT, BRASS, COPPER, GLINT, HIDE, INK, SEAM, Suit, X, Y, Z, blend

FUR, FELT, DUST, DOWN = "393039", "553f3c", "836758", "af8e76"
BLUSH, CLOVER, PEACH = "b35e51", "e89373", "ffc59c"
OXIDE, BROWN, SIENNA = "603028", "93492d", "cf7843"
LINEN, CREAM, OCHRE = "dec08d", "ffedbb", "9d764c"


def head(m):
    def cheeks(p, c, j, a, b):
        if b > 0:
            p.y += max(0, b) ** 10 * [22, 44, 69, 65, 43, 22, 0, 0, 0, 0, 0, 0][j]
            if 2 <= j <= 5 and abs(a) < 0.85:
                p.z += 12 * abs(a) ** 0.5
                c = DOWN if j < 4 else DUST if j == 4 else FELT
        return p, c

    m.loft(
        "head",
        FUR,
        [
            (0, 69, -14, 90, 114, FUR, blend("head", "neck", 0.28)),
            (0, 30, 6, 164, 173, FELT),
            (0, 14, 32, 211, 207, FUR),
            (0, 4, 69, 249, 222, FUR),
            (0, 8, 106, 270, 230, FELT),
            (0, 4, 163, 273, 240, FUR),
            (0, -2, 219, 270, 241, FUR),
            (0, -6, 270, 253, 236, FELT),
            (0, -11, 315, 224, 207, FUR),
            (0, -15, 359, 180, 172, FELT),
            (0, -17, 389, 115, 124, DUST),
            (0, -10, 403, 55, 70, FELT),
        ],
        30,
        form=cheeks,
    )
    m.loft(
        "head",
        HIDE,
        [
            (0, -6, 194, 271, 244, INK),
            (0, -6, 200, 283, 255, HIDE),
            (0, -7, 236, 278, 253, BOOT),
            (0, -7, 247, 276, 251, SEAM),
            (0, -7, 251, 270, 242, INK),
        ],
        24,
    )
    for s, side in [(-1, "L"), (1, "R")]:
        ear = "ear." + side
        m.region = "ear"
        n = Vector((s * 0.83, 0.48, 0.18)).normalized()
        m.loft(
            ear,
            FELT,
            [
                (s * 235, 41, 184, 47, 55, FUR),
                (s * 263, 57, 203, 42, 57, FELT),
                (s * 274, 68, 207, 44, 52, DUST),
                (s * 281, 75, 207, 33, 37, FELT),
                (s * 287, 79, 211, 23, 27, OXIDE),
                (s * 285, 74, 207, 15, 18, INK),
            ],
            12,
            axis=n,
            side=Y,
        )
        m.region = ""
        # Combed points on the cheeks leave the mouth line clear.
        for x, z, r in [(208, 101, 32), (173, 66, 36), (147, 60, 25)]:
            m.loft(
                "head",
                FELT,
                [
                    (s * x, 149, z, r, r, DUST),
                    (s * (x + 20), 166, z - 18, r * 0.85, r * 0.51, DOWN),
                    (s * (x + 51), 141, z - 31, 3, 3, FELT),
                ],
                7,
                axis=None,
                side=Y,
            )
    for x, y, h in [(-39, 53, 416), (12, 19, 431), (82, 13, 412)]:
        m.loft(
            "crest",
            FUR,
            [
                (x, y, 375, 50, 46, FUR),
                (x - 5, y - 12, 401, 39, 31, FELT),
                (x - 22, y - 35, h - 8, 24, 19, DUST),
                (x - 73, y - 81, h, 3, 2, FELT),
            ],
            8,
            axis=None,
        )
    m.plate(
        "crest",
        FELT,
        [(-58, 95, 390), (-67, 31, 415), (-54, -2, 415), (-3, 7, 409), (32, 50, 396), (39, 98, 385), (-9, 113, 385)],
        8,
        normal=Z,
    )
    muzzle(m)
    goggles(m)


def muzzle(m):
    m.region = "jaw"
    m.loft(
        "jaw",
        DUST,
        [
            (0, 205, 21, 66, 58, FUR),
            (0, 224, 32, 95, 72, DOWN),
            (0, 232, 48, 106, 73, "ddb994"),
            (0, 227, 66, 87, 67, DOWN),
        ],
        16,
    )
    m.region = "mouth"
    m.cord(
        "jaw",
        INK,
        [
            (-106, 259, 58, 3),
            (-81, 281, 52, 5),
            (-39, 302, 48, 9),
            (0, 307, 46, 9),
            (39, 302, 48, 9),
            (82, 285, 56, 7),
            (112, 260, 76, 3),
        ],
        7,
        side=Z,
    )
    m.region = "palate"
    m.loft(
        "jaw",
        INK,
        [
            (0, 287, 39, 42, 10, OXIDE),
            (0, 291, 44, 65, 18, "b45348"),
            (0, 292, 51, 70, 17, "54242b"),
            (0, 289, 60, 72, 16, INK),
            (0, 282, 70, 61, 14, INK),
        ],
        14,
    )
    m.region = "nose"
    m.loft(
        "snout",
        CLOVER,
        [
            (0, 204, 108, 128, 87, FELT, blend("head", "snout", 0.26)),
            (0, 258, 108, 122, 81, DUST, blend("head", "snout", 0.59)),
            (0, 301, 105, 103, 63, DOWN),
            (0, 329, 101, 86, 51, BLUSH),
            (0, 340, 99, 75, 44, CLOVER),
            (0, 352, 101, 78, 54, PEACH),
            (0, 375, 97, 73, 52, CLOVER),
            (0, 397, 101, 68, 42, "f0a382"),
            (0, 404, 102, 51, 34, CLOVER),
        ],
        18,
        axis=Y,
    )
    for s in (-1, 1):
        n = Vector((s * 0.28, 0.96, 0.02)).normalized()
        m.loft(
            "snout",
            OXIDE,
            [(s * 27, 396, 98, 17, 21, BLUSH), (s * 29, 405, 97, 13, 20, OXIDE), (s * 31, 407, 97, 9, 13, INK)],
            10,
            axis=n,
        )
        m.cord("snout", PEACH, [(s * 52, 382, 136, 2), (s * 32, 391, 143, 5), (s * 16, 392, 143, 3)], 5, side=Y)
    m.region = ""


def goggles(m):
    g = "goggles"
    m.cord(g, BOOT, [(-61, 250, 254, 21), (0, 275, 271, 23), (61, 250, 254, 21)], 9, side=Z)
    m.cord(g, BRASS, [(-42, 275, 256, 11), (0, 292, 270, 10), (42, 275, 256, 11)], 7, side=Z)
    for s in [-1, 1]:
        m.loft(g, COPPER, [(s * 15, 289, 267, 8, 8), (s * 18, 296, 275, 6, 6)], 4, axis=Y)
        m.plate(
            g,
            HIDE,
            [(s * x, y, z) for x, y, z in [(180, 167, 192), (175, 165, 263), (239, 133, 260), (262, 120, 199)]],
            34,
        )
        m.ovoid(g, BRASS, (s * 238, 148, 228), (22, 22, 22), 10, 3, axis=Y)
        n = Vector((s * 0.29, 0.952, 0.085)).normalized()
        centre = Vector((s * 110, 245, 234))

        def cap(t, r, c, o=centre, a=n):
            return (*(o + t * a), r, r, c)

        m.loft(
            g,
            BRASS,
            [
                cap(-65, 107, INK),
                cap(-32, 115, BOOT),
                cap(-17, 113, COPPER),
                cap(-5, 107, BRASS),
                cap(3, 109, GLINT),
                cap(13, 106, COPPER),
                cap(28, 102, OXIDE),
                cap(34, 105, BRASS),
                cap(42, 100, "f1bd68"),
                cap(46, 90, BRASS),
                cap(44, 82, INK),
                cap(38, 75, BOOT),
            ],
            18,
            axis=n,
        )
        m.loft(
            g, "352229", [cap(39, 79, "442425"), cap(47, 74, INK), cap(52, 56, "55362a"), cap(54, 26, INK)], 16, axis=n
        )
        # The iris and its upper reflected strip move together behind the glass.
        m.region = "eye"
        iris = centre + n * 55 + Vector((-s * 11, 0, -2))
        m.loft(
            g,
            "ffbc47",
            [
                (*iris, 58, 64, "573622"),
                (*(iris + 4 * n), 54, 57, "b46d32"),
                (*(iris + 6 * n), 48, 53, "d18e41"),
                (*(iris + 8 * n), 44, 48, "241a25"),
                (*(iris + 10 * n), 29, 30, "211e24"),
            ],
            14,
            axis=n,
        )
        m.ovoid(g, "fff3bf", iris + n * 16 + Vector((23, 0, 30)), (10, 9, 6), 8, 3, axis=n)
        m.plate(
            g,
            "f9c67b",
            [
                iris + n * 13 + Vector((x, -s * 0.28 * x, z))
                for x, z in [(41, 15), (26, 25), (6, 6), (-1, -16), (25, 1)]
            ],
            5,
            normal=n,
        )
        m.ovoid(g, GLINT, iris + n * 13 + Vector((-14, 1, -22)), (5, 5, 5), 6, 2, axis=n)
        m.region = ""
        m.cord(g, "eeeecc", [(s * 69, 309, 298, 3), (s * 90, 308, 305, 6), (s * 133, 294, 303, 4)], 6, side=Y)
        # Chipped enamel at the top, three brass retaining studs.
        for x, y, z in [(171, 276, 310), (50, 315, 270), (198, 260, 212)]:
            m.ovoid(g, COPPER, (s * x, y, z), (7, 7, 7), 6, 2)
        m.region = "brow"
        m.cord(
            g,
            OXIDE,
            [
                (s * 25, 276, 292, 8),
                (s * 82, 275, 311 + s * 11, 18),
                (s * 161, 241, 334 + s * 8, 16),
                (s * 205, 192, 307, 6),
            ],
            7,
            side=Z,
        )
        m.region = ""


def bib(m):
    lo, hi = "spine_01", "spine_02"
    m.loft(
        lo,
        HIDE,
        [
            (0, -37, -393, 112, 110, BOOT, "pelvis"),
            (0, -13, -358, 209, 152, OXIDE, "pelvis"),
            (0, -4, -309, 238, 175, BROWN, blend("pelvis", lo, 0.31)),
            (0, 2, -275, 226, 178, OXIDE, blend("pelvis", lo, 0.76)),
            (0, -1, -245, 225, 171, LINEN),
            (0, -5, -226, 225, 160, OCHRE),
            (0, -9, -193, 215, 168, LINEN, blend(lo, hi, 0.32)),
            (0, -10, -147, 210, 167, CREAM, blend(lo, hi, 0.68)),
            (0, 0, -116, 245, 165, LINEN, hi),
            (0, 5, -88, 233, 156, CREAM, hi),
            (0, 4, -54, 177, 142, OCHRE, hi),
            (0, 9, -29, 132, 135, LINEN, hi),
            (0, 15, 15, 102, 109, CREAM, "neck"),
        ],
        18,
    )
    # High collar and folded cloth behind the straps.
    m.loft(
        hi,
        OCHRE,
        [
            (0, 4, -73, 175, 149, FUR),
            (0, 17, -57, 203, 165, LINEN),
            (0, 12, -34, 210, 170, CREAM),
            (0, 18, -17, 188, 164, LINEN),
            (0, 12, -12, 164, 134, OCHRE),
        ],
        14,
    )
    for s in [-1, 1]:

        def flap(b, c, rows, d=14, s=s):
            m.plate(b, c, [(s * x, y, z) for x, y, z in rows], d)

        flap(
            hi,
            CREAM,
            [(6, 184, -65), (74, 202, -47), (156, 147, -24), (138, 149, -75), (114, 174, -110), (85, 192, -95)],
            22,
        )
        flap(hi, LINEN, [(79, 202, -45), (129, 163, -44), (130, 153, -65), (115, 171, -93)], 16)
    m.loft(
        lo,
        BROWN,
        [
            (0, -3, -302, 232, 183, BOOT),
            (0, 0, -285, 246, 190, SEAM),
            (0, 2, -267, 241, 187, OXIDE),
            (0, 1, -250, 234, 182, HIDE),
            (0, 0, -242, 230, 178, SEAM),
        ],
        16,
    )
    m.plate(
        lo,
        OXIDE,
        [
            (x, y, z)
            for x, y, z in [
                (-173, 133, -263),
                (-159, 153, -153),
                (-131, 174, -99),
                (-43, 185, -120),
                (56, 187, -113),
                (154, 155, -105),
                (170, 131, -257),
                (67, 192, -290),
                (-63, 188, -285),
            ]
        ],
        28,
    )
    m.plate(
        lo,
        BROWN,
        [
            (-147, 172, -205),
            (-130, 189, -131),
            (-13, 204, -149),
            (131, 183, -133),
            (148, 171, -204),
            (83, 198, -257),
            (44, 207, -271),
            (-71, 199, -268),
        ],
        12,
    )
    m.cord(lo, SEAM, [(-139, 180, -141, 5), (-39, 203, -164, 6), (47, 202, -161, 5), (139, 181, -143, 5)], 6, side=Z)
    m.plate(lo, HIDE, [(-65, 219, -176), (71, 217, -174), (66, 217, -230), (7, 222, -259), (-58, 219, -237)], 12)
    m.plate(lo, SIENNA, [(-44, 226, -182), (42, 226, -182), (47, 227, -199), (3, 230, -213), (-42, 230, -200)], 6)
    m.ovoid(lo, GLINT, (3, 236, -202), (9, 9, 7), 8, 2, axis=Y)
    for s in (-1, 1):

        def belt(x, y, z, w, s=s):
            return (s * x, y, z, 25, w)

        m.loft(
            hi,
            BROWN,
            [
                belt(115, 169, -155, 12),
                belt(107, 189, -98, 14),
                belt(135, 161, -51, 16),
                belt(152, 89, -25, 17),
                belt(158, 2, -23, 20),
                belt(151, -91, -35, 20),
                belt(135, -144, -91, 17),
                belt(116, -162, -179, 14),
                belt(162, -145, -257, 15),
            ],
            8,
            axis=None,
        )
        m.plate(
            hi,
            BRASS,
            [(s * x, y, z) for x, y, z in [(89, 197, -84), (128, 190, -79), (138, 191, -137), (91, 200, -139)]],
            15,
        )
        m.plate(
            hi,
            OXIDE,
            [(s * x, y, z) for x, y, z in [(96, 205, -94), (120, 204, -89), (129, 207, -126), (101, 208, -130)]],
            10,
        )
        m.ovoid(hi, GLINT, (s * 111, 215, -126), (10, 10, 6), 7, 3, axis=Y)
        m.ovoid(lo, BRASS, (s * 129, -167, -144), (10, 12, 12), 8, 3)
    m.loft(
        hi,
        HIDE,
        [
            (0, -166, -151, 144, 17, OXIDE),
            (0, -171, -144, 147, 15, SEAM),
            (0, -171, -116, 147, 17, BROWN),
            (0, -170, -108, 149, 16, SEAM),
        ],
        10,
    )
    m.loft(
        lo,
        BOOT,
        [
            (0, -187, -304, 58, 13, OXIDE),
            (0, -193, -290, 89, 17, BROWN),
            (0, -190, -252, 89, 19, SEAM),
            (0, -184, -244, 87, 12, OXIDE),
        ],
        8,
    )
    for s in (-1, 1):
        m.ovoid(lo, BRASS, (s * 48, -209, -274), (10, 7, 10), 7, 3)


def paws(m, s, side):
    palm, curl = "hand." + side, "curl." + side
    m.loft(
        palm,
        "3e3032",
        [
            (s * 322, 352, -33, 68, 61, BOOT, blend("lower_arm." + side, palm, 0.42)),
            (s * 318, 375, 9, 83, 76, FUR),
            (s * 324, 390, 44, 93, 80, BOOT),
            (s * 324, 392, 79, 98, 80, FELT),
            (s * 317, 392, 103, 88, 67, BLUSH),
            (s * 314, 390, 112, 60, 54, CLOVER),
        ],
        12,
    )
    for k in [-1, 0, 1]:
        x = s * (320 + 55 * k)
        tip = 137 - 14 * abs(k)
        m.loft(
            curl,
            CLOVER,
            [
                (x, 356, 78, 27, 30, BLUSH, blend(palm, curl, 0.35)),
                (x, 385, tip - 18, 35, 35, CLOVER),
                (x, 421, tip, 32, 36, PEACH),
                (x, 448, tip - 2, 30, 32, CLOVER),
                (x, 461, tip - 12, 24, 21, BLUSH),
            ],
            8,
            axis=None,
        )
    m.loft(
        palm,
        CLOVER,
        [
            (s * 268, 352, 57, 38, 42, BLUSH),
            (s * 249, 379, 67, 36, 39, CLOVER),
            (s * 233, 414, 61, 29, 35, PEACH),
            (s * 235, 432, 53, 20, 27, BLUSH),
        ],
        9,
        axis=None,
        side=Z,
    )
    m.loft(
        palm,
        LINEN,
        [
            (s * 235, 425, 58, 20, 21, OCHRE),
            (s * 223, 445, 52, 17, 18, LINEN),
            (s * 216, 460, 36, 11, 11, CREAM),
            (s * 216, 467, 16, 2, 2, LINEN),
        ],
        6,
        axis=None,
        side=X,
    )


def accessories(arm):
    for s, side in [(-1, "L"), (1, "R")]:
        claws = Suit()
        for k in (-1, 0, 1):
            x = s * (320 + 55 * k)
            h = 132 - 14 * abs(k)
            tip = x + s * k * 13
            claws.loft(
                "curl." + side,
                LINEN,
                [
                    (x, 439, h, 20, 18, HIDE),
                    (x, 457, h + 1, 23, 24, OCHRE),
                    (x, 481, h - 3, 21, 21, CREAM),
                    (x + s * k * 5, 499, h - 15, 17, 18, LINEN),
                    (tip, 516, h - 43, 11, 12, CREAM),
                    (tip, 520, h - 67, 5, 5, LINEN),
                ],
                6,
                axis=None,
                tips=[((x, 418, h), HIDE), ((tip, 525, h - 88), OCHRE)],
            )
        claws.build(arm, "Claws." + side)


def expressions(m, obj):
    def blink(p, r, s):
        p.z = 234 + (p.z - 234) * 0.03
        p.y -= 7

    def wince(p, r, s):
        if r == "brow":
            p.z -= 15
        else:
            p.z = 234 + (p.z - 234) * 0.46 + (abs(p.x) - 110) * 0.22

    def cheer(p, r, s):
        if r == "eye":
            p.z = 240 + (p.z - 232) * 0.45 + 18 * (1 - min(1, (abs(p.x) - 111) ** 2 / 3000))
        elif r == "mouth":
            p.z += 0.31 * abs(p.x) - 12
            p.x *= 1.13
        elif r == "palate":
            p.z -= max(0, 65 - p.z) * 0.67
        else:
            p.z += 10 if r == "nose" else -12

    def grit(p, r, s):
        if r == "brow":
            p.z += 0.18 * (abs(p.x) - 147) - 9
            p.y += 17
        elif r == "eye":
            p.z = 232 + (p.z - 232) * 0.70 + 0.28 * (abs(p.x) - 115)
        else:
            p.z += 9 - 0.25 * abs(p.x)
            p.y += 9

    def shout(p, r, s):
        if r == "eye":
            p.x = s * 116 + (p.x - s * 116) * 0.65
        elif r == "nose":
            p.z += max(0, p.y - 242) * 0.10
        elif r == "palate":
            p.z -= (68 - p.z) * 1.52
            p.y += 3
        else:
            p.z -= min(1, max(0, (p.y - 130) / 170)) * 47
            p.y -= 6

    def sniff(p, r, s):
        if r == "nose":
            t = max(0, p.y - 260)
            p.z += t * 0.18
            p.x += t * 0.05
        else:
            p.x += s * 7
            p.z += 18

    m.pose(obj, "blink", ["eye"], blink)
    m.pose(obj, "wince_squint", ["eye", "brow"], wince)
    m.pose(obj, "cheer_grin", ["jaw", "mouth", "nose", "palate", "eye"], cheer)
    m.pose(obj, "brace_grimace", ["mouth", "jaw", "eye", "brow"], grit)
    m.pose(obj, "shout_open", ["mouth", "jaw", "palate", "nose", "eye"], shout)
    m.pose(obj, "species_quirk", ["nose", "ear"], sniff)


def sculpt(m):
    head(m)
    bib(m)
    legs(m, (OXIDE, BROWN, SIENNA))
    for s, side in [(-1, "L"), (1, "R")]:
        sleeve(m, s, side, (OCHRE, LINEN, CREAM))
        m.plate(
            "upper_arm." + side,
            HIDE,
            [
                (s * x, y, z)
                for x, y, z in [
                    (340, 7, -109),
                    (354, 48, -74),
                    (366, 76, -56),
                    (387, 119, -77),
                    (393, 141, -123),
                    (382, 133, -160),
                    (366, 87, -181),
                    (353, 41, -162),
                ]
            ],
            16,
            normal=Vector((s, 0, 0)),
        )
        for x, y, z in [(363, 55, -106), (388, 119, -124)]:
            m.ovoid("upper_arm." + side, BRASS, (s * x, y, z), (9, 9, 9), 5, 2)
        paws(m, s, side)
