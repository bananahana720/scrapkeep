#!/usr/bin/env python3
"""The double beat from below, and what it shakes in each world.

    python3 deep_beat.py <core-loop>/assets/audio/beat

One long blow, one short, always GAP_S apart: two beats of the roaming band at 172 and three
eighths of the fight's 129, so it stays on the grid under both and is always the same figure.
Neither blow holds a pitch the band could clash with: every tone in it falls while it sounds.
The overtone between 120 and 300 Hz is what a laptop speaker has left of it. The blows are the
same everywhere; only what they shake belongs to a world.
"""
import os
import sys
import numpy as np
from dsp import RATE, band, bounces, decay, finish, glide, lay, modes, noise, save, secs, soft, t_of

GAP_S = 4 * 60.0 / 172.0 / 2.0


def blow(length, f0, f1, fade, rumble, seed):
    """A falling tone, its overtone, a dull slap and ground that rolls on. `fade` is per second."""
    rng = np.random.default_rng(seed)
    out = np.zeros(secs(length))
    for s, a, b, d, gain in [(length, f0, f1, fade, 1.0), (length * 0.8, f0 * 3.2, f1 * 3.8, fade * 1.3, 0.9)]:
        t = t_of(s)
        lay(out, np.sin(2 * np.pi * np.cumsum(a * (b / a) ** (t / s)) / RATE) * np.minimum(1, t * 600) * np.exp(-t * d), 0, gain)
    lay(out, sweep(0.12, 760, 220, 30, 0.002, rng), 0, 0.7)
    lay(out, sweep(length, 420, 190, fade * 1.1, 0.03, rng), 0.03, 2.0 * rumble)
    out = np.tanh(out * 1.4)
    return out / np.max(np.abs(out))


def sweep(s, f0, f1, fade, attack, rng):
    """Noise through a resonant band that slides from f0 to f1."""
    t = t_of(s)
    g = 2 * np.sin(np.pi * f0 * (f1 / f0) ** (t / s) / RATE)
    x = rng.uniform(-1, 1, len(t))
    low = ring = 0.0
    out = np.empty(len(t))
    for i in range(len(t)):
        low += g[i] * ring
        ring += g[i] * (x[i] - low - 0.9 * ring)
        out[i] = ring
    return out * np.minimum(1, t / attack) * np.exp(-np.maximum(0, t - attack) * fade)


def double_beat():
    out = np.zeros(secs(GAP_S + 0.7))
    lay(out, blow(1.5, 74, 36, 3.0, 0.9, 1), 0, 1.0)
    lay(out, blow(0.7, 88, 46, 7.5, 0.55, 2), GAP_S, 0.8)
    return finish(out, 0.9, 16)


TIN = [(930, 0.10, 0.5), (1490, 0.13, 0.7), (2380, 0.12, 1.0), (3170, 0.10, 0.9), (4460, 0.08, 0.8), (6230, 0.05, 0.6), (8100, 0.04, 0.35)]
HAT = [(410, 0.06, 1.0), (760, 0.05, 0.7), (1310, 0.035, 0.4), (2700, 0.02, 0.2)]
LINK = [(2900, 0.05, 0.7), (4350, 0.06, 1.0), (6100, 0.05, 0.8), (8700, 0.03, 0.5)]
LAMP = [(1230, 0.22, 0.5), (3340, 0.16, 0.6), (5150, 0.10, 0.5)]
POT = [(620, 0.05, 1.0), (1420, 0.045, 0.8), (2260, 0.035, 0.6), (3900, 0.02, 0.3)]


def struck(rows, rng, spread=0.07, s=0.3):
    size = rng.uniform(1 - spread, 1 + spread)
    return modes(s, [(hz * size * rng.uniform(0.985, 1.015), t60, g * rng.uniform(0.6, 1.2)) for hz, t60, g in rows], rng, 0.0005)


def hopping(out, rows, rng, at, first, count, gain, ratio=0.62):
    for when, force in bounces(first, ratio, count, rng):
        lay(out, struck(rows, rng), at + when, gain * force)


def falling(s, rng, grains, lo, hi, start, length):
    """Dust, grit, salt: many tiny landings that begin together and thin out."""
    out = np.zeros(secs(s))
    for _ in range(grains):
        at = start + length * rng.beta(1.3, 3.2)
        n = rng.uniform(0.002, 0.007)
        lay(out, band(noise(0.02, rng), lo * rng.uniform(0.8, 1.2), hi) * decay(0.02, n * 3, 0.0004), at, rng.uniform(0.15, 1.0) ** 2)
    return out / np.max(np.abs(out))


def shaken(world, second):
    """What stands about answers a moment after the blow. The second blow throws it higher."""
    rng = np.random.default_rng(1000 + 10 * world + second)
    s = 2.4
    out = np.zeros(secs(s))
    high = 1.0 if second else 0.62
    if world == 1:
        for i in range(4 if second else 3):
            hopping(out, TIN, rng, rng.uniform(0.0, 0.05), 0.30 * high * rng.uniform(0.8, 1.1), 6, 0.55 * rng.uniform(0.5, 1.0))
        for i in range(2):
            hopping(out, HAT, rng, rng.uniform(0.02, 0.08), 0.26 * high, 4, 0.5)
        lay(out, falling(s, rng, 260 if second else 130, 1800, 7000, 0.10, 1.7), 0, 0.22)
    elif world == 2:
        for i in range(3):
            hopping(out, LAMP, rng, rng.uniform(0.0, 0.10), 0.34 * high, 4, 0.40, 0.8)
        for i in range(30 if second else 18):
            lay(out, struck(LINK, rng, 0.2, 0.12), 0.02 + 0.9 * high * rng.beta(1.2, 2.6), 0.42 * rng.uniform(0.3, 1.0))
        lay(out, falling(s, rng, 420 if second else 200, 900, 5200, 0.08, 1.9), 0, 0.34)
    elif world == 3:
        cloth = band(noise(0.25, rng), 700, 6500) * decay(0.25, 0.09, 0.0015)
        lay(out, cloth / np.max(np.abs(cloth)), 0.03, 0.9 * high)
        for i in range(3):
            flap = band(noise(0.2, rng), 260, 2400) * decay(0.2, 0.12, 0.012)
            lay(out, flap / np.max(np.abs(flap)), 0.16 + 0.13 * i + rng.uniform(0, 0.03), 0.35 * high * 0.7 ** i)
        for i in range(60 if second else 28):
            drop = np.sin(glide(0.03, rng.uniform(2600, 5200), rng.uniform(3600, 6800), 0.006)) * decay(0.03, 0.022, 0.0005)
            lay(out, drop, 0.42 + 0.9 * rng.beta(1.5, 2.5), 0.12 * rng.uniform(0.3, 1.0))
    else:
        for i in range(9 if second else 5):
            hopping(out, POT, rng, rng.uniform(0.0, 0.07), 0.13 * high * rng.uniform(0.7, 1.2), 5, 0.5 * rng.uniform(0.4, 1.0), 0.72)
        lay(out, falling(s, rng, 700 if second else 320, 3000, 11000, 0.12, 1.5), 0, 0.30)
    return finish(out, 0.9 if second else 0.6, 8)


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    save(f"{folder}/deep_beat.wav", double_beat())
    for world in range(1, 5):
        save(f"{folder}/beat_shake_w{world}_1.wav", shaken(world, 0))
        save(f"{folder}/beat_shake_w{world}_2.wav", shaken(world, 1))


if __name__ == "__main__":
    main()
