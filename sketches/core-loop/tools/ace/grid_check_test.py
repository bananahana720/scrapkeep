"""grid_check.py on synthetic click tracks, judged in the game's units: a take on its stated tempo passes at the
score's tempos and reads that tempo, a long take that wanders but ends on the grid passes, half-time and
double-time feels pass with a note, a take is judged on its sixteenth notes when they are its steadiest pulse,
and a 16-bar take 0.5 or 1 percent off drifts past the limit and fails.
A take at 2:3, 3:4, 4:5, 3:2, 4:3 or 5:4 of the stated tempo fails, though some of its lines fall on the stated
grid, while a triplet feel stated at double its beat passes. A 2-bar take 3 percent fast never passes; noise,
silence and a constant level fail for want of a pulse, and a 1-bar clip is too short to judge (no GPU)."""
import os
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
RATE = 22050


def clicks(bpm, bars, wander=None, snare=True):
    """A kick on every beat at bpm and a noise snare on the backbeat, for bars of four beats at bpm; wander(t)
    moves each beat by that many seconds."""
    seconds = bars * 4 * 60 / bpm
    y = np.zeros(int(seconds * RATE))
    hit = int(0.08 * RATE)
    t = np.arange(hit) / RATE
    noise = np.random.RandomState(3)
    for k in range(bars * 4):
        at = k * 60 / bpm + (wander(k * 60 / bpm) if wander else 0)
        seg = y[int(round(at * RATE)):][:hit]
        seg += (0.8 * np.sin(2 * np.pi * 60 * t) * np.exp(-t * 40))[:len(seg)]
        if snare and k % 2:
            seg += (0.3 * noise.randn(hit) * np.exp(-t * 60))[:len(seg)]
    return y


def figure(bpm, bars, hits_at):
    """Quiet hats on every sixteenth note and a loud kick on each sixteenth of beat k that hits_at(k) names, for
    bars of four beats at bpm."""
    sixteenth = 60 / bpm / 4
    y = np.zeros(int(bars * 16 * sixteenth * RATE))
    hit = int(0.05 * RATE)
    t = np.arange(hit) / RATE
    hat = 0.05 * np.random.RandomState(4).randn(hit) * np.exp(-t * 200)
    kick = 0.8 * np.sin(2 * np.pi * 60 * t) * np.exp(-t * 40)
    for k in range(bars * 16):
        seg = y[int(round(k * sixteenth * RATE)):][:hit]
        seg += (hat + (kick if k % 4 in hits_at(k // 4) else 0))[:len(seg)]
    return y


def triplets(bpm, bars):
    """A kick on every beat at bpm, a noise snare on the backbeat and quiet hats on every triplet eighth note."""
    third = 60 / bpm / 3
    y = np.zeros(int(bars * 12 * third * RATE))
    hit = int(0.05 * RATE)
    t = np.arange(hit) / RATE
    noise = np.random.RandomState(6)
    hat, snare = 0.08 * noise.randn(hit) * np.exp(-t * 200), 0.3 * noise.randn(hit) * np.exp(-t * 60)
    kick = 0.8 * np.sin(2 * np.pi * 60 * t) * np.exp(-t * 40)
    for k in range(bars * 12):
        seg = y[int(round(k * third * RATE)):][:hit]
        seg += (hat + (kick + (snare if k // 3 % 2 else 0) if k % 3 == 0 else 0))[:len(seg)]
    return y


def grid_check(y, stated_bpm):
    """(exit code, verdict word, tempo read, printed lines)."""
    with tempfile.TemporaryDirectory(prefix='grid-check-') as folder:
        path = Path(folder) / 'take.wav'
        sf.write(path, y, RATE)
        out = subprocess.run([sys.executable, '-I', str(HERE / 'grid_check.py'), str(path), str(stated_bpm)],
                             capture_output=True, text=True)
    said = out.stdout + out.stderr
    tempo = re.search(r'^tempo (\S+) BPM', out.stdout, re.M)
    verdict = out.stdout.strip().splitlines()[-1].split(':')[0] if out.stdout.strip() else ''
    return out.returncode, verdict, float(tempo.group(1)) if tempo else None, said


def run():
    cases = []
    pool = ThreadPoolExecutor(max_workers=min(8, os.cpu_count() or 1))  # each case is its own process

    def case(label, y, stated, ok):
        cases.append((label, ok, pool.submit(grid_check, y, stated)))

    for bpm in (129, 145, 150):
        case(f'an 8-bar take at {bpm} BPM stated at {bpm} passes and reads {bpm}', clicks(bpm, 8), bpm,
             lambda c, v, t, s, bpm=bpm: c == 0 and v == 'PASS' and t is not None and abs(t - bpm) <= 0.1)
    case('a 112-bar take (208 s) that wanders 40 ms either side of the grid and ends on it passes',
         clicks(129, 112, wander=lambda t: 0.04 * np.sin(2 * np.pi * t / 52)), 129,
         lambda c, v, t, s: c == 0 and v == 'PASS')
    case('a half-time feel (kick and snare every other beat) passes with a note naming half the tempo',
         clicks(64.5, 4), 129, lambda c, v, t, s: c == 0 and 'note:' in s and 'half the stated tempo' in s)
    case('a double-time feel (kicks on the eighths, no backbeat) passes with a note naming double the tempo',
         clicks(258, 16, snare=False), 129, lambda c, v, t, s: c == 0 and 'note:' in s and 'double the stated tempo' in s)
    case('a take whose kicks move a sixteenth later halfway through, its sixteenths on the grid throughout, passes',
         figure(129, 32, lambda k: (0,) if k < 64 else (1,)), 129, lambda c, v, t, s: c == 0 and v == 'PASS')
    case('a 2-bar figure of three sixteenths in each beat, on the grid, passes',
         figure(129, 2, lambda k: (0, 1, 2)), 129, lambda c, v, t, s: c == 0 and v == 'PASS')
    case('planted: a 16-bar take 0.5% fast drifts about 150 ms by its end and fails on drift',
         clicks(129 * 1.005, 16), 129, lambda c, v, t, s: c == 1 and v == 'FAIL' and 'drift' in s.splitlines()[-1])
    case('planted: a 16-bar take 1% slow fails', clicks(129 * 0.99, 16), 129, lambda c, v, t, s: c == 1 and v == 'FAIL')
    case('planted: a 2-bar take 3% fast is never passed', clicks(129 * 1.03, 2), 129, lambda c, v, t, s: c in (1, 3))
    case('planted: a take drifting to 131 BPM against a stated 129 fails', clicks(131, 8), 129,
         lambda c, v, t, s: c == 1 and v == 'FAIL')
    case('planted: a 150 BPM take stated at 129 fails', clicks(150, 8), 129, lambda c, v, t, s: c == 1 and v == 'FAIL')
    case('a triplet feel at 86 BPM stated at 172 (a kick on every other stated beat) passes',
         triplets(86, 8), 172, lambda c, v, t, s: c == 0 and v == 'PASS')
    # a take at 172 BPM stated at 129: its triplet eighths fall on 129's sixteenths, three of its beats to four
    for true, stated, bars in ((172, 129, 16), (86, 129, 8), (103.2, 129, 16), (129, 172, 16), (193.5, 129, 16),
                               (161.25, 129, 16)):
        case(f'planted: {bars} bars at {true} BPM stated at {stated} ({true / stated:.3g} of it) fail',
             clicks(true, bars), stated, lambda c, v, t, s: c == 1 and v == 'FAIL')
    case('planted: 16 bars of white noise fail for want of a steady pulse',
         0.3 * np.random.RandomState(5).randn(int(16 * 4 * 60 / 129 * RATE)), 129,
         lambda c, v, t, s: c == 1 and v == 'FAIL' and 'pulse' in s.splitlines()[-1])
    for what, level in (('silence', 0.0), ('a constant level', 0.25)):
        case(f'planted: 16 bars of {what} fail for want of a steady pulse',
             np.full(int(16 * 4 * 60 / 129 * RATE), level), 129,
             lambda c, v, t, s: c == 1 and s.splitlines()[-1].startswith('FAIL: no steady pulse')
             and 'illegal value' not in s)
    case('a 1-bar clip is too short to judge (exit 3)', clicks(129, 1), 129,
         lambda c, v, t, s: c == 3 and v == 'TOO SHORT TO JUDGE')
    bad = 0
    for label, ok, ran in cases:
        code, verdict, tempo, said = ran.result()
        ok = ok(code, verdict, tempo, said)
        print('[%s] %s' % (label, 'PASS' if ok else 'FAIL'))
        if not ok:
            print('    ' + said.strip().replace('\n', '\n    '))
        bad += 0 if ok else 1
    print('grid_check_test: %s (%d checks)' % ('PASS' if bad == 0 else 'FAIL', len(cases)))
    return bad


if __name__ == '__main__':
    sys.exit(1 if run() else 0)
