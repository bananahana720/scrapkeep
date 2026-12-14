#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { capture, findLane, REPO_ROOT, sealPair, unseal } from "./eyes.mjs";
import { appendEvent } from "./page.mjs";

export const ROOT = path.join(os.homedir(), "scratch", "gauntlet");

function git(args) {
  const res = spawnSync("git", ["-C", REPO_ROOT, ...args], { encoding: "utf8" });
  if (res.status !== 0) throw new Error(`git ${args.join(" ")}: ${res.stderr.trim()}`);
  return res.stdout.trim();
}

export function barPacks(lane, root = ROOT) {
  const dir = path.join(root, "refs", lane);
  if (!existsSync(dir)) return [];
  return readdirSync(dir)
    .filter((d) => /^r\d+$/.test(d) && existsSync(path.join(dir, d, "strip.png")))
    .sort()
    .map((d) => path.join(dir, d));
}

export function pickBar(packs, round) {
  if (packs.length === 0) throw new Error("no bar packs for this lane yet");
  return packs[(round - 1) % packs.length];
}

export function nextRound(lane, root = ROOT) {
  const dir = path.join(root, "rounds", lane);
  if (!existsSync(dir)) return 1;
  const nums = readdirSync(dir)
    .map((d) => Number(d))
    .filter(Number.isInteger);
  return nums.length ? Math.max(...nums) + 1 : 1;
}

export function filmAt(laneKey, sha, root = ROOT) {
  const out = path.join(root, "films", laneKey, sha.slice(0, 12));
  if (existsSync(path.join(out, "strip.png"))) return out;
  const lane = findLane(laneKey);
  capture({ script: lane.script, out, ref: sha, seed: 7, timeoutMs: 900_000 });
  return out;
}

export function judgeBrief({ lane, roundDir }) {
  return `You are a harsh, blind judge of video-game footage. Praise is useless; only a clear pick and a precise gap help.

You judge two packs. Each pack has two sides, X and Y, with labels stripped and sides shuffled:
- Pack 1: ${path.join(roundDir, "judge", "pack1")}
- Pack 2: ${path.join(roundDir, "judge", "pack2")}
In each pack, pair.png stacks X's 8-frame strip (top) over Y's (bottom), timed left to right. Each side folder has strip.png, sheet.png (16 frames), frames/f1.png to f6.png at full size, and clip.mp4 (about 6 seconds at 30 fps). Look at all of it with your image viewer. When motion matters, pull more frames from clip.mp4 with ffmpeg into a scratch folder outside the packs and look at those too.

Judge only this: ${lane.judge}.
Judge what a player would see and feel: quality, clarity, weight, polish, craft. Ignore watermarks, resolution differences and which game you think it is.

For each pack, pick the better side (X or Y, never a tie), give your confidence from 0.5 to 1.0, and name the single biggest visible gap of the losing side against the winner: concrete, visible in the footage, and specific enough that an artist or engineer knows what to change. Then list up to three more gaps.

Read only the two pack folders above. Do not look at git history, branches, other folders, or anything that could tell you where a side came from. Write nothing inside the pack folders.

End your turn with only this JSON:
{"pack1":{"pick":"X","confidence":0.8,"gap":"...","more":["..."]},"pack2":{"pick":"Y","confidence":0.6,"gap":"...","more":["..."]}}`;
}

export function prepareRound({ lane: laneKey, branch, base = "main", root = ROOT }) {
  const lane = findLane(laneKey);
  const round = nextRound(laneKey, root);
  const roundDir = path.join(root, "rounds", laneKey, String(round));
  mkdirSync(roundDir, { recursive: true });
  const newSha = git(["rev-parse", branch]);
  const baseSha = git(["merge-base", newSha, git(["rev-parse", base])]);
  const bar = pickBar(barPacks(laneKey, root), round);
  const newDir = filmAt(laneKey, newSha, root);
  const oldDir = filmAt(laneKey, baseSha, root);
  const keys = path.join(root, "keys", laneKey, String(round));
  sealPair({
    a: newDir,
    b: bar,
    out: path.join(roundDir, "judge", "pack1"),
    key: path.join(keys, "pack1.json"),
  });
  sealPair({
    a: newDir,
    b: oldDir,
    out: path.join(roundDir, "judge", "pack2"),
    key: path.join(keys, "pack2.json"),
  });
  const meta = {
    lane: laneKey,
    round,
    branch,
    new_sha: newSha,
    base_sha: baseSha,
    bar,
    new_dir: newDir,
    old_dir: oldDir,
    keys,
  };
  writeFileSync(path.join(roundDir, "round.json"), JSON.stringify(meta, null, 2) + "\n");
  writeFileSync(path.join(roundDir, "BRIEF.md"), judgeBrief({ lane, roundDir }) + "\n");
  return { ...meta, round_dir: roundDir, brief: path.join(roundDir, "BRIEF.md") };
}

export function parseVerdict(text) {
  const start = text.indexOf("{");
  const end = text.lastIndexOf("}");
  if (start < 0 || end <= start) throw new Error("no JSON object in the judge's answer");
  const v = JSON.parse(text.slice(start, end + 1));
  for (const k of ["pack1", "pack2"]) {
    const pick = String(v?.[k]?.pick ?? "").toUpperCase();
    if (pick !== "X" && pick !== "Y") throw new Error(`${k}.pick must be X or Y`);
    v[k].pick = pick;
  }
  return v;
}

export function decide({ meta, verdict }) {
  const bar = unseal({ key: path.join(meta.keys, "pack1.json"), pick: verdict.pack1.pick });
  const delta = unseal({ key: path.join(meta.keys, "pack2.json"), pick: verdict.pack2.pick });
  const beatsBar = bar.winner === "a";
  const beatsOld = delta.winner === "a";
  return {
    lane: meta.lane,
    round: meta.round,
    bar_pick: beatsBar ? "ours" : "bar",
    bar_conf: verdict.pack1.confidence ?? null,
    bar_gap: verdict.pack1.gap ?? "",
    bar_more: verdict.pack1.more ?? [],
    delta_pick: beatsOld ? "new" : "old",
    delta_conf: verdict.pack2.confidence ?? null,
    delta_gap: verdict.pack2.gap ?? "",
    ship: beatsOld,
  };
}

function main(argv = process.argv.slice(2)) {
  const [command, ...rest] = argv;
  const flags = {};
  for (let i = 0; i < rest.length; i += 2) flags[rest[i].replace(/^--/, "")] = rest[i + 1];
  if (command === "prepare") {
    console.log(
      JSON.stringify(
        prepareRound({ lane: flags.lane, branch: flags.branch, base: flags.base ?? "main" }),
        null,
        2,
      ),
    );
    return 0;
  }
  if (command === "verdict") {
    const roundDir = path.join(ROOT, "rounds", flags.lane, String(flags.round));
    const meta = JSON.parse(readFileSync(path.join(roundDir, "round.json"), "utf8"));
    const verdict = parseVerdict(flags.json ?? readFileSync(flags.file, "utf8"));
    const result = decide({ meta, verdict });
    writeFileSync(
      path.join(roundDir, "verdict.json"),
      JSON.stringify({ verdict, result }, null, 2) + "\n",
    );
    appendEvent(path.join(ROOT, "ledger.json"), {
      kind: "round",
      ...result,
      sha: meta.new_sha,
      new_dir: meta.new_dir,
      old_dir: meta.old_dir,
    });
    console.log(JSON.stringify(result, null, 2));
    return 0;
  }
  console.log(
    "Usage: round.mjs prepare --lane <key> --branch <ref> [--base main]\n       round.mjs verdict --lane <key> --round <n> (--json '<judge json>' | --file <path>)",
  );
  return 2;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    process.exitCode = main();
  } catch (err) {
    console.error(`round: ${err.message}`);
    process.exitCode = 1;
  }
}
