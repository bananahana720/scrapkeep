"""Water, steam and mine works, synthesized: the world effects of the Spillway (BACKLOG FX-09) and the Dig, and the closed water tube.

    python3 -I world_sfx.py <assets/audio/world>

The rows that play them are world_fx_specs.gd SOUNDS and tube_sound.gd; this script only makes the files. Each sound is
the event it belongs to, in the 2010 band's garage-sampler register (Arlo samples the pistons and
valves): real water and steam, a little cartoon in the splash. Nothing reads as a warning: no rising
sweeps, no tritones, no metal ring, every hiss low-passed under about 4 kHz with a soft attack, and
no pulse on the 129 BPM grid.

  spill_splash.wav    0.8 s  the ball dropping into water (ball_splash, SPLOSH): a hollow plop, a
                             bright slap of spray, then droplets plinking down on D, A and E
  spill_wake.wav      2.0 s  loop: the ball rolling through water, a churn of small waves
  spill_falls.wav     4.0 s  loop: the weir's falls, a near roar with the splash-pool's patter
  dam_curtain.wav     6.0 s  loop: the dam's spray curtain, a deep wide roar that rolls slowly
  steam_breath.wav    1.6 s  the powerhouse roof breathing (one per steam pulse): a valve thunk and
                             a soft breathy plume
  penstock_vent.wav   1.3 s  the penstock tower's relief valve (one per vent pulse): a low chuff
                             and a firmer jet, settling
  flood_foam.wav      3.0 s  loop: foam on a rising flood, a fizz of bubbles over a low wash
  tube_water.wav     24.0 s  loop, stereo at 22.05 kHz: water running down an iron tube, heard from
                             inside it. The tube shows as three broad humps too wide to be a note
  tube_ring.wav      0.45 s  one ring of the tube going by: a soft push of air
  tube_open.wav       1.9 s  the air letting go as the tube ends: a wide breath over a low heave
  headframe_rope.wav  6.0 s  loop: the hoist rope running over its wheel, one turn of the wheel long
  headframe_creak.wav 1.4 s  the wheel's bearing giving once a turn: dry timber and iron, sinking
  cave_vent.wav       5.0 s  loop: steam out of a grate, two soft breaths long
  ore_trolley.wav     4.0 s  loop: an ore carrier on its rail, iron wheels rumbling over the joints
  lake_lap.wav        9.0 s  loop: still water licking at stone, more silence than water
  sinkhole_breath.wav 8.0 s  loop: air going down a very deep hole
  cave_splash.wav     1.1 s  spill_splash in the dark: lower, its bright spray gone, a short tail of rock

Loops are made periodic (noise shaped in one FFT over the whole loop, every modulation a whole
number of cycles, pops wrapped round the end), so they repeat without a seam. One-shots peak at
-6.1 dBFS like the ambient life; loops sit at -26 dBFS RMS. 44.1 kHz and mono unless said, 16-bit,
deterministic.
"""

import sys
import wave
from pathlib import Path

import numpy as np

SR = 44100
PEAK_DB = -6.1
LOOP_RMS_DB = -26.0
D5, E5, A5, D6 = 587.33, 659.26, 880.0, 1174.66


def rng(name):
    return np.random.default_rng(sum(map(ord, name)) * 7919)


def t_of(seconds):
    return np.arange(round(seconds * SR)) / SR


def shaped(n, r, lo, hi, tilt=0.0, roll=2.0):
    """Noise of n samples with a smooth band from lo to hi Hz (soft skirts, no ringing) and a
    spectral tilt in dB per octave above lo. One FFT over the whole buffer, so it is periodic."""
    spec = np.fft.rfft(r.standard_normal(n))
    f = np.maximum(np.fft.rfftfreq(n, 1 / SR), 1.0)
    gain = 1 / (1 + (lo / f) ** (2 * roll)) / (1 + (f / hi) ** (2 * roll))
    gain *= (f / lo) ** (tilt / 6.02)
    x = np.fft.irfft(spec * gain, n)
    return x / (np.abs(x).max() + 1e-9)


def env(n, attack, release, curve=2.0):
    e = np.ones(n)
    a, r = max(1, int(attack * SR)), max(1, int(release * SR))
    e[:a] = np.linspace(0, 1, a)
    e[-r:] *= np.linspace(1, 0, r) ** curve
    return e


def decay(n, seconds):
    return np.exp(-np.arange(n) / (seconds * SR))


def place(buf, at, x, wrap=False):
    i = int(at * SR) % len(buf) if wrap else int(at * SR)
    end = min(len(buf), i + len(x))
    buf[i:end] += x[:end - i]
    if wrap and i + len(x) > len(buf):
        rest = x[end - i:]
        buf[:len(rest)] += rest


def drop(freq, seconds, r):
    """One water droplet: a short sine that bends up a little as the bubble closes (the plink)."""
    t = t_of(seconds)
    f = freq * (1 + 0.18 * (1 - np.exp(-t / 0.02)))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / (seconds / 4)) * env(len(t), 0.002, 0.01)


def lfo(n, cycles, depth, phase=0.0):
    """A slow swell that makes a whole number of cycles over the loop, so it never seams."""
    return 1 + depth * np.sin(2 * np.pi * cycles * np.arange(n) / n + phase)


def spill_splash():
    r = rng("spill_splash")
    n = round(0.8 * SR)
    t = t_of(0.8)
    plop = np.sin(2 * np.pi * np.cumsum(150 - 60 * (1 - np.exp(-t / 0.05))) / SR) * decay(n, 0.07)
    slap = shaped(n, r, 400, 3800, -2.0) * decay(n, 0.05)
    rain = shaped(n, r, 900, 3600, -3.0) * env(n, 0.06, 0.45) * np.exp(-t / 0.35)
    out = plop * 0.9 + slap * 0.8 + rain * 0.35
    for at, freq, gain in ((0.16, D6, 0.30), (0.23, A5, 0.26), (0.31, E5 * 2, 0.20), (0.42, D5 * 2, 0.16),
                           (0.55, A5, 0.10)):
        place(out, at, drop(freq, 0.09, r) * gain)
    return out


def spill_wake():
    r = rng("spill_wake")
    n = round(2.0 * SR)
    body = shaped(n, r, 180, 2400, -3.0) * lfo(n, 3, 0.35) * lfo(n, 7, 0.2, 1.3)
    out = body
    for at in (0.13, 0.52, 0.81, 1.27, 1.66):
        k = round(0.18 * SR)
        place(out, at, shaped(k, r, 300, 2600, -2.0) * env(k, 0.015, 0.15) * 0.6, wrap=True)
    return out


def spill_falls():
    r = rng("spill_falls")
    n = round(4.0 * SR)
    roar = shaped(n, r, 120, 3200, -2.5) * lfo(n, 2, 0.12) * lfo(n, 5, 0.08, 0.7)
    low = shaped(n, r, 50, 260, -1.0) * lfo(n, 3, 0.25, 2.0)
    patter = shaped(n, r, 1200, 3800, -2.0) * lfo(n, 9, 0.35, 0.4)
    return roar + low * 0.7 + patter * 0.35


def dam_curtain():
    r = rng("dam_curtain")
    n = round(6.0 * SR)
    roar = shaped(n, r, 70, 2200, -3.5) * lfo(n, 2, 0.18) * lfo(n, 3, 0.1, 1.1)
    floor = shaped(n, r, 30, 140, -0.5) * lfo(n, 1, 0.3, 0.3)
    hush = shaped(n, r, 1500, 3400, -2.0) * lfo(n, 4, 0.4, 2.2)
    return roar + floor * 0.9 + hush * 0.25


def steam_breath():
    r = rng("steam_breath")
    n = round(1.6 * SR)
    t = t_of(1.6)
    thunk = np.sin(2 * np.pi * 95 * t) * decay(n, 0.035) + shaped(n, r, 150, 900) * decay(n, 0.02) * 0.4
    shape = np.sin(np.pi * np.clip(t / 1.5, 0, 1)) ** 1.4 * np.exp(-t / 1.4)
    plume = shaped(n, r, 350, 3600, -3.5) * shape
    return thunk * 0.7 + plume


def penstock_vent():
    r = rng("penstock_vent")
    n = round(1.3 * SR)
    t = t_of(1.3)
    chuff = np.sin(2 * np.pi * 62 * t) * decay(n, 0.09) + shaped(n, r, 60, 400) * decay(n, 0.06) * 0.7
    jet = shaped(n, r, 450, 3900, -2.5) * env(n, 0.03, 0.6, 1.6) * np.exp(-t / 0.9)
    return chuff * 0.8 + jet


def flood_foam():
    r = rng("flood_foam")
    n = round(3.0 * SR)
    wash = shaped(n, r, 90, 1400, -3.0) * lfo(n, 2, 0.3)
    fizz = shaped(n, r, 1800, 4200, -1.0) * lfo(n, 5, 0.3, 0.9) * 0.25
    out = wash + fizz
    for _ in range(70):
        at = r.uniform(0, 3.0)
        place(out, at, drop(r.uniform(900, 2600), r.uniform(0.02, 0.05), r) * r.uniform(0.05, 0.18), wrap=True)
    return out


def humps(x, rows):
    """Lifts broad bands of a loop: rows of (Hz, dB, width in octaves)."""
    spec = np.fft.rfft(x)
    f = np.maximum(np.fft.rfftfreq(len(x), 1 / SR), 1.0)
    lift = sum(db * np.exp(-0.5 * (np.log2(f / hz) / wide) ** 2) for hz, db, wide in rows)
    return np.fft.irfft(spec * 10 ** (lift / 20), len(x))


def tube_water():
    n = round(24.0 * SR)
    sides = []
    for side in ("left", "right"):
        r = rng("tube_water_" + side)
        p = r.uniform(0, 2 * np.pi, 5)
        rush = shaped(n, r, 130, 2600, -3.0) * lfo(n, 1, 0.12, p[0]) * lfo(n, 5, 0.10, p[1])
        low = shaped(n, r, 45, 170, -1.0) * lfo(n, 2, 0.20, p[2])
        thread = shaped(n, r, 1500, 4200, -2.0) * lfo(n, 3, 0.30, p[3]) * lfo(n, 7, 0.15, p[4])
        x = humps(rush, ((165, 7.0, 0.28), (390, 6.0, 0.24), (760, 4.0, 0.22))) + low * 0.55 + thread * 0.16
        sides.append(x / np.sqrt(np.mean(x * x)))
    # A little of each side in the other, so a phone speaker or a mono mix loses nothing.
    left, right = sides
    return np.stack([left * 0.85 + right * 0.35, right * 0.85 + left * 0.35], axis=1)


def tube_ring():
    r = rng("tube_ring")
    n = round(0.45 * SR)
    t = np.arange(n) / n
    push = np.sin(np.pi * np.clip(t / 0.9, 0, 1) ** 0.8) ** 2
    return shaped(n, r, 180, 1500, -3.0) * push + shaped(n, r, 70, 240, -1.0) * push ** 1.5 * 0.7


def tube_open():
    r = rng("tube_open")
    n = round(1.9 * SR)
    t = t_of(1.9)[:n]
    breath = shaped(n, r, 200, 3800, -2.5) * env(n, 0.10, 1.2, 1.8) * np.exp(-t / 0.75)
    heave = shaped(n, r, 40, 170, -1.0) * env(n, 0.05, 1.0) * np.exp(-t / 0.5)
    return breath + heave * 0.8


def headframe_rope():
    r = rng("headframe_rope")
    n = round(6.0 * SR)
    whirr = shaped(n, r, 160, 850, -2.0) * lfo(n, 1, 0.22) * lfo(n, 62, 0.28, 0.6)
    drum = shaped(n, r, 45, 170, -1.0) * lfo(n, 2, 0.25, 1.4)
    return whirr + drum * 0.7


def headframe_creak():
    """A dry bearing sticks and slips: soft knocks that come slower and slower, heard through the frame."""
    r = rng("headframe_creak")
    n = round(1.4 * SR)
    out = np.zeros(n)
    at = 0.03
    while at < 1.05:
        k = round(0.12 * SR)
        t = np.arange(k) / SR
        knock = sum(g * np.sin(2 * np.pi * hz * r.uniform(0.985, 1.015) * t) * np.exp(-t / d)
                    for hz, g, d in ((128, 0.8, 0.030), (287, 1.0, 0.018), (455, 0.5, 0.011)))
        knock += shaped(k, r, 250, 1400, -2.0) * np.exp(-t / 0.006) * 0.5
        swell = np.sin(np.pi * np.clip(at / 1.1, 0, 1)) ** 0.7
        place(out, at, knock * swell * r.uniform(0.7, 1.0))
        at += 1 / (34 - 15 * at) * r.uniform(0.92, 1.08)
    return out


def cave_vent():
    r = rng("cave_vent")
    n = round(5.0 * SR)
    jet = shaped(n, r, 420, 3400, -3.0) * lfo(n, 2, 0.45) * lfo(n, 7, 0.12, 0.9)
    throat = shaped(n, r, 90, 420, -1.5) * lfo(n, 2, 0.30, 0.5)
    return jet + throat * 0.6


def ore_trolley():
    r = rng("ore_trolley")
    n = round(4.0 * SR)
    out = shaped(n, r, 40, 330, -2.0) * lfo(n, 3, 0.18) + shaped(n, r, 500, 1700, -3.0) * lfo(n, 38, 0.4) * 0.30
    # Two axles over each joint of the rail.
    for joint in (0.31, 1.36, 2.29, 3.38):
        for axle, loud in ((0.0, 0.42), (0.13, 0.32)):
            k = round(0.16 * SR)
            t = np.arange(k) / SR
            place(out, joint + axle, (np.sin(2 * np.pi * 88 * t) * np.exp(-t / 0.035)
                  + shaped(k, r, 200, 1300) * np.exp(-t / 0.012) * 0.6) * env(k, 0.003, 0.05) * loud, wrap=True)
    return out


def lake_lap():
    r = rng("lake_lap")
    n = round(9.0 * SR)
    out = shaped(n, r, 90, 700, -3.0) * lfo(n, 2, 0.4) * 0.16
    for at, loud in ((0.4, 0.8), (1.5, 0.55), (2.3, 0.9), (3.7, 0.65), (4.5, 1.0), (5.9, 0.6), (6.8, 0.85), (8.0, 0.7)):
        k = round(r.uniform(0.75, 1.1) * SR)
        place(out, at, shaped(k, r, 160, 1300, -3.0) * env(k, 0.16, 0.55) * loud * 0.46, wrap=True)
        for _ in range(r.integers(1, 4)):
            place(out, at + r.uniform(0.15, 0.6), drop(r.uniform(420, 820), 0.07, r) * loud * r.uniform(0.05, 0.12), wrap=True)
    return out


def sinkhole_breath():
    r = rng("sinkhole_breath")
    n = round(8.0 * SR)
    air = shaped(n, r, 60, 700, -3.0) * lfo(n, 1, 0.35) * lfo(n, 3, 0.12, 1.7)
    return humps(air, ((110, 5.0, 0.35), (240, 4.0, 0.30))) + shaped(n, r, 900, 2200, -3.0) * lfo(n, 2, 0.5, 0.8) * 0.10


def cave_splash():
    n = round(1.1 * SR)
    dry = np.zeros(n)
    splash = spill_splash()
    low = np.interp(np.arange(round(len(splash) * 1.25)) / 1.25, np.arange(len(splash)), splash)
    dry[:min(n, len(low))] = low[:n]
    # The echo is padded to twice the length, so it cannot come round to the front.
    tail = shaped(n, rng("cave_splash"), 150, 1100, -2.0) * decay(n, 0.22) * env(n, 0.02, 0.3)
    wet = np.fft.irfft(np.fft.rfft(dry, 2 * n) * np.fft.rfft(tail, 2 * n), 2 * n)[:n]
    spec = np.fft.rfft(np.concatenate([dry + wet / np.abs(wet).max() * 0.35, np.zeros(n)]))
    f = np.fft.rfftfreq(2 * n, 1 / SR)
    return np.fft.irfft(spec / (1 + (f / 1300) ** 4), 2 * n)[:n]


def halved(x):
    """A loop at half the rate, exact because the loop is periodic."""
    n = len(x)
    return np.fft.irfft(np.fft.rfft(x, axis=0)[:n // 4 + 1], n // 2, axis=0) * 0.5


def write(path, x, loop=False, rate=SR):
    if loop:
        x = halved(x) if rate == SR // 2 else x
        x = x - x.mean(axis=0)
        x = x * 10 ** (LOOP_RMS_DB / 20) / (np.sqrt(np.mean(x * x)) + 1e-12)
    else:
        x = x * env(len(x), 0.002, 0.02)
        x = x * 10 ** (PEAK_DB / 20) / (np.abs(x).max() + 1e-9)
    x = np.clip(x, -0.99, 0.99)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(x.shape[1] if x.ndim == 2 else 1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    return x


SOUNDS = (("spill_splash", spill_splash, False), ("spill_wake", spill_wake, True), ("spill_falls", spill_falls, True),
          ("dam_curtain", dam_curtain, True), ("steam_breath", steam_breath, False),
          ("penstock_vent", penstock_vent, False), ("flood_foam", flood_foam, True),
          ("tube_water", tube_water, True, SR // 2), ("tube_ring", tube_ring, False), ("tube_open", tube_open, False),
          ("headframe_rope", headframe_rope, True), ("headframe_creak", headframe_creak, False),
          ("cave_vent", cave_vent, True), ("ore_trolley", ore_trolley, True), ("lake_lap", lake_lap, True),
          ("sinkhole_breath", sinkhole_breath, True), ("cave_splash", cave_splash, False))


def main(argv):
    out = Path(argv[0])
    out.mkdir(parents=True, exist_ok=True)
    for name, make, loop, *rate in SOUNDS:
        x = write(out / f"{name}.wav", make(), loop, *rate)
        rms = 20 * np.log10(np.sqrt(np.mean(x * x)) + 1e-12)
        peak = 20 * np.log10(np.abs(x).max() + 1e-12)
        print(f"{name}.wav {len(x) / (rate[0] if rate else SR):.2f} s  peak {peak:.1f} dBFS  rms {rms:.1f} dBFS{'  loop' if loop else ''}")


if __name__ == "__main__":
    main(sys.argv[1:])
