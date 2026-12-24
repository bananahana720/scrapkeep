"""A blow the ball takes, as it is heard from inside the shell. usage: hurt.py <file.wav>

Our own ramming is a body falling onto something: low, wide, with a tail. This is the other way round:
the crack first and close, then the hollow shell answers and something in it rattles. Its weight lies
between 200 Hz and 3 kHz, where the ear can tell a side and a small speaker still plays it."""
import sys
import numpy as np
from dsp import band, decay, finish, lay, modes, noise, save, secs, soft

# The hull rung from inside, hz and seconds to -60 dB. Damped at once: it is full of machinery.
HULL = [(214, 0.17, 1.3), (347, 0.15, 0.9), (618, 0.14, 1.0), (941, 0.11, 0.8), (1483, 0.08, 0.5), (2210, 0.05, 0.3)]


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


def main():
    save(sys.argv[1], finish(hurt(np.random.default_rng([31, 4, 0])), 0.9, 4))


if __name__ == "__main__":
    main()
