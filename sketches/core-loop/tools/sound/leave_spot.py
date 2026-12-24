"""Something will land on this spot. usage: leave_spot.py <folder>

An iron ratchet being wound up: each tooth is a rough iron tone, two of them beating close together, and each lifts it a
step. The teeth come faster and faster until they nearly run together at the hit. Music has steady beats and clean tones,
never this, and its pitch lies where the bands of the parks leave the most room. The steps and the roughness keep it from
being a glide, which is a toy. Nothing in it is as bright as a crack or as dull as a sound heard hurt.
Its teeth hang on the time left. The game starts it as late as the hit is near, and the row leave_spot in
MixRows.COUNTDOWNS gives it its attack and its growth."""
import os
import sys
import numpy as np
from dsp import RATE, band, noise, save, secs

SECONDS = 2.1       # longer than any flight in the game
WOUND_S = 1.909     # the winding takes this long; before it the teeth are at their slowest
HZ = (1950, 2250)   # from the first tooth to the hit, as are the next two
TEETH = (6.5, 20)   # a second
BEAT = (32, 45)     # the roughness, a second
PAWL = 0.05         # every other tooth stands this much higher, the rest as much lower
OVER = (1.593, 0.12)    # a second iron tone: how far above the first, how loud
AIR = 0.04
BETWEEN = 0.2       # what is left of a tooth when the next one comes
TOOTH_S = 0.035     # how fast it gets there
TOP_HZ = 4200


def between(ends, x):
    return ends[0] + (ends[1] - ends[0]) * x


def even(x, half):
    """The same loudness all the way, over windows of twice `half` samples: the growth is the game's."""
    power = np.convolve(np.pad(x * x, half, "reflect"), np.ones(2 * half) / (2 * half), "same")[half:-half]
    return x / np.sqrt(power)


def leave_spot(rng):
    n = secs(SECONDS)
    left = SECONDS - np.arange(n) / RATE
    near = np.clip(1 - left / WOUND_S, 0, 1)
    rate = TEETH[0] * (TEETH[1] / TEETH[0]) ** near
    turn = np.cumsum(rate) / RATE
    turn -= turn[-1]
    tooth = np.floor(turn).astype(int)
    first = np.r_[0, np.flatnonzero(np.diff(tooth)) + 1]
    held = near[first][np.searchsorted(first, np.arange(n), "right") - 1]     # a tooth keeps the pitch it starts with
    hz = HZ[0] * (HZ[1] / HZ[0]) ** held * (1 + PAWL * np.where(tooth % 2 == 0, 1, -1))
    tone = 2 * np.pi * np.cumsum(hz) / RATE
    beat = 2 * np.pi * np.cumsum(between(BEAT, near)) / RATE
    x = np.cos(tone) * (0.12 + 0.88 * np.abs(np.cos(beat))) + OVER[1] * np.cos(OVER[0] * tone + 1) * np.abs(np.cos(1.21 * beat))
    air = band(noise(SECONDS, rng), 1000, 3000, 2)
    x += AIR * air / air.std()
    since = (turn - tooth) / rate
    x *= np.clip(since / 0.003, 0, 1) * (BETWEEN + (1 - BETWEEN) * np.exp(-since / TOOTH_S))
    x = band(np.tanh(even(x, secs(0.1)) / 3), hi=TOP_HZ, order=4)
    x *= 0.9 / np.max(np.abs(x))
    x[:32] *= np.linspace(0, 1, 32)
    x[-secs(0.004):] *= np.linspace(1, 0, secs(0.004)) ** 2
    return x


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    save(f"{folder}/leave_spot.wav", leave_spot(np.random.default_rng([88, 11])))


if __name__ == "__main__":
    main()
