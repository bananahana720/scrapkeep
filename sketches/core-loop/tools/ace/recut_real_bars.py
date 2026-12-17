"""Re-cut a take's looping clips onto the take's real bars, from the packs' own shipped Oggs.

    python -I recut_real_bars.py --oggs <dir holding <pack>/*.ogg> --out <dir> --take <take> \
        --bpm <real tempo> --downbeat <seconds> [--bars <pack>/<clip>=<first>-<last>] ... <pack> [<pack> ...]

package_core_packs.py cut each roaming clip on the tempo it was told, not the one the take plays at, so a clip
labelled 172 BPM from a take that plays at 177.52 holds about 16.5 real bars in its 16, starts off the beat, and wraps
mid-bar. The stems it was cut from are gone; the shipped Oggs are the only copy. This re-cuts every looping clip of
the take from those Oggs: the same take, with no stretch and no re-render. --downbeat is any real downbeat of the take,
in seconds from its start (read from its phrase map), and --bpm its measured tempo.

Each clip keeps its bar count and moves to the take's nearest real downbeat whose bars the shipped audio holds, or
to the real bars --bars names for it (counted from 1, as source_bars and source_state count them). The audio comes
from the clip's own Ogg where that Ogg holds it, and from another clip of the same take where it does not, joined to
it with a 10 ms crossfade inside the stretch both hold (the same stems, so the join is inaudible); real bars its own
Ogg holds none of come whole from the other clip.
Each Ogg is first divided by its clip's gain_db; the re-cut clip gets its own gain back, the summed-stem limiter
of package_core_packs.py (it pulls Vorbis decode overshoots back under -3 dBFS, so it changes samples and stays),
the loop join of package_music.cut_clip and the same Ogg encode. Every other clip's Oggs are copied unchanged, and so
is a clip already labelled --bpm that already starts where this run would put it, so a rerun on the tool's own output
changes nothing; one this run would move stops it instead (re-cut from the manifests the shipped Oggs were cut with).
The manifests are read from --manifests (assets/music_ace by default) and must be the ones the shipped Oggs were cut
with; each Ogg's length and sample rate are checked against its manifest. The new manifests are written beside the
new Oggs, in --out, which may not be the --oggs folder.
"""
import argparse
import hashlib
import json
import re
import shutil
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
from package_core_packs import limit, lufs_tp
from package_music import LOOP_JOIN, PRE_ROLL, RATE, STEMS, cut_clip, encode

PACKS = Path(__file__).resolve().parents[2] / 'assets/music_ace'
XFADE = 441


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


class Piece:
    """One shipped clip of the take, as unity-gain stems placed on the take's timeline."""

    def __init__(self, oggs, pack, cid, clip):
        self.name = f'{pack}/{cid}'
        self.files = {s: oggs / pack / clip['files'][s] for s in STEMS}
        unity = 10 ** (-float(clip['gain_db']) / 20)
        self.stems = {}
        for s, f in self.files.items():
            pcm, rate = sf.read(f, dtype='float64', always_2d=True)
            if rate != RATE:
                raise SystemExit(f'{f}: {rate} Hz, the packs are {RATE} Hz: it cannot be cut with them')
            self.stems[s] = pcm * unity
        frames = {len(v) for v in self.stems.values()}
        if frames != {int(clip['sample_count'])}:
            raise SystemExit(f'{self.name}: the Oggs hold {sorted(frames)} frames, the manifest {clip["sample_count"]}: '
                             'they were not cut with this manifest (give --manifests the ones they were)')
        self.at = int(clip['source_start']) - int(clip['entry'])  # take sample of the Ogg's first sample
        tail = LOOP_JOIN if clip['loop'] else 0  # a loop's last frames are baked into its join
        self.lo, self.hi = self.at, self.at + int(clip['sample_count']) - tail

    def covers(self, lo, hi):
        return self.lo <= lo and hi <= self.hi

    def read(self, stem, lo, hi):
        return self.stems[stem][lo - self.at:hi - self.at]


def compose(own, others, lo, hi):
    """The take's stems over [lo, hi): own's audio where it holds it, one other piece for any head or tail it lacks,
    crossfaded linearly over XFADE frames inside the stretch both hold; all of it from one other piece when own holds
    less than a crossfade of it. (stems, the stitches made)."""
    if min(hi, own.hi) - max(lo, own.lo) < XFADE:
        whole = next((p for p in others if p.covers(lo, hi)), None)
        if whole is None:
            return None, None
        return {s: whole.read(s, lo, hi) for s in STEMS}, [dict(clip=whole.name, take_samples=[lo, hi])]
    head = next((p for p in others if p.covers(lo, min(hi, own.lo + XFADE))), None) if lo < own.lo else None
    tail = next((p for p in others if p.covers(max(lo, own.hi - XFADE), hi)), None) if hi > own.hi else None
    if (lo < own.lo and head is None) or (hi > own.hi and tail is None):
        return None, None
    ramp = np.linspace(0.0, 1.0, XFADE)[:, None]
    out, stitches = {}, []
    for s in STEMS:
        x = np.zeros((hi - lo, 2))
        a, b = max(lo, own.lo), min(hi, own.hi)
        x[a - lo:b - lo] = own.read(s, a, b)
        if head is not None:
            x[:own.lo - lo] = head.read(s, lo, own.lo)
            j = own.lo - lo
            x[j:j + XFADE] = head.read(s, own.lo, own.lo + XFADE) * (1 - ramp) + x[j:j + XFADE] * ramp
        if tail is not None:
            j = own.hi - XFADE - lo
            x[j:j + XFADE] = x[j:j + XFADE] * (1 - ramp) + tail.read(s, own.hi - XFADE, own.hi) * ramp
            x[own.hi - lo:] = tail.read(s, own.hi, hi)
        out[s] = x
    if head is not None:
        stitches.append(dict(clip=head.name, take_samples=[lo, own.lo + XFADE]))
    if tail is not None:
        stitches.append(dict(clip=tail.name, take_samples=[own.hi - XFADE, hi]))
    return out, stitches


def real_bar(bpm):
    """A real bar of the take in frames, and the whole frames a manifest states for it (four whole-frame beats)."""
    bar_f = 240 / bpm * RATE
    return bar_f, int(round(bar_f / 4)) * 4


def downbeat_at(k, bpm, downbeat):
    """The take sample of real bar k + 1."""
    return int(round(downbeat * RATE + k * real_bar(bpm)[0]))


def nearest(clip, bpm, downbeat):
    """How many real bars after the first downbeat the clip starts today, as a fraction."""
    return (int(clip['source_start']) - downbeat * RATE) / real_bar(bpm)[0]


def recut(clip, own, others, bpm, downbeat, window=None):
    """The clip moved onto real bars of the take: the bars window names, else the nearest real downbeat whose bars the
    shipped audio holds. (k, start, bar, stems, stitches), with the clip starting on real bar k + 1."""
    bar = real_bar(bpm)[1]
    frames = int(clip['bars']) * bar
    k0 = nearest(clip, bpm, downbeat)
    ks = [window[0] - 1] if window else sorted(range(int(k0) - 2, int(k0) + 3), key=lambda k: abs(k - k0))
    for k in ks:
        start = downbeat_at(k, bpm, downbeat)
        stems, stitches = compose(own, others, start - PRE_ROLL, start + frames)
        if stems is not None:
            return k, start, bar, stems, stitches
    if window:
        raise SystemExit(f'--bars {own.name}={window[0]}-{window[1]}: the shipped Oggs of this take do not hold those '
                         'real bars and their pre-roll')
    raise SystemExit(f'{own.name}: no real downbeat near {clip["source_start"]} has its bars in the shipped audio')


def window_arg(text):
    """--bars <pack>/<clip>=<first>-<last> as ((pack, clip), (first, last))."""
    m = re.fullmatch(r'([^/=]+)/([^/=]+)=(\d+)-(\d+)', text)
    if not m or int(m[3]) < 1 or int(m[4]) < int(m[3]):
        raise argparse.ArgumentTypeError(f'{text}: write <pack>/<clip>=<first>-<last>, real bars counted from 1')
    return (m[1], m[2]), (int(m[3]), int(m[4]))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--oggs', type=Path, required=True, help='folder holding <pack>/*.ogg as shipped')
    ap.add_argument('--manifests', type=Path, default=PACKS, help='folder holding <pack>/manifest.json those Oggs were cut with')
    ap.add_argument('--out', type=Path, required=True)
    ap.add_argument('--take', required=True, help='the take whose looping clips are re-cut')
    ap.add_argument('--bpm', type=float, required=True, help="the take's measured tempo")
    ap.add_argument('--downbeat', type=float, required=True, help='a real downbeat of the take, in seconds')
    ap.add_argument('--bars', type=window_arg, action='append', default=[], metavar='PACK/CLIP=FIRST-LAST',
                    help='cut that clip from these real bars of the take, counted from 1 (repeatable)')
    ap.add_argument('packs', nargs='+')
    args = ap.parse_args()
    if args.out.resolve() == args.oggs.resolve():
        raise SystemExit(f'--out is the --oggs folder ({args.oggs}): the re-cut would write over the Oggs it reads. '
                         'Give --out a folder of its own.')
    windows = dict(args.bars)
    manifests = {p: json.loads((args.manifests / p / 'manifest.json').read_text()) for p in args.packs}
    for p, m in manifests.items():
        if int(m.get('rate', RATE)) != RATE:
            raise SystemExit(f'{p}: its manifest is at {m["rate"]} Hz, this tool cuts at {RATE} Hz')
    held = [(p, cid) for p, m in manifests.items() for cid, c in m['clips'].items() if c.get('take') == args.take]
    if not held:
        takes = sorted({c['take'] for m in manifests.values() for c in m['clips'].values() if 'take' in c})
        raise SystemExit(f'no clip of {", ".join(args.packs)} is cut from take {args.take!r}; their takes are '
                         f'{", ".join(takes)}')
    if not any(manifests[p]['clips'][cid]['loop'] for p, cid in held):
        raise SystemExit(f'no clip of take {args.take!r} in {", ".join(args.packs)} loops, so this run would re-cut '
                         'nothing')
    pieces = {(p, cid): Piece(args.oggs, p, cid, manifests[p]['clips'][cid]) for p, cid in held}
    for (pack, cid), (first, last) in windows.items():
        if (pack, cid) not in pieces or not manifests[pack]['clips'][cid]['loop']:
            raise SystemExit(f'--bars {pack}/{cid}: no looping clip of take {args.take} by that name in '
                             f'{", ".join(args.packs)}, so nothing to cut from those bars')
        if last - first + 1 != int(manifests[pack]['clips'][cid]['bars']):
            raise SystemExit(f'--bars {pack}/{cid}={first}-{last} names {last - first + 1} real bars; the clip holds '
                             f'{manifests[pack]["clips"][cid]["bars"]}')
    for pack, m in manifests.items():
        folder = args.out / pack
        folder.mkdir(parents=True, exist_ok=True)
        for cid, c in m['clips'].items():
            window = windows.get((pack, cid))
            ours = (pack, cid) in pieces and c['loop']
            done = ours and float(c['bpm']) == round(args.bpm, 2)
            if done:
                start = downbeat_at(window[0] - 1 if window else round(nearest(c, args.bpm, args.downbeat)),
                                    args.bpm, args.downbeat)
                if start != int(c['source_start']):
                    raise SystemExit(f'{pack}/{cid} is already cut at {c["bpm"]} BPM, from take sample '
                                     f'{c["source_start"]}; this --downbeat{" and --bars" if window else ""} would start '
                                     f'it at {start}, and a clip already cut at --bpm is not cut again. Re-cut from the '
                                     'manifests the shipped Oggs were cut with.')
            if not ours or done:
                for f in c['files'].values():
                    shutil.copyfile(args.oggs / pack / f, folder / f)
                continue
            if c['loop_to_bar'] != 1:
                raise SystemExit(f'{pack}/{cid}: loops to bar {c["loop_to_bar"]}; only whole-clip loops are re-cut')
            own = pieces[(pack, cid)]
            others = sorted((p for p in pieces.values() if p is not own), key=lambda p: (p.name.split('/')[0] != pack))
            k, start, bar, stems, stitches = recut(c, own, others, args.bpm, args.downbeat, window)
            frames = int(c['bars']) * bar
            take = {s: np.zeros((start + frames, 2)) for s in STEMS}
            for s in STEMS:
                take[s][start - PRE_ROLL:] = stems[s]
            cut = {s: cut_clip(take[s], dict(source_start=start, frames=frames), 0, 1, bar) for s in STEMS}
            pcm = limit({s: v[0] * 10 ** (float(c['gain_db']) / 20) for s, v in cut.items()})
            lufs, peak = lufs_tp(pcm)
            for s in STEMS:
                encode(pcm[s], folder / c['files'][s])
            c.update(source_state=f'{args.take} real bars {k + 1}-{k + int(c["bars"])}',
                     source_bars=f'{k + 1}-{k + int(c["bars"])}', source_start=start, take_start=start,
                     bpm=round(args.bpm, 2), beat=bar // 4, bar=bar, exit=PRE_ROLL + frames,
                     loop_offset=cut['drums'][1], sample_count=len(pcm['drums']), grid_snap_ms=0.0,
                     measured=dict(lufs=lufs, true_peak=peak, note='summed stems before Ogg encode'))
            src = m['sources'][cid]
            src.update(tempo_read=round(args.bpm, 2),
                       timing=f'real downbeat of the take ({args.downbeat:.4f} s + whole bars at {args.bpm} BPM), '
                              'read from its phrase map and the drums of the whole take',
                       recut=dict(tool='tools/ace/recut_real_bars.py', moved_ms=round((start - own.at - PRE_ROLL) / RATE * 1000, 1),
                                  shipped={f.name: sha(f) for f in own.files.values()}, stitched=stitches))
            print(f'{pack}/{cid}: real bars {k + 1}-{k + int(c["bars"])} from {start} '
                  f'(moved {(start - own.at - PRE_ROLL) / RATE * 1000:+.1f} ms), bar {bar}, {len(pcm["drums"])} frames, '
                  f'{lufs:.2f} LUFS {peak:.2f} dBFS, stitched {[x["clip"] for x in stitches]}', flush=True)
        (folder / 'manifest.json').write_text(json.dumps(m, indent=1) + '\n')


if __name__ == '__main__':
    sys.exit(main())
