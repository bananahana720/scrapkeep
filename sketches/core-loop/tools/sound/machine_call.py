"""A machine the player has not seen is close and about to come. usage: machine_call.py <folder>

Two heavy groans of loaded metal, the second lower, each falling: something big turns towards you. It falls and is rough
because the game's rewards rise and are clean, and a call of two rising tones was taken for one."""
import os
import sys
import numpy as np
from dsp import RATE, band, noise, save, secs

PUSH_S = 0.24
GAP_S = 0.05
SECOND = 0.86       # how much lower the second push is
PEAK = 0.9


def bent(high, low, n):
    """The phase of a tone that falls from high to low over n samples."""
    return 2 * np.pi * np.cumsum(high * (low / high) ** (np.arange(n) / n)) / RATE


def push(pitch, rng):
    n = secs(PUSH_S)
    t = np.arange(n) / RATE
    fades = np.minimum(1, t / 0.02) * np.exp(-4 * t) * np.minimum(1, np.arange(n)[::-1] / secs(0.012))
    body = bent(420 * pitch, 235 * pitch, n)
    load = bent(97 * pitch, 61 * pitch, n)
    metal = np.sin(body + 3.2 * np.sin(load)) + 0.5 * np.sin(2.76 * body + 2.1 * np.sin(load))
    return fades * (np.tanh(1.4 * metal) + 0.35 * band(noise(PUSH_S, rng), 900, 3200))


def machine_call(rng):
    x = np.concatenate([push(1.0, rng), np.zeros(secs(GAP_S)), push(SECOND, rng)])
    return x * PEAK / np.max(np.abs(x))


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    save(f"{folder}/machine_call.wav", machine_call(np.random.default_rng([88, 21])))


if __name__ == "__main__":
    main()
