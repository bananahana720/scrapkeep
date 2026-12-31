#!/usr/bin/env python3
"""The ball's own voice while it rolls: its iron, its dent and the ground under it.

    python3 roll.py <core-loop>/assets/audio/roll

Every file is a loop without a join: noise is shaped over the whole circle, and what rings at the end
rings on at the start. Nothing is left below LOW_HZ, where the bass of the music lives, and little
between 1 and 5 kHz, where its tune and the warnings live. The dent knocks once a turn with a softer
knock behind it, swung two to one. It exists at two paces, so its pitch stays iron while its count
follows the wheel. src/presentation/roll_sound.gd says when each is heard.
"""
import sys
import wave
from pathlib import Path

import numpy as np

RATE = 24000
LOW_HZ = 95.0
RMS = 0.075
CEILING = 0.8
TURNS = {"dent_slow": 2.0, "dent_fast": 5.0}


def shape(n, bands, rng):
    """Noise round the circle. A band is (centre Hz, width in octaves, gain)."""
    f = np.fft.rfftfreq(n, 1 / RATE)
    lg = np.log2(np.maximum(f, 1.0))
    gain = sum(g * np.exp(-0.5 * ((lg - np.log2(c)) / w) ** 2) / np.sqrt(c * w) for c, w, g in bands)
    return np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * gain, n)


def grain(modes):
    """One knock: (Hz, seconds to fade, gain) for each thing that rings."""
    t = np.arange(int(0.35 * RATE)) / RATE
    return sum(g * np.sin(2 * np.pi * hz * t) * np.exp(-t / fade) for hz, fade, g in modes) * np.minimum(1, t / 0.0015)


def knocks(n, per_s, modes, rng, spread=0.25):
    """Knocks at random round the circle, each a little higher or lower, most of them small."""
    out = np.zeros(n)
    for _ in range(int(n / RATE * per_s)):
        by = 2 ** rng.normal(0, spread)
        g = grain([(hz * by, fade / by, gain) for hz, fade, gain in modes]) * rng.pareto(2.5) * rng.choice([-1, 1])
        at = rng.integers(n)
        out[np.arange(at, at + len(g)) % n] += g
    return out


def sway(n, deep, turns, rng):
    """Slow unevenness that closes with the circle."""
    a = np.arange(n) / n * 2 * np.pi
    return 1 + deep * sum(np.sin(a * k + rng.uniform(0, 7)) for k in turns) / len(turns)


def level(x):
    return x / (np.sqrt(np.mean(x ** 2)) + 1e-9)


def belly(rng):
    n = int(8.0 * RATE)
    x = shape(n, [(150, 0.20, 1.0), (235, 0.16, 0.9), (370, 0.14, 0.55), (520, 0.3, 0.2)], rng)
    return x * sway(n, 0.35, [16, 23, 37], rng)


def dent(per_s, rng):
    turns = 24
    n = int(turns / per_s * RATE)
    out = np.zeros(n)
    for k in range(turns):
        for at, gain in [(0.0, 1.0), (2 / 3, 0.42)]:
            by = 1 + rng.normal(0, 0.012)
            g = grain([(168 * by, 0.045, 1.0), (292 * by, 0.032, 0.7), (455 * by, 0.02, 0.35), (760 * by, 0.009, 0.15)])
            i = int((k + at) / per_s * RATE)
            out[np.arange(i, i + len(g)) % n] += g * gain * rng.uniform(0.85, 1.0)
    return out


def grounds():
    """Each ground is told apart by its texture first and its height second."""
    def n(s):
        return int(s * RATE)
    return {
        # A brush on a drum skin.
        "sand": lambda r: level(shape(n(7.1), [(430, 0.55, 1.0), (6800, 0.45, 0.3)], r)) * sway(n(7.1), 0.5, [9, 14, 25], r),
        # Bare rock: tight small ticks over a dry rumble.
        "slick": lambda r: level(shape(n(7.7), [(340, 0.35, 1.0)], r)) + 0.8 * level(knocks(n(7.7), 34, [(610, 0.012, 1.0), (6900, 0.004, 0.3)], r)),
        # Loose spoil: chatter.
        "tailings": lambda r: 0.45 * level(shape(n(7.3), [(520, 0.5, 1.0), (6200, 0.4, 0.4)], r)) + level(knocks(n(7.3), 85, [(480, 0.009, 1.0), (840, 0.006, 0.7), (6100, 0.003, 0.25)], r, 0.4)),
        # Hollow stone.
        "basalt": lambda r: 0.55 * level(shape(n(8.3), [(260, 0.3, 1.0)], r)) + level(knocks(n(8.3), 15, [(330, 0.035, 1.0), (815, 0.018, 0.55)], r)),
        # Embers: a low breath and dry crackle far above the tune.
        "cinder": lambda r: 0.7 * level(shape(n(7.9), [(300, 0.4, 1.0), (8200, 0.3, 0.45)], r)) + 0.6 * level(knocks(n(7.9), 26, [(7400, 0.003, 1.0), (720, 0.006, 0.6)], r, 0.35)),
        # Breath.
        "cloud": lambda r: level(shape(n(8.9), [(380, 0.6, 1.0), (7600, 0.5, 0.12)], r)) * sway(n(8.9), 0.7, [3, 5, 8], r),
        # Slosh: the level swells and drops, with drops above.
        "water": lambda r: level(shape(n(8.1), [(460, 0.45, 1.0), (6900, 0.45, 0.45)], r)) * sway(n(8.1), 0.95, [13, 19, 31], r) + 0.4 * level(knocks(n(8.1), 22, [(720, 0.02, 1.0)], r, 0.35)),
        # Poured and smooth: a dull even hum with a grain in it now and then.
        "concrete": lambda r: level(shape(n(8.7), [(290, 0.3, 1.0), (560, 0.35, 0.4)], r)) + 0.35 * level(knocks(n(8.7), 9, [(420, 0.012, 1.0), (690, 0.008, 0.5)], r)),
        # Plate: a few notes that no scale owns.
        "metal": lambda r: 0.5 * level(shape(n(7.5), [(318, 0.04, 1.0), (512, 0.03, 0.8), (787, 0.03, 0.5)], r)) + 0.6 * level(knocks(n(7.5), 20, [(318, 0.07, 1.0), (512, 0.05, 0.7), (787, 0.03, 0.5)], r, 0.03)),
    }


def finish(x):
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    spec *= 1 / (1 + (LOW_HZ / np.maximum(f, 1e-3)) ** 8)
    x = level(np.fft.irfft(spec, len(x))) * RMS
    return np.clip(np.tanh(x / CEILING) * CEILING, -1, 1)


def main(out):
    out.mkdir(parents=True, exist_ok=True)
    recipes = {"belly": belly, **{k: (lambda r, p=p: dent(p, r)) for k, p in TURNS.items()}, **grounds()}
    for seed, (name, make) in enumerate(recipes.items()):
        x = finish(make(np.random.default_rng(700 + seed)))
        with wave.open(str(out / f"roll_{name}.wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes((x * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main(Path(sys.argv[1]))
