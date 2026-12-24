"""Something will land on this spot. usage: leave_spot.py <folder>

A heavy weight swung round on a rope, each pass quicker and nearer, until the last one is the hit. It is air and iron: its
strength lies at 1 to 3 kHz, where the band leaves room for a warning, and it has no low end, for low is the hit itself.
No tone in it is held, so nobody takes it for the band's, and nothing in it cracks: a bright crack says it gave way.
Its passes hang on the time left. The game starts it as late as the hit is near, and the row leave_spot in
MixRows.COUNTDOWNS gives it its growth."""
import os
import sys
import numpy as np
from scipy import signal
from dsp import RATE, band, noise, save, secs

SECONDS = 2.1       # longer than any flight in the game
LEFT_S = [0, 0.35, 0.75, 1.2, 2.1]
TURNS = [12.0, 8.6, 5.2, 3.3, 2.1]   # a second, by the time left
NEAR_S = 1.0        # from here on it is heard to come near
FAR = 0.22          # what is heard of it at the far side of a turn
IRON = ((1130, 5), (1610, 5), (2270, 6), (2890, 6))     # Hz, and how narrow
TOP_HZ = 4200       # a crack lives above it


def grain(rng, low, high):
    x = band(noise(SECONDS, rng), low, high, 2)
    return x / x.std()


def iron(rng, n):
    out = np.zeros(n)
    for hz, narrow in IRON:
        b, a = signal.iirpeak(hz, narrow, fs=RATE)
        part = signal.lfilter(b, a, rng.standard_normal(n))
        out = out + part / part.std()
    return out / 2


def leave_spot(rng):
    n = secs(SECONDS)
    left = SECONDS - np.arange(n) / RATE
    turn = np.cumsum(np.interp(left, LEFT_S, TURNS)[::-1])[::-1] / RATE     # nearest at every whole turn
    near = 0.5 + 0.5 * np.cos(2 * np.pi * turn)
    coming = np.sin(2 * np.pi * turn)
    close = np.interp(left, [0, NEAR_S], [1, 0]) ** 1.5
    low, mid, high = grain(rng, 250, 600), grain(rng, 900, 1800), grain(rng, 1700, 3100)
    # A pass comes lower and leaves higher, and the nearer the hit the more it opens up.
    air = mid * (0.95 - 0.3 * close - 0.3 * coming) + high * (0.45 + 0.55 * close + 0.3 * coming)
    x = air * (FAR + near ** 1.8) + iron(rng, n) * (0.25 + 0.45 * close) * near ** 3 + 0.35 * low * (0.3 + near ** 1.6)
    loudest = np.sqrt(np.convolve(x * x, np.ones(secs(0.05)) / secs(0.05), "same").max())
    x = np.tanh(x / loudest / 1.6)
    x = signal.sosfilt(signal.butter(4, TOP_HZ, "low", fs=RATE, output="sos"), x)
    x *= 0.9 / np.max(np.abs(x))
    x[:32] *= np.linspace(0, 1, 32)
    x[-secs(0.004):] *= np.linspace(1, 0, secs(0.004)) ** 2
    return x


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    save(f"{folder}/leave_spot.wav", leave_spot(np.random.default_rng([88, 9])))


if __name__ == "__main__":
    main()
