#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import {
  copyFileSync,
  cpSync,
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import { isMain, parseCliArgs, REPO_ROOT } from "./lib/cli.mjs";
import { checkPack, godot, probeDifferences } from "./export-pack-check.mjs";
import { firstError } from "./lib/exit-noise.mjs";
import { launch, played, userDir } from "./lib/play-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import { stageProject } from "./lib/split-materials.mjs";
import { selfPlayPresetText } from "./sketch-export.mjs";

const HELP = `Does an exported game behave like the source? Both run side by side, without a window or a sound.

  node scripts/export-play-check.mjs                  builds a private game for this computer first
  node scripts/export-play-check.mjs --program=<file> asks a program that was exported with --self-play
  --whole                                             then plays all parks in the program (about 25 minutes more)

1. The program holds every file it needs (scripts/export-pack-check.mjs).
2. Each says how it wraps text, loads every sound, table, script and scene, and opens Camp and its stations.
3. Each goes on with a save of an older version and plays one park.
Everything stays under artifacts/local/: nothing is installed or sent. Ends with 1 and a list when the two differ.`;

const PROJECT = path.join(REPO_ROOT, "sketches/core-loop");
const OLD_SAVE = path.join(PROJECT, "tests/fixtures/save_of_2026_12_20");
const SAVE_NAME = "export-check";
const PART_MS = 15 * 60 * 1000;
const PROBE = ["--self-play-script=res://tools/export_probe.gd"];
const OLD_SAVE_PLAY = [
  "--self-play-watch=1",
  "--self-play-hold=1",
  "--self-play-seed=1",
  "--self-play-continue=1",
  "--self-play-until=3",
  "--tune=pilot.hurt_mult=0.05",
  "--tune-unruled",
];

// quirk: a release program prints no SCRIPT ERROR, so such a fault shows only as a line that is missing or other.
export function gameFaults({ log, code }, goal, platform = process.platform) {
  const error = firstError(log, platform);
  return [
    ...(error ? [`says ${error}`] : []),
    ...(goal.test(log) ? [] : [`never said ${goal}`]),
    ...(code === 0 ? [] : [`ended with ${code}`]),
  ];
}

export function playDifferences(source, program) {
  const steps = (log) =>
    [
      ...log.matchAll(/^self-play: (carry .*|ring_stage .*|stage \d+ (?:entered|exit taken).*)$/gm),
    ].map(([, said]) => said.replace(/ at [\d.]+ s.*$/, "").trim());
  const [want, got] = [steps(source), steps(program)];
  if (want.length === 0) return ["the source played nothing"];
  const longer = want.length >= got.length ? want : got;
  return longer
    .map((_, i) => [want[i] ?? "nothing", got[i] ?? "nothing"])
    .filter(([line, other]) => line !== other)
    .map(([line, other]) => `the source says "${line}", the program "${other}"`);
}

const PARTS = [
  {
    name: "probe",
    game: PROBE,
    differences: probeDifferences,
    goal: /^PROBE camp open true$[^]*^PROBE END$/m,
  },
  {
    name: "old-save",
    game: OLD_SAVE_PLAY,
    differences: playDifferences,
    goal: /^self-play: stage 3 entered/m,
    save: OLD_SAVE,
  },
];

function build(out) {
  if (process.platform === "darwin") {
    const made = spawnSync(
      process.execPath,
      [path.join(REPO_ROOT, "scripts/sketch-export-mac.mjs"), "--self-play"],
      { encoding: "utf8", stdio: ["ignore", "pipe", "inherit"] },
    );
    const program = made.stdout.match(/^executable: (.+)$/m)?.[1];
    if (made.status !== 0 || !program) throw new Error(`the export failed\n${made.stdout}`);
    return program;
  }
  const staging = path.join(out, "project");
  const own = ["project.godot", "export_presets.cfg"];
  stageProject(PROJECT, staging, own);
  copyFileSync(path.join(PROJECT, own[0]), path.join(staging, own[0]));
  const presets = readFileSync(path.join(PROJECT, own[1]), "utf8");
  writeFileSync(path.join(staging, own[1]), selfPlayPresetText(presets));
  const program = path.join(out, "core-loop.x86_64");
  godot(out, "export", ["--headless", "--path", staging, "--export-release", "Linux x64", program]);
  return program;
}

// quirk: a Mac app keeps its pack in Resources, beside the folder of its program.
function packOf(program) {
  const resources = path.join(path.dirname(program), "../Resources");
  if (!existsSync(resources)) return program;
  return path.join(
    resources,
    readdirSync(resources).find((name) => name.endsWith(".pck")),
  );
}

async function play(out, program, game, save) {
  if (save) cpSync(save, path.join(userDir(out), `self-play-${SAVE_NAME}`), { recursive: true });
  const child = launch(out, {
    program,
    headless: true,
    engine: ["--fixed-fps", "90"],
    game: ["--self-play", `--self-play-save=${SAVE_NAME}`, ...game],
  });
  const guard = setTimeout(() => process.kill(-child.pid, "SIGTERM"), PART_MS);
  const code = await played(child).finally(() => clearTimeout(guard));
  return { code, log: readFileSync(path.join(out, "play.log"), "utf8") };
}

async function compare(out, program, { name, game, differences, goal, save }) {
  const [source, exported] = await Promise.all([
    play(path.join(out, `${name}-source`), undefined, game, save),
    play(path.join(out, `${name}-program`), program, game, save),
  ]);
  const problems = differences(source.log, exported.log);
  for (const [who, run] of Object.entries({ source, program: exported }))
    problems.push(...gameFaults(run, goal).map((fault) => `the ${who} ${fault}`));
  console.log(`${name}: ${problems.length ? "FAIL" : "the same"}`);
  for (const problem of problems.slice(0, 40)) console.log(`  ${problem}`);
  return problems.length;
}

async function main() {
  const { values } = parseCliArgs(process.argv.slice(2), {
    flags: ["help", "whole"],
    values: ["program"],
  });
  if (values.help) return console.log(HELP);
  await enterQueue({ cores: CORES.drawn, kind: "headless", label: "export-play-check" });
  const stamp = new Date().toISOString().replace(/[:.]/g, "-");
  const out = path.join(REPO_ROOT, "artifacts/local/export-play-check", stamp);
  mkdirSync(out, { recursive: true });
  console.log(out);
  const program = values.program ? path.resolve(values.program) : build(out);
  console.log(`program: ${program}`);
  const { problems } = checkPack(packOf(program), { out });
  console.log(`files: ${problems.length ? "FAIL" : "all there"}`);
  for (const problem of problems.slice(0, 40)) console.log(`  ${problem}`);
  let bad = problems.length;
  for (const part of PARTS) bad += await compare(out, program, part);
  if (values.whole) {
    const whole = [path.join(REPO_ROOT, "scripts/whole-run.mjs"), `--program=${program}`];
    bad += spawnSync(process.execPath, whole, { stdio: "inherit" }).status === 0 ? 0 : 1;
  }
  console.log(`export play check: ${bad ? "FAIL" : "PASS"}`);
  process.exitCode = bad ? 1 : 0;
}

if (isMain(import.meta.url))
  main().catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
