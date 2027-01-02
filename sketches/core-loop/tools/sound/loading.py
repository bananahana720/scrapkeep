"""A lobber draws its shot. usage: loading.py <folder>

One coil spring drawn tight: a hook catches it with a bite, then its turns scrape by quicker and a little higher, it only
ever gets louder, and it is cut at its peak, which is the throw. The bite is what is heard over a band; the draw says when. lob_draw is as long as Lobber.TELEGRAPH.
More scrape than tone, and no two turns alike: a clean glide would be taken for the band's.
Its strength lies at 1.1 to 2.7 kHz, where the blows of a pack fight leave room. It has no low end: low is near."""
import os
import sys
import numpy as np
from dsp import RATE, band, noise, save, secs, soft

SECONDS = 1.3
CLIMB = 5       # semitones
TONE = 0.35     # share of ringing metal, the rest is scrape
FOLD = 6.0      # dB from the first moment to the peak
CATCH = 0.95     # how loud the hook's bite is, against the peak of the draw
CATCH_S = 0.08
DRAWN = 0.6     # share of the draw after which it is at its full level: a peak in the last moment alone would cost the rest


def lob_draw(rng):
    n = secs(SECONDS)
    p = np.arange(n) / n
    at = np.arange(0, SECONDS + 0.05, 0.02)
    uneven = np.interp(np.arange(n) / RATE, at, rng.standard_normal(len(at)))
    turns = np.cumsum((26 + 44 * p ** 1.4) * (1 + 0.1 * uneven)) / RATE
    turn = turns.astype(int)
    hz = 1300 * 2 ** (p * CLIMB / 12) * rng.uniform(0.94, 1.06, turn.max() + 1)[turn]
    metal = sum(g * np.sin(2 * np.pi * np.cumsum(hz * k) / RATE) for k, g in ((1, 1.0), (0.83, 0.6), (1.23, 0.6), (1.51, 0.5)))
    grit = noise(SECONDS, rng)
    low, high = band(grit, 1100, 2100), band(grit, 1300, 2700)
    scrape = low / low.std() * (1 - p) + high / high.std() * p
    x = TONE * metal / metal.std() + (1 - TONE) * scrape
    x *= rng.uniform(0.75, 1.0, turn.max() + 1)[turn] * (0.3 + 0.7 * np.exp(-4 * (turns % 1.0))) * 10 ** (-FOLD * np.maximum(0, 1 - p / DRAWN) / 20)
    x = band(soft(x / np.max(np.abs(x)), 5.0), 900, 2900, 3)
    x /= np.max(np.abs(x))
    bite = band(noise(CATCH_S, rng), 1150, 2500) * np.exp(-np.arange(secs(CATCH_S)) / RATE / 0.05)
    x[:len(bite)] += CATCH * soft(bite / np.max(np.abs(bite)), 2.0)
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
