"""Spillway intake and cable eye. Run blender -b -t 4 -P tools/blender/park/intake.py from core-loop."""

import json
import sys
from math import cos, sin, tau
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent)]
from dam_dressing import (
    BUDGETS,
    DETAIL_TRIS,
    SKETCH,
    C,
    Out,
    box_solid,
    convex_solid,
    export_one,
    rod_solid,
)

NAME = "intake_headworks"
INK, IRON = "1d282f", "49545a"
PAINT, RUST, SUN = "e56532", "96472c", "ffc35b"
POOL, OXIDE, WINDOW = "45c1bf", "296a72", "112e3c"
CAST, WEATHER, CHALK = "edd3a3", "ba8e6a", "fff1c6"
GLOW = "95fff2"


def block(out, color, x, y, z, w, h, d, slot="steel"):
    box_solid(out, slot, (x - w / 2, y - h / 2, z - d / 2), (x + w / 2, y + h / 2, z + d / 2), C(color))


def shaft(out, color, a, b, r, sides=10, slot="steel"):
    rod_solid(out, slot, a, b, r, C(color), sides)


def chamfer(out, color, x, z, bottom, top, w, d, loss=0.0, slot="enamel"):
    """Battered, eight-sided poured foundations. Centre and cornice line match the ride hull."""
    pts = []
    for y, step in ((bottom, 0.0), (top, loss)):
        u, v = w / 2 - step, d / 2 - step
        c = min(0.78, u / 3, v / 3)
        ring = [(-u, -v + c), (-u + c, -v), (u - c, -v), (u, -v + c), (u, v - c), (u - c, v), (-u + c, v), (-u, v - c)]
        pts.extend((x + a, y, z + b) for a, b in ring)
    faces = [(j, (j + 1) % 8, 8 + (j + 1) % 8, j + 8) for j in range(8)]
    convex_solid(out, slot, pts, faces + [tuple(range(8)), tuple(range(8, 16))], C(color))


def skin(out, color, x, y, z, w, h, side=1):
    u, v = w / 2, h / 2
    pts = [(x - u, y - v, z), (x - u, y + v, z), (x + u, y + v, z), (x + u, y - v, z)]
    out.add("steel", pts if side < 0 else pts[::-1], C(color), False)


def bearing(base, x, y, z, r, face, detail):
    for radius, offset, color in (
        (1, 0, INK),
        (0.94, 0.10, PAINT),
        (0.82, 0.22, SUN),
        (0.75, 0.26, OXIDE),
        (0.62, 0.32, WINDOW),
    ):
        shaft(base, color, (x, y, z), (x, y, z + face * (0.24 + offset)), radius * r, 20)
    for k in range(8):
        a = k * tau / 8
        u, v = r * cos(a), r * sin(a)
        shaft(
            base,
            POOL,
            (x + u * 0.17, y + v * 0.17, z + face * 0.50),
            (x + u * 0.73, y + v * 0.73, z + face * 0.50),
            r * 0.068,
            5,
        )
        shaft(
            detail,
            CHALK,
            (x + u * 0.89, y + v * 0.89, z + face * 0.35),
            (x + u * 0.89, y + v * 0.89, z + face * 0.47),
            r * 0.046,
            5,
        )
    shaft(base, SUN, (x, y, z + face * 0.48), (x, y, z + face * 0.88), r * 0.29, 12)
    shaft(base, GLOW, (x, y, z + face * 0.86), (x, y, z + face * 0.94), r * 0.20, 12)


def cable_eye(base, hull, detail):
    """Exposed hoist between the piers. The rim, bore and hub share a collision barrel."""
    for out, slot in ((base, "steel"), (hull, "col")):
        shaft(out, INK, (0, 19.33, -2.52), (0, 19.33, 2.52), 1.89, 16, slot)
        block(out, INK, 0, 20.87, 0, 2.6, 1.54, 4.4, slot)
    for side in (-1, 1):
        z = 2.51 * side
        for r, h, c in (
            (1.85, 0.08, CHALK),
            (1.58, 0.15, SUN),
            (1.37, 0.25, INK),
            (0.91, 0.31, POOL),
            (0.62, 0.38, WINDOW),
            (0.39, 0.47, CHALK),
        ):
            shaft(base, c, (0, 19.33, z), (0, 19.33, z + h * side), r, 16, "enamel" if c in (POOL, CHALK) else "steel")
        for hand in (-1, 1):
            for color, y in ((INK, 21.53), (SUN, 21.77), (CHALK, 22.08)):
                shaft(base, color, (hand * 1.15, y, 2.9 * side), (hand * 3.7, y + 0.56, 2.9 * side), 0.14, 6)
            shaft(detail, IRON, (hand * 1.83, 18.5, z), (hand * 1.83, 21.18, z), 0.13, 6)


def intake():
    base = Out(BUDGETS["park_large"]["tris"])
    near, close, col = Out(DETAIL_TRIS), Out(DETAIL_TRIS), Out(900)
    for side in (-1, 1):
        x = side * 15
        # Deep apron, stepped shoulders and a narrow shaft leave the central bowl open.
        for out, slot in ((base, "enamel"), (col, "col")):
            chamfer(out, WEATHER, x, 0, -2, 5, 9, 10, 1.2, slot)
            chamfer(out, CAST, x, 0, 5, 25.4, 6.7, 7.9, 0.40, slot)
            chamfer(out, OXIDE, x, 0, 25.4, 27, 7.6, 8.4, 0, slot)
        for y, w, d, color, h in (
            (4.4, 7.8, 8.9, RUST, 0.45),
            (4.9, 7.6, 8.8, PAINT, 0.55),
            (5.28, 7.35, 8.25, CHALK, 0.24),
            (17.8, 6.5, 7.6, WEATHER, 0.33),
            (24.8, 7.0, 7.9, CHALK, 0.63),
            (25.35, 7.7, 8.5, INK, 0.36),
            (27.1, 7.9, 8.75, SUN, 0.26),
        ):
            chamfer(
                base,
                color,
                x,
                0,
                y - h / 2,
                y + h / 2,
                w,
                d,
                0,
                "steel" if color in (RUST, PAINT, INK, SUN) else "enamel",
            )
        for face in (-1, 1):
            block(base, IRON, x, 14.9, face * 3.82, 4.1, 18.78, 0.5)
            block(base, OXIDE, x, 15.0, face * 4.09, 3.53, 18, 0.15)
            for k in (-1, 1):
                block(base, POOL, x + k * 1.71, 15.05, face * 4.2, 0.27, 18.2, 0.34)
                block(base, CHALK, x + k * 1.47, 17.7, face * 4.18, 0.13, 10.0, 0.11)
            block(base, INK, x, 11.96, face * 4.22, 2.46, 11.87, 0.18)
            for k in range(6):
                block(base, IRON if k % 2 else OXIDE, x, 7.05 + k * 1.81, face * 4.40, 2.28, 1.45, 0.4)
                skin(near, POOL, x, 7.72 + k * 1.81, face * 4.61, 2.22, 0.115, face)
            # Enamel depth marks on the apron, readable from either bank.
            for k in range(9):
                j = (k % 4) == 0
                skin(
                    close,
                    CHALK,
                    x + side * (1.63 if j else 1.77),
                    6.62 + k * 0.77,
                    face * 4.39,
                    0.62 if j else 0.35,
                    0.10,
                    face,
                )
            bearing(base, x, 20.7, face * 4.19, 2.35, face, close)
        outer = x + side * 3.32
        # The standpipe has no collider: it pinned a ball in the gap between the leg and the canal wall.
        shaft(base, RUST, (outer, -2, 0), (outer, 27, 0), 1.24, 12)
        for y in (3.8, 8.7, 13.6, 18.5, 23.4, 26.6):
            shaft(base, PAINT, (outer, y - 0.16, 0), (outer, y + 0.16, 0), 1.43, 12)
        for k in (-1, 1):
            # Expansion joints beside the lower gauge steps.
            for level in (5.63, 10.6, 17.8, 24.38):
                block(near, OXIDE, x + side * 3.11, level, k * 2.42, 0.63, 0.17, 1.68)
            for mark in range(6):
                t = (mark * 13 + 7 * k) % 9
                skin(near, RUST, x - side * (1.85 + t * 0.072), 23.77 - t * 0.069, k * 4.18, 0.08, 0.15 + 0.22 * t, k)
        # Braced corner below the raised conduit.
        for z in (-1.94, 1.94):
            shaft(base, RUST, (x - side * 2.3, 14.5, z), (side * 5.8, 21.5, z), 0.77, 6)
            shaft(base, SUN, (x - side * 2.9, 14.5, z), (side * 5.8, 20.9, z), 0.19, 6)
            shaft(col, INK, (x - side * 2.3, 14.5, z), (side * 5.8, 21.5, z), 0.78, 6, "col")
        roof = 35.7 if side == -1 else 30.4
        block(base, WINDOW, x, (27.1 + roof) * 0.5, 0, 5.55, roof - 27.1, 6.0)
        block(col, INK, x, (27 + roof) * 0.5, 0, 5.6, roof - 27, 6.1, "col")
        for i in (-1, 1):
            for j in (-1, 1):
                block(base, PAINT, x + 2.65 * i, (27.1 + roof) * 0.5, 2.95 * j, 0.62, roof - 27.1, 0.6)
            for k in (-1, 0, 1):
                block(base, IRON, x + 1.22 * k, roof - 1.61, i * 3.03, 0.14, 3.04, 0.27)
                skin(near, "ec9944" if k == 1 else "6ab8b6", x + (k + 0.5) * 1.22, roof - 1.05, i * 3.02, 1.06, 1.6, i)
        if side == -1:
            block(base, POOL, x, 29.61, 0, 5.74, 4.9, 6.35)
            for i in (-1, 1):
                for k in range(6):
                    block(base, IRON, x, 28 + k * 0.64, 3.22 * i, 4.38, 0.38, 0.26)
            shaft(base, IRON, (x + 2, roof, 0), (x + 2, roof + 7.9, 0), 0.125, 6)
            for k in (0, 1, 2):
                block(base, PAINT, x + 2, roof + 4.6 + k * 1.48, 0, 3.9 - k * 0.83, 0.15, 0.18)
        for y, color, width, h in (
            (roof - 2.8, PAINT, 6.55, 0.4),
            (roof, INK, 7.55, 0.55),
            (roof + 0.52, POOL, 6.86, 0.55),
            (roof + 1.14, OXIDE, 5.35, 0.7),
        ):
            chamfer(base, color, x, 0, y - h * 0.5, y + h * 0.5, width, width + 0.51, 0.08, "steel")
    # Service bridge, the load-bearing pipe and its hoop ties.
    block(base, INK, 0, 21.16, 0, 26.0, 0.68, 5.38)
    block(base, RUST, 0, 21.74, 0, 25.0, 0.64, 5.1)
    shaft(base, POOL, (-12.2, 23.3, 0), (12.2, 23.3, 0), 1.57, 14)
    for x in range(-10, 11, 5):
        shaft(base, OXIDE, (x - 0.23, 23.30, 0), (x + 0.23, 23.30, 0), 1.79, 14)
        shaft(near, SUN, (x - 0.06, 23.30, 0), (x + 0.06, 23.30, 0), 1.82, 12)
    block(col, INK, 0, 22.9, 0, 25.5, 4.12, 5.28, "col")
    for side in (-1, 1):
        z = side * 2.68
        block(base, PAINT, 0, 22.03, z, 23.9, 0.23, 0.22)
        block(base, SUN, 0, 21.34, z, 23.9, 0.12, 0.18)
        for k in range(-6, 7):
            block(base, INK, k * 1.85, 22.61, z, 0.14, 1.36, 0.18)
            block(near, IRON, k * 1.85, 21.61, z, 0.23, 0.95, 0.19)
            for dy in (21.3, 21.91):
                skin(close, CHALK, k * 1.85, dy, z + side * 0.119, 0.12, 0.13, side)
        block(base, SUN, 0, 23.26, z, 23.5, 0.18, 0.18)
        block(near, IRON, 0, 22.65, z, 23.5, 0.09, 0.12)
    cable_eye(base, col, near)
    return base, col, near, close


def build():
    base, hull, near, close = intake()
    registry = []
    for i, shell in enumerate((base, near, close)):
        name = NAME + (f"_detail{i}" if i else "")
        budget = "detail" if i else "park_large"
        nodes = [(name, [shell], True)]
        if not i:
            nodes.append((name + "-col", [hull], False))
        path = Path("assets/models/park") / (name + ".glb")
        stats = export_one(SKETCH / path, name, nodes)
        print(name, stats["triangles"], "tris", stats["primitives"], "primitives")
        cap = BUDGETS[budget]
        assert (
            stats["triangles"] <= shell.cap and stats["vertices"] <= cap["verts"] and stats["primitives"] <= cap["draws"]
        )
        bounds = stats["bounds"]
        bounds["size"] = [round(b - a, 4) for a, b in zip(bounds["min"], bounds["max"])]
        registry.append(
            {
                "id": name,
                "path": "res://" + str(path),
                "class": budget,
                "ships": True,
                "loader": "src/world/park/park_recipes.gd place_parts",
                "provenance": {
                    "recipe": "tools/blender/park/intake.py",
                    "notes": "Spillway intake on the Top Shelf drop. The hoist spans the worn lane.",
                },
                "bounds": bounds,
            }
        )
    (SKETCH / "assets/registry.d/park_intake.json").write_text(json.dumps({"assets": registry}, indent=1) + "\n")


if __name__ == "__main__":
    build()
