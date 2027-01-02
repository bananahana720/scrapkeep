"""How Rivet moves. Heavy and sure: he leans into the work with his whole back, looks at it over the snout and then lets go at once.
The back leads, the head follows by a little, the claws arrive last and stay where they have hold. Ears and crest come after him and settle.

Limits: elbow 0 to 150 and one way only; an arm stays clear of cheek and snout, so the head comes up when the claws meet on the lap bar;
bowing leaves the face in sight, and no bone is stretched to reach.

Beats, in seconds (claws meet them exactly, hips and chest go first):
  cast_special lever .267, home .367    cast_line winch .167       smash leans with the skid from .30
  brace down .125                       class_up visor up .25, snaps down .75, nod .875
  ult_ready knocks on the visor rim at .167 and .433               ult_windup on the lap bar at .167
  ult_ride_loop two slow heaves         ult_strike looks left .125, hauls back through the middle .20, right .33
  ult_recover lets go, grips .208, knocks on the dial .433

reclip.py writes these into the finished model. The other clips are still the ones the model came with.
"""
import acting

FPS = acting.FPS
# His clips have lengths of their own, in keys.
LENGTHS = {"class_up": 28, "smash": 16, "ult_ready": 19, "ult_recover": 16, "ult_ride_loop": 33, "ult_strike": 14, "ult_windup": 8, "cast_line": 12, "cast_special": 14, "brace": 14}
HOLD = {"hips": (0, 0, 0), "sit": (0, 0, 0), "low": (0, 0, 0), "chest": (0, 0, 0), "look": (0, 0, 0), "nod": (0, 0, 0), "shrug": 0.0, "jaw": 0.0, "r_at": (0, 0, 0), "l_at": (0, 0, 0),
        "r_turn": (0, 0, 0), "l_turn": (0, 0, 0), "r_curl": 0.0, "l_curl": 0.0, "crest": (0, 0, 0), "ears": (0, 0, 0), "glass": 0.0}
# Both claws on the lap bar, and the weight of the back behind them.
BAR = {"r_at": (-0.180, -0.020, 0.010), "l_at": (-0.180, -0.020, 0.010)}
RIDE = HOLD | BAR | {"hips": (1, 0, 0), "low": (2, 0, 0), "chest": (2, 0, 0), "look": (-2, 0, 0), "sit": (0, 0, 0.004), "r_curl": 25.0, "l_curl": 25.0}
WHOLE = lambda name: LENGTHS[name] / FPS
# Where the claw is, from its grip: on the lever, at the end of its throw, on the winch, and beside the visor's rim.
LEVER, HOME, WINCH = (0.200, -0.060, -0.130), (0.200, -0.130, -0.140), (0.200, -0.180, -0.140)
RIM, CLEAR = (-0.045, -0.040, 0.130), (0.060, -0.060, 0.200)


def heaves():
    """He works the bar: down into it, and up a little to the other side."""
    whole, keys = WHOLE("ult_ride_loop"), []
    for k, side in ((0, 1), (1, -1)):
        t = whole * k / 2
        keys.append((t, RIDE | {"look": (-2, 3 * side, 0)}))
        keys.append((t + whole * 0.17, RIDE | {"hips": (5, 0, 0), "low": (4, 0, 0), "chest": (4, -2 * side, 0), "sit": (0, 0, -0.008), "look": (1, 0, side), "r_curl": 30.0, "l_curl": 30.0, "shrug": 3.0}))
        keys.append((t + whole * 0.34, RIDE | {"hips": (-1, 0, 0), "low": (0, 0, 0), "chest": (0, -3 * side, side), "sit": (0, 0, 0.010), "look": (-4, -3 * side, 0)}))
    return keys + [(whole, keys[0][1])]


START = heaves()[0][1]
CLIPS = {
    "brace": [
        (0.0, HOLD), (0.150, HOLD | {"hips": (17, 0, 0), "low": (14, 0, 0), "chest": (15, 0, 0), "look": (31, 0, 0), "sit": (0, -0.050, -0.090), "shrug": 20.0, "ears": (-32, 0, 0), "r_curl": 16.0, "l_curl": 16.0}),
        (0.33, {"hips": (14, 0, 0), "low": (11, 0, 0), "chest": (12, 0, 0), "look": (23, 0, 0), "sit": (0, -0.040, -0.070), "shrug": 16.0, "ears": (-24, 0, 0)}), (WHOLE("brace"), HOLD)],
    "cast_special": [
        (0.0, HOLD), (0.140, {"hips": (-5, 5, -2), "low": (-2, 2, 0), "chest": (-5, 9, 0), "look": (-3, 14, 3), "r_at": (0.170, -0.070, 0.010), "sit": (0, 0, 0.012), "r_curl": -10.0}),
        (0.267, {"hips": (5, 7, 7), "low": (4, 3, 4), "chest": (9, 11, 8), "look": (9, 24, 7), "sit": (0.022, 0, -0.018), "r_at": LEVER, "r_curl": 22.0, "shrug": 5.0}),
        (0.367, {"hips": (7, 7, 9), "low": (5, 3, 4), "chest": (11, 10, 9), "look": (12, 20, 8), "sit": (0.026, 0, -0.030), "r_at": HOME, "r_curl": 22.0}), (WHOLE("cast_special"), HOLD)],
    "cast_line": [
        (0.0, HOLD), (0.085, {"hips": (3, 4, 2), "chest": (3, 7, 3), "look": (4, 12, 3), "r_at": (0.165, -0.090, -0.040), "r_curl": -8.0}),
        (0.167, {"hips": (4, 7, 6), "low": (3, 2, 2), "chest": (6, 12, 6), "look": (9, 22, 6), "sit": (0.016, 0, -0.014), "r_at": WINCH, "r_curl": 28.0}),
        (0.30, {"hips": (-9, 7, 4), "low": (-6, 2, 0), "chest": (-9, 14, 3), "look": (-4, 25, 1), "sit": (0.006, -0.026, 0.006), "r_at": (0.200, -0.190, -0.140), "r_curl": 28.0}), (WHOLE("cast_line"), HOLD)],
    "smash": [
        (0.0, HOLD), (0.150, {"hips": (-1, 0, -6), "low": (0, 0, -3), "chest": (0, 0, -5), "look": (0, 0, -6), "sit": (-0.008, 0, 0.008)}),
        (0.30, {"hips": (5, 0, 10), "low": (3, 0, 6), "chest": (7, 0, 7), "look": (6, 0, 4), "sit": (0.020, 0, -0.030), "shrug": 10.0, "r_curl": 16.0, "l_curl": 16.0}),
        (0.43, {"hips": (4, 0, 8), "low": (2, 0, 5), "chest": (5, 0, 6), "look": (6, 0, 5), "sit": (0.016, 0, -0.018), "shrug": 7.0}), (WHOLE("smash"), HOLD)],
    "class_up": [
        (0.0, HOLD), (0.10, {"hips": (3, 0, 0), "chest": (4, 0, 0), "look": (5, 0, 0), "sit": (0, 0, -0.012), "glass": 0.0}),
        (0.27, {"hips": (-4, 0, 0), "low": (-3, 0, 0), "chest": (-5, 0, 0), "look": (-6, 0, 4), "sit": (0, 0, 0.014), "jaw": 0.0, "glass": -44.0, "shrug": -3.0}),
        (0.40, {"jaw": -9.0}), (0.62, {"hips": (-4, 0, 0), "low": (-3, 0, 0), "chest": (-5, 0, 0), "look": (-5, 0, 7), "sit": (0, 0, 0.012), "jaw": -8.0, "glass": -44.0}), (0.75, {"glass": 0.0, "jaw": 0.0}),
        (0.875, {"hips": (3, 0, 0), "low": (2, 0, 0), "chest": (4, 0, 0), "look": (12, 0, 0), "sit": (0, 0, -0.010), "shrug": 2.0}), (WHOLE("class_up"), HOLD)],
    "ult_ready": [
        (0.0, HOLD), (0.167, {"chest": (2, 4, 1), "hips": (2, 0, 0), "look": (4, 17, 7), "r_at": RIM, "r_curl": 30.0, "r_turn": (0, 0, 0)}),
        (0.29, {"chest": (-1, 5, 0), "look": (-2, 9, -2), "r_at": CLEAR, "r_turn": (-12, 0, 0)}),
        (0.433, {"chest": (3, 4, 1), "hips": (3, 0, 0), "look": (6, 18, 8), "r_at": RIM, "r_curl": 30.0, "r_turn": (0, 0, 0)}),
        (0.56, {"chest": (4, 1, 0), "hips": (4, 0, 0), "look": (9, 2, 0), "sit": (0, 0, -0.012), "r_at": (0.010, -0.060, 0.080), "r_curl": 10.0}), (WHOLE("ult_ready"), HOLD)],
    "ult_windup": [
        (0.0, HOLD), (0.085, {"hips": (-2, 0, 0), "chest": (-2, 0, 0), "look": (-2, 0, 0), "r_at": (-0.070, -0.040, 0.030), "l_at": (-0.070, -0.040, 0.030), "r_curl": -10.0, "l_curl": -10.0}),
        (0.167, BAR | {"r_curl": 25.0, "l_curl": 25.0}), (WHOLE("ult_windup"), START)],
    "ult_ride_loop": heaves(),
    "ult_strike": [
        (0.0, START), (0.125, RIDE | {"hips": (1, -3, -3), "low": (2, 0, 0), "chest": (0, -7, -4), "look": (-7, -17, -6), "l_at": (-0.140, -0.020, -0.005), "sit": (0, 0, 0.000), "r_curl": 20.0, "l_curl": 20.0}),
        (0.20, {"hips": (-4, 0, 0), "low": (-3, 0, 0), "chest": (-4, 0, 0), "look": (-9, 0, 0), "sit": (0, -0.006, 0.006), "shrug": 4.0, "l_at": BAR["l_at"], "r_at": BAR["r_at"], "r_curl": 24.0, "l_curl": 24.0}),
        (0.33, {"hips": (1, 4, 3), "low": (1, 0, 0), "chest": (-1, 9, 4), "look": (-7, 18, 6), "r_at": (-0.140, -0.020, -0.005), "sit": (0, 0, 0.002), "shrug": 0.0, "r_curl": 20.0, "l_curl": 20.0}), (WHOLE("ult_strike"), START)],
    "ult_recover": [
        (0.0, START), (0.11, {"hips": (-2, 0, 0), "low": (0, 0, 0), "chest": (-3, 0, 0), "look": (-3, 0, 0), "sit": (0, 0, 0.004), "r_at": (-0.090, -0.040, 0.040), "l_at": (-0.090, -0.040, 0.040), "r_curl": -10.0, "l_curl": -10.0}),
        (0.208, {"r_at": (0, 0, 0), "l_at": (0, 0, 0), "l_curl": 0.0}), (0.33, {"r_at": (0.005, -0.020, 0.045), "r_curl": -4.0, "chest": (1, 0, 0), "look": (3, 5, 2)}),
        (0.433, {"r_at": (0, 0.012, -0.004), "r_curl": 12.0, "chest": (3, 0, 0), "hips": (2, 0, 0), "look": (7, 7, 2), "sit": (0, 0, -0.008)}), (WHOLE("ult_recover"), HOLD)],
}
LOOSE = {"crest": ("crest", 210, 15, 0.45, (0, 0, 0)), "ears": ({"ear.L": 1.0, "ear.R": 1.0}, 260, 17, 0.35, (0, 0, 0)), "glass": ("goggles", 1600, 62, 0, 0.0)}


def stage(at):
    return acting.Stage(at, CLIPS, LOOSE, still=0.25, lengths=LENGTHS)
