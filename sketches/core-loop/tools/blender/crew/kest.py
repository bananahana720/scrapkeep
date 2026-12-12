"""Kest. A kestrel in a heavy flight jacket, with a folded second row of coverts."""

import math

from mathutils import Vector
from outfit import legs, sleeve
from pilot_kest_poses import BEAK_TIP, FEATHER_TIP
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

BARK, CLOAK, FLECK = "674135", "a5663c", "d99755"
VANE, DOWN, WHITE = "ddaf72", "f2d59f", "fff2ce"
EMBER, RUST, SUN = "d45729", "8c3729", "ffb448"
SLATE, FROST, CLOUD = "284454", "70b6ba", "bde3d6"


def head(m):
    def mask(p, c, j, a, b):
        if b > 0:
            t = abs(a)
            p.y += max(0, b) ** 9 * [23, 29, 42, 37, 12, 5, 0, 0, 0, 0, 0, 0][j]
            if j < 5:
                c = INK if 0.49 < t < 0.72 else WHITE if t < 0.9 else VANE
                p.z -= 26 * abs(a) ** 4
        if j in [1, 2, 3, 4] and b < 0:
            p.z += 12 * (math.floor(a * 7) % 2)
        return p, c

    m.loft(
        "head",
        VANE,
        [
            (0, 20, -28, 96, 94, BARK, blend("neck", "head", 0.75)),
            (0, 23, -11, 164, 140, DOWN),
            (0, 26, 20, 213, 184, VANE),
            (0, 20, 66, 248, 216, DOWN),
            (0, 13, 121, 257, 222, WHITE),
            (0, 8, 172, 246, 223, VANE),
            (0, 8, 216, 242, 217, DOWN),
            (0, 2, 260, 230, 204, DOWN),
            (0, -1, 310, 215, 187, WHITE),
            (0, -15, 354, 179, 151, DOWN),
            (0, -16, 388, 111, 111, VANE),
            (0, -16, 403, 45, 67, FLECK),
        ],
        28,
        form=mask,
    )
    m.loft(
        "head",
        BARK,
        [
            (0, 0, 193, 248, 229, BARK),
            (0, 0, 201, 259, 238, SEAM),
            (0, 0, 212, 259, 238, HIDE),
            (0, -1, 251, 252, 234, BOOT),
            (0, -2, 258, 247, 223, SEAM),
        ],
        24,
    )
    for s in [-1, 1]:
        for x, y, h, w, d in [(117, 187, 166, 31, 153), (184, 136, 170, 29, 130), (213, 82, 166, 23, 99)]:
            m.loft(
                "head",
                WHITE,
                [
                    (s * x, y, h, w, 42, VANE),
                    (s * (x + 19), y + 8, h - 42, w + 9, 32, WHITE),
                    (s * (x + 33), y + 5, h - d * 0.67, w - 3, 25, DOWN),
                    (s * (x + 63), y - 10, h - d, 3, 3, VANE),
                ],
                7,
                side=Y,
                axis=None,
            )
        m.plate(
            "head",
            INK,
            [
                (s * x, y, z)
                for x, y, z in [
                    (95, 233, 171),
                    (150, 221, 166),
                    (157, 214, 125),
                    (151, 206, 62),
                    (182, 183, 21),
                    (143, 203, 33),
                    (119, 218, 75),
                ]
            ],
            16,
        )
        m.plate(
            "head",
            BARK,
            [
                (s * x, y, z)
                for x, y, z in [(214, 151, 171), (248, 119, 158), (246, 126, 113), (242, 121, 83), (222, 148, 123)]
            ],
            14,
        )
        m.plate(
            "head",
            WHITE,
            [
                (s * x, y, z)
                for x, y, z in [
                    (2, 194, 300),
                    (74, 198, 339),
                    (160, 141, 331),
                    (220, 104, 297),
                    (175, 179, 278),
                    (91, 218, 246),
                ]
            ],
            15,
        )
        for x, h in [(133, 362), (158, 335), (177, 321)]:
            m.plate(
                "head",
                FLECK,
                [(s * x, 121, h), (s * (x + 21), 109, h - 10), (s * (x + 25), 122, h - 28), (s * x, 145, h - 14)],
                8,
            )
    # Three swept feathers grow from a single rust-coloured quill.
    m.region = "crest"
    for k in range(3):
        y = 60 - k * 66
        dx = (k - 1) * 32
        end = 546 - k * 29
        m.loft(
            "crest",
            EMBER,
            [
                (0, y, 366, 33, 37, BARK),
                (dx * 0.25, y - 20, 407, 35, 45, RUST),
                (dx * 0.6, y - 55, 441, 36, 48, EMBER),
                (dx, y - 118, end - 46, 26, 42, SUN),
                (dx * 1.25, y - 165, end - 21, 17, 20, EMBER),
                (dx * 1.39, y - 202, end, 2, 2, RUST),
            ],
            8,
            axis=None,
        )
        m.cord(
            "crest",
            RUST,
            [(dx * 0.3, y + 12, 403, 8), (dx * 0.7, y - 33, 459 - k * 14, 8), (dx * 1.27, y - 174, end - 13, 3)],
            5,
            side=X,
        )
    m.region = ""
    lenses(m)
    bill(m)


def bill(m):
    m.region = "jaw"
    m.loft(
        "jaw",
        BOOT,
        [
            (0, 178, 62, 83, 44, BARK),
            (0, 233, 49, 76, 42, INK),
            (0, 273, 38, 63, 29, SLATE),
            (0, 311, 35, 42, 18, BOOT),
            (0, 338, 40, 8, 6, INK),
        ],
        10,
        axis=Y,
    )
    m.region = "palate"
    m.loft(
        "jaw",
        INK,
        [
            (0, 221, 60, 81, 23, INK),
            (0, 266, 64, 69, 22, "602835"),
            (0, 300, 57, 44, 20, "a54938"),
            (0, 316, 54, 24, 18, INK),
        ],
        10,
        axis=Y,
    )
    m.region = "beak"
    m.loft(
        "snout",
        BRASS,
        [
            (0, 197, 129, 106, 74, BARK, blend("head", "snout", 0.28)),
            (0, 240, 119, 105, 79, SUN),
            (0, 279, 112, 87, 71, "fbbc55"),
            (0, 302, 109, 73, 56, "ffe293"),
            (0, 311, 107, 72, 54, SLATE),
            (0, 332, 94, 50, 49, "747172"),
            (0, 351, 73, 29, 37, BOOT),
            (0, 357, 52, 13, 14, INK, blend("snout", "head", 0.7)),
            (0, 354, 39, 6, 5, INK, "head"),
        ],
        12,
        axis=Y,
        tips=[((0, 145, 127), CLOAK), (BEAK_TIP * 1000, INK)],
    )
    for s in (-1, 1):
        m.plate(
            "snout",
            CLOUD if s > 0 else SLATE,
            [
                (s * x, y, z)
                for x, y, z in [
                    (1, 308, 164),
                    (34, 318, 149),
                    (36, 338, 118),
                    (22, 350, 99),
                    (1.5, 363, 58),
                    (7, 355, 119),
                ]
            ],
            6,
        )
        m.cord("snout", BARK, [(s * 26, 316, 156, 3), (s * 36, 304, 161, 6), (s * 43, 298, 153, 5)], 6, side=Z)
        m.cord("snout", GLINT, [(s * 4, 342, 114, 3), (s * 6, 321, 144, 7), (s * 2, 290, 172, 4)], 6)
        m.plate(
            "head",
            INK,
            [(s * 32, 296, 60), (s * 86, 249, 60), (s * 111, 230, 72), (s * 90, 241, 43), (s * 56, 271, 43)],
            10,
        )
    m.region = ""


def lenses(m):
    g = "goggles"
    m.cord(g, HIDE, [(-111, 209, 253, 26), (0, 256, 236, 26), (111, 209, 253, 26)], 8, side=Z)
    m.cord(g, BRASS, [(-77, 260, 248, 10), (0, 282, 242, 13), (77, 260, 248, 10)], 8, side=Z)
    for s in [-1, 1]:
        n = Vector((s * 0.29, 0.957, 0.015)).normalized()
        lens = Vector((s * 114, 228, 223))
        m.loft(
            g,
            COPPER,
            [
                (*(lens + n * t), x, z, c)
                for t, x, z, c in [
                    (-48, 108, 102, INK),
                    (-26, 112, 112, BARK),
                    (-18, 116, 111, BRASS),
                    (-6, 118, 109, GLINT),
                    (1, 112, 105, COPPER),
                    (16, 106, 102, HIDE),
                    (23, 110, 104, BRASS),
                    (28, 109, 103, SUN),
                    (36, 100, 96, GLINT),
                    (34, 91, 85, BOOT),
                    (31, 79, 77, INK),
                ]
            ],
            14,
            axis=n,
        )
        m.loft(
            g,
            SLATE,
            [
                (*(lens + n * 32), 89, 81, "29202a"),
                (*(lens + n * 43), 82, 76, "273641"),
                (*(lens + n * 48), 61, 60, "393038"),
            ],
            14,
            axis=n,
        )
        m.ovoid(g, BRASS, (s * 229, 133, 217), (19, 25, 21), 8, 3)
        m.region = "eye"

        def art(x, y, z, s=s):
            return (s * x, y - (x - 122) * 0.28, z)

        m.plate(
            g,
            DOWN,
            [
                art(*p)
                for p in [
                    (55, 275, 253),
                    (98, 277, 231),
                    (153, 277, 260),
                    (209, 272, 271),
                    (195, 274, 222),
                    (161, 274, 179),
                    (125, 277, 166),
                    (83, 274, 195),
                ]
            ],
            9,
            normal=n,
        )
        iris = lens + n * 57 + Vector((-s * 8, 0, -8))
        m.loft(
            g,
            EMBER,
            [
                (*iris, 48, 51, RUST),
                (*(iris + n * 5), 46, 46, SUN),
                (*(iris + n * 8), 38, 39, "ffda71"),
                (*(iris + n * 9), 28, 37, INK),
                (*(iris + n * 11), 20, 30, BOOT),
            ],
            12,
            axis=n,
        )
        m.ovoid(g, WHITE, iris + n * 17 + Vector((12, 0, 7)), (10, 10, 5), 8, 3, axis=n)
        m.region = "brow"
        m.plate(
            g,
            "302329",
            [
                art(*p)
                for p in [
                    (44, 286, 250),
                    (166, 284, 295),
                    (205, 279, 254),
                    (149, 296, 237),
                    (87, 301, 216),
                    (66, 298, 220),
                ]
            ],
            14,
            normal=n,
        )
        m.cord(g, GLINT, [art(54, 291, 245) + (4,), art(102, 302, 264) + (7,), art(161, 293, 279) + (2,)], 5, side=Z)
        m.region = ""
        # The reflections sit on the glass in front of the pupil.
        for offset in (0, 12):
            m.cord(
                g,
                "f2e2bd" if offset == 0 else FLECK,
                [
                    art(164 + offset, 293, 189 + offset) + (3,),
                    art(170 + offset, 291, 198 + offset) + (4,),
                    art(175 + offset, 288, 207 + offset) + (2,),
                ],
                5,
                side=Y,
            )


def flight_jacket(m):
    a, b = "spine_01", "spine_02"
    m.loft(
        a,
        SEA,
        [
            (0, -22, -389, 123, 106, BOOT, "pelvis"),
            (0, -15, -353, 202, 142, SEA, "pelvis"),
            (0, -9, -302, 227, 164, CUFF, blend("pelvis", a, 0.28)),
            (0, -3, -269, 231, 177, SEA, blend("pelvis", a, 0.64)),
            (0, -3, -212, 212, 163, CUFF),
            (0, 1, -168, 218, 168, TEAL, blend(a, b, 0.37)),
            (0, -10, -105, 248, 175, SEA, blend(a, b, 0.76)),
            (0, -6, -67, 212, 174, CUFF, b),
            (0, -3, -33, 137, 122, SEA, b),
            (0, 0, 11, 115, 101, DOWN, "neck"),
        ],
        16,
    )
    m.loft(
        b,
        SEA,
        [
            (0, 23, -102, 167, 158, SEA),
            (0, 25, -88, 187, 169, CUFF),
            (0, 15, -60, 199, 187, TEAL),
            (0, 13, -41, 203, 180, SEA),
            (0, 11, -21, 186, 168, TEAL),
        ],
        14,
    )
    # Open feather ruff behind the wide harness.
    for s in (-1, 1):

        def flap(c, pts, d=12, s=s):
            m.plate(b, c, [(s * x, y, z) for x, y, z in pts], d)

        flap(SEA, [(33, 219, -123), (125, 183, -146), (186, 136, -18), (178, 175, -4), (61, 214, -23)], 23)
        flap(CUFF, [(102, 210, -103), (157, 193, -58), (171, 186, -27), (181, 179, -51), (136, 196, -112)], 16)
        for i in (0, 1, 2):
            x = 7 + i * 39
            flap(
                [WHITE, DOWN, VANE][i],
                [
                    (x, 217 - i * 4, 48),
                    (x + 60, 196, 50),
                    (x + 69, 205, -12),
                    (x + 5, 236 - i * 7, -108 + i * 21),
                    (x - 20, 218, -34),
                ],
                18,
            )
        m.loft(
            b,
            HIDE,
            [
                (s * x, y, z, 23, 13, c)
                for x, y, z, c in [
                    (142, 148, -244, BOOT),
                    (143, 169, -178, SEAM),
                    (167, 153, -120, HIDE),
                    (178, 118, -39, SEAM),
                    (174, 26, -16, HIDE),
                    (167, -70, -24, BARK),
                    (139, -122, -77, HIDE),
                    (111, -172, -159, SEAM),
                    (145, -148, -255, HIDE),
                ]
            ],
            7,
            axis=None,
        )
        flap(BRASS, [(142, 181, -137), (178, 166, -132), (182, 166, -182), (139, 188, -191)], 16)
        flap(HIDE, [(150, 189, -145), (172, 180, -141), (175, 181, -166), (150, 191, -169)], 17)
    m.loft(
        "pelvis",
        BOOT,
        [
            (0, 0, -315, 235, 170, INK),
            (0, -1, -307, 237, 185, HIDE),
            (0, 0, -273, 237, 186, SEAM),
            (0, 0, -266, 232, 174, BARK),
        ],
        16,
    )
    m.plate(a, BRASS, [(-53, 190, -271), (47, 190, -271), (42, 191, -323), (-41, 191, -323)], 12)
    m.plate(a, HIDE, [(-39, 201, -278), (36, 201, -278), (29, 201, -312), (-35, 201, -312)], 9)
    sash = [
        (-183, 120, -56),
        (-139, 183, -96),
        (-95, 202, -123),
        (0, 230, -166),
        (92, 210, -217),
        (174, 136, -247),
        (228, 45, -257),
        (219, -84, -233),
        (150, -157, -198),
        (34, -186, -154),
        (-96, -171, -102),
        (-168, -83, -37),
        (-178, 7, -19),
        (-183, 118, -56),
    ]
    m.loft(b, HIDE, [(*p, 35, 14) for p in sash], 6, axis=None, side=Z)
    for i in range(5):
        x = -94 + i * 47
        y = 233 - abs(x) * 0.20
        z = -165 - x * 0.50
        m.loft(
            b,
            CUFF,
            [
                (x + t * 0.47, y, z + t, 16, 16, c)
                for t, c in [
                    (-46, BOOT),
                    (-41, COPPER),
                    (-36, BRASS),
                    (-28, SEA),
                    (17, TEAL),
                    (24, GLINT),
                    (31, COPPER),
                    (38, BRASS),
                ]
            ],
            7,
            axis=None,
            side=Y,
        )
    m.loft(
        "pelvis",
        CLOAK,
        [
            (304, -84, -366, 72, 76, HIDE),
            (297, -76, -352, 89, 86, FLECK),
            (285, -66, -252, 85, 91, SEAM),
            (272, -58, -210, 88, 98, CLOAK),
            (261, -53, -186, 83, 97, HIDE),
            (251, -63, -177, 65, 74, FLECK),
        ],
        8,
    )
    m.plate(
        "pelvis",
        FLECK,
        [
            (323, 12, -202),
            (359, -33, -204),
            (356, -136, -214),
            (334, -173, -231),
            (369, -151, -287),
            (395, -51, -282),
            (353, 8, -261),
        ],
        22,
        normal=X,
    )
    m.plate("pelvis", BRASS, [(394, -98, -249), (399, -55, -248), (397, -55, -302), (388, -97, -303)], 16, normal=X)
    m.plate(
        "pelvis",
        BARK,
        [(403, -91, -258), (402, -69, -259), (405, -67, -280), (403, -89, -289), (402, -93, -274)],
        6,
        normal=X,
    )
    # A tail fan, folded underneath the bench.
    for k in range(-3, 4):
        m.loft(
            "tail.01",
            VANE,
            [
                (k * 17, -152, -284, 34, 16, BARK),
                (k * 35, -248, -315, 52, 24, FLECK),
                (k * 55, -354, -384, 51, 19, FLECK),
                (k * 62, -413 + abs(k) * 9, -409, 38, 16, BARK),
                (k * 71, -438 + abs(k) * 12, -416, 24, 10, DOWN),
                (k * 71, -484 + abs(k) * 23, -438 + abs(k) * 6, 4, 3, WHITE),
            ],
            6,
            axis=None,
        )


def grips(m, s, side):
    palm = "hand." + side
    m.loft(
        palm,
        BOOT,
        [
            (s * 323, 347, -34, 82, 77, INK, blend("lower_arm." + side, palm, 0.28)),
            (s * 326, 359, -13, 89, 78, SLATE),
            (s * 326, 386, 22, 81, 73, BOOT),
            (s * 323, 403, 53, 79, 77, SLATE),
            (s * 321, 399, 84, 74, 69, HIDE),
            (s * 320, 401, 91, 72, 63, SEAM),
        ],
        12,
    )
    m.loft(
        "curl." + side,
        VANE,
        [
            (s * 323, 396, 61, 72, 63, CLOAK, blend(palm, "curl." + side, 0.25)),
            (s * 326, 407, 77, 81, 76, FLECK),
            (s * 327, 411, 116, 78, 72, DOWN),
            (s * 325, 415, 152, 61, 61, WHITE),
            (s * 317, 416, 168, 38, 43, DOWN),
        ],
        10,
    )
    for k in (-1, 0, 1):
        x = s * (318 + 41 * k)
        m.cord(
            "curl." + side,
            CLOAK,
            [(x, 448, 129, 20, DOWN), (x, 470, 99, 21, VANE), (x, 478, 69, 13, CLOAK), (x, 473, 49, 3, BOOT)],
            6,
        )
    m.loft(
        "lower_arm." + side,
        BRASS,
        [(s * 394, 311, -71, 15, 15, COPPER), (s * 405, 314, -71, 13, 13, GLINT)],
        8,
        axis=X,
        side=Y,
    )
    m.cord(
        "upper_arm." + side, FLECK, [(s * 345, 34, -86, 9), (s * 368, 76, -75, 11), (s * 379, 113, -93, 9)], 6, side=Y
    )
    m.ovoid("upper_arm." + side, BRASS, (s * 370, 112, -68), (24, 20, 16), 7, 3, axis=Y)


def feather(f, bone, root, point, k):
    root, point = Vector(root), Vector(point)
    edge = point - root
    line = edge.normalized()
    side = Y if abs(line.y) < 0.92 else X
    pale = k % 2 == 1
    rows = []
    for t, r, c in [
        (0, 13, BOOT),
        (0.17, 31, CUFF),
        (0.34, 32, VANE if pale else FROST),
        (0.63, 24, DOWN if pale else TEAL),
        (0.75, 19, BARK if pale else SLATE),
        (0.95, 6, WHITE if pale else FROST),
    ]:
        p = root + edge * t
        p.z += t * (1 - t) * 42
        rows.append((*p, r, 4 + r * 0.3, c))
    f.loft(bone, SEA, rows, 6, axis=None, side=side, tips=[(root - line * 9, BOOT), (point, WHITE if pale else CLOUD)])


def accessories(arm):
    for s, side in [(-1, "L"), (1, "R")]:
        fan = Suit()
        for k, (x, y, z) in enumerate([FEATHER_TIP * 1000, (548, 456, 122), (522, 371, 77), (463, 316, 26)]):
            feather(fan, "hand." + side, (s * 341, 441 - k * 24, 63), (s * x, y, z), k)
        fan.build(arm, "WingFan." + side)
        wing = Suit()
        for k, (x, y, z) in enumerate([(514, 83, -40), (525, -26, -88), (482, -120, -136), (407, -161, -187)]):
            feather(wing, "upper_arm." + side, (s * 272, 117 - k * 36, -86), (s * x, y, z), k)
        wing.build(arm, "WingUpper." + side)


def expressions(m, obj):
    def blink(p, r, s):
        p.z = 215 + (p.z - 215) * 0.04 + (abs(p.x) - 115) * 0.19

    def squint(p, r, s):
        if r == "brow":
            p.z -= 14
        else:
            p.z = 214 + (p.z - 214) * 0.38 + (abs(p.x) - 125) * 0.15

    def grin(p, r, s):
        if r == "eye":
            p.z = 218 + (p.z - 218) * 0.22 + 18 * (1 - (abs(p.x) - 123) ** 2 / 4000)
        elif r == "brow":
            p.z += 18
        else:
            p.z -= max(0, p.y - 190) * 0.10

    def brace(p, r, s):
        if r == "brow":
            p.z += (abs(p.x) - 151) * 0.24
        else:
            p.z += min(1, max(0, (p.y - 180) / 120)) * 13

    def shout(p, r, s):
        if r == "palate":
            p.z -= max(0, 81 - p.z) * 0.88
        elif r == "jaw":
            p.z -= max(0, p.y - 185) * 0.30
            p.y -= 8
        else:
            p.z += max(0, p.y - 180) * 0.07

    def bristle(p, r, s):
        p.y += max(0, p.z - 388) * 0.56
        p.z += max(0, p.z - 388) * 0.18

    m.pose(obj, "blink", ["eye"], blink)
    m.pose(obj, "wince_squint", ["eye", "brow"], squint)
    m.pose(obj, "cheer_grin", ["jaw", "brow", "eye"], grin)
    m.pose(obj, "brace_grimace", ["jaw", "brow"], brace)
    m.pose(obj, "shout_open", ["jaw", "beak", "palate"], shout)
    m.pose(obj, "species_quirk", ["crest"], bristle)


def sculpt(m):
    head(m)
    flight_jacket(m)
    legs(m, (BARK, CLOAK, FLECK))
    for s, side in [(-1, "L"), (1, "R")]:
        sleeve(m, s, side, (RUST, "b54e32", "e77f49"))
        grips(m, s, side)
