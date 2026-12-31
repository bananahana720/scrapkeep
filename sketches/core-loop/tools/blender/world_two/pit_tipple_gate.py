"""The Pit's rim gateway: an old timber tipple that straddles the haul road, 21 m between its posts and 11 m high.

Two frames one behind the other. Each stands on two round posts with a raker outside, carries a cap log that hangs over
both ends, and has corner braces of about 50 degrees. On the caps lie logs and planks, and on those a small head with a
rope wheel. The rope runs down beside the road to a winch. An empty bucket hangs at one side.

The road falls 12 degrees and the ground beside it drops away, so every leg runs on far under the model's floor.

One file, read by src/world/scene_set.gd: its head says what the names of the parts mean.
Godot's axes in every number: x across the road, y up, +z the way the ball rolls.

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/world_two/pit_tipple_gate.py -- [--out FOLDER] [--render FOLDER]
"""

import math
import os
import random
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _set_common import IRON, RUSTED, Part, at, beam, bent, common, join, render, shade, stand, tone

NAME = "pit_tipple_gate"
HALF = 10.5
CAP_OVER = 3.0
CAP_Y = 9.4
CAP_R = 0.52
POST_R = 0.48
BENTS = (-2.6, 2.6)
FALL = 0.212
# The left posts stand where the ground beside the road falls away.
DEEP = {-1: 13.0, 1: 2.2}
BRACE = 3.0
WHEEL_Y, WHEEL_R = 13.0, 1.5
# The winch stands on the windrow beside the road.
WINCH_X, WINCH_Y = HALF + 6.0, 1.4

LOG = (0.74, 0.75, 0.77)
DARK_LOG = (0.55, 0.55, 0.56)
CUT = (0.80, 0.70, 0.54)
ROPE = (0.30, 0.27, 0.25)


def ground(z):
    return -FALL * z


def log(p, a, b, r, rng, base=LOG, r2=None):
    """A round timber, a little thinner at its far end, with pale sawn ends."""
    a, b = Vector(a), Vector(b)
    lies = abs(b.y - a.y) < 0.5 * (b - a).length
    p.rod("canal_beam" if lies else "canal_timber", at(*a), at(*b), r, 14, tone(rng, base, 0.10), r2 or r * 0.93)
    way = (b - a).normalized() * 0.02
    for end, way_out, wide in ((a, -way, r), (b, way, r2 or r * 0.93)):
        p.rod("flat_paint", at(*end), at(*(end + way_out)), wide * 0.88, 14, tone(rng, CUT, 0.10))


def strap(p, x, y, z, r, rng):
    p.rod("sluice_iron", at(x, y - 0.09, z), at(x, y + 0.09, z), r + 0.03, 14, tone(rng, IRON, 0.15))


def post(n, side, z, rng):
    p = Part("post_%d" % n)
    x = side * HALF
    foot = ground(z) - DEEP[side]
    log(p, (x + side * 0.25, foot, z), (x, CAP_Y - CAP_R + 0.12, z), POST_R * 1.12, rng, LOG, POST_R)
    out = x + side * 4.4
    log(p, (out, foot, z), (x + side * 0.1, CAP_Y - 2.3, z), 0.34, rng, DARK_LOG)
    inner = x - side * (BRACE * 0.86)
    log(p, (x - side * 0.12, CAP_Y - CAP_R - BRACE, z), (inner, CAP_Y - CAP_R + 0.16, z), 0.27, rng, DARK_LOG)
    for y in (0.9 + ground(z), CAP_Y - CAP_R - BRACE + 0.1, CAP_Y - CAP_R - 0.35):
        strap(p, x + side * 0.06, y, z, POST_R * 1.08, rng)
    return p


def head(p, rng):
    """Four leaning legs on the deck and the wheel between them."""
    top, foot = WHEEL_Y + 0.1, CAP_Y + 1.3
    for s in (-1, 1):
        for z in (-1, 1):
            beam(p, (s * 1.9, foot, z * 0.95), (s * 0.35, top, z * 0.62), 0.30, 0.30, rng, LOG)
        beam(p, (s * 1.32, foot + 1.15, -0.82), (s * 1.32, foot + 1.15, 0.82), 0.18, 0.18, rng, DARK_LOG)
    for z in (-0.62, 0.62):
        beam(p, (-0.95, top + 0.12, z), (0.95, top + 0.12, z), 0.30, 0.26, rng, LOG)
        beam(p, (-1.5, foot + 0.95, z * 1.4), (1.5, foot + 0.95, z * 1.4), 0.18, 0.18, rng, DARK_LOG)
    p.rod("sluice_iron", at(0, WHEEL_Y, -0.85), at(0, WHEEL_Y, 0.85), 0.11, 10, IRON)
    steps = 28
    for k in range(steps):
        a, b = math.tau * k / steps, math.tau * (k + 1) / steps
        for r, thick, wide, z in ((WHEEL_R, 0.10, 0.10, -0.16), (WHEEL_R, 0.10, 0.10, 0.16), (WHEEL_R - 0.08, 0.09, 0.36, 0.0)):
            p.beam("sluice_iron", at(r * math.cos(a), WHEEL_Y + r * math.sin(a), z), at(r * math.cos(b), WHEEL_Y + r * math.sin(b), z), thick, wide, color=shade(RUSTED, 0.85))
    for k in range(8):
        a = math.tau * k / 8 + 0.2
        p.rod("sluice_iron", at(0, WHEEL_Y, 0), at((WHEEL_R - 0.1) * math.cos(a), WHEEL_Y + (WHEEL_R - 0.1) * math.sin(a), 0), 0.055, 6, IRON)


def roof(rng):
    p = Part("roof_0")
    for z in BENTS:
        log(p, (-HALF - CAP_OVER, CAP_Y, z), (HALF + CAP_OVER, CAP_Y + 0.05, z), CAP_R, rng)
    for z, x0, x1 in ((-2.6, -6.6, 5.9), (2.6, -5.4, 7.0)):
        log(p, (x0, CAP_Y + CAP_R + 0.34, z), (x1, CAP_Y + CAP_R + 0.34, z), 0.36, rng, DARK_LOG)
    for k in range(9):
        x = -HALF + 1.4 + k * 2.33 + rng.uniform(-0.12, 0.12)
        if abs(x) > 4.7:
            continue
        log(p, (x, CAP_Y + 1.33, -3.3 - rng.uniform(0, 0.3)), (x, CAP_Y + 1.33, 3.3 + rng.uniform(0, 0.3)), 0.15, rng, DARK_LOG)
    for k in range(9):
        z = -2.35 + k * 0.58
        if k in (1, 7):
            continue
        beam(p, (-4.3 + rng.uniform(-0.3, 0.3), CAP_Y + 1.53, z), (4.3 + rng.uniform(-0.3, 0.3), CAP_Y + 1.53, z), 0.50, 0.10, rng, LOG)
    head(p, rng)
    # Cross ties between the two frames, over the posts.
    for side in (-1, 1):
        log(p, (side * (HALF - 0.75), CAP_Y - CAP_R - 0.12, -3.5), (side * (HALF - 0.75), CAP_Y - CAP_R - 0.12, 3.5), 0.24, rng, DARK_LOG)
        for z in BENTS:
            for turn in range(3):
                x = side * HALF + (turn - 1) * 0.16
                p.rod("sluice_iron", at(x - 0.04, CAP_Y, z), at(x + 0.04, CAP_Y, z), CAP_R + 0.03, 14, shade(IRON, 0.8))
    return p


def tie(n, side, rng):
    """A cross of timber between the two posts of one side."""
    p = Part("board_%d" % n)
    x = side * (HALF + 0.5)
    for a, b in ((-1, 1), (1, -1)):
        beam(p, (x + a * 0.12, 1.2 + ground(a * 2.6), a * 2.6), (x + a * 0.12, 7.0, b * 2.6), 0.16, 0.26, rng, DARK_LOG)
    beam(p, (x, 7.2, -3.1), (x, 7.2, 3.1), 0.20, 0.30, rng, LOG)
    return p


def rope(rng):
    """From the wheel over the deck's edge to the drum, tight."""
    p = Part("chain_0")
    x, z = WINCH_X, 1.0
    bent(p, [at(0.3, WHEEL_Y + WHEEL_R - 0.05, 0), at(x - 0.25, WINCH_Y + ground(z) + 1.95, 0.0)], 0.035, ROPE, 6)
    return p


def winch(rng):
    p = Part("thing_0")
    x, y = WINCH_X, WINCH_Y
    for z in (-1.15, 1.15):
        beam(p, (x - 1.5, y + ground(z) + 0.05, z), (x + 1.5, y + ground(z) + 0.05, z), 0.36, 0.70, rng, DARK_LOG)
        for s in (-1, 1):
            beam(p, (x + s * 0.85, y + ground(z) + 0.2, z), (x, y + 1.6, z), 0.24, 0.24, rng, LOG)
        p.rod("canal_timber", at(x, y + 1.3, z * 0.74 - 0.06), at(x, y + 1.3, z * 0.74 + 0.06), 0.88, 20, tone(rng))
    p.rod("sluice_iron", at(x, y + 1.3, -1.5), at(x, y + 1.3, 1.5), 0.08, 8, IRON)
    for k in range(11):
        z = -0.7 + k * 0.14
        p.rod("sluice_iron", at(x, y + 1.3, z - 0.065), at(x, y + 1.3, z + 0.065), 0.50 + 0.02 * (k % 2), 16, tone(rng, ROPE, 0.12))
    return p


def bucket():
    """An empty ore bucket on its rope, over the shoulder and never over the road."""
    p, x, top = Part("hook_1"), -HALF + 1.9, CAP_Y - CAP_R
    p.rod("sluice_iron", at(x, top, -2.6), at(x, 6.3, -2.6), 0.03, 6, ROPE)
    p.cyl("sluice_iron", 0.50, 0.66, 1.1, 14, at(x, 4.95, -2.6), color=IRON, caps=False)
    p.cyl("sluice_iron", 0.47, 0.62, 1.08, 14, at(x, 4.97, -2.6), color=shade(IRON, 0.7), caps=False)
    p.rod("sluice_iron", at(x, 4.40, -2.6), at(x, 4.46, -2.6), 0.50, 14, IRON)
    p.ring("sluice_iron", 0.63, 0.70, 0.10, 14, at(x, 5.48, -2.6), color=shade(IRON, 0.9))
    for s in (-1, 1):
        p.rod("sluice_iron", at(x + s * 0.64, 5.48, -2.6), at(x, 6.35, -2.6), 0.03, 6, IRON)
    return p, at(x, top, -2.6)


VIEWS = (("front", (0.3, 5.5, 36), (0, 6.0, 0), 34), ("three", (24, 9, 26), (0, 5.5, 0), 32), ("side", (36, 8, 10), (0, 5, 0), 34))


def build():
    common.reset()
    root = common.empty("PitTippleGate")
    rng = random.Random(1942)
    posts = [post(n, side, z, rng) for n, (side, z) in enumerate((s, z) for s in (-1, 1) for z in BENTS)]
    kibble, tied = bucket()
    still = [stand(p, root) for p in [*posts, roof(rng), tie(0, -1, rng), tie(1, 1, rng), rope(rng), winch(rng)]]
    stand(kibble, root, tied)
    whole = join("whole", still, root)
    return root, still, whole


def main():
    opts = common.args()
    root, still, whole = build()
    folder = opts["out"] or os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../assets/models/world_two")
    common.export(root, os.path.join(folder, NAME + ".glb"))
    print("whole", common.tris(whole), "all", common.tri_total(root))
    if opts["render"]:
        render(opts["render"], still, VIEWS)


main()
