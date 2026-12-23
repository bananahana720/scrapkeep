import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync } from "node:fs";
import { once } from "node:events";
import path from "node:path";
import { isMain, parseCliArgs, REPO_ROOT } from "./lib/cli.mjs";
import { launch } from "./lib/play-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import { staleMaps } from "./park-bakes.mjs";
import { brokeHere } from "./pit-blast-rides.mjs";

const TAKES = ["ride", "front"];
const LOOK = "look";
const COLUMNS = { ride: 4, front: 4, look: 5 };
const FPS = 60;
const BEFORE_CRANK_S = 6;
const TIME_LIMIT_MS = 60 * 60 * 1000;
const HELP = `Films the Pit's blast from the player's eye, 1600x900 at 60 pictures a second, one film per take.

  node scripts/pit-blast-film.mjs               both takes
  node scripts/pit-blast-film.mjs --take front  one take only (${TAKES.join(", ")}, ${LOOK}; repeatable)
  node scripts/pit-blast-film.mjs --take ${LOOK}   ten moments of the fall, each from five cameras
  node scripts/pit-blast-film.mjs --dry         no picture, only the table of what happens

Needs ffmpeg and the Pit's baked maps. Writes <take>.mp4, a sheet of 16 pictures and the table to
artifacts/local/pit-blast/<name>. --name picks the folder (default: the time).`;

export function readFilm(log) {
  const lines = log.split("\n").map((line) => line.trimEnd());
  const stills = lines.find((line) => line.startsWith("STILLS ")) ?? "";
  return {
    table: lines.filter((line) => line.startsWith("| ")).map((line) => line.slice(2)),
    stills: stills.split(" ").slice(1).map(Number),
  };
}

const ffmpeg = (...args) =>
  execFileSync("ffmpeg", ["-y", "-loglevel", "error", ...args], { stdio: "inherit" });

function cut(out, take, stills) {
  const movie = path.join(out, `${take}.avi`);
  const from = Math.max(0, stills[0] - BEFORE_CRANK_S);
  const mp4 = path.join(out, `${take}.mp4`);
  const coded = ["-c:v", "libx264", "-crf", "20", "-pix_fmt", "yuv420p", "-c:a", "aac"];
  ffmpeg("-ss", from.toFixed(2), "-i", movie, ...coded, mp4);
  for (const [i, at] of stills.entries()) {
    const file = path.join(out, `${take}-${String(i + 1).padStart(2, "0")}.jpg`);
    ffmpeg("-ss", at.toFixed(2), "-i", movie, "-frames:v", "1", "-q:v", "2", file);
  }
  const sheet = path.join(out, `${take}-sheet.jpg`);
  const tiled = [
    "-vf",
    `scale=800:-1,tile=${COLUMNS[take]}x${Math.ceil(stills.length / COLUMNS[take])}:padding=6`,
    "-frames:v",
    "1",
    "-q:v",
    "3",
  ];
  ffmpeg("-i", path.join(out, `${take}-%02d.jpg`), ...tiled, sheet);
  return { mp4, sheet, from };
}

async function main() {
  if (process.argv.includes("--help")) return console.log(HELP);
  const { values } = parseCliArgs(process.argv.slice(2), {
    flags: ["dry"],
    values: ["name"],
    multi: ["take"],
  });
  const unknown = values.take.filter((take) => !(take in COLUMNS));
  if (unknown.length > 0) throw new Error(`no such take: ${unknown.join(", ")}`);
  const sketch = path.join(REPO_ROOT, "sketches", "core-loop");
  if (staleMaps(sketch, ["park_pit"]).length > 0)
    throw new Error("the Pit's maps do not match its layout file, so the slope is not in them");
  await enterQueue({
    cores: values.dry ? CORES.headless : CORES.drawn,
    kind: values.dry ? "headless" : "drawn",
    label: "pit-blast-film",
  });
  const name = values.name ?? new Date().toISOString().slice(0, 19).replace(/\D/g, "");
  if (!/^[\w-]+$/.test(name)) throw new Error("--name takes letters, digits, - and _");
  const out = path.join(REPO_ROOT, "artifacts", "local", "pit-blast", name);
  for (const take of values.take.length > 0 ? values.take : TAKES) {
    const home = path.join(out, `${take}-run`);
    if (existsSync(home)) throw new Error(`${home} is there already: pick another --name`);
    mkdirSync(home, { recursive: true });
    const movie = ["--write-movie", path.join(out, `${take}.avi`), "--fixed-fps", String(FPS)];
    const child = launch(home, {
      size: "1600x900",
      headless: values.dry,
      engine: [
        "--script",
        "res://tools/pit_blast_film.gd",
        ...(values.dry ? ["--fixed-fps", "90"] : movie),
      ],
      game: [`--take=${take}`],
    });
    const read = () => readFileSync(path.join(home, "play.log"), "utf8");
    const until = Date.now() + TIME_LIMIT_MS;
    const watch = setInterval(() => {
      if (Date.now() > until || brokeHere(read())) child.kill("SIGKILL");
    }, 2000);
    const [code] = await once(child, "exit");
    clearInterval(watch);
    const log = read();
    const film = readFilm(log);
    console.log(`\n== ${take}`);
    for (const line of film.table) console.log(line);
    if (code !== 0 || film.stills.length < 16) {
      console.log(log.trimEnd().split("\n").slice(-20).join("\n"));
      throw new Error(`${take} stopped early, exit ${code}`);
    }
    if (values.dry) continue;
    const { mp4, sheet, from } = cut(out, take, film.stills);
    console.log(
      `the mp4 starts at film second ${from.toFixed(2)}; pictures at ${film.stills.join(" ")}`,
    );
    console.log(`${mp4}\n${sheet}`);
  }
}

if (isMain(import.meta.url)) {
  main().catch((error) => {
    console.error(`pit-blast-film: ${error.message}`);
    process.exit(1);
  });
}
