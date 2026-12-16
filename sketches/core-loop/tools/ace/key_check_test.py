"""key_check.py on synthetic stems in every mode the score uses (themes.py MODES): a vamp in its cue's key and
mode reads as a match, including a D Dorian vamp a major/minor key finder calls G major; the same vamp a
semitone up reads as a mismatch, and the run exits 1 (no GPU)."""
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
RATE = 44100
# pack: (its cue's tonic as MIDI, bass roots, triads), roots and triad notes in semitones above the tonic.
VAMPS = {
    'spillway': (38, [0, 0, 5, 5, 0, 0, -2, -2],  # D Dorian, Dm G Dm C: spillway-loop
                 [[0, 3, 7], [0, 3, 7], [5, 9, 12], [5, 9, 12], [0, 3, 7], [0, 3, 7], [10, 14, 17], [10, 14, 17]]),
    'title_b': (38, [0, -4, -2, 0], [[0, 3, 7], [-4, 0, 3], [-2, 2, 5], [0, 3, 7]]),  # D Aeolian, Dm Bb C Dm
    'dig_upper': (40, [0, 1, 0, -2], [[0, 3, 7], [1, 5, 8], [0, 3, 7], [-2, 1, 5]]),  # E Phrygian, Em F Em Dm
    'highdraft': (43, [0, 2, 0, 7], [[0, 3, 7], [2, 6, 9], [0, 3, 7], [7, 10, 14]]),  # G lydian minor, Gm A Gm Dm
    'title_c': (38, [0, 5, 0, 7], [[0, 4, 7], [5, 9, 12], [0, 4, 7], [7, 11, 14]]),  # D major, D G D A
}
CUE = {'spillway': 'spillway-loop', 'title_b': 'title-b', 'dig_upper': 'dig-loop', 'highdraft': 'highdraft-loop',
       'title_c': 'title-c', 'camp': 'camp'}


def stems(tonic, roots, triads, seconds=60, step=0.5):
    """Bass and chord stems, one decaying note or triad every half second."""
    n = int(seconds * RATE)
    bass, other = np.zeros(n), np.zeros(n)
    hz = lambda m: 440 * 2 ** ((m - 69) / 12)  # noqa: E731
    for i in range(int(seconds / step)):
        start = int(i * step * RATE)
        t = np.arange(min(n - start, int(step * RATE))) / RATE
        env = np.exp(-t * 3)
        bass[start:start + len(t)] += 0.4 * env * np.sin(2 * np.pi * hz(tonic + roots[i % len(roots)]) * t)
        for m in triads[i % len(triads)]:
            other[start:start + len(t)] += 0.15 * env * np.sin(2 * np.pi * hz(tonic + 12 + m) * t)
    return bass, other


def key_check(work, vamps):
    for pack, (tonic, roots, triads) in vamps.items():
        folder = work / 'stems/htdemucs' / f'{CUE[pack]}-current'
        folder.mkdir(parents=True)
        bass, other = stems(tonic, roots, triads)
        sf.write(folder / 'bass.wav', bass, RATE)
        sf.write(folder / 'other.wav', other, RATE)
    out = subprocess.run([sys.executable, '-I', str(HERE / 'key_check.py'), str(work)], capture_output=True, text=True)
    verdicts = {line.split()[0]: line.rsplit('-> ', 1)[-1].split()[0] for line in out.stdout.splitlines() if '-> ' in line}
    return out.returncode, verdicts, out.stdout + out.stderr


def run():
    with tempfile.TemporaryDirectory(prefix='key-check-') as folder:
        clean_code, clean, clean_said = key_check(Path(folder) / 'clean', VAMPS)
        tonic, roots, triads = VAMPS['spillway']
        planted_code, planted, planted_said = key_check(Path(folder) / 'planted', {'camp': (tonic + 1, roots, triads)})
    cases = [(f'a {CUE[pack]} vamp in its own key and mode is a match', clean.get(pack) == 'match', clean_said)
             for pack in VAMPS]
    cases += [
        ('a run of in-key stems exits 0', clean_code == 0, clean_said),
        ('planted: the D Dorian vamp a semitone up, for D Dorian camp, is a mismatch',
         planted.get('camp') == 'MISMATCH', planted_said),
        ('planted: a run with a mismatch exits 1', planted_code == 1, planted_said),
    ]
    bad = 0
    for label, ok, said in cases:
        print('[%s] %s' % (label, 'PASS' if ok else 'FAIL'))
        bad += 0 if ok else 1
    if bad:
        print('clean run:\n    ' + clean_said.strip().replace('\n', '\n    '))
        print('planted run:\n    ' + planted_said.strip().replace('\n', '\n    '))
    print('key_check_test: %s (%d checks)' % ('PASS' if bad == 0 else 'FAIL', len(cases)))
    return bad


if __name__ == '__main__':
    sys.exit(1 if run() else 0)
