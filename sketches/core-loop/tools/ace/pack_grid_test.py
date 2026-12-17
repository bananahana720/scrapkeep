"""pack_grid.py on a synthetic looping pack: a loop cut to whole bars of its stated tempo passes, the same take labelled
at a tempo it does not play at fails (a 16-bar loop labelled 172 that plays at 177.52 holds 16.5 real bars), a loop
whose end sits a third of a beat short fails though its clip alone passes, and a pack without its audio is skipped."""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
RATE = 22050
REAL = 177.52
PRE = 512


def take(bars):
    """A kick on every beat and a snare on the backbeat at REAL BPM, with a pre-roll of PRE silent frames."""
    beat = 60 / REAL
    y = np.zeros(PRE + int((bars * 4 + 1) * beat * RATE))
    hit = int(0.08 * RATE)
    t = np.arange(hit) / RATE
    noise = np.random.RandomState(3)
    for k in range(bars * 4 + 1):
        seg = y[PRE + int(round(k * beat * RATE)):][:hit]
        seg += (0.8 * np.sin(2 * np.pi * 60 * t) * np.exp(-t * 40))[:len(seg)]
        if k % 2:
            seg += (0.3 * noise.randn(hit) * np.exp(-t * 60))[:len(seg)]
    return y


def pack(root, name, bpm, exit_beats, write=True):
    """A one-clip looping pack labelled bpm whose loop runs exit_beats real beats from its entry."""
    folder = root / name
    folder.mkdir()
    beat = int(round(60 / bpm * RATE))
    exit = PRE + int(round(exit_beats * 60 / REAL * RATE))
    files = {s: f'calm.{s}.wav' for s in ('drums', 'bass', 'other')}
    if write:
        y = take(17)[:exit]
        for s, f in files.items():
            sf.write(folder / f, np.stack([y, y], axis=1) * (1.0 if s == 'drums' else 0.0), RATE)
    clip = dict(bpm=bpm, beat=beat, bar=4 * beat, bars=16, entry=PRE, exit=exit, loop=True, loop_offset=PRE,
                loop_to_bar=1, sample_count=exit, files=files)
    (folder / 'manifest.json').write_text(json.dumps(dict(theme=name, rate=RATE, clips=dict(calm=clip))))
    return folder


def run(*folders):
    return subprocess.run([sys.executable, '-I', str(HERE / 'pack_grid.py'), *map(str, folders)], capture_output=True,
                          text=True)


def main():
    failures = 0

    def check(label, ok, said):
        nonlocal failures
        print(f'[{label}] -> {"PASS" if ok else "FAIL"}')
        if not ok:
            failures += 1
            print(said)

    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        r = run(pack(root, 'whole', REAL, 64))
        check('16 real bars at the real tempo pass, clip and loop', r.returncode == 0 and r.stdout.count('PASS') == 2,
              r.stdout + r.stderr)
        r = run(pack(root, 'label', 172.0, 64 * REAL / 172.0))
        check('the same take labelled 172 fails', r.returncode == 1 and 'calm     ' in r.stdout and 'FAIL' in r.stdout,
              r.stdout + r.stderr)
        r = run(pack(root, 'short', REAL, 64 - 1 / 3))
        lines = r.stdout.splitlines()
        check('a loop a third of a beat short fails as it comes round',
              r.returncode == 1 and 'PASS' in lines[0] and 'FAIL' in lines[1], r.stdout + r.stderr)
        r = run(pack(root, 'absent', REAL, 64, write=False))
        check('a pack without its audio is skipped', r.returncode == 0 and 'SKIP' in r.stdout, r.stdout + r.stderr)
    print('pack_grid_test:', 'PASS' if failures == 0 else 'FAIL')
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(main())
