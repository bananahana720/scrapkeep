#!/usr/bin/env node
import { appendFileSync, mkdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";
import { isMain, REPO_ROOT } from "./lib/cli.mjs";
import { firstError } from "./lib/exit-noise.mjs";
import { launch, played } from "./lib/play-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";

const HELP = `One robot plays one run on a fresh save, from the title to the end and back to the title, without a screen.

  node scripts/whole-run.mjs             the run a player gets
  node scripts/whole-run.mjs --beyond    the same run with the stages that are still being built behind it
  node scripts/whole-run.mjs --program=F  the same run in F, a program exported with --self-play

At each border between two parks the game is closed and started again, and the run goes on by Continue.
--seed is the robot's (1), --pilot its pilot. --blows is how hard it is hit, 1 as a player is (0.05): this asks whether
the way is open, not whether the game is fair. Six parks take about 25 minutes in the cloud.
Ends with 0 when the run was won and the title came back; 1 when it stopped, lost its save, or logged an error.`;

const TICKS_PER_SECOND = 90;
const LEG_MS = 40 * 60 * 1000;

const numberIn = (text, pattern) => Number(text.match(pattern)?.[1]);

export const stagesIn = (log) => numberIn(log, /^SCRAPKEEP_MENU_READY .*\bstages=(\d+)/m);

export const goalOf = (leg, stages) => (leg < stages ? String(leg + 1) : "title");

const carries = (log) =>
  [...log.matchAll(/^self-play: carry stage=\d+ (.*)$/gm)].map(([, held]) => held.trim());

// quirk: both games write what the ball holds as park N begins, the one that is closed there and the one that goes on.
export function faultOf(log, code, leg, stages, before = "", platform = process.platform) {
  const error = firstError(log, platform);
  if (error) return error;
  const said = log.match(
    /^self-play: (?:no Continue|stalled|run ended|ending stalled|menus stalled).*$/m,
  )?.[0];
  if (said) return said;
  const began = numberIn(log, /^self-play: stage (\d+) entered/m);
  if (began !== leg) return `began in park ${began || "none"}, not in park ${leg}`;
  const [had, has] = [carries(before).at(-1), carries(log)[0]];
  if (had !== has && before) return `Continue lost something: "${had}" became "${has}"`;
  const end =
    leg < stages
      ? new RegExp(`^self-play: stage ${leg + 1} entered`, "m")
      : /^self-play: run won[^]*^self-play: back at the title/m;
  if (!end.test(log))
    return leg < stages ? `park ${leg + 1} never began` : "the end was not reached";
  return code === 0 ? "" : `the game ended with ${code}`;
}

async function playLeg(out, leg, stages, { seed, pilot, blows, beyond, program }) {
  const child = launch(out, {
    program: program && path.resolve(program),
    headless: true,
    size: "1280x720",
    engine: ["--fixed-fps", String(TICKS_PER_SECOND)],
    game: [
      "--self-play",
      "--self-play-watch=1",
      "--self-play-hold=1",
      "--self-play-save=whole-run",
      `--self-play-seed=${seed}`,
      `--self-play-until=${goalOf(leg, stages)}`,
      ...(pilot ? [`--self-play-pilot=${pilot}`] : []),
      ...(leg > 1 ? ["--self-play-continue=1"] : []),
      ...(beyond ? ["--table=beyond"] : []),
      `--tune=pilot.hurt_mult=${blows}`,
      "--tune-unruled",
    ],
  });
  const guard = setTimeout(() => child.exitCode ?? process.kill(-child.pid, "SIGTERM"), LEG_MS);
  const code = await played(child).finally(() => clearTimeout(guard));
  const log = readFileSync(path.join(out, "play.log"), "utf8");
  appendFileSync(path.join(out, "all.log"), `== park ${leg}\n${log}`);
  return { log, code };
}

async function main() {
  const { values } = parseArgs({
    options: {
      seed: { type: "string", default: "1" },
      pilot: { type: "string" },
      blows: { type: "string", default: "0.05" },
      beyond: { type: "boolean" },
      program: { type: "string" },
      help: { type: "boolean" },
    },
  });
  if (values.help) return console.log(HELP);
  if (!(Number(values.blows) >= 0) || !/^\d+$/.test(values.seed))
    throw new Error("--seed wants a whole number and --blows a number from 0");
  await enterQueue({ cores: CORES.headless, kind: "headless", label: "whole-run" });
  const out = path.join(
    REPO_ROOT,
    "artifacts/local/whole-run",
    new Date().toISOString().replace(/[:.]/g, "-") + (values.program ? "-program" : ""),
  );
  mkdirSync(out, { recursive: true });
  console.log(out);
  let stages = Infinity;
  let before = "";
  for (let leg = 1; leg <= stages; leg++) {
    const { log, code } = await playLeg(out, leg, stages, values);
    stages = stagesIn(log) || stages;
    const fault = faultOf(log, code, leg, stages, before);
    before = log;
    if (fault) throw new Error(`park ${leg}: ${fault}\nRead ${path.join(out, "play.log")}`);
    const seconds = numberIn(log, /^self-play: done at ([\d.]+) s/m);
    console.log(`park ${leg}: done${seconds ? ` in ${Math.round(seconds)} s of play` : ""}`);
  }
  console.log(`The run was won through all ${stages} parks, and the title came back.`);
}

if (isMain(import.meta.url))
  main().catch((err) => {
    console.error(err.message);
    process.exitCode = 1;
  });
