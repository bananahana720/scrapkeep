"""Layers the sounds of the ball's hits from recordings of real metal and writes them to assets/audio/metal.

python3 tools/mix/metal_hits.py <folder with the recordings>

Each hit has a sharp contact, the body of a big sheet of steel, a low weight and, when it is hard, debris. Recordings are
cut, slowed, filtered and added. Nothing is driven or limited, and a clipped recording is refused. All of them are CC0;
NOTICE names every page. It needs numpy, scipy and ffmpeg.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
import scipy.io.wavfile as wavfile
import scipy.signal as signal

RATE = 44100
OUT = Path(__file__).resolve().parents[2] / "assets/audio/metal"
PEAK = 0.89
BIN, DOOR, DOOR_LOW, HOOD, TRUNK, WINCH = "0687.wav", "0971.wav", "0655.wav", "0119.wav", "1524.wav", "0901.wav"
TRUNK_AT = 2.43
CHAIN = "winch - Marker #7.wav"
HIT, FALL = "bfh1_metal_hit_03.ogg", "bfh1_metal_falling_01.ogg"
DULL = "dull_metal_collision_%02d_44k_32bit_stereo.wav"
GRIT = "metal_grit_%02d_44k_32bit_stereo.wav"
_read = {}


def load(name):
    if name not in _read:
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(SOURCES / name), "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
                             capture_output=True, check=True).stdout
        _read[name] = np.frombuffer(raw, np.float32).astype(float)
    return _read[name]


def longest_flat(wave):
    longest = run = 0
    for flat in np.abs(wave) >= 0.998:
        run = run + 1 if flat else 0
        longest = max(longest, run)
    return longest


def band(wave, hz, kind):
    return signal.sosfilt(signal.butter(2, hz, kind, fs=RATE, output="sos"), wave)


def cut(name, at, length, speed=1.0, lo=0, hi=0, fade=0.25):
    """One blow of a recording from just before it starts, `length` seconds long once slowed, its peak at 1."""
    wave = load(name)
    start = int(at * RATE)
    top = start + int(np.argmax(np.abs(wave[start:start + int(0.12 * RATE)])))
    back = max(0, top - int(0.03 * RATE))
    rise = back + int(np.argmax(np.abs(wave[back:top + 1]) > 0.12 * abs(wave[top])))
    rise = max(0, rise - int(0.004 * speed * RATE))
    piece = wave[rise:rise + int(length * speed * RATE) + 8]
    if "44k_32bit" not in name and not name.endswith(".ogg") and longest_flat(piece) > 2:
        raise SystemExit("%s is clipped at %.2f s" % (name, at))
    if speed != 1.0:
        piece = signal.resample(piece, int(len(piece) / speed))
    if lo:
        piece = band(piece, lo, "hp")
    if hi:
        piece = band(piece, hi, "lp")
    piece = piece.copy()
    first = min(int(0.0015 * RATE), len(piece))
    piece[:first] *= np.linspace(0, 1, first)
    last = int(fade * len(piece))
    piece[-last:] *= np.cos(np.linspace(0, np.pi / 2, last)) ** 2
    return piece / np.abs(piece).max()


def mix(length, *layers):
    out = np.zeros(int(length * RATE))
    for piece, at, db in layers:
        start = int(at * RATE)
        count = min(len(piece), len(out) - start)
        out[start:start + count] += piece[:count] * 10 ** (db / 20)
    out = band(out, 28, "hp")
    last = int(0.12 * len(out))
    out[-last:] *= np.cos(np.linspace(0, np.pi / 2, last)) ** 2
    return PEAK * out / np.abs(out).max()


def kick(at, speed, lo=0, length=0.7):
    return cut(BIN, at, length, speed=speed, lo=lo)


def ram(kicked, speed, door):
    return mix(0.5, (cut(HIT, 0, 0.25), 0, -9), (kick(kicked, speed), 0.001, -1), (cut(DOOR, door, 0.35, hi=220), 0, -8))


def hard(kicked, speed, dull, door, grit, grit_at):
    return mix(0.8, (cut(DULL % dull, 0, 0.25), 0, -6), (kick(kicked, speed), 0, 0),
               (cut(DOOR_LOW, door, 0.4, speed=0.85, hi=160), 0, -9), (cut(GRIT % grit, grit_at, 0.5, speed=0.85, lo=300), 0.03, -12),
               (cut(FALL, 0.05, 0.55, speed=0.9, fade=0.5), 0.09, -16))


def weight(kicked, speed, door):
    """What a hard ram carries under its metal: the low end of the same bin and door, slowed. No contact, no ring."""
    return mix(0.6, (cut(BIN, kicked, 0.6, speed=speed, hi=130), 0, 0), (cut(DOOR_LOW, door, 0.5, speed=0.6, hi=110), 0.004, -3))


def fall(kicked, speed, door):
    """The same for a machine as big as a house: slower, lower and longer."""
    return mix(0.95, (cut(BIN, kicked, 0.9, speed=speed, hi=100), 0, 0), (cut(DOOR_LOW, door, 0.8, speed=0.45, hi=85), 0.006, -2))


def throw(body, at, speed, kicked, clack):
    return mix(0.6, (cut(WINCH, clack, 0.2, speed=0.8, fade=0.5), 0, -7), (cut(body, at, 0.35, speed=speed), 0, 0),
               (kick(kicked, 1.1, 150, 0.4), 0.002, -7), (cut(CHAIN, 0.33, 0.24, speed=0.8, fade=0.6), 0.05, -11))


def land(kicked, speed, again, again_s, door, grit_at):
    return mix(1.3, (cut(DULL % 2, 0.37, 0.4, speed=0.8), 0, -6), (kick(kicked, speed), 0, 0),
               (cut(DOOR_LOW, door, 0.5, speed=0.7, hi=140), 0, -8), (kick(again, 0.72), again_s, -8),
               (cut(GRIT % 2, grit_at, 0.9, speed=0.8, lo=250, fade=0.6), again_s + 0.03, -15))


def hook(dull, clack, speed, length):
    """A clamp that shuts: the claw touches, then bites."""
    return mix(length, (cut(WINCH, clack, 0.06, speed=speed, fade=0.6), 0, -9), (cut(DULL % dull, 0, 0.16, speed=speed, lo=180), 0.028, 0),
               (cut(WINCH, clack + 0.3, 0.1, speed=speed, fade=0.6), 0.03, -8))


def takes():
    return {
        "ram": [ram(0.24, 0.95, 0.25), ram(11.33, 1.0, 4.36), ram(14.17, 0.95, 8.39), ram(23.63, 1.02, 12.62)],
        "ram_hard": [hard(4.15, 0.8, 5, 10.2, 1, 0.15), hard(0.24, 0.78, 5, 3.67, 1, 0.3), hard(4.15, 0.86, 4, 6.95, 1, 0.22),
                     hard(23.63, 0.8, 5, 20.46, 1, 0.35)],
        "weight": [weight(4.15, 0.55, 10.2), weight(0.24, 0.52, 3.67), weight(4.15, 0.6, 6.95), weight(23.63, 0.55, 20.46)],
        "fall": [fall(4.15, 0.42, 10.2), fall(0.24, 0.4, 3.67), fall(4.15, 0.46, 6.95), fall(23.63, 0.42, 20.46)],
        "throw": [throw(HOOD, 0.02, 0.9, 20.55, 2.5), throw(TRUNK, TRUNK_AT, 0.9, 11.33, 3.1), throw(HOOD, 0.02, 0.82, 17.37, 4.9),
                  throw(TRUNK, TRUNK_AT, 0.82, 27.55, 5.5)],
        "land": [land(7.49, 0.62, 17.37, 0.26, 10.2, 0.6), land(11.33, 0.6, 20.55, 0.3, 3.67, 0.75), land(14.17, 0.62, 17.37, 0.25, 13.59, 0.5),
                 land(7.49, 0.68, 20.55, 0.28, 17.08, 0.7)],
        "hook": [hook(3, 2.5, 1.0, 0.19), hook(4, 3.1, 1.0, 0.19), hook(1, 4.9, 1.08, 0.19), hook(3, 5.5, 1.1, 0.19)],
        "hook_far": [hook(4, 3.7, 0.86, 0.22), hook(1, 1.2, 0.9, 0.22), hook(3, 4.3, 0.86, 0.22), hook(4, 6.3, 0.9, 0.22)],
    }


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for kind, waves in takes().items():
        for i, wave in enumerate(waves):
            wavfile.write(OUT / ("%s_%d.wav" % (kind, i + 1)), RATE, np.round(wave * 32767).astype(np.int16))


if __name__ == "__main__":
    SOURCES = Path(sys.argv[1])
    main()
