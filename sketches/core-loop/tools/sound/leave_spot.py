"""Something will land on this spot. usage: leave_spot.py <folder>

A great piece of iron comes down on you: its own groaning tones, each a band of noise and none of them clean, sink a little,
rushing air around them. It shudders, faster and rougher the nearer it is, and in the last 0.4 s its weight is heard below.
It never pauses, for in a pause the band's drums cover it, and it does not glide, for a clean glide is a toy or a siren.
Nothing in it cracks: a bright crack says it gave way.
It hangs on the time left. The game starts it as late as the hit is near, and the row leave_spot in MixRows.COUNTDOWNS
gives it its blow at the start and its growth."""
import os
import sys
import numpy as np
from scipy import signal
from dsp import RATE, band, noise, save, secs

SECONDS = 2.1       # longer than any flight in the game
FLIGHT_S = 1.909    # a lobber's throw
IRON = ((1250, 1.0), (1620, 0.6), (2020, 0.7), (2560, 0.45))      # Hz, how loud: side by side, where the bands leave room
SINKS = (1.07, 0.95)        # from the throw to the hit
WIDE_HZ = (14, 45)          # how blurred each tone is, from the throw to the hit
AIR = (0.15, 0.30)          # beside the iron, from the throw to the hit
SHUDDER_HZ = (11, 27)
SHUDDER = (0.25, 0.55)      # how much of the level it takes
WEIGHT_S = 0.4
TOP_HZ = 4200       # a crack lives above it


def groan(rng, hz, wide):
    """A tone at hz, blurred by `wide` Hz."""
    n = len(hz)
    slow = [signal.sosfiltfilt(signal.butter(2, w, fs=RATE, output="sos"), rng.standard_normal(n) + 1j * rng.standard_normal(n)) for w in WIDE_HZ]
    slow = [x / np.sqrt(np.mean(np.abs(x) ** 2)) for x in slow]
    mix = np.sqrt(1 - wide) * slow[0] + np.sqrt(wide) * slow[1]
    return np.real(mix * np.exp(2j * np.pi * np.cumsum(hz) / RATE))


def leave_spot(rng):
    n = secs(SECONDS)
    left = SECONDS - np.arange(n) / RATE
    near = np.clip(1 - left / FLIGHT_S, 0, 1)       # 0 at the throw, 1 at the hit
    way = lambda pair: pair[0] + (pair[1] - pair[0]) * near
    iron = sum(gain * groan(rng, hz * way(SINKS), near) for hz, gain in IRON)
    air = band(noise(SECONDS, rng), 900, 3200, 2)
    low = band(noise(SECONDS, rng), 70, 200, 2)
    x = iron / iron.std() + way(AIR) * air / air.std()
    turn = np.cumsum(way(SHUDDER_HZ)) / RATE
    x *= 1 - way(SHUDDER) * (0.5 + 0.5 * np.sin(2 * np.pi * turn))
    # Its growth is the row's alone, so here every 0.2 s are equally loud.
    x /= np.sqrt(np.convolve(np.pad(x * x, secs(0.1), "reflect"), np.ones(2 * secs(0.1)) / (2 * secs(0.1)), "same")[secs(0.1):-secs(0.1)])
    x += 0.8 * low / low.std() * np.clip(1 - left / WEIGHT_S, 0, 1) ** 1.5
    x = np.tanh(x / 2.2)
    x = signal.sosfilt(signal.butter(4, TOP_HZ, "low", fs=RATE, output="sos"), x)
    x *= 0.9 / np.max(np.abs(x))
    x[:32] *= np.linspace(0, 1, 32)
    x[-secs(0.004):] *= np.linspace(1, 0, secs(0.004)) ** 2
    return x


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    save(f"{folder}/leave_spot.wav", leave_spot(np.random.default_rng([88, 10])))


if __name__ == "__main__":
    main()
