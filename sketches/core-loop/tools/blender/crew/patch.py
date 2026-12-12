"""Patch, the line splicer. A bright visor and a curling pink tail at opposite ends of a dark hood."""

from mathutils import Vector
from mathutils.geometry import interpolate_bezier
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

SNOW, MILK, CLAY = "fff1d7", "f1dfc4", "b69c88"
ASH, SALT, BLACK = "696068", "938681", "322c37"
PINK, ROSE, SHINE, WINE = "f57c87", "b34863", "ffc3b5", "622742"
LAMP = "ff4676"
TOP = "08efe4"


def head(m):
    def mask(p, c, i, a, b):
        if b > 0.28:
            c = [CLAY, MILK, SNOW, MILK, CLAY, MILK, MILK, SNOW, ASH][i]
        elif i in [2, 3] and b > -0.42:
            c = SALT
        return p, c

    m.loft(
        "head",
        ASH,
        [
            (0, y, z, w, d, c)
            for y, z, w, d, c in [
                (36, 55, 82, 88, BLACK),
                (38, 87, 161, 143, ASH),
                (35, 137, 222, 173, BLACK),
                (18, 193, 224, 188, ASH),
                (16, 263, 205, 187, SALT),
                (14, 322, 191, 175, ASH),
                (10, 382, 155, 141, SALT),
                (6, 411, 100, 99, ASH),
                (0, 431, 38, 44, CLAY),
            ]
        ],
        14,
        form=mask,
    )
    m.loft(
        "snout",
        MILK,
        [
            (0, 143, 187, 142, 81, CLAY, blend("head", "snout", 0.40)),
            (0, 205, 181, 106, 72, SNOW),
            (0, 264, 163, 71, 50, MILK),
            (0, 320, 160, 33, 26, SNOW),
        ],
        10,
        axis=Y,
    )
    m.region = "nose"
    m.loft(
        "snout",
        PINK,
        [
            (0, 309, 156, 34, 24, WINE),
            (0, 333, 157, 50, 29, ROSE),
            (0, 347, 161, 34, 24, PINK),
            (0, 351, 167, 18, 9, SHINE),
        ],
        8,
        axis=Y,
    )
    m.region = "jaw"
    m.loft(
        "jaw", SNOW, [(0, 143, 118, 114, 53, CLAY), (0, 236, 108, 91, 40, SNOW), (0, 302, 114, 46, 18, MILK)], 9, axis=Y
    )
    m.region = "mouth"
    m.loft("jaw", INK, [(0, 236, 116, 76, 25), (0, 283, 120, 56, 15, WINE), (0, 306, 125, 26, 7, BLACK)], 8, axis=Y)
    for s, side in [(-1, "L"), (1, "R")]:
        m.region = "ear"
        m.loft(
            "ear." + side,
            BLACK,
            [
                (s * x, y, z, w, d, c)
                for x, y, z, w, d, c in [
                    (178, -32, 397, 44, 67, BLACK),
                    (195, 9, 407, 71, 89, ASH),
                    (194, 34, 404, 76, 86, BLACK),
                    (196, 54, 403, 62, 72, INK),
                    (194, 46, 403, 51, 62, SHINE),
                    (193, 26, 398, 37, 47, ROSE),
                ]
            ],
            9,
            axis=Y,
        )
        m.region = "ruff"
        for i, c in enumerate((SALT, MILK)):
            m.plate(
                "head",
                c,
                [
                    (s * x, y, z - 40 * i)
                    for x, y, z in [(113, 187, 229), (196, 131, 221), (228, 75, 183), (189, 106, 160), (153, 156, 159)]
                ],
                22,
            )
        m.cord("snout", ASH, [(s * 32, 301, 155, 3), (s * 97, 296, 157, 2.5), (s * 165, 268, 178, 1.8)], 4, side=Z)
        m.region = "smile"
        m.cord("jaw", BLACK, [(s * 12, 314, 127, 4), (s * 56, 292, 118, 5), (s * 89, 239, 121, 3)], 5, side=Z)
        m.region = ""
        m.plate(
            "crest",
            SNOW if s > 0 else MILK,
            [
                (s * x - 31, y, z + 9 * s)
                for x, y, z in [(2, 173, 338), (7, 119, 413), (96, 32, 446), (68, 117, 392), (98, 164, 347)]
            ],
            19,
        )


def glasses(m):
    g = "goggles"
    m.loft(
        g,
        SEAM,
        [
            (0, 2, z, w, d, c)
            for z, w, d, c in [
                (255, 218, 201, BOOT),
                (273, 224, 208, COPPER),
                (310, 215, 202, HIDE),
                (323, 208, 195, BRASS),
            ]
        ],
        12,
    )
    frame = [
        (-173, 162, 228),
        (-187, 146, 303),
        (-132, 205, 334),
        (128, 205, 334),
        (187, 146, 303),
        (173, 162, 228),
        (82, 238, 222),
        (0, 257, 241),
        (-82, 238, 222),
    ]
    m.plate(g, BRASS, frame, 69)
    m.plate(g, BLACK, [(0.94 * x, y + 14, 276 + 0.90 * (z - 276)) for x, y, z in frame], 41)
    m.region = "glass"
    for s in (-1, 1):
        m.plate(
            g,
            ROSE,
            [
                (s * x, y - 8, z)
                for x, y, z in [
                    (2, 289, 303),
                    (111, 261, 309),
                    (166, 203, 296),
                    (152, 222, 241),
                    (64, 289, 243),
                    (14, 292, 263),
                ]
            ],
            26,
        )
        m.plate(
            g,
            LAMP,
            [
                (s * x, y, z)
                for x, y, z in [
                    (7, 299, 300),
                    (101, 281, 301),
                    (142, 241, 290),
                    (129, 254, 250),
                    (67, 293, 249),
                    (29, 298, 277),
                ]
            ],
            19,
        )
        m.plate(
            g,
            SHINE,
            [(s * x, y, z) for x, y, z in [(84, 300, 296), (115, 279, 294), (76, 303, 254), (52, 313, 259)]],
            9,
        )
    m.region = ""


def body(m):
    p, b, c = "pelvis", "spine_01", "spine_02"
    m.loft(
        b,
        ASH,
        [
            (0, 0, z, w, d, paint, bone)
            for z, w, d, paint, bone in [
                (-388, 92, 109, BLACK, p),
                (-349, 181, 157, ASH, p),
                (-291, 204, 169, SALT, blend(p, b, 0.55)),
                (-199, 224, 181, CLAY, b),
                (-146, 218, 157, ASH, b),
                (-44, 206, 161, CLAY, blend(b, c, 0.8)),
                (52, 145, 99, MILK, c),
            ]
        ],
        12,
    )
    m.loft(
        b,
        SEA,
        [
            (0, 0, z, w, d, paint, bone)
            for z, w, d, paint, bone in [
                (-211, 217, 194, SEA, b),
                (-176, 238, 211, CUFF, b),
                (-76, 222, 191, SEA, blend(b, c, 0.6)),
                (15, 215, 160, TEAL, c),
                (75, 149, 124, SEA, c),
            ]
        ],
        12,
    )
    m.loft(
        b,
        HIDE,
        [
            (0, 0, z, w, d, col)
            for z, w, d, col in [
                (-241, 234, 196, INK),
                (-229, 240, 212, SEAM),
                (-181, 241, 219, HIDE),
                (-175, 232, 211, SEAM),
            ]
        ],
        12,
    )
    m.plate(b, BRASS, [(-49, 232, -238), (49, 232, -238), (49, 232, -176), (-49, 232, -176)], 23)
    m.plate(b, INK, [(-34, 242, -224), (27, 242, -224), (27, 242, -189), (-34, 242, -189)], 10)
    m.plate(c, INK, [(-63, 201, 25), (63, 201, 25), (58, 228, -133), (-50, 228, -133)], 57)
    for s in (-1, 1):
        m.cord(
            c,
            HIDE,
            [
                (s * x, y, z, r)
                for x, y, z, r in [(141, -69, 23, 29), (139, 79, 31, 32), (126, 161, -67, 26), (124, 186, -191, 31)]
            ],
            5,
        )
        m.plate(
            c,
            BRASS,
            [(s * x, y, z) for x, y, z in [(94, 209, -76), (145, 196, -82), (146, 184, -39), (101, 198, -31)]],
            23,
        )
    for j in range(3):
        x = -48 + 36 * j
        m.plate(c, [PINK, GLINT, TEAL][j], [(x, 241, -98), (x + 20, 241, -98), (x + 20, 239, -123), (x, 239, -123)], 8)
    m.plate(c, TEAL, [(-77, -176, 4), (0, -188, -73), (84, -176, 4), (0, -143, 83)], 17, normal=-Y)


def limbs(m, s, side):
    sh, up, low, hand, curl = [x + "." + side for x in ("shoulder", "upper_arm", "lower_arm", "hand", "curl")]
    m.loft(
        up,
        ASH,
        [
            (s * x, y, z, w, d, c, b)
            for x, y, z, w, d, c, b in [
                (151, 12, -13, 66, 62, TEAL, sh),
                (228, 53, -41, 86, 81, CUFF, blend(sh, up, 0.64)),
                (304, 137, -74, 69, 70, SALT, up),
                (352, 228, -100, 80, 81, ASH, blend(up, low, 0.47)),
                (347, 309, -48, 72, 68, CLAY, low),
                (323, 347, -2, 71, 68, HIDE, low),
                (320, 394, 43, 59, 54, ROSE, blend(low, hand, 0.76)),
            ]
        ],
        8,
        axis=Vector((s * 0.48, 1, 0.06)).normalized(),
    )
    m.loft(
        low,
        HIDE,
        [(s * 340, 313, -50, 78, 78, BOOT), (s * 333, 337, -18, 77, 78, SEAM), (s * 325, 357, 2, 65, 66, COPPER)],
        7,
        axis=None,
    )
    m.loft(
        hand,
        ROSE,
        [
            (s * 320, y, z, w, d, col)
            for y, z, w, d, col in [
                (352, 17, 52, 39, WINE),
                (377, 46, 67, 46, PINK),
                (412, 54, 73, 52, SHINE),
                (450, 52, 53, 34, PINK),
            ]
        ],
        7,
        axis=Y,
    )
    for i in range(3):
        x = s * (281 + i * 38)
        m.loft(curl, PINK, [(x, 422, 30, 21, 35, ROSE), (x, 437, 67, 22, 27, PINK), (x, 417, 90, 18, 18, SHINE)], 5)
    m.loft(
        "pelvis",
        SALT,
        [
            (s * x, y, z, w, d, col)
            for x, y, z, w, d, col in [
                (113, 18, -277, 92, 81, BLACK),
                (157, 126, -283, 120, 111, ASH),
                (181, 195, -248, 102, 97, SALT),
                (191, 277, -264, 87, 86, CLAY),
                (186, 314, -308, 76, 69, BOOT),
                (191, 359, -345, 85, 83, HIDE),
                (193, 423, -338, 93, 87, BLACK),
                (192, 463, -320, 88, 85, BOOT),
                (190, 482, -310, 68, 61, INK),
            ]
        ],
        9,
        axis=Y,
    )
    m.plate(
        "pelvis",
        SEAM,
        [(s * x, y, z) for x, y, z in [(119, 449, -269), (191, 476, -241), (253, 443, -270), (192, 457, -211)]],
        17,
    )

    m.cord("pelvis", "584443", [(s * 126, 477, -335, 9), (s * 192, 486, -338, 10), (s * 253, 477, -335, 9)], 5, side=Z)


def sculpt(m):
    head(m)
    glasses(m)
    body(m)
    limbs(m, -1, "L")
    limbs(m, 1, "R")
    # Insulated sleeve where the two articulated tail segments meet.
    end = Vector((-327, -450, -66))
    direction = Vector((-0.53, 0.21, 0.84)).normalized()
    m.loft(
        "tail.01",
        COPPER,
        [
            (*(end + direction * k), r, r, c, blend("tail.01", "tail.02", w))
            for k, r, c, w in [
                (-46, 47, HIDE, 0.43),
                (-36, 53, GLINT, 0.49),
                (27, 52, HIDE, 0.61),
                (36, 47, BRASS, 0.65),
            ]
        ],
        8,
        axis=direction,
    )
    m.material("class_accent")
    m.loft("spine_02", TOP, [(0, 237, -81, 61, 13), (0, 232, -23, 62, 13)], 4, phase=0.785398)


def accessories(arm):
    root, tip = "tail.01", "tail.02"

    def curve(points):
        return interpolate_bezier(*[Vector(p) for p in points], 18)

    base = Suit()
    points = curve([(0, -103, -268), (-45, -292, -310), (-234, -484, -212), (-333, -445, -55)])
    rows = []
    for j, p in enumerate(points):
        r = 65 - 1.40 * j
        color = ASH if j <= 4 else SALT if j < 6 else ROSE if j in (6, 7, 11, 15) else PINK
        weight = root if j < 10 else blend(root, tip, (j - 9) / 14)
        rows.append((*p, r, r, color, weight))
    base.loft(root, PINK, rows, 12, axis=None, side=X)
    base.build(arm, "TailBase")
    end = Suit()
    rows = []
    points = curve([(-317, -452, -81), (-560, -353, 248), (-234, -257, 413), (-290, -234, 161)])
    for j, p in enumerate(points):
        r = 42 - j * 1.03 - 0.05 * j * j
        color = [PINK, PINK, "eb687f", SHINE][j % 4] if j < 12 else PINK
        weight = blend(root, tip, (j + 7) / 14) if j < 7 else tip
        rows.append((*p, r, r, color, weight))
    end.loft(tip, ROSE, rows, 13, axis=None, side=Y)
    end.build(arm, "TailTip")
    book = Suit()
    book.material("hydraulic")

    def deck(cx, y, z, w, d, h, c):
        book.loft(
            "tool.R", c, [(cx, y, zz, w * 0.7071, d * 0.7071) for zz in (z - h / 2, z + h / 2)], 4, phase=0.785398
        )

    deck(330, 398, 114, 184, 132, 21, "777783")
    deck(330, 448, 181, 183, 25, 138, "b0b4be")
    deck(330, 434, 184, 156, 11, 109, "4bdbdb")
    deck(330, 463, 182, 52, 11, 52, LAMP)
    book.loft("tool.R", COPPER, [(x, 446, 125, 14, 14) for x in (249, 410)], 5, axis=X, side=Y)
    for p in book.points:
        x, y = p.x - 330, p.y - 396
        p.z -= 21
        p.x = 330 + 0.95 * x + 0.31 * y
        p.y = 396 - 0.31 * x + 0.95 * y + max(0, p.z - 122) * 0.21
    book.build(arm, "Tool")


def expressions(m, obj):
    def blink(p, r, s):
        p.z = 272 + (p.z - 272) * 0.20

    def focus(p, r, s):
        p.z = 271 + (p.z - 271) * 0.47 + (abs(p.x) - 84) * 0.18

    def grin(p, r, s):
        if r == "glass":
            p.z = 288 + (p.z - 272) * 0.22 - (abs(p.x) - 76) ** 2 * 0.004
        else:
            p.z += 0.26 * abs(p.x)
            p.y += 8

    def brace(p, r, s):
        if r == "glass":
            p.z = 276 + (p.z - 274) * 0.63 + (abs(p.x) - 83) * 0.27
        else:
            p.z -= 0.2 * abs(p.x)

    def shout(p, r, s):
        if r == "jaw":
            p.z -= max(0, p.y - 111) * 0.235
        elif r == "mouth":
            p.z -= max(0, 123 - p.z) * 1.14
            p.y += 12
        else:
            p.z += 12

    def perk(p, r, s):
        if r == "ear":
            p.x += s * max(0, p.z - 358) * 0.42
            p.z -= max(0, p.z - 328) * 0.28
        elif r == "ruff":
            p.z += 12
            p.x += 16 * s
        else:
            p.z += 12
            p.x += 6

    m.pose(obj, "blink", ["glass"], blink)
    m.pose(obj, "wince_squint", ["glass"], focus)
    m.pose(obj, "cheer_grin", ["glass", "smile", "mouth"], grin)
    m.pose(obj, "brace_grimace", ["glass", "smile"], brace)
    m.pose(obj, "shout_open", ["jaw", "mouth", "smile", "nose"], shout)
    m.pose(obj, "species_quirk", ["ear", "nose", "ruff"], perk)
