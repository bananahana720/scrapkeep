#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import {
  hardenGamescopeLaunch,
  parseSize,
  resolveGodotBinary,
  whichTool,
} from "../dev-console.mjs";
import { REPO_ROOT, isMain } from "../lib/cli.mjs";
import { configuredGodotBin, godotStateEnv } from "../lib/godot-runtime.mjs";
import {
  FILMS,
  FILM_OF,
  READERS,
  filmArgs,
  judgeSheet,
  parseNdjson,
  readerBrief,
  readerPack,
} from "./lib.mjs";
import { claimState, KEEP_SWITCH, settleState } from "../lib/run-state.mjs";

const root = REPO_ROOT;
const sketch = path.join(root, "sketches/core-loop");

export function parseEyeArgs(argv = process.argv.slice(2)) {
  const opts = {
    persona: null,
    film: null,
    seed: 1,
    pilot: "",
    world: 1,
    plant: "",
    deathAt: 0,
    out: null,
    from: null,
    xvfb: true,
    gpu: false,
    look: false,
    size: "1280x720",
  };
  for (const arg of argv) {
    const [k, v] = arg.replace(/^--/, "").split("=");
    if (k === "persona") opts.persona = v;
    else if (k === "film") opts.film = v;
    else if (k === "seed") opts.seed = Number(v);
    else if (k === "pilot") opts.pilot = v;
    else if (k === "world") opts.world = Number(v);
    else if (k === "plant") opts.plant = v;
    else if (k === "death-at") opts.deathAt = Number(v);
    else if (k === "out") opts.out = path.resolve(v);
    else if (k === "from") opts.from = path.resolve(v);
    else if (k === "size") opts.size = parseSize(v).text;
    else if (k === "no-xvfb") opts.xvfb = false;
    else if (k === "gpu") opts.gpu = opts.look = true;
    else if (k === "look") opts.look = true;
    else if (arg === KEEP_SWITCH) continue;
    else throw new Error("unknown option " + arg);
  }
  if (!READERS[opts.persona]) {
    throw new Error("--persona must be one of " + Object.keys(READERS).join(", "));
  }
  const film = opts.film || FILM_OF[opts.persona] || "whole";
  if (!FILMS[film]) {
    throw new Error("--film must be one of " + Object.keys(FILMS).join(", "));
  }
  return { ...opts, film };
}

export function buildEyeLaunchSpec({
  godotBin,
  sketchDir = sketch,
  filmUserArgs = [],
  gpu = false,
  xvfb = true,
  size = "1280x720",
  platform = process.platform,
  baseEnv = process.env,
  stateDir,
  findTool = whichTool,
  hardenGamescope = hardenGamescopeLaunch,
} = {}) {
  if (!godotBin) {
    throw new Error("buildEyeLaunchSpec requires godotBin");
  }
  const parsedSize = parseSize(size);
  const env = stateDir ? godotStateEnv(stateDir, { baseEnv, platform }) : { ...baseEnv };
  const makeGameArgs = (useSoftwareDriver) => [
    ...(useSoftwareDriver ? ["--rendering-driver", "opengl3"] : []),
    "--audio-driver",
    "Dummy",
    "--resolution",
    parsedSize.text,
    "--fixed-fps",
    "30",
    "--path",
    sketchDir,
    "--",
    ...filmUserArgs,
  ];

  const hasDisplay = Boolean(baseEnv?.DISPLAY || baseEnv?.WAYLAND_DISPLAY);
  const needsWrapper = platform === "linux" && xvfb && (!gpu || !hasDisplay);

  if (!needsWrapper) {
    return {
      command: godotBin,
      args: makeGameArgs(!gpu),
      wrapper: "none",
      software: !gpu,
      env,
      size: parsedSize,
    };
  }

  const xvfbBin = !gpu ? findTool("xvfb-run") : null;
  if (xvfbBin) {
    return {
      command: xvfbBin,
      args: [
        "-a",
        "-s",
        `-screen 0 ${parsedSize.width}x${parsedSize.height}x24`,
        godotBin,
        ...makeGameArgs(true),
      ],
      wrapper: "xvfb-run",
      software: true,
      env,
      size: parsedSize,
    };
  }

  const gamescopeBin = findTool("gamescope");
  if (gamescopeBin) {
    const rawSpec = {
      command: gamescopeBin,
      args: [
        "--backend",
        "headless",
        "-W",
        String(parsedSize.width),
        "-H",
        String(parsedSize.height),
        "--",
        godotBin,
        ...makeGameArgs(false),
      ],
      wrapper: "gamescope",
      software: false,
      size: parsedSize,
    };
    return hardenGamescope(rawSpec, env);
  }

  const xvfbFallback = gpu ? findTool("xvfb-run") : null;
  if (xvfbFallback) {
    return {
      command: xvfbFallback,
      args: [
        "-a",
        "-s",
        `-screen 0 ${parsedSize.width}x${parsedSize.height}x24`,
        godotBin,
        ...makeGameArgs(true),
      ],
      wrapper: "xvfb-run",
      software: true,
      env,
      size: parsedSize,
    };
  }

  throw new Error(
    "Cannot launch offscreen capture on Linux: neither 'xvfb-run' nor 'gamescope' was found on PATH. Install 'gamescope' (preferred) or 'xvfb-run', or pass --no-xvfb when a display is already active.",
  );
}

function die(message) {
  console.error("eye: " + message);
  process.exit(1);
}

function resolveEyeGodot() {
  const explicit = configuredGodotBin();
  if (explicit && existsSync(explicit)) return explicit;
  try {
    const found = resolveGodotBinary();
    if (found && existsSync(found)) return found;
  } catch {}
  die("set GODOT_BIN to the Godot 4.7.2 editor (the cloud SessionStart hook does)");
}

export function main(argv = process.argv.slice(2)) {
  let opts;
  try {
    opts = parseEyeArgs(argv);
  } catch (error) {
    die(error.message);
  }
  const { film } = opts;
  const stamp = new Date().toISOString().replace(/[:.]/g, "-");
  const out =
    opts.out || path.join(root, "artifacts/local/redteam", `eye-${opts.persona}-${film}-${stamp}`);
  const filmDir = opts.from || path.join(out, "film");

  if (!opts.from) {
    const godot = resolveEyeGodot();
    mkdirSync(filmDir, { recursive: true });
    let launch;
    try {
      launch = buildEyeLaunchSpec({
        godotBin: godot,
        sketchDir: sketch,
        filmUserArgs: filmArgs({
          film,
          seed: opts.seed,
          pilot: opts.pilot,
          out: filmDir,
          world: opts.world,
          plant: opts.plant,
          deathAt: opts.deathAt,
          live: opts.gpu,
          save: `eye-${film}-${opts.seed}-${Date.now().toString(36)}`,
        }),
        gpu: opts.gpu,
        xvfb: opts.xvfb,
        size: opts.size,
        baseEnv: process.env,
        stateDir: path.join(out, "state"),
      });
    } catch (error) {
      die(error.message);
    }
    const modeNote =
      launch.wrapper === "gamescope"
        ? "gamescope headless compositor"
        : launch.software
          ? "software renderer (~4s per game second)"
          : "GPU renderer";
    console.log(
      `eye: filming ${FILMS[film].says} (${opts.plant ? "CONTROL, plant " + opts.plant : "no plant"}; ${modeNote})`,
    );
    claimState(path.join(out, "state"));
    const run = spawnSync(launch.command, launch.args, {
      encoding: "utf8",
      maxBuffer: 256 * 1024 * 1024,
      env: launch.env,
    });
    writeFileSync(path.join(out, "game.log"), (run.stdout || "") + (run.stderr || ""));
    const said = (run.stdout || "").split("\n").filter((l) => l.startsWith("self-play: "));
    console.log(said.slice(-4).join("\n"));
    if (run.error) die(`failed to start ${launch.command}: ${run.error.message}`);
    if (run.status !== 0) die(`the game quit ${run.status}; see ${path.join(out, "game.log")}`);
    settleState(path.join(out, "state"), { logs: [path.join(out, "game.log")] });
  }

  const rowsPath = path.join(filmDir, "film.ndjson");
  if (!existsSync(rowsPath)) die("no film.ndjson in " + filmDir);
  const pack = readerPack(parseNdjson(readFileSync(rowsPath, "utf8")));
  if (!pack.frames.length) die("the film has no frames");
  const reader = path.join(out, "reader");
  const judge = path.join(out, "judge");
  mkdirSync(reader, { recursive: true });
  mkdirSync(judge, { recursive: true });
  for (const f of pack.frames) {
    copyFileSync(
      path.join(filmDir, f.file),
      path.join(reader, String(f.n).padStart(3, "0") + ".jpg"),
    );
  }
  writeFileSync(
    path.join(reader, "BRIEF.md"),
    readerBrief(opts.persona, pack, { look: opts.look }),
  );
  writeFileSync(path.join(judge, "SHEET.md"), judgeSheet(pack));
  console.log(
    `eye: ${pack.frames.length} pictures, ${pack.sets.length} moments with a lead-in\n  reader: ${reader}\n  judge:  ${path.join(judge, "SHEET.md")}`,
  );
}

if (isMain(import.meta.url)) main();
