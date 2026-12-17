"""cut_layers.py rerun into a layers folder keeps the rows it does not cut: a manifest.json that holds another tool's
row (mind_quote.py writes music_layer_mind_quote_spillway beside the crown's) comes back with that row unchanged and
the crown's four rows cut from a synthetic highdraft_crown pack; a folder with no manifest gets the four rows."""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
RATE, ENTRY, BAR, BARS = 44100, 4096, 11025, 4
CROWN = ('music_layer_crown_hoodoos', 'music_layer_crown_alcove', 'music_layer_crown_toppled', 'music_layer_crown_ramp')
OTHER = {'music_layer_mind_quote_spillway': {'pack': 'spillway', 'clip': 'travel', 'bars': [1, 3], 'seconds': 2.79,
                                             'lufs': -16.0, 'true_peak': -2.5}}


def pack(root):
    """highdraft_crown with the four clips cut_layers.py reads, each BARS bars of a tone and noise per stem."""
    folder = root / 'packs' / 'highdraft_crown'
    folder.mkdir(parents=True)
    n = ENTRY + BARS * BAR
    noise = np.random.RandomState(5)
    clips = {}
    for cid in ('travel', 'calm', 'drop', 'build'):
        files = {s: f'{cid}.{s}.wav' for s in ('drums', 'bass', 'other')}
        for k, f in enumerate(files.values()):
            y = 0.1 * np.sin(2 * np.pi * (110 * (k + 1)) * np.arange(n) / RATE) + 0.05 * noise.randn(n)
            sf.write(folder / f, np.stack([y, y], axis=1), RATE)
        clips[cid] = dict(files=files, bar=BAR, beat=BAR // 4, bars=BARS, entry=ENTRY, exit=n)
    (folder / 'manifest.json').write_text(json.dumps(dict(theme='highdraft_crown', clips=clips)))
    return root / 'packs'


def run(packs, out):
    return subprocess.run([sys.executable, '-I', str(HERE / 'cut_layers.py'), '--packs', str(packs), '--out', str(out)],
                          capture_output=True, text=True)


def main():
    failures = 0

    def check(label, ok, said=''):
        nonlocal failures
        print(f'[{label}] -> {"PASS" if ok else "FAIL"}')
        if not ok:
            failures += 1
            print(said)

    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        packs = pack(root)
        out = root / 'layers'
        out.mkdir()
        (out / 'manifest.json').write_text(json.dumps(OTHER, indent=1) + '\n')
        r = run(packs, out)
        m = json.loads((out / 'manifest.json').read_text()) if r.returncode == 0 else {}
        check('a rerun into a layers folder cuts the crown rows', r.returncode == 0 and all(k in m for k in CROWN)
              and all((out / f'{k}.wav').exists() for k in CROWN), r.stdout + r.stderr)
        check("it keeps another tool's row unchanged", m.get('music_layer_mind_quote_spillway') == OTHER[
            'music_layer_mind_quote_spillway'], json.dumps(m, indent=1))
        fresh = root / 'fresh'
        r = run(packs, fresh)
        m = json.loads((fresh / 'manifest.json').read_text()) if r.returncode == 0 else {}
        check('a folder with no manifest gets the four crown rows', sorted(m) == sorted(CROWN), r.stdout + r.stderr)
    print('cut_layers_test:', 'PASS' if failures == 0 else 'FAIL')
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(main())
