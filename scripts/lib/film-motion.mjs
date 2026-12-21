import { spawn, execFileSync } from "node:child_process";
import { once } from "node:events";
import { readFileSync, renameSync, writeFileSync } from "node:fs";
import path from "node:path";

const width = 320,
  height = 180;
const frameSize = width * height;
const unfit = "unfit for judging motion";

function changed(a, b) {
  // quirk: a held H.264 frame re-encodes slightly differently, which is not a new picture.
  let delta = 0;
  for (let i = 0; i < b.length; i++) {
    delta += Math.abs(a[i] - b[i]);
    if (delta > b.length * 0.12) return true;
  }
  return false;
}

export async function measure(frames, fps, events) {
  let playing = false,
    index = 0,
    next = 0,
    previous,
    held = 0;
  const rows = [];
  let row;
  for await (const image of frames) {
    const time = index++ / fps;
    while (next < events.length && events[next].at <= time) {
      playing = events[next++].playing;
      previous = undefined;
    }
    if (!playing) continue;
    if (!row || row.frames === 30 * fps) {
      row = { start: time, frames: 0, newPictures: 0, longest: 0 };
      rows.push(row);
    }
    if (!previous || changed(previous, image)) {
      held = 1;
      row.newPictures++;
    } else held++;
    row.longest = Math.max(row.longest, held);
    row.frames++;
    row.end = time + 1 / fps;
    previous = image;
  }
  return rows.map((r) => ({
    start: r.start,
    end: r.end,
    playSeconds: r.frames / fps,
    picturesPerSecond: (r.newPictures * fps) / r.frames,
    longestGapMs: (1000 * r.longest) / fps,
  }));
}

async function* pictures(film) {
  const decoder = spawn(
    "ffmpeg",
    [
      "-v",
      "error",
      "-threads",
      "3",
      "-i",
      film,
      "-an",
      "-filter_threads",
      "2",
      "-vf",
      "scale=" + width + ":" + height + ",format=gray",
      "-fps_mode",
      "passthrough",
      "-f",
      "rawvideo",
      "-",
    ],
    { stdio: ["ignore", "pipe", "inherit"] },
  );
  const done = once(decoder, "close");
  let pending = Buffer.alloc(0);
  for await (const chunk of decoder.stdout) {
    pending = pending.length ? Buffer.concat([pending, chunk]) : chunk;
    while (pending.length >= frameSize) {
      yield pending.subarray(0, frameSize);
      pending = pending.subarray(frameSize);
    }
  }
  if ((await done)[0] !== 0 || pending.length)
    throw new Error("Cannot decode film for motion check");
}

export async function reportMotion(film, logPath, started, fps) {
  const first = Number(
    execFileSync(
      "ffprobe",
      [
        "-v",
        "error",
        "-select_streams",
        "v:0",
        "-show_entries",
        "stream=start_time",
        "-of",
        "csv=p=0",
        film,
      ],
      { encoding: "utf8" },
    ),
  );
  const events = Array.from(
    readFileSync(logPath, "utf8").matchAll(/SCRAPKEEP_FILM ([\d.]+) (play|hold)/g),
    (m) => ({ at: Number(m[1]) - started - (first || 0), playing: m[2] === "play" }),
  );
  const rows = await measure(pictures(film), fps, events);
  const bad = !rows.length || rows.some((r) => r.picturesPerSecond < 50);
  const label = bad ? unfit : "at least 50 new pictures/s in play";
  const summary = [
    label,
    ...rows.map(
      (r) =>
        `${r.start.toFixed(2)}–${r.end.toFixed(2)} s film, ${r.playSeconds.toFixed(2)} s play, ${r.picturesPerSecond.toFixed(2)} new pictures/s, longest gap ${r.longestGapMs.toFixed(1)} ms`,
    ),
  ];
  if (!rows.length) summary.push("No gameplay captured");
  const out = path.dirname(film);
  const target = bad ? path.join(out, "play-unfit-for-judging-motion.mkv") : film;
  if (bad) renameSync(film, target);
  const text = summary.join("\n") + "\n";
  writeFileSync(path.join(out, "motion.txt"), text);
  console.log(text + target);
}
