"""Check each core pack's key from its stems against its cue in the score.

    python key_check.py <work>      # <work>/stems/htdemucs/<mix>/{bass,other,vocals}.wav from split.sh

The bass and other stems' pitch-class salience is fitted to the cue's own notes and chords at all 12
transpositions (design-v3/score/check_score.py's key fit), so a modal cue (Dorian, Phrygian, lydian
minor) is judged in its mode, not forced into major or minor. It reports; it never edits a manifest.
Exit 1 if any pack is out of key.
"""
import sys
from pathlib import Path

SKETCH = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(SKETCH / 'design-v3/score'))
import check_score  # noqa: E402
import themes  # noqa: E402
from package_core_packs import PACKS  # noqa: E402

CUE_OF = {pack: row[2] for pack, row in PACKS.items()}


def main():
    work = Path(sys.argv[1])
    ok = True
    for pack, cue in CUE_OF.items():
        folder = work / 'stems/htdemucs' / f'{cue}-current'
        if not (folder / 'other.wav').exists():
            print(f'{pack:16s} no stems yet')
            continue
        other, bass = check_score.load(folder / 'other.wav'), check_score.load(folder / 'bass.wav')
        take = check_score.salience(other) + check_score.salience(bass)
        guide, _ = themes.render(cue, len(other) / check_score.SR + 30)
        offset, best, home = check_score.key_offset(take, check_score.salience(check_score.resample(guide, themes.SR)))
        match = offset == 0 or best - home < check_score.KEY_TIE
        ok &= match
        row = themes.CUES[cue]
        verdict = 'match' if match else f'MISMATCH ({offset:+d} semitones)'
        print(f'{pack:16s} {cue} in {row["tonic"]} {row["mode"]}  fit {home:.2f}, best {best:.2f}  -> {verdict}')
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
