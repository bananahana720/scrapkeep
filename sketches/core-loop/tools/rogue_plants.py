#!/usr/bin/env python3
"""Runs the haul skip's checks, then takes out one rule at a time and says whether the check went red.

    python3 sketches/core-loop/tools/rogue_plants.py hoist [floor] [stand] [hill] [--clean-only]
    python3 sketches/core-loop/tools/rogue_plants.py stand:1-3       only these of its faults

hoist  the Pit's hoist and a rogue, one after the other   tests/pit_fight_test.gd -- rogue
floor  the haul skip keeps to its floor in the Pit        tests/rogue_pit_floor_test.gd
stand  a ball that stands gets no peace, and the rest     tests/rogue_hauler_test.gd -- 60 / 90 / 120
                                                          tests/rogue_pit_stand_test.gd -- 60 / 90 / 120
hill   a ball it has no way to, up on a hill             tests/combat_rogue_test.gd

The engine is $GODOT_BIN, or `godot` on the PATH. The tree has to be clean and imported. Every fault is put back,
also after Ctrl-C. Logs and the game's own folders are under artifacts/local/rogue-plants. It ends with 1 when a
check is red without a fault, or when a fault is not noticed.
"""
import os
import re
import subprocess
import sys
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
GAME = os.path.join(ROOT, "sketches/core-loop")
OUT = os.path.join(ROOT, "artifacts/local/rogue-plants")
SKIP, RIVAL, PIT, WORLD = (f"src/{name}.gd" for name in ("combat/rogue_hauler", "combat/rival", "combat/pit_fight", "world/world"))
HOIST, FLOOR = [("pit_fight_test", "rogue")], [("rogue_pit_floor_test", "")]
STAND = [("rogue_hauler_test", "90"), ("rogue_pit_stand_test", "90")]
HILL = [("combat_rogue_test", "")]
CLEAN = {"hoist": HOIST, "floor": FLOOR, "hill": HILL, "stand": [(test, rate) for test, _ in STAND for rate in ("60", "90", "120")]}
LIMIT_S = 420

# group: (name, file, what stands there, what is put there instead)
FAULTS = {
    "hoist": [
        ("the hoist never waits", PIT, " and not _rogue_holds(warden))", ")"),
        ("the Warden is announced meanwhile", PIT, "warden.unannounced = not _called", "warden.unannounced = false"),
        ("the ore falls before the call", PIT, "ore.step(delta, _called and away", "ore.step(delta, away"),
        ("one that only stands there holds it", RIVAL, "	if not in_the_fight() or _apart_for >= APART_S:", "	if _apart_for >= APART_S:"),
        ("one the ball has left holds it", RIVAL, " or _apart_for >= APART_S:", ":"),
        ("it may hold it for good", RIVAL, "	if held_s >= HOLDS_WARDEN_S:", "	if false:"),
        ("the call comes before it is gone", RIVAL, "		return _time_up\n", "		return false\n"),
        ("it starts into the Warden's fight", RIVAL, "	if gives_way or (_waits", "	if (_waits"),
        ("one wakes in the Warden's fight", WORLD, ' and bool(rogue_plan.get("place", {}).get("waits_for_warden", false)):', " and false:"),
    ],
    "floor": [
        ("a ball far to the side starts it", RIVAL, '	if place.has("starts_within_x") and', '	if false and place.has("starts_within_x") and'),
        ("it tips off its floor", SKIP, "	if not _aimed.is_empty() and not _on_floor(_aimed.at):", "	if false:"),
        ("it rushes a ball off its floor", SKIP, "		if _on_floor(spot) and ball_can_come(spot, _ball()):", "		if ball_can_come(spot, _ball()):"),
        ("a ball off its floor has not left it", SKIP, "	return super._ball_is_with_it() and _on_floor(_ball())", "	return super._ball_is_with_it()"),
        ("its lane runs off its floor", SKIP, "global_position.distance_to(_kept(end)),", "to.length() + 6.0,"),
    ],
    "hill": [
        ("with no way to the ball it only circles", SKIP, "	_fetches = in_reach and", "	_fetches = false and"),
    ],
    "stand": [
        ("caught on the way it does not start", SKIP, "		started = true\n		_arrive()\n	_clear_telegraph", "		_arrive()\n	_clear_telegraph"),
        ("it goes for what still rolls", SKIP, "		var gap := global_position.distance_to(thing.global_position)\n		if gap < least and thing.lies() and ", "		var gap := global_position.distance_to(thing.global_position)\n		if gap < least and "),
        ("the ground holds it from below", SKIP, "	_feel_the_ground(delta)\n", ""),
        ("off its floor it finds no way back", SKIP, "		if _may_go(spot) and ball_can_come(spot, global_position):", "		if _kept(spot).is_equal_approx(spot) and ball_can_come(spot, global_position):"),
        ("it circles where it cannot come from", SKIP, " and ball_can_come(_ball(), spot):", ":"),
        ("it tips after a ball that drives away", SKIP, "not is_left_behind() and _chased", "_chased"),
        ("it marks its lane while it slides", SKIP, "		if _speed > float(HAUL.stood):\n			return\n", ""),
        ("it tips a second piece", SKIP, "carries() > 1 and not has_one_out() and _finds", "carries() > 1 and _finds"),
        ("it leaves a standing ball in peace", SKIP, "	_goal = _way_through() if _lane_is_clear() else Vector3.INF", "	_goal = Vector3.INF"),
        ("its rush is warned too briefly", SKIP, '"rush_beats": 3.0', '"rush_beats": 1.0'),
        ("its rush pushes the ball along the lane", SKIP, "_land(side if side.dot(_flat_to_ball()) >= 0.0 else -side)", "_land(lane.dir)"),
    ],
}


def run(test, part, log):
    home = os.path.join(OUT, "home", test + part)
    env = dict(os.environ, HOME=home, USERPROFILE=home, APPDATA=home, LOCALAPPDATA=home)
    for name in ("DATA", "CONFIG", "CACHE"):
        env[f"XDG_{name}_HOME"] = os.path.join(home, name.lower())
        os.makedirs(env[f"XDG_{name}_HOME"], exist_ok=True)
    command = [os.environ.get("GODOT_BIN", "godot"), "--headless", "--audio-driver", "Dummy", "--path", GAME, "--script", f"tests/{test}.gd"]
    path = os.path.join(OUT, log + ".log")
    with open(path, "wb") as out:
        try:
            code = subprocess.run(command + (["--", part] if part else []), env=env, stdout=out, stderr=subprocess.STDOUT, timeout=LIMIT_S).returncode
        except subprocess.TimeoutExpired:
            code = "cut off"
    with open(path, encoding="utf-8", errors="replace") as lines:
        text = lines.read()
    red = [line for line in text.splitlines() if "FAIL" in line and not line.startswith(f"{test}:")]
    if "SCRIPT ERROR" in text or "Parse Error" in text:
        red += sorted({line for line in text.splitlines() if "SCRIPT ERROR" in line or "Parse Error" in line})
    if code != 0 and not red:
        red.append(f"ended with {code}")
    return red


# The same line with other numbers is the same finding.
def bare(line):
    return re.sub(r"[-\d.]+", "#", line.split("->")[0] if line.startswith("[") else line)


def main():
    asked = [word.partition(":") for word in sys.argv[1:] if not word.startswith("--")]
    groups = [group for group, _, _ in asked]
    only = {group: [int(end) for end in span.split("-")] for group, _, span in asked if span}
    if not groups or any(word not in CLEAN for word in groups):
        sys.exit(__doc__)
    if subprocess.run(["git", "status", "--porcelain", "-uno"], cwd=ROOT, capture_output=True, text=True).stdout.strip():
        sys.exit("the tree has changes; commit them first")
    os.makedirs(OUT, exist_ok=True)
    bad = 0
    known = {}
    for group in groups:
        for test, part in CLEAN[group]:
            began = time.time()
            red = run(test, part, f"clean-{test}-{part or 'all'}")
            known[(test, part)] = {bare(line) for line in red}
            bad += 1 if red else 0
            print(f"{group}: {test} {part} without a fault: {'RED' if red else 'green'}, {time.time() - began:.0f} s", *red[:12], sep="\n    ", flush=True)
        if "--clean-only" in sys.argv:
            continue
        runs = {"hoist": HOIST, "floor": FLOOR, "hill": HILL, "stand": STAND}[group]
        for number, (name, file, there, instead) in enumerate(FAULTS[group], 1):
            if group in only and not only[group][0] <= number <= only[group][-1]:
                continue
            path = os.path.join(GAME, file)
            with open(path, "rb") as source:
                was = source.read()
            old, new = there.encode(), instead.encode()
            if b"\r\n" in was:
                old, new = old.replace(b"\n", b"\r\n"), new.replace(b"\n", b"\r\n")
            if was.count(old) != 1:
                bad += 1
                print(f"{group} fault {number}, {name}: NOT PLANTED, found {was.count(old)} times", flush=True)
                continue
            try:
                with open(path, "wb") as source:
                    source.write(was.replace(old, new))
                fresh = []
                # Some rules only show at another rate.
                for test, part in runs + [run for run in CLEAN[group] if run not in runs]:
                    if fresh:
                        break
                    fresh += [line for line in run(test, part, f"{group}-{number}-{test}") if bare(line) not in known[(test, part)]]
            finally:
                with open(path, "wb") as source:
                    source.write(was)
            broken = any("Parse Error" in line for line in fresh)
            bad += 0 if fresh and not broken else 1
            print(f"{group} fault {number}, {name}: {'BROKEN SCRIPT' if broken else 'red, as it should' if fresh else 'NOT NOTICED'}", *fresh[:3], sep="\n    ", flush=True)
    print("all as it should be" if bad == 0 else f"{bad} not as it should be")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
