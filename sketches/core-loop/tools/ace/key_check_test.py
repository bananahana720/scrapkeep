"""key_check.py on short synthetic stems in every mode the score uses (themes.py MODES): a vamp in its cue's key and
mode reads as a match in scale and tonic, including a D Dorian vamp a major/minor key finder calls G major. Planted:
the vamp a semitone up and a chromatic wash that fits no key each read as a
mismatch, and the run exits 1. The vamp a fifth up or a fourth down shares all but one note with its cue, and its
bass still visits the cue's tonic, a fifth below its own, so it is never a match but may prove only its scale. A cue
with no bass stem, or a bass of white noise, proves only its scale, on a G tonic as on a D one, and the run exits 3;
a run with no stems exits 1. A bass that follows the changes and sits longest off the tonic, under chords in the
cue's key, proves only the scale and is named, never called a mismatch: the relative mode on the same notes reads
the same way, so it too is never a match.
Planted: a silent bass, or one shorter than an analysis window, proves only the scale, and so does a bass stem of
off-key bleed too quiet to read, which must not vote on the scale; a silent or too-short other stem is not read,
never a match, and the run exits 1. check_score.py, given one stem with no bass, says its key fit
proves the scale only, and given a silent or too-short take says its key is not proven. A fit exactly KEY_TIE under
the best, in the hundredths key_offset gives, is not a tie (no GPU)."""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
SCORE = HERE.parents[1] / 'design-v3/score'
sys.path.insert(0, str(SCORE))
import check_score  # noqa: E402
RATE = 22050
# (the cue's tonic as MIDI, bass roots, triads), roots and triad notes in semitones above the tonic.
DORIAN = (38, [0, 0, 5, 5, 0, 0, -2, -2],  # D Dorian, Dm G Dm C: spillway-loop
          [[0, 3, 7], [0, 3, 7], [5, 9, 12], [5, 9, 12], [0, 3, 7], [0, 3, 7], [10, 14, 17], [10, 14, 17]])
VAMPS = {
    'spillway-loop': DORIAN,
    'title-b': (38, [0, -4, -2, 0], [[0, 3, 7], [-4, 0, 3], [-2, 2, 5], [0, 3, 7]]),  # D Aeolian, Dm Bb C Dm
    'dig-loop': (40, [0, 1, 0, -2], [[0, 3, 7], [1, 5, 8], [0, 3, 7], [-2, 1, 5]]),  # E Phrygian, Em F Em Dm
    'highdraft-loop': (43, [0, 2, 0, 7], [[0, 3, 7], [2, 6, 9], [0, 3, 7], [7, 10, 14]]),  # G lydian minor, Gm A Gm Dm
    'title-c': (38, [0, 5, 0, 7], [[0, 4, 7], [5, 9, 12], [0, 4, 7], [7, 11, 14]]),  # D major, D G D A
}


def shifted(vamp, semitones):
    tonic, roots, triads = vamp
    return tonic + semitones, roots, triads


CHROMATIC = (36, list(range(12)), [[i, i + 1, i + 2, i + 6] for i in range(12)])  # every note, no centre
PLANTED = {  # cue: (stems, what they are)
    'roam-spillway': (shifted(DORIAN, 7), 'the D Dorian vamp a fifth up'),
    'camp': (shifted(DORIAN, -5), 'the D Dorian vamp a fourth down'),
    'dig-loop': (DORIAN, "the D Dorian vamp, on E Phrygian's notes"),
    'title-b': (shifted(VAMPS['title-b'], 1), 'its vamp a semitone up'),
    'spillway-loop': (CHROMATIC, 'a chromatic wash that fits no key'),
}
NEAR = ('roam-spillway', 'camp', 'dig-loop')  # a fifth from the cue, or its relative mode: the same notes or all but one


def stems(tonic, roots, triads, seconds=8, step=0.5):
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


def write_stems(work, vamps, bass_of=None, other_of=None):
    """Stems for these cues where key_check.py looks for them. bass_of replaces a cue's bass stem: None leaves it
    out. other_of replaces a cue's other stem."""
    work.mkdir(parents=True)
    for cue, vamp in vamps.items():
        folder = work / 'stems/htdemucs' / f'{cue}-current'
        folder.mkdir(parents=True)
        bass, other = stems(*vamp)
        bass, other = (bass_of or {}).get(cue, bass), (other_of or {}).get(cue, other)
        sf.write(folder / 'other.wav', other, RATE)
        if bass is not None:
            sf.write(folder / 'bass.wav', bass, RATE)
    return subprocess.Popen([sys.executable, '-I', str(HERE / 'key_check.py'), str(work)], stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True)


def key_check(run, vamps):
    """(exit code, {cue: what follows '-> ' on its line}, full output) of one key_check.py run."""
    said, _ = run.communicate()
    verdicts = {}
    for line in said.splitlines():
        cue = next((w for w in line.replace('(', ' ').split() if w in vamps), None)
        if cue and '-> ' in line:
            verdicts[cue] = line.rsplit('-> ', 1)[-1]
    return run.returncode, verdicts, said


def run():
    planted_vamps = {cue: vamp for cue, (vamp, _) in PLANTED.items()}
    bassless_vamps = {cue: VAMPS[cue] for cue in ('title-c', 'title-b', 'highdraft-loop', 'spillway-loop')}
    noise = 0.1 * np.random.RandomState(2).randn(len(stems(*VAMPS['title-b'])[0]))
    silence, short = np.zeros_like(noise), int(0.2 * RATE)
    # chords a semitone off the cue's, 10 dB under QUIET_DB: what is left in a bass stem whose part is all but missing
    bleed = stems(*shifted(DORIAN, 1))[1]
    bleed *= 10 ** ((check_score.QUIET_DB - 10) / 20) / np.sqrt(np.mean(bleed ** 2))
    # a bass that follows the changes and sits on the fourth for six notes in eight, under the cue's own chords
    walking = stems(DORIAN[0], [5, 5, 5, 0, 5, 5, -2, 5], DORIAN[2])[0]
    unread = {  # cue: (bass, other), None keeps the vamp's own stem
        'spillway-loop': (silence, None), 'title-c': (silence, silence),
        'title-b': (stems(*VAMPS['title-b'])[0][:short], None),
        'dig-loop': (None, stems(*VAMPS['dig-loop'])[1][:short]),
    }
    unread_vamps = {cue: VAMPS[cue] for cue in unread}
    with tempfile.TemporaryDirectory(prefix='key-check-') as folder:
        runs = [write_stems(Path(folder) / 'clean', VAMPS), write_stems(Path(folder) / 'planted', planted_vamps),
                write_stems(Path(folder) / 'bassless', bassless_vamps, bass_of={'title-c': None, 'title-b': noise,
                                                                                'highdraft-loop': noise,
                                                                                'spillway-loop': bleed}),
                write_stems(Path(folder) / 'empty', {}),
                write_stems(Path(folder) / 'walking', {'spillway-loop': DORIAN}, bass_of={'spillway-loop': walking}),
                write_stems(Path(folder) / 'unread', unread_vamps,
                            bass_of={c: b for c, (b, _) in unread.items() if b is not None},
                            other_of={c: o for c, (_, o) in unread.items() if o is not None})]
        takes = {'take': stems(*VAMPS['title-c'])[1], 'silent': silence, 'short': stems(*VAMPS['title-c'])[1][:short]}
        score = {}
        for name, take in takes.items():
            sf.write(Path(folder) / f'{name}.wav', take, RATE)
            score[name] = subprocess.run([sys.executable, '-I', str(SCORE / 'check_score.py'),
                                          str(Path(folder) / f'{name}.wav'), 'title-c'], capture_output=True, text=True)
        (clean_code, clean, clean_said), (planted_code, planted, planted_said), \
            (bassless_code, bassless, bassless_said), (empty_code, _, empty_said), \
            (walking_code, walking_got, walking_said), (unread_code, unread_got, unread_said) = [
                key_check(r, v) for r, v in zip(runs, (VAMPS, planted_vamps, bassless_vamps, {}, VAMPS, unread_vamps))]

    def key_of(name):
        lines = score[name].stdout.strip().splitlines()
        return json.loads(lines[-1]) if lines and lines[-1].startswith('{') else {}
    cases = [(f'a {cue} vamp in its own key and mode is a match in scale and tonic',
              clean.get(cue) == 'match: scale and tonic', clean_said) for cue in VAMPS]
    cases.append(('a run of in-key stems exits 0', clean_code == 0, clean_said))
    cases += [(f'planted: {said}, for {cue}, is a mismatch', planted.get(cue, '').startswith('MISMATCH'), planted_said)
              for cue, (_, said) in PLANTED.items() if cue not in NEAR]
    cases += [(f'planted: {said}, for {cue}, is not a match',
               planted.get(cue, '').startswith(('MISMATCH', 'SCALE ONLY')), planted_said)
              for cue, (_, said) in PLANTED.items() if cue in NEAR]
    cases += [
        ('planted: a run with a mismatch exits 1', planted_code == 1, planted_said),
        ('a cue with no bass stem proves only its scale', bassless.get('title-c', '').startswith('SCALE ONLY'),
         bassless_said),
        ('a bass of white noise proves no tonic', bassless.get('title-b', '').startswith('SCALE ONLY'), bassless_said),
        ('a bass of white noise under a G-tonic cue proves no tonic, as under a D-tonic one',
         bassless.get('highdraft-loop', '').startswith('SCALE ONLY'), bassless_said),
        ('planted: a bass stem of off-key bleed too quiet to read proves only the scale',
         bassless.get('spillway-loop', '').startswith('SCALE ONLY') and 'too quiet' in bassless['spillway-loop'],
         bassless_said),
        ('a run that proves only scales exits 3', bassless_code == 3, bassless_said),
        ('a run with no stems exits 1', empty_code == 1, empty_said),
        ('a bass that sits longest on the fourth proves only the scale, and the note is named',
         walking_got.get('spillway-loop', '').startswith('SCALE ONLY') and 'centres on G' in walking_got['spillway-loop']
         and walking_code == 3, walking_said),
        ("check_score.py's JSON says its key fit proves the scale only",
         key_of('take').get('key_proves') == 'scale', score['take'].stdout + score['take'].stderr),
        ('planted: a silent bass stem proves only the scale',
         unread_got.get('spillway-loop', '').startswith('SCALE ONLY') and 'too quiet' in unread_got['spillway-loop'],
         unread_said),
        ('planted: a bass stem shorter than an analysis window proves only the scale',
         unread_got.get('title-b', '').startswith('SCALE ONLY') and 'shorter' in unread_got['title-b'], unread_said),
        ('planted: silent bass and other stems are not read', unread_got.get('title-c', '').startswith('NOT READ'),
         unread_said),
        ('planted: an other stem shorter than an analysis window is not read',
         unread_got.get('dig-loop', '').startswith('NOT READ') and 'Traceback' not in unread_said, unread_said),
        ('planted: a run with a stem it cannot read exits 1', unread_code == 1, unread_said),
    ]
    fits = [round(k / 100, 2) for k in range(35, 96)]  # every fit key_offset can give from MIN_FIT up
    cases.append(('a fit KEY_TIE under the best is not a tie, and one a hundredth closer is',
                  not any(check_score.key_ok(3, round(h + check_score.KEY_TIE, 2), h) for h in fits)
                  and all(check_score.key_ok(3, round(h + check_score.KEY_TIE - 0.01, 2), h) for h in fits), ''))
    for name, what in (('silent', 'a silent take'), ('short', 'a take shorter than an analysis window')):
        said = score[name].stdout + score[name].stderr
        cases.append((f"planted: check_score.py says {what}'s key is not proven and exits 1",
                       key_of(name).get('key_ok') is False and score[name].returncode == 1 and 'Traceback' not in said,
                       said))
    bad = 0
    for label, ok, said in cases:
        print('[%s] %s' % (label, 'PASS' if ok else 'FAIL'))
        bad += 0 if ok else 1
    if bad:
        for name, said in (('clean', clean_said), ('planted', planted_said), ('no bass', bassless_said),
                           ('no stems', empty_said), ('walking bass', walking_said), ('unread', unread_said),
                           *((f'check_score {n}', r.stdout + r.stderr) for n, r in score.items())):
            print(f'{name} run:\n    ' + said.strip().replace('\n', '\n    '))
    print('key_check_test: %s (%d checks)' % ('PASS' if bad == 0 else 'FAIL', len(cases)))
    return bad


if __name__ == '__main__':
    sys.exit(1 if run() else 0)
