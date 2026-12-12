"""Sable, Spillway shift mechanic."""

import math

import common
from mathutils import Vector
from surface import (
    BOOT,
    BRASS,
    COPPER,
    CUFF,
    GLINT,
    HIDE,
    INK,
    SEA,
    SEAM,
    TEAL,
    Suit,
    X,
    Y,
    Z,
    blend,
)

FOX, SUN, RUST, DUSK = "cd6531", "f2994c", "a44824", "722f21"
CREAM, WHITE, SHADE = "ffe7b1", "fff3d6", "d49d71"
GLASS, CYAN, SKY = "154959", "50d6c9", "e0ffeb"


def head(m):
    def blaze(p, paint, j, a, b):
        # The nose bridge and cheek bones grow from the skull.
        h = [24, 42, 76, 138, 82, 27, 7, 0, 0, 0, 0, 0][j]
        p.y += h * max(0, b) ** 13
        if b > 0 and j < 5:
            p.z += max(abs(a) - 0.15, 0) ** 2 * [14, 23, 30, 43, 32][j]
        if b > 0 and j in (4, 5) and abs(a) > 0.53:
            paint = CREAM if j == 4 else SUN
        if b > 0 and j in (5, 6):
            p.y -= 15 * (1 - abs(abs(a) - 0.4))
            paint = SUN if abs(a) < 0.35 else RUST
        if b < -0.25 and j < 6 and j > 3:
            paint = RUST
        return p, paint

    m.loft(
        "head",
        FOX,
        [
            (0, 91, 6, 67, 97, SHADE, blend("head", "neck", 0.24)),
            (0, 49, 25, 142, 146, CREAM),
            (0, 32, 52, 195, 172, CREAM),
            (0, 24, 98, 254, 180, WHITE),
            (0, 18, 137, 264, 181, CREAM),
            (0, 11, 164, 253, 201, FOX),
            (0, 6, 213, 244, 218, FOX),
            (0, -1, 252, 235, 211, FOX),
            (0, -7, 298, 216, 195, SUN),
            (0, -17, 344, 172, 154, FOX),
            (0, -17, 370, 108, 104, FOX),
            (0, -17, 384, 46, 51, SUN),
        ],
        32,
        form=blaze,
    )
    # The lower jaw moves independently beneath the black line of the mouth.
    m.region = "jaw"
    m.loft(
        "jaw",
        CREAM,
        [
            (0, 220, 24, 33, 51, SHADE),
            (0, 222, 29, 66, 77),
            (0, 242, 44, 88, 81, WHITE),
            (0, 239, 62, 108, 89, WHITE),
            (0, 217, 70, 109, 102, CREAM),
        ],
        16,
    )
    m.region = "palate"
    m.loft(
        "jaw",
        INK,
        [
            (0, 298, 54, 30, 18, "5f2930"),
            (0, 304, 56, 61, 21, "91433c"),
            (0, 301, 59, 81, 25, "4d2126"),
            (0, 302, 64, 87, 27, INK),
            (0, 301, 69, 78, 26, INK),
        ],
        10,
    )
    m.region = "nose"
    m.loft(
        "snout",
        INK,
        [(0, 348, 76, 7, 9), (0, 358, 93, 37, 23), (0, 349, 116, 51, 27), (0, 347, 129, 35, 18, "433033")],
        12,
    )
    m.ovoid("snout", "b88468", (14, 375, 118), (13, 3, 3), 7, 3)
    m.region = ""
    for s, side in [(-1, "L"), (1, "R")]:
        ear = "ear." + side
        masks = ((220, 22, 116, 318, 10, 117), (169, 75, 84, 276, 107, 71), (172, 19, 133, 273, 125, 136))
        for i, (x, y, z, ex, ey, ez) in enumerate(masks):
            m.loft(
                "head",
                CREAM,
                [
                    (s * (x - 27), y, z, 55, 53, SHADE),
                    (s * x, y, z, 77, 53, CREAM),
                    (s * (0.5 * (x + ex)), 0.5 * (y + ey), 0.5 * (z + ez), 54, 25, WHITE),
                    (s * ex, ey, ez, 2, 2, CREAM),
                ],
                8,
                axis=X * s,
                side=Y,
            )
        m.region = "mouth"
        m.cord(
            "jaw",
            INK,
            [
                (s * 0, 332, 62, 4),
                (s * 48, 317, 57, 5),
                (s * 82, 285, 61, 5),
                (s * 110, 250, 70, 7),
                (s * 128, 222, 88, 2),
            ],
            6,
            side=Z,
        )
        m.region = "nose"
        m.loft(
            "snout",
            CREAM,
            [
                (s * 48, 240, 87, 46, 32, SHADE),
                (s * 53, 278, 84, 54, 34, CREAM),
                (s * 41, 319, 84, 43, 28, WHITE),
                (s * 26, 341, 90, 27, 16, WHITE),
            ],
            9,
            axis=Y,
        )
        for x, y, z in [(64, 336, 93), (78, 319, 83), (56, 342, 82)]:
            m.ovoid("snout", "9a633f", (s * x, y, z), (5, 4, 4), 4, 2)
        m.region = ""
        # A folded pinna, with a broad russet back and a recessed lining.
        m.region = "ear"
        m.loft(
            ear,
            FOX,
            [
                (s * 158, -9, 284, 91, 83, DUSK, blend(ear, "head", 0.44)),
                (s * 181, -10, 344, 94, 78, RUST, blend(ear, "head", 0.18)),
                (s * 198, -21, 410, 79, 57, FOX),
                (s * 224, -23, 484, 67, 44, "733722"),
                (s * 246, -24, 548, 46, 32, INK),
                (s * 274, -27, 596, 11, 9, BOOT),
            ],
            10,
        )
        m.plate(
            ear,
            "542622",
            [
                (s * x, y, z)
                for x, y, z in [
                    (120, 51, 337),
                    (128, 48, 407),
                    (262, 0, 579),
                    (267, 7, 486),
                    (250, 42, 382),
                    (213, 64, 322),
                ]
            ],
            24,
        )
        m.plate(
            ear,
            CREAM,
            [
                (s * x, y, z)
                for x, y, z in [
                    (142, 78, 352),
                    (157, 65, 415),
                    (252, 26, 549),
                    (247, 43, 475),
                    (220, 68, 435),
                    (247, 49, 441),
                    (227, 70, 380),
                    (188, 85, 356),
                ]
            ],
            24,
        )
        m.plate(
            ear,
            SHADE,
            [
                (s * x, y, z)
                for x, y, z in [(159, 89, 368), (191, 79, 432), (222, 68, 468), (210, 76, 421), (193, 87, 387)]
            ],
            13,
        )
        m.plate(
            ear,
            WHITE,
            [
                (s * x, y, z)
                for x, y, z in [(175, 85, 344), (202, 97, 412), (202, 99, 388), (233, 82, 411), (206, 95, 352)]
            ],
            18,
        )

        # Almond eyes sit under a russet brow. The lid, iris and reflections blink together.
        m.region = "eye"

        def face(x, y, z, s=s):
            return (s * x, y - 9, (z - 187) * 1.18 + 191)

        for col, verts, depth in [
            (
                INK,
                [
                    (38, 231, 177),
                    (62, 227, 205),
                    (100, 219, 223),
                    (162, 187, 227),
                    (181, 164, 233),
                    (162, 193, 196),
                    (135, 207, 167),
                    (95, 227, 159),
                    (61, 236, 164),
                ],
                12,
            ),
            (
                WHITE,
                [
                    (50, 242, 179),
                    (84, 237, 199),
                    (112, 226, 211),
                    (152, 204, 217),
                    (133, 218, 186),
                    (103, 234, 170),
                    (72, 244, 171),
                ],
                9,
            ),
        ]:
            m.plate("head", col, [face(*v) for v in verts], depth)
        n = Vector((s * 0.42, 0.9, 0.02)).normalized()
        for pos, radii, col in [
            ((102, 236, 192), (32, 32, 9), INK),
            ((102, 242, 192), (26, 26, 8), "ba6326"),
            ((101, 246, 196), (17, 21, 7), "261521"),
            ((92 if s == 1 else 109, 252, 203), (7, 7, 3), WHITE),
            ((108, 250, 178), (5, 3, 2), "ffca4a"),
        ]:
            m.ovoid("head", col, face(*pos), radii, 10, 4, axis=n)
        m.region = "brow"
        m.plate(
            "head",
            DUSK,
            [
                face(*v)
                for v in [
                    (20, 227, 226),
                    (78, 216, 237),
                    (163, 171, 260),
                    (192, 129, 255),
                    (176, 166, 210),
                    (97, 219, 219),
                    (53, 234, 198),
                ]
            ],
            18,
        )
        m.plate(
            "head",
            INK,
            [
                face(*v)
                for v in [
                    (35, 243, 213),
                    (92, 230, 233),
                    (169, 191, 242),
                    (189, 171, 235),
                    (137, 214, 222),
                    (77, 238, 208),
                    (47, 241, 196),
                ]
            ],
            10,
        )
        m.region = ""
        m.plate(
            "head",
            SUN,
            [
                face(*v)
                for v in [
                    (148, 190, 173),
                    (224, 114, 174),
                    (273, 53, 127),
                    (232, 115, 138),
                    (241, 97, 113),
                    (193, 155, 132),
                ]
            ],
            19,
        )
        m.plate(
            "head",
            WHITE,
            [
                face(*v)
                for v in [
                    (129, 215, 152),
                    (157, 198, 156),
                    (215, 156, 116),
                    (191, 177, 129),
                    (212, 164, 96),
                    (163, 197, 116),
                ]
            ],
            12,
        )
    goggles(m)


def goggles(m):
    m.loft(
        "goggles",
        HIDE,
        [
            (0, -12, 257, 233, 223, INK),
            (0, -12, 268, 239, 226, HIDE),
            (0, -14, 303, 225, 212, HIDE),
            (0, -14, 312, 217, 199, SEAM),
        ],
        22,
    )
    m.cord("goggles", BOOT, [(-63, 228, 312, 16), (0, 249, 329, 14), (63, 228, 312, 16)], 7, side=Z)
    for s in [-1, 1]:
        n = Vector((s * 0.39, 0.87, 0.34)).normalized()
        tangent = Vector((1, -s * 0.42, -s * 0.12)).normalized()
        centre = Vector((s * 103, 193, 310))
        m.loft(
            "goggles",
            BOOT,
            [
                (*(centre + n * t), a, b, col)
                for t, a, b, col in [
                    (-56, 105, 72, INK),
                    (-23, 103, 76, BOOT),
                    (-12, 110, 74, HIDE),
                    (0, 104, 70, INK),
                    (3, 96, 67, BRASS),
                    (14, 94, 64, GLINT),
                    (20, 84, 55, COPPER),
                    (17, 75, 45, INK),
                    (19, 69, 39, GLASS),
                    (27, 60, 34, "348986"),
                    (31, 42, 27, CYAN),
                ]
            ],
            12,
            axis=n,
            side=tangent,
        )
        for u in [-25, -4]:
            c = centre + n * 33 + tangent * u
            m.cord("goggles", SKY, [(*(c - tangent * 14 - Z * 19), 3), (*(c + Z * 19 + tangent * 14), 5)], 6, side=Y)
        m.ovoid("goggles", BRASS, (s * 222, 74, 273), (18, 25, 26), 8, 3)
    m.plate(
        "goggles",
        BRASS,
        [(-35, -235, 272), (-35, -235, 290), (-21, -230, 306), (35, -233, 301), (34, -236, 268), (-21, -235, 266)],
        11,
        normal=-Y,
    )
    m.loft("crest", RUST, [(-50, -8, 338, 61, 46), (1, 8, 370, 63, 34, FOX), (66, 17, 412, 6, 7, SUN)], 9)


def jacket(m):
    low, high = "spine_01", "spine_02"
    m.loft(
        low,
        SEA,
        [
            (0, 1, -355, 115, 88, BOOT, "pelvis"),
            (0, 12, -303, 179, 132, BOOT, blend("pelvis", low, 0.23)),
            (0, 4, -254, 177, 156, SEA, blend("pelvis", low, 0.68)),
            (0, -1, -223, 160, 157, SEA),
            (0, 1, -171, 178, 161, CUFF, blend(low, high, 0.37)),
            (0, -4, -127, 192, 158, SEA, blend(low, high, 0.72)),
            (0, -16, -70, 238, 164, CUFF, high),
            (0, -9, -22, 229, 150, TEAL, high),
            (0, -11, 23, 169, 136, SEA, blend(high, "neck", 0.2)),
            (0, -19, 45, 104, 124, SEA, blend(high, "neck", 0.47)),
        ],
        16,
    )
    # Waxed webbing, folded neck and the pale throat in the break of the jacket.
    m.loft(
        high,
        TEAL,
        [
            (0, -26, -67, 192, 145, SEA),
            (0, -66, -14, 207, 136, CUFF),
            (0, -67, 42, 228, 151, SEA),
            (0, -63, 60, 222, 152, TEAL),
            (0, -65, 65, 211, 143, SEA),
        ],
        16,
    )
    m.loft(
        high,
        CREAM,
        [
            (0, 139, -250, 60, 34, SHADE, low),
            (0, 148, -178, 78, 26, CREAM, blend(low, high, 0.52)),
            (0, 119, -69, 113, 52, WHITE),
            (0, 77, -12, 123, 73, CREAM, blend(high, "neck", 0.35)),
            (0, 82, 54, 127, 87, CREAM, blend("neck", "head", 0.39)),
        ],
        12,
    )
    m.loft(
        low,
        HIDE,
        [
            (0, 16, -284, 176, 157, INK),
            (0, 14, -279, 179, 161, HIDE),
            (0, 12, -234, 174, 163, SEAM),
            (0, 10, -230, 172, 155, INK),
        ],
        18,
    )
    m.plate(low, BRASS, [(-40, 188, -278), (40, 188, -278), (40, 188, -232), (-40, 188, -232)], 17)
    m.plate(low, BOOT, [(-24, 196, -271), (24, 196, -271), (24, 196, -242), (-24, 196, -242)], 7)
    m.plate(low, GLINT, [(18, 201, -260), (37, 201, -260), (37, 201, -253), (18, 201, -253)], 4)
    for s in (-1, 1):

        def tag(c, rows, d=10, bone=high, s=s):
            m.plate(bone, c, [(s * x, y, z) for x, y, z in rows], d)

        tag(HIDE, [(66, 188, -232), (90, 178, -247), (138, 149, -134), (165, 130, -27), (122, 147, -37)], 24)
        tag(SEA, [(76, 178, -230), (158, 121, -254), (189, 90, -84), (148, 137, -51), (108, 174, -159)], 32)
        tag(TEAL, [(93, 186, -238), (116, 182, -184), (163, 134, -96), (138, 162, -52), (126, 151, -114)], 16)
        tag(
            "15333b",
            [
                (64, 202, -214),
                (102, 190, -78),
                (161, 145, -26),
                (169, 151, -92),
                (136, 168, -105),
                (151, 156, -115),
                (99, 183, -189),
            ],
            13,
        )
        tag(
            "468895",
            [(65, 206, -197), (121, 189, -74), (157, 164, -63), (156, 167, -88), (119, 187, -107), (134, 183, -118)],
            14,
        )
        tag(
            TEAL,
            [(92, 186, -105), (151, 163, -74), (197, 128, -66), (204, 98, -16), (135, 126, -23), (84, 164, -67)],
            14,
        )
        tag("3a2c26", [(147, 157, -145), (164, 142, -145), (188, 123, -112), (168, 137, -116)], 16)
        tag(
            WHITE,
            [
                (11, 171, 21),
                (93, 183, 5),
                (109, 179, -56),
                (77, 194, -47),
                (62, 193, -91),
                (44, 196, -84),
                (15, 190, -129),
                (-3, 184, -79),
            ],
            19,
        )
        tag(SHADE, [(10, 192, -78), (30, 195, -59), (33, 198, -15), (57, 192, -35), (40, 198, -83), (20, 195, -90)], 6)
        for x, y, z in [(142, 178, -84), (180, 146, -44), (95, 194, -153)]:
            m.ovoid(high, BRASS, (s * x, y, z), (10, 10, 6), 7, 3, axis=Y)
        # Over-shoulder strap runs into the crossed braces.
        m.loft(
            high,
            HIDE,
            [
                (s * 131, -102, -274, 24, 19, BOOT, low),
                (s * 99, -135, -209, 22, 22, SEAM, blend(low, high, 0.35)),
                (s * 79, -162, -133, 19, 16, HIDE),
                (s * 114, -159, -66, 23, 23, HIDE),
                (s * 122, -139, 11, 22, 16, SEAM),
            ],
            8,
        )
        m.plate(
            high,
            BRASS,
            [(s * x, y, z) for x, y, z in [(63, -180, -161), (91, -168, -171), (104, -169, -135), (78, -183, -128)]],
            11,
            normal=-Y,
        )
        m.plate(
            high,
            HIDE,
            [(s * x, y, z) for x, y, z in [(68, -185, -160), (87, -179, -163), (97, -177, -142), (81, -185, -138)]],
            9,
            normal=-Y,
        )


def legs(m):
    for s in (-1, 1):

        def leg(c, rows, s=s):
            m.loft("pelvis", c, [(s * x, y, z, a, b, paint) for x, y, z, a, b, paint in rows], 10, axis=None)

        leg(
            SEA,
            [
                (90, -61, -338, 83, 106, BOOT),
                (138, 42, -316, 112, 110, SEA),
                (156, 100, -302, 113, 110, CUFF),
                (181, 164, -295, 113, 102, SEA),
                (190, 226, -319, 105, 91, CUFF),
                (193, 258, -371, 87, 80, SEA),
                (201, 327, -411, 74, 67, BOOT),
            ],
        )
        m.loft(
            "pelvis",
            BOOT,
            [
                (s * 184, 216, -336, 89, 52, INK),
                (s * 182, 229, -323, 95, 64, HIDE),
                (s * 181, 237, -298, 96, 65, SEAM),
                (s * 181, 232, -258, 91, 65, HIDE),
                (s * 179, 211, -230, 77, 55, SEAM),
                (s * 179, 200, -212, 57, 40, BOOT),
            ],
            10,
        )
        m.plate(
            "pelvis",
            SEA,
            [
                (s * x, y, z)
                for x, y, z in [
                    (109, 293, -316),
                    (127, 292, -261),
                    (185, 299, -239),
                    (248, 284, -258),
                    (261, 274, -307),
                    (176, 302, -321),
                ]
            ],
            16,
        )
        m.plate(
            "pelvis",
            TEAL,
            [(s * x, y, z) for x, y, z in [(141, 301, -270), (191, 305, -254), (235, 292, -266), (184, 307, -261)]],
            8,
        )
        boot = len(m.points)
        leg(
            BOOT,
            [
                (196, 286, -362, 95, 96, INK),
                (198, 310, -380, 104, 96, SEAM),
                (201, 320, -407, 96, 87, HIDE),
                (206, 386, -432, 88, 90, BOOT),
                (212, 409, -426, 94, 108, HIDE),
                (216, 448, -410, 96, 134, HIDE),
                (221, 488, -396, 94, 148, SEAM),
                (221, 514, -393, 90, 138, BOOT),
            ],
        )
        # Tread follows the foot, with an inset leather welt.
        m.loft(
            "pelvis",
            BOOT,
            [
                (s * 220, 502, -406, 105, 157, INK),
                (s * 220, 513, -404, 104, 158, SEAM),
                (s * 219, 522, -404, 105, 157, INK),
                (s * 220, 544, -404, 99, 152, BOOT),
                (s * 220, 550, -405, 89, 143, INK),
            ],
            12,
            axis=Y,
        )
        for i in range(5):
            z = -503 + i * 47
            r = 80 if i in [0, 4] else 93
            m.cord(
                "pelvis",
                "584942",
                [(s * 215 - r, 548, z, 7), (s * 215, 559, z + 11, 10), (s * 215 + r, 548, z, 7)],
                5,
                side=Z,
            )
        for k in range(2):
            y = 363 + k * 35
            m.cord("pelvis", SEAM, [(s * 144, y, -365, 6), (s * 204, y + 2, -340, 6), (s * 276, y, -374, 6)], 6, side=Y)
        # Bend at the ankle and turn each toe out from the knee.
        for p in m.points[boot:]:
            a = min(1, max(0, (p.y - 286) / 142))
            off = s * p.x - 211
            rise = p.z + 405
            p.x += s * a * (0.23 * rise - 0.14 * off + 10)
            p.y -= a * (0.37 * rise + 0.08 * off + 20)
            p.z += a * (12 - 0.23 * rise - 0.17 * off)


def sleeves(m):
    for s, side in [(-1, "L"), (1, "R")]:
        sh, arm, fore, hand, curl = [
            part + "." + side for part in ("shoulder", "upper_arm", "lower_arm", "hand", "curl")
        ]
        m.loft(
            sh,
            CUFF,
            [
                (s * 145, -23, -103, 74, 75, SEA, blend("spine_02", sh, 0.55)),
                (s * 210, -12, -88, 114, 106, TEAL, blend(sh, arm, 0.28)),
                (s * 259, 37, -83, 100, 96, CUFF, blend(sh, arm, 0.72)),
                (s * 277, 75, -90, 91, 93, SEA, arm),
                (s * 285, 92, -93, 103, 95, TEAL, arm),
                (s * 297, 130, -107, 79, 83, SEA, arm),
                (s * 311, 152, -121, 87, 90, CUFF, blend(arm, fore, 0.13)),
                (s * 337, 218, -131, 104, 98, CUFF, blend(arm, fore, 0.33)),
                (s * 343, 261, -114, 99, 91, SEA, blend(arm, fore, 0.68)),
                (s * 344, 298, -81, 86, 85, CUFF, blend(arm, fore, 0.84)),
                (s * 338, 322, -66, 86, 81, TEAL, fore),
                (s * 333, 338, -49, 73, 71, SEA, fore),
                (s * 326, 347, -28, 61, 62, CUFF, fore),
            ],
            10,
            axis=None,
            side=Vector((1, -s * 0.5, 0.1)),
        )
        m.loft(
            fore,
            HIDE,
            [
                (s * 339, 310, -71, 98, 87, INK),
                (s * 336, 329, -49, 107, 101, HIDE),
                (s * 329, 347, -32, 99, 85, SEAM),
                (s * 323, 362, -14, 94, 78, HIDE),
                (s * 320, 370, 1, 83, 72, BOOT, blend(fore, hand, 0.3)),
            ],
            10,
            axis=None,
        )
        m.ovoid(fore, BRASS, (s * 402, 387, -28), (14, 14, 10), 8, 3, axis=Y)
        m.loft(
            hand,
            HIDE,
            [
                (s * 316, 374, -19, 45, 45, BOOT, blend(fore, hand, 0.25)),
                (s * 319, 391, 12, 75, 68, HIDE),
                (s * 322, 389, 62, 80, 73, "815037"),
                (s * 322, 396, 98, 70, 62, HIDE),
                (s * 320, 399, 118, 52, 42, SEAM),
            ],
            10,
        )
        for k in range(3):
            z = 22 + k * 35
            m.loft(
                curl,
                HIDE,
                [
                    (s * 377, 413, z, 13, 15, BOOT, blend(hand, curl, 0.25)),
                    (s * 361, 448, z, 20, 24, SEAM),
                    (s * 313, 459, z, 20, 23, "90573a"),
                    (s * 272, 443, z + 7, 18, 22, HIDE),
                    (s * 260, 424, z + 10, 10, 12, BOOT),
                ],
                7,
                axis=None,
                side=Z,
            )
        m.loft(
            hand,
            HIDE,
            [
                (s * 274, 378, 40, 32, 25, HIDE),
                (s * 257, 397, 88, 29, 27, SEAM),
                (s * 258, 420, 109, 27, 26, "ac6b40"),
                (s * 283, 449, 103, 25, 21, SEAM),
                (s * 300, 452, 95, 12, 12, HIDE),
            ],
            8,
            axis=None,
            side=X,
        )


def accessories(arm):
    root, tip = "tail.01", "tail.02"
    base = Suit()
    base.loft(
        root,
        FOX,
        [
            (0, -103, -294, 40, 49, DUSK),
            (-60, -194, -302, 57, 68, RUST),
            (-165, -268, -307, 87, 86, FOX),
            (-263, -307, -289, 101, 112, RUST, blend(root, tip, 0.22)),
            (-337, -319, -253, 104, 114, FOX, blend(root, tip, 0.52)),
        ],
        12,
        axis=None,
        side=Y,
    )

    def close(m, name, ends):
        for at, p in zip((-1, 0), reversed(ends)):
            loop = m.faces.pop(at)
            ids = m.bones[loop[0]]
            cen = m.vertex(p, WHITE if p[2] > 0 else RUST, ids)
            m.faces.extend((loop[i - 1], loop[i], cen) for i in range(len(loop)))
        m.build(arm, name)

    close(base, "TailBase", ((-4, -78, -286), (-393, -327, -227)))

    def tuft(p, colour, j, a, b):
        if j in (4, 5, 6):
            p.z += 26 * math.cos(6 * math.atan2(a, b))
        return p, colour

    brush = Suit()
    brush.loft(
        tip,
        FOX,
        [
            (-282, -306, -282, 99, 106, RUST, blend(root, tip, 0.30)),
            (-348, -320, -254, 112, 116, FOX, blend(root, tip, 0.54)),
            (-413, -325, -209, 127, 139, RUST, blend(root, tip, 0.72)),
            (-478, -326, -142, 140, 153, FOX, blend(root, tip, 0.89)),
            (-524, -323, -56, 143, 146, SUN),
            (-532, -314, 28, 130, 128, FOX),
            (-511, -296, 92, 120, 118, CREAM),
            (-494, -293, 157, 97, 86, WHITE),
            (-496, -297, 218, 60, 46, WHITE),
            (-534, -317, 265, 19, 13, CREAM),
        ],
        12,
        axis=None,
        side=Y,
        form=tuft,
    )
    close(brush, "TailTip", ((-211, -288, -297), (-572, -328, 286)))
    key = common.Part("Tool")
    key.bevel, key.subsurf = 0, 0
    key.rod("bare_metal", (0.297, 0.399, -0.051), (0.367, 0.411, 0.247), 0.021, 8, r2=0.027)
    key.rod("class_accent", (0.32, 0.399, 0.04), (0.344, 0.406, 0.139), 0.031, 8)
    key.ring(
        "bare_metal",
        0.041,
        0.074,
        0.053,
        10,
        loc=(0.373, 0.412, 0.280),
        rot=(math.pi / 2, 0, 0),
        arc=(math.pi / 2 + 0.51, math.tau + math.pi / 2 - 0.51),
    )
    obj = key.to_object()
    # Enamel glint over the forged surface.
    tint = obj.data.color_attributes.new(name="Patina", type="BYTE_COLOR", domain="CORNER")
    for loop in obj.data.loops:
        z = obj.data.vertices[loop.vertex_index].co.z
        tint.data[loop.index].color = common.rgba("ac9587" if z < 0.155 else "e3d4bf" if z < 0.265 else "fff1d9")
    obj.data.color_attributes.active_color = tint
    obj.data.color_attributes.render_color_index = obj.data.color_attributes.active_color_index
    obj.vertex_groups.new(name="tool.R").add(list(range(len(obj.data.vertices))), 1, "REPLACE")
    obj.parent = arm
    obj.modifiers.new("Tool", "ARMATURE").object = arm


def expressions(m, obj):
    def blink(p, r, s):
        z = 185 + (abs(p.x) - 95) * 0.19
        p.z = z + (p.z - z) * 0.06
        p.y -= 1 if p.y > 230 else 0

    def wince(p, r, s):
        if r == "brow":
            p.z -= 12
            p.x -= s * 7
        else:
            p.z = 184 + (p.z - 184) * 0.38

    def cheer(p, r, s):
        if r == "jaw":
            p.z -= 8
        elif r == "palate":
            p.z -= (70 - p.z) * 0.48
        elif r == "mouth":
            p.z += (abs(p.x) / 100) ** 2 * 18 - 5
        else:
            p.z += 7

    def grit(p, r, s):
        if r == "mouth":
            p.z += 12 - abs(p.x) * 0.22
        else:
            p.y += 6
            p.z += 6

    def shout(p, r, s):
        if r == "palate":
            p.z -= (70 - p.z) * 2.6
            p.y += 5
        else:
            p.z -= max(0, min(1, (p.y - 105) / 195)) * 41
            p.y -= 7

    def perk(p, r, s):
        p.x += s * max(0, p.z - 335) * 0.128
        p.y += max(0, p.z - 335) * 0.10

    m.pose(obj, "blink", ["eye"], blink)
    m.pose(obj, "wince_squint", ["eye", "brow"], wince)
    m.pose(obj, "cheer_grin", ["jaw", "mouth", "nose", "palate"], cheer)
    m.pose(obj, "brace_grimace", ["mouth", "jaw"], grit)
    m.pose(obj, "shout_open", ["mouth", "jaw", "palate"], shout)
    m.pose(obj, "species_quirk", ["ear"], perk)


def sculpt(m):
    head(m)
    jacket(m)
    legs(m)
    sleeves(m)
