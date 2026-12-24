"""Something will land on this spot. usage: leave_spot.py <folder>

A head of water rushes in: it opens up from 1.5 to 4.3 kHz and is cut off by the hit. One smooth rush with no beat and no
creak, so nobody takes it for a machine that draws back (loading.py). A second band at 500 to 800 Hz carries it on small
speakers and through a loud hit.
The recording has one level from end to end and runs towards its end: the game starts it as late as the hit is near, and
the row leave_spot in MixRows.COUNTDOWNS gives it its growth."""
import os
import sys
import numpy as np
from scipy import signal
from dsp import RATE, band, noise, save, secs, t_of

SECONDS = 2.1       # longer than any flight in the game
STROKE_S = 0.07     # at the very end the same water gets brighter
LOW_DB = -4.0


def even(x, seconds):
    sos = signal.butter(1, 1 / seconds / 2, fs=RATE, output="sos")
    return x / np.sqrt(np.maximum(signal.sosfiltfilt(sos, x * x), 1e-9))


# Noise whose middle climbs without a pitch: a row of wide bands, faded over.
def climb(rng, low, high, way, layers=7, wide=0.8):
    out = np.zeros(len(way))
    for i, hz in enumerate(np.geomspace(low, high, layers)):
        x = band(noise(SECONDS, rng), hz * (1 - wide / 2), hz * (1 + wide / 2))
        out += np.sqrt(np.clip(1 - np.abs(way * (layers - 1) - i), 0, 1)) * x / x.std()
    return out


def leave_spot(rng):
    t = t_of(SECONDS)
    knots = np.arange(0, SECONDS + 0.4, 0.35)
    wander = 1 + 0.12 * np.interp(t, knots, rng.standard_normal(len(knots)))
    rush = even(climb(rng, 1500, 4300, (t / SECONDS) ** 1.4) * wander, 0.25)
    low = even(band(noise(SECONDS, rng), 500, 800, 3), 0.25)
    stroke = np.clip((t - SECONDS + STROKE_S) / STROKE_S, 0, 1)
    x = rush + low * 10 ** (LOW_DB / 20) + 1.9 * stroke * band(rush, 2500, 6500)
    x = np.tanh(x / 3.2)
    x *= 0.9 / np.max(np.abs(x))
    x[:32] *= np.linspace(0, 1, 32)
    x[-secs(0.004):] *= np.linspace(1, 0, secs(0.004))
    return x


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    save(f"{folder}/leave_spot.wav", leave_spot(np.random.default_rng([88, 7])))


if __name__ == "__main__":
    main()
