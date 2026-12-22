"""What the builders left in the Dam's slot: a cableway with its hook, and a lantern somebody still lights.

canal_slot_hook   a wire 63 m long from rock to rock, a carriage at its middle, a hook block hung below it
canal_slot_lamp   a timber post with an iron arm and a storm lantern, and the box its keeper sits on

The hook's pivot is the middle of the line between the wire's two ends, x along the wire; the empty "bite_0"
marks where a grapple takes hold. The lamp's pivot is the floor at the post's foot, its arm towards -z.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_slot_rig.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import V, g, kit, mix, noise, shade  # noqa: E402
import common  # noqa: E402

RECIPE = "canal_slot_rig.py"
common.SLOTS["lamp"] = {"color": "ffb052", "emit": 5.0, "rough": 0.3}
SPAN = 31.5
DIP = 3.4
YELLOW = "ffcf3a"
WIRE = "6a6560"
HOOK_Y = -9.0


def wire_y(x):
    """The loaded wire: two nearly straight runs that meet at the carriage."""
    t = abs(x) / SPAN
    return -DIP * (1.0 - t) - 0.5 * math.sin(math.pi * t)


def cheeks(b, y0, y1, half, colour, edge):
    """Two plates with rounded corners, z apart, that hold a sheave between them."""
    cut = 0.3 * half
    outline = [(-half + cut, y0), (half - cut, y0), (half, y0 + cut), (half, y1 - cut), (half - cut, y1),
               (-half + cut, y1), (-half, y1 - cut), (-half, y0 + cut)]
    for z in (-0.3, 0.3):
        c.loft(b, "sluice_iron", [[V(x, y, z - 0.05) for x, y in outline], [V(x, y, z + 0.05) for x, y in outline]],
               lambda seg, _k: colour if seg != 0 else edge)


def sheave(b, y, r):
    """A grooved wheel on an axle that both cheeks carry."""
    b.tube("sluice_iron", [V(0, y, -0.4), V(0, y, 0.4)], 0.09, 8, c.IRON_DARK)
    b.lathe("sluice_iron", (0, y, 0), [(0.0, -0.17), (r, -0.17), (r * 0.8, 0.0), (r, 0.17), (0.0, 0.17)], 16, c.IRON_DARK, rot=(90, 0, 0))
    for z in (-0.38, 0.38):
        b.bolt("sluice_iron", (0, y, z), (0, 0, math.copysign(1, z)), 0.16, c.IRON_EDGE, h=0.08)


def hook():
    root = kit.node("CanalSlotHookModel")
    b = c.Build("SlotHook")
    path = [V(-SPAN + 2.0 * SPAN * i / 28.0, 0, 0) for i in range(29)]
    b.tube("sluice_iron", [V(p.x, wire_y(p.x), 0) for p in path], 0.09, 6, WIRE)
    for s in (-1, 1):
        # The block of concrete the wire is made fast in, half in the rock.
        c.slab(b, "dam_concrete", (s * SPAN - 1.1, -1.1, -1.0), (s * SPAN + 1.1, 0.9, 1.0), c.CONCRETE, chamfer=0.12, edge=c.CONCRETE_EDGE)
        face = s * (SPAN - 1.1)
        c.slab(b, "sluice_iron", (min(face, face - s * 0.09), -0.75, -0.55), (max(face, face - s * 0.09), 0.45, 0.55), c.IRON, chamfer=0.03, edge=c.IRON_EDGE)
        for y in (-0.6, 0.3):
            for z in (-0.4, 0.4):
                b.bolt("sluice_iron", (face - s * 0.09, y, z), (-s, 0, 0), 0.09, c.IRON_EDGE, h=0.06)
        b.tube("sluice_iron", [V(s * (SPAN - 3.6), wire_y(SPAN - 3.6), 0), V(s * (SPAN - 2.2), wire_y(SPAN - 2.2), 0)], 0.2, 8, c.RUST)
    top = wire_y(0.0)
    cheeks(b, top - 0.75, top + 0.55, 0.62, c.IRON, c.IRON_EDGE)
    sheave(b, top - 0.28, 0.34)
    # Two falls of rope down to the hook block.
    for s in (-1, 1):
        b.tube("sluice_iron", [V(s * 0.3, top - 0.28, 0), V(s * 0.4, HOOK_Y + 2.2, 0)], 0.055, 6, WIRE)
    cheeks(b, HOOK_Y + 1.15, HOOK_Y + 2.85, 0.78, YELLOW, "ffe79a")
    sheave(b, HOOK_Y + 2.2, 0.46)
    for z in (-1, 1):
        for k in range(2):
            x = -0.36 + 0.5 * k
            c.stroke(b, "sluice_iron", [(x - 0.2, HOOK_Y + 1.25, z * 0.35), (x + 0.22, HOOK_Y + 1.72, z * 0.35)], 0.17, (0, 0, z), c.PAINT_BLACK, key=("bar", k, z), wear=0.45)
    b.tube("sluice_iron", [V(0, HOOK_Y + 1.36, -0.4), V(0, HOOK_Y + 1.36, 0.4)], 0.17, 8, c.IRON_DARK)
    b.tube("sluice_iron", [V(0, HOOK_Y + 1.3, 0), V(0, HOOK_Y + 0.85, 0)], 0.24, 10, c.IRON_EDGE)
    bend, radii = [V(0, HOOK_Y + 0.95, 0), V(0, HOOK_Y + 0.72, 0)], [0.2, 0.22]
    for i in range(11):
        a = math.radians(80.0 - 27.0 * i)
        bend.append(V(0.78 * math.cos(a) - 0.05, HOOK_Y + 0.78 * math.sin(a), 0))
        radii.append(0.24 if i < 8 else 0.24 - 0.05 * (i - 7))
    b.tube("sluice_iron", bend, radii, 10, c.IRON_EDGE, color_at=lambda i: mix(c.IRON_EDGE, c.RUST, 0.6 * noise("hook", i)))
    b.done(parent=root)
    kit.node("bite_0", (0, HOOK_Y, 0), root)
    c.ship(root, "canal_slot_hook", "park_large", RECIPE,
           "A loaded wire between two concrete blocks, a two-wheel carriage and a yellow hook block; nothing to run into",
           "middle of the line between the wire's ends; x along the wire; bite_0 at the hook")


def lamp():
    root = kit.node("CanalSlotLampModel")
    b = c.Build("SlotLamp")
    tones = [mix(c.TIMBER, c.TIMBER_DARK, noise("post", i)) for i in range(4)]
    rings = [[V(sx * w + 0.03 * y, y, sz * w) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
             for y, w in ((-0.6, 0.17), (0.5, 0.17), (2.2, 0.16), (3.9, 0.14))]
    c.loft(b, "canal_timber", rings, lambda seg, _k: c.TIMBER_END if seg in (-1, 3) else mix(tones[seg], c.TIMBER_WET, 0.5 if seg == 0 else 0.0))
    arm = [V(0.1, 3.3, 0.1), V(0.1, 3.62, -0.5), V(0.1, 3.7, -1.2), V(0.1, 3.52, -1.35)]
    b.tube("sluice_iron", arm, 0.05, 8, c.IRON)
    b.tube("sluice_iron", [V(0.08, 2.6, -0.1), V(0.1, 3.6, -0.75)], 0.04, 6, c.IRON)
    for y in (2.6, 3.3):
        c.slab(b, "sluice_iron", (-0.12, y - 0.12, -0.22), (0.3, y + 0.12, -0.13), c.IRON, chamfer=0.02, edge=c.IRON_EDGE)
    x, z, y = 0.1, -1.35, 2.62
    b.tube("sluice_iron", [V(x, 3.52, z), V(x, y + 0.72, z)], 0.025, 6, c.IRON_EDGE)
    b.lathe("sluice_iron", (x, y, z), [(0.0, 0.74), (0.12, 0.72), (0.17, 0.58), (0.36, 0.44), (0.36, 0.38), (0.0, 0.38)][::-1], 12, c.RUST)
    b.lathe("sluice_iron", (x, y, z), [(0.0, -0.44), (0.3, -0.44), (0.32, -0.3), (0.26, -0.24), (0.0, -0.24)], 12, c.RUST_DARK)
    b.lathe("lamp", (x, y, z), [(0.0, -0.24), (0.2, -0.24), (0.27, 0.04), (0.2, 0.38), (0.0, 0.38)], 12, "ffffff")
    for k in range(4):
        a = math.pi * (0.25 + 0.5 * k)
        b.tube("sluice_iron", [V(x + r * math.cos(a), y + h, z + r * math.sin(a)) for r, h in ((0.29, -0.3), (0.33, 0.04), (0.29, 0.4))], 0.022, 5, c.IRON_EDGE)
    c.slab(b, "canal_timber", (0.55, -0.6, -0.75), (1.45, 0.62, 0.05), c.TIMBER_DRY, chamfer=0.03, edge=c.TIMBER_END)
    c.slab(b, "canal_timber", (0.5, 0.62, -0.8), (1.5, 0.7, 0.1), c.TIMBER, chamfer=0.02, edge=c.TIMBER_END)
    b.lathe("sluice_iron", (1.2, 0.7, -0.45), [(0.0, 0.0), (0.09, 0.0), (0.1, 0.2), (0.085, 0.2), (0.08, 0.03), (0.0, 0.03)], 10, c.IRON_EDGE)
    flame = V(x, y, z)

    def lit(at, colour):
        glow = 1.0 / (1.0 + (at - flame).length_squared * 0.45)
        return tuple(v + glow * w * 0.9 for v, w in zip(colour, (1.0, 0.55, 0.16)))
    b.tint([f for f in b.bm.faces if (f.calc_center_median() - g(flame)).length > 0.6], lit)
    b.done(parent=root)
    c.ship(root, "canal_slot_lamp", "park_large", RECIPE,
           "A leaning post with an iron arm, a lit storm lantern, a box to sit on and a tin mug; nothing to run into",
           "floor at the post's foot; the arm towards -z")


hook()
lamp()
