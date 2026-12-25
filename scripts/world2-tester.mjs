#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { once } from "node:events";
import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import { isMain, parseCliArgs } from "./lib/cli.mjs";
import {
  copySave,
  launch,
  local,
  savePath,
  userDir,
} from "./lib/play-runtime.mjs";
import { OWNED_MARK, settleState } from "./lib/run-state.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import {
  CHECKS,
  clippedRuns,
  FPS,
  judge,
  measure,
  readSound,
  silences,
  table,
} from "./lib/world2-ride.mjs";

const PLANTS = ["black", "mute", "hold", "error"];
const SIZE = "1600x900";
const STILL_EVERY_S = 3;
const COLUMNS = 5;
const STRIP = 8;
const TIME_LIMIT_MS = 40 * 60 * 1000;

const HELP = `Plays one ride in a World 2 park as a player gets it, films it offscreen and judges it.

  node scripts/world2-tester.mjs <new folder> --stage 3              roam the park
  node scripts/world2-tester.mjs <new folder> --stage 4 --fight      put the ball before the Warden and fight
  --hunt          the bot looks for machines and camps instead of roaming
  --no-film       no pictures and no sound, only rows, events, report.txt and report.json. Takes stage 1 to 4
  --seed 1        another ride
  --seconds 75    length of the ride, 20 to 120
  --save <folder or reach name>  the run to go on with. Without it: artifacts/local/first-player/saves/w2s<stage>,
                  made by \`node scripts/agent-play.mjs reach --stage <stage> --save w2s<stage>\`. With --save none, or
                  when there is no such save, a new pilot with no parts is put into the stage.
  --plant ${PLANTS.join("|")}  one fault 20 s into the ride, to prove its check
  --keep-raw      keep the raw film (about 1 GB)

Leaves sheet.jpg (a still every ${STILL_EVERY_S} s in reading order, under it ${STRIP} pictures in a row from the hardest moment),
stills/<second>.jpg, strip/, film.mp4, sound.wav, loudness.csv, loudness.png (red: silence, orange: clipping, blue: hull lost),
rows.ndjson, events.ndjson, report.txt and report.json. Exits with 1 when a check is red. Needs ffmpeg.
On the Mac Studio start it through the machine's queue with 2 slots. Frame times from a Mac are never compared with the Linux limits.`;

const ffmpeg = (...args) =>
  execFileSync(
    "ffmpeg",
    ["-y", "-hide_banner", "-loglevel", "error", ...args],
    {
      maxBuffer: 1 << 28,
    },
  ).toString();

const lines = (file) =>
  readFileSync(file, "utf8")
    .split("\n")
    .filter(Boolean)
    .map((line) => JSON.parse(line));

async function play(out, values, save) {
  const stage = Number(values.stage);
  if (save) copySave(save, path.join(userDir(out), "self-play-w2"));
  const film = values["no-film"]
    ? []
    : ["--write-movie", path.join(out, "raw.avi")];
  const child = launch(out, {
    size: SIZE,
    headless: values["no-film"],
    engine: [...film, "--fixed-fps", String(FPS)],
    game: [
      "--self-play",
      "--self-play-script=res://tools/world2_tester.gd",
      "--self-play-save=w2",
      ...(save
        ? ["--self-play-keys=1", "--self-play-eyes=1", "--self-play-continue=1"]
        : [`--self-play-from=${stage}`]),
      `--self-play-policy=${values.fight ? "skipper" : "completionist"}`,
      `--self-play-seed=${values.seed ?? 1}`,
      "--self-play-until=win",
      "--film-timeline=1000000",
      `--w2-out=${out}`,
      `--w2-stage=${stage}`,
      `--w2-seconds=${values.seconds ?? 75}`,
      ...(values.fight ? ["--w2-fight"] : []),
      ...(values.hunt ? ["--w2-hunt"] : []),
      ...(values.plant ? [`--w2-plant=${values.plant}`] : []),
    ],
  });
  // The save was copied in before the start, so the run did not mark the folder as its own.
  writeFileSync(path.join(out, "state", OWNED_MARK), "");
  const end = () => {
    try {
      process.kill(-child.pid, "SIGTERM");
    } catch {}
  };
  const stop = () => {
    end();
    process.exit(143);
  };
  process.once("SIGTERM", stop);
  process.once("SIGINT", stop);
  const limit = setTimeout(end, TIME_LIMIT_MS);
  await once(child, "exit");
  clearTimeout(limit);
  process.off("SIGTERM", stop);
  process.off("SIGINT", stop);
}

// The brightness of every picture of the ride: mean, darkest and brightest, 0 to 255.
function brightness(raw, from, seconds) {
  const text = ffmpeg(
    ...["-ss", from, "-t", seconds, "-i", raw, "-an"],
    ...[
      "-vf",
      "scale=160:90,format=gray,signalstats,metadata=print:file=-",
      "-f",
      "null",
      "-",
    ],
  );
  const pick = (key) =>
    [...text.matchAll(new RegExp(`signalstats\\.${key}=([\\d.]+)`, "g"))].map(
      (hit) => +hit[1],
    );
  const [mean, low, high] = ["YAVG", "YMIN", "YMAX"].map(pick);
  return mean.map((value, i) => ({ mean: value, low: low[i], high: high[i] }));
}

function loudness(wav) {
  const text = ffmpeg(
    ...[
      "-i",
      wav,
      "-af",
      "ebur128=metadata=1:peak=true,ametadata=print:file=-",
      "-f",
      "null",
      "-",
    ],
  );
  const out = [];
  let at = 0;
  for (const line of text.split("\n")) {
    const time = /pts_time:([\d.]+)/.exec(line);
    if (time) at = +time[1];
    const value = /lavfi\.r128\.M=(-?[\d.]+|-?inf|nan)/.exec(line);
    if (value)
      out.push([
        at,
        Number.isFinite(+value[1]) ? Math.max(-90, +value[1]) : -90,
      ]);
  }
  return out;
}

const RGB = {
  back: [24, 24, 28],
  grid: [60, 60, 68],
  curve: [230, 230, 230],
  silence: [200, 40, 40],
  clip: [255, 150, 0],
  hurt: [70, 130, 255],
};

// 0 to -60 LUFS from top to bottom with a line every 10, a line every 10 s from left to right.
function drawLoudness(file, curve, seconds, quiet, clipped, hurts) {
  const [width, height] = [1500, 360];
  const dots = Buffer.alloc(width * height * 3);
  const dot = (x, y, colour) => {
    if (x >= 0 && x < width && y >= 0 && y < height)
      for (let c = 0; c < 3; c++) dots[(y * width + x) * 3 + c] = colour[c];
  };
  const column = (x, colour, from = 0, to = height) => {
    for (let y = from; y < to; y++) dot(x, y, colour);
  };
  const across = (s) => Math.round((s / seconds) * (width - 1));
  const down = (lufs) =>
    Math.round((Math.min(60, Math.max(0, -lufs)) / 60) * (height - 1));
  for (let x = 0; x < width; x++) column(x, RGB.back);
  for (const gap of quiet)
    for (let x = across(gap.from); x <= across(gap.to); x++)
      column(x, RGB.silence);
  for (let db = 0; db <= 60; db += 10)
    for (let x = 0; x < width; x++) dot(x, down(-db), RGB.grid);
  for (let s = 0; s < seconds; s += 10) column(across(s), RGB.grid);
  for (const s of hurts) column(across(s), RGB.hurt, height - 24);
  for (const run of clipped) column(across(run.at), RGB.clip, 0, 24);
  let [left, before] = [0, height - 1];
  for (const [s, lufs] of curve) {
    const [x, y] = [across(s), down(lufs)];
    for (let at = left; at < x; at++) column(at, RGB.curve, before, before + 2);
    column(x, RGB.curve, Math.min(y, before), Math.max(y, before) + 2);
    left = x;
    before = y;
  }
  execFileSync(
    "ffmpeg",
    [
      ...[
        "-y",
        "-loglevel",
        "error",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
        "-s",
        `${width}x${height}`,
      ],
      ...["-i", "-", "-frames:v", "1", file],
    ],
    { input: dots },
  );
}

function pictures(out, raw, from, seconds, hardest) {
  const cut = ["-ss", from, "-t", seconds, "-i", raw, "-an"];
  const every = STILL_EVERY_S * FPS;
  for (const folder of ["stills", "strip"])
    mkdirSync(path.join(out, folder), { recursive: true });
  const shots = path.join(out, "stills");
  ffmpeg(
    ...cut,
    ...[
      "-vf",
      `select='not(mod(n,${every}))*lt(n,${Math.floor(seconds * FPS) - 1})'`,
      "-fps_mode",
      "vfr",
      "-q:v",
      "3",
    ],
    path.join(shots, "n%03d.jpg"),
  );
  const count = readdirSync(shots).length;
  const rows = Math.ceil(count / COLUMNS);
  const sheet = path.join(out, "sheet-stills.png");
  const strip = path.join(out, "sheet-strip.png");
  const tiled = (columns, tall) =>
    `scale=480:-2,tile=${columns}x${tall}:padding=4`;
  ffmpeg(
    "-i",
    path.join(shots, "n%03d.jpg"),
    "-vf",
    tiled(COLUMNS, rows),
    "-frames:v",
    "1",
    sheet,
  );
  for (const name of readdirSync(shots).sort()) {
    const second = (Number(name.slice(1, 4)) - 1) * STILL_EVERY_S;
    renameSync(
      path.join(shots, name),
      path.join(shots, `${String(second).padStart(3, "0")}.jpg`),
    );
  }
  const first = Math.max(0, Math.round(hardest * FPS) - STRIP / 2);
  ffmpeg(
    ...cut,
    ...[
      "-vf",
      `select='between(n,${first},${first + STRIP - 1})'`,
      "-fps_mode",
      "vfr",
      "-q:v",
      "2",
    ],
    path.join(out, "strip/%d.jpg"),
  );
  const wide = `${tiled(STRIP / 2, 2)},scale=${COLUMNS * 484 - 4}:-2`;
  ffmpeg(
    "-i",
    path.join(out, "strip/%d.jpg"),
    "-vf",
    wide,
    "-frames:v",
    "1",
    strip,
  );
  ffmpeg(
    ...[
      "-i",
      sheet,
      "-i",
      strip,
      "-filter_complex",
      "[0]pad=iw:ih+16[a];[a][1]vstack",
    ],
    ...["-q:v", "3", path.join(out, "sheet.jpg")],
  );
  for (const part of [sheet, strip]) rmSync(part);
  ffmpeg(
    ...[
      "-ss",
      from,
      "-t",
      seconds,
      "-i",
      raw,
      "-c:v",
      "libx264",
      "-crf",
      "32",
      "-preset",
      "fast",
    ],
    ...[
      "-pix_fmt",
      "yuv420p",
      "-c:a",
      "aac",
      "-b:a",
      "160k",
      path.join(out, "film.mp4"),
    ],
  );
}

async function main(argv) {
  if (argv.length === 0 || argv.includes("--help")) return console.log(HELP);
  const { values, positionals } = parseCliArgs(argv, {
    flags: ["fight", "hunt", "no-film", "keep-raw", "keep-state"],
    values: ["stage", "seed", "seconds", "save", "plant"],
    allowPositionals: true,
  });
  const seconds = Number(values.seconds ?? 75);
  const stages = values["no-film"] ? /^[1-4]$/ : /^[34]$/;
  if (positionals.length !== 1 || !stages.test(values.stage ?? ""))
    throw new Error(HELP);
  if (!(seconds >= 20 && seconds <= 120))
    throw new Error("--seconds takes 20 to 120");
  if (!/^\d+$/.test(values.seed ?? "1"))
    throw new Error("--seed takes a whole number");
  if (values.plant && !PLANTS.includes(values.plant))
    throw new Error(`--plant takes ${PLANTS.join(", ")}`);
  const out = path.resolve(positionals[0]);
  if (existsSync(path.join(out, "play.log")))
    throw new Error(`${out} holds a ride already`);
  const usual = path.join(local, "saves", `w2s${values.stage}`);
  const save =
    values.save === "none"
      ? null
      : values.save
        ? savePath(values.save)
        : existsSync(usual)
          ? usual
          : null;
  await enterQueue({
    cores: values["no-film"] ? CORES.headless : CORES.drawn,
    kind: values["no-film"] ? "headless" : "drawn",
    label: "world2-tester",
  });
  mkdirSync(out, { recursive: true });
  await play(out, values, save);

  const raw = path.join(out, "raw.avi");
  const log = readFileSync(path.join(out, "play.log"), "utf8");
  const rows = existsSync(path.join(out, "rows.ndjson"))
    ? lines(path.join(out, "rows.ndjson"))
    : [];
  if (rows.length < FPS)
    throw new Error(
      `The ride never began. See ${path.join(out, "play.log")}\n${log.slice(-1500)}`,
    );
  const events = lines(path.join(out, "events.ndjson"));
  const from = String(rows[0].f / FPS);
  const length = String(rows.length / FPS);
  const wav = path.join(out, "sound.wav");
  if (values["no-film"])
    return tell(out, values, save, log, measure({ rows, events, log }));
  ffmpeg("-ss", from, "-t", length, "-i", raw, "-vn", "-c:a", "pcm_s16le", wav);
  const sound = readSound(readFileSync(wav));
  const quiet = silences(sound);
  const clipped = clippedRuns(sound);
  const curve = loudness(wav);
  writeFileSync(
    path.join(out, "loudness.csv"),
    `second,momentary_lufs\n${curve.map(([s, lufs]) => `${s.toFixed(2)},${lufs}`).join("\n")}\n`,
  );
  const ride = measure({
    rows,
    events,
    log,
    light: brightness(raw, from, length),
    quiet,
    clipped,
    curve,
  });
  const hurts = ride.hurts.map((hurt) => hurt.at);
  drawLoudness(
    path.join(out, "loudness.png"),
    curve,
    rows.length / FPS,
    quiet,
    clipped,
    hurts,
  );
  pictures(out, raw, from, length, ride.hardest);
  if (!values["keep-raw"]) rmSync(raw);
  return tell(out, values, save, log, ride);
}

function tell(out, values, save, log, ride) {
  settleState(path.join(out, "state"), { text: log });
  const verdicts = judge(ride);
  const way = values.fight ? "fight" : values.hunt ? "hunt" : "roam";
  const head = `World 2 tester: stage ${values.stage} ${way}, seed ${values.seed ?? 1}, ${
    save ? "going on with a saved run" : "a new pilot with no parts"
  }${values.plant ? `, planted fault: ${values.plant}` : ""}`;
  const text = [
    head,
    "",
    ...table(ride),
    "",
    ...verdicts.map(
      (v) =>
        `${v.ok ? "GREEN" : "RED  "} ${v.id}: ${v.why} (limit: ${CHECKS[v.id]})`,
    ),
  ].join("\n");
  writeFileSync(path.join(out, "report.txt"), `${text}\n`);
  writeFileSync(
    path.join(out, "report.json"),
    `${JSON.stringify({ head, ...ride, verdicts }, null, 1)}\n`,
  );
  console.log(
    `${text}\n\n${path.join(out, values["no-film"] ? "report.txt" : "sheet.jpg")}`,
  );
  return verdicts.every((v) => v.ok) ? 0 : 1;
}

if (isMain(import.meta.url))
  main(process.argv.slice(2)).then(
    (code) => {
      process.exitCode = code ?? 0;
    },
    (error) => {
      console.error(error.message);
      process.exitCode = 2;
    },
  );
