#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { ensureNodeModules } from "../ensure-node-modules.mjs";
import { REPO_ROOT, isMain } from "../lib/cli.mjs";
import { globToRegExp } from "../lib/fs-walk.mjs";

const root = REPO_ROOT;

function expandToken(token, baseDir = root) {
  if (!token.includes("*")) return [token];
  const dir = path.dirname(token);
  const regex = globToRegExp(path.basename(token));
  return readdirSync(path.join(baseDir, dir))
    .filter((name) => regex.test(name))
    .sort()
    .map((name) => path.posix.join(dir, name));
}

export const EXCLUDED_TESTS = Object.freeze({
  "scripts/alpha-completeness-behavioral.live.test.mjs":
    "starts the real Godot on the imported project, and the node-tests job has neither; the completeness-live job in .github/workflows/ci.yml runs it",
  "scripts/alpha-completeness-gate.live.test.mjs":
    "starts the real Godot on the imported project, and the node-tests job has neither; the completeness-live job in .github/workflows/ci.yml runs it",
  "scripts/budget-audit.test.mjs":
    "audits every model in sketches/core-loop/assets/registry.json, which the node-tests partial checkout leaves out of sketches/core-loop/assets/models/; scripts/sketch-fast.mjs runs it on a full checkout through NODE_PATH_RULES",
  "scripts/far-faults.test.mjs":
    "scans the park prop models under sketches/core-loop/assets/models/park/props/, which the node-tests partial checkout leaves out; scripts/sketch-fast.mjs runs it on a full checkout through NODE_PATH_RULES",
});
export const OWN_JOB_TESTS = Object.freeze([
  "scripts/alpha-completeness-behavioral.live.test.mjs",
  "scripts/alpha-completeness-gate.live.test.mjs",
]);
const EXCLUDED_TEST_SET = new Set(Object.keys(EXCLUDED_TESTS));

export function resolveTestFiles(testScript, baseDir = root) {
  const prefix = "node --test ";
  if (!testScript.startsWith(prefix)) {
    throw new Error(`expected package.json "test" script to start with "${prefix}"`);
  }
  const tokens = testScript.slice(prefix.length).trim().split(/\s+/).filter(Boolean);
  return [...new Set(tokens.flatMap((token) => expandToken(token, baseDir)))];
}

export function resolveCiTestFiles(testScript, baseDir = root, excluded = EXCLUDED_TEST_SET) {
  return resolveTestFiles(testScript, baseDir).filter((file) => !excluded.has(file));
}

const SKIP_DISCOVERY_DIRS = new Set([
  ".git",
  "node_modules",
  "dist",
  "artifacts",
  ".cache",
  ".pstack",
  ".claude",
]);
const SKIP_DISCOVERY_REL = new Set([
  "tests/legacy",
  "tests/fixtures",
  "sketches/core-loop/assets",
  "sketches/core-loop/src",
  "sketches/core-loop/tests",
]);
const TEST_FILE_RE = /\.test\.(?:m?js|cjs)$/;

export function discoverRepoTestFiles(baseDir = root) {
  const found = [];
  function walk(relDir) {
    const absDir = relDir ? path.join(baseDir, relDir) : baseDir;
    for (const entry of readdirSync(absDir, { withFileTypes: true })) {
      if (entry.name.startsWith(".godot")) continue;
      const rel = relDir ? path.posix.join(relDir, entry.name) : entry.name;
      if (entry.isDirectory()) {
        if (SKIP_DISCOVERY_DIRS.has(entry.name) || SKIP_DISCOVERY_REL.has(rel)) continue;
        walk(rel);
      } else if (entry.isFile() && TEST_FILE_RE.test(entry.name)) {
        found.push(rel);
      }
    }
  }
  walk("");
  return found.sort();
}

export function shuffleFiles(files, seed) {
  let state = seed >>> 0;
  const next = () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = Math.imul(state ^ (state >>> 15), 1 | state);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const copy = [...files];
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(next() * (i + 1));
    [copy[i], copy[j]] = [copy[j], copy[i]];
  }
  return copy;
}

export function parseShardSpec(shard) {
  if (!/^\d+\/\d+$/.test(shard)) {
    throw new Error(`--shard must be INDEX/TOTAL (for example 1/2); got "${shard}"`);
  }
  const [index, total] = shard.split("/").map(Number);
  if (index < 1 || total < 1 || index > total) {
    throw new Error(`--shard ${shard} out of range`);
  }
  return { index, total };
}

export const FFMPEG_TESTS = Object.freeze([
  "scripts/audio-gate.test.mjs",
  "scripts/brief-check.test.mjs",
  "scripts/gate/sound-receipts.test.mjs",
  "scripts/music-checks.test.mjs",
]);
const FFMPEG_TEST_SET = new Set(FFMPEG_TESTS);

export const DEFAULT_FILE_MS = 500;
export const DURATION_HINTS_MS = {
  "scripts/music-checks.test.mjs": 8_500,
  "music-checks.test.mjs": 8_500,
  "scripts/import-stamp.test.mjs": 4_200,
  "import-stamp.test.mjs": 4_200,
  "scripts/audio-gate.test.mjs": 4_000,
  "audio-gate.test.mjs": 4_000,
  "scripts/alpha-rc.test.mjs": 3_800,
  "alpha-rc.test.mjs": 3_800,
  "scripts/sketch-smoke.test.mjs": 3_300,
  "sketch-smoke.test.mjs": 3_300,
  "scripts/budget-audit.test.mjs": 2_100,
  "budget-audit.test.mjs": 2_100,
  "scripts/sketch-fast.test.mjs": 2_000,
  "sketch-fast.test.mjs": 2_000,
  "scripts/sketch-lint.test.mjs": 1_900,
  "sketch-lint.test.mjs": 1_900,
  "scripts/gauntlet/page.test.mjs": 1_700,
  "page.test.mjs": 1_700,
  "scripts/gate/sound-receipts.test.mjs": 1_700,
  "sound-receipts.test.mjs": 1_700,
  "scripts/gate/sitting-producers.test.mjs": 1_600,
  "sitting-producers.test.mjs": 1_600,
  "scripts/gauntlet/eyes.test.mjs": 1_600,
  "eyes.test.mjs": 1_600,
  "tests/sprint-close.test.js": 1_600,
  "sprint-close.test.js": 1_600,
  "scripts/brief-check.test.mjs": 1_500,
  "brief-check.test.mjs": 1_500,
  "tests/check-docs.test.js": 1_500,
  "check-docs.test.js": 1_500,
  "scripts/dev-console.test.mjs": 1_400,
  "dev-console.test.mjs": 1_400,
  "scripts/gate/pc.test.mjs": 1_400,
  "pc.test.mjs": 1_400,
  "tests/antigravity-hooks.test.js": 1_400,
  "antigravity-hooks.test.js": 1_400,
  "scripts/gate/look-receipts.test.mjs": 1_200,
  "look-receipts.test.mjs": 1_200,
  "scripts/music-checks-deps.test.mjs": 1_000,
  "music-checks-deps.test.mjs": 1_000,
  "scripts/export-include-check.test.mjs": 900,
  "export-include-check.test.mjs": 900,
  "scripts/gate/display-run.test.mjs": 900,
  "display-run.test.mjs": 900,
  "scripts/gauntlet/round.test.mjs": 900,
  "round.test.mjs": 900,
  "scripts/wave-state.test.mjs": 900,
  "wave-state.test.mjs": 900,
  "scripts/check-node-arch.test.mjs": 800,
  "check-node-arch.test.mjs": 800,
  "tests/asset-inspect.test.js": 800,
  "asset-inspect.test.js": 800,
  "tests/check-agents.test.js": 800,
  "check-agents.test.js": 800,
  "scripts/alpha-completeness-gate.test.mjs": 700,
  "alpha-completeness-gate.test.mjs": 700,
  "scripts/ci/node-tests.test.mjs": 700,
  "node-tests.test.mjs": 700,
  "scripts/fold-registry.test.mjs": 700,
  "fold-registry.test.mjs": 700,
  "scripts/sketch-nightly.test.mjs": 700,
  "sketch-nightly.test.mjs": 700,
  "tests/check-scope.test.js": 700,
  "check-scope.test.js": 700,
  "scripts/ci/selection-mutation.test.mjs": 600,
  "selection-mutation.test.mjs": 600,
  "scripts/gate/band-receipts.test.mjs": 600,
  "band-receipts.test.mjs": 600,
  "scripts/known-failing.test.mjs": 600,
  "known-failing.test.mjs": 600,
  "scripts/play.resolve.test.mjs": 600,
  "play.resolve.test.mjs": 600,
  "tests/play.test.js": 600,
  "play.test.js": 600,
  "scripts/hooks/pre-push.test.mjs": 200,
  "pre-push.test.mjs": 200,
};

export function estimateFileMs(file, hints = DURATION_HINTS_MS) {
  return hints[file] ?? hints[path.posix.basename(file)] ?? DEFAULT_FILE_MS;
}

export function partitionDurationShards(files, total, hints = DURATION_HINTS_MS) {
  const shards = Array.from({ length: total }, () => ({ totalMs: 0, files: [] }));
  const ranked = files
    .map((file, order) => ({ file, order, ms: estimateFileMs(file, hints) }))
    .sort((a, b) => b.ms - a.ms || a.order - b.order);
  const pinned = [];
  const rest = [];
  for (const item of ranked) {
    if (FFMPEG_TEST_SET.has(item.file)) pinned.push(item);
    else rest.push(item);
  }
  for (const item of pinned) {
    shards[0].files.push(item.file);
    shards[0].totalMs += item.ms;
  }
  for (const item of rest) {
    let lightest = shards[0];
    for (let i = 1; i < shards.length; i++) {
      if (shards[i].totalMs < lightest.totalMs) lightest = shards[i];
    }
    lightest.files.push(item.file);
    lightest.totalMs += item.ms;
  }
  return shards;
}

export function selectShardFiles(
  files,
  { shard = null, shuffle = false, seed = null, hints = DURATION_HINTS_MS } = {},
) {
  if (shard != null && shuffle && seed === null) {
    throw new Error(
      "--shard with --shuffle requires an explicit --seed so all shards partition identically",
    );
  }
  if (shard == null) {
    return shuffle ? shuffleFiles(files, seed ?? 1) : [...files];
  }
  const { index, total } = parseShardSpec(shard);
  const shardFiles = partitionDurationShards(files, total, hints)[index - 1].files;
  if (!shuffle) return shardFiles;
  const shardSeed = ((seed ?? 1) ^ Math.imul(index, 0x9e3779b1)) >>> 0;
  return shuffleFiles(shardFiles, shardSeed);
}

export function buildNodeTestArgs(
  files,
  { shard = null, shuffle = false, seed = null, hints = DURATION_HINTS_MS } = {},
) {
  const selected = selectShardFiles(files, { shard, shuffle, seed, hints });
  if (files.length === 0) {
    throw new Error("no test files resolved to run");
  }
  if (selected.length === 0) return null;
  return ["--test", ...selected];
}

function parseArgs(argv) {
  const opts = { shard: null, shuffle: false, seed: null, dryRun: false };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--shard") {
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
    } else if (arg === "--dry-run") {
      opts.dryRun = true;
    } else {
      throw new Error(`unknown argument: ${arg}`);
    }
  }
  return opts;
}

if (isMain(import.meta.url)) {
  try {
    const opts = parseArgs(process.argv.slice(2));
    if (opts.shard != null && opts.shuffle && opts.seed === null) {
      throw new Error("--shard with --shuffle requires an explicit --seed");
    }
    const seed = opts.shuffle ? (opts.seed ?? (Date.now() & 0xffffffff) >>> 0) : null;
    const pkg = JSON.parse(readFileSync(path.join(root, "package.json"), "utf8"));
    const files = resolveCiTestFiles(pkg.scripts?.test ?? "", root);
    const args = buildNodeTestArgs(files, { shard: opts.shard, shuffle: opts.shuffle, seed });
    const selected = args ? args.slice(1) : [];
    if (opts.shuffle) {
      console.log(
        `node-tests: selected ${selected.length}/${files.length} files shuffled with seed=${seed}`,
      );
    }
    if (opts.dryRun) {
      console.log(
        JSON.stringify({
          totalFiles: files.length,
          selectedFiles: selected.length,
          shard: opts.shard,
          shuffle: opts.shuffle,
          seed,
          firstFiles: selected.slice(0, 4),
          skipped: args === null,
        }),
      );
      process.exitCode = 0;
    } else if (!args) {
      console.log(`node-tests: shard ${opts.shard} selected 0/${files.length} files; skipping`);
      process.exitCode = 0;
    } else {
      ensureNodeModules(root);
      const ran = spawnSync(process.execPath, args, { cwd: root, stdio: "inherit" });
      if (ran.error) throw ran.error;
      process.exitCode = ran.status ?? 1;
    }
  } catch (error) {
    console.error(`node-tests: ${error.message}`);
    process.exitCode = 2;
  }
}
