#!/usr/bin/env node

import { readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain } from "../lib/cli.ts";
import {
  computeShardStats,
  parseShardSpec,
  partitionWeighted,
  shuffleDeterministic,
} from "../lib/shard.ts";
import { isBot, testScripts } from "../sketch-smoke.mjs";

const root = REPO_ROOT;
const DEFAULT_SKETCH = "sketches/core-loop";
const TIMINGS_FILE = path.join(root, "scripts", "sketch-fast.timings.json");
export const FALLBACK_MS = 10_000;

export function packDurationShards(items, shardCount) {
  return partitionWeighted(
    items.map((item) => ({ item: item.name, weight: item.ms, key: item.name })),
    shardCount,
    { tieBreak: "key" },
  ).map((shard) => ({
    index: shard.index,
    totalMs: shard.totalWeight,
    tests: shard.items,
  }));
}

export function shardStats(shards) {
  const stats = computeShardStats(
    shards.map((s) => ({ index: s.index, totalWeight: s.totalMs, items: s.tests })),
  );
  return {
    shardCount: stats.shardCount,
    totalTests: stats.totalItems,
    totalMs: stats.totalWeight,
    minMs: stats.minWeight,
    maxMs: stats.maxWeight,
    avgMs: stats.avgWeight,
    imbalanceRatio: stats.imbalanceRatio,
  };
}

export function loadNonBotTests(
  sketchDir = path.join(root, DEFAULT_SKETCH),
  timingsPath = TIMINGS_FILE,
) {
  const rawTimings = JSON.parse(readFileSync(timingsPath, "utf8"));
  const timings = rawTimings.tests ?? rawTimings;
  const items = [];
  for (const script of testScripts(sketchDir)) {
    const rel = script.replace(/^res:\/\//, "");
    const source = readFileSync(path.join(sketchDir, rel), "utf8");
    if (isBot(source)) continue;
    const name = path.posix.basename(rel, ".gd");
    const entry = timings[rel];
    const rawMs = typeof entry === "number" ? entry : entry?.ms;
    const ms = Number.isFinite(rawMs) && rawMs >= 0 ? rawMs : FALLBACK_MS;
    items.push({ name, rel, ms });
  }
  return items;
}

function parseArgs(argv) {
  const opts = { shards: null, shard: null, shuffle: false, seed: null };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--shards") {
      if (i + 1 >= argv.length) throw new Error("--shards requires a value");
      opts.shards = Number(argv[++i]);
    } else if (arg === "--shard") {
      if (i + 1 >= argv.length) throw new Error("--shard requires a value");
      opts.shard = argv[++i];
    } else if (arg === "--shuffle") {
      opts.shuffle = true;
    } else if (arg === "--seed") {
      if (i + 1 >= argv.length) throw new Error("--seed requires a value");
      const raw = argv[++i];
      if (raw.trim() === "" || !Number.isFinite(Number(raw))) {
        throw new Error(`--seed must be a finite number; got "${raw}"`);
      }
      opts.seed = Math.trunc(Number(raw)) >>> 0;
    } else {
      throw new Error(`unknown argument: ${arg}`);
    }
  }
  return opts;
}

if (isMain(import.meta.url)) {
  try {
    const opts = parseArgs(process.argv.slice(2));
    const items = loadNonBotTests();
    if (opts.shard) {
      const { index, total } = parseShardSpec(opts.shard, "1/4");
      const shards = packDurationShards(items, total);
      let tests = shards[index - 1].tests;
      if (opts.shuffle) {
        const seed = opts.seed ?? (Date.now() & 0xffffffff) >>> 0;
        tests = shuffleDeterministic(tests, seed);
      }
      console.log(tests.join(","));
    } else {
      const count = opts.shards ?? 4;
      const shards = packDurationShards(items, count);
      const summary = {
        ...shardStats(shards),
        shards: shards.map((s) => ({
          index: s.index,
          tests: s.tests.length,
          estimatedSeconds: Math.round(s.totalMs / 1000),
        })),
      };
      console.log(JSON.stringify(summary, null, 2));
    }
  } catch (error) {
    console.error(`shard-plan: ${error.message}`);
    process.exitCode = 2;
  }
}
