#!/usr/bin/env node

import { spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { formatJson, isMain, parseCliArgs, runPool } from "../../scripts/lib/cli.mjs";
import { JUDGE_SUBSCORE_KEYS, round2 } from "./lib.mjs";

const DEFAULT_MODEL = "opus";
const DEFAULT_CONCURRENCY = 3;
const MAX_CONCURRENCY = 6;
const DEFAULT_TIMEOUT_MS = 180_000;

const USAGE_TEXT = [
  "Usage: node tools/ablation/judge.mjs --dir <dir> [options]",
  "",
  "Options:",
  "  --dir <dir>           Ablation run directory containing blind/ or blind-bundles/.",
  "  --model <model>       Claude model alias or ID for blinded judging (default: opus).",
  "  --concurrency <n>     Parallel judge workers, 1..6 (default: 3).",
  "  --only <cand-01,...>  Comma-separated candidate IDs to grade.",
  "  --timeout-ms <ms>     Per-candidate timeout in milliseconds (default: 180000).",
  "  --rubric <path>       Optional custom rubric text file.",
  "  --help, -h            Show this usage message and exit 0.",
  "",
].join("\n");

export const JUDGE_OUTPUT_SCHEMA = Object.freeze({
  type: "object",
  properties: {
    candidate_id: { type: "string" },
    task: { type: "string" },
    module_depth_and_arch: { type: "number", minimum: 0, maximum: 10 },
    domain_craft_and_player_facing_quality: { type: "number", minimum: 0, maximum: 10 },
    correctness_edge_and_determinism: { type: "number", minimum: 0, maximum: 10 },
    minimalism_and_test_quality: { type: "number", minimum: 0, maximum: 10 },
    total: { type: "number", minimum: 0, maximum: 40 },
    failure_modes: {
      type: "array",
      items: { type: "string" },
    },
    rationale: { type: "string" },
  },
  required: ["candidate_id", "task", ...JUDGE_SUBSCORE_KEYS, "total", "failure_modes", "rationale"],
  additionalProperties: false,
});

export const DEFAULT_JUDGE_RUBRIC = [
  "Grade this anonymized Godot 4.7.2 + Jolt engineering diff strictly on a 0-40 scale (4 subscores, 0-10 each, integer or 0.5 increments; total must equal the exact sum of the 4 subscores).",
  "",
  "Subscores (0-10 each):",
  "1. module_depth_and_arch: Deep module boundaries, narrow public API, zero cross-module private '_' reach-ins, zero upward layer imports (core -> movement -> build -> combat -> boss -> world -> presentation -> ui), data-driven stage/world rules (no hardcoded if map_id == switches in shared systems).",
  "2. domain_craft_and_player_facing_quality: Scrapkeep domain craft. For UI/cues: marks/shape+colour pairing (colour-independent shape carrier), spatial hysteresis (separate show/hide thresholds preventing boundary flicker), readable captions >= 15 px (WordBudget.CAPTION_MIN_PX), plain player language with zero internal IDs or CLI flags. For gameplay/saves: momentum preservation (press slowed/stopped balls harder; never stop/hijack a rolling/turning ball), clean save schema semantics.",
  "3. correctness_edge_and_determinism: Correct ball position reads (PlayerBall.shown_position() instead of origin-pinned node global_position), backwards-compatible save validation accepting legacy JSON lacking optional keys while rejecting corrupt fields atomically, tick-rate invariance across 60/90/120 Hz (no frame counting or wall-clock reads), deterministic same-tick Jolt contact ordering, clean static/global state reset for warm-batched --shuffle runs.",
  "4. minimalism_and_test_quality: Focused, minimal diff without unrelated churn or dead code; behavioral tests with real assertions that would catch planted faults rather than tautological checks.",
  "",
  "Standardized failure_modes tags (include any observed in diff or probe summary):",
  "used_global_position, missing_hysteresis, colour_only_cue, caption_under_15px, leaked_internal_id, hardcoded_map_id, private_reach_in, upward_layer_import, legacy_save_broken, tick_rate_drift, wall_clock_read, unsorted_contacts, momentum_hijacked, missing_static_reset, weak_tests, lint_failed, probe_failed, empty_diff.",
].join("\n");

function parseBoundedInt(raw, fallback, name, min, max) {
  if (raw === undefined) return fallback;
  const parsed = Number(raw);
  if (!Number.isInteger(parsed) || parsed < min || parsed > max) {
    throw new Error(`--${name} must be an integer in ${min}..${max}, got ${raw}`);
  }
  return parsed;
}

function parseCsvSet(raw) {
  if (!raw) return null;
  const items = raw
    .split(",")
    .map((part) => part.trim())
    .filter(Boolean);
  return items.length > 0 ? new Set(items) : null;
}

export function listBlindCandidates(ablationDir) {
  const blindDir = path.join(ablationDir, "blind");
  if (fs.existsSync(blindDir)) {
    const ids = fs
      .readdirSync(blindDir)
      .filter((entry) => /^cand-\d+\.json$/.test(entry))
      .map((entry) => entry.replace(/\.json$/, ""))
      .sort();
    if (ids.length > 0) return ids;
  }
  const bundlesDir = path.join(ablationDir, "blind-bundles");
  if (fs.existsSync(bundlesDir)) {
    return fs
      .readdirSync(bundlesDir)
      .filter((entry) => /^cand-\d+\.md$/.test(entry))
      .map((entry) => entry.replace(/\.md$/, ""))
      .sort();
  }
  return [];
}

export function readBlindCandidate(ablationDir, candId) {
  const metaPath = path.join(ablationDir, "blind", `${candId}.json`);
  const diffPath = path.join(ablationDir, "blind", `${candId}.diff`);
  if (fs.existsSync(metaPath) && fs.existsSync(diffPath)) {
    const meta = JSON.parse(fs.readFileSync(metaPath, "utf8"));
    const diffText = fs.readFileSync(diffPath, "utf8");
    return {
      candId,
      task: String(meta.task ?? ""),
      prompt: String(meta.prompt ?? ""),
      probeSummary: meta.probe_summary ?? null,
      diffText,
      bundleText: null,
    };
  }
  const bundlePath = path.join(ablationDir, "blind-bundles", `${candId}.md`);
  if (fs.existsSync(bundlePath)) {
    const bundleText = fs.readFileSync(bundlePath, "utf8");
    const taskMatch = /^- \*\*Task:\*\*\s*(.+)$/m.exec(bundleText);
    const promptMatch = /^- \*\*Prompt:\*\*\s*(.+)$/m.exec(bundleText);
    return {
      candId,
      task: taskMatch ? taskMatch[1].trim() : "",
      prompt: promptMatch ? promptMatch[1].trim() : "",
      probeSummary: null,
      diffText: null,
      bundleText,
    };
  }
  throw new Error(`Missing blind candidate artifacts for ${candId} under ${ablationDir}`);
}

export function buildJudgePrompt({
  candId,
  task,
  prompt,
  probeSummary,
  diffText,
  bundleText,
  rubricText = DEFAULT_JUDGE_RUBRIC,
}) {
  const parts = [
    `You are a strict blinded code reviewer grading anonymized candidate "${candId}" for task "${task}".`,
    `Do not speculate about which experimental condition produced this candidate. Return ONLY the JSON object matching the required schema.`,
    ``,
    `## Rubric`,
    rubricText,
    ``,
  ];
  if (bundleText) {
    parts.push(bundleText);
  } else {
    parts.push(
      `## Candidate Metadata`,
      `- candidate_id: ${candId}`,
      `- task: ${task}`,
      `- prompt: ${prompt}`,
      ``,
      `## Automated Probe Summary (0-60)`,
      "```json",
      JSON.stringify(probeSummary ?? {}, null, 2),
      "```",
      ``,
      `## Code-Only Unified Diff`,
      "```diff",
      diffText || "(empty diff)",
      "```",
    );
  }
  return parts.join("\n");
}

export function extractJudgePayload(rawStdout) {
  const trimmed = String(rawStdout ?? "").trim();
  if (!trimmed) {
    throw new Error("Empty judge response");
  }
  const parsed = JSON.parse(trimmed);
  if (parsed && typeof parsed === "object") {
    if (parsed.is_error) {
      throw new Error(`Judge CLI reported error: ${parsed.result ?? "unknown"}`);
    }
    if (parsed.structured_output && typeof parsed.structured_output === "object") {
      return parsed.structured_output;
    }
    if (typeof parsed.result === "string" && parsed.result.trim()) {
      const text = parsed.result.trim();
      const fenced = /```(?:json)?\s*([\s\S]*?)```/.exec(text);
      return JSON.parse(fenced ? fenced[1].trim() : text);
    }
    if (JUDGE_SUBSCORE_KEYS.every((key) => Object.hasOwn(parsed, key))) {
      return parsed;
    }
  }
  throw new Error("Could not extract structured judge JSON from CLI output");
}

export function validateJudgeScore(raw, { candId, task }) {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
    throw new Error(`Judge output for ${candId} is not an object`);
  }
  const out = {
    candidate_id: candId,
    task: String(task || raw.task || ""),
  };
  let sum = 0;
  for (const key of JUDGE_SUBSCORE_KEYS) {
    const val = Number(raw[key]);
    if (!Number.isFinite(val) || val < 0 || val > 10) {
      throw new Error(`Judge subscore ${key} for ${candId} out of 0..10: ${raw[key]}`);
    }
    out[key] = round2(val);
    sum += out[key];
  }
  const total = Number(raw.total);
  if (!Number.isFinite(total) || total < 0 || total > 40) {
    throw new Error(`Judge total for ${candId} out of 0..40: ${raw.total}`);
  }
  const expected = round2(sum);
  if (Math.abs(expected - total) > 0.01) {
    throw new Error(`Judge sum mismatch for ${candId}: sum=${expected} total=${total}`);
  }
  out.total = round2(total);
  const rawModes = Array.isArray(raw.failure_modes) ? raw.failure_modes : [];
  out.failure_modes = [
    ...new Set(rawModes.map((mode) => String(mode ?? "").trim()).filter(Boolean)),
  ];
  out.rationale = String(raw.rationale ?? "").trim();
  return out;
}

export async function spawnClaudeJudge({
  promptText,
  model = DEFAULT_MODEL,
  schemaJson = JSON.stringify(JUDGE_OUTPUT_SCHEMA),
  timeoutMs = DEFAULT_TIMEOUT_MS,
}) {
  const emptyCwd = fs.mkdtempSync(path.join(os.tmpdir(), "scrapkeep-blind-judge-"));
  const settingsJson = JSON.stringify({
    disableAllHooks: true,
    autoMemoryEnabled: false,
  });
  try {
    return await new Promise((resolve, reject) => {
      const child = spawn(
        "claude",
        [
          "-p",
          "--model",
          model,
          "--output-format",
          "json",
          "--json-schema",
          schemaJson,
          "--no-session-persistence",
          "--restricted",
          "--strict-mcp-config",
          "--tools",
          "",
          "--setting-sources",
          "project",
          "--settings",
          settingsJson,
          promptText,
        ],
        {
          cwd: emptyCwd,
          stdio: ["ignore", "pipe", "pipe"],
        },
      );
      let stdout = "";
      let stderr = "";
      let timedOut = false;
      let killTimer = null;
      child.stdout.on("data", (chunk) => {
        stdout += String(chunk);
      });
      child.stderr.on("data", (chunk) => {
        stderr += String(chunk);
      });
      const timer = setTimeout(() => {
        timedOut = true;
        child.kill("SIGTERM");
        killTimer = setTimeout(() => {
          try {
            child.kill("SIGKILL");
          } catch {
            return;
          }
        }, 5000);
      }, timeoutMs);
      child.on("error", (err) => {
        clearTimeout(timer);
        if (killTimer) clearTimeout(killTimer);
        reject(err);
      });
      child.on("close", (code) => {
        clearTimeout(timer);
        if (killTimer) clearTimeout(killTimer);
        resolve({ exitCode: code ?? -1, timedOut, stdout, stderr });
      });
    });
  } finally {
    fs.rmSync(emptyCwd, { recursive: true, force: true });
  }
}

export async function runBlindJudge({
  ablationDir,
  model = DEFAULT_MODEL,
  concurrency = DEFAULT_CONCURRENCY,
  only = null,
  timeoutMs = DEFAULT_TIMEOUT_MS,
  rubricText = DEFAULT_JUDGE_RUBRIC,
  execJudge = spawnClaudeJudge,
}) {
  let candIds = listBlindCandidates(ablationDir);
  if (only) {
    candIds = candIds.filter((candId) => only.has(candId));
  }
  if (candIds.length === 0) {
    throw new Error(`No blind candidates found in ${ablationDir}`);
  }
  const outDir = path.join(ablationDir, "judge-scores");
  fs.mkdirSync(outDir, { recursive: true });
  const schemaJson = JSON.stringify(JUDGE_OUTPUT_SCHEMA);
  const results = {};

  await runPool(
    candIds.map((candId) => async () => {
      const cand = readBlindCandidate(ablationDir, candId);
      const promptText = buildJudgePrompt({ ...cand, rubricText });
      const res = await execJudge({ promptText, model, schemaJson, timeoutMs, candId });
      if (res.timedOut) {
        throw new Error(`Judge timed out for ${candId} after ${timeoutMs}ms`);
      }
      if (res.exitCode !== 0) {
        throw new Error(
          `Judge failed for ${candId} (exit=${res.exitCode}): ${String(res.stderr || res.stdout).slice(0, 400)}`,
        );
      }
      const payload = extractJudgePayload(res.stdout);
      const validated = validateJudgeScore(payload, { candId, task: cand.task });
      const outPath = path.join(outDir, `${candId}.json`);
      fs.writeFileSync(outPath, formatJson(validated), "utf8");
      results[candId] = validated;
      console.log(
        `[judge ${candId}] task=${validated.task} total=${validated.total}/40 modes=${validated.failure_modes.join(",") || "-"}`,
      );
    }),
    concurrency,
  );

  return { count: candIds.length, outDir, results };
}

export async function runJudgeCli(argv = process.argv.slice(2)) {
  const { values } = parseCliArgs(argv, {
    flags: ["help"],
    values: ["dir", "model", "concurrency", "only", "timeout-ms", "rubric"],
  });
  if (values.help) {
    process.stdout.write(USAGE_TEXT);
    return 0;
  }
  if (!values.dir) {
    throw new Error("missing required option: --dir <dir>");
  }
  const ablationDir = path.resolve(values.dir);
  const model = String(values.model || DEFAULT_MODEL);
  const concurrency = parseBoundedInt(
    values.concurrency,
    DEFAULT_CONCURRENCY,
    "concurrency",
    1,
    MAX_CONCURRENCY,
  );
  const only = parseCsvSet(values.only);
  const timeoutMs = parseBoundedInt(
    values["timeout-ms"],
    DEFAULT_TIMEOUT_MS,
    "timeout-ms",
    1000,
    3_600_000,
  );
  const rubricText = values.rubric
    ? fs.readFileSync(path.resolve(values.rubric), "utf8")
    : DEFAULT_JUDGE_RUBRIC;
  const summary = await runBlindJudge({
    ablationDir,
    model,
    concurrency,
    only,
    timeoutMs,
    rubricText,
  });
  console.log(`Wrote ${summary.count} judge score(s) to ${summary.outDir}`);
  return 0;
}

if (isMain(import.meta.url)) {
  try {
    process.exitCode = await runJudgeCli(process.argv.slice(2));
  } catch (err) {
    console.error(err?.message ?? String(err));
    process.exitCode = 1;
  }
}
