"""A blow the ball takes, as it is heard from inside the shell. usage: hurt.py <folder>

hurt: costs a lot. hurt_little: costs a little, the same iron without its weight, twice, so that it is never taken for
nothing. blow_slid: costs nothing, one soft touch. All three are dull: a bright crack means that something gave way.

Our own ramming is a body falling onto something, with a tail. A lot is heavy too, but then the ball itself suffers:
its iron groans, strained and sagging, and is choked off. A little and nothing have no weight at all."""
import os
import sys
import numpy as np
from dsp import RATE, band, decay, finish, glide, lay, modes, noise, save, secs, soft, t_of

# Sheet iron: uneven steps, and its upper tones ring as long as its lower ones. In wood they die first.
IRON = [(233, 0.09, 0.9), (419, 0.11, 1.3), (612, 0.14, 1.1), (937, 0.14, 0.5), (1423, 0.12, 0.2), (1810, 0.1, 0.1)]
SECOND_KNOCK_S = 0.115
# The frame under strain: hz, how sharp the tone is, gain. A fight leaves most room at 300 to 700 Hz, so it groans there.
GROAN = [(390, 4, 1.0), (480, 5, 1.0), (600, 6, 0.9), (797, 8, 0.2)]


def crack(rng, s, low, high):
    return band(noise(s, rng), low, high) * decay(s, s * 0.7, 0.0004)


def uneven(s, hz, rng, low, high):
    """A control that wanders between `low` and `high`, no faster than `hz`."""
    x = band(np.pad(noise(s, rng), (RATE // 4, 0)), hi=hz)[RATE // 4:]
    return low + (high - low) * (x - x.min()) / (x.max() - x.min())


def unit(x):
    return x / np.max(np.abs(x))


def choke(x, at, over):
    """Silent from `at` on, over the last `over` seconds before it."""
    end, n = secs(at), secs(over)
    x = x.copy()
    x[end - n:end] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(n) / n)
    x[end:] = 0
    return x


def weight(rng):
    out = np.zeros(secs(0.42))
    lay(out, np.sin(glide(0.42, 165, 64, 0.045) + 0.5) * decay(0.42, 0.85, 0.0015), 0)
    lay(out, unit(modes(0.42, [(92, 0.7, 1.0), (137, 0.55, 0.9), (188, 0.4, 0.7)], rng, 0.001, 0.05)), 0, 0.6)
    lay(out, unit(band(noise(0.07, rng), 70, 420)) * decay(0.07, 0.07, 0.0006), 0, 0.6)
    lay(out, unit(band(noise(0.03, rng), 400, 1700)) * decay(0.03, 0.03, 0.0004), 0, 0.45)
    return soft(unit(out), 2.2)


def groan(rng):
    """Iron that sticks and slips, 74 to 92 times a second and then ever slower, through the shell's own tones, which
    sag with the strain."""
    s = 0.42
    t = t_of(s)
    slips = np.cumsum(np.interp(t, [0, 0.09, s], [74, 92, 41]) * uneven(s, 28, rng, 0.86, 1.14)) / RATE
    at = np.flatnonzero(np.diff(np.floor(slips)) > 0)
    push = np.zeros(len(t))
    push[at] = rng.uniform(0.55, 1.0, len(at))
    push = np.convolve(push, np.hanning(60))[:len(t)]
    sag = np.interp(t, [0, 0.09, s], [0.95, 1.06, 0.72])
    out = np.zeros(len(t))
    for hz, q, gain in GROAN:
        out += gain * unit(sagging(push, hz, q, sag))
    out = unit(out + 0.25 * unit(band(noise(s, rng), 300, 900)) * uneven(s, 40, rng, 0.0, 1.0))
    return unit(band(soft(out, 2.2), 230, 1000)) * np.interp(t, [0, 0.03, 0.07, 0.13, 0.2, s], [0, 0.6, 1, 1, 0.55, 0.35])


def sagging(push, hz, q, sag):
    """One tone of the iron, driven by `push`, its pitch times `sag`."""
    turn = 2 * np.pi * hz * sag / RATE
    keep = np.exp(-np.pi * hz / q / RATE)
    out = np.zeros(len(push))
    last = before = 0.0
    for i in range(len(push)):
        out[i] = push[i] + 2 * keep * np.cos(turn[i]) * last - keep * keep * before
        before, last = last, out[i]
    return out


def a_lot(rng):
    out = np.zeros(secs(0.5))
    lay(out, groan(rng), 0.012, 2.1)
    lay(out, weight(rng), 0, 0.4)
    return band(choke(soft(out, 1.5), 0.445, 0.012), 45, 2100, 3)


def knock(rng, height=1.0):
    out = np.zeros(secs(0.2))
    lay(out, crack(rng, 0.018, 600, 1700), 0, 0.7)
    lay(out, crack(rng, 0.045, 350, 1200), 0.002, 0.8)
    lay(out, modes(0.16, [(hz * height, t60, gain) for hz, t60, gain in IRON], rng, 0.0008, 0.05), 0.002, 0.7)
    return out


def a_little(rng):
    out = np.zeros(secs(0.4))
    lay(out, knock(rng), 0, 1.0)
    lay(out, knock(rng, 0.94), SECOND_KNOCK_S, 0.6)
    return soft(band(out / np.max(np.abs(out)), lo=200), 1.6)


def nothing(rng):
    out = np.zeros(secs(0.12))
    lay(out, modes(0.12, [(176, 0.075, 1.0), (262, 0.055, 0.6)], rng, 0.006), 0, 1.0)
    lay(out, band(noise(0.03, rng), 120, 380) * decay(0.03, 0.05, 0.005), 0, 0.5)
    return band(out, hi=420)


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    save(f"{folder}/blow_slid.wav", finish(nothing(np.random.default_rng([31, 5, 0])), 0.9, 60))
    save(f"{folder}/hurt_little.wav", finish(a_little(np.random.default_rng([31, 5, 1])), 0.9, 4))
    save(f"{folder}/hurt.wav", finish(a_lot(np.random.default_rng([31, 8, 1])), 0.9, 4, 0.006))


if __name__ == "__main__":
    main()
