#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { appendFileSync, readFileSync } from "node:fs";
import { isMain } from "../lib/cli.mjs";
import { gitLines } from "../lib/git.mjs";
import { matchContractPacks } from "./contract-packs.mjs";

const GODOT_PATTERN = /^sketches\/core-loop\//;
const GODOT_MEDIUM_THRESHOLD = 4;
const GODOT_SHARD_THRESHOLD = 8;
// quirk: a batch of 300 files gave each of 4 machines about an hour of tests, and GitHub stops the job at 45 minutes.
// quirk: 8 leaves 12 of the 20 machines to everyone else.
const GODOT_BATCH_THRESHOLD = 60;
const GODOT_PARK_PATTERN = /^sketches\/core-loop\/(?:.*\/)?(?:parks?\/|park_[^/]*$)/;
const GODOT_HUB_PATTERN =
  /^sketches\/core-loop\/(?:src\/game\.gd|src\/movement\/(?:intent|tuning|augments)\.gd|src\/core\/(?:palette|class_def|event_kinds|game_events|run_state|ability_state|profile|park_defs|stage_defs|sim_clock)\.gd|src\/build\/(?:parts|part_offers)\.gd|src\/combat\/(?:threat_grammar|warden|roster|weapons)\.gd|src\/world\/(?:terrain|director|world)\.gd|src\/presentation\/(?:sfx_bank|harmony|audio|hero_assets)\.gd|tests\/support\/.*\.gd|tools\/bot_driver\.gd)$/;
const NODE_PATTERN =
  /^(package\.json|package-lock\.json|scripts\/|tests\/|tools\/|project-guide\/handoff\/sitting-kit\/|\.agents\/hooks\/|\.github\/(?:workflows|actions)\/)/;
const DOCS_PATTERN =
  /(\.md$|^project-guide\/handoff\/(?:KNOWN-FAILING\.tsv|WEEKLY\.tsv|UI-FINDINGS\.tsv|PLAY-FINDINGS\.tsv)|^\.agents\/(?:agents|rules|hooks\.json|hooks\/)|^\.claude\/agents\/|^scripts\/(?:check-docs|check-project|check-node-arch|check-agents|brief-check|known-failing|ui-audit|ledger-audit|ingest-sitting|gate\/weekly))/;
const READY_PATTERN = /^scripts\/(?:ready(?:-warnings)?\.|lib\/ready-state\.|load-check\.)/;
const WORKFLOW_PATTERN = /^(\.github\/(?:workflows|actions)\/|scripts\/ci\/)/;
const MODELS_PATTERN =
  /^(?:sketches\/core-loop\/assets\/(?:models|cosmetics)\/|sketches\/core-loop\/assets\/(?:registry\.json|shaders\/park_prop\.gdshader)$|sketches\/core-loop\/tools\/blender\/park\/props\/kit\.py$|sketches\/core-loop\/src\/(?:presentation\/(?:spillway_scenery|dig_scenery|stoker_view)|world\/(?:enemy_camp_bodies|crew_defs))\.gd$|scripts\/model-check(?:\.baseline\.json|\.mjs)$|scripts\/(?:lib\/)?(?:motion-[a-z]+|glb-motion|prop-stuff|stoker-models)(?:\.test)?\.(?:mjs|json)$)/;

export function classifyAffected(changedFiles, { full = false } = {}) {
  const files = [...new Set(changedFiles.filter(Boolean))];
  if (full || files.length === 0) {
    return {
      full: true,
      lint: true,
      docs: true,
      node: true,
      godot: true,
      ready: true,
      models: true,
      godot_shards: 1,
      godot_matrix: "[1]",
      changedCount: files.length,
    };
  }
  const workflowTouched = files.some((f) => WORKFLOW_PATTERN.test(f));
  const godotFiles = files.filter((f) => GODOT_PATTERN.test(f));
  const godot = godotFiles.length > 0 || matchContractPacks(files).length > 0;
  const godotWide =
    godot &&
    (godotFiles.length >= GODOT_SHARD_THRESHOLD ||
      godotFiles.some((f) => GODOT_PARK_PATTERN.test(f) || GODOT_HUB_PATTERN.test(f)));
  const godotMedium = godot && !godotWide && godotFiles.length >= GODOT_MEDIUM_THRESHOLD;
  const godotBatch = godotFiles.length >= GODOT_BATCH_THRESHOLD;
  const godot_shards = godotBatch ? 8 : godotWide ? 4 : godotMedium ? 2 : 1;
  const godot_matrix = JSON.stringify(Array.from({ length: godot_shards }, (_, i) => i + 1));
  const node = workflowTouched || godot || files.some((f) => NODE_PATTERN.test(f));
  const docs = workflowTouched || files.some((f) => DOCS_PATTERN.test(f));
  return {
    full: false,
    lint: true,
    docs,
    node,
    godot,
    // quirk: the ready check also runs when only the check itself changed.
    ready: godot || files.some((f) => READY_PATTERN.test(f)),
    models: workflowTouched || files.some((f) => MODELS_PATTERN.test(f)),
    godot_shards,
    godot_matrix,
    changedCount: files.length,
  };
}

export function diffFiles(baseRef, { cwd = process.cwd(), spawn = spawnSync } = {}) {
  try {
    return gitLines(["diff", "--name-only", `${baseRef}...HEAD`], { cwd, spawn });
  } catch (error) {
    throw new Error(`git diff against ${baseRef} failed: ${error.message}`, { cause: error });
  }
}

function parseArgs(argv) {
  const opts = {
    base: null,
    full: false,
    stdin: false,
    githubOutput: process.env.GITHUB_OUTPUT || null,
  };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--base") {
      if (i + 1 >= argv.length) throw new Error("--base requires a value");
      opts.base = argv[++i];
    } else if (arg === "--full") {
      opts.full = true;
    } else if (arg === "--stdin") {
      opts.stdin = true;
    } else if (arg === "--github-output") {
      if (i + 1 >= argv.length) throw new Error("--github-output requires a value");
      opts.githubOutput = argv[++i];
    } else {
      throw new Error(`unknown argument: ${arg}`);
    }
  }
  return opts;
}

if (isMain(import.meta.url)) {
  try {
    const opts = parseArgs(process.argv.slice(2));
    let files = [];
    let full = opts.full;
    if (!full) {
      if (opts.stdin) {
        files = readFileSync(0, "utf8")
          .split("\n")
          .map((line) => line.trim())
          .filter(Boolean);
      } else if (opts.base) {
        files = diffFiles(opts.base);
      } else {
        full = true;
      }
    }
    const result = classifyAffected(files, { full });
    console.log(JSON.stringify(result));
    if (opts.githubOutput) {
      const lines =
        Object.entries(result)
          .map(([k, v]) => `${k}=${v}`)
          .join("\n") + "\n";
      appendFileSync(opts.githubOutput, lines);
    }
  } catch (error) {
    console.error(`affected: ${error.message}`);
    process.exitCode = 2;
  }
}
