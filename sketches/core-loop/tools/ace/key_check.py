"""Check each core pack's key from its stems against its cue in the score.

    python key_check.py <work>      # <work>/stems/htdemucs/<cue>-current/{bass,other}.wav from split.sh

Scale: the bass and other stems' pitch-class salience is fitted to the cue's own notes and chords (whole phrases
of its guide spanning GUIDE_SECONDS) at all 12 transpositions (design-v3/score/check_score.py's key fit), so a
modal cue (Dorian, Phrygian, lydian minor) is judged in its mode, not forced into major or minor. The cue's own key
must fit best, or within KEY_TIE of the best, and fit at least MIN_FIT, so a take that fits no key well cannot
pass as a near tie. This proves the notes in use. It cannot tell the cue's key from a relative mode on the same
notes (D Dorian from E Phrygian), and a key a fifth away, one note apart, often fits as well.

Tonic: the bass stem's salience over three whole octaves, C1 to B3, so every pitch class has as many candidates. A
bass whose strongest pitch class stands under BASS_CLEAR times its median one, as white noise does, has no clear
centre and proves only the scale, whatever the cue's tonic. Otherwise the cue's tonic must be at least TONIC_PROVEN
of the bass's strongest pitch class. Below TONIC_MIN of it the bass centres on another note, which the line names:
the take is in another key or a relative mode, or its bass line sits on another note of the cue's own key, and the
stems cannot tell which, so only the scale is proven. In between, or with no bass stem, only the scale is proven.
On the core packs' shipped stems, of the 12 whose scale fits, the bass holds the tonic at 0.97 to 1.00 in 8 and at
0.72 in title_a; roam_spillway's bass centres on A, the fifth, with D at 0.55 (a pitch tracker also puts it on A);
highdraft's and highdraft_crown's are too quiet to read. Moved by rubberband onto the other 11 tonics, the other
10 basses keep their verdict in 95 of 110 cases. All 15 that change go from a match to scale only: 13 are moves
down that take a bass's lowest notes under C1, and 2 leave the tonic at 0.95, a hair under TONIC_PROVEN. Moved a
fifth up or a fourth down against their own cue, 6 of the 20 are mismatches by their scale and 14 prove only the
scale, 7 of those with the bass centred off the tonic. A bass that walks between notes of near-equal weight (the
pilot takes': A, D and C within 0.84 of each other) sits near TONIC_MIN and TONIC_PROVEN, and a small change in
the take can move its verdict.

A stem shorter than one analysis window or quieter than check_score.QUIET_DB is not read: with such an other stem
the cue is "NOT READ", with such a bass stem the scale is fitted to the other stem alone and only the scale is
proven.

Packs that share a cue share its stems and one line, which ends with what was proven: "match: scale and tonic",
"SCALE ONLY: ...", "MISMATCH: ..." or "NOT READ: ...". It reports; it never edits a manifest. Exit 0 when every cue
with stems is proven in scale and tonic, 1 on any mismatch, any cue not read, or when no cue has stems, 3 when none
of those but some cue's tonic is not proven.
"""
import sys
from pathlib import Path

import numpy as np

SKETCH = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(SKETCH / 'design-v3/score'))
import check_score  # noqa: E402
import themes  # noqa: E402
from package_core_packs import PACKS  # noqa: E402

MIN_FIT = 0.35  # the core packs whose scale fits score 0.41 to 0.86; dig-loop's stems fit D Dorian cues 0.26 to 0.32
TONIC_PROVEN, TONIC_MIN, BASS_CLEAR = 0.95, 0.7, 1.25  # white noise 1.04 to 1.08; clean and pilot basses from 1.35
BASS_LOW, BASS_HIGH = 24, 60  # MIDI C1 up to B3
GUIDE_SECONDS = 30  # a two-phrase guide, 5.6 s for roam-spillway, moved its own stems off their key
EXIT = {'match': 0, 'SCALE ONLY': 3, 'MISMATCH': 1, 'NOT READ': 1}


def packs_by_cue():
    cues = {}
    for pack, row in PACKS.items():
        cues.setdefault(row[2], []).append(pack)
    return cues


def guide(cue):
    """The salience of the fewest whole phrases of the cue's guide (themes.render) that span GUIDE_SECONDS."""
    _, chords = themes.counter(cue)
    phrase = 4 * len(chords) * 60 / themes.CUES[cue]['bpm']
    full, _ = themes.render(cue, -(-GUIDE_SECONDS // phrase) * phrase)
    return check_score.salience(check_score.resample(full, themes.SR))


def judge(cue, folder):
    """(verdict, what was measured and proven) for one cue's stems."""
    other = check_score.load(folder / 'other.wav')
    why = check_score.unreadable(other)
    if why:
        return 'NOT READ', f'-> NOT READ: the other stem is {why}'
    bass = check_score.load(folder / 'bass.wav') if (folder / 'bass.wav').exists() else None
    quiet = check_score.unreadable(bass) if bass is not None else None
    take = check_score.salience(other) + (check_score.salience(bass) if bass is not None and not quiet else 0)
    offset, best, home = check_score.key_offset(take, guide(cue))
    said = f'scale fit {home:.2f}, best {best:.2f} at {offset:+d}'
    # every guard asks whether a measure passes, so a measure that is not a number fails it
    if not home >= MIN_FIT:
        return 'MISMATCH', f'{said} -> MISMATCH: the cue\'s key fits under {MIN_FIT}'
    if not check_score.key_ok(offset, best, home):
        return 'MISMATCH', f'{said} -> MISMATCH: the scale sits {offset:+d} semitones from the cue\'s'
    if bass is None:
        return 'SCALE ONLY', f'{said}; no bass stem -> SCALE ONLY: the tonic is not checked'
    if quiet:
        return 'SCALE ONLY', f'{said} -> SCALE ONLY: the bass stem is {quiet}; the tonic is not checked'
    profile = check_score.salience(bass, BASS_LOW, BASS_HIGH)
    tonic, centre = themes.TONIC[themes.CUES[cue]['tonic']] % 12, int(np.argmax(profile))
    with np.errstate(divide='ignore', invalid='ignore'):
        share, clear = profile[tonic] / profile.max(), profile.max() / np.median(profile)
    said += f'; bass on {themes.NAMES[tonic]} {share:.2f} of its strongest note, {themes.NAMES[centre]}'
    if not clear >= BASS_CLEAR:
        return 'SCALE ONLY', f'{said} -> SCALE ONLY: the bass has no clear centre ({clear:.2f} of its median)'
    if not share >= TONIC_MIN:
        return 'SCALE ONLY', f'{said} -> SCALE ONLY: the bass centres on {themes.NAMES[centre]}, not the tonic'
    if not share >= TONIC_PROVEN:
        return 'SCALE ONLY', f'{said} -> SCALE ONLY: the tonic is not proven'
    return 'match', f'{said} -> match: scale and tonic'


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    stems = Path(sys.argv[1]) / 'stems/htdemucs'
    verdicts = []
    for cue, packs in packs_by_cue().items():
        folder = stems / f'{cue}-current'
        row = themes.CUES[cue]
        head = f'{cue} ({", ".join(packs)}) in {row["tonic"]} {row["mode"]}:'
        if not (folder / 'other.wav').exists():
            print(f'{head} no stems yet')
            continue
        verdict, said = judge(cue, folder)
        verdicts.append(verdict)
        print(f'{head} {said}')
    if not verdicts:
        print(f'no stems found: no {stems}/<cue>-current/other.wav for any core cue')
        return 1
    return max((EXIT[v] for v in verdicts), key=lambda code: (code == 1, code == 3))


if __name__ == '__main__':
    sys.exit(main())
