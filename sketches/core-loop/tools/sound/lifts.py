"""What lifts the ball and what throws it. usage: lifts.py <folder>

Neither warns of anything, so neither climbs to an end: both are at their fullest early and then go. No notes.
thermal_updraft_swell: warm air gets under the ball. One broad soft breath without a beginning, uneven like air.
net_throw_snap: the net under the islands has the ball, pulls tight and throws it. Ropes and cloth slap, then air."""
import os
import sys
import numpy as np
from dsp import RATE, band, finish, lay, noise, save, secs


def hump(s, top):
    """Rises to its fullest at `top` seconds and goes again, with no corner anywhere."""
    t = np.arange(secs(s)) / RATE
    return np.where(t < top, 0.5 - 0.5 * np.cos(np.pi * t / top), 0.5 + 0.5 * np.cos(np.pi * (t - top) / (s - top)))


def gusts(rng, s, depth):
    """Slow unevenness, 2 to 7 a second and never regular."""
    x = band(noise(s + 1.0, rng), 2, 7)[secs(1.0):][:secs(s)]
    return np.clip(1 + depth * x / x.std(), 0.2, None)


def thermal_updraft_swell(rng):
    s = 1.3
    warm = band(noise(s, rng), 260, 640) * hump(s, 0.5)
    open_air = band(noise(s, rng), 640, 1150) * hump(s, 0.62) ** 2
    return (warm / warm.std() + 0.3 * open_air / open_air.std()) * gusts(rng, s, 0.16)


def slap(rng, low, high, fall):
    n = secs(0.12)
    t = np.arange(n) / RATE
    x = band(noise(0.12, rng), low, high) * np.minimum(t / 0.0025, 1) * np.exp(-t / fall)
    return x / np.max(np.abs(x))


def net_throw_snap(rng):
    out = np.zeros(secs(0.55))
    # Three ropes come tight almost together, then the whole cloth.
    for at, gain in ((0.0, 0.45), (0.017, 0.6), (0.030, 0.5)):
        lay(out, slap(rng, 600, 1500, 0.009), at, gain)
    lay(out, slap(rng, 200, 700, 0.034), 0.045, 1.0)
    # The air behind the ball falls in brightness as it leaves.
    n = secs(0.48)
    t = np.arange(n) / RATE
    away = np.clip(t / 0.4, 0, 1)
    air = (1 - away) * band(noise(0.48, rng), 600, 1500) + away * band(noise(0.48, rng), 260, 700)
    lay(out, 0.34 * air / air.std() * 0.3 * np.minimum(t / 0.03, 1) * np.exp(-t / 0.13), 0.05, 1.0)
    return out


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    save(f"{folder}/thermal_updraft_swell.wav", finish(thermal_updraft_swell(np.random.default_rng([97, 1])), 0.8, 400, 0.12))
    save(f"{folder}/net_throw_snap.wav", finish(net_throw_snap(np.random.default_rng([97, 2])), 0.9, 8, 0.05))


if __name__ == "__main__":
    main()
