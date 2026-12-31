"""Tally, pack rat and keeper of the count.

QUARRY=<folder of CC0 scans> blender -b -P tally.py -- sew top|trousers <out glb>      hangs the clothes, a minute or two each
QUARRY=<folder of CC0 scans> blender -b -P tally.py -- <old pilot glb> <out glb> [texture size, 0 for grey clay]

What makes Tally a pack rat and no mouse at 20 metres: a bushy tail of one width, dark above and pale below, that hooks over at the
top; a long nose with whiskers that reach past the ears; big black eyes high on the sides. The ears are thin, round and pink-grey.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np

import body
import clay
import seated as kit
import seated_moves as moves
import tally_moves
from clay import Clay, F, block, egg, lay, length, limb, near, noise, path, ramp, rot, srgb, v3

ARGS = sys.argv[sys.argv.index("--") + 1:]

EYE, EYE_R = (0.0850, 0.1000, 0.2330), 0.0500
EYE_TURN = rot(z=-20) @ rot(x=2)


def head_clay():
    """A wedge: round behind, small cheeks, then a long nose that thins all the way to its tip."""
    c = Clay()
    c.add(egg((0, -0.024, 0.218), (0.146, 0.156, 0.122)))
    c.add(egg((0.080, 0.022, 0.150), (0.080, 0.110, 0.076)), 0.06)
    c.add(limb((0, 0.09, 0.180), (0, 0.330, 0.158), 0.084, 0.034), 0.06, "muzzle")
    c.add(limb((0, 0.08, 0.250), (0, 0.330, 0.178), 0.044, 0.024), 0.05, "muzzle")
    c.add(egg((0.030, 0.296, 0.146), (0.036, 0.054, 0.034)), 0.016, "muzzle")
    c.add(path([(0.036, 0.150, 0.276), (0.086, 0.132, 0.290), (0.128, 0.088, 0.284)], [0.010, 0.011, 0.006]), 0.022)
    c.add(path([(0.046, 0.152, 0.196), (0.090, 0.142, 0.184), (0.134, 0.088, 0.196)], [0.010, 0.013, 0.011]), 0.018)
    c.add(limb((0, -0.045, 0.11), (0, -0.03, -0.05), 0.108, 0.118), 0.07, "neck")
    c.cut(egg(EYE, (EYE_R + 0.0012,) * 3), 0.003)
    return c


def jaw_clay():
    return Clay().add(limb((0, 0.05, 0.098), (0, 0.270, 0.106), 0.054, 0.024, flat=0.72)).add(egg((0, 0.270, 0.102), (0.026, 0.026, 0.018)), 0.02)


def shirt_clay():
    c = Clay()
    c.add(limb((0, -0.012, -0.34), (0, -0.012, -0.12), 0.170, 0.156, flat=0.86, up=(0, 1, 0)))
    c.add(egg((0, 0.045, -0.26), (0.148, 0.138, 0.125)), 0.05)
    c.add(limb((0, -0.012, -0.085), (0.180, 0.0, -0.092), 0.105, 0.080), 0.06)
    c.add(limb((0.20, 0.008, -0.095), (0.352, 0.222, -0.128), 0.076, 0.062), 0.045, "arm")
    c.add(limb((0.352, 0.222, -0.128), (0.330, 0.360, 0.008), 0.062, 0.047), 0.03, "arm")
    c.add(egg((0, 0.005, -0.365), (0.188, 0.170, 0.110)), 0.05)
    return c


CLAWS = []


def hands_clay():
    """Small clever hands: four thin fingers with round tips, bare where they grip."""
    c = Clay()
    c.add(limb((0.337, 0.320, -0.030), (0.327, 0.392, 0.040), 0.043, 0.038))
    c.add(egg((0.326, 0.404, 0.058), (0.040, 0.036, 0.052)), 0.02)
    CLAWS.clear()
    for i, z in enumerate((0.014, 0.042, 0.070, 0.097)):
        k = -abs(i - 1.5) * 0.006
        line = [(0.348, 0.414 + k, z), (0.351, 0.456 + k, z), (0.318, 0.475 + k, z - 0.004), (0.294, 0.456 + k, z - 0.007)]
        c.add(path(line, [0.0145, 0.0140, 0.0135, 0.0150]), 0.005, "curl")
        CLAWS.append([v3((0.290, 0.460 + k, z - 0.005)), v3((0.277, 0.452 + k, z - 0.009)), v3((0.270, 0.438 + k, z - 0.014))])
    c.add(path([(0.306, 0.394, 0.082), (0.286, 0.416, 0.106), (0.296, 0.446, 0.117)], [0.017, 0.0150, 0.0150]), 0.010, "curl")
    return c


HEAD, JAW, SHIRT, TROUSERS, HANDS = head_clay(), jaw_clay(), shirt_clay(), kit.trousers_clay(1.02), hands_clay()
BAG = [(0.120, 0.060, -0.010), (0.080, 0.14, -0.080), (-0.010, 0.17, -0.165), (-0.110, 0.14, -0.250), (-0.175, 0.05, -0.300)]
BAG_BACK = [(0.120, 0.060, -0.010), (0.125, -0.03, 0.012), (0.080, -0.13, -0.060), (-0.010, -0.17, -0.165), (-0.115, -0.13, -0.255), (-0.175, -0.04, -0.300)]

if ARGS[0] == "sew":
    stem = os.path.splitext(ARGS[2])[0]
    if ARGS[1] == "trousers":
        kit.sew_trousers(stem + "_trousers.npz", TROUSERS)
    else:
        kit.sew_top(stem + "_top.npz", SHIRT, TROUSERS, ((0, 0.010, 0.050), (0.112, 0.114, 0.100)), [BAG, BAG_BACK], kit.SLEEVES)
    sys.exit(0)

BROWS = {"rest": ((0.2860, 0.2985, 0.2860), (0.2835, 0.2950, 0.2830)),
         "blink": ((0.2820, 0.2935, 0.2820), (0.2800, 0.2910, 0.2800)),
         "wince_squint": ((0.2720, 0.2830, 0.2780), (0.2720, 0.2830, 0.2780)),
         "cheer_grin": ((0.2900, 0.3020, 0.2890), (0.2890, 0.3010, 0.2880)),
         "brace_grimace": ((0.2690, 0.2840, 0.2860), (0.2690, 0.2840, 0.2860)),
         "shout_open": ((0.2920, 0.3030, 0.2890), (0.2920, 0.3030, 0.2890)),
         "species_quirk": ((0.2920, 0.3035, 0.2890), (0.2740, 0.2850, 0.2780))}
me = kit.Figure("tally", *ARGS[:2], int(ARGS[2]) if len(ARGS) > 2 else 1024, HEAD, JAW, (EYE, EYE_R, EYE_TURN),
                ((22, 24, 4), (-6, -9, 5), (4, 12, 6)), (-20, 20, 4), BROWS, brow=(0.040, 0.070, 0.0060), worn={"goggles": "WornBand"}, head_size=1.50, muzzle=0.80)
me.set_faces((0.050, 0.226, 0.130), (0.088, 0.116, 0.164), smile=(0.008, 0.014, 0.006))
for s in (1, -1):
    me.place_bone(kit.side_of("ear", s), (s * 0.100, -0.040, 0.300))
TAIL = [(-0.02, -0.14, -0.290), (-0.17, -0.26, -0.290), (-0.34, -0.33, -0.215), (-0.455, -0.335, -0.070), (-0.470, -0.310, 0.090), (-0.440, -0.285, 0.240),
        (-0.460, -0.255, 0.365), (-0.540, -0.220, 0.420), (-0.615, -0.180, 0.370), (-0.625, -0.160, 0.290)]
me.place_bone("tail.01", TAIL[0])
me.place_bone("tail.02", TAIL[4])

# ---------------------------------------------------------------- fur
head = HEAD.mesh("head", (-0.24, -0.23, -0.12), (0.24, 0.40, 0.38), 0.0045, 2200)
me.keep(me.fur, head, me.head_weights(clay.points(head.data)), kit.HEAD, me.face)
me.keep(me.fur, JAW.mesh("jaw", (-0.09, -0.04, 0.03), (0.09, 0.32, 0.17), 0.004, 240), {"jaw": 1.0}, kit.JAW, me.jaws(22, 3, 4))
for s in (1, -1):
    me.round_ear(s, (0.090, -0.040, 0.278), (0.186, -0.066, 0.424), (0.46, 0.88, 0.05), 0.070, 0.040, 13, 13, square=0.50, base_wide=0.50)
me.tail(TAIL, [0.048, 0.066, 0.076, 0.080, 0.080, 0.079, 0.077, 0.073, 0.064, 0.030], 13, 4)
hands = HANDS.mesh("hands", (-0.40, 0.26, -0.09), (0.40, 0.52, 0.16), 0.0030, 1900)
co = clay.points(hands.data)
hold = me.hand_weights(hands, HANDS.share(co, "curl", 0.008))
arm = ramp(kit.along(co, kit.WRIST_A, kit.WRIST_B), 1.00, 0.86)
me.keep(me.fur, hands, {k: v * (1 - arm) for k, v in hold.items()} | {"lower_arm.R": arm * (co[:, 0] > 0), "lower_arm.L": arm * (co[:, 0] < 0)}, kit.ARM)
dice = np.random.default_rng(31)
for s in (1, -1):  # the hair of the cheek stands off a little at the back of the jaw
    for i, (x, y, z, ln) in enumerate(((0.150, 0.000, 0.150, 0.058), (0.142, 0.012, 0.112, 0.066), (0.116, 0.024, 0.082, 0.062), (0.150, -0.045, 0.130, 0.056), (0.134, -0.040, 0.090, 0.060))):
        at, n = me.on(HEAD, (s * x, y, z))
        j = dice.uniform(-1, 1, 3)
        me.lock(at - n * 0.020, (s * (0.62 + 0.10 * j[0]), -0.60, -0.55 - 0.10 * i + 0.08 * j[1]), ln, 0.042, (s * -0.12, -0.08, -0.25), {"head": 1.0})
for x, z, ln, out in ((-0.012, 0.330, 0.074, -0.12), (0.026, 0.336, 0.060, 0.30), (-0.046, 0.326, 0.052, -0.45)):  # a cowlick over the band
    at, n = me.on(HEAD, (x, -0.040, z))
    me.lock(at - n * 0.012, (out, -0.30, 1.0), ln, 0.034, (0.05, -0.45, -0.10), {"head": 1.0})
for x, z, ln, out in ((-0.080, 0.080, 0.070, -0.3), (-0.028, 0.066, 0.086, -0.1), (0.028, 0.076, 0.072, 0.2), (0.082, 0.070, 0.078, 0.3)):  # the nape
    at, n = me.on(HEAD, (x, -0.17, z))
    me.lock(at - n * 0.016, (out, -0.30, -1.0), ln, 0.048, (0.05, 0.04, 0), {"head": 1.0})
me.sight(0.35)
me.say("fur bodies")

# ---------------------------------------------------------------- clothes and tools
me.top(2300, SHIRT)
me.legs(1000, 800)
for line in (BAG, BAG_BACK):
    me.strap(line, 0.046, 0.013, kit.STRAP, steps=4)
me.belt(0.050)
HIP = {"pelvis": 0.6, "spine_01": 0.4}
CHEST = {"spine_01": 0.5, "spine_02": 0.5}
q, n = me.on(me.casts[kit.CLOTH], (0.0, 0.20, kit.BELT_Z), 0.015)
me.buckle(q, n, 0.060, 0.056, HIP, 0.0050)
# Cuffs: the sleeve is turned back once over the wrist.
ends, m = (v3((0.337, 0.316, -0.034)), v3((0.331, 0.354, 0.002))), body.frame((-0.011, 0.066, 0.066))
for s in (1, -1):
    rows = [(ends[0] + (ends[1] - ends[0]) * t + m @ v3((r * math.cos(a), r * math.sin(a), 0))) * v3((s, 1, 1))
            for t, r in ((0.05, 0.050), (0.0, 0.0610), (0.12, 0.0650), (0.88, 0.0625), (1.0, 0.0590), (0.96, 0.044)) for a in [math.tau * k / 16 for k in range(16)]]
    me.keep(me.gear, body.outward(body.obj("cuff", rows, body.net((6, 16), close_u=True))), {kit.side_of("lower_arm", s): 1.0}, kit.FELT)
# A neckerchief: a roll round the neck, a knot and two short ends.
ring = []
for k in range(19):
    a = math.tau * k / 18
    ring.append((0.118 * math.sin(a), 0.010 - 0.118 * math.cos(a), 0.010 + 0.040 * math.cos(a)))
me.keep(me.gear, body.tube("kerchief", ring, [0.032 + 0.004 * math.sin(k * 2.1) for k in range(19)], 9, flat=0.80), {"spine_02": 0.8, "neck": 0.2}, kit.KNOT)
knot = v3((0.0, 0.150, -0.040))
me.keep(me.gear, Clay(False).add(egg(knot, (0.026, 0.022, 0.024))).mesh("knot", knot - 0.05, knot + 0.05, 0.004, 90), {"spine_02": 1.0}, kit.KNOT)
for dx, ln in ((-0.045, 0.100), (0.040, 0.082)):
    line = body.curve([knot + v3((0, 0.004, -0.004)), knot + v3((dx * 0.5, 0.030, -ln * 0.45)), knot + v3((dx, 0.030, -ln))], 3)
    me.keep(me.gear, body.tube("end", line, np.interp(np.linspace(0, 1, len(line)), (0, 0.55, 0.95, 1), (0.012, 0.028, 0.033, 0.026)), 8, flat=0.30), {"spine_02": 1.0}, kit.KNOT)

# The satchel on the left hip with a rolled sheet in it, the ledger on the right one.
q, n = me.on(me.casts[kit.CLOTH], (-0.200, 0.010, -0.345), 0.036)
m = body.frame(n)[:, [2, 0, 1]]
bag = Clay(False).add(block(q, (0.036, 0.068, 0.054), 0.016, m)).add(block(q + n * 0.012 + v3((0, 0, 0.026)), (0.032, 0.071, 0.034), 0.010, m), 0.003)
me.keep(me.gear, bag.mesh("satchel", q - 0.12, q + 0.12, 0.005, 300), HIP, kit.STRAP)
me.buckle(q + n * 0.047 + v3((0, 0, -0.006)), n, 0.026, 0.030, HIP, 0.0035)
for (dx, dy, dz), r, tall in (((0.004, -0.028, 0.030), 0.015, 0.105), ((-0.002, 0.006, 0.030), 0.012, 0.080)):
    a = q + v3((dx, dy, dz))
    me.keep(me.gear, body.lathe("roll", a, kit.way((-0.16, -0.10, 1.0)), [(0.0, 0.0), (r, 0.0), (r * 1.02, tall), (r * 0.55, tall), (r * 0.55, tall - 0.010), (0.0, tall - 0.010)], 12), HIP, kit.PAPER)
q, n = me.on(me.casts[kit.CLOTH], (0.205, 0.020, -0.335), 0.026)
m = body.frame(n)[:, [2, 0, 1]] @ rot(x=7)
me.keep(me.gear, Clay(False).add(block(q, (0.017, 0.050, 0.064), 0.003, m)).mesh("pages", q - 0.10, q + 0.10, 0.005, 110), HIP, kit.PAPER)
for d in (-1, 1):
    me.keep(me.gear, Clay(False).add(block(q + m @ v3((d * 0.021, 0.002, 0)), (0.0045, 0.056, 0.070), 0.004, m)).mesh("cover", q - 0.11, q + 0.11, 0.0045, 110), HIP, kit.GLOVE)
band = [q + m @ v3((x, y, 0.0)) for x, y in ((-0.028, -0.060), (-0.028, 0.061), (0.028, 0.061), (0.028, -0.060), (-0.028, -0.060))]
me.keep(me.gear, body.tube("bookband", band, [0.0045] * 5, 6, cap=False), HIP, kit.STRAP)
# Finds hang from the strap: a key, a ring, a spring, a coin with a hole.
for i, t in enumerate((0.34, 0.50, 0.66)):
    line = body.curve(BAG, 8)
    q, n = me.on(me.casts[kit.CLOTH], line[int(t * (len(line) - 1))], 0.024)
    down, side = v3((0, 0, -1)), kit.way(np.cross(n, (0, 0, 1)))
    me.keep(me.gear, body.tube("loop", [q + (side * math.cos(a) + down * math.sin(a)) * 0.009 for a in [math.tau * k / 8 for k in range(9)]], [0.0024] * 9, 5, cap=False), CHEST, kit.STEEL)
    if i == 0:
        top = q + down * 0.012
        me.keep(me.gear, body.tube("shaft", [top + down * 0.018, top + down * 0.062], [0.0044, 0.0040], 6), CHEST, kit.BRASS)
        me.keep(me.gear, body.tube("bow", [top + down * 0.010 + (side * math.cos(a) + down * math.sin(a)) * 0.012 for a in [math.tau * k / 10 for k in range(11)]], [0.0036] * 11, 5, cap=False), CHEST, kit.BRASS)
        for d in (0.044, 0.056):
            me.keep(me.gear, body.tube("bit", [top + down * d, top + down * d + side * 0.014], [0.0038, 0.0034], 5), CHEST, kit.BRASS)
    elif i == 1:
        c = q + down * 0.026 + n * 0.002
        me.keep(me.gear, body.lathe("washer", c - n * 0.002, n, [(0.006, 0.0), (0.0175, 0.0), (0.0175, 0.0045), (0.006, 0.0045), (0.006, 0.0)], 14), CHEST, kit.STEEL)
    else:
        turns = [q + down * (0.012 + 0.040 * k / 24) + (side * math.cos(k * 1.05) + n * math.sin(k * 1.05)) * 0.0085 for k in range(25)]
        me.keep(me.gear, body.tube("spring", turns, [0.0021] * 25, 4), CHEST, kit.IRON)
q, n = me.on(me.casts[kit.CLOTH], (0.080, 0.17, -0.165), 0.006)  # a pencil in the shirt
me.keep(me.gear, body.tube("pencil", [q + v3((0, 0, -0.030)), q + v3((0.006, 0.004, 0.044)), q + v3((0.007, 0.004, 0.058))], [0.0055, 0.0055, 0.0008], 6), {"spine_02": 0.6, "spine_01": 0.4}, kit.TONGUE)

# On the brow: a leather band, a small lamp at the left temple and the loupe swung up over the right one.
ON = {"goggles": 1.0}
SKULL = Clay().add(egg((0, -0.024, 0.218), (0.151, 0.161, 0.127)))  # without the edges over the eyes, so the band lies straight
line = [me.on(SKULL, (0.150 * math.sin(a), -0.024 + 0.160 * math.cos(a), 0.314 + 0.010 * math.cos(a)))[0] for a in [math.tau * k / 24 for k in range(24)]]
me.keep(me.gear, body.strap("band", SKULL, line, 0.026, 0.010, 2, loop=True), ON, kit.STRAP)
at, n = me.on(HEAD, (-0.122, 0.046, 0.316), 0.010)
aim = kit.way((-0.42, 1.0, 0.16))
me.keep(me.gear, body.lathe("lamp", at, aim, [(0.0, -0.020), (0.012, -0.018), (0.016, 0.0), (0.019, 0.022), (0.025, 0.028), (0.025, 0.034), (0.020, 0.034), (0.017, 0.022), (0.0, 0.018)], 16), ON, kit.STEEL)
me.keep(me.gear, body.lathe("bulb", at + aim * 0.016, aim, [(0.010, 0.0), (0.009, 0.008), (0.0, 0.013)], 10), ON, kit.PAPER)
at, n = me.on(HEAD, (0.066, 0.106, 0.322), 0.010)
hinge, aim = at, kit.way((0.30, 0.86, 0.50))
eye = hinge + v3((0.004, 0.032, 0.038))
me.keep(me.gear, body.lathe("hinge", hinge - v3((0.014, 0, 0)), (1, 0, 0), [(0.0, 0.0), (0.0085, 0.0), (0.0085, 0.028), (0.0, 0.028)], 8), ON, kit.BRASS)
me.keep(me.gear, body.tube("arm", [hinge, hinge + v3((0.002, 0.016, 0.004)), eye - v3((0, 0.006, 0.030))], [0.0048] * 3, 6), ON, kit.BRASS)
me.keep(me.gear, body.lathe("loupe", eye, aim, [(0.030, -0.014), (0.036, -0.014), (0.0385, 0.012), (0.043, 0.014), (0.043, 0.022), (0.036, 0.022), (0.034, 0.010), (0.030, -0.014)], 24), ON, kit.BRASS)
me.keep(me.glass, body.lathe("loupeglass", eye + aim * 0.010, aim, [(0.0355, 0.0), (0.026, 0.006), (0.013, 0.0095), (0.0, 0.0105)], 20), ON)

# nose, teeth, tongue, whiskers
nose = Clay().add(egg((0.011, 0.366, 0.178), (0.0205, 0.018, 0.0165))).add(egg((0, 0.369, 0.164), (0.011, 0.014, 0.015)), 0.010).cut(egg((0.0140, 0.383, 0.174), (0.0056, 0.009, 0.0044), rot(z=-30)), 0.002)
me.keep(me.gear, nose.mesh("nose", (-0.05, 0.33, 0.12), (0.05, 0.41, 0.22), 0.0020, 320), {"snout": 1.0}, kit.NOSE)
for s in (1, -1):
    me.keep(me.gear, Clay(False).add(block((s * 0.0062, 0.318, 0.112), (0.0054, 0.0036, 0.0150), 0.002)).mesh("tooth", (s * 0.0062 - 0.012, 0.305, 0.09), (s * 0.0062 + 0.012, 0.33, 0.135), 0.002, 50), {"head": 1.0}, kit.TOOTH)
me.whiskers([((0.050 + 0.004 * (i % 2), 0.306 - 0.014 * i, 0.146 + 0.011 * (i % 3)), (1.0, -0.20 - 0.16 * i, 0.34 - 0.24 * (i % 3)), 0.200 + 0.012 * i) for i in range(6)], 0.0021)
tongue = Clay().add(limb((0, 0.08, 0.124), (0, 0.250, 0.122), 0.026, 0.017, flat=0.35))
me.keep(me.gear, tongue.mesh("tongue", (-0.05, 0.03, 0.08), (0.05, 0.28, 0.16), 0.0035, 90), {"jaw": 1.0}, kit.TONGUE, me.jaws(22, 3, 4))
me.say("hard parts")
me.dress()

# ---------------------------------------------------------------- paint
BACK, DARK, WARM, WHITE, CREAM, SOOT, PINK = [srgb(h) for h in ("80726a", "473f3a", "a38d78", "fbf2e2", "dcc6a2", "1a1412", "d9a294")]


def coat(sheet, q, soft):
    p, n, tag = sheet.p, sheet.n, sheet.tag
    col, ln = np.tile(BACK, (len(p), 1)).astype(F), np.full(len(p), 0.018, F)
    pepper = ramp(noise(p, 0.0050), 0.56, 0.70)  # dark hairs among the brown ones
    head_ = tag == kit.HEAD
    mix = lay(col, DARK, ramp(p[:, 2], 0.225, 0.345) * ramp(np.abs(p[:, 0]), 0.120, 0.030) * 0.75)
    mix = lay(mix, DARK, near(q, (0, 0.22, 0.24), 0.060, 0.9) * 0.55)
    mix = lay(mix, WARM, near(q, (0.110, 0.060, 0.170), 0.075, 0.8) * 0.70)
    mix = lay(mix, DARK, pepper * 0.20)
    edge = 0.150 - 0.10 * (p[:, 1] - 0.10) * (p[:, 1] > 0.10)
    white = ramp(p[:, 2] + soft * 1.5, edge + 0.008, edge - 0.012) * (1 - ramp(-p[:, 1] + soft, 0.030, 0.070))
    white = np.maximum(white, near(q, (0.036, 0.300, 0.140), 0.040, 0.5))
    mix = lay(mix, WHITE, white)
    mix = lay(mix, CREAM, near(q, (0.088, 0.120, 0.290), 0.036, 0.6) * 0.65)  # a pale fleck over the eye
    mix = lay(mix, PINK, near(q, (0, 0.352, 0.170), 0.034, 0.6) * 0.7)
    skin = mix.copy()
    for i in range(5):
        mix = lay(mix, SOOT, near(q, (0.048 + 0.004 * (i % 2), 0.306 - 0.014 * i, 0.146 + 0.011 * (i % 3)), 0.0046, 0.5) * 0.75)
    mix = lay(mix, SOOT, near(q, EYE, EYE_R + 0.010, 0.30) * 0.90)
    mix = me.lips(p, q, mix, SOOT, 0.046, ((0.0, 0.014, 0.030, 0.046, 0.070), (0.128, 0.121, 0.118, 0.124, 0.138)), 0.235, 0.0038)
    col[head_] = mix[head_]
    long_ = 0.017 + 0.008 * ramp(-p[:, 1], 0.02, 0.12) + 0.006 * near(q, (0.13, 0.0, 0.12), 0.08, 0.8)
    long_ *= 1 - 0.60 * ramp(p[:, 1], 0.10, 0.24)
    long_ *= 1 - 0.80 * near(q, EYE, EYE_R + 0.010, 0.35)
    long_ *= 1 - near(q, (0, 0.356, 0.170), 0.036, 0.45)
    long_ *= 1 - 0.7 * ramp(np.abs(p[:, 2] - 0.314), 0.030, 0.018) * (p[:, 1] < 0.13)  # flat under the band
    lip = np.abs(JAW.dist(p))
    long_ *= (ramp(lip, 0.0015, 0.009) * 0.85 + 0.15) * (1 - ramp(JAW.dist(p), 0.0, -0.004))
    ln[head_] = long_[head_]
    k = tag == kit.JAW
    col[k] = lay(np.tile(WHITE, (len(p), 1)).astype(F), SOOT, ramp(HEAD.dist(p), 0.0040, 0.0012) * ramp(p[:, 1], 0.225, 0.245))[k]
    ln[k] = (0.010 * ramp(HEAD.dist(p), 0.0, 0.010))[k]
    k = tag == kit.EAR
    back_ = lay(np.tile(srgb("8d7468"), (len(p), 1)).astype(F), BACK, ramp(p[:, 2] + soft, 0.350, 0.310))
    front = lay(np.tile(srgb("d8a498"), (len(p), 1)).astype(F), srgb("9c5a52"), near(q, (0.122, -0.045, 0.325), 0.050, 0.8) * 0.75)
    veins = ramp(np.abs(noise(p * v3((2.2, 1, 0.8)), 0.016) - 0.5), 0.030, 0.008)
    front = lay(front, srgb("b06a60"), veins * 0.25)
    col[k] = (back_ + (front - back_) * sheet.inside[:, None])[k]
    ln[k] = (0.0060 - sheet.inside * 0.0045)[k]  # thin and nearly bare
    k = tag == kit.LOCK
    tuft = lay(np.tile(BACK, (len(p), 1)).astype(F), DARK, np.maximum(pepper * 0.2, ramp(p[:, 2], 0.27, 0.33) * 0.7))
    tuft = lay(tuft, WHITE, ramp(p[:, 2] + soft, 0.128, 0.104) * ramp(p[:, 1], -0.105, -0.075))
    col[k], ln[k] = tuft[k], 0.024
    k = tag == kit.BROW
    col[k], ln[k] = lay(np.tile(SOOT, (len(p), 1)).astype(F), DARK, np.full(len(p), 0.45))[k], 0.008
    k = tag == kit.TAIL
    at = np.argmin(((p[k][:, None] - me.tail_line[None]) ** 2).sum(-1), 1)
    way = me.tail_way[at]
    # Which side is up: the back of the tail is its outer side, seen from the seat it lies left and behind.
    outer = np.cross(way, np.cross(v3((-0.35, -0.75, 0.55))[None], way))
    outer = outer / np.maximum(length(outer), 1e-6)[:, None]
    side = np.einsum("ij,ij->i", outer, n[k])
    fur = lay(np.tile(DARK, (len(p), 1)).astype(F)[k], BACK, 0.30 - pepper[k] * 0.15)
    fur = lay(fur, srgb("d9c8aa"), ramp(side + soft[k] * 22, -0.22, -0.62))
    fur = lay(fur, srgb("2e2622"), ramp(sheet.run[k] + soft[k], 0.90, 0.96) * 0.8)
    col[k] = fur
    ln[k] = 0.046 * (0.55 + 0.45 * ramp(sheet.run[k], 0.03, 0.22))
    k = tag == kit.ARM
    hand = lay(np.tile(WHITE, (len(p), 1)).astype(F), PINK, ramp(HANDS.share(p, "curl", 0.004), 0.3, 0.8) * ramp(q[:, 0], 0.330, 0.300) * 0.85)
    col[k], ln[k] = hand[k], (0.0080 - 0.0062 * ramp(p[:, 1], 0.385, 0.415))[k]
    k = tag == kit.LID
    lid, short = me.lid_paint(sheet, q, skin, SOOT, lay(skin, DARK, np.full(len(p), 0.45)))
    col[k], ln[k] = lid[k], short[k]
    return col, ln


GUIDES = [((0, 0.33, 0.18), (0, -1, 0.35)), ((0, 0.20, 0.24), (0, -0.8, 0.5)), ((0, 0.05, 0.34), (0, -1, 0.1)), ((0, -0.15, 0.27), (0, -0.3, -1)), ((0, -0.17, 0.10), (0, -0.1, -1)),
          ((0.04, 0.27, 0.13), (0.4, -1, -0.10)), ((0.11, 0.08, 0.15), (0.45, -0.85, -0.25)), ((0.15, -0.02, 0.12), (0.45, -0.7, -0.55)), ((0.14, 0.0, 0.25), (0.3, -1, -0.3)),
          ((0.08, 0.12, 0.29), (0.4, -0.6, 0.6)), ((0.09, 0.0, 0.02), (0.1, -0.1, -1)), ((0.33, 0.35, 0.0), (0.0, 0.7, 0.7)), ((0.33, 0.42, 0.06), (0.1, 0.9, 0.3))]


def own(sheet, q, col, rough, shine):
    p = sheet.p
    k = sheet.tag == kit.CLOTH
    seam = ramp(np.abs(np.abs(p[:, 0]) - 0.011), 0.0016, 0.0008) * (p[:, 1] > 0.05) * (np.mod(p[:, 2], 0.010) < 0.0065)
    yoke = ramp(np.abs(p[:, 2] + 0.105), 0.0016, 0.0008) * (p[:, 1] < -0.04) * (np.mod(p[:, 0], 0.010) < 0.0065)
    col[k] = lay(col, srgb("f0d8c4"), np.clip(seam + yoke, 0, 1) * 0.8)[k]
    patch = (np.abs(p[:, 0] - 0.385) < 0.05) & (length(p - v3((0.400, 0.210, -0.135))) < 0.046) & k  # an elbow mended with leather
    col[patch] = srgb("8a5a3c") * (0.8 + 0.4 * noise(p[patch], 0.01))[:, None]
    k = sheet.tag == kit.KNOT
    dots = length(np.mod(p / 0.030 + 0.5 * np.floor(p[:, 2:3] / 0.030), 1.0) - 0.5)
    col[k] = lay(col, srgb("efe3c4"), ramp(dots, 0.24, 0.18))[k]
    k = sheet.tag == kit.PAPER
    lines = (np.mod(p[:, 2], 0.0060) < 0.0014) * 0.35
    col[k] = lay(col, srgb("7a6a50"), lines)[k]
    k = sheet.tag == kit.NOSE
    hole = length((q - v3((0.0140, 0.381, 0.174))) / v3((1.2, 1.6, 1.0)))
    col[k] = lay(col, srgb("4a1f1c"), ramp(hole, 0.0050, 0.0030))[k]


if me.size:
    me.paint_fur(coat, GUIDES, lock_long=0.026)
    me.paint_gear({kit.CLOTH: ("a86068", "d09a96", 1.0, 0.88), kit.SLACKS: ("2f6664", "7ba39c", 1.0, 0.88), kit.FELT: ("c99a92", "e4c4b6", 1.0, 0.88), kit.KNOT: ("2c6a72", "7fb0aa", 0.8, 0.86),
                   kit.STRAP: ("6a3e24", "b3804f", 0.9, 0.50), kit.GLOVE: ("345248", "a08a5c", 1.0, 0.55), kit.BOOT: ("4a3324", "96704a", 0.9, 0.46), kit.SOLE: ("1d1a18", "3a3430", 0.4, 0.85),
                   kit.LINER: ("16110f", "2a201c", 0.2, 0.60), kit.BRASS: ("b0863c", "e6c67e", 0.8, 0.32), kit.STEEL: ("8a8984", "cfccc4", 0.8, 0.36), kit.IRON: ("5b5550", "9a938a", 0.8, 0.42),
                   kit.PAPER: ("e2d3ad", "c9b488", 0.6, 0.90), kit.NOSE: ("dc8f88", "b8645e", 0.5, 0.36), kit.CLAW: ("efe8da", "cbbd9c", 0.4, 0.40), kit.TONGUE: ("c9702f", "b8605a", 0.2, 0.55),
                   kit.TOOTH: ("f6dfa6", "eccb86", 0.3, 0.45)}, own)
moves.record(me.rig, tally_moves.CLIPS, me.head_size, lead=0.05, springs={"ears": ("head", 0.75, 5.0, 0.42), "tail": ("chest", 1.0, 2.2, 0.40), "tip": ("chest", 1.5, 1.8, 0.36)})
me.finish()
