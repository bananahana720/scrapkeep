"""How Kest moves. The head hangs still in the air while the body works under it; it turns in quick short steps and then stands.
Feathers answer last: wings, tail and crown run behind on springs and settle after he has stopped.

Limits: elbow 0 to 150 and one way only; head never tipped sideways past 14; a hand stays outside his cheeks, so a raised hand
goes beside the head and never before it. The body leans back no more than 7 degrees while a hand holds a lever, or the arm runs out.

Beats, in seconds (hands meet them exactly, hips and chest go first):
  cast_special plunger .167             cast_line key .167         smash (left) raise .10, down .20
  heave pull .33 with one wing beat     wince hit .08              drop_land pressed .10, up .30, looks 1.0 and 1.4
  class_up wings open .36               big_cheer up .35, pumps .85 1.25 1.65          unlock open .55 to 1.25, bow 1.6
  ult_windup into the hover             ult_ride_loop four beats   ult_strike stoop .30    ult_recover folds .35
  slump sinks to .60, stays to .98, sits up again
"""
import acting

HOLD = {"hips": (0, 0, 0), "sit": (0, 0, 0), "low": (0, 0, 0), "chest": (0, 0, 0), "look": (0, 0, 0), "nod": (0, 0, 0), "shrug": 0.0, "jaw": 0.0, "r_at": (0, 0, 0), "l_at": (0, 0, 0),
        "r_turn": (0, 0, 0), "l_turn": (0, 0, 0), "r_curl": 0.0, "l_curl": 0.0, "wing": (0, 0, 0), "fan": 0.0, "tail": (0, 0, 0), "crest": 0.0}
# The hover: arms wide, wings open, tail spread, bent a little over what is below.
RIDE = HOLD | {"hips": (6, 0, 0), "low": (5, 0, 0), "chest": (5, 0, 0), "look": (7, 0, 0), "sit": (0, 0, 0.012), "r_at": (0.25, -0.25, 0.07), "l_at": (0.25, -0.25, 0.07), "r_curl": -22.0, "l_curl": -22.0,
               "wing": (12, 66, 0), "fan": 17.0, "tail": (4, 0, 0), "crest": 14.0}
WHOLE = lambda name: acting.KEYS[name] / acting.FPS


def hover():
    """Four shallow beats a round; the body gives by a finger's breadth and the head by nothing."""
    whole, keys = WHOLE("ult_ride_loop"), []
    for k in range(4):
        t, side = whole * k / 4, (1, -1)[k % 2]
        keys.append((t, RIDE | {"wing": (28, 70, 0), "sit": (0, 0, 0.000), "hips": (6, 0, side * 1.5), "r_at": (0.24, -0.25, 0.095), "l_at": (0.24, -0.25, 0.095)}))
        keys.append((t + whole / 8, RIDE | {"wing": (-10, 62, 0), "sit": (0, 0, 0.026), "hips": (8, 0, 0), "r_at": (0.25, -0.24, 0.035), "l_at": (0.25, -0.24, 0.035)}))
    return keys + [(whole, keys[0][1])]


# Where the two casting controls stand, from the right lever: the wrist is there at the beat.
PLUNGER, KEY = (0.180, -0.112, -0.090), (0.180, -0.227, -0.196)
RAISED = (0.040, -0.150, 0.215)
CLIPS = {
    "idle_loop": [
        (0.0, HOLD), (0.80, {"look": (0, 0, 0)}), (0.94, {"look": (2, 27, 5)}), (1.25, {"chest": (2.4, 2, 0), "low": (1.0, 0, 0), "sit": (0, 0, -0.004), "wing": (0, 0, 0)}),
        (1.45, {"wing": (5, 7, 0), "tail": (0, 0, 0)}), (1.70, {"wing": (0, 0, 0), "tail": (6, 7, 0), "fan": 7.0}), (1.86, {"look": (2, 27, 5)}), (2.00, {"look": (-2, -21, -6)}),
        (2.10, {"tail": (0, -4, 0), "fan": 0.0, "chest": (0, -1, 0), "low": (0, 0, 0), "sit": (0, 0, 0.0)}), (2.60, {"tail": (0, 0, 0)}), (2.90, {"look": (-2, -21, -6)}), (3.04, {"look": (0, 0, 0)}),
        (3.15, {"chest": (2.0, 0, 0), "low": (1.0, 0, 0), "sit": (0, 0, -0.003)}), (WHOLE("idle_loop"), HOLD)],
    "wince": [
        (0.0, HOLD), (0.10, HOLD | {"hips": (-4, 0, 0), "low": (7, 0, -3), "chest": (9, -6, -4), "look": (10, -13, -6), "shrug": 9.0, "sit": (0, 0, -0.012), "wing": (12, 18, 0), "fan": 9.0, "crest": 20.0}),
        (0.21, {"look": (7, -9, -4), "wing": (6, 9, 0)}), (WHOLE("wince"), HOLD)],
    "brace": [
        (0.0, HOLD), (0.17, HOLD | {"hips": (-4, 0, 0), "low": (-3, 0, 0), "chest": (8, 0, 0), "look": (6, 0, 0), "sit": (0, 0.018, -0.024), "shrug": 7.0, "wing": (18, 26, 0), "fan": 15.0, "crest": 16.0}),
        (0.33, {"hips": (-3, 0, 0), "chest": (7, 0, 0), "look": (6, 0, 0), "sit": (0, 0.016, -0.020), "wing": (12, 18, 0)}), (WHOLE("brace"), HOLD)],
    "heave": [
        (0.0, HOLD), (0.13, {"hips": (8, 0, 0), "low": (4, 0, 0), "chest": (6, 0, 0), "look": (4, 0, 0), "wing": (34, 46, 0), "r_at": (0, 0, 0), "l_at": (0, 0, 0)}),
        (0.33, {"hips": (-9, 0, 0), "low": (-4, 0, 0), "chest": (-4, 0, 0), "look": (3, 0, 0), "sit": (0, -0.012, 0.010), "shrug": -4.0, "r_at": (0.02, -0.105, -0.020), "l_at": (0.02, -0.105, -0.020), "wing": (-14, 44, 0), "fan": 20.0, "crest": 10.0}),
        (0.45, {"r_at": (0.02, -0.095, -0.016), "l_at": (0.02, -0.095, -0.016), "hips": (-7, 0, 0), "wing": (0, 26, 0)}), (WHOLE("heave"), HOLD)],
    "phew": [
        (0.0, HOLD), (0.22, {"hips": (-3, 0, 0), "chest": (-5, 4, 0), "look": (-6, 6, 0), "shrug": 7.0, "r_at": (0.10, -0.14, 0.150), "r_curl": -26.0, "crest": 24.0, "wing": (8, 12, 0)}),
        (0.34, {"look": (2, -9, 5), "r_at": (0.13, -0.12, 0.105)}), (0.43, {"look": (3, 9, -5), "shrug": 0.0, "r_curl": -30.0}), (0.52, {"look": (4, -4, 2), "chest": (5, 0, 0), "r_at": (0.06, -0.05, 0.050), "sit": (0, 0, -0.010), "crest": 4.0}),
        (WHOLE("phew"), HOLD)],
    "cast_special": [
        (0.0, HOLD), (0.085, {"hips": (0, 3, 0), "chest": (-1, 5, 0), "look": (2, 7, 0), "r_at": (0.130, -0.100, 0.020), "wing": (10, 16, 0)}),
        (0.167, {"hips": (3, 2, 3), "low": (1, 0, 0), "chest": (5, 3, 3), "look": (6, 9, 0), "sit": (0, 0, -0.006), "r_at": PLUNGER, "wing": (20, 30, 0), "fan": 12.0, "crest": 12.0}),
        (0.27, {"hips": (3, 2, 2), "chest": (5, 3, 2), "look": (6, 7, 0), "r_at": PLUNGER, "wing": (6, 14, 0)}), (WHOLE("cast_special"), HOLD)],
    "cast_line": [
        (0.0, HOLD), (0.085, {"hips": (0, 3, 0), "chest": (1, 5, 1), "look": (3, 9, 0), "r_at": (0.140, -0.150, -0.060)}),
        (0.167, {"hips": (2, 4, 3), "chest": (4, 7, 4), "look": (6, 12, 0), "r_at": KEY, "r_curl": -10.0, "wing": (12, 24, 0), "fan": 9.0}),
        (0.27, {"hips": (2, 3, 2), "chest": (4, 6, 3), "look": (5, 9, 0), "r_at": KEY, "r_curl": -10.0}), (WHOLE("cast_line"), HOLD)],
    "smash": [
        (0.0, HOLD), (0.100, {"hips": (0, -2, 0), "low": (0, 0, 0), "chest": (0, -5, 0), "look": (2, -3, 0), "sit": (0, 0, 0.004), "l_at": RAISED, "l_turn": (-10, 0, 0), "wing": (30, 38, 0), "crest": 10.0}),
        (0.200, {"hips": (3, 2, 0), "low": (1, 0, 0), "chest": (6, 4, 0), "look": (7, -2, 0), "sit": (0, 0, -0.006), "l_at": (0.0, 0.004, -0.024), "l_turn": (3, 0, 0), "wing": (-12, 30, 0), "fan": 18.0, "crest": 16.0}),
        (0.31, {"hips": (4, 2, 0), "chest": (7, 4, 0), "look": (8, -1, 0), "l_at": (0.0, 0.003, -0.018), "wing": (4, 14, 0)}), (WHOLE("smash"), HOLD)],
    "class_up": [
        (0.0, HOLD), (0.14, {"hips": (6, 0, 0), "chest": (8, 0, 0), "look": (6, 0, 0), "sit": (0, 0, -0.022), "r_at": (0, 0, 0), "wing": (0, 6, 0)}),
        (0.36, {"hips": (-3, 0, 0), "low": (-2, 0, 0), "chest": (-6, 0, 0), "look": (-7, 0, 0), "sit": (0, 0, 0.026), "r_at": (0.10, -0.150, 0.215), "r_curl": -12.0, "wing": (22, 74, 0), "fan": 26.0, "crest": 28.0, "jaw": -6.0}),
        (0.62, {"look": (-6, 0, 0), "chest": (-5, 0, 0), "sit": (0, 0, 0.020), "r_at": (0.10, -0.145, 0.205), "wing": (14, 66, 0), "fan": 22.0, "crest": 22.0, "jaw": -4.0}), (WHOLE("class_up"), HOLD)],
    "ult_ready": [
        (0.0, HOLD), (0.22, {"hips": (9, 0, 0), "low": (4, 0, 0), "chest": (6, 0, 0), "look": (5, 0, 0), "sit": (0, 0, -0.028), "shrug": 6.0, "wing": (26, 34, 0), "fan": 16.0, "crest": 20.0}),
        (0.36, {"look": (5, 13, 4), "wing": (18, 24, 0)}), (0.44, {"look": (5, 13, 4)}), (0.53, {"look": (3, -8, -3), "hips": (7, 0, 0), "wing": (22, 30, 0)}), (WHOLE("ult_ready"), HOLD)],
    "ult_windup": [
        (0.0, HOLD), (0.12, {"sit": (0, 0, -0.026), "hips": (11, 0, 0), "chest": (9, 0, 0), "look": (6, 0, 0), "wing": (40, 40, 0), "r_at": (0.09, -0.10, 0.02), "l_at": (0.09, -0.10, 0.02)}), (WHOLE("ult_windup"), RIDE)],
    "ult_ride_loop": hover(),
    "ult_strike": [
        (0.0, RIDE), (0.13, {"hips": (-3, 0, 0), "chest": (-3, 0, 0), "look": (4, 0, 0), "sit": (0, -0.010, 0.036), "wing": (48, 62, 0), "r_at": (0.19, -0.23, 0.16), "l_at": (0.19, -0.23, 0.16)}),
        (0.29, {"hips": (17, 0, 0), "low": (7, 0, 0), "chest": (10, 0, 0), "look": (15, 0, 0), "sit": (0, 0.026, -0.022), "wing": (16, 14, 0), "fan": 2.0, "tail": (14, 0, 0), "crest": 0.0, "r_at": (0.09, -0.02, -0.06), "l_at": (0.09, -0.02, -0.06), "r_curl": -34.0, "l_curl": -34.0, "jaw": -13.0}),
        (0.40, {"hips": (15, 0, 0), "chest": (9, 0, 0), "look": (13, 0, 0), "jaw": -10.0, "r_at": (0.10, -0.03, -0.05), "l_at": (0.10, -0.03, -0.05), "wing": (18, 24, 0)}), (WHOLE("ult_strike"), RIDE)],
    "ult_recover": [
        (0.0, RIDE), (0.20, {"wing": (30, 40, 0), "sit": (0, 0, 0.0), "r_at": (0.10, -0.13, 0.05), "l_at": (0.10, -0.13, 0.05)}), (0.36, HOLD | {"hips": (5, 0, 0), "chest": (6, 0, 0), "look": (3, 0, 0), "sit": (0, 0, -0.016), "wing": (4, 6, 0), "fan": 6.0}),
        (WHOLE("ult_recover"), HOLD)],
    "drop_land": [
        (0.0, HOLD | {"wing": (34, 40, 0), "fan": 18.0, "crest": 18.0}), (0.10, {"hips": (12, 0, 0), "low": (7, 0, 0), "chest": (9, 0, 0), "look": (9, 0, 0), "sit": (0, 0, -0.045), "shrug": 9.0, "wing": (52, 52, 0), "jaw": -9.0}),
        (0.30, {"hips": (-3, 0, 0), "low": (-1, 0, 0), "chest": (-3, 0, 0), "look": (-3, 0, 0), "sit": (0, 0, 0.018), "shrug": -2.0, "wing": (-6, 34, 0), "jaw": 0.0, "crest": 26.0}),
        (0.52, {"hips": (3, 0, 0), "low": (1, 0, 0), "chest": (3, 0, 0), "look": (2, 0, 0), "sit": (0, 0, -0.007), "shrug": 0.0, "wing": (6, 14, 0), "fan": 6.0}), (0.80, HOLD | {"crest": 8.0}),
        (0.94, {"look": (0, 0, 0)}), (1.07, {"look": (3, 25, 6)}), (1.38, {"look": (3, 25, 6), "wing": (0, 0, 0)}), (1.52, {"look": (3, -23, -6), "wing": (8, 12, 0), "tail": (5, 6, 0)}), (1.72, {"wing": (0, 0, 0), "tail": (0, 0, 0)}), (1.82, {"look": (3, -23, -6)}),
        (1.97, HOLD), (WHOLE("drop_land"), HOLD)],
    "big_cheer": [
        (0.0, HOLD), (0.15, {"hips": (9, 0, 0), "chest": (9, 0, 0), "look": (7, 0, 0), "sit": (0, 0, -0.034), "r_at": (0.01, -0.04, 0.0), "l_at": (0.01, -0.04, 0.0), "wing": (10, 14, 0)}),
        (0.36, {"hips": (-4, 0, 0), "chest": (-7, 0, 0), "look": (-9, 0, 0), "sit": (0, 0, 0.034), "r_at": (0.13, -0.165, 0.225), "l_at": (0.13, -0.165, 0.225), "r_curl": -10.0, "l_curl": -10.0, "wing": (30, 74, 0), "fan": 28.0, "crest": 28.0, "jaw": -14.0}),
        (0.60, {"sit": (0, 0, -0.012), "hips": (3, 0, 0), "chest": (2, 0, 0), "r_at": (0.17, -0.19, 0.130), "l_at": (0.17, -0.19, 0.130), "wing": (-4, 58, 0)}),
        (0.85, {"sit": (0, 0, 0.030), "hips": (-3, 0, -4), "chest": (-6, 0, -5), "look": (-8, 0, -6), "r_at": (0.13, -0.165, 0.225), "l_at": (0.14, -0.175, 0.200), "wing": (30, 72, 0)}),
        (1.05, {"sit": (0, 0, -0.012), "hips": (3, 0, 0), "chest": (2, 0, 0), "r_at": (0.17, -0.19, 0.130), "l_at": (0.17, -0.19, 0.120), "wing": (-4, 58, 0)}),
        (1.28, {"sit": (0, 0, 0.030), "hips": (-3, 0, 4), "chest": (-6, 0, 5), "look": (-8, 0, 6), "r_at": (0.14, -0.175, 0.200), "l_at": (0.13, -0.165, 0.225), "wing": (30, 72, 0)}),
        (1.48, {"sit": (0, 0, -0.012), "hips": (3, 0, 0), "chest": (2, 0, 0), "r_at": (0.17, -0.19, 0.120), "l_at": (0.17, -0.19, 0.130), "wing": (-4, 58, 0)}),
        (1.70, {"sit": (0, 0, 0.032), "hips": (-4, 0, 0), "chest": (-7, 0, 0), "look": (-9, 0, 0), "r_at": (0.13, -0.165, 0.225), "l_at": (0.13, -0.165, 0.225), "wing": (26, 74, 0), "fan": 28.0, "crest": 26.0, "jaw": -14.0}),
        (2.02, {"sit": (0, 0, 0.010), "hips": (0, 0, 0), "chest": (-2, 0, 0), "look": (-3, 0, 0), "jaw": -5.0, "r_at": (0.14, -0.170, 0.150), "l_at": (0.14, -0.170, 0.150), "wing": (22, 50, 0)}),
        (2.40, HOLD | {"hips": (4, 0, 0), "chest": (4, 0, 0), "look": (3, 0, 0), "sit": (0, 0, -0.010), "r_at": (0.02, -0.02, 0.01), "l_at": (0.02, -0.02, 0.01), "wing": (4, 5, 0), "fan": 5.0}), (WHOLE("big_cheer"), HOLD)],
    "slump": [
        (0.0, HOLD), (0.20, {"chest": (-3, 0, 0), "look": (-3, 0, 0), "sit": (0, 0, 0.006), "wing": (8, 8, 0), "crest": 8.0}),
        (0.60, {"hips": (12, 0, 0), "low": (9, 0, 0), "chest": (13, 0, 0), "look": (24, 0, 3), "sit": (0, -0.020, -0.034), "shrug": -7.0, "wing": (-20, 13, 0), "tail": (-10, 0, 0), "crest": -6.0, "r_at": (0.01, -0.03, -0.03), "l_at": (0.01, -0.03, -0.03)}),
        (0.98, {"hips": (11, 0, 0), "low": (8, 0, 0), "chest": (12, 0, 0), "look": (22, 0, 3), "sit": (0, -0.020, -0.032), "r_at": (0.01, -0.03, -0.03), "l_at": (0.01, -0.03, -0.03)}), (WHOLE("slump"), HOLD)],
    "unlock": [
        (0.0, HOLD), (0.20, {"hips": (8, 0, 0), "chest": (9, 0, 0), "look": (4, 0, 0), "sit": (0, 0, -0.030), "wing": (0, 6, 0), "r_at": (0.02, -0.05, 0.0), "l_at": (0.02, -0.05, 0.0)}),
        (0.55, {"hips": (-3, 0, 0), "low": (-2, 0, 0), "chest": (-6, 0, 0), "look": (-5, 0, 0), "sit": (0, 0, 0.026), "r_at": (0.26, -0.24, 0.12), "l_at": (0.26, -0.24, 0.12), "r_curl": -26.0, "l_curl": -26.0, "wing": (24, 80, 0), "fan": 28.0, "crest": 28.0}),
        (0.78, {"look": (-4, 0, 0)}), (0.91, {"look": (-3, 22, 5)}), (1.08, {"look": (-3, 22, 5)}), (1.22, {"look": (-3, -18, -5), "wing": (16, 74, 0)}), (1.32, {"look": (-3, -18, -5), "sit": (0, 0, 0.022), "chest": (-5, 0, 0), "r_at": (0.26, -0.24, 0.11), "l_at": (0.26, -0.24, 0.11)}),
        (1.62, {"hips": (12, 0, 0), "low": (6, 0, 0), "chest": (11, 0, 0), "look": (22, 0, 0), "sit": (0, 0, -0.016), "r_at": (0.20, -0.22, 0.03), "l_at": (0.20, -0.22, 0.03), "wing": (34, 40, 0), "fan": 12.0, "crest": 4.0}),
        (1.80, {"hips": (11, 0, 0), "chest": (10, 0, 0), "look": (21, 0, 0), "r_at": (0.17, -0.20, 0.03), "l_at": (0.17, -0.20, 0.03)}),
        (2.12, HOLD | {"hips": (-1, 0, 0), "chest": (-2, 0, 0), "look": (-2, 0, 0), "sit": (0, 0, 0.006), "r_at": (0.01, -0.02, 0.01), "l_at": (0.01, -0.02, 0.01), "wing": (4, 6, 0), "crest": 8.0}), (WHOLE("unlock"), HOLD)],
}
LOOSE = {"wing": (None, 260, 21, 0.5, (0, 0, 0)), "fan": (None, 170, 17, 0, 0.0), "tail": ({"tail.01": 1.0, "tail.02": 0.7}, 120, 11, 0.8, (0, 0, 0)), "crest": ("crest", 200, 14, 0, 0.0), "key": ("neckwear", 90, 6, 1.0, (0, 0, 0))}


def feathers(c, turn):
    """The wings hang from the forearms but keep their own way to the back, however the arm stands; the outer feathers open further."""
    lift, open_, twist = c["wing"]
    out = {}
    for s, x in ((".R", 1), (".L", -1)):
        way = turn["spine_02"] @ acting.turned((lift, -x * open_, x * twist))
        out["wing" + s] = turn["lower_arm" + s].T @ way
        out["pinion" + s] = acting.turned((lift * 0.18, -x * open_ * 0.42, 0))
        out["fan" + s] = acting.turned((0, -x * c["fan"], 0))
    return out


def stage(at):
    return acting.Stage(at, CLIPS, LOOSE, still=1.0, follow=feathers)
