"""Shared pilot gear, cut to the seated cockpit rig."""

from mathutils import Vector
from surface import BOOT, BRASS, CUFF, HIDE, INK, SEA, SEAM, TEAL, X, Y, Z, blend


def legs(m, pads=(SEAM, SEA, TEAL)):
    trim, shell, mark = pads
    for s in (-1, 1):

        def leg(c, rows, axis=None, s=s):
            m.loft("pelvis", c, [(s * x, y, z, a, b, paint) for x, y, z, a, b, paint in rows], 10, axis=axis)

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
                (s * 181, 237, -298, 96, 65, trim),
                (s * 181, 232, -258, 91, 65, HIDE),
                (s * 179, 211, -230, 77, 55, trim),
                (s * 179, 200, -212, 57, 40, BOOT),
            ],
            10,
        )
        m.plate(
            "pelvis",
            shell,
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
            mark,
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
            axis=Vector((0, 1, -0.26)).normalized(),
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


def sleeve(m, s, side, cloth=(SEA, CUFF, TEAL)):
    shadow, middle, lit = cloth
    sh, arm, fore, hand = [part + "." + side for part in ("shoulder", "upper_arm", "lower_arm", "hand")]
    m.loft(
        sh,
        middle,
        [
            (s * 145, -23, -103, 74, 75, shadow, blend("spine_02", sh, 0.55)),
            (s * 210, -12, -88, 114, 106, lit, blend(sh, arm, 0.28)),
            (s * 259, 37, -83, 100, 96, middle, blend(sh, arm, 0.72)),
            (s * 277, 75, -90, 91, 93, shadow, arm),
            (s * 285, 92, -93, 103, 95, lit, arm),
            (s * 297, 130, -107, 79, 83, shadow, arm),
            (s * 311, 152, -121, 87, 90, middle, blend(arm, fore, 0.13)),
            (s * 337, 218, -131, 104, 98, middle, blend(arm, fore, 0.33)),
            (s * 343, 261, -114, 99, 91, shadow, blend(arm, fore, 0.68)),
            (s * 344, 298, -81, 86, 85, middle, blend(arm, fore, 0.84)),
            (s * 338, 322, -66, 86, 81, lit, fore),
            (s * 333, 338, -49, 73, 71, shadow, fore),
            (s * 326, 347, -28, 61, 62, middle, fore),
        ],
        10,
        axis=Vector((s * 0.57, 1, 0.04)).normalized(),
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


def glove(m, s, side):
    fore, hand, curl = [part + "." + side for part in ("lower_arm", "hand", "curl")]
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
