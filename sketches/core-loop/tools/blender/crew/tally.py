"""Tally, the ledger keeper. Her folding jeweller's loupe sits on the goggle hinge."""

import bmesh
import common
import pilot_tally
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
    Y,
    Z,
    blend,
)

UNDER, FUR, TIP, CREAM = "57413c", "887467", "b59c81", "f8e1bd"
EAR, ROSE, PALE = "81394a", "db837c", "f7b4a0"
WINE, DYE, SILK = "452338", "8a3155", "d16985"
LIGHT, WARM, MID = "fff8e3", "d09464", "b95e56"


def ears(m, s, side):
    bone = "ear." + side
    m.region = "ear"

    def fold(p, c, j, a, b):
        reach = (p.z - 335) * 0.35
        p.x += s * reach
        p.y -= abs(p.x) * 0.36 + (p.z - 331) * 0.13
        p.y += 30 * max(0, -b) * min(1, abs(p.x) / 264)
        p.z += max(0, b) * a * s * 23
        return p, c

    m.loft(
        bone,
        FUR,
        [
            (s * 242, y, 372, rx, rz, c)
            for y, rx, rz, c in [
                (14, 37, 50, UNDER),
                (31, 93, 120, FUR),
                (53, 113, 140, FUR),
                (66, 118, 142, TIP),
                (77, 115, 139, UNDER),
                (82, 110, 134, CREAM),
                (85, 102, 128, PALE),
                (74, 91, 116, ROSE),
                (60, 79, 92, "d68179"),
                (48, 63, 56, "b75e5a"),
                (42, 28, 30, EAR),
            ]
        ],
        16,
        axis=Y,
        form=fold,
    )
    for j, c in enumerate([ROSE, PALE]):
        m.cord(
            bone,
            c,
            [
                (s * x, y, z, r)
                for x, y, z, r in [
                    (181, 6, 295, 19),
                    (239, -10, 307 + 6 * j, 13),
                    (257, -25, 327 + 12 * j, 8),
                    (286, -38, 335 + 21 * j, 2),
                ]
            ],
            6,
            side=Z,
        )
    m.region = ""


def head(m):
    def coat(p, c, j, a, b):
        if b > 0.32 and j <= 4:
            c = CREAM if j < 3 else TIP
        if j in (4, 5, 6) and b > 0.6:
            c = "caa888" if abs(a) < 0.44 else FUR
        return p, c

    m.loft(
        "head",
        FUR,
        [
            (0, y, z, a, b, c)
            for y, z, a, b, c in [
                (62, 56, 63, 76, UNDER),
                (46, 73, 132, 129, TIP),
                (25, 108, 178, 160, CREAM),
                (15, 152, 206, 172, TIP),
                (12, 175, 203, 179, FUR),
                (4, 218, 185, 175, FUR),
                (-6, 262, 175, 167, TIP),
                (-12, 308, 163, 148, FUR),
                (-16, 354, 130, 110, TIP),
                (-20, 377, 77, 83, TIP),
                (-26, 389, 35, 37, FUR),
            ]
        ],
        20,
        form=coat,
    )
    # A taper to the nasal pad continues the bridge up to the forehead.
    m.loft(
        "snout",
        TIP,
        [
            (0, 128, 178, 128, 85, FUR, blend("head", "snout", 0.25)),
            (0, 176, 180, 112, 78, TIP, blend("head", "snout", 0.62)),
            (0, 224, 160, 88, 64, "d5b08b"),
            (0, 285, 149, 50, 42, CREAM),
            (0, 317, 143, 27, 24, CREAM),
        ],
        14,
        axis=Y,
    )
    for s, side in [(-1, "L"), (1, "R")]:
        ears(m, s, side)
        for j in range(3):
            z = 156 - 23 * j
            m.plate(
                "head",
                [FUR, TIP, CREAM][j],
                [
                    (s * x, y, z + k)
                    for x, y, k in [
                        (110, 146, 26),
                        (175, 103, 35),
                        (219 - 8 * j, 35, 13),
                        (183, 84, -9),
                        (138, 125, -12),
                    ]
                ],
                14,
            )
        m.region = "cheek"
        m.loft(
            "snout",
            CREAM,
            [
                (s * 63, 141, 134, 77, 54, TIP, blend("head", "snout", 0.5)),
                (s * 60, 178, 127, 75, 53, CREAM),
                (s * 44, 246, 121, 54, 45, CREAM),
                (s * 33, 288, 126, 46, 37, LIGHT),
                (s * 24, 317, 122, 27, 24, CREAM),
                (s * 19, 327, 127, 13, 13, PALE),
            ],
            12,
            axis=Y,
        )
        for x, y, z in [(50, 316, 135), (65, 303, 119), (79, 291, 132)]:
            m.ovoid("snout", UNDER, (s * x, y, z), (4.5, 3, 4.5), 5, 2)
        for k in (-1, 1):
            m.cord(
                "snout",
                UNDER,
                [
                    (s * 64, 291, 126, 3),
                    (s * 134, 279 - 26 * k, 132 + 16 * k, 2.8),
                    (s * 241, 254 - 35 * k, 146 + 39 * k, 1.4),
                ],
                4,
                side=Z,
            )
        m.region = "lip"
        m.cord(
            "jaw",
            INK,
            [
                (s * x, y, z, r)
                for x, y, z, r in [
                    (0, 317, 136, 5),
                    (4, 321, 103, 6),
                    (29, 306, 92, 8),
                    (57, 289, 94, 6),
                    (76, 271, 104, 2),
                ]
            ],
            6,
            side=Y,
        )
        m.region = "tooth"
        m.loft("snout", LIGHT, [(s * 10, 307, 77, 9, 6), (s * 10, 310, 104, 11, 8)], 6)
        m.region = "eye"
        for c, x, y, z, rx, ry, rz in [
            (UNDER, 105, 151, 216, 46, 30, 50),
            ("30202a", 102, 161, 218, 43, 30, 42),
            ("5b3023", 99, 173, 215, 32, 26, 33),
            ("1d1720", 98, 178, 220, 27, 24, 30),
            (LIGHT, 109, 202, 235, 10, 6, 11),
            (WARM, 90, 204, 208, 5, 3, 5),
        ]:
            m.ovoid("head", c, (s * x, y, z), (rx, ry, rz), 9 if rx > 16 else 6, 4 if rx > 16 else 3, axis=Y)
        m.region = "brow"
        m.cord(
            "head",
            UNDER,
            [(s * 69, 177, 262, 4), (s * 98, 159, 273, 10), (s * 137, 127, 266, 6), (s * 152, 105, 256, 2)],
            7,
            side=Z,
        )
        m.region = ""
    m.region = "nose"
    m.loft(
        "snout",
        ROSE,
        [
            (0, 312, 150, 33, 20, EAR),
            (0, 329, 147, 40, 22, MID),
            (0, 340, 147, 24, 18, EAR),
            (0, 343, 155, 19, 12, ROSE),
            (0, 344, 161, 15, 4, PALE),
        ],
        12,
        axis=Y,
    )
    m.region = "jaw"
    m.ovoid("jaw", CREAM, (0, 221, 82), (83, 76, 27), 12)
    m.region = "throat"
    m.ovoid("jaw", WINE, (0, 287, 92), (54, 15, 22), 10, 4)
    m.region = ""
    for k in (-1, 0, 1):
        m.cord(
            "crest",
            [TIP, FUR, CREAM][k + 1],
            [
                (k * 42, 48, 349, 39),
                (k * 38, 39, 391, 27),
                (k * 48 - 22, 20, 412, 16),
                (k * 42 - 61, -6, 421 - 14 * k * k, 2),
            ],
            8,
            side=Y,
        )


def loupe(m):
    m.loft(
        "head",
        HIDE,
        [
            (0, -14, z, w, d, c)
            for z, w, d, c in [
                (287, 178, 169, BOOT),
                (296, 181, 176, SEAM),
                (325, 169, 162, HIDE),
                (333, 157, 156, BRASS),
            ]
        ],
        20,
    )
    m.loft(
        "head",
        HIDE,
        [
            (0, y, z, 22, r, c)
            for y, z, r, c in [(-163, 308, 14, BOOT), (-146, 349, 15, HIDE), (-77, 383, 12, SEAM), (-30, 391, 13, HIDE)]
        ],
        6,
        axis=None,
    )
    for s in (-1, 1):
        m.ovoid("head", BRASS, (s * 145, 76, 312), (23, 21, 22), 8, 4)
        m.ovoid("head", INK, (s * 147, 95, 315), (12, 10, 13), 6, 3)
    m.cord("goggles", COPPER, [(102, 142, 315, 21), (102, 189, 304, 22), (111, 238, 278, 18)], 8)
    m.cord("goggles", BRASS, [(42, 132, 315, 15), (55, 132, 366, 11), (69, 117, 389, 9)], 7)
    for x, y, z, r in [(114, 229, 231, 65), (64, 131, 410, 42)]:
        n = 16
        m.loft(
            "goggles",
            COPPER,
            [
                (x, y + d, z, w * r, w * r, c)
                for d, w, c in [
                    (-22, 0.82, INK),
                    (-12, 0.97, COPPER),
                    (-7, 1, BRASS),
                    (5, 0.98, SEAM),
                    (9, 0.94, BRASS),
                    (12, 0.86, GLINT),
                    (9, 0.78, BOOT),
                    (3, 0.7, INK),
                    (6, 0.66, "658591"),
                    (10, 0.54, "a3c7bf"),
                    (13, 0.30, "c7dfce"),
                ]
            ],
            n,
            axis=Y,
        )
        m.plate(
            "goggles",
            LIGHT,
            [
                (x + r * i, y + 13, z + r * j)
                for i, j in [(-0.5, 0.17), (-0.42, 0.44), (-0.14, 0.56), (0.07, 0.5), (-0.19, 0.32), (-0.30, 0.14)]
            ],
            4,
        )
    m.cord(
        "goggles",
        COPPER,
        [(172, 229, 239, 12), (201, 182, 250, 12), (212, 130, 255, 11), (181, 40, 262, 12)],
        8,
        side=Z,
    )
    m.ovoid("goggles", GLINT, (202, 185, 252), (15, 15, 14), 8, 4)


def outfit(m):
    a, b, c = "pelvis", "spine_01", "spine_02"
    m.loft(
        b,
        TIP,
        [
            (0, 0, z, r, d, paint, bone)
            for z, r, d, paint, bone in [
                (-413, 108, 91, UNDER, a),
                (-390, 176, 142, FUR, a),
                (-322, 218, 170, TIP, blend(a, b, 0.3)),
                (-269, 224, 184, FUR, blend(a, b, 0.6)),
                (-214, 219, 183, TIP, b),
                (-163, 213, 180, TIP, b),
                (-102, 204, 171, FUR, blend(b, c, 0.65)),
                (-37, 207, 141, TIP, c),
                (17, 169, 123, CREAM, c),
                (82, 129, 111, FUR, c),
            ]
        ],
        16,
    )
    m.loft(
        b,
        CUFF,
        [
            (0, -20, z, r, d, paint, bone)
            for z, r, d, paint, bone in [
                (-218, 225, 204, BOOT, b),
                (-207, 229, 210, TEAL, b),
                (-182, 224, 200, SEA, b),
                (-111, 214, 191, CUFF, blend(b, c, 0.65)),
                (-30, 228, 166, SEA, c),
                (14, 183, 150, TEAL, c),
                (40, 98, 77, SEA, c),
            ]
        ],
        16,
    )
    m.loft(
        b,
        CREAM,
        [
            (0, y, z, w, d, paint, weight)
            for y, z, w, d, paint, weight in [
                (141, -381, 38, 22, FUR, blend(a, b, 0.4)),
                (166, -314, 93, 42, TIP, blend(a, b, 0.66)),
                (168, -235, 117, 50, CREAM, b),
                (164, -175, 117, 54, CREAM, b),
                (159, -99, 91, 49, CREAM, blend(b, c, 0.67)),
                (132, -29, 77, 48, CREAM, c),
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
                (-254, 225, 224, BOOT),
                (-248, 231, 232, SEAM),
                (-211, 232, 231, HIDE),
                (-203, 231, 225, SEAM),
            ]
        ],
        16,
    )
    m.loft(
        b,
        BRASS,
        [
            (0, 222, -258, 52, 22, COPPER),
            (0, 226, -251, 58, 22, BRASS),
            (0, 229, -206, 58, 20, GLINT),
            (0, 225, -196, 51, 18, BRASS),
        ],
        4,
        phase=0.785,
    )
    m.plate(b, BOOT, [(-29, 249, -244), (29, 249, -244), (29, 249, -211), (-29, 249, -211)], 10)
    m.plate(b, BRASS, [(-32, 255, -233), (16, 255, -230), (16, 255, -223), (-32, 255, -221)], 8)
    for s in (-1, 1):
        m.cord(
            c,
            HIDE,
            [
                (s * x, y, z, r)
                for x, y, z, r in [
                    (155, -142, -20, 23),
                    (174, -69, 9, 25),
                    (147, 27, 27, 24),
                    (145, 116, -24, 23),
                    (129, 146, -82, 14),
                    (99, 191, -162, 17),
                    (74, 212, -204, 18),
                ]
            ],
            7,
        )
        m.ovoid(c, BRASS, (s * 142, 143, -36), (17, 14, 21), 8, 4)
        m.ovoid(c, BOOT, (s * 142, 155, -36), (9, 8, 13), 7, 3)
    m.cord(
        c,
        HIDE,
        [
            (-225, 51, -111, 14),
            (-232, 8, -117, 24),
            (-183, -131, -117, 22),
            (-116, -199, -101, 25),
            (45, -215, -56, 27),
            (153, -140, -5, 26),
        ],
        7,
    )
    m.cord(
        b,
        HIDE,
        [
            (-216, 62, -133, 17),
            (-162, 138, -117, 22),
            (-86, 210, -110, 23),
            (-12, 225, -95, 27),
            (85, 176, -35, 27),
            (137, 108, 0, 25),
        ],
        7,
        side=Z,
    )
    m.loft(
        c,
        WINE,
        [
            (0, y, z, w, d, col)
            for y, z, w, d, col in [
                (2, -25, 132, 119, WINE),
                (3, -14, 170, 145, DYE),
                (5, 8, 190, 158, SILK),
                (8, 26, 189, 155, DYE),
                (3, 43, 195, 162, WINE),
                (3, 65, 193, 158, SILK),
                (8, 91, 148, 112, DYE),
            ]
        ],
        16,
    )
    pleats = [
        (49, 164, 90, 143, WINE),
        (32, 169, 115, 196, DYE),
        (6, 157, 163, 223, SILK),
        (-18, 142, 183, 239, WINE),
        (-41, 126, 191, 251, DYE),
        (-55, 106, 211, 260, SILK),
        (-72, 84, 226, 258, WINE),
    ]
    last = []
    for z, width, y, centre, paint in pleats:
        edge = []
        for j in range(8):
            t = j / 3.5 - 1
            roll = abs(t)
            edge.append(
                m.vertex(
                    (width * t, centre + (y - centre) * roll**2, z - (1 - roll) * min(46, max(0, 25 - z * 0.73))),
                    paint,
                    c,
                )
            )
        if last:
            m.faces.extend((last[i - 1], last[i], edge[i], edge[i - 1]) for i in range(1, 8))
        last = edge
    tip = m.vertex((0, 248, -149), SILK, c)
    m.faces.extend((last[i - 1], last[i], tip) for i in range(1, 8))
    for k in (0, 1):
        m.plate(
            c,
            [DYE, SILK][k],
            [
                (-124, -104, 11),
                (-208, -79, 67),
                (-287, -101, 82 - 69 * k),
                (-231, -116, 38 - 63 * k),
                (-226, -122, 26 - 62 * k),
                (-199, -145, 17 - 38 * k),
            ],
            11,
            normal=-Y,
        )


def boots(m, s):
    def cut(rows, n=10):
        m.loft("pelvis", FUR, [(x * s, y, z, w, d, c) for x, y, z, w, d, c in rows], n, axis=None)

    cut(
        [
            (78, -62, -314, 93, 97, UNDER),
            (142, 58, -313, 119, 120, FUR),
            (165, 113, -298, 118, 116, TIP),
            (184, 188, -279, 106, 111, FUR),
            (193, 238, -310, 92, 89, TIP),
            (194, 301, -387, 71, 72, FUR),
        ]
    )
    cut(
        [
            (184, 226, -303, 99, 87, SEA),
            (185, 249, -319, 104, 97, CUFF),
            (188, 270, -334, 107, 94, TEAL),
            (191, 274, -343, 102, 86, SEA),
            (193, 300, -368, 85, 76, TEAL),
            (195, 329, -408, 75, 64, SEA),
            (198, 361, -443, 78, 70, CUFF),
            (198, 396, -459, 81, 69, BOOT),
        ]
    )
    cut([(189, 305, -365, 88, 84, HIDE), (195, 326, -389, 90, 81, SEAM), (197, 335, -397, 81, 74, HIDE)], 8)
    cut(
        [
            (198, 322, -444, 74, 61, INK),
            (198, 355, -449, 85, 80, BOOT),
            (197, 398, -451, 92, 80, HIDE),
            (194, 434, -442, 94, 81, BOOT),
            (191, 461, -431, 90, 77, SEAM),
            (191, 466, -428, 89, 76, BOOT),
            (191, 480, -424, 85, 68, INK),
            (190, 487, -422, 77, 60, BOOT),
        ],
        12,
    )
    for j in range(4):
        z = -465 + 29 * j
        m.cord("pelvis", HIDE, [(s * 135, 487, z, 4), (s * 182, 491, z, 8), (s * 247, 487, z, 5)], 4, side=Z)


def arms(m, s, side):
    sh, arm, fore, hand, curl = [b + "." + side for b in ("shoulder", "upper_arm", "lower_arm", "hand", "curl")]
    m.loft(
        arm,
        FUR,
        [
            (x * s, y, z, w, d, c, bone)
            for x, y, z, w, d, c, bone in [
                (128, 35, 29, 54, 48, UNDER, sh),
                (189, 76, 35, 63, 51, TIP, blend(sh, arm, 0.63)),
                (260, 140, 15, 66, 55, FUR, arm),
                (301, 191, -29, 73, 61, TIP, arm),
                (339, 225, -83, 71, 73, FUR, blend(arm, fore, 0.22)),
                (359, 250, -98, 81, 83, UNDER, blend(arm, fore, 0.55)),
                (354, 301, -79, 75, 74, FUR, blend(arm, fore, 0.84)),
                (340, 333, -36, 65, 68, TIP, fore),
                (321, 390, 16, 48, 49, PALE, blend(fore, hand, 0.25)),
            ]
        ],
        10,
        axis=None,
        side=Vector((1, 0, 1)),
    )
    m.loft(
        fore,
        DYE,
        [
            (s * x, y, z, w, w * 0.97, c)
            for x, y, z, w, c in [
                (349, 305, -77, 76, WINE),
                (345, 319, -61, 80, SILK),
                (341, 331, -45, 77, DYE),
                (337, 342, -38, 76, WINE),
                (332, 352, -19, 72, SILK),
                (331, 358, -11, 70, DYE),
                (325, 369, -2, 63, WINE),
            ]
        ],
        9,
        axis=None,
    )
    m.loft(
        hand,
        PALE,
        [
            (322 * s, 365, -12, 41, 44, ROSE, blend(fore, hand, 0.4)),
            (321 * s, 393, 20, 57, 53, PALE),
            (320 * s, 395, 66, 63, 57, PALE),
            (320 * s, 391, 93, 50, 47, CREAM),
        ],
        9,
    )
    for j in range(4):
        x = 279 + 27 * j
        z = 106 - 6 * (j - 1.5) ** 2
        m.loft(
            curl,
            CREAM,
            [
                (x * s, 393, 64, 15, 21, PALE, blend(hand, curl, 0.35)),
                (x * s, 409, z - 2, 19, 23, CREAM),
                (x * s, 444, z, 17, 19, LIGHT),
                (x * s, 461, z - 37, 15, 19, PALE),
                (x * s, 452, z - 54, 11, 12, ROSE),
                (x * s, 433, z - 64, 5, 5, CREAM),
            ],
            6,
            axis=None,
        )
    m.cord(
        hand,
        PALE,
        [(s * 283, 391, 18, 18), (s * 255, 419, 46, 23), (s * 264, 447, 59, 19), (s * 291, 452, 59, 12)],
        7,
        side=Z,
    )


def ledger(m):
    book = common.Part("Pilot")
    pilot_tally.ledger(book)
    bmesh.ops.recalc_face_normals(book.bm, faces=list(book.bm.faces))
    indices = {}
    for f in book.bm.faces:
        m.material(book.slots[f.material_index])
        face = []
        for loop in f.loops:
            v = loop.vert
            if v not in indices:
                i = m.vertex(v.co * 1000, CREAM, "spine_01")
                m.paints[i] = tuple(loop[book.col])
                indices[v] = i
            face.append(indices[v])
        m.faces.append(tuple(face))
    book.bm.free()


def sculpt(m):
    head(m)
    loupe(m)
    outfit(m)
    for s, side in [(-1, "L"), (1, "R")]:
        boots(m, s)
        arms(m, s, side)
    tip = [
        (0, -119, -275, 31, FUR),
        (6, -175, -304, 29, TIP),
        (23, -217, -321, 24, ROSE),
        (64, -288, -349, 19, PALE),
        (141, -336, -362, 17, MID),
        (254, -364, -351, 14, ROSE),
        (358, -372, -321, 12, PALE),
        (436, -382, -317, 10, PALE),
        (487, -378, -325, 9, ROSE),
        (539, -351, -349, 7, PALE),
        (579, -324, -381, 3, ROSE),
    ]
    m.loft(
        "tail.02",
        ROSE,
        [
            (
                *row[:3],
                row[3],
                row[3],
                row[4],
                "tail.01" if j < 3 else blend("tail.01", "tail.02", (j - 2) / 4) if j < 6 else "tail.02",
            )
            for j, row in enumerate(tip)
        ],
        8,
        axis=None,
        side=Z,
    )
    ledger(m)


def expressions(m, obj):
    def blink(p, r, s):
        p.z = 220 + (p.z - 218) * 0.12 + (106 - abs(p.x)) * 0.14
        p.y -= max(0, p.y - 185) * 1.6

    def wince(p, r, s):
        if r == "brow":
            p.z -= 13
        else:
            p.z = 220 + (p.z - 218) * 0.42 + (abs(p.x) - 108) * 0.24

    def cheer(p, r, s):
        if r == "eye":
            blink(p, r, s)
            p.z += 17 - (abs(p.x) - 101) ** 2 / 106
        elif r == "brow":
            p.z += 17
        else:
            p.z += (abs(p.x) - 17) * 0.40
            p.y += 9 if r == "lip" else 0

    def brace(p, r, s):
        if r == "brow":
            p.z += (abs(p.x) - 120) * 0.35
        elif r == "tooth":
            p.z -= 7
        elif r == "lip":
            p.z -= 0.26 * abs(p.x)

    def shout(p, r, s):
        if r == "throat":
            p.z -= max(0, 110 - p.z) * 1.03
            p.y += 16
            p.x *= 1.12
        elif r == "jaw":
            p.z -= max(0, p.y - 145) * 0.32
        else:
            p.z += max(0, p.y - 232) * 0.18

    def listen(p, r, s):
        if r == "ear":
            p.x += s * (p.z - 351) * (0.22 if s < 0 else -0.42)
            p.z -= max(0, p.z - 331) * (0.44 if s < 0 else -0.11)
        else:
            p.x -= 9
            p.z += 11

    m.pose(obj, "blink", ["eye"], blink)
    m.pose(obj, "wince_squint", ["eye", "brow"], wince)
    m.pose(obj, "cheer_grin", ["cheek", "lip", "eye", "brow"], cheer)
    m.pose(obj, "brace_grimace", ["brow", "tooth", "lip"], brace)
    m.pose(obj, "shout_open", ["throat", "lip", "jaw", "cheek", "tooth", "nose"], shout)
    m.pose(obj, "species_quirk", ["ear", "nose"], listen)
