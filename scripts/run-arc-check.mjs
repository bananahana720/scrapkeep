#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";

const usage = `Usage: node scripts/run-arc-check.mjs <new folder> [--seconds=200] [--seed=1] [--policy=skipper] [--twice]
Plays the same seed with no recorder, with it, and with a recorder that nudges the ball once (the planted
fault). Passes when recording changes no second of the run and the nudge does. --twice also plays the
unrecorded run a second time, to tell a game that does not repeat itself from a recorder that changes it.`;

export function firstDifference(a, b) {
  const [left, right] = [a, b].map((text) => text.trimEnd().split("\n"));
  const n = Math.max(left.length, right.length);
  for (let i = 0; i < n; i++)
    if (left[i] !== right[i]) return { line: i + 1, left: left[i] ?? "", right: right[i] ?? "" };
  return null;
}

function play(out, name, args) {
  const folder = path.join(out, name);
  const trace = path.join(out, `${name}.trace`);
  const script = path.join(import.meta.dirname, "run-arc.mjs");
  const ran = spawnSync(process.execPath, [script, folder, `--self-play-trace=${trace}`, ...args], {
    stdio: ["ignore", "inherit", "inherit"],
  });
  if (ran.status !== 0) throw new Error(`run-arc failed for ${name}`);
  return readFileSync(trace, "utf8");
}

function main(argv) {
  const [folder, ...rest] = argv;
  if (!folder || folder.startsWith("--")) throw new Error(usage);
  const value = (name, fallback) =>
    rest.find((a) => a.startsWith(`--${name}=`))?.slice(name.length + 3) ?? fallback;
  const out = path.resolve(folder);
  const same = [
    `--seed=${value("seed", 1)}`,
    `--policy=${value("policy", "skipper")}`,
    `--self-play-trace-s=${value("seconds", 200)}`,
  ];
  const plain = play(out, "plain", [...same, "--no-arc"]);
  const results = [];
  if (rest.includes("--twice"))
    results.push([
      "the game repeats itself",
      !firstDifference(plain, play(out, "again", [...same, "--no-arc"])),
    ]);
  const recorded = play(out, "recorded", same);
  const planted = play(out, "planted", [...same, "--self-play-arc-plant"]);
  const changed = firstDifference(plain, recorded);
  results.push(["recording changes nothing", !changed]);
  const caught = firstDifference(plain, planted);
  results.push(["planted: a recorder that nudges the ball is caught", Boolean(caught)]);
  for (const [label, ok] of results) console.log(`[${label}] -> ${ok ? "PASS" : "FAIL"}`);
  if (changed)
    console.log(`first difference at second ${changed.line}:\n${changed.left}\n${changed.right}`);
  if (caught) console.log(`the nudge showed at second ${caught.line}`);
  console.log(`${plain.trimEnd().split("\n").length} seconds compared`);
  process.exitCode = results.every(([, ok]) => ok) ? 0 : 1;
}

if (isMain(import.meta.url))
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
