"""recut_real_bars.py on a synthetic take whose bar is one second (240 BPM, first downbeat at 0.05 s), shipped as a
pack cut at 230 BPM: two loops just off its real bars and a one-shot from another take. A run moves each loop onto
the take's real bars (by --bars, onto the bars named), a rerun on its own output changes nothing, and each planted
fault stops it with a plain message and no traceback: an unknown --take, a --take none of whose clips loop, a
--downbeat or --bars that would move a clip already cut at --bpm, --out the --oggs folder, a stem at another sample
rate, a window of the wrong length or outside the shipped audio. A --bars window the clip's own Ogg holds none of is
cut whole from the other clip of the take that holds it, before the clip's own audio or after it. source_state and
source_bars name the same real bars, and a take louder than the summed-stem ceiling comes out under it."""
import hashlib
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from package_music import LOOP_JOIN, PRE_ROLL, RATE, STEMS, cut_clip, encode  # noqa: E402

REAL, LABEL, DOWNBEAT, TAKE = 240.0, 230.0, 0.05, 'tk'
BAR_F = 240 / REAL * RATE
LABEL_BAR = int(round(240 / LABEL * RATE / 4)) * 4


def take():
    """The take's stems: a click on every beat, louder on the downbeat, a low sine, and noise that marks the place."""
    n = int(DOWNBEAT * RATE + 8 * BAR_F)
    drums, t = np.zeros(n), np.arange(400) / RATE
    for k in range(32):
        at = int(round(DOWNBEAT * RATE + k * BAR_F / 4))
        drums[at:at + 400] += (0.9 if k % 4 == 0 else 0.55) * np.sin(2 * np.pi * 80 * t) * np.exp(-t * 60)
    bass = 0.3 * np.sin(2 * np.pi * 55 * np.arange(n) / RATE)
    other = 0.05 * np.random.RandomState(7).randn(n)
    return {s: np.stack([v, v], axis=1) for s, v in zip(STEMS, (drums, bass, other))}


def shipped(root, name='shipped', travel_bar=None):
    """The pack as shipped: calm 700 samples before real bar 3, both clips 2 bars at LABEL, and travel straight after
    calm, or 700 samples before real bar travel_bar when that is given."""
    stems = take()
    folder = root / name / 'p'
    folder.mkdir(parents=True)
    calm_at = int(round(DOWNBEAT * RATE + 2 * BAR_F)) - 700
    travel_at = calm_at + 2 * LABEL_BAR if travel_bar is None else int(round(DOWNBEAT * RATE + (travel_bar - 1) * BAR_F)) - 700
    clips, sources = {}, {}
    for cid, at, gain in (('calm', calm_at, 0.5), ('travel', travel_at, 0.0)):
        files = {s: f'{cid}.{s}.ogg' for s in STEMS}
        cut = {s: cut_clip(v, dict(source_start=at, frames=2 * LABEL_BAR), 0, 1, LABEL_BAR) for s, v in stems.items()}
        for s in STEMS:
            encode(cut[s][0] * 10 ** (gain / 20), folder / files[s])
        clips[cid] = dict(take=TAKE, source_state=f'{TAKE} bars x', source_bars='x', source_start=at, take_start=at,
                          bpm=LABEL, beat=LABEL_BAR // 4, bar=LABEL_BAR, beats_per_bar=4, bars=2, entry=PRE_ROLL,
                          exit=PRE_ROLL + 2 * LABEL_BAR, loop=True, loop_offset=cut['drums'][1], loop_to_bar=1,
                          sample_count=len(cut['drums'][0]), files=files, gain_db=gain)
        sources[cid] = dict(take=TAKE)
    files = {s: f'shot.{s}.ogg' for s in STEMS}
    for s in STEMS:
        encode(stems[s][:PRE_ROLL + RATE], folder / files[s])
    clips['shot'] = dict(take='another', bpm=LABEL, bars=1, entry=PRE_ROLL, loop=False, sample_count=PRE_ROLL + RATE,
                         files=files, gain_db=0.0)
    (folder / 'manifest.json').write_text(json.dumps(dict(theme='p', rate=RATE, clips=clips, sources=sources), indent=1))
    return root / name, stems


def run(oggs, out, *extra, manifests=None, downbeat=DOWNBEAT, take=TAKE):
    cmd = [sys.executable, '-I', str(HERE / 'recut_real_bars.py'), '--oggs', str(oggs), '--manifests',
           str(manifests or oggs), '--out', str(out), '--take', take, '--bpm', str(REAL), '--downbeat', str(downbeat),
           *extra, 'p']
    return subprocess.run(cmd, capture_output=True, text=True)


def hashes(folder):
    return {f.name: hashlib.sha256(f.read_bytes()).hexdigest() for f in sorted(Path(folder).glob('*'))}


def decoded(folder, clip):
    return sum(sf.read(Path(folder) / f, dtype='float64', always_2d=True)[0] for f in clip['files'].values()).mean(axis=1)


def main():
    failures = 0

    def check(label, ok, said=''):
        nonlocal failures
        print(f'[{label}] -> {"PASS" if ok else "FAIL"}')
        if not ok:
            failures += 1
            print(said)

    def stopped(r, *words):
        said = r.stdout + r.stderr
        return r.returncode == 1 and 'Traceback' not in said and all(w in said for w in words)

    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        ship, stems = shipped(root)
        mix = sum(stems.values()).mean(axis=1)

        r = run(ship, root / 'one')
        check('a run re-cuts both loops and copies the one-shot', r.returncode == 0, r.stdout + r.stderr)
        m = json.loads((root / 'one/p/manifest.json').read_text())['clips'] if r.returncode == 0 else {}
        if m:
            starts = {cid: int(round(DOWNBEAT * RATE + k * BAR_F)) for cid, k in (('calm', 2), ('travel', 4))}
            check('each loop starts on the real downbeat nearest its shipped start',
                  all(m[c]['source_start'] == s for c, s in starts.items()), {c: m[c]['source_start'] for c in starts})
            check('the one-shot is copied unchanged', hashes(root / 'one/p')['shot.drums.ogg'] == hashes(ship / 'p')['shot.drums.ogg'])
            c = m['calm']
            y = decoded(root / 'one/p', c)[PRE_ROLL:int(c['exit']) - LOOP_JOIN]
            x = mix[c['source_start']:c['source_start'] + len(y)]
            check('the re-cut calm is the take itself from its new start', np.corrcoef(x, y)[0, 1] > 0.98,
                  f'correlation {np.corrcoef(x, y)[0, 1]:.4f}')
            check('source_state and source_bars name the same real bars',
                  all(re.findall(r'(\d+)-(\d+)$', m[c]['source_state']) == re.findall(r'(\d+)-(\d+)$', m[c]['source_bars'])
                      for c in ('calm', 'travel')), {c: (m[c]['source_state'], m[c]['source_bars']) for c in ('calm', 'travel')})
            check('a take louder than the ceiling comes out under it', m['calm']['measured']['true_peak'] < -2.0,
                  m['calm']['measured'])

        r = run(root / 'one', root / 'two')
        check('a rerun on its own output changes nothing', r.returncode == 0 and hashes(root / 'one/p') == hashes(root / 'two/p'),
              r.stdout + r.stderr)

        r = run(ship, root / 'take', take='nope')
        check('an unknown --take stops', stopped(r, 'nope'), r.stdout + r.stderr)

        r = run(ship, root / 'oneshots', take='another')
        check('a --take none of whose clips loop stops', stopped(r, 'another', 'loops'), r.stdout + r.stderr)

        r = run(root / 'one', root / 'moved', downbeat=0.3)
        check('a --downbeat that would move a clip already cut at --bpm stops', stopped(r, 'already'), r.stdout + r.stderr)

        r = run(root / 'one', root / 'moved2', '--bars', 'p/calm=4-5')
        check('a --bars that would move a clip already cut at --bpm stops', stopped(r, 'already'), r.stdout + r.stderr)

        before = hashes(ship / 'p')
        r = run(ship, ship)
        check('--out the --oggs folder is refused and nothing is written', stopped(r, '--out') and hashes(ship / 'p') == before,
              r.stdout + r.stderr)

        r = run(ship, root / 'window', '--bars', 'p/calm=4-5')
        w = json.loads((root / 'window/p/manifest.json').read_text())['clips'] if r.returncode == 0 else {}
        check('--bars cuts the clip from the real bars it names', bool(w) and w['calm']['source_bars'] == '4-5'
              and w['calm']['source_start'] == int(round(DOWNBEAT * RATE + 3 * BAR_F)), r.stdout + r.stderr)
        for label, bars in (('a window of the wrong length', 'p/calm=4-6'), ('a window outside the shipped audio', 'p/travel=7-8'),
                            ('a window on a clip this run does not re-cut', 'p/shot=1-2'), ('a window on no clip', 'p/nope=1-2')):
            r = run(ship, root / 'bad', '--bars', bars)
            check(f'{label} stops', stopped(r, bars.split('=')[0]), r.stdout + r.stderr)

        apart, _ = shipped(root, 'apart', travel_bar=6)
        for cid, first, donor, where in (('travel', 3, 'p/calm', 'before'), ('calm', 6, 'p/travel', 'after')):
            out = root / f'apart_{cid}'
            r = run(apart, out, '--bars', f'p/{cid}={first}-{first + 1}')
            a = json.loads((out / 'p/manifest.json').read_text()) if r.returncode == 0 else {}
            ok = bool(a) and a['clips'][cid]['source_bars'] == f'{first}-{first + 1}'
            if ok:
                c = a['clips'][cid]
                y = decoded(out / 'p', c)[PRE_ROLL:int(c['exit']) - LOOP_JOIN]
                x = mix[c['source_start']:c['source_start'] + len(y)]
                ok = (c['source_start'] == int(round(DOWNBEAT * RATE + (first - 1) * BAR_F))
                      and [s['clip'] for s in a['sources'][cid]['recut']['stitched']] == [donor]
                      and np.corrcoef(x, y)[0, 1] > 0.98)
            check(f'--bars on real bars {where} all the clip\'s own audio cuts them whole from the other clip', ok,
                  r.stdout + r.stderr)

        rated = root / 'rated'
        subprocess.run(['cp', '-r', str(ship), str(rated)], check=True)
        bass = rated / 'p/calm.bass.ogg'
        pcm = sf.read(bass, dtype='float64', always_2d=True)[0]
        sf.write(bass, pcm, 48000, format='OGG', subtype='VORBIS')
        r = run(rated, root / 'rate')
        check('a stem at another sample rate stops', stopped(r, '48000'), r.stdout + r.stderr)
    print('recut_real_bars_test:', 'PASS' if failures == 0 else 'FAIL')
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(main())
