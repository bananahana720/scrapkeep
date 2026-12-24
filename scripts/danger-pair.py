#!/usr/bin/env python3
import glob
import json
import os
import re
import sys

USAGE = "Usage: python3 scripts/danger-pair.py <old results folder> [<new results folder>]"
NAMES = {"1": "completionist", "2": "camper", "3": "skipper"}


def quiet(seconds, times, near):
    times = sorted(times)
    best = run = 0
    prev = None
    i = 0
    for r in seconds:
        since = prev if prev is not None else r["t"] - 1
        while i < len(times) and times[i] <= since:
            i += 1
        hit = i < len(times) and times[i] <= r["t"]
        run = run + 1 if near(r) and not hit and not r.get("paused") else 0
        best = max(best, run)
        prev = r["t"]
    return best


def game(path):
    rows = [json.loads(line) for line in open(path)]
    s = [r for r in rows if r["row"] == "s"]
    end = [r for r in rows if r["row"] == "end"]
    g = {"found": 0, "fast": 0.0, "slow": 0.0, "standing": 0.0}
    found, begun = [], []
    for r in rows:
        if r["row"] == "hit":
            found.append(r["t"])
            speed = r.get("speed", 9)
            g["fast" if speed >= 14 else "standing" if speed < 2 else "slow"] += r["lost"]
        if r["row"] == "spared" and r.get("why") == "speed":
            found.append(r["t"])
        if r["row"] == "mark" and r.get("t0") is not None:
            begun.append(r["t0"])
    how = end[-1] if end else None
    died = bool(how) and (how.get("outcome") in ("died", "lost") or how.get("code") == 1)
    low = min([1.0] + [r["hp"] / r["max"] for r in s if r.get("max")])
    g.update(
        found=len(found),
        begun=len(begun),
        died=died,
        low=0 if died else round(low * 100),
        min=len(s) / 60,
        strikes=sum(r.get("strikes", 0) for r in s),
        quiet_found=quiet(s, found, lambda r: r.get("close", 0) >= 5),
        quiet_begun=quiet(s, begun, lambda r: r.get("close", 0) >= 5),
        quiet_strike=quiet(
            [r for r in s], [r["t"] for r in s if r.get("strikes", 0)], lambda r: r.get("within", 0) > 0
        ),
        end="no result" if not how else "died" if died else "time limit" if how.get("code") == 3 else "finished",
    )
    return g


def load(folder):
    out = {}
    for path in sorted(glob.glob(os.path.join(folder, "*", "arc.ndjson"))):
        name = os.path.basename(os.path.dirname(path))
        if not name.endswith("bare"):
            out[name] = game(path)
    return out


def main(folders):
    old = load(folders[0])
    new = load(folders[1]) if len(folders) > 1 else {}
    sides = [("old", old)] + ([("new", new)] if new else [])
    names = [n for n in old if all(n in x and x[n]["end"] != "no result" for _, x in sides)]
    print(f"{len(names)} games on {'both sides' if new else 'the old side'}")
    print(
        "game | side | blows found | attacks begun | strikes within 40 m a min | longest s without one, some within 40 m"
        " | health lost fast | slow | standing | lowest % | died | longest s with 5+ within 12 m: no blow | no attack begun | end"
    )
    for n in names:
        match = re.search(r"-(\d)(-w)?$", n)
        who = NAMES[match.group(1)] + (" weave" if match.group(2) else "")
        for label, x in sides:
            g = x[n]
            print(
                f"{who} | {label} | {g['found']} | {g['begun']} | {g['strikes'] / max(g['min'], 0.01):.1f} | {g['quiet_strike']}"
                f" | {g['fast']:.0f} | {g['slow']:.0f} | {g['standing']:.0f} | {g['low']} | {'yes' if g['died'] else 'no'}"
                f" | {g['quiet_found']} | {g['quiet_begun']} | {g['end']}"
            )

    def total(x, key):
        return sum(x[n][key] for n in names)

    for label, x in sides:
        minutes = max(total(x, "min"), 0.01)
        rolling = total(x, "fast") + total(x, "slow")
        print(
            f"TOTAL {label}: found {total(x, 'found')}, begun {total(x, 'begun')}, strikes a min {total(x, 'strikes') / minutes:.1f},"
            f" longest without a strike {max([x[n]['quiet_strike'] for n in names] or [0])} s, lost fast {total(x, 'fast'):.0f}"
            f" slow {total(x, 'slow'):.0f} standing {total(x, 'standing'):.0f}, rolling {rolling:.0f} ({rolling / minutes:.1f} a min),"
            f" deaths {total(x, 'died')}, minutes {total(x, 'min'):.0f}"
        )
    if new and names:
        a = total(old, "fast") + total(old, "slow")
        b = total(new, "fast") + total(new, "slow")
        if not a:
            print("RULE: the old side lost nothing while rolling")
            return
        per_minute = (b / total(new, "min")) / (a / total(old, "min"))
        print(f"RULE (a rolling ball loses at most a quarter more): total {b / a - 1:+.0%}, per minute {per_minute - 1:+.0%}")


if len(sys.argv) not in (2, 3):
    sys.exit(USAGE)
main(sys.argv[1:])
