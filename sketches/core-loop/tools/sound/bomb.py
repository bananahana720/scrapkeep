"""The sticky charge goes off. usage: bomb.py <folder>

One start and one long end: a crack, a push of air that falls from 90 to 38 Hz, then a low roll that wanders off while
a breath of dust sinks over it. Almost nothing between 350 and 1200 Hz, where a blast would sound like a box or like
metal. Three takes, each with its own weight, crack and roll, so that repeats do not sound the same."""
import os
import sys
import numpy as np
from dsp import band, decay, finish, glide, lay, noise, save, secs, soft, t_of

PEAK = 0.9
# (start of the push in Hz, how dark the crack is in Hz, roll in seconds, seconds between the gusts of the roll)
TAKES = [(90, 1500, 1.25, 0.075), (82, 1150, 1.4, 0.095), (97, 1900, 1.15, 0.065)]


def gusts(rng, s, gap, least):
    """A level that wanders between `least` and 1, a new one about every `gap` seconds."""
    at = np.arange(0, s + 2 * gap, gap) + rng.uniform(-0.3, 0.3, len(np.arange(0, s + 2 * gap, gap))) * gap
    return np.interp(t_of(s), at, rng.uniform(least, 1.0, len(at)))


def unit(x):
    return x / np.max(np.abs(x))


def blast(rng, start_hz, crack_hz, roll_s, gap):
    s = roll_s + 0.1
    out = np.zeros(secs(s))
    lay(out, unit(band(noise(0.13, rng), crack_hz, 9000) * decay(0.13, 0.12, 0.0002)), 0, 1.25)
    push = np.sin(glide(0.45, start_hz, 38, 0.08) + 0.6) * decay(0.45, 0.5, 0.0015)
    push += 0.9 * band(noise(0.45, rng), 35, 130) * decay(0.45, 0.4, 0.002)
    lay(out, unit(soft(push, 2.0)), 0.001, 1.0)
    roll = band(noise(s, rng), 34, 210) * decay(s, roll_s * 2.1, 0.05) * gusts(rng, s, gap, 0.3)
    lay(out, unit(roll), 0.02, 0.8)
    dust = band(noise(s, rng), 1300, 5200, 1) * decay(s, roll_s * 1.2, 0.02) * gusts(rng, s, 0.03, 0.4)
    lay(out, unit(dust), 0.004, 0.36)
    return soft(out, 1.6)


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    for i, take in enumerate(TAKES):
        save(f"{folder}/bomb_blast_{i + 1}.wav", finish(blast(np.random.default_rng([61, i]), *take), PEAK, 6, 0.3))


if __name__ == "__main__":
    main()
