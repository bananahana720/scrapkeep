"""Does a take sit on its stated tempo grid?

    python grid_check.py <file> <bpm>

Scores the onset pulse (spectral flux) at every tempo within WINDOW of the stated one. Passes when the
pulse at the stated tempo is at least MIN_SHARE of the strongest, which bounds the drift off the stated
grid to about a third of a beat over the whole take. Prints the stated and strongest tempo; exit 1 on fail.
"""
import sys

import numpy as np
import soundfile as sf

WINDOW, STEP, MIN_SHARE = 0.06, 0.05, 0.8


def pulse(y, sr, bpms):
    n, hop = 2048, 256
    frames = np.lib.stride_tricks.sliding_window_view(y, n)[::hop] * np.hanning(n)
    mag = np.abs(np.fft.rfft(frames, axis=1))
    env = np.maximum(np.diff(np.log1p(mag), axis=0), 0).sum(axis=1)
    env -= env.mean()
    t = np.arange(len(env)) * hop / sr
    return np.array([abs((env * np.exp(2j * np.pi * t * b / 60)).sum()) for b in bpms]) / np.abs(env).sum()


def main(argv):
    if len(argv) != 2:
        print(__doc__)
        return 2
    y, sr = sf.read(argv[0])
    y = y.mean(axis=1) if y.ndim > 1 else y
    stated = float(argv[1])
    grid = np.arange(stated * (1 - WINDOW), stated * (1 + WINDOW), STEP)
    scores = pulse(y, sr, grid)
    at, best = pulse(y, sr, [stated])[0], int(np.argmax(scores))
    ok = at >= MIN_SHARE * scores[best]
    print(f"stated {stated:.2f}  pulse {at:.3f}")
    print(f"best {grid[best]:.2f}  pulse {scores[best]:.3f}")
    print(f"{'PASS' if ok else 'FAIL'}: the stated tempo has {at / scores[best]:.2f} of the strongest pulse within "
          f"{WINDOW:.0%}, {MIN_SHARE} needed")
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
