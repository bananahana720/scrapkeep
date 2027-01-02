#!/usr/bin/env python3
"""How the player's own hits stand in the music: measures what hit_room.gd recorded.

    python3 hit_room.py <folder> [--bands]

Per scene and force: how far the hits stand over the music in the 150 ms from the hit's start, in the lows, the middle
and the highs, and how many of 25 third-octave bands they lead. Then what the hits cost the music: its loudness in a flurry of
blows against its loudness without one, and the same for the drums alone. --bands adds the level of each third of an octave.
Numbers say whether there is room. They do not say how it sounds. numpy only.
"""
import json
import math
import sys
import wave
from pathlib import Path

import numpy as np

CENTRES = [1000 * 2 ** (i / 3) for i in range(-14, 11)]
PARTS = {"low": (40, 250), "mid": (250, 2000), "high": (2000, 9000)}
WIN_S = 0.15
FFT = 16384


def db(power):
    return 10 * math.log10(max(power, 1e-12))


def read(path, fader):
    w = wave.open(str(path))
    x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).reshape(-1, w.getnchannels()).astype(np.float64) / 32768
    return x.mean(axis=1) * 10 ** (fader / 20), w.getframerate()


def spectrum(x):
    return np.abs(np.fft.rfft(x, FFT)) ** 2 / (FFT * max(len(x), 1)) * 2


def power(spec, rate, low, high):
    f = np.fft.rfftfreq(FFT, 1 / rate)
    return float(spec[(f >= low) & (f < high)].sum())


def weighted(x, rate):
    """Loudness after ITU-R BS.1770, without its gates: for stretches of a few seconds."""
    f = np.fft.rfftfreq(len(x), 1 / rate)
    shelf = 1 + (10 ** (4 / 20) - 1) / (1 + (1681.97 / np.maximum(f, 1)) ** 2)
    weight = shelf / np.sqrt(1 + (38.13 / np.maximum(f, 1)) ** 4)
    return db(float((np.abs(np.fft.rfft(x)) ** 2 * weight ** 2).sum()) * 2 / len(x) ** 2) - 0.691


def start_of(hits, rate, at):
    """The hit's first loud moment near the time it was told: the recording and the game keep clocks of their own."""
    step = int(0.004 * rate)
    a = max(0, int((at - 0.05) * rate))
    part = hits[a:a + int(0.3 * rate)]
    level = np.array([np.mean(part[i:i + step] ** 2) for i in range(0, len(part) - step, step)])
    rise = np.diff(np.log10(level + 1e-8), prepend=-8)
    return a + int(np.argmax(rise * (level > level.max() * 0.05))) * step


def main(folder, bands):
    log = json.load(open(folder / "hit_room.json"))
    for scene in log["scenes"]:
        name = scene["scene"]
        tape = {t: read(folder / f"{name}_{t}.wav", scene["faders"].get(t, 0.0))[0] for t in ("drums", "bass", "tune", "music", "hits", "sfx")}
        rate = read(folder / f"{name}_music.wav", 0)[1]
        for t in ("drums", "bass", "tune"):
            tape[t] = tape[t] * 10 ** (scene["faders"]["music"] / 20)
        tape["hits"] = tape["hits"] * 10 ** (scene["faders"]["sfx"] / 20)
        print(f"\n{name}: {scene['pack']} {scene['section']}, {scene['state']}")
        print("  blow      n   over the music, dB: low   mid  high   bands led   music in it low/mid/high")
        rows = {}
        for hit in (h for h in log["hits"] if h["scene"] == name):
            a = start_of(tape["hits"], rate, hit["at"])
            cut = {t: spectrum(x[a:a + int(WIN_S * rate)]) for t, x in tape.items()}
            over = [db(power(cut["hits"], rate, *p)) - db(power(cut["music"], rate, *p)) for p in PARTS.values()]
            led = sum(power(cut["hits"], rate, c / 2 ** (1 / 6), c * 2 ** (1 / 6)) > power(cut["music"], rate, c / 2 ** (1 / 6), c * 2 ** (1 / 6)) for c in CENTRES)
            rows.setdefault((hit["run"], hit["kind"], hit["force"]), []).append((over, led, [db(power(cut["music"], rate, *p)) for p in PARTS.values()], cut))
        for (run, kind, force), got in rows.items():
            over, music = (np.median([g[i] for g in got], axis=0) for i in (0, 2))
            print(f"  {run[:6]:6} {kind:4}{force:4.0f} {len(got):2}            {over[0]:+6.1f}{over[1]:+6.1f}{over[2]:+6.1f}   {np.median([g[1] for g in got]):4.0f}        "
                + " ".join(f"{m:6.1f}" for m in music))
            if bands:
                for t in ("hits", "drums", "bass", "tune"):
                    print(f"      {t:6}" + " ".join(f"{np.median([db(power(g[3][t], rate, c / 2 ** (1 / 6), c * 2 ** (1 / 6))) for g in got]):4.0f}" for c in CENTRES))
        times = [h["at"] for h in log["hits"] if h["scene"] == name and h["run"] == "flurry"]
        a, b = int(times[0] * rate), int((times[-1] + 0.25) * rate)
        for t in ("music", "drums", "bass", "tune"):
            calm = weighted(tape[t][b + int(0.3 * rate):], rate)
            print(f"  {t:6} {weighted(tape[t][a:b], rate):6.1f} LUFS in the flurry, {calm:6.1f} after it")
    if bands:
        print("\nbands: " + " ".join(f"{c:.0f}" for c in CENTRES))


if __name__ == "__main__":
    main(Path(sys.argv[1]), "--bands" in sys.argv)
