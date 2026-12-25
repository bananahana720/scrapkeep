"""The hook came off with its work not done. usage: hook_slack.py <folder>

A rope that loses its pull: the claw knocks once, the slack rope flops down after it, lower. Two dull knocks, the second
deeper: a "no". Dull, for nothing gave way: a bright crack is what breaks. Nothing in it rises, since a rising sound is
the way out or a gain, and it stays above the lows, where being hurt and the heavy blows are."""
import os
import sys
import numpy as np
from dsp import band, lay, modes, noise, save, secs, soft, t_of

SECONDS = 0.34
KNOCKS = ((0.0, 1.0, ((392, 0.10, 1.0), (571, 0.07, 0.5), (803, 0.045, 0.25))),
          (0.105, 0.95, ((262, 0.16, 1.0), (377, 0.09, 0.35), (541, 0.05, 0.1))))     # when, how loud, (Hz, s to -60 dB, share)
ROPE = (0.10, 0.20, 0.25)       # when, how long, how loud
TOP_HZ = 1400


def hook_slack(rng):
    out = np.zeros(secs(SECONDS))
    for at, gain, rows in KNOCKS:
        # Pressed for 4 ms, so it has no click.
        knock = modes(0.2, rows, rng, strike=0.004, bend=0.06)
        lay(out, knock / np.abs(knock).max(), at, gain)
    at, long, gain = ROPE
    flop = band(noise(long, rng), 180, 420, 2) * np.sin(np.pi * np.clip(t_of(long) / long, 0, 1) ** 0.4) ** 2
    lay(out, flop / np.abs(flop).max(), at, gain)
    x = band(soft(out, 1.2), 140, TOP_HZ, 2)
    x *= 0.9 / np.abs(x).max()
    x[-secs(0.03):] *= np.linspace(1, 0, secs(0.03))
    return x


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    save(f"{folder}/hook_slack.wav", hook_slack(np.random.default_rng([24, 12])))


if __name__ == "__main__":
    main()
