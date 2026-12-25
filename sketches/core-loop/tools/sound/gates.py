"""A reward gate unlocks, and the Dam Warden's winch comes down. usage: gates.py <folder>

gate_bar_clear: the lock bar slides out of its arch and the gate stands free. No knock at the start, open and bright at its end.
winch_down: heavy iron meets the ground. Dull and low, nothing rings on."""
import os
import sys
import numpy as np
from dsp import band, decay, finish, glide, lay, modes, noise, save, secs, soft, t_of


def slide(rng, s):
    """Iron drawn through iron: a rub that climbs as the bar runs out, with the teeth of its edge in it."""
    share = t_of(s) / s
    raw = noise(s, rng)
    low, high = band(raw, 420, 1100), band(raw, 1300, 3200)
    rub = low / np.max(np.abs(low)) * (1 - share) + high / np.max(np.abs(high)) * share
    teeth = 0.72 + 0.28 * np.sin(2 * np.pi * np.cumsum(38 + 40 * share) / 44100)
    return rub * teeth * np.sin(0.5 * np.pi * np.minimum(1, share / 0.35)) ** 2 * np.minimum(1, (1 - share) / 0.12)


def gate_bar_clear(rng):
    out = np.zeros(secs(0.95))
    lay(out, slide(rng, 0.3), 0, 0.6)
    lay(out, modes(0.68, [(642, 0.42, 0.55), (1093, 0.6, 0.9), (1731, 0.55, 0.7), (2618, 0.4, 0.4), (3790, 0.25, 0.18)], rng, 0.012), 0.27, 0.5)
    return soft(out / np.max(np.abs(out)), 1.2)


def winch_down(rng):
    out = np.zeros(secs(1.0))
    lay(out, np.sin(glide(0.8, 92, 41, 0.06) + 0.5) * decay(0.8, 0.6, 0.003), 0, 1.0)
    lay(out, modes(0.4, [(127, 0.3, 1.0), (203, 0.22, 0.8), (318, 0.15, 0.5), (497, 0.09, 0.25)], rng, 0.003), 0, 0.75)
    dirt = band(noise(0.35, rng), 90, 520) * decay(0.35, 0.3, 0.003)
    lay(out, dirt / np.max(np.abs(dirt)), 0, 0.5)
    lay(out, modes(0.25, [(118, 0.18, 1.0), (187, 0.13, 0.7), (296, 0.08, 0.4)], rng, 0.004), 0.17, 0.3)
    return soft(out / np.max(np.abs(out)), 1.6)


SOUNDS = [gate_bar_clear, winch_down]


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    for seed, make in enumerate(SOUNDS):
        save(f"{folder}/{make.__name__}.wav", finish(make(np.random.default_rng([67, seed + 2])), 0.9, 6, 0.03))


if __name__ == "__main__":
    main()
