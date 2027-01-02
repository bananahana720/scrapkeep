#!/usr/bin/env python3
"""A whole park as a player hears it: looks for the weak moments in a run that the film recorder took down.

    python3 park_ear.py <log> <bus folder> [--events <events-N.ndjson>] [--json <file>] [--each] [--fps 60] [--cut <from s> <to s> <file.wav>]

The run is any drawn or headless one with --film-timeline and --film-buses, for example tools/band_run.gd. Prints:
  silence    stretches of play in which everything together, or the music alone, falls away
  change     each change of what the music plays, with what the game told in the second and a half before it
  repeat     sounds that start again and again, and how much of that is the very same pitch
  --fps is the number of pictures the film was made at: a robot run's log can count by the steps of play instead
  buried     warnings that stand under the rest of the sound in most of the bands where they are loudest
Numbers say where to listen. They do not say how it sounds. numpy only.
"""
import json
import re
import sys
import wave
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np

STEP_S = 0.1
QUIET_DB, NO_MUSIC_DB, QUIET_S, NO_MUSIC_S = -42.0, -50.0, 1.5, 3.0
CAUSE_S = 1.5
REPEAT_S, REPEAT_N = 10.0, 12
WARN_S, FFT = 0.3, 32768
CENTRES = [1000 * 2 ** (i / 3) for i in range(-12, 11)]
# What the game tells so often that it explains nothing.
CHATTER = {"scrap_collected", "cogs_collected", "shot_fired", "pressure_changed", "line_state_changed", "world_fact", "enemy_struck",
    "enemy_spawned", "prompt_shown", "boosted", "landed", "moment_seen", "beacon_charge_changed", "enemy_killed", "hung_machine_ended", "ability_ready",
    "cause_fired", "posture_changed", "strike_deflected", "overflow_cashed", "synergy_discovered", "achievement_earned", "cadence_hit"}


def db(power):
    return 10 * np.log10(np.maximum(power, 1e-12))


def track(folder, name):
    parts = sorted(Path(folder).glob(f"{name}-[0-9][0-9][0-9]*.f32"))
    return np.concatenate([np.fromfile(p, dtype="<f4") for p in parts]).reshape(-1, 2) if parts else np.zeros((0, 2), "f4")


def weighted(x, rate):
    """Level of each tenth of a second over the last 0.4 s, after ITU-R BS.1770 without its gates."""
    step, out = int(STEP_S * rate), []
    n = 4 * step
    f = np.fft.rfftfreq(n, 1 / rate)
    weight = (1 + 0.585 / (1 + (1681.97 / np.maximum(f, 1)) ** 2)) / np.sqrt(1 + (38.13 / np.maximum(f, 1)) ** 4)
    for at in range(0, len(x) - n, step):
        out.append(float((np.abs(np.fft.rfft(x[at:at + n], axis=0)) ** 2 * (weight ** 2)[:, None]).sum()) * 2 / n ** 2)
    return db(np.array(out)) - 0.691


def bands(x, rate):
    spec = (np.abs(np.fft.rfft(x, FFT, axis=0)) ** 2).sum(axis=1)
    f = np.fft.rfftfreq(FFT, 1 / rate)
    return np.array([spec[(f >= c / 2 ** (1 / 6)) & (f < c * 2 ** (1 / 6))].sum() for c in CENTRES]) + 1e-9


def stretches(low, least_s):
    out, start = [], None
    for i, quiet in enumerate([*low, False]):
        if quiet and start is None:
            start = i
        elif not quiet and start is not None:
            if (i - start) * STEP_S >= least_s:
                out.append((start * STEP_S, i * STEP_S))
            start = None
    return out


def read_log(path, fps):
    log = {"rate": 48000, "begin": 0.0, "music": [], "cues": [], "play": []}
    for line in open(path, errors="replace"):
        part = line.rstrip("\n").split(" ")
        if line.startswith("SCRAPKEEP_RECORD"):
            log["begin"], log["rate"] = float(part[1]), int(part[2])
        elif line.startswith("SCRAPKEEP_MUSIC"):
            log["music"].append((float(part[1]), " ".join(part[2:])))
        elif line.startswith("SCRAPKEEP_FILM"):
            log["play"].append((float(part[1]), part[2]))
        elif line.startswith("SCRAPKEEP_CUE"):
            try:
                log["cues"].append((float(part[1]), int(part[2]), part[3], json.loads(" ".join(part[4:]))))
            except ValueError:
                pass
        elif line.startswith("SCRAPKEEP_RATE"):
            log["rate_told"] = float(part[1])
    slow = log.get("rate_told", fps) / fps if fps else 1.0
    log["begin"] *= slow
    for rows in (log["music"], log["cues"], log["play"]):
        rows[:] = [(row[0] * slow, *row[1:]) for row in rows]
    return log


def main(argv):
    log = read_log(argv[0], float(argv[argv.index("--fps") + 1]) if "--fps" in argv else 0.0)
    folder, rate, begin = argv[1], log["rate"], log["begin"]
    if "--cut" in argv:
        i = argv.index("--cut")
        a, b = (int((float(v) - begin) * rate) for v in argv[i + 1:i + 3])
        with wave.open(argv[i + 3], "wb") as w:
            w.setnchannels(2), w.setsampwidth(2), w.setframerate(rate)
            w.writeframes((np.clip(track(folder, "master_out")[max(a, 0):b], -1, 1) * 32767).astype("<i2").tobytes())
        return
    master, music, warn = (track(folder, t) for t in ("master_out", "music", "warn"))
    events = []
    if "--events" in argv:
        for line in open(argv[argv.index("--events") + 1]):
            row = json.loads(line)
            if row["event"] not in CHATTER:
                events.append((row["tick"] / 90, row["event"], [a if isinstance(a, (str, int, float, bool)) else "-" for a in row["args"]]))
    found = {"seconds": round(len(master) / rate, 1), "silence": [], "change": [], "repeat": [], "buried": []}

    whole, band = weighted(master, rate), weighted(music, rate)
    found["level"] = [round(float(np.median(whole[i:i + 100])), 1) for i in range(0, len(whole), 100)]
    found["music_level"] = [round(float(np.median(band[i:i + 100])), 1) for i in range(0, len(band), 100)]
    state_at = lambda at: next((s for t, s in reversed(log["music"]) if t <= at), "")
    for what, level, limit, least in (("everything", whole, QUIET_DB, QUIET_S), ("music", band, NO_MUSIC_DB, NO_MUSIC_S)):
        for a, b in stretches(level < limit, least):
            found["silence"].append({"what": what, "from": round(a + begin, 1), "to": round(b + begin, 1), "state": state_at(a + begin)})

    def causes(at):
        return [f"{t - at:+.1f} {name} {args}" for t, name, args in events if at - CAUSE_S <= t <= at + 0.3][-8:]
    pick = lambda s: {k: v for k, v in re.findall(r"(\w+)=(\S*)", s) if k in ("mix", "pack", "track", "section", "band")}
    was = {}
    for at, state in log["music"]:
        now = pick(state)
        diff = {k: f"{was.get(k, '')} > {v}" for k, v in now.items() if was.get(k) != v}
        if was and diff:
            i = int((at - begin) / STEP_S)
            step = float(np.median(band[i:i + 20]) - np.median(band[max(i - 24, 0):max(i - 4, 1)])) if 4 < i < len(band) - 5 else 0.0
            found["change"].append({"at": round(at, 1), "what": diff, "music_db": round(step, 1), "before": causes(at)})
        was = now

    plays = defaultdict(list)
    for at, rank, lane, cue in log["cues"]:
        if len(cue) > 2 and cue[2] in ("now", "spatial"):
            plays[cue[1]].append((at, round(float(cue[4]), 2) if cue[2] == "now" and isinstance(cue[4], (int, float)) else 0.0, lane))
    for sound, rows in plays.items():
        times = np.array([r[0] for r in rows])
        most, where = max((int(((times >= t) & (times < t + REPEAT_S)).sum()), t) for t in times)
        same = Counter(r[1] for r in rows).most_common(1)[0][1] / len(rows)
        if most >= REPEAT_N:
            found["repeat"].append({"sound": sound, "lane": rows[0][2], "times": len(rows), "most_in_10_s": most, "at": round(where, 1), "same_pitch": round(same, 2)})
    found["repeat"].sort(key=lambda r: -r["most_in_10_s"])

    size, step = int(WARN_S * rate), int(0.01 * rate)
    fader = {"music": MUSIC, "hits": SFX, "shots": SFX, "rest": SFX, "ambient": AMBIENT}
    others = {t: track(folder, t) for t in fader}
    rows = defaultdict(list)
    for at, rank, lane, cue in log["cues"]:
        if lane != "warn" or cue[2] not in ("now", "spatial"):
            continue
        a = int((at - begin) * rate)
        mine = warn[max(a, 0):a + 2 * size]
        level = np.array([float((mine[i:i + step] ** 2).mean()) for i in range(0, len(mine) - step, step)])
        if not len(level) or level[:30].max() < 1e-8:
            continue
        # Only while it sounds: from its first loud hundredth of a second until it is 15 dB down, at most WARN_S.
        loud = np.flatnonzero(level[:30] > level[:30].max() / 30)
        on = a + int(loud[0]) * step
        long = max(4, int(loud[-1] - loud[0]) + 1) * step
        ring = bands(warn[on:on + long], rate) * SFX
        rest = {t: bands(x[on:on + long], rate) * fader[t] if len(x) >= on + long else np.zeros(len(CENTRES)) for t, x in others.items()}
        top = np.argsort(ring)[-6:]
        over = lambda parts: float(np.median(10 * np.log10(ring[top] / (sum(parts) + 1e-9)[top])))
        rows[cue[1]].append({"at": round(at, 1), "over": round(over(rest.values()), 1), "over_music": round(over([rest["music"]]), 1),
            "over_effects": round(over([v for t, v in rest.items() if t != "music"]), 1), "ms": long * 1000 // rate, "hz": int(CENTRES[int(np.argmax(ring))]),
            "level": cue[5] if len(cue) > 5 else cue[4], "for": cue[0], "how": cue[2]})
    for sound, got in rows.items():
        middle = lambda key: round(float(np.median([g[key] for g in got])), 1)
        found["buried"].append({"sound": sound, "heard": len(got), "under": sum(g["over"] < 0 for g in got), "over": middle("over"), "over_music": middle("over_music"),
            "over_effects": middle("over_effects"), "each": got})
    found["buried"].sort(key=lambda r: r["over"])

    if "--json" in argv:
        Path(argv[argv.index("--json") + 1]).write_text(json.dumps(found, indent=1))
    print(f"{found['seconds']} s. Level every 10 s, everything: {found['level']}\n  music: {found['music_level']}")
    for part in ("silence", "change", "repeat", "buried"):
        print(f"\n{part}: {len(found[part])}")
        for row in found[part][:60]:
            print("  " + "  ".join(f"{k} {v}" for k, v in row.items() if k != "each"))
            for one in row.get("each", []) if "--each" in argv else []:
                print("      " + "  ".join(f"{k} {v}" for k, v in one.items()))


# The faders of the parts of the mix, as power (mix_rows.gd BUS_DB).
MUSIC, SFX, AMBIENT = 10 ** (-1.0 / 10), 10 ** (-9.0 / 10), 10 ** (-7.0 / 10)

if __name__ == "__main__":
    main(sys.argv[1:])
