"""A machine the player has not seen is close and about to come. usage: machine_call.py <folder>

Two heavy groans of loaded metal, the second lower, each falling: something big turns towards you. It falls and is rough
because the game's rewards rise and are clean, and a call of two rising tones was taken for one.

machine_call_under is the same call for when the warning of an attack sounds with it. Warnings fill 0.9 to 1.6 kHz, so it
keeps only what lies beside them: the heart of the groan, and a scrape above 5.5 kHz with the same two pushes."""
import os
import sys
import numpy as np
from dsp import RATE, band, noise, save, secs

PUSH_S = 0.24
GAP_S = 0.05
SECOND = 0.86       # how much lower the second push is
PEAK = 0.9
SCRAPE_DB = -4.0    # against the heart of the call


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


def machine_call_under(call, rng):
    heart = band(call, 380, 760, order=4)
    loudness = np.sqrt(np.convolve(call ** 2, np.ones(secs(0.01)) / secs(0.01), "same"))
    rattle = 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * np.cumsum(np.linspace(60, 38, len(call))) / RATE))
    scrape = band(rng.standard_normal(len(call)) * loudness * rattle, 5500, 10000, order=4)
    scrape *= np.sqrt(np.mean(heart ** 2) / np.mean(scrape ** 2)) * 10 ** (SCRAPE_DB / 20)
    x = (heart + scrape) * np.minimum(1, np.arange(len(call))[::-1] / secs(0.01))
    return x * PEAK / np.max(np.abs(x))


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    call = machine_call(np.random.default_rng([88, 21]))
    save(f"{folder}/machine_call.wav", call)
    save(f"{folder}/machine_call_under.wav", machine_call_under(call, np.random.default_rng([88, 22])))


if __name__ == "__main__":
    main()
