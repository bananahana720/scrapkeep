"""What the Highdraft's own park events sound like: the thing itself, not a tune about it.

    python -I highdraft_events.py [--out <assets/audio/stingers>]

Built from noise, damped knocks and a rock wall's echo, with any tone far underneath. Each warning lasts one bar
and ends on the moment the event comes. Which park plays which is in BY_ZONE.

  riser_fin_groan        a rock fin works loose: stone drags on stone, catches, cracks
  drop_fin_topple        it topples: a split, a slam with weight, then stones falling for two seconds
  riser_needle_clatter   the needles are struck by lightning: dry metal clatter that catches, drops out and holds
  drop_needle_slam       the strike: a tearing crack, a deep slam, the roll off the rock
  riser_steam_build      the collector boils over: pressure and hiss that flare up and then hold
  drop_steam_blast       it blows: a crack, then the blast
  riser_cargo_winch      a crew barge comes down its cable in the Islands: an iron ratchet that runs faster and faster
  drop_cargo_crash       the cargo crashes down, and one iron clank as it settles
  riser_timber_strain    the same barge in the Crown, where it is a timber raft: beams strain and crack
  drop_timber_collapse   the raft comes down: beams collapse, the last one bounces

Same finish and level as the cut stingers:
-16 LUFS, true peak at or under -1 dBTP, 44.1 kHz mono. The noise is seeded, so the same files come out every time.
"""

import argparse
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from scipy import signal

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cut_stingers import PROJECT, RATE, finish, level, lufs, true_peak_db, write_wav  # noqa: E402

BY_ZONE = {"3_1": ("riser_fin_groan", "drop_fin_topple", "riser_cargo_winch", "drop_cargo_crash"),
           "3_2": ("riser_needle_clatter", "drop_needle_slam", "riser_steam_build", "drop_steam_blast",
                   "riser_timber_strain", "drop_timber_collapse")}
WARN_S = 1.86
rng = np.random.default_rng(1222)


def reseed(number):
    global rng
    rng = np.random.default_rng(number)


def t_of(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def band(x, lo, hi, order=2):
    if lo is None:
        sos = signal.butter(order, hi, "lowpass", fs=RATE, output="sos")
    else:
        sos = signal.butter(order, [lo, hi], "bandpass", fs=RATE, output="sos")
    return signal.sosfilt(sos, x)


def noise(n, lo, hi):
    return band(rng.standard_normal(n), lo, hi)


def unit(x):
    return x / (np.sqrt(np.mean(x ** 2)) + 1e-12)


def slow(n, rate, floor=0.0):
    """A random swell between floor and 1 that changes about rate times a second."""
    points = max(4, int(n / RATE * rate) + 3)
    y = np.interp(np.linspace(0, points - 1, n), np.arange(points), rng.random(points))
    return floor + (1 - floor) * y


def add(x, at, y):
    s = int(at * RATE)
    if s < len(x):
        x[s:s + len(y)] += y[:len(x) - s]


def canyon(x, seconds, wet, cut):
    """x with an open rock wall's answer: a few early slaps, then a dull tail."""
    t = t_of(seconds)
    wall = band(rng.standard_normal(len(t)) * np.exp(-t / (seconds / 5)) * 0.04, 90, cut)
    for at, amount in ((0.031, 0.35), (0.057, 0.28), (0.093, 0.2), (0.142, 0.14)):
        wall[int(at * RATE)] += amount
    return x + wet * signal.fftconvolve(x, wall)[:len(x)]


def stone(size):
    """One stone knocked: a few dead, unrelated modes and a scuff. size runs from 0, a pebble, to 1, a boulder."""
    f = 2600.0 * 0.055 ** size * rng.uniform(0.75, 1.3)
    d = 0.0035 + 0.035 * size
    t = t_of(d * 7 + 0.01)
    modes = np.zeros(len(t))
    for ratio, amount in ((1, 1), (1.47, 0.8), (2.09, 0.6), (2.83, 0.45), (3.71, 0.25)):
        ratio *= rng.uniform(0.93, 1.07)
        modes += amount * np.sin(2 * np.pi * f * ratio * t + rng.uniform(0, 6)) * np.exp(-t * ratio ** 0.7 / d)
    scuff = band(rng.standard_normal(len(t)), max(60, f * 0.5), min(16000, f * 6)) * np.exp(-t / (d * 1.3))
    return (modes * 0.5 + unit(scuff) * np.exp(-t / d) * 1.1) * (0.12 + size ** 1.3)


def rubble(seconds, count, when, size):
    x = np.zeros(int(seconds * RATE))
    for _ in range(count):
        at = when(rng.random())
        add(x, at, stone(size(rng.random(), at)) * rng.uniform(0.4, 1))
    return x


def split(amount):
    t = t_of(0.16)
    sharp = unit(noise(len(t), 250, 5500)) * np.exp(-t / 0.012) * 1.6
    return (sharp + unit(noise(len(t), 90, 700)) * np.exp(-t / 0.035)) * amount


def iron(size, damp=1.0):
    """A piece of iron or hard timber knocked: close unrelated partials, short when it is held or loaded."""
    f = 2100.0 * 0.09 ** size * rng.uniform(0.94, 1.06)
    d = (0.012 + 0.09 * size) * damp
    t = t_of(min(d * 6 + 0.02, 1.2))
    modes = np.zeros(len(t))
    for ratio, amount in ((1, 0.8), (1.34, 1), (1.83, 0.8), (2.41, 0.7), (3.17, 0.5), (4.6, 0.35), (6.3, 0.2)):
        modes += amount * np.sin(2 * np.pi * f * ratio * rng.uniform(0.98, 1.02) * t + rng.uniform(0, 6)) * np.exp(-t * ratio ** 0.8 / d)
    knock = unit(band(rng.standard_normal(len(t)), 300, 6000, 1)) * np.exp(-t / 0.004) * 1.6
    return (modes * 0.4 + knock) * np.minimum(t / 0.0006, 1)


def riser_fin_groan():
    t = t_of(WARN_S)
    n, far = len(t), t / t[-1]
    grab = slow(n, 13, 0.12) * slow(n, 5, 0.35)
    drag = unit(noise(n, 110, 900)) + 0.45 * unit(noise(n, 900, 3200)) * slow(n, 40, 0.1)
    deep = unit(noise(n, 28, 110)) * slow(n, 7, 0.4)
    grit = rubble(WARN_S, 260, lambda u: 1.84 * u ** 0.62, lambda u, at: 0.05 + 0.42 * u ** 2)
    x = drag * grab * (0.18 + 0.82 * far ** 1.2) * 0.8 + deep * (0.25 + 0.75 * far) + grit * (0.35 + 0.65 * far) * 1.5
    for at, amount in ((0.09, 0.55), (0.61, 0.5), (0.98, 0.8), (1.13, 0.5), (1.47, 0.95), (1.71, 1.2)):
        add(x, at, split(amount) * 1.7)
    groan = sum(np.sin(k * 2 * np.pi * hz(31) * (t + 0.05 * t ** 2)) / k for k in range(1, 5))
    return canyon(x + groan * 0.10 * far, 0.7, 0.8, 2600)


def drop_fin_topple():
    seconds, slam = 2.7, 0.13
    t, after = t_of(seconds), t_of(seconds - slam)
    n = len(t)
    x = np.zeros(n)
    add(x, 0, split(2.0))
    add(x, 0.045, split(1.4))
    weight = unit(noise(len(after), 26, 95)) * np.exp(-after / 0.42) * 4.2
    weight += np.sin(2 * np.pi * 47 * after - 6 * np.exp(-after / 0.04)) * np.exp(-after / 0.25) * 3.2
    body = unit(noise(len(after), 90, 750)) * np.exp(-after / 0.16) * 2.0
    add(x, slam, (weight + body) * np.minimum(after / 0.004, 1))
    # The slab breaks up: a dense fall of stones that thins out, the big ones first.
    x += rubble(seconds, 520, lambda u: 0.15 + 2.3 * u ** 1.5, lambda u, at: (0.2 + 0.8 * u ** 1.7) * np.exp(-max(0, at - 0.2) / 4.0)) * 0.62
    for at, amount in ((0.47, 0.9), (0.71, 0.8), (0.98, 0.9), (1.32, 0.7), (1.74, 0.55)):
        boulder = t_of(0.3)
        add(x, at, unit(noise(len(boulder), 35, 240)) * np.exp(-boulder / 0.08) * amount * 2.4)
    slide = unit(noise(n, 350, 2600)) * slow(n, 24, 0.2) * np.exp(-np.clip(t - 0.3, 0, None) / 0.9) * np.minimum(t / 0.3, 1) * 0.45
    return canyon(x + slide, 1.3, 0.9, 2200)


def sparks(n, strength):
    """Short hard bursts, one at each half wave of the mains or none, never twice alike."""
    x, at, hot = np.zeros(n), 0.0, 1.0
    while at < n / RATE - 0.01:
        lit = strength(at)
        hot = np.clip(hot + rng.normal(0, 0.35), 0.1, 1.5)
        if rng.random() < 0.35 + 0.6 * lit:
            decay, t = rng.uniform(0.0008, 0.0035), t_of(0.007)
            burst = band(rng.standard_normal(len(t)), 700, 9000, 1) * np.exp(-t / decay)
            burst[:6] += np.array([3, -2, 2, -1, 1, -0.5]) * 0.8
            add(x, at + rng.uniform(0, 0.0012), burst * hot * lit)
        at += 1 / 120.0
    return x


def pops(seconds, count):
    x = np.zeros(int(seconds * RATE))
    for _ in range(count):
        t = t_of(0.012)
        pop = band(rng.standard_normal(len(t)), 1200, 12000, 1) * np.exp(-t / rng.uniform(0.0004, 0.002))
        pop[0] += 3
        at = seconds * rng.random() ** 0.7
        for k in range(rng.integers(1, 5)):
            add(x, at + k * rng.uniform(0.003, 0.012), pop * rng.uniform(0.3, 1.2))
    return x


def riser_needle_clatter():
    t = t_of(WARN_S)
    n, far = len(t), t / t[-1]

    def lit(at):
        if at > 1.18:
            return 0.35 + 0.65 * (at - 1.18) / 0.68
        return 0.75 if 0.0 < at < 0.16 or 0.42 < at < 0.66 or 0.86 < at < 1.05 else 0.06

    clatter = sparks(n, lit)
    steps = np.linspace(0, WARN_S, 200)
    now = np.interp(t, steps, [lit(at) for at in steps])
    now = band(np.r_[now, now], None, 40)[:n]
    hum = np.tanh(2.5 * np.sin(2 * np.pi * 60 * t)) + 0.8 * np.tanh(4 * np.sin(2 * np.pi * 120 * t + 0.4))
    hum = band(hum + 0.3 * signal.sawtooth(2 * np.pi * 120 * t), 50, 1500) * (0.12 + 0.88 * now) * (0.8 + 0.2 * slow(n, 30))
    x = unit(clatter) + unit(hum) * 0.42 * (0.5 + 0.5 * far) + pops(WARN_S, 46) * 0.5
    tone = np.sin(2 * np.pi * hz(57) * t) * far ** 2 * 0.1
    return canyon(band(x, None, 7500, 1) + tone, 0.5, 0.45, 4000)


def crack_and_roll():
    seconds = 2.8
    t = t_of(seconds)
    n = len(t)
    x = np.zeros(n)
    # Many short cracks run together, then the loudest one.
    for _ in range(26):
        at, tear = 0.11 * rng.random() ** 1.2, t_of(0.03)
        add(x, at, band(rng.standard_normal(len(tear)), 500, 9000, 1) * np.exp(-tear / 0.004) * rng.uniform(1.6, 4.4))
    slam = t_of(0.5)
    add(x, 0.115, unit(noise(len(slam), 180, 6000)) * np.exp(-slam / 0.05) * 6.0
        + unit(noise(len(slam), 35, 260)) * np.exp(-slam / 0.13) * 3.2)
    roll = unit(noise(n, 28, 170)) * 1.7 + unit(noise(n, 170, 650)) * 0.55 * np.exp(-t / 0.8)
    lumps = slow(n, 7, 0.15) ** 1.4 * np.minimum(np.clip(t - 0.1, 0, None) / 0.06, 1) * np.exp(-np.clip(t - 0.3, 0, None) / 0.95)
    x += roll * lumps * 1.7
    ring = sum(amount * np.sin(2 * np.pi * f * t) * np.exp(-t / d)
               for f, amount, d in ((392, 0.5, 0.8), (1081, 0.6, 0.55), (2118, 0.35, 0.3), (3490, 0.12, 0.16)))
    x += np.where(t > 0.115, ring, 0) * 0.22
    x += sparks(n, lambda at: 0.5 * np.exp(-at / 0.5) if at > 0.2 else 0) * 1.6
    return canyon(x, 1.6, 0.9, 1800)


def drop_needle_slam():
    return crack_and_roll()


def drop_steam_blast():
    return crack_and_roll()


def riser_steam_build():
    t = t_of(WARN_S)
    n, far = len(t), t / t[-1]
    turn = 2 * np.pi * np.cumsum(60 * (1 + 0.004 * np.cumsum(rng.standard_normal(n)) / np.sqrt(n))) / RATE
    half = np.abs(np.sin(turn))
    flicker = np.clip(slow(n, 22) * 0.7 + slow(n, 6) * 0.7, 0.12, 1.2)
    throb = np.tanh(6 * (np.sin(turn) + 0.45 * np.sin(3 * turn + 0.5) + 0.5 * np.sin(2 * turn)) * (0.6 + 0.6 * flicker))
    pressure = 0.55 * band(throb, 180, 3600, 1) + 1.1 * band(np.sign(np.sin(turn)) * half ** 6, 700, 4200, 1) * flicker * 2.5
    hiss = unit(noise(n, 1300, 9500)) * half ** 1.6 * flicker
    spit = unit(noise(n, 2500, 11000)) * np.clip(slow(n, 90) - 0.62, 0, 1) * 3.0
    low = np.sin(2 * turn) * 0.5 + np.sin(4 * turn) * 0.25
    x = (unit(pressure) + hiss * 1.9 + spit * 1.0 + low * 0.28) * (0.22 + 0.78 * far ** 1.1)
    # It flares up once on the way and holds from then on.
    x *= 0.55 + 0.45 * np.clip(np.exp(-((t - 0.55) / 0.16) ** 2) + np.clip((t - 0.95) / 0.25, 0, 1), 0, 1)
    return canyon(band(x, 45, 8500, 1), 0.4, 0.35, 4500)


def rope_groan(seconds, slow_hz, fast_hz, pitch=1.0):
    """Fibre slipping under load: a run of little jerks through a hollow, dull body."""
    n = int(seconds * RATE)
    jerks, at = np.zeros(n), 0.004
    while at < seconds - 0.01:
        jerks[int(at * RATE)] += rng.uniform(0.5, 1.2)
        at += rng.uniform(0.75, 1.3) / (slow_hz + (fast_hz - slow_hz) * (at / seconds) ** 1.3)
    jerks = signal.lfilter([1], [1, -0.86], jerks + rng.standard_normal(n) * 0.004)
    x = np.zeros(n)
    for f, q, amount in ((235, 6, 1), (410, 8, 0.9), (690, 9, 0.7), (1120, 8, 0.35)):
        b, a = signal.iirpeak(f * pitch, q, fs=RATE)
        x += amount * signal.lfilter(b, a, jerks)
    t = np.arange(n) / RATE
    return unit(x) * np.minimum(t / 0.05, 1) * np.minimum((seconds - t) / 0.12, 1)


def gust(n, lo, hi):
    return unit(noise(n, lo, hi)) + 0.5 * unit(noise(n, lo * 0.35, lo * 1.3))


def pawl(weight=1.0):
    """The ratchet's pawl falls into the next tooth: a clack of hard iron with its body at 1 to 3 kHz."""
    x = np.zeros(int(0.22 * RATE))
    add(x, 0, iron(0.0625, 1.8) * 0.9)
    add(x, 0.005, iron(0.25, 1.8) * 1.5 * weight)
    return band(x, 1000, 3000)


def riser_cargo_winch():
    t = t_of(WARN_S)
    n, far = len(t), t / t[-1]
    x = unit(noise(n, 40, 230)) * slow(n, 14, 0.25) * (0.3 + 0.7 * far) * 0.2
    # The first tooth is the clearest, so the warning is heard from its first moment. Then the drum runs away.
    teeth = [0.0, 0.085]
    while teeth[-1] < WARN_S - 0.05:
        teeth.append(teeth[-1] + 0.085 * (0.042 / 0.085) ** (teeth[-1] / WARN_S) * rng.uniform(0.92, 1.08))
    # Under each click iron drags on iron and dies away before the next one.
    drag = np.zeros(n)
    for i, at in enumerate(teeth):
        if i == 0:
            add(x, at, pawl(1.5) * 2.0)
        else:
            add(x, at, pawl(rng.uniform(0.85, 1.15)) * (1.65 + 0.35 * at / WARN_S) * rng.uniform(0.9, 1.1))
        add(drag, at, np.exp(-t_of(0.2) / 0.04) * 1.6)
    x += unit(noise(n, 1050, 2400)) * drag * 2.0
    add(x, 0.05, rope_groan(0.68, 24, 41, 2.6) * 0.125)
    add(x, 1.18, rope_groan(0.66, 40, 74, 2.8) * 0.15)
    # The file's loudness is fixed, so its first second gets the larger share of it.
    x *= np.interp(t, [0, 0.35, 0.95, 1.3, WARN_S], [1.4, 1.0, 1.0, 0.65, 0.72])
    return canyon(x, 0.4, 0.2, 5000)


def drop_cargo_crash():
    t = t_of(2.1)
    n = len(t)
    x = unit(noise(n, 45, 160)) * np.exp(-t / 0.16) * 3.4
    add(x, 0, iron(0.95, 0.8) * 2.4)
    add(x, 0.004, iron(0.6, 0.8) * 2.2)
    burst = unit(noise(n, 1100, 4500)) * np.exp(-t / 0.2) * 5.4 + unit(noise(n, 120, 900)) * np.exp(-t / 0.2) * 0.9
    x += burst * np.minimum(t / 0.003, 1) * (0.7 + 0.3 * slow(n, 35))
    # Crates burst and tumble for half a second. Then one piece of iron settles, and nothing more.
    for at, size, amount in ((0.09, 0.3, 2.0), (0.17, 0.5, 2.0), (0.29, 0.36, 1.8), (0.38, 0.45, 1.5), (0.52, 0.5, 1.0)):
        add(x, at, iron(size, 0.55) * amount)
    add(x, 1.02, iron(0.5, 2.6) * 1.2)
    return canyon(x, 0.9, 0.4, 3400)


def boards(seconds):
    """Heavy boards dancing on their joints, closer and closer."""
    x, at = np.zeros(int(seconds * RATE)), 0.03
    while at < seconds - 0.03:
        far = at / seconds
        add(x, at, iron(rng.uniform(0.5, 0.74), 0.6) * (0.3 + 0.7 * far) * rng.uniform(0.55, 1.2))
        at += 0.19 * (0.052 / 0.19) ** far * rng.uniform(0.55, 1.5)
    return x


def riser_timber_strain():
    t = t_of(WARN_S)
    n, far = len(t), t / t[-1]
    x = unit(noise(n, 40, 230)) * slow(n, 14, 0.25) * (0.4 + 0.6 * far) * 1.25
    x = x + gust(n, 1200, 8000) * (0.08 + 0.5 * far ** 1.7) * (0.75 + 0.25 * slow(n, 30)) + boards(WARN_S) * 1.7
    # It gives three times, longer each time, and does not catch itself again at the end.
    for at, seconds, amount in ((0.28, 0.15, 0.55), (0.77, 0.22, 0.8), (1.27, 0.6, 1.15)):
        m = t_of(seconds)
        fade = np.exp(-np.clip(m - seconds * 0.55, 0, None) / (seconds * 0.16)) if at < 1.2 else 1
        add(x, at, gust(len(m), 900, 7000) * np.minimum(m / 0.012, 1) * fade * amount)
        add(x, at, iron(0.35, 0.4) * amount * 1.2)
    return canyon(band(x, None, 7000, 1), 0.4, 0.35, 3500)


def drop_timber_collapse():
    t = t_of(2.5)
    n = len(t)
    x = np.zeros(n)
    add(x, 0, iron(0.95, 0.8) * 3.2)
    add(x, 0.004, iron(0.6, 0.8) * 2.2)
    x += unit(noise(n, 30, 130)) * np.exp(-t / 0.2) * 3.6
    burst = unit(noise(n, 350, 7500)) * np.exp(-t / 0.5) * 2.6 + unit(noise(n, 90, 700)) * np.exp(-t / 0.4) * 1.3
    x += burst * np.minimum(t / 0.008, 1) * (0.8 + 0.2 * slow(n, 35))
    x += gust(n, 1100, 6500) * np.minimum(t / 0.5, 1) * np.exp(-np.clip(t - 0.5, 0, None) / 0.6) * slow(n, 16, 0.3)
    # One last beam comes down and bounces out.
    for at, size, amount in ((1.12, 0.82, 1.5), (1.33, 0.76, 0.85), (1.45, 0.74, 0.55), (1.52, 0.72, 0.4), (1.565, 0.72, 0.28)):
        add(x, at, iron(size) * amount)
    return canyon(x, 1.1, 0.7, 2400)


# Each file's seed, or None to go on with the noise of the file before it. The order is part of the bytes.
PLAN = (("3_1", "riser_fin_groan", 1222), ("3_1", "drop_fin_topple", None),
        ("3_2", "riser_needle_clatter", None), ("3_2", "drop_needle_slam", None),
        ("3_2", "riser_steam_build", 31), ("3_2", "drop_steam_blast", 32),
        ("3_1", "riser_cargo_winch", 36), ("3_1", "drop_cargo_crash", 37),
        ("3_2", "riser_timber_strain", 34), ("3_2", "drop_timber_collapse", 35))


def design(out_dir):
    report = {}
    for zone, cue, number in PLAN:
        if number is not None:
            reseed(number)
        x = level(finish(globals()[cue](), 0.008 if cue.startswith("riser_") else 0.35))
        write_wav(out_dir / zone / f"{cue}.wav", x)
        report.setdefault(zone, {})[cue] = {"kind": "designed", "samples": len(x), "lufs": round(float(lufs(x)), 2),
                                            "dbtp": round(float(true_peak_db(x)), 2)}
    return report


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, default=PROJECT / "assets/audio/stingers")
    args = ap.parse_args()
    manifest_path = args.out / "manifest.json"
    manifest = json.loads(manifest_path.read_text())
    for zone, rows in design(args.out).items():
        for cue, row in rows.items():
            sha = hashlib.sha256((args.out / zone / f"{cue}.wav").read_bytes()).hexdigest()[:12]
            print(zone, cue, row, sha)
        manifest[zone]["cues"].update(rows)
    manifest_path.write_text(json.dumps(manifest, indent=1, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
