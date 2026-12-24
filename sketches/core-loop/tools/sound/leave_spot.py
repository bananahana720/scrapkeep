"""Something will land on this spot. usage: leave_spot.py <folder>

A heavy weight swung round on a rope, each pass quicker and nearer, until the last one is the hit. The first turns are
slow and low, so nobody takes it for the lobber drawing its spring (loading.py). A pass is felt at 150 to 600 Hz, and one
small bright contact a turn carries it on small speakers.
Its passes hang on the time left. The game starts it as late as the hit is near, and the row leave_spot in
MixRows.COUNTDOWNS gives it its growth."""
import os
import sys
import numpy as np
from dsp import RATE, band, noise, save, secs

SECONDS = 2.1       # longer than any flight in the game
LEFT_S = [0, 0.35, 0.75, 1.2, 2.1]
TURNS = [12.0, 8.6, 5.2, 3.3, 2.1]   # a second, by the time left
NEAR_S = 1.0        # from here on it is heard to come near
FAR = 0.25          # what is heard of it at the far side of a turn
CONTACT = ((1.0, 1650, 0.010), (0.7, 2310, 0.008), (1.3, 3350, 0.006))   # level, Hz, seconds to fade


def grain(rng, low, high):
    x = band(noise(SECONDS, rng), low, high, 2)
    return x / x.std()


def contact(n, bend):
    t = np.arange(n) / RATE
    ring = sum(level * np.sin(2 * np.pi * hz * bend * t) * np.exp(-t / fade) for level, hz, fade in CONTACT)
    return ring * np.minimum(t / 0.0008, 1)


def leave_spot(rng):
    n = secs(SECONDS)
    left = SECONDS - np.arange(n) / RATE
    turn = np.cumsum(np.interp(left, LEFT_S, TURNS)[::-1])[::-1] / RATE     # nearest at every whole turn
    near = 0.5 + 0.5 * np.cos(2 * np.pi * turn)
    coming = np.sin(2 * np.pi * turn)
    close = np.interp(left, [0, NEAR_S], [1, 0]) ** 1.5
    # A pass comes lower and leaves higher, and the nearer the hit the more it opens up.
    body = grain(rng, 150, 300) * (0.95 - 0.35 * close - 0.25 * coming) + grain(rng, 260, 600) * (0.45 + 0.65 * close + 0.25 * coming)
    x = body * (FAR + near ** 1.6) + (0.06 + 0.24 * close) * grain(rng, 700, 1700) * near ** 3
    for k in range(int(turn[0]) + 1):
        at = int(np.argmin(np.abs(turn - k))) if k else n - secs(0.012)
        long = min(secs(0.05), n - at)
        x[at:at + long] += (0.45 + 0.75 * close[at]) * contact(long, rng.uniform(0.96, 1.04))
    x += 0.8 * np.clip((0.06 - left) / 0.06, 0, 1) ** 1.5 * grain(rng, 1400, 3600)
    loudest = np.sqrt(np.convolve(x * x, np.ones(secs(0.05)) / secs(0.05), "same").max())
    x = np.tanh(x / loudest / 1.6)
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
