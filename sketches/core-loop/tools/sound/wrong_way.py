"""The ball rams thick wet concrete that does not give. usage: wrong_way.py <file.wav>

Everything a good hit has is missing on purpose: no boom under 120 Hz, no ring, nothing bright. A few clear
tones would make it hollow wood, so wall and iron are each a crowd of tones too close together to be heard as one."""
import sys
import numpy as np
from dsp import band, decay, finish, lay, modes, noise, save, secs, soft


def crowd(rng, s, low, high, count, t60, strike):
    """Something thick and dead: tones everywhere between low and high, gone together."""
    hz = np.exp(rng.uniform(np.log(low), np.log(high), count))
    return modes(s, [(f, t60 * rng.uniform(0.7, 1.2), rng.uniform(0.5, 1)) for f in hz], rng, strike) / np.sqrt(count)


def puff(rng, s, low, high, t60, attack=0.001):
    return band(noise(s, rng), low, high) * decay(s, t60, attack)


def wrong_way(rng):
    out = np.zeros(secs(0.42))
    # The weight, and grit crushed between ball and wall.
    lay(out, crowd(rng, 0.2, 150, 290, 26, 0.12, 0.002), 0, 2.4)
    lay(out, puff(rng, 0.09, 150, 420, 0.075), 0, 1.5)
    lay(out, puff(rng, 0.035, 600, 2600, 0.028, 0.0005), 0, 0.9)
    for k in range(9):
        lay(out, puff(rng, 0.01, 900, 2600, 0.007, 0.0003), 0.008 + 0.0065 * k * rng.uniform(0.8, 1.3), 0.4 * 0.8 ** k)
    # Iron as thick as an arm, set in the wall.
    lay(out, crowd(rng, 0.1, 380, 1500, 34, 0.075, 0.0008), 0.002, 0.85)
    for at, gain in ((0.105, 0.17), (0.142, 0.11), (0.215, 0.07)):
        lay(out, crowd(rng, 0.08, 330, 1300, 24, 0.055, 0.001), at, gain)
        lay(out, puff(rng, 0.02, 500, 1900, 0.014, 0.0005), at, gain * 0.6)
    out = soft(out / np.max(np.abs(out)), 2.2)
    return band(band(out, lo=125, order=3), hi=2800)


def main():
    save(sys.argv[1], finish(wrong_way(np.random.default_rng([12, 20, 30])), 0.9, 8))


if __name__ == "__main__":
    main()
