#!/usr/bin/env node
import { existsSync, mkdirSync, readFileSync } from "node:fs";
import { once } from "node:events";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";
import { copySave, launch, savePath, userDir } from "./lib/play-runtime.mjs";

const usage = `Usage: node scripts/run-arc.mjs <new folder> [--policy=skipper] [--seed=1] [--save=<folder>] [--table=park] [--minutes=90] [--no-arc] [--self-play-...]
The self-play bot plays the default game without a window. <folder>/arc.ndjson gets one row a second (health, armour, speed, machines near, words on screen) and one for each blow, marked attack and healing; scripts/danger-table.mjs sums them. <folder>/play.log gets the bot's own words.`;

const OWN = /^--(policy|seed|save|minutes|table)=./;
const GAME = "--game=";
const ENDED = /^self-play: (done at|run won at|stalled at|run ended)/m;
const TRACE = "--self-play-trace=";
const TRACE_S = "--self-play-trace-s=";
export const CLOSING_MS = 90_000;

export function finished(log, trace, seconds) {
  if (ENDED.test(log)) return true;
  const last = Number(trace.trimEnd().split("\n").at(-1).split(" ")[0]);
  return seconds > 0 && last >= seconds;
}

export function plan(argv) {
  const [folder, ...rest] = argv;
  if (!folder || folder.startsWith("--")) throw new Error(usage);
  const own = Object.fromEntries(
    rest
      .filter((a) => OWN.test(a))
      .map((a) => [a.slice(2, a.indexOf("=")), a.slice(a.indexOf("=") + 1)]),
  );
  const passed = rest.filter((a) => !OWN.test(a) && !a.startsWith(GAME) && a !== "--no-arc");
  const unknown = passed.filter((a) => !a.startsWith("--self-play-"));
  if (unknown.length) throw new Error(`Unknown argument ${unknown[0]}`);
  const minutes = Number(own.minutes ?? 90);
  if (!(minutes > 0)) throw new Error("--minutes wants a number above 0");
  const out = path.resolve(folder);
  const game = [
    "--self-play",
    `--self-play-policy=${own.policy ?? "skipper"}`,
    `--self-play-seed=${own.seed ?? 1}`,
    ...(rest.includes("--no-arc") ? [] : [`--self-play-arc=${path.join(out, "arc.ndjson")}`]),
    `--table=${own.table ?? "park"}`,
    "--self-play-save=arc",
    ...(own.save ? ["--self-play-continue=1"] : []),
    ...(passed.some((a) => a.startsWith("--self-play-until=")) ? [] : ["--self-play-until=win"]),
    ...passed,
    ...rest.filter((a) => a.startsWith(GAME)).map((a) => a.slice(GAME.length)),
  ];
  return { out, save: own.save, minutes, game };
}

async function main(argv) {
  const { out, save, minutes, game } = plan(argv);
  if (existsSync(out)) throw new Error(`${out} exists; name a new folder`);
  mkdirSync(out, { recursive: true });
  if (save) copySave(savePath(save), path.join(userDir(out), "self-play-arc"));
  const child = launch(out, { game, engine: ["--fixed-fps", "90"], headless: true });
  const stop = () => process.kill(-child.pid, "SIGTERM");
  const value = (flag) => game.find((a) => a.startsWith(flag))?.slice(flag.length);
  const read = (file) => (file && existsSync(file) ? readFileSync(file, "utf8") : "");
  let closing;
  const watch = setInterval(() => {
    const log = read(path.join(out, "play.log"));
    if (closing || !finished(log, read(value(TRACE)), Number(value(TRACE_S) ?? 0))) return;
    closing = setTimeout(() => process.kill(-child.pid, "SIGKILL"), CLOSING_MS);
  }, 5_000);
  const clock = setTimeout(stop, minutes * 60_000);
  process.once("SIGINT", stop);
  process.once("SIGTERM", stop);
  const [code] = await once(child, "exit");
  clearTimeout(clock);
  clearInterval(watch);
  clearTimeout(closing);
  const said = readFileSync(path.join(out, "play.log"), "utf8").split("\n");
  console.log(
    said
      .filter((line) => line.startsWith("self-play:"))
      .slice(-2)
      .join("\n"),
  );
  console.log(`exit ${code}, rows in ${path.join(out, "arc.ndjson")}`);
}

if (isMain(import.meta.url))
  main(process.argv.slice(2)).catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
