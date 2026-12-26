"""The instruments of the display. One function per part; each returns (width, height, pixels a unit, lamp)."""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *  # noqa: E402,F403
import bpy  # noqa: E402

ART = os.environ.get("BAKE_ART", ".")
BRASS = ((0.80, 0.50, 0.19), (0.10, 0.055, 0.025))
STEEL = ((0.55, 0.55, 0.53), (0.09, 0.07, 0.055))
COPPER = ((0.80, 0.36, 0.20), (0.09, 0.05, 0.035))
CREAM = (0.80, 0.72, 0.55)
BLACK = (0.022, 0.024, 0.024)
OXIDE = (0.26, 0.062, 0.030)
TEAL = (0.045, 0.21, 0.20)
# The dial's slot, shared with gauge.gdshader.
SLOT = (0.27, 0.775)
SWEEP = 135.0


def mats():
    random.seed(4)
    return {
        "brass": metal("brass", *BRASS), "steel": metal("steel", *STEEL, rough=0.34, seed=2.0),
        "copper": metal("copper", *COPPER, seed=4.0), "black": paint("black", BLACK, chips=0.55, rough=0.36, seed=1.0),
        "cream": paint("cream", CREAM, chips=0.7, rough=0.25, seed=3.0), "oxide": paint("oxide", OXIDE, chips=0.75, rough=0.42, gloss=0.2, seed=6.0),
        "teal": paint("teal", TEAL, chips=0.6, seed=8.0), "dark": plain("dark", (0.006, 0.006, 0.006), 0.8),
        "sheen": glass_sheen(),
    }


def slot_loop():
    a, b = math.radians(90 - SWEEP), math.radians(90 + SWEEP)
    return circle(SLOT[1], 90, start=a, end=b) + circle(SLOT[0], 90, start=b, end=a)


def gauge_body(m):
    dial = printed("dial", os.path.join(ART, "dial.png"), 0.42)
    lathe([(1.0, -0.30), (1.0, 0.02), (0.985, 0.10), (0.94, 0.145), (0.90, 0.15), (0.875, 0.125), (0.865, 0.06), (0.835, 0.03),
           (0.825, -0.10), (0.825, -0.16)], m["brass"], seg=160)
    # A knurled ring, as on a bezel that is screwed off by hand.
    for i in range(96):
        a = math.tau * i / 96
        box((0.03, 0.022, 0.12), (math.cos(a) * 1.0, math.sin(a) * 1.0, -0.06), m["brass"], 0.006, (0, 0, a))
    ob = plate(circle(0.84, 128), 0.03, (0, 0, -0.13), dial, 0.004, (slot_loop(),))
    ob.data.materials[0] = dial
    lathe([(0.84, -0.26), (0.0001, -0.26)], m["dark"])
    for i in range(3):
        a = math.radians(90 + 120 * i + 60)
        screw((math.cos(a) * 0.925, math.sin(a) * 0.925, 0.135), 0.042, m["steel"], m["dark"])
    return 2.2, 2.2, 232.727, lambda: [point((x, 0.30, 0.34), 7.0, 0.12, (1.0, 0.80, 0.52)) for x in (-0.45, 0.45)]


def gauge_plates(m):
    for i in range(6):
        mid = math.radians(90 - 60 * i - 30)
        a, b = mid - math.radians(27), mid + math.radians(27)
        plate(circle(1.27, 24, start=a, end=b) + circle(1.04, 24, start=b, end=a), 0.07, (0, 0, 0.03), m["steel"] if i % 3 else m["oxide"], 0.022)
        for off in (-0.33, 0.33):
            hexbolt((math.cos(mid + off) * 1.155, math.sin(mid + off) * 1.155, 0.085), 0.048, m["brass"])
    return 2.64, 2.64, 193.939, None


def gauge_glass(m):
    lathe([(0.84, 0.0), (0.74, 0.065), (0.58, 0.125), (0.38, 0.165), (0.18, 0.185), (0.0001, 0.19)], m["sheen"], seg=128)
    return 2.2, 2.2, 116.3636, None


def tube_body(m):
    # A soldered housing: dark back plate, two posts, a hood that keeps the sun off the glass.
    plate(rounded(0.92, 1.62, 0.14, (0, 0.06)), 0.06, (0, 0, -0.42), m["black"], 0.02)
    for x in (-0.43, 0.43):
        lathe([(0.045, -0.72), (0.045, 0.78)], m["brass"], (x, 0.03, -0.05), 24, "Y")
        for y in (-0.60, 0.80):
            lathe([(0.07, -0.05), (0.07, 0.05), (0.03, 0.08), (0.0001, 0.08)], m["brass"], (x, y, -0.05), 24, "Y")
    lathe([(0.36, 0.0), (0.42, 0.0), (0.42, 0.10), (0.38, 0.14), (0.38, 0.24), (0.33, 0.27), (0.0001, 0.27)], m["brass"], (0, -0.80, -0.05), 64, "Y")
    lathe([(0.0001, 0.20), (0.20, 0.19), (0.34, 0.11), (0.37, 0.0), (0.33, 0.0)], m["copper"], (0, 0.70, -0.05), 64, "Y")
    # Inside: the anode card, its frame, the getter's mirror at the top and a lead on each side.
    plate(rounded(0.50, 1.10, 0.05, (0, 0.06)), 0.02, (0, 0, -0.16), plain("card", (0.012, 0.014, 0.015), 0.5), 0.004)
    for x in (-0.275, 0.275):
        wire([(x, -0.55, -0.08), (x, 0.1, -0.08), (x, 0.64, -0.08)], 0.012, m["steel"])
    for y in (-0.52, 0.63):
        box((0.56, 0.030, 0.05), (0, y, -0.08), m["steel"], 0.008)
    return 1.0, 1.9, 192, lambda: [point((0, 0.1, 0.12), 2.6, 0.25, (0.45, 1.0, 0.88))]


def tube_glass(m):
    lathe([(0.315, -0.58), (0.325, -0.4), (0.325, 0.55), (0.30, 0.68), (0.22, 0.78), (0.10, 0.83), (0.04, 0.86), (0.0001, 0.88)], m["sheen"], (0, 0.03, -0.05), 96, "Y")
    return 1.0, 1.9, 96, None


def eye_body(m):
    lathe([(0.50, -0.30), (0.50, 0.0), (0.485, 0.05), (0.45, 0.07), (0.415, 0.05), (0.40, 0.0), (0.39, -0.12)], m["brass"], seg=96)
    lathe([(0.40, -0.13), (0.0001, -0.13)], plain("target", (0.012, 0.015, 0.015), 0.45))
    lathe([(0.115, -0.12), (0.115, -0.03), (0.10, 0.0), (0.0001, 0.005)], m["black"], seg=48)
    for i in range(3):
        a = math.radians(30 + 120 * i)
        hexbolt((math.cos(a) * 0.565, math.sin(a) * 0.565, -0.02), 0.045, m["steel"])
        plate(rounded(0.20, 0.17, 0.07, (0, 0)), 0.05, (math.cos(a) * 0.55, math.sin(a) * 0.55, -0.06), m["brass"], 0.012).rotation_euler = (0, 0, a)
    return 1.3, 1.3, 196.923, lambda: [point((0, 0.0, 0.16), 0.9, 0.2, (0.45, 1.0, 0.88))]


def eye_glass(m):
    lathe([(0.41, 0.0), (0.36, 0.06), (0.24, 0.12), (0.10, 0.145), (0.0001, 0.15)], m["sheen"], seg=96)
    return 1.3, 1.3, 98.4615, None


def _rail(m, x0, x1):
    w = x1 - x0
    mid = (x0 + x1) / 2
    box((w, 0.46, 0.10), (mid, 0, -0.10), m["oxide"], 0.0)
    box((w, 0.10, 0.34), (mid, 0.22, 0.02), m["oxide"], 0.0)
    box((w, 0.06, 0.20), (mid, -0.225, 0.0), m["oxide"], 0.0)


def rail_mid(m):
    # Runs past both edges of the picture, so that lengths join without a seam in the light.
    _rail(m, -1.6, 1.6)
    for x in (-1.5, -0.5, 0.5, 1.5):
        rivet((x, -0.06, -0.05), 0.062, m["steel"], 0.6)
    for x in (-1.0, 0.0, 1.0):
        plate(rounded(0.52, 0.17, 0.05, (x, -0.06)), 0.03, (0, 0, -0.045), m["brass"], 0.008)
        for s in (-0.2, 0.2):
            screw((x + s, -0.06, -0.02), 0.03, m["steel"], m["dark"])
    return 1.0, 0.6, 192, None


def rail_end(m):
    _rail(m, -1.6, 0.12)
    plate([(0.10, 0.27), (0.24, 0.22), (0.30, 0.10), (0.30, -0.12), (0.24, -0.22), (0.10, -0.25)], 0.12, (0, 0, -0.06), m["brass"], 0.02)
    hexbolt((0.20, 0.0, 0.0), 0.06, m["steel"])
    return 0.8, 0.6, 192, None


def pipe_mid(m):
    # The gauge's own pipework. Runs past both edges of the picture.
    lathe([(0.15, -3.0), (0.15, 3.0)], m["copper"], (0, 0, 0), 64, "X")
    return 1.0, 0.5, 96, None


def pipe_socket(m):
    # A tee in the pipe with the socket an instrument is screwed into: two contacts wait in it.
    lathe([(0.15, -3.0), (0.15, 3.0)], m["copper"], (0, 0.26, 0), 64, "X")
    for x in (-0.30, 0.30):
        lathe([(0.15, -0.05), (0.205, -0.05), (0.205, 0.05), (0.15, 0.05)], m["brass"], (x, 0.26, 0), 64, "X")
    lathe([(0.205, -0.30), (0.205, 0.30)], m["brass"], (0, 0.26, 0), 64, "X")
    lathe([(0.25, 0.0), (0.33, 0.0), (0.33, 0.10), (0.27, 0.16), (0.20, 0.20), (0.18, 0.34)], m["brass"], (0, -0.14, 0), 64, "Y")
    for y in (-0.10, -0.05):
        lathe([(0.335, -0.008), (0.345, 0.0), (0.335, 0.008)], m["dark"], (0, y, 0), 64, "Y")
    for x in (-0.10, 0.10):
        lathe([(0.0001, -0.03), (0.035, -0.02), (0.04, 0.16)], m["steel"], (x, -0.26, 0), 24, "Y")
    return 1.0, 0.92, 128, None


def pipe_end(m):
    # The blind end: a hexagon plug.
    lathe([(0.15, -3.0), (0.15, 0.0)], m["copper"], (0, 0, 0), 64, "X")
    lathe([(0.15, -0.06), (0.21, -0.06), (0.21, 0.08), (0.18, 0.11), (0.0001, 0.11)], m["brass"], (0, 0, 0), 6, "X")
    return 0.6, 0.5, 96, None


def flag(m):
    # As on a parking meter: it springs up over the rim when little is left. A shape, not only a colour.
    red = paint("alarm", (0.62, 0.030, 0.012), chips=0.35, rough=0.28, seed=9.0)
    box((0.07, 1.10, 0.05), (-0.40, -0.05, 0.0), m["steel"], 0.015)
    plate([(-0.38, 0.52), (0.52, 0.27), (-0.38, 0.0)], 0.05, (0, 0, 0.03), red, 0.02)
    for y in (0.12, 0.40):
        rivet((-0.33, y, 0.06), 0.035, m["steel"])
    return 1.2, 1.24, 128, lambda: [point((0.0, 0.25, 0.6), 7.0, 0.2, (1.0, 0.35, 0.2))]


def key_cap(m):
    # A typewriter's key: a turned rim round a black card under glass. Its letter is set by the game.
    w, h = 1.36, 1.0
    out = rounded(w - 0.04, h - 0.04, 0.34)
    plate(out, 0.16, (0, 0, -0.08), m["brass"], 0.03, (rounded(w - 0.20, h - 0.20, 0.28),))
    plate(rounded(w - 0.16, h - 0.16, 0.29), 0.05, (0, 0, -0.11), plain("card", (0.80, 0.73, 0.58), 0.35), 0.0)
    return w, h, 128, None


def key_glass(m):
    ob = plate(rounded(1.17, 0.81, 0.27), 0.02, (0, 0, 0.0), m["sheen"], 0.05)
    ob.data.bevel_resolution = 8
    return 1.36, 1.0, 128, None


def goal_lamp(m):
    # A guard's hand lamp hung on its bail: chimney, drum, hooded lens.
    y = -0.12
    lathe([(0.36, -0.46), (0.40, -0.44), (0.40, -0.36), (0.35, -0.33), (0.35, 0.34), (0.39, 0.37), (0.39, 0.42), (0.30, 0.50), (0.19, 0.60),
           (0.19, 0.70), (0.25, 0.72), (0.25, 0.77), (0.10, 0.83), (0.0001, 0.84)], m["black"], (0, y, -0.10), 96, "Y")
    lathe([(0.30, 0.0), (0.30, 0.10), (0.285, 0.13), (0.255, 0.13), (0.245, 0.09), (0.245, 0.0)], m["brass"], (0, y, 0.25), 96)
    lens = plain("lens", (0.75, 0.24, 0.025), 0.12)
    lathe([(0.25, 0.0), (0.21, 0.075), (0.12, 0.125), (0.0001, 0.145)], lens, (0, y, 0.25), 96)
    for r in (0.10, 0.17, 0.225):
        lathe([(r + 0.012, 0.0), (r, 0.16 - r * 0.42), (r - 0.012, 0.0)], lens, (0, y, 0.25), 96)
    wire([(-0.40, 0.18 + y, -0.1), (-0.44, 0.55 + y, -0.1), (-0.25, 0.90 + y, -0.1), (0, 0.94 + y, -0.1), (0.25, 0.90 + y, -0.1), (0.44, 0.55 + y, -0.1), (0.40, 0.18 + y, -0.1)], 0.026, m["steel"])
    return 1.1, 1.7, 160, lambda: [point((0, y, 0.62), 9.0, 0.2, (1.0, 0.62, 0.18))]


def speech_plate(m):
    # The end of a speaking tube beside a plate of enamel. The words are set by the game.
    w, h = 4.0, 1.0
    plate(rounded(w - 0.06, h - 0.10, 0.12), 0.08, (0, 0, -0.10), m["black"], 0.02)
    plate(rounded(w - 0.06, h - 0.10, 0.12), 0.10, (0, 0, -0.07), m["brass"], 0.016, (rounded(w - 0.20, h - 0.24, 0.07),))
    for x in (-w / 2 + 0.105, w / 2 - 0.105):
        for y in (-0.33, 0.33):
            screw((x, y, -0.02), 0.040, m["steel"], m["dark"])
    lathe([(0.31, -0.10), (0.31, 0.03), (0.28, 0.08), (0.245, 0.05), (0.225, -0.03), (0.0001, -0.05)], m["brass"], (-1.50, 0, 0), 80)
    for i in range(3):
        for k in range(1 if i == 0 else 6 * i):
            a = math.tau * k / max(1, 6 * i)
            lathe([(0.026, 0.0), (0.0001, 0.001)], m["dark"], (-1.5 + math.cos(a) * 0.075 * i, math.sin(a) * 0.075 * i, -0.028), 16)
    return w, h, 128, None


def mast_mid(m):
    # A lattice post, one bay high. It runs past the picture at both ends.
    for x in (-0.22, 0.22):
        box((0.09, 4.0, 0.16), (x, 0, 0), m["black"], 0.012)
    for y in (-1.0, 0.0, 1.0):
        for s in (-1, 1):
            box((0.055, 0.98, 0.03), (0, y + 0.0, -0.02 * s), m["black"], 0.006, (0, 0, s * 0.43))
        box((0.44, 0.09, 0.05), (0, y + 0.5, 0.06), m["black"], 0.01)
        for x in (-0.22, 0.22):
            rivet((x, y + 0.5, 0.085), 0.034, m["steel"])
    return 0.7, 1.0, 128, None


def mast_head(m):
    # The winding wheel on top.
    lathe([(0.52, -0.07), (0.56, -0.08), (0.56, -0.05), (0.50, -0.01), (0.50, 0.01), (0.56, 0.05), (0.56, 0.08), (0.52, 0.07), (0.44, 0.05), (0.44, -0.05)], m["oxide"], seg=96, closed=True)
    for i in range(6):
        a = math.tau * i / 6 + 0.2
        box((0.40, 0.05, 0.06), (math.cos(a) * 0.27, math.sin(a) * 0.27, 0), m["oxide"], 0.01, (0, 0, a))
    lathe([(0.11, -0.12), (0.11, 0.12), (0.07, 0.15), (0.0001, 0.15)], m["brass"], seg=48)
    return 1.24, 1.24, 129.032, None


def arm(m):
    # A signal arm: cream enamel, one dark band, a notched end. Turned about its left bearing.
    ink = paint("ink", (0.03, 0.035, 0.035), chips=0.5, seed=11.0)
    x0, x1, h = -1.0, 1.05, 0.21
    plate([(x0, h * 0.72), (x1, h), (x1 - 0.17, 0.0), (x1, -h), (x0, -h * 0.72)], 0.03, (0, 0, 0.0), m["cream"], 0.012)
    plate([(0.52, h * 0.965), (0.72, h * 0.985), (0.55, 0.0), (0.72, -h * 0.985), (0.52, -h * 0.965), (0.35, 0.0)], 0.012, (0, 0, 0.024), ink, 0.003)
    lathe([(0.24, -0.05), (0.24, 0.05), (0.21, 0.08), (0.10, 0.08), (0.09, 0.12), (0.0001, 0.12)], m["brass"], (-1.0, 0, 0), 64)
    for x in (-0.68, 0.18):
        rivet((x, 0, 0.026), 0.04, m["steel"])
    return 2.6, 0.72, 128, None


def spectacle(m):
    # The lamp glass that stands behind the arm's bearing and is lit while the tool is ready.
    lathe([(0.24, -0.06), (0.24, 0.05), (0.215, 0.08), (0.185, 0.05), (0.18, -0.02)], m["brass"], seg=64)
    lathe([(0.19, -0.02), (0.13, 0.035), (0.0001, 0.05)], plain("pane", (0.03, 0.15, 0.14), 0.1), seg=64)
    return 0.56, 0.56, 171.4286, lambda: [point((0, 0, 0.4), 5.0, 0.1, (0.45, 1.0, 0.88))]


def cage(m):
    # The miners' cage that carries the ball's health up and down the mast.
    for x in (-0.40, 0.40):
        box((0.09, 0.98, 0.20), (x, -0.06, 0.05), m["brass"], 0.02)
    box((1.0, 0.13, 0.26), (0, 0.42, 0.06), m["brass"], 0.025)
    box((1.0, 0.13, 0.26), (0, -0.54, 0.06), m["brass"], 0.025)
    plate(rounded(0.74, 0.86, 0.04, (0, -0.06)), 0.03, (0, 0, -0.03), m["cream"], 0.006)
    ink = plain("heart", (0.03, 0.035, 0.035), 0.4)
    pts = []
    for i in range(80):
        t = math.tau * i / 80
        pts.append((0.0165 * 16 * math.sin(t) ** 3, 0.0165 * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) - 0.04))
    plate(pts, 0.012, (0, 0, -0.01), ink, 0.003)
    wire([(-0.3, 0.46, 0.05), (0, 0.80, 0.05), (0.3, 0.46, 0.05)], 0.03, m["steel"])
    return 1.2, 1.5, 128, lambda: [point((0, 0.25, 0.3), 4.0, 0.1, (1.0, 0.80, 0.52))]


def lamp_rail(m):
    # Five lamp sockets on a bent strip, clamped to the arm at the ball's left. Its middle is the ball's, one unit is a
    # metre; the bulbs are drawn by the game (instrument_lamps_3d.gdshader, which shares these numbers).
    mid = (-1.02, -0.29)
    at = [math.radians(226 - 15.5 * i) for i in range(5)]
    ends = (at[0] + math.radians(9.5), at[-1] - math.radians(8.0))
    strip = circle(1.31, 48, start=ends[1], end=ends[0]) + circle(1.17, 48, start=ends[0], end=ends[1])
    plate([(x - mid[0], y - mid[1]) for x, y in strip], 0.05, (0, 0, -0.10), m["steel"], 0.012)
    for r in (1.165, 1.315):
        wire([(math.cos(a) * r - mid[0], math.sin(a) * r - mid[1], -0.07) for a in [ends[1] + (ends[0] - ends[1]) * k / 24 for k in range(25)]], 0.014, m["brass"])
    # Two clamps reach in to the frame and are bolted through.
    for a in (at[4] + math.radians(7.7), at[2] + math.radians(7.7)):
        x, y = math.cos(a), math.sin(a)
        box((0.30, 0.095, 0.09), (x * 1.09 - mid[0], y * 1.09 - mid[1], -0.05), m["brass"], 0.02, (0, 0, a))
        hexbolt((x * 0.995 - mid[0], y * 0.995 - mid[1], 0.0), 0.034, m["steel"])
    for i, a in enumerate(at):
        k = 1.36 if i == 0 else 1.0
        c = (math.cos(a) * 1.24 - mid[0], math.sin(a) * 1.24 - mid[1], -0.02)
        lathe([(r * k, z) for r, z in ((0.118, -0.08), (0.132, -0.06), (0.132, 0.03), (0.122, 0.055), (0.106, 0.055), (0.098, 0.03), (0.098, -0.05))], m["brass"], c, 64)
        lathe([(0.10 * k, -0.045), (0.0001, -0.045)], m["dark"], c, 48)
    return 1.0, 1.9, 192, None


def tag(m):
    # A stamped plate on two rivets: brass edge, black enamel in the field. What stands on it is set by the game.
    w, h = 2.4, 1.0
    cut = 0.16
    x, y = w / 2 - 0.04, h / 2 - 0.05
    out = [(-x + cut, -y), (x - cut, -y), (x, -y + cut), (x, y - cut), (x - cut, y), (-x + cut, y), (-x, y - cut), (-x, -y + cut)]
    e = 0.075
    inner = [(px * (1 - e / x), py * (1 - e / y)) for px, py in out]
    plate(out, 0.05, (0, 0, -0.09), m["black"], 0.01)
    plate(out, 0.08, (0, 0, -0.06), m["brass"], 0.018, (inner,))
    for s in (-1, 1):
        rivet((s * (x - 0.135), 0, -0.055), 0.042, m["steel"])
    return w, h, 96, None


def counter(m):
    # A counter as on a turnstile: an iron case, a brass frame, and a slot the number wheels show through.
    w, h = 2.6, 1.0
    slot = rounded(1.62, 0.62, 0.05, (0.40, 0.0))
    eye = circle(0.30, 48, (-0.86, 0.0))
    plate(rounded(w - 0.08, h - 0.08, 0.14), 0.20, (0, 0, -0.10), m["oxide"], 0.03, (slot, eye))
    plate(rounded(1.78, 0.78, 0.09, (0.40, 0.0)), 0.05, (0, 0, 0.03), m["brass"], 0.018, (slot,))
    lathe([(0.355, 0.0), (0.355, 0.04), (0.33, 0.065), (0.30, 0.05), (0.295, 0.0)], m["brass"], (-0.86, 0.0, 0.0), 80)
    plate(rounded(w - 0.12, h - 0.12, 0.12), 0.02, (0, 0, -0.22), m["dark"], 0.0)
    for x in (-w / 2 + 0.13, w / 2 - 0.13):
        for y in (-0.36, 0.36):
            screw((x, y, 0.03), 0.040, m["steel"], m["dark"])
    return w, h, 128, None


def counter_gear(m):
    # Turns behind the counter's round window. Ten teeth, so a tenth of a turn is a tooth.
    pts = []
    for i in range(10):
        a = math.tau * i / 10
        for da, r in ((-0.20, 0.205), (-0.13, 0.27), (0.13, 0.27), (0.20, 0.205)):
            pts.append((math.cos(a + da) * r, math.sin(a + da) * r))
    plate(pts, 0.07, (0, 0, 0), m["brass"], 0.012, (circle(0.075, 32),))
    return 0.6, 0.6, 128, None


def buddy(m):
    # The companion as a tin on a post: two bolts for eyes, a lamp on its head, and over it the hook its ring hangs on.
    box((0.10, 0.62, 0.08), (0, -0.52, -0.22), m["steel"], 0.02)
    lathe([(0.17, -0.05), (0.21, -0.03), (0.21, 0.03), (0.14, 0.07)], m["brass"], (0, -0.76, -0.18), 48, "Y")
    wire([(0.0, -0.2, -0.26), (0.0, 0.40, -0.28), (0.0, 0.64, -0.20), (0.0, 0.70, 0.06), (0.0, 0.60, 0.16), (0.0, 0.52, 0.14)], 0.035, m["steel"])
    body = rounded(0.62, 0.40, 0.15)
    plate(body, 0.22, (0, -0.03, -0.02), m["teal"], 0.05)
    plate(rounded(0.70, 0.09, 0.03), 0.26, (0, -0.10, -0.01), m["brass"], 0.02)
    for x in (-0.14, 0.14):
        lathe([(0.085, 0.0), (0.085, 0.03), (0.06, 0.045), (0.055, 0.02), (0.0001, 0.02)], m["cream"], (x, 0.055, 0.13), 40)
        lathe([(0.034, 0.0), (0.030, 0.03), (0.0001, 0.036)], m["dark"], (x, 0.055, 0.15), 24)
    lathe([(0.10, -0.03), (0.10, 0.03), (0.075, 0.05)], m["brass"], (0, 0.20, 0.02), 40, "Y")
    return 1.3, 1.7, 128, None


def buoy(m):
    # A life ring: cork in cream canvas, four bands, a rope round it. It hangs round the companion until it is thrown.
    r, t = 0.46, 0.105
    tube = [(r + math.cos(a) * t, math.sin(a) * t) for a in [math.tau * i / 20 for i in range(20)]]
    lathe(tube, m["cream"], (0, 0, 0.10), 96, "Z", True)
    for q in range(4):
        a0 = math.radians(45 + 90 * q)
        ring = []
        for k in range(9):
            a = a0 + math.radians(-15 + 30 * k / 8)
            ring.append((math.cos(a) * r, math.sin(a) * r, 0.10))
        wire(ring, t * 1.09, paint("band", (0.24, 0.70, 0.62), chips=0.3, seed=8.0))
    rope = []
    for k in range(97):
        a = math.tau * k / 96
        rope.append((math.cos(a) * (r + t + 0.035 - 0.055 * abs(math.cos(2 * a)) ** 8), math.sin(a) * (r + t + 0.035 - 0.055 * abs(math.cos(2 * a)) ** 8), 0.13))
    wire(rope[:-1], 0.019, m["brass"], True)
    # It is also seen large, round the ball.
    return 1.3, 1.3, 256, None


def chain_arm(m):
    # Screwed into the blind end of the pipe: a long arm with a stay under it and a hook for the chain.
    lathe([(0.16, -0.10), (0.20, -0.08), (0.20, 0.06), (0.09, 0.10)], m["brass"], (-1.28, 0.08, 0), 48, "X")
    box((2.18, 0.11, 0.12), (-0.18, 0.08, 0), m["steel"], 0.03)
    wire([(0.86, 0.08, 0), (1.10, 0.09, 0), (1.22, -0.04, 0), (1.12, -0.20, 0), (0.96, -0.20, 0), (0.92, -0.10, 0)], 0.055, m["steel"])
    return 2.8, 0.7, 128, None


def chain_link(m):
    # One link from the front; the next one is seen from its edge and drawn over by the game.
    wire([(math.cos(math.tau * k / 24) * 0.15, math.sin(math.tau * k / 24) * 0.15 + (0.13 if math.sin(math.tau * k / 24) > 0 else -0.13), 0) for k in range(24)], 0.055, m["steel"], True)
    return 0.5, 0.8, 128, None


def chain_edge(m):
    box((0.115, 0.62, 0.30), (0, 0, 0), m["steel"], 0.055)
    return 0.5, 0.8, 128, None


def chain_case(m):
    # What hangs on the chain: a small counter with room for a sign and two figures.
    w, h = 1.9, 1.2
    slot = rounded(1.46, 0.62, 0.05, (0.0, -0.10))
    plate(rounded(w - 0.10, 0.96, 0.16, (0, -0.10)), 0.20, (0, 0, -0.10), m["oxide"], 0.03, (slot,))
    plate(rounded(1.62, 0.78, 0.09, (0.0, -0.10)), 0.05, (0, 0, 0.03), m["brass"], 0.018, (slot,))
    plate(rounded(w - 0.14, 0.92, 0.14, (0, -0.10)), 0.02, (0, 0, -0.22), m["dark"], 0.0)
    wire([(-0.13, 0.36, -0.05), (-0.13, 0.48, -0.05), (0.0, 0.55, -0.05), (0.13, 0.48, -0.05), (0.13, 0.36, -0.05)], 0.05, m["steel"])
    return w, h, 128, None


def clip(m):
    # The holder of a single-use cartridge: a black back on four bolts, two pairs of brass springs that grip from the sides.
    plate(rounded(1.54, 1.24, 0.14), 0.06, (0, 0, -0.30), m["black"], 0.02)
    plate(rounded(1.02, 1.02, 0.10), 0.03, (0, 0, -0.255), m["dark"], 0.004)
    for x in (-0.68, 0.68):
        for y in (-0.52, 0.52):
            screw((x, y, -0.25), 0.05, m["steel"], m["dark"])
    for y in (-0.28, 0.28):
        for s in (-1, 1):
            wire([(s * 0.40, y, -0.24), (s * 0.60, y, -0.22), (s * 0.68, y, -0.02), (s * 0.60, y, 0.12), (s * 0.66, y, 0.20)], 0.045, m["brass"])
    return 1.6, 1.3, 128, None


def cartridge(m):
    # A wide tin with two thin caps. Its picture is printed on by the game and takes all the room between them.
    lathe([(0.50, -0.46), (0.50, 0.46)], m["steel"], (0, 0, 0), 64, "Y")
    for s in (-1, 1):
        ring = [(0.50, 0.44 * s), (0.54, 0.455 * s), (0.54, 0.53 * s), (0.49, 0.56 * s), (0.0001, 0.56 * s)]
        lathe(ring if s > 0 else ring[::-1], m["brass"], (0, 0, 0), 64, "Y")
    return 1.2, 1.2, 128, None


# Every function of this file that makes a part: it takes the materials, `m`.
PARTS = {name: f for name, f in list(globals().items()) if getattr(f, "__module__", "") == __name__ and f.__code__.co_varnames[:f.__code__.co_argcount] == ("m",)}


def main(argv):
    out = argv[0]
    for name in argv[1:] or PARTS:
        s = reset()
        w, h, px, lamp = PARTS[name](mats())
        lights, sky = stage(w, h, px, lamp, s)
        shoot(os.path.join(out, name), lights, sky, ("left", "right", "sky") if lamp is None else ("left", "right", "sky", "lamp"))
        print("BAKED", name, flush=True)


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1:])
