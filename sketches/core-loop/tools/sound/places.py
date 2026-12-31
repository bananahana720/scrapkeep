#!/usr/bin/env python3
"""What the places of worlds 2 to 4 sound like while the ball rolls past them.

    python3 places.py <core-loop>/assets/audio/world

Loops without a join, made as in roll.py, whose helpers they use. Each place is told by what it does:
the mine's wheel comes round, the hole breathes and drops grit, the vent flutters upward, the island
strains at its ropes, the spire sings in the wind, the cable hums with a pulley's tick on it. They
leave the lows to the bass and most of 1 to 5 kHz to the tune and the warnings. Rows and distances
are in src/presentation/world_fx/world_fx_specs.gd SOUNDS.
"""
import sys
import wave
from pathlib import Path

import numpy as np
from roll import CEILING, LOW_HZ, RATE, grain, level, shape, sway

RMS = 0.048
# The rate every sound of a place has. Made at RATE, then written with more points round the same circle.
OUT_RATE = 44100


def n(seconds):
    return int(seconds * RATE)


def ring(size, hz, wobble, turns, rng):
    """A steady note that closes with the circle and leans up and down `wobble` as a share of itself."""
    a = np.arange(size) / size * 2 * np.pi
    whole = round(hz * size / RATE)
    lean = sum(np.sin(a * k + rng.uniform(0, 7)) / k for k in turns) * wobble * whole
    return np.sin(a * whole + lean)


def swell(size, at, width):
    """One swell round the circle, 0 to 1. `at` and `width` are shares of it."""
    d = np.abs((np.arange(size) / size - at + 0.5) % 1.0 - 0.5)
    return np.exp(-((d / width) ** 2))


def put(out, at, g):
    out[np.arange(int(at), int(at) + len(g)) % len(out)] += g


def headframe(r):
    """The wheel over the shaft comes round every three seconds: a rumble, a spoke's clank, a dry squeal."""
    size = n(12.0)
    out = 0.8 * level(shape(size, [(170, 0.3, 1.0), (330, 0.3, 0.5)], r)) * (0.65 + 0.35 * np.sin(np.arange(size) / size * 2 * np.pi * 4))
    for k in range(4):
        by = 1 + r.normal(0, 0.01)
        put(out, (k / 4 + 0.05) * size, 1.9 * grain([(214 * by, 0.12, 1.0), (346 * by, 0.09, 0.7), (561 * by, 0.05, 0.4)]))
        put(out, (k / 4 + 0.052) * size, 1.5 * grain([(148 * by, 0.05, 1.0)]))
        out += 0.5 * swell(size, k / 4 + 0.16, 0.014) * ring(size, 742 * by, 0.004, [5, 9], r)
    return out


def sinkhole(r):
    """A breath across the mouth of a bottle as wide as a town, and grit that lets go and rattles down."""
    size = n(11.0)
    breath = 0.35 + 0.65 * (swell(size, 0.2, 0.16) + 0.8 * swell(size, 0.68, 0.2))
    out = level(shape(size, [(128, 0.05, 1.0), (257, 0.05, 0.55), (390, 0.35, 0.35)], r)) * breath
    for start in (0.36, 0.83):
        at = start * size
        gap = 0.16
        for k in range(9):
            by = 2 ** r.normal(0, 0.12)
            put(out, at, 3.2 * 0.8 ** k * grain([(690 * by, 0.018, 1.0), (1040 * by, 0.01, 0.4)]))
            at += gap * RATE
            gap *= 0.82
    return out


def vent(r):
    """Hot air that lifts: it beats like a sheet in a draught, and every beat leans upward."""
    size = n(6.0)
    beat = (np.arange(size) / size * 27) % 1.0
    out = level(shape(size, [(310, 0.4, 1.0), (640, 0.4, 0.6)], r)) * (0.55 + 0.75 * np.exp(-beat * 3.5))
    out += 0.45 * level(shape(size, [(6400, 0.4, 1.0)], r)) * (0.4 + 0.6 * beat)
    return out


def sky_island(r):
    """Tons of rock on ropes: a rope takes the strain, creaks up and lets go, over a hum of stone."""
    size = n(13.0)
    out = 0.7 * level(shape(size, [(142, 0.12, 1.0), (285, 0.12, 0.4)], r)) * sway(size, 0.4, [2, 3, 5], r)
    for start, length, low, high in [(0.08, 1.5, 8, 21), (0.41, 1.0, 10, 26), (0.47, 0.8, 12, 30), (0.74, 1.8, 7, 24)]:
        t, by = 0.0, 1 + r.normal(0, 0.05)
        while t < length:
            share = t / length
            tone = by * (1 + 0.5 * share)
            put(out, start * size + t * RATE, 2.6 * np.sin(np.pi * min(1.0, share + 0.1)) * grain([(262 * tone, 0.022, 1.0), (548 * tone, 0.014, 0.6), (905 * tone, 0.007, 0.25)]))
            t += 1 / (low + (high - low) * share) * (1 + r.normal(0, 0.08))
    return out


def spire(r):
    """Wind on a tall thin thing: two notes that never agree and swell by turns."""
    size = n(14.0)
    out = 0.5 * level(shape(size, [(420, 0.5, 1.0), (7000, 0.4, 0.1)], r)) * sway(size, 0.5, [2, 3, 7], r)
    for hz, at, width in [(311, 0.15, 0.14), (392, 0.42, 0.12), (316, 0.66, 0.13), (587, 0.86, 0.09)]:
        out += 1.1 * swell(size, at, width) * ring(size, hz, 0.0012, [3, 7, 11], r) * (0.8 + 0.2 * ring(size, 5.3, 0, [1], r))
    return out


def cable(r):
    """A wire under load: it hums, and a pulley ticks along it two and one."""
    size = n(8.0)
    out = sum(g * ring(size, hz, 0.0006, [2, 5], r) for hz, g in [(196, 0.8), (393, 0.5), (592, 0.22)]) * sway(size, 0.45, [2, 5, 7], r)
    out += 0.25 * level(shape(size, [(520, 0.4, 1.0), (7200, 0.4, 0.3)], r))
    for k in range(8):
        for off, gain in [(0.0, 1.0), (0.22, 0.6), (0.6, 0.8)]:
            by = 1 + r.normal(0, 0.02)
            put(out, (k + off) / 8 * size, 2.4 * gain * grain([(830 * by, 0.02, 0.7), (415 * by, 0.03, 1.0), (6300 * by, 0.003, 0.4)]))
    return out


def sails(r):
    """Hung canvas: it fills with a low breath, beats three or four times as it spills it, and its loops tick on the rope."""
    size = n(12.0)
    out = 0.35 * level(shape(size, [(260, 0.5, 1.0), (6800, 0.4, 0.12)], r)) * sway(size, 0.5, [2, 3, 5], r)
    for at, beats in [(0.1, 4), (0.36, 3), (0.55, 5), (0.83, 3)]:
        out += 0.7 * swell(size, at - 0.03, 0.025) * level(shape(size, [(310, 0.4, 1.0)], r))
        t = at * size
        for k in range(beats):
            g = 1.0 - 0.17 * k
            long = n(0.09)
            puff = r.normal(0, 1, long) * np.hanning(long) ** 0.5 * np.exp(-np.arange(long) / long * 4)
            puff = np.convolve(puff, np.hanning(19) / 9.5, "same")
            put(out, t, 1.9 * g * puff)
            put(out, t + n(0.004), 1.3 * g * grain([(230, 0.03, 1.0), (415, 0.02, 0.5)]))
            t += n(0.17 + 0.03 * k + r.normal(0, 0.012))
        put(out, t + n(0.1), 0.8 * grain([(620, 0.02, 1.0), (940, 0.01, 0.5)]))
    return out


def fire(r):
    """A bed of coals as wide as a road: it draws breath, crackles, and now and then a log settles."""
    size = n(10.0)
    out = 0.7 * level(shape(size, [(190, 0.5, 1.0), (420, 0.4, 0.4)], r)) * sway(size, 0.4, [3, 5, 8, 13], r)
    out += 0.12 * level(shape(size, [(6600, 0.4, 1.0)], r)) * sway(size, 0.5, [4, 7, 11], r)
    for burst in r.uniform(0, 1, 16):
        at = burst * size
        for k in range(r.integers(2, 7)):
            by = 2 ** r.normal(0, 0.35)
            put(out, at, r.uniform(0.5, 2.2) * grain([(5600 * by, 0.0025, 0.8), (720 * by, 0.006, 1.0)]))
            at += r.exponential(0.045) * RATE
    for at in (0.31, 0.78):
        put(out, at * size, 2.2 * grain([(168, 0.07, 1.0), (301, 0.04, 0.5)]))
    return out


def pool(r):
    """Water on hot stone: a low simmer, and fat bubbles that let go, each with a little upward gulp."""
    size = n(9.0)
    out = 0.45 * level(shape(size, [(240, 0.4, 1.0), (6200, 0.4, 0.15)], r)) * sway(size, 0.3, [3, 5, 9], r)
    for at in np.sort(r.uniform(0, 1, 30)):
        long = n(r.uniform(0.05, 0.13))
        share = np.arange(long) / long
        hz = r.choice([260, 330, 392, 494, 587]) * (1 + 0.55 * share ** 2)
        put(out, at * size, r.uniform(0.5, 2.0) * np.sin(2 * np.pi * np.cumsum(hz) / RATE) * np.sin(np.pi * share) ** 0.7)
    return out


def rising_air(r):
    """Air that turns as it climbs: three slow turns that lean upward, and the grit it carries round."""
    size = n(9.0)
    turn = (np.arange(size) / size * 6) % 1.0
    out = 0.0
    for hz, a, b in [(230, 0.0, 0.5), (345, 0.25, 0.6), (520, 0.5, 0.7)]:
        out = out + level(shape(size, [(hz, 0.3, 1.0)], r)) * (0.35 + np.exp(-((((turn - a) % 1.0) - 0.4) / (0.3 * b + 0.1)) ** 2))
    out += 0.35 * level(shape(size, [(6900, 0.35, 1.0)], r)) * (0.25 + 0.75 * np.sin(np.pi * turn) ** 4)
    return out


def isle_falls(r):
    """Water that falls so far that it is rags before it lands: a thin hiss, and clumps that tear and flutter past."""
    size = n(12.0)
    out = 0.5 * level(shape(size, [(520, 0.7, 1.0), (6400, 0.6, 0.55)], r)) * sway(size, 0.3, [2, 5, 9], r)
    for at in np.sort(r.uniform(0, 1, 34)):
        long = n(r.uniform(0.16, 0.42))
        share = np.arange(long) / long
        rag = np.convolve(r.normal(0, 1, long), np.hanning(27) / 13.5, "same")
        put(out, at * size, r.uniform(0.6, 1.8) * rag * share ** 1.5 * (1 - share) ** 0.5 * (1 + 0.5 * np.sin(2 * np.pi * 19 * np.arange(long) / RATE)))
    return out


PLACES = {"place_headframe": headframe, "place_sinkhole": sinkhole, "place_vent": vent,
          "place_sky_island": sky_island, "place_spire": spire, "place_cable": cable,
          "place_sails": sails, "place_fire": fire, "place_pool": pool, "place_rising_air": rising_air,
          "place_isle_falls": isle_falls}


def finish(x):
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    spec *= 1 / (1 + (LOW_HZ / np.maximum(f, 1e-3)) ** 8)
    more = len(x) * OUT_RATE // RATE
    x = level(np.fft.irfft(spec, more)) * RMS
    return np.tanh(x / CEILING) * CEILING


def main(out):
    for seed, (name, make) in enumerate(PLACES.items()):
        x = finish(make(np.random.default_rng(900 + seed)))
        with wave.open(str(out / f"{name}.wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(OUT_RATE)
            w.writeframes((x * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main(Path(sys.argv[1]))
