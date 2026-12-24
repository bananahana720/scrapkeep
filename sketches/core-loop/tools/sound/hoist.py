"""The pit's hoist: timber, rope and iron. usage: hoist.py <folder>

Neither of the two warns of anything; the danger marks have sounds of their own.
prop_out: the last prop goes and the load comes down. One deep dull landing, then wood shifts under it a little.
nudge: one light knock on wood, and the rope gives a twitch."""
import os
import sys
import numpy as np
from dsp import band, decay, finish, glide, lay, modes, noise, save, secs, soft


def burst(rng, s, low, high, t60, attack=0.0006):
    return band(noise(s, rng), low, high) * decay(s, t60, attack)


def landing(rng):
    """A great weight comes down on earth: deep and dull, all in one moment."""
    s = 1.1
    drop = np.sin(glide(s, 82, 36, 0.06) + 0.5) * decay(s, 0.85, 0.002)
    earth = band(noise(s, rng), 90, 340) * decay(s, 0.55, 0.002)
    slap = band(noise(0.12, rng), 150, 750) * decay(0.12, 0.09, 0.0008)
    out = soft(drop + 0.75 * earth / np.max(np.abs(earth)), 2.0)
    lay(out, slap, 0, 0.5)
    return out


def settle(rng, size):
    """A piece of wood that shifts under the load, dull and far down."""
    return modes(0.16, [(151 / size, 0.10, 1), (243 / size, 0.07, 0.6), (402 / size, 0.045, 0.3)], rng, 0.003)


def prop_out(rng):
    out = np.zeros(secs(1.5))
    lay(out, landing(rng), 0)
    for at, size, gain in ((0.46, 1.0, 0.30), (0.63, 0.85, 0.20), (0.75, 1.1, 0.13)):
        lay(out, settle(rng, size), at, gain)
    return out


def nudge(rng):
    out = np.zeros(secs(0.42))
    lay(out, modes(0.12, [(392, 0.085, 1), (655, 0.06, 0.65), (1040, 0.035, 0.35)], rng, 0.0009), 0, 1.0)
    lay(out, burst(rng, 0.02, 700, 3000, 0.012), 0, 0.3)
    # The rope is plucked slack: five quick slips that hurry and rise.
    at = 0.135
    for i in range(5):
        lay(out, modes(0.045, [(520 + 55 * i, 0.03, 1), (880 + 80 * i, 0.02, 0.5)], rng, 0.0012), at, 0.30 - 0.035 * i)
        lay(out, burst(rng, 0.02, 900, 3200, 0.012), at, 0.10)
        at += 0.030 - 0.0035 * i
    return out


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    for name, make, peak, seed in (("hoist_prop_out", prop_out, 0.9, 0), ("hoist_nudge", nudge, 0.8, 2)):
        save(f"{folder}/{name}.wav", finish(make(np.random.default_rng([53, seed])), peak, 6, 0.04))


if __name__ == "__main__":
    main()
