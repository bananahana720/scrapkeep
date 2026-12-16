"""grid_check.py on synthetic click tracks: a take on its stated tempo passes at the score's tempos (129, 145,
150 BPM) and reports that tempo as the strongest; a take drifting off its stated tempo, or at another tempo
altogether, fails with exit 1 (no GPU)."""
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
RATE = 44100


def clicks(bpm, seconds=40):
    """A kick on every beat and a noise snare on the backbeat."""
    y = np.zeros(int(seconds * RATE))
    hit = int(0.08 * RATE)
    t = np.arange(hit) / RATE
    for k in range(int((seconds - 0.2) * bpm / 60) + 1):
        start = int(round(k * 60 / bpm * RATE))
        y[start:start + hit] += 0.8 * np.sin(2 * np.pi * 60 * t) * np.exp(-t * 40)
        if k % 2:
            y[start:start + hit] += 0.3 * np.random.RandomState(k).randn(hit) * np.exp(-t * 60)
    return y


def grid_check(take_bpm, stated_bpm):
    with tempfile.TemporaryDirectory(prefix='grid-check-') as folder:
        path = Path(folder) / 'take.wav'
        sf.write(path, clicks(take_bpm), RATE)
        out = subprocess.run([sys.executable, '-I', str(HERE / 'grid_check.py'), str(path), str(stated_bpm)],
                             capture_output=True, text=True)
    best = re.search(r'^best (\S+)', out.stdout, re.M)
    return out.returncode, float(best.group(1)) if best else None, out.stdout + out.stderr


def run():
    cases = []
    for bpm in (129, 145, 150):
        code, best, said = grid_check(bpm, bpm)
        cases.append((f'a {bpm} BPM take stated at {bpm} passes and reads {bpm}',
                      code == 0 and best is not None and abs(best - bpm) <= 0.5, said))
    code, _, said = grid_check(131, 129)
    cases.append(('planted: a take drifting to 131 BPM against a stated 129 fails', code == 1, said))
    code, _, said = grid_check(150, 129)
    cases.append(('planted: a 150 BPM take stated at 129 fails', code == 1, said))
    bad = 0
    for label, ok, said in cases:
        print('[%s] %s' % (label, 'PASS' if ok else 'FAIL'))
        if not ok:
            print('    ' + said.strip().replace('\n', '\n    '))
        bad += 0 if ok else 1
    print('grid_check_test: %s (%d checks)' % ('PASS' if bad == 0 else 'FAIL', len(cases)))
    return bad


if __name__ == '__main__':
    sys.exit(1 if run() else 0)
