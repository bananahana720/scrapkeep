#!/usr/bin/env python3
"""Measure picture stability. Requires numpy and opencv-python (headless works).

node scripts/look-walk.mjs DIR --stage=1 --jitter=4 --travel=8 --stay=600
python scripts/flicker.py DIR --names
node scripts/look-walk.mjs DIR --do=quit
node scripts/live-film.mjs FILM 20 --smooth --film-speed
python scripts/flicker.py FILM/play.ogv --near-speed 30 --frames 12
python scripts/flicker.py FILM/play.ogv --start 120 --frames 60

Scores are RMS of the largest unexplained 8-bit channel change per pixel.
Compare like captures at the same resolution. Heat scales linearly up to 64
levels. Rings mark separate hot patches, numbered in descending local RMS.
Motion reports the worst adjacent pair, zero-based index of the later frame.
--near-speed selects the contiguous play window closest to a planar speed
in m/s by least squares. Check the reported range to judge the match.
Optical flow cannot exclude every occlusion or intentional animation. Check
the pictures. Ray hits are candidates (transparency, shader displacement and
moving objects can disagree). Films have no scene or ray lookup.
"""

import argparse
import json
import subprocess
from pathlib import Path

import cv2 as cv
import numpy as np

cv.setNumThreads(2)


def read(path):
    frame = cv.imread(str(path), cv.IMREAD_COLOR)
    if frame is None:
        raise ValueError(f"Cannot read {path}")
    return frame


def strongest(rgb):
    blue, green, red = cv.split(rgb)
    return cv.max(cv.max(blue, green), red)


def bounds(frame):
    square = np.ones((3, 3), np.uint8)
    return cv.erode(frame, square), cv.dilate(frame, square)


def outside(frame, low, high):
    # OpenCV subtract on uint8 saturates at zero.
    return strongest(cv.max(cv.subtract(low, frame), cv.subtract(frame, high)))


def whole_pixel(base, left, down):
    error = np.zeros(base.shape[:2], np.uint8)
    error[:, 1:] = strongest(cv.absdiff(base[:, 1:], left[:, :-1]))
    error[:-1] = cv.max(error[:-1], strongest(cv.absdiff(base[:-1], down[1:])))
    return error


def spread(base, samples):
    low, high = bounds(base)
    darkest, brightest = base, base
    for sample in samples:
        darkest = cv.min(darkest, sample)
        brightest = cv.max(brightest, sample)
    return strongest(cv.add(cv.subtract(low, darkest), cv.subtract(brightest, high)))


def motion(previous, current):
    """Track each pixel backwards. Pops can destroy correspondence, so
    when the round trip misses by >2 flow pixels, use the prevailing motion
    with a wider colour allowance. Exclude newly exposed frame borders.
    """
    h, w = current.shape[:2]
    small = min(w, 960)
    size = (small, round(h * small / w))
    a, b = [
        cv.resize(cv.cvtColor(f, cv.COLOR_BGR2GRAY), size, interpolation=cv.INTER_AREA)
        for f in (previous, current)
    ]
    flow = cv.DISOpticalFlow_create(cv.DISOPTICAL_FLOW_PRESET_FAST)
    back = flow.calc(b, a, None)
    forward = flow.calc(a, b, None)
    xy = np.indices(b.shape, dtype=np.float32)[::-1].transpose(1, 2, 0) + back
    miss = back + cv.remap(forward, xy, None, cv.INTER_LINEAR)
    good = (np.sum(miss**2, axis=2) <= 4).astype(np.uint8)
    uncertain = cv.resize(good, (w, h), interpolation=cv.INTER_NEAREST) == 0
    if uncertain.any():
        back[good == 0] = np.median(back[good != 0], axis=0) if good.any() else 0
    src = cv.resize(back, (w, h)) * np.array([w / small, h / size[1]], np.float32)
    src[:, :, 0] += np.arange(w, dtype=np.float32)
    src[:, :, 1] += np.arange(h, dtype=np.float32)[:, None]
    valid = (src[:, :, 0] >= 1) & (src[:, :, 0] < w - 1)
    valid &= (src[:, :, 1] >= 1) & (src[:, :, 1] < h - 1)
    error = outside(
        current,
        *(cv.remap(edge, src, None, cv.INTER_NEAREST) for edge in bounds(previous)),
    )
    if uncertain.any():
        # Preserve broad arrivals even when the motion field loses the object.
        interior = cv.erode(error, np.ones((5, 5), np.uint8))
        error[uncertain] = interior[uncertain]
    error[~valid] = 0
    return error, valid


def rms(error, valid=None):
    count = error.size if valid is None else np.count_nonzero(valid)
    return cv.norm(error, cv.NORM_L2) / max(count, 1) ** 0.5


def worst(frames, start=0):
    previous = next(frames)
    best = None
    for index, frame in enumerate(frames, start + 1):
        error, valid = motion(previous, frame)
        score = rms(error, valid)
        if best is None or score > best[0]:
            best = score, frame, error, index, float(valid.mean())
        previous = frame
    if best is None:
        raise ValueError("Need at least two frames")
    return best


def hotspots(error, count):
    # Rank patches, then pick a real affected pixel near each centre for the ray.
    power = cv.blur(np.float32(error) ** 2, (25, 25))
    for _ in range(count):
        _, peak, _, (x, y) = cv.minMaxLoc(power)
        if peak == 0:
            break
        left, top = max(0, x - 12), max(0, y - 12)
        patch = error[top : y + 13, left : x + 13]
        yy, xx = np.where(patch >= peak**0.5)
        i = np.argmin((xx + left - x) ** 2 + (yy + top - y) ** 2)
        yield {
            "x": int(left + xx[i]),
            "y": int(top + yy[i]),
            "local": round(peak**0.5, 3),
        }
        cv.circle(power, (x, y), 96, 0, -1)


def report(out, stop, kind, base, error, count, step=None, coverage=1.0):
    spots = list(hotspots(error, count))
    heat = cv.applyColorMap(cv.convertScaleAbs(error, alpha=4), cv.COLORMAP_INFERNO)
    image = cv.addWeighted(base, 0.38, heat, 0.85, 0)
    for rank, spot in enumerate(spots, 1):
        x, y = spot["x"], spot["y"]
        label = (x + 20 if x + 50 < image.shape[1] else x - 44, max(y + 7, 20))
        for color, width in [((0, 0, 0), 5), ((255, 255, 255), 2)]:
            cv.circle(image, (x, y), 16, color, width, cv.LINE_AA)
            cv.putText(
                image,
                str(rank),
                label,
                cv.FONT_HERSHEY_SIMPLEX,
                0.8,
                color,
                width,
                cv.LINE_AA,
            )
    name = f"{stop}-{kind}.png"
    if not cv.imwrite(str(out / name), image):
        raise OSError(name)
    return {
        "stop": stop,
        "kind": kind,
        "score": round(rms(error) / max(coverage, 1e-12) ** 0.5, 4),
        "coverage": round(coverage, 4),
        "frame": step,
        "heat": name,
        "spots": spots,
    }


def measure(folder, out, stop, count):
    def load(tag):
        return read(folder / f"{stop}-{tag}.png")

    base = load("shift0")
    if (folder / f"{stop}-shift1.png").exists():
        yield report(
            out,
            stop,
            "screen",
            base,
            whole_pixel(base, load("shift4"), load("shift8")),
            count,
        )
        parts = (load(f"shift{i}") for i in (1, 2, 3, 5, 6, 7))
        yield report(out, stop, "shimmer", base, spread(base, parts), count)
    if (folder / f"{stop}-side1.png").exists():
        for axis in ("side", "forward"):
            probes = (load(f"{axis}{i}") for i in (1, 2))
            yield report(out, stop, axis, base, spread(base, probes), count)
        _, frame, error, step, coverage = worst(load(f"step{i}") for i in range(61))
        yield report(out, stop, "travel", frame, error, count, step, coverage)


def near_speed(log, target, length):
    speeds = {}
    for line in log.read_text(errors="replace").splitlines():
        if line.startswith("SCRAPKEEP_SPEED "):
            _, index, value = line.split()
            speeds[int(index)] = float(value)
    best = None
    for start in speeds:
        if start + length - 1 not in speeds:
            continue
        values = [speeds.get(i) for i in range(start, start + length)]
        if None in values:
            continue
        loss = sum((v - target) ** 2 for v in values)
        if best is None or loss < best[0]:
            best = loss, start, values
    if best is None:
        raise ValueError(
            "No uninterrupted speed record this long. Use --smooth --film-speed."
        )
    _, start, values = best
    return {
        "start": start,
        "frames": length,
        "min": min(values),
        "mean": round(sum(values) / length, 3),
        "max": max(values),
    }


def video(path, start, length):
    film = cv.VideoCapture(str(path))
    try:
        if not film.isOpened() or abs(film.get(cv.CAP_PROP_FPS) - 60) > 0.1:
            raise ValueError(f"Expected a readable 60 fps film at {path}")
        # Seek by decoding. Theora's reported key frame offsets can drift.
        for i in range(start + length):
            ok, frame = film.read()
            if not ok:
                raise ValueError(f"Film ended at frame {i}")
            if i >= start:
                yield frame
    finally:
        film.release()


def name_spots(folder, row):
    for spot in row["spots"]:
        order = f"what {spot['x']} {spot['y']} {row['stop']}"
        if row["frame"] is not None:
            order += f" {row['frame']}"
        answer = subprocess.run(
            [
                "node",
                Path(__file__).with_name("look-walk.mjs"),
                folder,
                "--do=" + order,
            ],
            check=True,
            capture_output=True,
            text=True,
        )
        spot["hits"] = answer.stdout.strip().splitlines()


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("source", type=Path)
    parser.add_argument("--out", type=Path)
    parser.add_argument(
        "--stop", action="append", help="e.g. 04a or 04a-t2, repeatable"
    )
    parser.add_argument(
        "--names", action="store_true", help="query the same live --stay session"
    )
    parser.add_argument("--spots", type=int, default=3)
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--start", type=int, default=0)
    selection.add_argument("--near-speed", type=float)
    parser.add_argument("--frames", type=int, default=60)
    args = parser.parse_args()
    source = args.source.resolve()
    film = source.is_file()
    if args.near_speed is not None and not film:
        parser.error("--near-speed requires a film")
    if film and (args.names or args.stop):
        parser.error("--names and --stop require a look-walk directory")
    if not source.exists() or args.spots < 1 or args.start < 0 or args.frames < 2:
        parser.error("Check source, spots, start and frames")
    out = args.out or (source.parent / source.stem if film else source) / "flicker"
    out.mkdir(parents=True, exist_ok=True)
    rows = []
    if film:
        speed = None
        if args.near_speed is not None:
            speed = near_speed(source.parent / "play.log", args.near_speed, args.frames)
            args.start = speed["start"]
            print("Planar speed (m/s)", speed)
        _, frame, error, step, coverage = worst(
            video(source, args.start, args.frames), args.start
        )
        rows.append(
            report(out, source.stem, "motion", frame, error, args.spots, step, coverage)
        )
        if speed:
            rows[-1]["speed_mps"] = speed
    else:
        stops = args.stop or sorted(
            p.name.removesuffix("-shift0.png") for p in source.glob("*-shift0.png")
        )
        for stop in stops:
            for row in measure(source, out, stop, args.spots):
                if args.names:
                    name_spots(source, row)
                rows.append(row)
    if not rows:
        parser.error("No probes found. Capture with --jitter or --travel first.")
    rows.sort(key=lambda r: -r["score"])
    (out / "scores.json").write_text(json.dumps(rows, indent=2) + "\n")
    for row in rows:
        print(
            f"{row['score']:7.3f} {row['heat']}",
            "frame " + str(row["frame"]) if row["frame"] else "",
        )
        for spot in row["spots"]:
            print(
                f"  {spot['local']:7.2f} at {spot['x']},{spot['y']}",
                *spot.get("hits", [])[:1],
            )


if __name__ == "__main__":
    main()
