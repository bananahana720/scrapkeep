"""A lobber draws its shot. usage: loading.py <folder>

One coil spring drawn tight: its turns scrape by quicker and a little higher, it only ever gets louder, and it is cut at
its peak, which is the throw. lob_draw is as long as Lobber.TELEGRAPH.
Every turn is a click of its own and no two are alike: a clean glide would be taken for the band's, and a rush of air for
what lands on a spot (leave_spot.py).
Its strength lies at 1.4 to 2.6 kHz, where the blows of a pack fight leave room. It has no low end: low is near."""
import os
import sys
import numpy as np
from dsp import RATE, band, noise, save, secs, soft

SECONDS = 1.3
CLIMB = 5       # semitones
TONE = 0.9      # share of ringing metal, the rest is scrape
FOLD = 14.0     # dB from the first moment to the peak


def lob_draw(rng):
    n = secs(SECONDS)
    p = np.arange(n) / n
    at = np.arange(0, SECONDS + 0.05, 0.02)
    uneven = np.interp(np.arange(n) / RATE, at, rng.standard_normal(len(at)))
    turns = np.cumsum((26 + 44 * p ** 1.4) * (1 + 0.1 * uneven)) / RATE
    turn = turns.astype(int)
    hz = 1300 * 2 ** (p * CLIMB / 12) * rng.uniform(0.94, 1.06, turn.max() + 1)[turn]
    metal = sum(g * np.sin(2 * np.pi * np.cumsum(hz * k) / RATE) for k, g in ((1, 1.0), (0.61, 0.6), (1.23, 0.6), (0.79, 0.5)))
    grit = noise(SECONDS, rng)
    scrape = band(grit, 900, 1700)
    scrape /= scrape.std()
    x = TONE * metal / metal.std() + (1 - TONE) * scrape
    x *= rng.uniform(0.75, 1.0, turn.max() + 1)[turn] * (0.06 + 0.94 * np.exp(-6 * (turns % 1.0))) * 10 ** (-FOLD * (1 - p) / 20)
    x = band(soft(x / np.max(np.abs(x)), 5.0), 500, 2500, 3)
    x *= 0.9 / np.max(np.abs(x))
    x[:32] *= np.linspace(0, 1, 32)
    x[-secs(0.004):] *= np.linspace(1, 0, secs(0.004))
    return x


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    save(f"{folder}/lob_draw.wav", lob_draw(np.random.default_rng([88, 2])))


if __name__ == "__main__":
    main()
