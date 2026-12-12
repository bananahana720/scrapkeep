"""Tarn, the tiger who works the clamps. The cap, whiskers and curled claws each keep their own silhouette."""

from mathutils import Vector
from mathutils.bvhtree import BVHTree
from outfit import legs, sleeve
from surface import (
    BOOT,
    BRASS,
    CUFF,
    GLINT,
    HIDE,
    INK,
    SEA,
    SEAM,
    TEAL,
    Suit,
    Y,
    Z,
    blend,
)

ASH, SMOKE, DUST, SALT = "494049", "645960", "877775", "b6a58b"
UMBER, RED, FIRE = "70372a", "bc5029", "ed7940"
DOWN, CREAM, SNOW = "ca9d6f", "efd6a5", "fff3ce"
EYE, BLACK = "ffb544", "17151d"


def head(m):
    def face(p, c, j, x, y):
        if y > 0:
            p.y += y**5 * [4, 13, 25, 39, 29, 22, 7, 1, -4, -3][j]
            if j < 4 and abs(x) < 0.65:
                c = CREAM if j < 2 else DOWN
        if y < 0.35 and abs(x) > 0.61:
            if j in (4, 6, 8):
                c = RED
            if j in (3, 5, 7):
                c = INK
        return p, c

    m.loft(
        "head",
        ASH,
        [
            (0, 48, 7, 83, 121, SMOKE, blend("neck", "head", 0.8)),
            (0, 34, 21, 156, 154, DUST),
            (0, 18, 64, 213, 172, ASH),
            (0, 5, 110, 246, 179, SMOKE),
            (0, 7, 166, 251, 192, DUST),
            (0, 5, 222, 247, 197, SMOKE),
            (0, 3, 276, 242, 201, DUST),
            (0, -1, 323, 224, 183, SMOKE),
            (0, -1, 372, 173, 152, DUST),
            (0, -4, 398, 111, 100, ASH),
        ],
        26,
        form=face,
    )
    brow = BVHTree.FromPolygons(m.points, m.faces)

    def stripe(color, points, normal=Y):
        start = len(m.points)
        m.plate("head", color, points, 11, normal)
        for i, p in enumerate(m.points[start:]):
            at, _, _, _ = brow.ray_cast(p + normal * 105, -normal, 200)
            if at is not None:
                lift = 7 if i < len(points) else 12 if i == 2 * len(points) else -5
                p.xyz = at + normal * lift

    for s, side in [(-1, "L"), (1, "R")]:
        ear = "ear." + side
        m.region = "ear"
        m.loft(
            ear,
            INK,
            [
                (194 * s, -23, 382, 39, 44, ASH),
                (201 * s, -7, 390, 66, 76, INK),
                (204 * s, 16, 389, 70, 73, BOOT),
                (205 * s, 35, 389, 57, 65, INK),
                (205 * s, 43, 389, 44, 52, SALT),
                (205 * s, 42, 390, 32, 38, DOWN),
                (205 * s, 32, 388, 21, 30, UMBER),
            ],
            12,
            axis=Y,
        )
        m.region = ""
        m.loft(
            "head",
            CREAM,
            [
                (207 * s, 119, 19, 12, 19, DOWN),
                (232 * s, 117, 56, 46, 40, DOWN),
                (238 * s, 127, 102, 63, 65, CREAM),
                (227 * s, 123, 155, 78, 76, SNOW),
                (213 * s, 112, 198, 67, 68, CREAM),
                (204 * s, 103, 215, 37, 37, DOWN),
            ],
            10,
            tips=[((183 * s, 105, 1), HIDE), ((213 * s, 114, 239), SALT)],
        )
        for x in (207, 243):
            m.plate(
                "head",
                DOWN,
                [(x * s, 200, 160), ((x + 24) * s, 200, 138), ((x + 4) * s, 172, 68), ((x - 3) * s, 184, 94)],
                10,
            )
        for z, r in [(261, 1), (309, 0.88)]:
            stripe(
                RED,
                [
                    (s * 156, 159, z + 2),
                    (s * 209 * r, 119, z + 19),
                    (s * 237 * r, 56, z + 22),
                    (s * 232 * r, 74, z),
                    (s * 199 * r, 136, z - 3),
                ],
                Vector((s * 0.74, 0.67, 0)),
            )
        stripe(FIRE, [(s * 8, 207, 308), (s * 37, 204, 346), (s * 131, 173, 343), (s * 84, 198, 327)])
        stripe(RED, [(s * 12, 193, 347), (s * 57, 165, 376), (s * 143, 126, 372), (s * 78, 169, 361)])
        for delta in (-1, 1):
            # Broken stripes taper from the striped cheek into the short fur behind the ear.
            z = 230 + delta * 47
            stripe(
                UMBER,
                [
                    (s * x, y, z + dz)
                    for x, y, dz in [
                        (223, -79, 23),
                        (198, -128, 16),
                        (143, -170, -19),
                        (183, -147, -16),
                        (223, -90, -1),
                    ]
                ],
                normal=Vector((s * 0.78, -0.63, 0)),
            )
        m.region = "eye"
        first = len(m.points)
        m.loft(
            "head",
            BLACK,
            [
                (109 * s, 169, 229, 55, 55, INK),
                (108 * s, 194, 224, 65, 66, BLACK),
                (105 * s, 212, 225, 55, 56, SALT),
                (102 * s, 221, 226, 47, 46, BLACK),
                (99 * s, 230, 226, 32, 37, EYE),
                (97 * s, 234, 227, 25, 35, INK),
                (98 * s, 235, 229, 19, 29, BLACK),
            ],
            12,
            axis=Y,
        )
        m.ovoid("head", SNOW, (s * 85, 236, 246), (10, 6, 12), 7, 3, axis=Y)
        for p in m.points[first:]:
            p.x = 103 * s + (p.x - 103 * s) * 0.90
            p.y -= 9
            p.z = 228 + (p.z - 228) * 0.76 + (abs(p.x) - 103) * 0.18
        m.region = "brow"
        m.plate(
            "head",
            INK,
            [
                (s * 38, 227, 242),
                (s * 41, 222, 269),
                (s * 112, 212, 296),
                (s * 182, 177, 301),
                (s * 166, 198, 279),
                (s * 112, 216, 271),
                (s * 61, 226, 234),
            ],
            17,
        )
        m.plate("head", SALT, [(s * 56, 228, 267), (s * 88, 222, 286), (s * 147, 206, 302), (s * 121, 215, 291)], 7)
        m.region = "jowl"
        m.ovoid("snout", CREAM, (s * 54, 226, 120), (78, 62, 61), 11, 5)
        for i in range(3):
            m.ovoid("snout", HIDE, (s * (65 + i * 15), 285 - i * 5, 116 - i % 2 * 14), (4, 3, 5), 4, 2)
        m.region = "mouth"
        m.cord(
            "head", INK, [(0, 283, 87, 7), (s * 28, 280, 75, 8), (s * 59, 271, 68, 6), (s * 94, 258, 77, 4)], 5, side=Y
        )
    m.region = ""
    stripe(UMBER, [(-18, 204, 372), (20, 204, 372), (8, 221, 300), (0, 223, 289), (-8, 221, 300)])
    m.region = "nose"
    m.loft(
        "snout",
        BLACK,
        [
            (0, 275, 139, 10, 8, INK),
            (0, 284, 154, 36, 20, BLACK),
            (0, 282, 172, 53, 29, INK),
            (0, 274, 185, 42, 21, ASH),
            (0, 263, 188, 29, 16, SMOKE),
        ],
        10,
    )
    m.region = "jaw"
    m.ovoid("jaw", CREAM, (0, 210, 56), (101, 65, 55), 10, 4)
    m.region = "palate"
    m.ovoid("head", INK, (0, 245, 84), (71, 28, 19), 8, 3)
    m.region = ""


def boiler_suit(m):
    m.loft(
        "spine_02",
        SEA,
        [
            (0, -27, -388, 146, 136, BOOT, "pelvis"),
            (0, -13, -369, 208, 171, SEA, "pelvis"),
            (0, -10, -318, 240, 188, CUFF, "pelvis"),
            (0, 0, -270, 227, 184, SEA, blend("pelvis", "spine_01", 0.6)),
            (0, 5, -221, 207, 185, BOOT, "spine_01"),
            (0, 10, -192, 211, 188, TEAL, "spine_01"),
            (0, 13, -133, 222, 188, CUFF, blend("spine_01", "spine_02", 0.62)),
            (0, 3, -64, 214, 171, SEA),
            (0, 0, -26, 192, 163, CUFF),
            (0, 0, 8, 149, 134, TEAL),
            (0, 0, 29, 119, 119, SALT, "neck"),
        ],
        16,
    )
    for s in (-1, 1):
        m.loft(
            "spine_02",
            HIDE,
            [
                (s * 172, 164, -208, 28, 16, BOOT, "spine_01"),
                (s * 171, 168, -108, 31, 15, SEAM),
                (s * 159, 121, -22, 27, 14, HIDE),
                (s * 137, 17, 11, 31, 18, SEAM),
                (s * 132, -116, -38, 27, 15, HIDE),
                (s * 79, -166, -125, 29, 14, SEAM),
                (s * 5, -195, -187, 27, 13, HIDE, "spine_01"),
                (-s * 166, -135, -291, 24, 19, BOOT, "pelvis"),
            ],
            6,
            axis=None,
        )
        m.plate(
            "spine_02",
            HIDE,
            [
                (s * x, y, z)
                for x, y, z in [(3, 216, -61), (83, 203, -20), (164, 136, -36), (134, 172, -85), (41, 218, -101)]
            ],
            14,
        )
        m.loft(
            "pelvis",
            HIDE,
            [
                (228 * s, 6, -318, 39, 55, BOOT),
                (236 * s, 7, -293, 53, 66, HIDE),
                (235 * s, 7, -245, 56, 63, HIDE),
                (233 * s, 12, -223, 60, 65, SEAM),
                (224 * s, 7, -202, 45, 54, HIDE),
            ],
            7,
        )
    m.loft(
        "spine_02",
        HIDE,
        [
            (-187, 157, -229, 29, 13, BOOT, "spine_01"),
            (-118, 190, -207, 30, 14, SEAM, "spine_01"),
            (-33, 221, -162, 28, 15, HIDE, blend("spine_01", "spine_02", 0.35)),
            (61, 212, -112, 28, 14, SEAM),
            (132, 173, -59, 27, 14, HIDE),
            (184, 84, -16, 29, 14, SEAM),
            (174, 5, -5, 26, 15, HIDE),
        ],
        8,
        side=Z,
        axis=None,
    )
    m.plate("spine_02", BRASS, [(-74, 233, -159), (-41, 237, -142), (-17, 238, -179), (-51, 233, -197)], 8)
    m.plate("spine_02", HIDE, [(-66, 239, -164), (-44, 241, -152), (-27, 242, -176), (-49, 239, -187)], 5)


def paws(m, s, side):
    hand, curl = "hand." + side, "curl." + side
    m.loft(
        hand,
        ASH,
        [
            (s * 318, 372, -28, 48, 49, BOOT, blend("lower_arm." + side, hand, 0.45)),
            (s * 320, 389, 5, 79, 73, SMOKE),
            (s * 320, 394, 46, 96, 82, CREAM),
            (s * 321, 393, 94, 96, 79, DOWN),
            (s * 320, 398, 119, 83, 69, CREAM),
            (s * 320, 395, 132, 56, 42, SNOW),
        ],
        10,
    )
    for i in range(3):
        x = s * (264 + 53 * i)
        m.loft(
            curl,
            CREAM,
            [
                (x, 463, 17, 10, 14, INK),
                (x, 472, 36, 24, 16, DOWN),
                (x, 471, 75, 32, 28, CREAM, blend(hand, curl, 0.73)),
                (x, 456, 107, 29, 32, SNOW),
                (x, 434, 120, 23, 32, CREAM),
            ],
            7,
        )
        m.loft(
            curl,
            INK,
            [(x, 486, 53, 14, 13, SEAM), (x + s * 4, 498, 32, 12, 10, BOOT), (x + s * 7, 489, 17, 3, 4, INK)],
            4,
            axis=None,
        )
    m.ovoid(hand, DOWN, (s * 253, 391, 58), (40, 54, 51), 8, 4)


def tail(m):
    rows = []
    for j, (x, y, z, d, c) in enumerate(
        [
            (0, -107, -279, 36, BOOT),
            (0, -184, -278, 70, ASH),
            (0, -223, -271, 59, RED),
            (0, -246, -263, 55, INK),
            (0, -301, -252, 49, DUST),
            (0, -352, -239, 48, RED),
            (8, -388, -225, 48, INK),
            (21, -449, -204, 44, DUST),
            (45, -491, -190, 41, RED),
            (71, -529, -167, 39, INK),
            (92, -562, -130, 36, SMOKE),
            (113, -577, -104, 39, RED),
            (143, -586, -67, 35, INK),
            (154, -577, -45, 20, INK),
        ]
    ):
        w = "tail.01" if j < 4 else blend("tail.01", "tail.02", (j - 3) / 5) if j < 8 else "tail.02"
        rows.append((x, y, z, d, d, c, w))
    m.loft("tail.02", ASH, rows, 9, axis=None)


def accessories(arm):
    cap = Suit()
    cap.loft(
        "head",
        SEA,
        [
            (0, 2, 381, 133, 126, BOOT),
            (0, 0, 389, 161, 143, INK),
            (0, -4, 398, 163, 141, SEAM),
            (0, -9, 404, 161, 137, SEA),
            (3, -12, 427, 149, 127, CUFF),
            (9, -14, 437, 131, 111, TEAL),
            (13, -18, 442, 94, 81, CUFF),
        ],
        20,
    )
    cap.loft(
        "head",
        SEA,
        [
            (0, 78, 379, 83, 6, INK),
            (0, 138, 376, 130, 11, SEA),
            (0, 193, 373, 104, 8, CUFF),
            (0, 216, 368, 64, 5, TEAL),
        ],
        13,
        axis=Y,
    )
    cap.build(arm, "Cap")


def expressions(m, obj):
    def blink(p, r, s):
        p.y -= max(0, p.y - 210) * 1.67
        p.z = 226 + (p.z - 226) * 0.085 + (abs(p.x) - 108) * 0.12

    def squint(p, r, s):
        if r == "brow":
            p.z -= 14
        else:
            p.z = 220 + (p.z - 220) * 0.40 + (abs(p.x) - 112) * 0.21

    def grin(p, r, s):
        if r == "brow":
            p.z += 22
        elif r == "eye":
            p.y -= max(0, p.y - 209) * 1.58
            p.z = 245 + (p.z - 225) * 0.12 - ((abs(p.x) - 105) ** 2 / 131)
        else:
            p.z += 0.45 * abs(p.x) - 18
            p.y += 13 if r == "mouth" else 0

    def brace(p, r, s):
        if r == "brow":
            p.z += (abs(p.x) - 123) * 0.28
        elif r == "jaw":
            p.z += 8
            p.y += 6
        else:
            p.z -= 0.16 * abs(p.x)

    def roar(p, r, s):
        if r == "palate":
            p.z -= max(0, 104 - p.z) * 1.32
            p.y += 14
            p.x *= 1.02
        elif r in ("mouth", "jaw"):
            p.z -= max(0, p.y - 123) * 0.32
        else:
            p.z += max(0, p.y - 192) * 0.15

    def snarl(p, r, s):
        if r == "ear":
            p.x += s * (p.z - 321) * 0.29
            p.z -= max(0, p.z - 300) * 0.35
        elif r == "jowl":
            p.z += 18 if s > 0 else 3
        else:
            p.z += s * 5 + 12

    m.pose(obj, "blink", ["eye"], blink)
    m.pose(obj, "wince_squint", ["eye", "brow"], squint)
    m.pose(obj, "cheer_grin", ["mouth", "jowl", "eye", "brow"], grin)
    m.pose(obj, "brace_grimace", ["jaw", "mouth", "brow"], brace)
    m.pose(obj, "shout_open", ["nose", "mouth", "jaw", "palate", "jowl"], roar)
    m.pose(obj, "species_quirk", ["ear", "jowl", "nose"], snarl)


def sculpt(m):
    head(m)
    boiler_suit(m)
    start = len(m.points)
    legs(m, (RED, HIDE, BRASS))
    for p in m.points[start:]:
        a = min(1, max(0, (p.y - 313) / 116))
        y, z = p.y - 307, p.z + 382
        p.y -= a * (y * 0.48 - z * 0.70)
        p.z -= a * (y * 0.59 + z * 0.24 - 23)
    tail(m)
    for s, side in [(-1, "L"), (1, "R")]:
        sleeve(m, s, side, (INK, SMOKE, FIRE))
        paws(m, s, side)
    m.material("bare_metal")
    for s in (-1, 1):
        m.loft("spine_02", GLINT, [(s * 169, 180, -139, 29, 8), (s * 169, 180, -118, 30, 8)], 4, phase=0.785398)
