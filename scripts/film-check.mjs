#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { mkdirSync, rmSync } from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";
import { isMain, REPO_ROOT } from "./lib/cli.mjs";
import { fresh, HIGH, LEVELS, pops, repeats, TIMES, WIDE } from "./lib/film-pops.mjs";

const HELP = `Find the moments in a film where something appears, vanishes or blinks from one picture to the next.

  node scripts/film-check.mjs artifacts/local/first-player/look1/play.avi --from 6 --to 12
  node scripts/film-check.mjs artifacts/local/attack-film/hooker/film.mp4

It works on every film, whatever is in it: effects, pieces, items, machines, events. No engine, seconds.
  pop      a part of the picture changes by ${LEVELS} grey levels or more in one step, ${TIMES} times what it does right before and after
  blink    it changes and is back in the next picture
  cut      more than half of the picture does so at once: another view, a flash over everything
  repeats  the whole film plays the same thing again after this long. Only with a view that stands still
It cannot tell a fault from a blow: a hit or a flash is a pop too. It names where to look.
pops.jpg shows one row for each, the strongest first: two pictures before, the moment itself, two after, and the
moment again up close. Open it.

  --from, --to   seconds of the film to read, at most a minute. The first and the last step are not judged: start a bit early
  --most         how many to show (8)
  --out          folder for pops.jpg (artifacts/local/film-check/<film>)
  --json         everything as JSON
Ends with 0 also when it finds something, with 3 when the tool itself failed. A picture that is drawn twice counts once, so
films from a machine without a graphics card work too; there one step is a fifth of a second and more things pop.`;

const LONGEST = 60;

function ffmpeg(args, more = {}) {
  const done = spawnSync("ffmpeg", ["-loglevel", "error", "-y", ...args], {
    maxBuffer: 1 << 30,
    ...more,
  });
  if (done.status !== 0) throw new Error(`ffmpeg failed: ${done.stderr}`);
  return done.stdout;
}

function rate(film) {
  const done = spawnSync(
    "ffprobe",
    "-v error -select_streams v:0 -show_entries stream=r_frame_rate -of csv=p=0"
      .split(" ")
      .concat(film),
    { encoding: "utf8" },
  );
  if (done.status !== 0) throw new Error(`no film: ${film}`);
  const [over, under] = String(done.stdout).trim().split("/").map(Number);
  if (!(over > 0)) throw new Error(`no film: ${film}`);
  return over / (under || 1);
}

export function read(film, { from = 0, to = from + LONGEST } = {}) {
  const fps = rate(film);
  const grey = ffmpeg([
    ...["-ss", String(from), "-t", String(to - from), "-i", film],
    ...["-vf", `fps=${fps},scale=${WIDE}:${HIGH}:flags=area,format=gray`, "-f", "rawvideo", "-"],
  ]);
  const size = WIDE * HIGH;
  return Array.from({ length: Math.floor(grey.length / size) }, (_, i) => ({
    n: i,
    at: from + i / fps,
    grey: grey.subarray(i * size, (i + 1) * size),
  }));
}

function draw(film, { from, to }, found, out) {
  const parts = path.join(out, "parts");
  rmSync(parts, { recursive: true, force: true });
  mkdirSync(parts, { recursive: true });
  const wanted = [...new Set(found.flatMap((p) => p.near))].sort((a, b) => a - b);
  ffmpeg([
    ...["-ss", String(from), "-t", String(to - from), "-i", film, "-fps_mode", "passthrough"],
    ...[
      "-vf",
      `fps=${rate(film)},select='${wanted.map((n) => `eq(n,${n})`).join("+")}'`,
      path.join(parts, "%d.png"),
    ],
  ]);
  const picture = (n) => path.join(parts, `${wanted.indexOf(n) + 1}.png`);
  found.forEach(({ near, box: [x0, y0, x1, y1] }, i) => {
    const part = Math.min(1, Math.max(x1 - x0, y1 - y0, 0.25));
    const corner = (a, b) => Math.min(Math.max((a + b - part) / 2, 0), 1 - part);
    const crop = `crop=iw*${part}:ih*${part}:iw*${corner(x0, x1)}:ih*${corner(y0, y1)}`;
    const views = [...near, near[2]];
    ffmpeg([
      ...views.flatMap((n) => ["-i", picture(n)]),
      "-filter_complex",
      `${views.map((_, k) => `[${k}:v]${k === near.length ? `${crop},` : ""}scale=400:225,setsar=1[v${k}]`).join(";")};` +
        `${views.map((_, k) => `[v${k}]`).join("")}hstack=inputs=${views.length}[row]`,
      ...["-map", "[row]", "-frames:v", "1", path.join(parts, `row${i}.png`)],
    ]);
  });
  ffmpeg([
    ...["-i", path.join(parts, "row%d.png"), "-vf", `tile=1x${found.length}:padding=3`],
    ...["-frames:v", "1", "-q:v", "3", path.join(out, "pops.jpg")],
  ]);
  rmSync(parts, { recursive: true });
}

function main() {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      from: { type: "string", default: "0" },
      to: { type: "string" },
      most: { type: "string", default: "8" },
      out: { type: "string" },
      json: { type: "boolean", default: false },
      help: { type: "boolean", default: false },
    },
  });
  if (values.help || !positionals.length) return console.log(HELP);
  const film = path.resolve(positionals[0]);
  const from = Number(values.from);
  const to = Math.min(Number(values.to ?? Infinity), from + LONGEST);
  const frames = read(film, { from, to });
  const kept = fresh(frames);
  const all = pops(kept);
  const again = repeats(frames);
  if (values.json)
    return console.log(JSON.stringify({ frames: kept.length, repeats: again, pops: all }));
  console.log(
    `${kept.length} different pictures of ${frames.length}, ${all.length} pops and blinks`,
  );
  if (again) console.log(`REPEATS every ${again.toFixed(2)} s`);
  const found = all.slice(0, Number(values.most));
  if (!found.length) return;
  const name = path.basename(path.dirname(film));
  const out = path.resolve(values.out ?? path.join(REPO_ROOT, "artifacts/local/film-check", name));
  draw(film, { from, to }, found, out);
  found.forEach((p, i) =>
    console.log(
      `row ${i + 1}: ${p.kind} at ${p.at.toFixed(2)} s, ${(p.share * 100).toFixed(0)} % of the picture, ${p.levels} levels`,
    ),
  );
  console.log(path.join(out, "pops.jpg"));
}

if (isMain(import.meta.url)) {
  try {
    main();
  } catch (error) {
    console.error(error.message);
    process.exitCode = 3;
  }
}
