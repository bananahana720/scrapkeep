"""How Patch moves. Careful: everything rises slowly and comes back early; he ducks fast and stays down a moment longer than he has to.
The eyes go first, the ears answer, the body follows. The tail holds its tool upright through every move and settles last.

Limits: elbow 0 to 150 and one way only; head tipped no more than 24 to the side; a raised hand stays outside the whiskers.
The body leans back no more than 7 degrees while a hand holds a lever, or the arm runs out.

Beats, in seconds (hands meet them exactly, hips and chest go first):
  cast_special lever .30                cast_line slot .267        smash (right) raise .16, down .30
  heave pull .40                        wince down .10             drop_land ducks .12, stays to .60, peeks right 1.0 and left 1.4
  class_up hand up .42                  big_cheer up .48, pumps .95 and 1.40, looks round 2.0     unlock ducks .18, up .85, waves 1.1 to 1.6
  ult_windup nods the visor down by .25, hands to the wires         ult_ride_loop four turns of the wrist   ult_strike pulls tight .29   ult_recover tosses the visor up by .40
  slump plays dead .62 to 1.02, then sits up
"""
import acting

HOLD = {"hips": (0, 0, 0), "sit": (0, 0, 0), "low": (0, 0, 0), "chest": (0, 0, 0), "look": (0, 0, 0), "nod": (0, 0, 0), "shrug": 0.0, "jaw": 0.0, "r_at": (0, 0, 0), "l_at": (0, 0, 0),
        "r_turn": (0, 0, 0), "l_turn": (0, 0, 0), "r_curl": 0.0, "l_curl": 0.0, "tail": (0, 0, 0), "held": (0, 0, 0), "ears": 0.0, "ear_r": 0.0, "ear_l": 0.0, "crest": 0.0, "glass": (0, 0, 0)}
# How far the visor turns from the brow to before the eyes. It comes down for the work on the wires and only then.
VISOR_DOWN = 50
# Bent over the wires, both hands before the chest.
RIDE = HOLD | {"hips": (8, 0, 0), "low": (6, 0, 0), "chest": (8, 0, 0), "look": (17, 0, 0), "sit": (0, 0, -0.012), "shrug": 5.0, "r_at": (-0.075, 0.015, -0.085), "l_at": (-0.075, 0.015, -0.085), "r_curl": -8.0, "l_curl": -8.0,
               "ears": -8.0, "tail": (-6, 0, 0), "held": (0, 0, 0), "glass": (VISOR_DOWN, 0, 0)}
WHOLE = lambda name: acting.KEYS[name] / acting.FPS


def wires():
    """Hands take turns: one twists and draws, the other holds. The head follows the working hand by a little."""
    whole, keys = WHOLE("ult_ride_loop"), []
    for k in range(4):
        t, right = whole * k / 4, k % 2 == 0
        one, two = ("r", "l") if right else ("l", "r")
        side = 1 if right else -1
        keys.append((t, RIDE | {one + "_at": (-0.095, 0.030, -0.060), one + "_turn": (0, 0, 24), two + "_at": (-0.070, 0.010, -0.092), "look": (18, side * 5, side * 3), "chest": (8, side * 2, 0), "ear_r": 8.0 * right, "ear_l": 8.0 * (not right)}))
        keys.append((t + whole / 8, RIDE | {one + "_at": (-0.045, -0.015, -0.090), one + "_turn": (0, 0, -14), two + "_at": (-0.080, 0.020, -0.085), "look": (17, side * 3, side * 2), "chest": (9, side * 1, 0), "sit": (0, 0, -0.016)}))
    return keys + [(whole, keys[0][1])]


# Where the two casting controls stand, from the right lever: the wrist is there at the beat.
GAUGE, SLOT = (0.180, -0.073, -0.081), (0.180, -0.227, -0.206)
RAISED = (0.050, -0.150, 0.205)
DUCKED = {"hips": (11, 0, 0), "low": (8, 0, 0), "chest": (10, 0, 0), "look": (12, 0, 0), "sit": (0, 0, -0.045), "shrug": 11.0, "ears": -30.0, "crest": 10.0, "tail": (8, 0, 0)}
DEAD = {"hips": (4, 0, -7), "low": (3, 0, -5), "chest": (6, 0, -7), "look": (13, 8, -23), "sit": (0.010, -0.010, -0.030), "shrug": -6.0, "jaw": -15.0, "ears": -20.0, "tail": (-16, 0, 0), "held": (-8, 0, -14), "r_at": (0.015, -0.040, -0.030), "l_at": (0.015, -0.040, -0.045)}
CLIPS = {
    "idle_loop": [
        (0.0, HOLD), (0.70, {"look": (0, 0, 0), "ear_r": 0.0}), (0.86, {"ear_r": 20.0}), (1.02, {"ear_r": 0.0}), (1.15, {"chest": (2.6, 1, 0), "low": (1.0, 0, 0), "sit": (0, 0, -0.005), "look": (3, 17, 5), "tail": (0, 0, 0)}),
        (1.70, {"look": (3, 19, 6), "tail": (4, 5, 0), "held": (0, 0, 7)}), (2.05, {"ear_l": 0.0}), (2.20, {"chest": (0, 0, 0), "low": (0, 0, 0), "sit": (0, 0, 0), "ear_l": 18.0}), (2.36, {"ear_l": 0.0}),
        (2.55, {"look": (4, -13, -4), "tail": (-2, -4, 0), "held": (0, 0, -6)}), (3.10, {"look": (3, -14, -5), "chest": (2.4, -1, 0), "low": (1.0, 0, 0), "sit": (0, 0, -0.004)}), (3.60, {"tail": (0, 0, 0), "held": (0, 0, 0)}), (WHOLE("idle_loop"), HOLD)],
    "wince": [
        (0.0, HOLD), (0.11, HOLD | {"hips": (5, 0, 3), "low": (6, 0, 3), "chest": (8, 7, 4), "look": (12, 12, 8), "shrug": 12.0, "sit": (0, 0, -0.026), "ears": -30.0, "tail": (8, 0, 0)}),
        (0.27, {"hips": (4, 0, 2), "low": (5, 0, 2), "chest": (6, 5, 3), "look": (9, 9, 6), "sit": (0, 0, -0.020), "ears": -22.0}), (WHOLE("wince"), HOLD)],
    "brace": [
        (0.0, HOLD), (0.17, HOLD | {"hips": (7, 0, 0), "low": (5, 0, 0), "chest": (6, 0, 0), "look": (7, 0, 0), "sit": (0, 0, -0.030), "shrug": 9.0, "ears": -26.0, "tail": (7, 0, 0)}),
        (0.35, {"hips": (6, 0, 0), "low": (4, 0, 0), "chest": (6, 0, 0), "look": (6, 0, 0), "sit": (0, 0, -0.026), "shrug": 8.0, "ears": -22.0}), (WHOLE("brace"), HOLD)],
    "heave": [
        (0.0, HOLD), (0.17, {"hips": (9, 0, 0), "low": (5, 0, 0), "chest": (6, 0, 0), "look": (6, 0, 0), "sit": (0, 0, -0.016), "r_at": (0, 0, 0), "l_at": (0, 0, 0), "shrug": 5.0}),
        (0.40, {"hips": (-9, 0, 0), "low": (-4, 0, 0), "chest": (-3, 0, 0), "look": (-1, 0, -6), "sit": (0, -0.012, 0.004), "shrug": -3.0, "r_at": (0.02, -0.105, -0.026), "l_at": (0.02, -0.105, -0.026), "ears": -18.0, "tail": (-10, 0, 0), "jaw": -5.0}),
        (0.52, {"r_at": (0.02, -0.098, -0.022), "l_at": (0.02, -0.098, -0.022), "hips": (-7, 0, 0), "jaw": -4.0}), (WHOLE("heave"), HOLD)],
    "phew": [
        (0.0, HOLD), (0.25, {"hips": (-3, 0, 0), "chest": (-5, 0, 0), "look": (-7, 0, 5), "shrug": 9.0, "r_at": (0.02, -0.03, 0.02), "ears": 9.0, "r_curl": -20.0}),
        (0.52, {"hips": (4, 0, 0), "chest": (7, 0, 0), "look": (8, 0, -4), "shrug": -5.0, "sit": (0, 0, -0.018), "r_at": (0.01, -0.02, 0.0), "ears": -10.0, "jaw": -9.0, "tail": (-7, 0, 0)}), (WHOLE("phew"), HOLD)],
    "cast_special": [
        (0.0, HOLD), (0.17, {"hips": (0, 3, 0), "chest": (1, 5, 1), "look": (4, 9, 3), "r_at": (0.150, -0.080, 0.010), "ears": 6.0, "sit": (0, 0, 0.002)}),
        (0.30, {"hips": (3, 2, 2), "low": (2, 0, 0), "chest": (6, 4, 3), "look": (8, 12, 2), "sit": (0, 0, -0.010), "r_at": GAUGE, "ears": -20.0, "tail": (8, 0, 0), "shrug": 5.0}),
        (0.40, {"hips": (3, 2, 2), "chest": (5, 4, 2), "look": (7, 9, 2), "r_at": GAUGE}), (WHOLE("cast_special"), HOLD)],
    "cast_line": [
        (0.0, HOLD), (0.14, {"hips": (0, 3, 0), "chest": (2, 5, 2), "look": (4, 11, 3), "r_at": (0.150, -0.140, -0.080)}),
        (0.267, {"hips": (2, 4, 3), "chest": (5, 7, 4), "look": (8, 15, 3), "r_at": SLOT, "r_curl": -10.0, "ears": 8.0, "tail": (6, 0, 0)}),
        (0.35, {"hips": (2, 3, 2), "chest": (4, 6, 3), "look": (7, 12, 2), "r_at": SLOT, "r_curl": -10.0}), (WHOLE("cast_line"), HOLD)],
    "smash": [
        (0.0, HOLD), (0.16, {"hips": (0, 4, 0), "low": (0, 0, 0), "chest": (-2, 8, 0), "look": (3, 3, 3), "sit": (0, 0, 0.008), "r_at": RAISED, "r_turn": (-10, 0, 0), "ears": 4.0}),
        (0.30, {"hips": (5, -4, 0), "low": (3, 0, 0), "chest": (8, -7, 0), "look": (10, 2, 0), "sit": (0, 0, -0.016), "r_at": (0.0, 0.004, -0.024), "r_turn": (3, 0, 0), "ears": -28.0, "tail": (10, 0, 0), "shrug": 8.0}),
        (0.39, {"hips": (5, -3, 0), "chest": (7, -6, 0), "look": (9, 2, 0), "r_at": (0.0, 0.003, -0.020), "shrug": 7.0}), (WHOLE("smash"), HOLD)],
    "class_up": [
        (0.0, HOLD), (0.16, {"hips": (5, 0, 0), "chest": (6, 0, 0), "look": (6, 0, 0), "sit": (0, 0, -0.018), "r_at": (0, 0, 0)}),
        (0.44, {"hips": (-2, 0, 0), "low": (-1, 0, 0), "chest": (-4, 0, 0), "look": (-6, 6, 7), "sit": (0, 0, 0.020), "r_at": (0.090, -0.145, 0.190), "r_curl": -14.0, "ears": 12.0, "crest": 12.0, "tail": (10, 0, 0), "held": (0, 0, 10), "jaw": -7.0}),
        (0.66, {"look": (-5, 8, 8), "r_at": (0.095, -0.145, 0.180), "chest": (-3, 0, 0), "jaw": -5.0, "held": (0, 0, -6)}), (WHOLE("class_up"), HOLD)],
    "ult_ready": [
        (0.0, HOLD), (0.24, {"hips": (8, 0, 0), "low": (5, 0, 0), "chest": (6, 0, 0), "look": (6, -9, 0), "sit": (0, 0, -0.030), "shrug": 8.0, "ears": 8.0, "tail": (8, 0, 0)}),
        (0.52, {"hips": (7, 0, 0), "chest": (6, 0, 0), "look": (6, 10, 3), "held": (0, 0, 9)}), (WHOLE("ult_ready"), HOLD)],
    "ult_windup": [(0.0, HOLD), (0.07, {"look": (-3, 0, 0), "glass": (0, 0, 0)}), (0.13, {"hips": (4, 0, 0), "chest": (3, 0, 0), "r_at": (-0.010, -0.060, 0.0), "l_at": (-0.010, -0.060, 0.0), "ears": 6.0}), (0.25, {"glass": (VISOR_DOWN, 0, 0)}), (WHOLE("ult_windup"), RIDE)],
    "ult_ride_loop": wires(),
    "ult_strike": [
        (0.0, RIDE), (0.14, RIDE | {"hips": (10, 0, 0), "chest": (10, 0, 0), "look": (20, 0, 0), "r_at": (-0.110, 0.025, -0.075), "l_at": (-0.110, 0.025, -0.075), "sit": (0, 0, -0.022), "shrug": 8.0}),
        (0.29, {"hips": (-1, 0, 0), "low": (0, 0, 0), "chest": (-3, 0, 0), "look": (4, 0, 0), "sit": (0, 0, 0.012), "shrug": 0.0, "r_at": (0.130, -0.090, -0.020), "l_at": (0.130, -0.090, -0.020), "ears": -24.0, "tail": (12, 0, 0), "jaw": -10.0}),
        (0.40, {"hips": (0, 0, 0), "chest": (-2, 0, 0), "look": (5, 0, 0), "r_at": (0.120, -0.085, -0.022), "l_at": (0.120, -0.085, -0.022), "jaw": -7.0}), (WHOLE("ult_strike"), RIDE)],
    "ult_recover": [(0.0, RIDE), (0.12, {"glass": (VISOR_DOWN, 0, 0)}), (0.22, {"hips": (3, 0, 0), "chest": (2, 0, 0), "look": (-4, 0, 0), "r_at": (-0.010, -0.055, 0.0), "l_at": (-0.010, -0.055, 0.0)}), (0.42, HOLD | {"hips": (3, 0, 0), "chest": (4, 0, 0), "look": (3, 0, 0), "sit": (0, 0, -0.010), "glass": (0, 0, 0)}), (WHOLE("ult_recover"), HOLD)],
    "drop_land": [
        (0.0, HOLD | {"ears": 14.0, "tail": (12, 0, 0)}), (0.12, DUCKED | {"r_at": (0, 0, 0)}), (0.60, DUCKED | {"hips": (10, 0, 0), "sit": (0, 0, -0.040), "tail": (0, 0, 0)}),
        (1.00, {"hips": (6, 0, 0), "low": (5, 0, 0), "chest": (6, 4, 0), "look": (4, 20, 6), "sit": (0, 0, -0.026), "shrug": 7.0, "ears": -6.0, "ear_r": 16.0}), (1.14, {"look": (4, 21, 6)}),
        (1.44, {"hips": (3, 0, 0), "low": (3, 0, 0), "chest": (4, -3, 0), "look": (3, -19, -6), "sit": (0, 0, -0.014), "shrug": 3.0, "ears": 4.0, "ear_r": 0.0, "ear_l": 14.0}), (1.60, {"look": (3, -19, -6), "ear_l": 0.0}), (WHOLE("drop_land"), HOLD)],
    "big_cheer": [
        (0.0, HOLD), (0.20, {"hips": (7, 0, 0), "chest": (8, 0, 0), "look": (5, 10, 0), "sit": (0, 0, -0.030), "r_at": (0.01, -0.03, 0.0), "l_at": (0.01, -0.03, 0.0), "ears": -8.0}),
        (0.50, {"hips": (-3, 0, 0), "chest": (-5, 0, 0), "look": (-7, 0, 6), "sit": (0, 0, 0.022), "r_at": (0.110, -0.150, 0.190), "l_at": (0.110, -0.150, 0.190), "r_curl": -8.0, "l_curl": -8.0, "ears": 14.0, "crest": 14.0, "jaw": -13.0, "tail": (12, 0, 0), "held": (0, 0, 14)}),
        (0.73, {"sit": (0, 0, -0.008), "chest": (2, 0, 0), "look": (-3, 0, 0), "r_at": (0.120, -0.150, 0.110), "l_at": (0.120, -0.150, 0.110), "held": (0, 0, -8)}),
        (0.97, {"sit": (0, 0, 0.020), "chest": (-5, 0, 4), "look": (-7, 0, -7), "r_at": (0.110, -0.150, 0.190), "l_at": (0.110, -0.150, 0.170), "held": (0, 0, 14)}),
        (1.19, {"sit": (0, 0, -0.008), "chest": (2, 0, 0), "look": (-3, 0, 0), "r_at": (0.120, -0.150, 0.100), "l_at": (0.120, -0.150, 0.100), "held": (0, 0, -8), "jaw": -9.0}),
        (1.43, {"sit": (0, 0, 0.018), "chest": (-4, 0, -4), "look": (-6, 0, 7), "r_at": (0.110, -0.150, 0.165), "l_at": (0.110, -0.150, 0.185), "jaw": -12.0, "held": (0, 0, 8)}),
        (1.82, HOLD | {"hips": (4, 0, 0), "chest": (5, 0, 0), "look": (3, 16, 4), "sit": (0, 0, -0.018), "r_at": (0.02, -0.03, 0.015), "l_at": (0.02, -0.03, 0.015), "shrug": 6.0, "ears": -6.0}),
        (2.02, {"look": (3, 17, 4), "r_at": (0, 0, 0), "l_at": (0, 0, 0)}), (2.34, {"look": (3, -10, -3), "hips": (2, 0, 0), "chest": (3, 0, 0), "sit": (0, 0, -0.008), "shrug": 2.0}), (WHOLE("big_cheer"), HOLD)],
    "slump": [
        (0.0, HOLD), (0.18, {"hips": (3, 0, 0), "low": (2, 0, 0), "chest": (-2, 0, 0), "look": (-6, 0, 3), "ears": 12.0, "sit": (0, 0, 0.004)}), (0.62, DEAD), (1.02, DEAD | {"look": (12, 8, -22), "chest": (6, 0, -6)}), (WHOLE("slump"), HOLD)],
    "unlock": [
        (0.0, HOLD), (0.20, DUCKED | {"r_at": (0, 0, 0), "l_at": (0, 0, 0)}), (0.44, DUCKED | {"look": (8, 13, 4), "ears": -12.0}),
        (0.86, {"hips": (-2, 0, 0), "low": (-1, 0, 0), "chest": (-3, 0, 0), "look": (-3, 0, 7), "sit": (0, 0, 0.014), "shrug": 0.0, "ears": 12.0, "crest": 6.0, "tail": (9, 0, 0), "r_at": (0.120, -0.150, 0.150), "r_curl": -36.0}),
        (1.06, {"r_at": (0.165, -0.165, 0.150), "r_turn": (0, 0, 14)}), (1.24, {"r_at": (0.105, -0.145, 0.155), "r_turn": (0, 0, -12), "held": (0, 0, 13)}), (1.42, {"r_at": (0.165, -0.165, 0.150), "r_turn": (0, 0, 14)}), (1.60, {"r_at": (0.105, -0.145, 0.150), "r_turn": (0, 0, -8), "look": (-2, 0, 6), "chest": (-2, 0, 0), "held": (0, 0, -8)}),
        (2.02, HOLD | {"hips": (3, 0, 0), "chest": (4, 0, 0), "look": (4, 0, 0), "sit": (0, 0, -0.010), "r_at": (0.015, -0.02, 0.01), "shrug": 3.0}), (WHOLE("unlock"), HOLD)],
}
LOOSE = {"tail": (None, 110, 13, 0.7, (0, 0, 0)), "held": (None, 80, 8, 0.6, (0, 0, 0)), "ears": (None, 320, 20, 0, 0.0), "ear_r": (None, 420, 24, 0, 0.0), "ear_l": (None, 420, 24, 0, 0.0),
         "crest": ("crest", 200, 14, 0, 0.0), "glass": ("goggles", 1600, 80, 0.03, (0, 0, 0))}


def grip(c, turn):
    """The tail bends in two places; its end keeps the tool upright, whatever the body does under it."""
    pitch, yaw, roll = c["tail"]
    one, two = acting.turned((pitch * 0.5, yaw * 0.5, roll * 0.5)), acting.turned((pitch * 0.5, yaw * 0.5, roll * 0.5))
    base = turn["pelvis"] @ one @ two
    out = {"tail.01": one, "tail.02": two, "tail.03": acting.part_turn(base.T, 0.85) @ acting.turned(c["held"])}
    for s, k in ((".R", "ear_r"), (".L", "ear_l")):
        x = 1 if s == ".R" else -1
        flat = c["ears"]
        out["ear" + s] = acting.turned((flat, -x * flat * 0.5 + x * c[k] * 1.4, x * max(0.0, -flat) * 0.6))
    return out


def stage(at):
    return acting.Stage(at, CLIPS, LOOSE, still=0.45, follow=grip)
