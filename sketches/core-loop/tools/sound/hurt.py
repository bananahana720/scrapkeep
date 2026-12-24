"""A blow the ball takes, as it is heard from inside the shell. usage: hurt.py <folder>

hurt: costs a lot. hurt_little: costs a little, the same iron without its weight, twice, so that it is never taken for
nothing. blow_slid: costs nothing, one soft touch. All three are dull: a bright crack means that something gave way.

Our own ramming is a body falling onto something: low, wide, with a tail. This is the other way round:
the crack first and close, then the hollow shell answers and something in it rattles. Its weight lies
between 200 Hz and 3 kHz, where the ear can tell a side and a small speaker still plays it."""
import os
import sys
import numpy as np
from dsp import band, decay, finish, glide, lay, modes, noise, save, secs, soft

# The hull rung from inside, hz and seconds to -60 dB. Damped at once: it is full of machinery.
HULL = [(214, 0.17, 1.3), (347, 0.15, 0.9), (618, 0.14, 1.0), (941, 0.11, 0.8), (1483, 0.08, 0.5), (2210, 0.05, 0.3)]

# Sheet iron: uneven steps, and its upper tones ring as long as its lower ones. In wood they die first.
IRON = [(233, 0.09, 0.9), (419, 0.11, 1.3), (612, 0.14, 1.1), (937, 0.14, 0.5), (1423, 0.12, 0.2), (1810, 0.1, 0.1)]
# What goes on ringing around you. Far above the push of the ball's own hard hit, at 46 to 58 Hz.
SHELL = [(132, 1.0, 1.0), (207, 0.8, 1.0), (318, 0.45, 0.6)]
SECOND_KNOCK_S = 0.115


def crack(rng, s, low, high):
    return band(noise(s, rng), low, high) * decay(s, s * 0.7, 0.0004)


def hurt(rng):
    out = np.zeros(secs(0.42))
    lay(out, crack(rng, 0.018, 1200, 5200), 0, 1.4)
    lay(out, crack(rng, 0.05, 600, 2600), 0.002, 0.8)
    lay(out, modes(0.3, [(hz * rng.uniform(0.98, 1.02), t60, gain) for hz, t60, gain in HULL], rng, 0.0008, 0.06), 0.003, 0.6)
    # It is pushed back against the frame it hangs in.
    lay(out, crack(rng, 0.03, 700, 3200), 0.046, 0.6)
    lay(out, modes(0.2, [(hz * 1.09, t60 * 0.8, gain) for hz, t60, gain in HULL], rng, 0.0008), 0.047, 0.28)
    at = 0.085
    for k in range(4):
        lay(out, modes(0.05, [(rng.uniform(1300, 2300), 0.035, 1), (rng.uniform(2900, 3900), 0.015, 0.35)], rng, 0.0003), at, 0.11 * 0.72 ** k)
        at += rng.uniform(0.028, 0.052)
    return soft(out / np.max(np.abs(out)), 2.4)


def a_lot(rng):
    out = np.zeros(secs(0.7))
    lay(out, hurt(np.random.default_rng([31, 4, 0])), 0, 1.0)
    lay(out, np.sin(glide(0.6, 125, 88, 0.08) + 0.4) * decay(0.6, 1.05, 0.002), 0, 0.8)
    lay(out, modes(0.6, SHELL, rng, 0.0016, 0.05), 0, 0.45)
    return soft(out, 1.6)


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
    save(f"{folder}/hurt.wav", finish(a_lot(np.random.default_rng([31, 5, 2])), 0.9, 4, 0.08))


if __name__ == "__main__":
    main()
