"""What Tarn does in his seat: the slowest and heaviest of the pilots. A long wind-up, one blow, a long way back to rest.

He leans with his whole weight, his paws leave the levers only for a blow or a roar, and his head stays level over all of it.
Seconds, and the channels of seated_moves.py. Contact moments are the ones the game's tables name for him.
"""
from seated_moves import GRIP, HELD_L, HELD_R, REST

BOTH = HELD_R | HELD_L
STILL = {k: REST[k] for k in ("sit", "hips", "spine", "chest", "shrug", "jaw", "ears", "tail", "tip", "hat")}


def paws(at, **more):
    """The same for both paws; the left one mirrors the right one."""
    return {side + k: v for side in ("r_", "l_") for k, v in ({"at": at} | more).items()}


# Riding the great blow: low over the levers, head under the shoulders, ears flat, eyes level.
RIDE = REST | {"hips": (3, 0, 0), "spine": (11, 0, 0), "chest": (10, 0, 0), "head": (5, 0, 0), "shrug": (0.018, 0.018), "ears": 34, "tail": (8, -6, 0), "tip": (10, -8, 0)}
UP = paws((0.495, 0.170, 0.235), turn=(-48, 22, 8), open=0.55, pole=(0.9, -0.3, -0.5))  # fists beside the ruff, claws out

# Where the right paw meets the two levers beside the seat.
CLAMP = {"r_at": (0.500, 0.327, -0.031), "r_turn": (14, 6, 0), "r_open": 0.10}
DRUM = {"r_at": (0.500, 0.212, -0.031), "r_turn": (6, 14, 0), "r_open": 0.10}

CLIPS = {
    # Breath, a slow look to the right and back, one paw takes its lever anew.
    "idle_loop": (100 / 24, [
        (0.0, REST),
        (0.95, {"chest": (-2.2, 0, 0), "shrug": (0.006, 0.006), "head": (0, 3, 0), "tail": (0, 7, 0), "tip": (2, 9, 0)}),
        (1.55, {"head": (2, 17, 1.5), "spine": (0.8, 3, 0), "hips": (0, 0, 0.6)}),
        (2.00, {"chest": (1.0, 1, 0), "shrug": (0, 0), "tail": (0, 0, 0), "ears": 0}),
        (2.30, {"head": (2, 18, 1.5), "r_open": 0, "ears": 9}),
        (2.55, {"r_open": 0.34, "ears": 0}),
        (2.90, {"r_open": 0, "spine": (0.8, 3, 0), "tail": (0, -7, 0), "tip": (-2, -9, 0)}),
        (3.05, {"head": (0, 1, 0), "chest": (-2.0, 0, 0), "shrug": (0.006, 0.006)}),
        (100 / 24, REST),
    ]),
    "ult_ride_loop": (33 / 24, [
        (0.0, RIDE),
        (0.46, {"spine": (12.5, 0, 0), "chest": (11.5, 0, 0), "head": (6.5, 0, 0), "shrug": (0.022, 0.022), "tail": (8, -2, 0), "tip": (10, 5, 0)}),
        (0.96, {"spine": (10, 0, 0), "chest": (9, 0, 0), "head": (4, 0, 0), "shrug": (0.016, 0.016), "tail": (8, -10, 0), "tip": (10, -15, 0)}),
        (33 / 24, RIDE),
    ]),
    # The ball lands: he sinks, the chest follows, the head last, and he rises again in one long push.
    "drop_land": (52 / 24, [
        (0.0, REST),
        (0.14, {"sit": (0, 0, 0.004), "spine": (-3, 0, 0), "chest": (-2, 0, 0), "head": (-2, 0, 0), "shrug": (0.012, 0.012)}),
        (0.40, {"sit": (0, 0.004, -0.008), "hips": (4, 0, 0), "spine": (13, 0, 0), "chest": (11, 0, 0), "head": (10, 0, 0), "shrug": (-0.012, -0.012), "jaw": 0, "ears": 30, "tail": (-8, 0, 0), "tip": (-14, 0, 0)}),
        (0.56, {"spine": (14, 0, 0), "head": (13, 0, 0), "jaw": 7, "ears": 34}),
        (1.02, {"hips": (-1, 0, 0), "spine": (-3, 0, 0), "chest": (-3, 0, 0), "head": (-3, 0, 0), "shrug": (0.010, 0.010), "sit": (0, 0, 0), "jaw": 0, "ears": 8}),
        (1.36, {"head": (-1, 11, 2), "chest": (-1, 2, 0)} | HELD_R),
        (1.62, {"head": (0, 11, 2), "spine": (1, 0, 0), "shrug": (0, 0)}),
        (2.02, REST),
    ]),
    # A roar with both fists up. The body goes down for it first.
    "big_cheer": (67 / 24, [
        (0.0, REST),
        (0.30, {"hips": (3, 0, 0), "spine": (9, 0, 0), "chest": (7, 0, 0), "head": (9, 0, 0), "shrug": (-0.008, -0.008), "ears": 14} | BOTH),
        (0.52, paws((0.455, 0.285, 0.090), turn=(-18, 10, 0), open=0.4)),
        (0.80, {"hips": (-3, 0, 0), "spine": (-7, 0, 0), "chest": (-7, 0, 0), "head": (-13, 0, 0), "shrug": (0.034, 0.034), "jaw": 24, "ears": 24, "tail": (-14, 8, 0), "tip": (-20, 10, 0)} | UP),
        (1.15, {"head": (-14, -10, 0), "jaw": 27} | paws((0.500, 0.150, 0.225), turn=(-50, 24, 10), open=0.60)),
        (1.55, {"head": (-13, 10, 0), "jaw": 25, "spine": (-6, 0, 0), "chest": (-7, 0, 0), "tail": (-14, -8, 0)} | UP),
        (1.82, {"jaw": 8, "head": (-6, 3, 0), "ears": 10} | paws((0.480, 0.215, 0.180), turn=(-36, 16, 4), open=0.45)),
        (2.10, {"spine": (3, 0, 0), "chest": (3, 0, 0), "shrug": (0.004, 0.004), "jaw": 0} | paws((0.400, 0.340, 0.085), turn=(-10, 4, 0), open=0.45)),
        (2.34, {"head": (3, 0, 0)} | BOTH),
        (2.62, REST),
    ]),
    # Struck from the left: the trunk goes, the head comes after it and hangs behind.
    "wince": (12 / 24, [
        (0.0, REST),
        (0.10, {"hips": (0, 0, 3), "spine": (4, 3, 6), "chest": (5, 4, 5), "shrug": (0.022, 0.030), "head": (4, 4, -4), "ears": 30, "jaw": 3}),
        (0.18, {"head": (10, 13, 5), "ears": 36, "spine": (3, 3, 5), "jaw": 6}),
        (0.32, {"head": (5, 6, 2), "chest": (1, 1, 1), "spine": (1, 1, 1), "shrug": (0.008, 0.010), "jaw": 1}),
        (0.46, REST),
    ]),
    # The run is over: the weight wins. The paws slide off the levers and hang over his knees.
    "slump": (36 / 24, [
        (0.0, REST),
        (0.22, {"spine": (-2, 0, 0), "chest": (-2, 0, 0), "head": (-4, 0, 0), "shrug": (0.016, 0.016)} | BOTH),
        (0.46, paws((0.345, 0.375, 0.000), turn=(18, 0, 0), open=0.45)),
        (0.72, {"hips": (3, 0, 0), "spine": (11, 0, 0), "chest": (12, 0, 0), "head": (24, 0, 3), "shrug": (-0.018, -0.018), "jaw": 5, "ears": 20, "tail": (14, 0, 0), "tip": (16, 0, 0)} | paws((0.350, 0.330, -0.140), turn=(42, -6, 0), open=0.50)),
        (0.98, {"head": (27, 2, 3), "spine": (12, 0, 0)} | paws((0.350, 0.325, -0.146), turn=(44, -6, 0), open=0.50)),
        (1.20, {"spine": (5, 0, 0), "chest": (5, 0, 0), "head": (12, 0, 1), "jaw": 0} | paws((0.350, 0.370, -0.020), turn=(16, 0, 0), open=0.40)),
        (1.38, BOTH), (1.42, REST),
    ]),
    # That was close: the breath goes out, the shoulders fall, the left paw opens and closes.
    "phew": (19 / 24, [
        (0.0, REST),
        (0.18, {"spine": (-3, 0, 0), "chest": (-4, 0, 0), "shrug": (0.022, 0.022), "head": (-5, 3, 0), "l_open": 0}),
        (0.40, {"head": (4, 16, 3), "jaw": 9, "l_open": 0.45, "ears": 6}),
        (0.52, {"spine": (4, 0, 0), "chest": (5, 0, 0), "shrug": (-0.012, -0.012), "head": (5, 15, 3), "jaw": 5}),
        (0.64, {"l_open": 0}),
        (0.74, REST),
    ]),
    # Braced: shoulders over the levers, head under them, nothing moves but the ears.
    "brace": (14 / 24, [
        (0.0, REST),
        (0.13, {"hips": (3, 0, 0), "spine": (12, 0, 0), "chest": (11, 0, 0), "shrug": (0.022, 0.022), "head": (7, 0, 0), "ears": 32, "jaw": 4}),
        (0.30, {"hips": (3, 0, 0), "spine": (13, 0, 0), "chest": (11, 0, 0), "shrug": (0.020, 0.020), "head": (9, 0, 0), "ears": 34, "jaw": 4}),
        (0.52, REST),
    ]),
    # A heavy uppercut from the right shoulder; the left arm holds the whole of it.
    "heave": (19 / 24, [
        (0.0, REST),
        (0.09, {"hips": (0, 4, 0), "spine": (6, 9, 3), "chest": (5, 8, 3), "head": (4, 0, 0), "shrug": (-0.012, 0.010)} | HELD_R),
        (0.20, {"r_at": (0.400, 0.300, 0.000), "r_turn": (-8, 12, 0), "ears": 18}),
        (0.40, {"hips": (0, -4, 0), "spine": (-3, -9, -2), "chest": (-4, -10, -3), "head": (-5, 0, 0), "shrug": (0.036, 0), "jaw": 13, "r_at": (0.440, 0.335, 0.235), "r_turn": (-46, 4, 0)}),
        (0.48, {"r_at": (0.440, 0.330, 0.240), "r_turn": (-48, 4, 0), "jaw": 13, "head": (-5, 0, 0)}),
        (0.61, {"spine": (2, -1, 0), "chest": (2, -1, 0), "shrug": (0.006, 0), "jaw": 2, "r_at": (0.375, 0.375, 0.110), "r_turn": (-14, 0, 0)}),
        (0.69, HELD_R), (0.75, REST),
    ]),
    # The class grows: he coils, throws the chest open and roars.
    "class_up": (28 / 24, [
        (0.0, REST),
        (0.19, {"hips": (3, 0, 0), "spine": (9, 0, 0), "chest": (8, 0, 0), "head": (9, 0, 0), "shrug": (0.016, 0.016), "ears": 16} | BOTH),
        (0.32, paws((0.440, 0.290, 0.060), turn=(-10, 8, 0), open=0.35)),
        (0.50, {"hips": (-3, 0, 0), "spine": (-6, 0, 0), "chest": (-8, 0, 0), "head": (-12, 0, 0), "shrug": (0.030, 0.030), "jaw": 26, "ears": 26, "tail": (-12, 0, 0), "tip": (-16, 0, 0)} | paws((0.500, 0.205, 0.155), turn=(-34, 26, 10), open=0.60)),
        (0.74, {"spine": (-6, 0, 0), "chest": (-8, 0, 0), "head": (-12, 0, 0), "jaw": 24} | paws((0.505, 0.195, 0.150), turn=(-36, 28, 10), open=0.65)),
        (0.92, {"jaw": 4, "spine": (2, 0, 0), "chest": (2, 0, 0), "head": (0, 0, 0), "shrug": (0.004, 0.004)} | paws((0.390, 0.350, 0.080), turn=(-8, 2, 0), open=0.45)),
        (1.05, BOTH), (1.13, REST),
    ]),
    # The clamp: the right paw goes up and comes down on the clamp lever beside him with the body behind it. It lands at 0.23 s.
    "cast_special": (16 / 24, [
        (0.0, REST),
        (0.11, {"spine": (-5, 4, 0), "chest": (-5, 5, 0), "head": (-2, 0, 0), "shrug": (0.026, 0), "r_at": (0.415, 0.340, 0.090), "r_turn": (-20, 8, 0), "r_open": 0.45}),
        (0.215, CLAMP),
        (0.233, {"hips": (3, 0, 2), "spine": (9, 2, 5), "chest": (8, 3, 5), "head": (7, 0, 0), "shrug": (-0.012, 0), "ears": 26, "jaw": 7}),
        (0.36, {"spine": (10, 2, 5), "chest": (8, 3, 5), "head": (8, 0, 0), "jaw": 7, "ears": 24} | CLAMP),
        (0.50, {"r_at": (0.405, 0.370, 0.040), "r_turn": (0, 4, 0), "r_open": 0.40}),
        (0.61, REST),
    ]),
    # The line: the right paw swings wide and hauls the drum lever down at 0.23 s, then he leans back and his shoulders take the pull.
    "cast_line": (19 / 24, [
        (0.0, REST),
        (0.10, {"spine": (-3, 7, 0), "chest": (-3, 9, 0), "head": (-2, 0, 0), "shrug": (0.020, 0), "r_at": (0.420, 0.330, 0.085), "r_turn": (-16, 12, 0), "r_open": 0.45}),
        (0.215, DRUM),
        (0.233, {"hips": (3, -2, 2), "spine": (6, 3, 4), "chest": (6, 4, 4), "head": (5, 0, 0), "shrug": (-0.010, 0), "jaw": 8, "ears": 24}),
        (0.40, {"hips": (-3, 0, 0), "spine": (-7, 5, 0), "chest": (-7, 6, 0), "head": (-3, 0, 0), "shrug": (0.012, 0.010), "jaw": 11, "ears": 28} | DRUM),
        (0.58, {"spine": (-3, 2, 0), "chest": (-3, 2, 0), "jaw": 3, "r_at": (0.415, 0.345, 0.035), "r_turn": (-4, 6, 0), "r_open": 0.45}),
        (0.73, REST),
    ]),
    # The great blow is ready: the shoulders swell, a short growl.
    "ult_ready": (14 / 24, [
        (0.0, REST),
        (0.17, {"spine": (7, 0, 0), "chest": (6, 0, 0), "head": (5, 0, 0), "shrug": (0.028, 0.028), "jaw": 9, "ears": 24}),
        (0.36, {"spine": (-4, 0, 0), "chest": (-6, 0, 0), "head": (-6, 0, 0), "shrug": (0.012, 0.012), "jaw": 5, "ears": 8}),
        (0.52, REST),
    ]),
    "ult_windup": (8 / 24, [
        (0.0, REST),
        (0.10, {"spine": (-3, 0, 0), "chest": (-3, 0, 0), "head": (-2, 0, 0), "shrug": (0.010, 0.010)}),
        (0.30, RIDE),
    ]),
    # Both paws wide and through: the claws cross in front of him. Out of the ride and back into it.
    "ult_strike": (14 / 24, [
        (0.0, RIDE),
        (0.13, {"spine": (-3, 0, 0), "chest": (-6, 0, 0), "head": (-6, 0, 0), "shrug": (0.030, 0.030), "jaw": 24} | paws((0.490, 0.235, 0.140), turn=(-26, 26, 6), open=0.65)),
        (0.29, {"hips": (4, 0, 0), "spine": (13, 0, 0), "chest": (12, 0, 0), "head": (2, 0, 0), "shrug": (0.006, 0.006), "jaw": 26} | paws((0.215, 0.445, -0.020), turn=(8, -20, 0), open=0.65)),
        (0.36, {"jaw": 20} | paws((0.210, 0.440, -0.045), turn=(12, -22, 0), open=0.60)),
        (0.47, paws((0.310, 0.420, 0.035), turn=(3, -4, 0), open=0.50)),
        (0.54, RIDE),
    ]),
    "ult_recover": (19 / 24, [
        (0.0, RIDE),
        (0.15, {"hips": (4, 0, 0), "spine": (14, 0, 0), "chest": (12, 0, 0), "head": (13, 0, 0), "shrug": (-0.010, -0.010), "jaw": 6, "ears": 36, "tail": (-6, 0, 0)}),
        (0.40, {"hips": (-1, 0, 0), "spine": (-3, 0, 0), "chest": (-4, 0, 0), "head": (-4, 0, 0), "shrug": (0.014, 0.014), "jaw": 3, "ears": 8}),
        (0.58, {"spine": (1.5, 0, 0), "chest": (1.5, 0, 0), "head": (1, 0, 0), "shrug": (0, 0), "jaw": 0}),
        (0.74, REST),
    ]),
    # One paw up, one paw down, and the trunk lands with it at 0.23 s.
    "smash": (14 / 24, [
        (0.0, REST),
        (0.12, {"spine": (-6, 3, 0), "chest": (-7, 4, 0), "head": (-4, 0, 0), "shrug": (0.034, 0.010), "r_at": (0.385, 0.310, 0.185), "r_turn": (-40, 2, 0), "r_open": 0.2, "ears": 8}),
        (0.233, {"hips": (4, 0, 2), "spine": (14, -4, 3), "chest": (12, -4, 3), "head": (11, 0, 0), "shrug": (-0.018, -0.010), "jaw": 15, "ears": 34} | HELD_R),
        (0.34, {"spine": (14, -4, 3), "chest": (12, -4, 3), "head": (13, 0, 0), "jaw": 12}),
        (0.52, REST),
    ]),
    # He is let out: looks up, looks both ways, rises, roars once, takes the levers as if they had always been his.
    "unlock": (72 / 24, [
        (0.0, REST),
        (0.25, {"head": (8, 0, 0), "spine": (3, 0, 0), "chest": (3, 0, 0)}),
        (0.62, {"head": (-3, 20, 2), "spine": (0, 3, 0), "ears": 0}),
        (0.82, {"head": (-3, 21, 2)}),
        (1.14, {"head": (-3, -20, -2), "spine": (0, -3, 0), "chest": (0, 0, 0)} | BOTH),
        (1.36, {"hips": (3, 0, 0), "spine": (8, 0, 0), "chest": (7, 0, 0), "head": (8, 0, 0), "shrug": (0.006, 0.006)} | paws((0.410, 0.320, 0.070), turn=(-8, 6, 0), open=0.45)),
        (1.68, {"hips": (-3, 0, 0), "spine": (-7, 0, 0), "chest": (-7, 0, 0), "head": (-13, 0, 0), "shrug": (0.034, 0.034), "jaw": 27, "ears": 26, "tail": (-14, 6, 0), "tip": (-20, 8, 0)} | UP),
        (2.04, {"spine": (-7, 0, 0), "chest": (-7, 0, 0), "head": (-13, 4, 0), "jaw": 24} | UP),
        (2.32, {"jaw": 5, "spine": (2, 0, 0), "chest": (3, 0, 0), "head": (2, 0, 0), "shrug": (0.004, 0.004)} | paws((0.410, 0.330, 0.095), turn=(-14, 4, 0), open=0.45)),
        (2.54, {"jaw": 0} | BOTH),
        (2.86, REST),
    ]),
}
