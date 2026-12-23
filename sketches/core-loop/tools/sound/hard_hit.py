"""Hard hits, 20 m/s and more. usage: hard_hit.py <folder>

given: the ball goes into something and it gives way. A bright crack, a body under it, and sheet iron that crumples.
held: the same body against something that does not give: no crack, nothing bright.
taken: a blow the ball takes, heard from inside its shell: dull, close, short, nothing above 700 Hz.

The body carries tones at 100 to 400 Hz over its deep push, so that a small speaker still plays the weight."""
import os
import sys
import numpy as np
from dsp import RATE, band, decay, finish, glide, lay, modes, noise, save, secs, soft

# (start of the push in Hz, how dark the crack is in Hz, height of the crumpling iron)
GIVEN = [(118, 1700, 1.0), (122, 1400, 0.92), (128, 2100, 1.1)]
IRON = [(171, 0.32, 1.0), (263, 0.28, 1.0), (389, 0.22, 0.9), (562, 0.16, 0.6), (847, 0.11, 0.45)]
SHELL = [(132, 0.28, 1.0), (207, 0.24, 1.1), (318, 0.18, 0.8), (451, 0.1, 0.3)]


def unit(x):
    return x / np.max(np.abs(x))


def body(rng, start_hz, height, s=0.42):
    out = np.zeros(secs(s))
    lay(out, unit(soft(np.sin(glide(s, start_hz, 46, 0.05) + 0.5) * decay(s, 0.5, 0.0012), 2.2)), 0, 1.0)
    lay(out, unit(modes(0.3, [(hz * height * rng.uniform(0.98, 1.02), t60, gain) for hz, t60, gain in IRON], rng, 0.001, 0.05)), 0.001, 1.15)
    return out


def given(rng, start_hz, crack_hz, height):
    out = body(rng, start_hz, height)
    lay(out, unit(band(noise(0.05, rng), crack_hz, 9000) * decay(0.05, 0.06, 0.0002)), 0, 1.3)
    # It folds: a few smaller cracks, never evenly spaced.
    at = 0.022
    for k in range(5):
        lay(out, unit(band(noise(0.03, rng), crack_hz * 0.8, 6000) * decay(0.03, 0.028, 0.0003)), at, 0.7 * 0.8 ** k)
        at += rng.uniform(0.014, 0.034)
    return soft(out, 1.8)


def held(rng):
    return soft(band(body(rng, 118, 0.8), hi=520), 1.6)


def taken(rng, height):
    out = np.zeros(secs(0.3))
    lay(out, unit(soft(np.sin(glide(0.3, 92, 58, 0.03) + 0.4) * decay(0.3, 0.3, 0.0015), 1.8)), 0, 0.7)
    lay(out, unit(modes(0.26, [(hz * height, t60, gain) for hz, t60, gain in SHELL], rng, 0.0016, 0.08)), 0, 1.2)
    return soft(band(out, hi=700), 2.0)


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    for i, take in enumerate(GIVEN):
        save(f"{folder}/hard_hit_{i + 1}.wav", finish(given(np.random.default_rng([72, i]), *take), 0.9, 4, 0.08))
    save(f"{folder}/hard_hit_held.wav", finish(held(np.random.default_rng([73, 0])), 0.9, 8, 0.08))
    for i, height in enumerate((1.0, 0.91)):
        save(f"{folder}/blow_taken_{i + 1}.wav", finish(taken(np.random.default_rng([74, i]), height), 0.9, 8, 0.06))


if __name__ == "__main__":
    main()
