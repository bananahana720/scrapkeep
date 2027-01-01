"""What Tally does in the seat: quick small moves and dead stops between them. A pose is reached in three pictures, then held.

The head goes ahead of the body to look, the ears and the tail go on for a moment after everything else stands still. The hands are
never idle long: they tap, count, set the loupe right. Seconds, and the channels of seated_moves.py. Contact moments are the
ones the game's tables name for Tally.
"""
from seated_moves import GRIP, HELD_L, HELD_R, REST

BOTH = HELD_R | HELD_L


def paws(at, **more):
    """The same for both hands; the left one mirrors the right one."""
    return {side + k: v for side in ("r_", "l_") for k, v in ({"at": at} | more).items()}


def hold(until, start, pose):
    """The dead stop: the same pose at two moments."""
    return [(start, pose), (until, pose)]


# Riding the great blow: folded over the levers, nose ahead, ears back, eyes level.
RIDE = REST | {"hips": (4, 0, 0), "spine": (12, 0, 0), "chest": (10, 0, 0), "head": (2, 0, 0), "shrug": (0.014, 0.014), "ears": 38, "tail": (10, 6, 0), "tip": (8, 6, 0)}
# Where the right hand meets the two card tabs beside the seat.
TAB_1 = {"r_at": (0.500, 0.300, -0.195), "r_turn": (34, 4, 0), "r_open": 0.30}
TAB_2 = {"r_at": (0.500, 0.190, -0.170), "r_turn": (34, 8, 0), "r_open": 0.25}
TUG = {"r_at": (0.470, 0.290, 0.150), "r_turn": (-22, 10, 0), "r_open": 0.0}
LOUPE = {"r_at": (0.262, 0.290, 0.292), "r_turn": (-38, -14, 0), "r_open": 0.30, "r_pole": (0.8, 0, -0.4)}  # two fingers at the rim of the glass
UP = paws((0.430, 0.235, 0.265), turn=(-48, 14, 4), open=0.75, pole=(0.7, 0, -0.4))

CLIPS = {
    # A look to the right, a stop. The right hand ticks two things off on its lever. A look to the left, a stop. A sniff.
    "idle_loop": (100 / 24, [
        (0.0, REST),
        *hold(1.05, 0.42, {"head": (1, 20, 4), "chest": (0, 2, 0), "ears": 0, "tail": (0, 5, 0), "tip": (2, 8, 0)}),
        (1.22, {"head": (7, 9, 1), "chest": (2, 1, 0), "r_open": 0.0}),
        (1.34, {"r_open": 0.42}), (1.44, {"r_open": 0.0}), (1.60, {"r_open": 0.0}), (1.70, {"r_open": 0.42}), (1.80, {"r_open": 0.0}),
        (1.95, {"head": (7, 9, 1), "ears": 8}),
        *hold(2.90, 2.16, {"head": (-1, -19, -4), "chest": (-1, -2, 0), "ears": 0, "tail": (0, -6, 0), "tip": (-2, -9, 0)}),
        (3.12, {"head": (-4, -2, 0), "chest": (-2, 0, 0), "shrug": (0.005, 0.005)}),
        (3.24, {"head": (-1.5, -2, 0)}), (3.36, {"head": (-4.5, -2, 0)}), (3.48, {"head": (-1.5, -1, 0)}),
        (3.80, {"head": (0, 0, 0), "chest": (0, 0, 0), "shrug": (0, 0)}),
        (100 / 24, REST),
    ]),
    "ult_ride_loop": (33 / 24, [
        (0.0, RIDE),
        (0.30, {"spine": (14, 0, 0), "chest": (11, 0, 0), "head": (4, 0, 0), "tail": (10, -4, 0), "tip": (8, -8, 0), "ears": 42}),
        (0.68, {"spine": (12, 0, 0), "chest": (10, 0, 0), "head": (2, 0, 0), "ears": 36}),
        (1.00, {"spine": (13.5, 0, 0), "chest": (10.5, 0, 0), "head": (3.5, 0, 0), "tail": (10, 9, 0), "tip": (8, 14, 0), "ears": 42}),
        (33 / 24, RIDE),
    ]),
    # The ball lands: folds up like a spring, bounces once, then checks the right side and the left side.
    "drop_land": (52 / 24, [
        (0.0, REST),
        (0.09, {"sit": (0, 0, 0.004), "spine": (-4, 0, 0), "chest": (-3, 0, 0), "head": (-3, 0, 0), "shrug": (0.016, 0.016), "ears": 12}),
        (0.25, {"sit": (0, 0, -0.008), "hips": (4, 0, 0), "spine": (15, 0, 0), "chest": (12, 0, 0), "head": (9, 0, 0), "shrug": (0.018, 0.018), "ears": 40, "tail": (-10, 0, 0), "tip": (-16, 0, 0)}),
        (0.44, {"sit": (0, 0, 0.002), "hips": (-1, 0, 0), "spine": (-4, 0, 0), "chest": (-4, 0, 0), "head": (-4, 0, 0), "shrug": (0.006, 0.006), "ears": 6, "tail": (0, 0, 0), "tip": (0, 0, 0)}),
        (0.60, {"spine": (2, 0, 0), "chest": (2, 0, 0), "head": (2, 0, 0), "sit": (0, 0, 0)}),
        *hold(1.10, 0.80, {"head": (2, 24, 4), "spine": (0, 3, 0), "chest": (0, 3, 0), "ears": 0}),
        *hold(1.62, 1.32, {"head": (2, -24, -4), "spine": (0, -3, 0), "chest": (0, -3, 0), "ears": 0}),
        (1.84, {"head": (3, 0, 0), "spine": (0, 0, 0), "chest": (0, 0, 0), "shrug": (0, 0)}),
        (2.04, REST),
    ]),
    # Both hands up, fingers wide. A shake to each side with a stop at each end.
    "big_cheer": (67 / 24, [
        (0.0, REST),
        (0.17, {"hips": (2, 0, 0), "spine": (8, 0, 0), "chest": (6, 0, 0), "head": (6, 0, 0), "ears": 14} | BOTH),
        (0.30, paws((0.415, 0.315, 0.120), turn=(-16, 8, 0), open=0.5)),
        *hold(0.72, 0.50, {"hips": (-2, 0, 0), "spine": (-6, 0, 0), "chest": (-6, 0, 0), "head": (-9, 0, 0), "shrug": (0.034, 0.034), "jaw": 15, "ears": -6, "tail": (-10, 8, 0), "tip": (-14, 12, 0)} | UP),
        *hold(1.10, 0.92, {"spine": (-4, 0, 7), "chest": (-5, 0, 6), "head": (-7, 5, 7), "jaw": 17} | UP),
        *hold(1.50, 1.32, {"spine": (-4, 0, -7), "chest": (-5, 0, -6), "head": (-7, -5, -7), "jaw": 17, "tail": (-10, -8, 0)} | UP),
        (1.70, {"spine": (-6, 0, 0), "chest": (-6, 0, 0), "head": (-9, 0, 0), "jaw": 14, "shrug": (0.034, 0.034)} | UP),
        (1.94, {"spine": (2, 0, 0), "chest": (2, 0, 0), "head": (2, 0, 0), "shrug": (0.004, 0.004), "jaw": 0, "ears": 0} | paws((0.400, 0.330, 0.110), turn=(-14, 6, 0), open=0.45)),
        *hold(2.42, 2.12, {"head": (3, 9, 3)} | BOTH),
        (2.68, REST),
    ]),
    # Hit: the head goes down between the shoulders at once, one look over the left shoulder.
    "wince": (12 / 24, [
        (0.0, REST),
        *hold(0.20, 0.09, {"hips": (2, 0, 3), "spine": (8, 2, 5), "chest": (7, 3, 4), "shrug": (0.034, 0.038), "head": (9, 6, -5), "ears": 42, "jaw": 3}),
        (0.33, {"spine": (2, 0, 1), "chest": (2, 0, 1), "shrug": (0.012, 0.014), "head": (2, -9, 0), "ears": 14, "jaw": 0}),
        (0.46, REST),
    ]),
    # The run is over: a stop, ears down, then everything sinks. The nose hangs over the desk, the hands let go.
    "slump": (36 / 24, [
        (0.0, REST),
        *hold(0.26, 0.12, {"head": (-4, 0, 0), "chest": (-3, 0, 0), "shrug": (0.018, 0.018), "ears": 20} | BOTH),
        (0.44, paws((0.340, 0.370, 0.000), turn=(18, 0, 0), open=0.55)),
        *hold(1.04, 0.66, {"hips": (3, 0, 0), "spine": (13, 0, 0), "chest": (13, 0, 0), "head": (24, 0, -5), "shrug": (-0.016, -0.016), "ears": 46, "tail": (18, 0, 0), "tip": (22, 0, 0)} | paws((0.330, 0.330, -0.130), turn=(46, -6, 0), open=0.65)),
        (1.24, {"spine": (4, 0, 0), "chest": (4, 0, 0), "head": (9, 0, -1), "ears": 18} | paws((0.345, 0.370, -0.010), turn=(16, 0, 0), open=0.45)),
        (1.38, BOTH), (1.43, REST),
    ]),
    # That was close: stiff, a look back, a breath out, the left hand counts its fingers.
    "phew": (19 / 24, [
        (0.0, REST),
        (0.12, {"spine": (-3, 0, 0), "chest": (-4, 0, 0), "shrug": (0.028, 0.028), "head": (-4, 0, 0), "ears": 26, "l_open": 0}),
        *hold(0.48, 0.30, {"head": (3, 16, 4), "jaw": 6, "ears": 4, "l_open": 0.55}),
        (0.58, {"spine": (3, 0, 0), "chest": (4, 0, 0), "shrug": (-0.010, -0.010), "head": (5, 5, 0), "jaw": 3, "l_open": 0}),
        (0.74, REST),
    ]),
    "brace": (14 / 24, [
        (0.0, REST),
        *hold(0.36, 0.11, {"hips": (3, 0, 0), "spine": (14, 0, 0), "chest": (12, 0, 0), "shrug": (0.034, 0.034), "head": (4, 0, 0), "ears": 44, "jaw": 2, "tail": (8, 0, 0)}),
        (0.52, REST),
    ]),
    # A pull with the whole small body: down, then up with the lever hand high and the tail as a counterweight.
    "heave": (19 / 24, [
        (0.0, REST),
        (0.10, {"hips": (3, 0, 0), "spine": (9, 5, 2), "chest": (8, 5, 2), "head": (5, 0, 0), "shrug": (-0.010, 0.006), "ears": 24} | HELD_R),
        (0.19, {"r_at": (0.385, 0.335, 0.030), "r_turn": (-6, 8, 0)}),
        *hold(0.46, 0.34, {"hips": (-2, -1, 0), "spine": (-3, -2, -1), "chest": (-4, -3, -1), "head": (-5, 0, 0), "shrug": (0.034, 0), "jaw": 7, "ears": 10, "tail": (14, 0, 0), "tip": (12, 0, 0), "r_at": (0.420, 0.300, 0.215), "r_turn": (-42, 6, 0), "r_open": 0}),
        (0.60, {"spine": (2, 0, 0), "chest": (2, 0, 0), "shrug": (0.004, 0), "jaw": 0, "r_at": (0.365, 0.370, 0.105), "r_turn": (-12, 0, 0)}),
        (0.68, HELD_R), (0.75, REST),
    ]),
    # The class grows: a fresh page shown on the open palm, a stop, then both hands stamp it at 0.57 s.
    "class_up": (24 / 24, [
        (0.0, REST),
        *hold(0.33, 0.22, {"spine": (-3, 5, 0), "chest": (-3, 6, 0), "head": (-3, 6, 3), "shrug": (0.014, 0), "ears": -5, "jaw": 4, "l_at": GRIP, "l_turn": (0, 0, 0), "r_at": (0.400, 0.350, 0.150), "r_turn": (-34, 12, 0), "r_open": 0.85}),
        (0.45, {"spine": (-6, 0, 0), "chest": (-7, 0, 0), "head": (-6, 0, 0), "shrug": (0.034, 0.034), "jaw": 8} | paws((0.355, 0.335, 0.175), turn=(-26, 0, 0), open=0.5)),
        *hold(0.70, 0.567, {"hips": (3, 0, 0), "spine": (12, 0, 0), "chest": (11, 0, 0), "head": (9, 0, 0), "shrug": (-0.012, -0.012), "jaw": 2, "ears": 30} | paws((0.300, 0.405, 0.010), turn=(16, -4, 0), open=0.55)),
        (0.84, {"spine": (3, 0, 0), "chest": (3, 0, 0), "head": (3, 0, 0), "shrug": (0, 0), "ears": 6}),
        (0.90, BOTH), (0.95, REST),
    ]),
    # A card from the first tab: the hand is there at 0.17 s, deals flat ahead and stops.
    "cast_special": (12 / 24, [
        (0.0, REST),
        (0.055, {"r_at": (0.395, 0.375, 0.010), "r_turn": (10, 3, 0), "r_open": 0.45}),
        (0.155, {"spine": (4, 3, 8), "chest": (4, 4, 7), "head": (4, 8, 0), "shrug": (-0.014, 0.010), "ears": 16} | TAB_1),
        (0.19, TAB_1),
        *hold(0.36, 0.30, {"spine": (2, -4, 3), "chest": (2, -5, 3), "head": (0, -3, 0), "shrug": (0.010, 0), "ears": 0, "r_at": (0.430, 0.390, 0.035), "r_turn": (4, -10, 0), "r_open": 0.75}),
        (0.45, REST),
    ]),
    # The line: down on the second tab at once, then two short tugs on the tape, at 0.23 and 0.37 s.
    "cast_line": (12 / 24, [
        (0.0, REST),
        (0.11, {"spine": (5, 3, 6), "chest": (5, 4, 5), "head": (4, 4, 0), "shrug": (-0.010, 0.008), "ears": 20} | TAB_2),
        (0.135, TAB_2),
        (0.245, {"spine": (-3, 2, 0), "chest": (-3, 2, 0), "head": (-2, 2, 0), "shrug": (0.026, 0)} | TUG),
        (0.305, {"spine": (3, 2, 0), "chest": (3, 2, 0), "head": (2, 2, 0), "shrug": (0.004, 0), "r_at": (0.450, 0.320, 0.080), "r_turn": (-8, 8, 0)}),
        (0.37, {"spine": (-4, 1, 0), "chest": (-4, 1, 0), "head": (-3, 1, 0), "shrug": (0.026, 0), "r_at": (0.445, 0.315, 0.140), "r_turn": (-18, 8, 0)}),
        (0.475, REST),
    ]),
    # The great blow is ready: knuckles together before the chest, a stop, then the loupe is pulled down over the brow at 0.57 s.
    "ult_ready": (19 / 24, [
        (0.0, REST),
        *hold(0.31, 0.19, {"spine": (3, 0, 0), "chest": (3, 0, 0), "head": (5, 0, 0), "shrug": (0.018, 0.018), "ears": 20} | paws((0.215, 0.400, 0.000), turn=(4, -30, 0), open=0.0)),
        (0.41, {"l_at": (0.300, 0.400, 0.040), "l_turn": (0, -4, 0), "r_at": (0.310, 0.345, 0.190), "r_turn": (-24, -10, 0), "r_open": 0.30, "r_pole": (0.5, 0, -0.3)}),
        (0.51, {"spine": (-4, 0, 0), "chest": (-5, 0, 0), "head": (3, 0, 0), "shrug": (0.034, 0), "hat": 0} | LOUPE | HELD_L),
        (0.567, {"head": (9, 0, 0), "hat": 7, "ears": 28, "jaw": 4} | LOUPE | {"r_at": (0.266, 0.300, 0.262)}),
        (0.67, {"spine": (1, 0, 0), "chest": (1, 0, 0), "head": (3, 0, 0), "shrug": (0.004, 0), "jaw": 0, "hat": 0, "r_at": (0.330, 0.375, 0.120), "r_turn": (-10, 0, 0), "r_open": 0.2, "r_pole": (0, 0, 0)}),
        (0.75, REST),
    ]),
    "ult_windup": (8 / 24, [
        (0.0, REST),
        (0.09, {"spine": (-4, 0, 0), "chest": (-4, 0, 0), "head": (-3, 0, 0), "shrug": (0.016, 0.016), "ears": 10}),
        (0.24, RIDE), (8 / 24, RIDE),
    ]),
    # Out of the ride: the right fist goes up over the brow at 0.27 s with the whole back behind it, stands, and is back.
    "ult_strike": (12 / 24, [
        (0.0, RIDE),
        (0.07, {"spine": (14, 4, 0), "chest": (12, 5, 0), "r_at": (0.375, 0.350, 0.060), "r_turn": (-8, 6, 0)}),
        *hold(0.33, 0.255, {"hips": (-1, 0, 0), "spine": (-6, -4, -2), "chest": (-8, -5, -2), "head": (-8, 0, 0), "shrug": (0.040, 0), "jaw": 16, "ears": 12, "tail": (-8, 0, 0), "r_at": (0.395, 0.130, 0.420), "r_turn": (-58, 8, 0), "r_open": 0, "r_pole": (0.9, 0.3, -0.2)}),
        (0.43, {"spine": (8, 0, 0), "chest": (6, 0, 0), "head": (0, 0, 0), "jaw": 4, "r_at": (0.350, 0.375, 0.105), "r_turn": (-10, 0, 0), "r_pole": (0, 0, 0)}),
        (0.49, RIDE),
    ]),
    # The book is clapped shut before the chest at 0.23 s; a stop; the back falls into the seat.
    "ult_recover": (16 / 24, [
        (0.0, RIDE),
        (0.11, {"spine": (6, 0, 0), "chest": (4, 0, 0), "head": (2, 0, 0), "shrug": (0.012, 0.012)} | paws((0.350, 0.380, 0.030), turn=(0, 8, 0), open=0.7)),
        *hold(0.32, 0.233, {"spine": (6, 0, 0), "chest": (6, 0, 0), "head": (7, 0, 0), "shrug": (0.004, 0.004), "ears": 20} | paws((0.205, 0.405, -0.010), turn=(0, -32, 0), open=0.45)),
        *hold(0.52, 0.45, {"hips": (-2, 0, 0), "spine": (-5, 0, 0), "chest": (-5, 0, 0), "head": (-3, 0, 0), "jaw": 5, "ears": 0, "tail": (0, 0, 0), "tip": (0, 0, 0)} | BOTH),
        (0.62, REST),
    ]),
    # Two stamps in one: both hands off the levers and down on them at 0.17 s.
    "smash": (11 / 24, [
        (0.0, REST),
        (0.085, {"spine": (-5, 0, 0), "chest": (-5, 0, 0), "head": (-4, 0, 0), "shrug": (0.030, 0.030), "ears": 8} | paws((0.340, 0.365, 0.130), turn=(-20, 0, 0), open=0.35)),
        *hold(0.27, 0.165, {"hips": (4, 0, 0), "spine": (15, 0, 0), "chest": (13, 0, 0), "head": (8, 0, 0), "shrug": (-0.010, -0.010), "jaw": 5, "ears": 40, "tail": (-10, 0, 0)} | BOTH),
        (0.42, REST),
    ]),
    # Let out: a start, the loupe set right, a look through it, a leaf held up, a stamp, and a look round to see who saw.
    "unlock": (72 / 24, [
        (0.0, REST),
        *hold(0.24, 0.12, {"head": (-3, 9, 5), "chest": (-3, 2, 0), "shrug": (0.022, 0.022), "ears": -8} | HELD_R),
        (0.34, {"r_at": (0.325, 0.340, 0.180), "r_turn": (-22, -6, 0), "r_open": 0.30, "r_pole": (0.5, 0, -0.3)}),
        *hold(0.74, 0.46, {"head": (6, 0, 0), "chest": (-3, 0, 0), "spine": (-2, 0, 0), "shrug": (0.034, 0), "hat": 0, "ears": 4} | LOUPE),
        (0.60, {"hat": 4}),
        (0.92, {"hat": 0, "shrug": (0.004, 0), "r_at": (0.335, 0.370, 0.120), "r_turn": (-10, 0, 0), "r_open": 0.2, "r_pole": (0, 0, 0)}),
        *hold(1.42, 1.08, {"hips": (3, 0, 0), "spine": (9, 0, 0), "chest": (8, 0, 0), "head": (1, 0, 4), "shrug": (0.010, 0.010), "ears": 0} | BOTH),
        (1.60, {"spine": (0, 0, 0), "chest": (0, 0, 0)} | paws((0.350, 0.355, 0.120), turn=(-16, 0, 0), open=0.45)),
        *hold(1.90, 1.79, {"hips": (-2, 0, 0), "spine": (-6, 0, 0), "chest": (-6, 0, 0), "head": (-7, 0, 0), "shrug": (0.034, 0.034), "jaw": 9, "ears": -6} | paws((0.380, 0.290, 0.235), turn=(-38, 6, 0), open=0.45, pole=(0.5, 0, -0.3))),
        *hold(2.16, 2.033, {"hips": (3, 0, 0), "spine": (12, 0, 0), "chest": (11, 0, 0), "head": (8, 0, 0), "shrug": (-0.010, -0.010), "jaw": 2, "ears": 34} | paws((0.310, 0.405, 0.020), turn=(12, -2, 0), open=0.40, pole=(0, 0, 0))),
        (2.34, {"hips": (0, 0, 0), "spine": (0, 0, 0), "chest": (-1, 0, 0), "shrug": (0, 0), "jaw": 0, "ears": 0} | BOTH),
        *hold(2.70, 2.46, {"head": (0, 20, 4)}),
        (2.92, REST),
    ]),
}
