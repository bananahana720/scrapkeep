"""Does a take sit on its stated tempo grid?

    python grid_check.py <file> <bpm>

What it proves: that the take's beats stay within MAX_DRIFT_MS of the stated tempo's grid from its start to its
end, and that its tempo is within MAX_TEMPO_ERR of the stated one, each with its uncertainty: two standard errors of
the line through this clip's own beats. That bar says how well the clip's line is measured, not where a longer take
whose timing wanders would go next: on click tracks with beats moved at random it held the clip's own line in 89 to
100 percent of runs, and the tempo they were played to in 55 to 95 percent (fewest when the timing wanders).
It does not prove that the take starts on a downbeat or that its bars are where the score puts them.

How: the onset strength (spectral flux) is read a bar (four stated beats) at a time, one beat apart. In each bar its
phase against the stated beat says how far the take's pulse sits from the grid there. One line through those
offsets, fitted to the bars' phases as a whole so that a bar with no clear pulse cannot add a skipped beat, gives
the tempo error (its slope) and the drift by the end of the take. The same is done at half the stated beat, at it,
and at its eighth and sixteenth notes; the one whose line leaves the steadiest pulse over the whole take is judged.
Half-time and double-time feels sit on the stated grid and pass, with a note when the strongest of the half, stated
and double pulses is not the stated one.
Then the stated beat itself is weighed against the tempos a simple ratio from it (2:3, 3:4, 4:5, 5:4, 4:3), whose
lines partly fall on the stated grid: three beats at 172 BPM span four at 129, so 172's triplet eighths sit on 129's
sixteenth notes. Each tempo's pulse is summed over its own lines, leaving out the lines both share: for the stated
tempo its half note, half-note triplet, beat, eighth, triplet eighth and sixteenth; for the rival its beat, eighth,
triplet eighth and sixteenth, less those that fall on the stated half beat. The take fails when the rival's lines
hold a steady pulse (MIN_PULSE) and outweigh the stated tempo's.

Limits: MAX_DRIFT_MS, about a 32nd note at the score's tempos, so a looping clip's downbeat comes back within a
flam of the game's grid and a transition cut on the stated bar lands on the take's beat. MAX_TEMPO_ERR, so a short
clip speaks for the take it was cut from: a take 1 percent off drifts 74 ms within four bars at 129 BPM.
MIN_PULSE: the pulse along the fitted line, in units of what white noise scores (about 1). Below it there is no
steady pulse to judge: white and brown noise stay under 10. Hits at random times can score up to about 45, and
fail instead because their bars' phases do not fall on one line.

Blind spots: a take that sounds the same at two tempos passes at either: even hits 516 times a minute are both
129's sixteenths and 172's triplet eighths. Double, half and four times the stated tempo are feels, not faults.
At 3:2 none of the take's lines falls on a pulse the stated grid is judged on, so it fails on tempo error or for
want of a pulse, as at other ratios (5:3, 6:5 and their inverses were tried). A jump of one whole period of the
judged pulse (a dropped sixteenth note, say) mid-take reads the same as a change of accent pattern and is not seen.
A clip cut from a take up to 1 percent off passes when it is too short to drift MAX_DRIFT_MS; that take's longer
clips fail. Only the line's drift by the end is judged: a take that bows off the grid mid-clip and comes back shows
only as a wider uncertainty, so a 32-bar take 100 ms off at its middle passes and one 150 ms or more off is UNSURE,
never FAIL. Judging the worst drift along the clip instead would fail 16 of the 190 shipped and pilot clips that
pass, whose beats stray over 50 ms from their line for a bar or more.

Exit 0 PASS, 1 FAIL (off the grid beyond the uncertainty, or no steady pulse), 3 TOO SHORT TO JUDGE (fewer than
MIN_BEATS beats) or UNSURE (the uncertainty straddles a limit: judge the whole take), 2 usage.
"""
import sys
from fractions import Fraction

import numpy as np
import soundfile as sf

MAX_DRIFT_MS, MAX_TEMPO_ERR, MIN_PULSE, MIN_BEATS = 50.0, 0.01, 20.0, 8
N, HOP = 1024, 128  # onset frames: 23 ms at 44.1 kHz, every 2.9 ms
BAR, SEARCH = 4, 0.15  # beats per window; tempo error searched either way
LEVELS = {0.5: 'half-note', 1.0: 'beat', 2.0: 'eighth-note', 4.0: 'sixteenth-note'}  # pulses per stated beat
FEELS = {0.5: 'half', 1.0: 'stated', 2.0: 'double'}  # the levels a take's feel is read from
# the stated tempo's lines as multiples of its beat, and the rival tempos as multiples of it; each line is looked for
# within NEAR of where it should be, so a take whose tempo is in limits reads its lines
OWN = tuple(Fraction(m) for m in ('1/2', '1', '3/2', '2', '3', '4'))
RIVALS = tuple(Fraction(r) for r in ('2/3', '3/4', '4/5', '5/4', '4/3'))
NEAR = 2 * MAX_TEMPO_ERR


def onset_strength(y, sr):
    """Spectral flux (log magnitude, rises only) every HOP samples, and the time of each value in seconds."""
    win = np.hanning(N)
    starts = np.arange(0, max(1, len(y) - N + 1), HOP)
    out, prev = [], None
    for i in range(0, len(starts), 4096):  # in chunks, so a long take never holds every frame at once
        mag = np.log1p(np.abs(np.fft.rfft(np.lib.stride_tricks.sliding_window_view(y, N)[starts[i:i + 4096]] * win)))
        out.append(np.maximum(np.diff(mag if prev is None else np.vstack([prev, mag]), axis=0), 0).sum(axis=1))
        prev = mag[-1:]
    env = np.concatenate(out)
    return env, (np.arange(len(env)) + 1) * HOP / sr + N / 2 / sr


def phasors(env, t, centers, f, search):
    """Each bar's pulse phasor at f Hz, and the slope within +/- search that lines them up best."""
    edges = np.concatenate([[0], np.cumsum(env * np.exp(-2j * np.pi * f * t))])
    half = (centers[1] - centers[0]) * BAR / 2
    lo, hi = np.searchsorted(t, centers - half), np.searchsorted(t, centers + half)
    z = edges[hi] - edges[lo]
    slopes = np.arange(-search, search, 1 / (8 * f * (centers[-1] - centers[0])))
    return z, float(slopes[np.argmax(np.abs(np.exp(2j * np.pi * f * np.outer(slopes, centers)) @ z))])


def pulse_at(env, t, f, slope):
    """The take's pulse at f Hz along a slope, in units of what white noise scores (about 1)."""
    return abs((env * np.exp(-2j * np.pi * f * t * (1 - slope))).sum()) ** 2 / float((env ** 2).sum() + 1e-12)


def fit(env, t, centers, f):
    """The line through the bars' pulse phases at f Hz: (slope, its standard error, pulse along it). An offset is
    how many seconds the take's pulse sits after the grid; the slope is its change per second of take."""
    z, coarse = phasors(env, t, centers, f, SEARCH)
    aligned = z * np.exp(2j * np.pi * f * coarse * centers)
    offset = -np.angle(aligned * np.conj(aligned.sum())) / (2 * np.pi * f)
    power = np.abs(z) ** 2
    w = power / power.mean() if power.any() else np.ones_like(power)  # silence weighs every bar alike
    a = np.stack([np.ones_like(centers), centers - centers.mean()], axis=1)
    coef = np.linalg.lstsq(a * np.sqrt(w)[:, None], offset * np.sqrt(w), rcond=None)[0]
    resid = offset - a @ coef
    # bars overlap by three beats in four, so only about one in BAR is independent
    var = BAR * float((w * resid ** 2).sum()) / max(1, len(offset) - 2) * np.linalg.inv((a * w[:, None]).T @ a)[1, 1]
    slope = coarse + float(coef[1])
    return slope, float(np.sqrt(max(var, 0.0))), pulse_at(env, t, f, slope)


def rival(env, t, centers, beat_hz):
    """The tempo a simple ratio from the stated one whose own lines outweigh the stated tempo's, as (ratio, its
    pulse, the stated tempo's), or None. Neither side counts a line the other's beat also explains."""
    lines = {}

    def line(m):
        if m not in lines:
            lines[m] = pulse_at(env, t, float(m) * beat_hz, phasors(env, t, centers, float(m) * beat_hz, NEAR)[1])
        return lines[m]

    best = None
    for r in RIVALS:
        mine = sum(line(k) for k in OWN if (k / r).denominator != 1)
        theirs = [line(r * k) for k in OWN if k.denominator == 1 and (2 * r * k).denominator != 1]
        if max(theirs) >= MIN_PULSE and sum(theirs) > mine and (best is None or sum(theirs) * best[2] > best[1] * mine):
            best = (r, sum(theirs), mine)
    return best


def judge(y, sr, bpm):
    """The verdict on a mono take against a stated tempo: a dict of what was measured, verdict and reason."""
    seconds, beat = len(y) / sr, 60 / bpm
    beats = seconds / beat
    row = dict(bpm=bpm, beats=beats, seconds=seconds)
    if round(beats, 2) < MIN_BEATS:  # a clip cut to exactly its bars may lose a sample
        return dict(row, verdict="TOO SHORT TO JUDGE", reason=f"{beats:.2f} beats, at least {MIN_BEATS} needed")
    env, t = onset_strength(y, sr)
    env = env - env.mean()
    centers = np.arange(BAR / 2, beats - BAR / 2 + 1e-9, 1.0) * beat
    fits = {level: fit(env, t, centers, level / beat) for level in LEVELS}
    level = max(LEVELS, key=lambda m: fits[m][2])
    feel = max(FEELS, key=lambda m: fits[m][2])
    slope, se, pulse = fits[level]
    err, drift, err_se, drift_se = -slope, slope * seconds * 1000, se, se * seconds * 1000
    row.update(level=level, feel=feel, err=err, err_se=err_se, drift_ms=drift, drift_se=drift_se, pulse=pulse,
               tempo=bpm * (1 + err))
    if pulse < MIN_PULSE:
        return dict(row, verdict="FAIL", reason=f"no steady pulse on the stated grid (pulse {pulse:.1f}, at least "
                                                f"{MIN_PULSE:.0f} needed)")
    over = [(abs(drift) - 2 * drift_se, MAX_DRIFT_MS, f"drift by the end {drift:+.0f} ms, over {MAX_DRIFT_MS:.0f} ms"),
            (abs(err) - 2 * err_se, MAX_TEMPO_ERR, f"tempo {err:+.2%} off, over {MAX_TEMPO_ERR:.0%}")]
    if any(low > limit for low, limit, _ in over):
        return dict(row, verdict="FAIL", reason="; ".join(why for low, limit, why in over if low > limit))
    beaten = rival(env, t, centers, 1 / beat)
    if beaten:
        r, theirs, mine = beaten
        return dict(row, verdict="FAIL", reason=f"the take's own beat is at {bpm * r:.2f} BPM, {r} of the stated "
                                                f"tempo, or double or half that (pulse {theirs:.0f} there against "
                                                f"{mine:.0f} on the stated grid)")
    if abs(drift) + 2 * drift_se > MAX_DRIFT_MS or abs(err) + 2 * err_se > MAX_TEMPO_ERR:
        return dict(row, verdict="UNSURE", reason=f"drift {drift:+.0f} +/- {2 * drift_se:.0f} ms and tempo "
                                                  f"{err:+.2%} +/- {2 * err_se:.2%} straddle a limit; judge the whole take")
    return dict(row, verdict="PASS", reason="the take stays on the stated grid")


def main(argv):
    if len(argv) != 2:
        print(__doc__)
        return 2
    y, sr = sf.read(argv[0])
    y = y.mean(axis=1) if y.ndim > 1 else y
    r = judge(y, sr, float(argv[1]))
    print(f"stated {r['bpm']:.2f} BPM: {r['beats']:.1f} beats over {r['seconds']:.2f} s")
    if "pulse" in r:
        print(f"pulse {r['pulse']:.0f} on the {LEVELS[r['level']]} grid (white noise scores about 1; at least "
              f"{MIN_PULSE:.0f})")
    if r.get("pulse", 0) >= MIN_PULSE:  # without a pulse the line fitted through it measures nothing
        print(f"tempo {r['tempo']:.2f} BPM: {r['err']:+.2%} +/- {2 * r['err_se']:.2%} (two standard errors of this "
              f"clip's own line; limit {MAX_TEMPO_ERR:.0%})")
        print(f"drift by the end {r['drift_ms']:+.1f} +/- {2 * r['drift_se']:.1f} ms against the stated grid "
              f"(limit {MAX_DRIFT_MS:.0f} ms)")
        if r["feel"] != 1.0:
            which = FEELS[r["feel"]]
            print(f"note: the strongest beat is at {which} the stated tempo ({r['bpm'] * r['feel']:.2f} BPM), a "
                  f"{which}-time feel{' or straight eighths' if r['feel'] > 1 else ''}; judged on the stated grid")
    print(f"{r['verdict']}: {r['reason']}")
    return {"PASS": 0, "FAIL": 1}.get(r["verdict"], 3)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
