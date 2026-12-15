#!/usr/bin/env node

import { execFileSync, spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";
import { REPO_ROOT, formatJson, isMain, parseCliArgs, runPool } from "../../scripts/lib/cli.mjs";
import {
  ensureGodotStateDirs,
  isolatedXdgStateEnv,
  resolveGodotBinary,
  withGodotBin,
} from "../../scripts/lib/godot-runtime.mjs";
import { buildReplicateSpecs, normalizePreregSpec } from "./lib.mjs";

const DEFAULT_CONCURRENCY = 2;
const MAX_CONCURRENCY = 6;
const DEFAULT_TIMEOUT_MS = 600_000;

const USAGE_TEXT = [
  "Usage: node tools/ablation/probe.mjs --dir <dir> --probes-dir <dir> [options]",
  "",
  "Options:",
  "  --dir <dir>           Ablation run directory containing preregistration.json and diffs/.",
  "  --probes-dir <dir>    Directory containing held-out probe_<task>.gd (and optional plant_<task>.mjs).",
  "  --base <sha>          Optional base commit SHA for applying diffs (default: replicate condition SHA).",
  "  --concurrency <n>     Parallel probe workers, 1..6 (default: 2).",
  "  --only <A-T1-r1,...>  Comma-separated replicate IDs to probe.",
  "  --timeout-ms <ms>     Per-command timeout in milliseconds (default: 600000).",
  "  --help, -h            Show this usage message and exit 0.",
  "",
].join("\n");

let gitWorktreeQueue = Promise.resolve();

function withGitWorktreeLock(fn) {
  const next = gitWorktreeQueue.then(fn, fn);
  gitWorktreeQueue = next.catch(() => {});
  return next;
}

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

function resolveGitRoot(startDir) {
  try {
    return execFileSync("git", ["rev-parse", "--show-toplevel"], {
      cwd: startDir,
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    }).trim();
  } catch {
    return REPO_ROOT;
  }
}

function runSync(cmd, args, cwd, env = process.env) {
  return execFileSync(cmd, args, {
    cwd,
    env,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
}

function spawnCommand(cmd, args, { cwd, env, timeoutMs }) {
  return new Promise((resolve) => {
    const child = spawn(cmd, args, {
      cwd,
      env,
      stdio: ["ignore", "pipe", "pipe"],
    });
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
    child.on("close", (code) => {
      clearTimeout(timer);
      if (killTimer) clearTimeout(killTimer);
      resolve({
        exitCode: code ?? -1,
        timedOut,
        stdout,
        stderr,
        output: `${stdout}${stderr}`,
      });
    });
  });
}

export function extractCandidateTests(patchText) {
  const tests = new Set();
  for (const line of String(patchText ?? "").split(/\r?\n/)) {
    const match = /^diff --git [a-z]\/(.+?) [a-z]\/(.+?)\s*$/.exec(line);
    if (!match) continue;
    const bPath = match[2];
    if (/^sketches\/core-loop\/tests\/[^/]+_test\.gd$/.test(bPath)) {
      tests.add(bPath);
    } else if (/^sketches\/core-loop\/tests\/unit\/[^/]+_case\.gd$/.test(bPath)) {
      tests.add("sketches/core-loop/tests/unit_suite_test.gd");
    }
  }
  return [...tests].sort();
}

export function parseGodotCheckCounts(output) {
  let passCount = 0;
  let failCount = 0;
  const failedLabels = [];
  let scriptErrors = 0;
  for (const rawLine of String(output ?? "").split(/\r?\n/)) {
    const line = rawLine.trim();
    if (/^SCRIPT ERROR\b/.test(line)) {
      scriptErrors += 1;
      continue;
    }
    const checkMatch = /^\[([^\]]+)\].*->\s*(PASS|FAIL)\b/.exec(line);
    if (!checkMatch) continue;
    if (checkMatch[2] === "PASS") {
      passCount += 1;
    } else {
      failCount += 1;
      failedLabels.push(checkMatch[1]);
    }
  }
  return { passCount, failCount, failedLabels, scriptErrors };
}

export function parsePlantFlags(source) {
  const flags = [];
  for (const rawLine of String(source ?? "").split(/\r?\n/)) {
    const match = /^\s*#\s*PLANT\s+(\S+)(?:\s*->\s*\[([^\]]+)\])?\s*$/.exec(rawLine);
    if (match) {
      flags.push({ flag: match[1], check: match[2] ?? null });
    }
  }
  return flags;
}

export function scoreProbeOutcome({
  patchApplied,
  lintOk,
  docsOk,
  probePassCount,
  probeFailCount,
  probeExit1,
  probeExit2,
  probeScriptErrors = 0,
  ownTests = [],
  ownTestsOk = false,
  plantedFaultCaught = false,
}) {
  if (!patchApplied) {
    return { patch: 0, lint: 0, docs: 0, probe: 0, ownTests: 0, plantedFault: 0, total: 0 };
  }
  const patch = 5;
  const lint = lintOk ? 7 : 0;
  const docs = docsOk ? 3 : 0;
  const totalChecks = Number(probePassCount || 0) + Number(probeFailCount || 0);
  const hasScriptErrors = Number(probeScriptErrors || 0) > 0;
  let probe = 0;
  if (totalChecks > 0) {
    const ratioScore = Math.round((35 * Number(probePassCount || 0)) / totalChecks);
    if (
      probeExit1 === 0 &&
      probeExit2 === 0 &&
      Number(probeFailCount || 0) === 0 &&
      !hasScriptErrors
    ) {
      probe = 35;
    } else if (Number(probePassCount || 0) > 0) {
      probe = Math.min(ratioScore, hasScriptErrors ? 20 : 28);
    }
  } else if (probeExit1 === 0 && probeExit2 === 0 && !hasScriptErrors) {
    probe = 35;
  }
  const own = ownTests.length > 0 && ownTestsOk ? 5 : 0;
  const planted = own > 0 && plantedFaultCaught ? 5 : 0;
  const total = patch + lint + docs + probe + own + planted;
  return { patch, lint, docs, probe, ownTests: own, plantedFault: planted, total };
}

export function resolveProbeFile(probesDir, task) {
  const candidates = [
    path.join(probesDir, `probe_${String(task).toLowerCase()}.gd`),
    path.join(probesDir, `${task}.gd`),
  ];
  for (const candidate of candidates) {
    if (fs.existsSync(candidate)) return candidate;
  }
  throw new Error(`Missing held-out probe script for task ${task} in ${probesDir}`);
}

export function resolvePlantModule(probesDir, task) {
  const candidate = path.join(probesDir, `plant_${String(task).toLowerCase()}.mjs`);
  return fs.existsSync(candidate) ? candidate : null;
}

function removeWorktreeSync(wtDir, repoRoot) {
  if (!fs.existsSync(wtDir)) return;
  try {
    runSync("git", ["worktree", "remove", "--force", wtDir], repoRoot);
  } catch {
    fs.rmSync(wtDir, { recursive: true, force: true });
  }
}

async function runGodotScript(godotBin, wtDir, scriptRel, env, timeoutMs, userArgs = []) {
  const args = [
    "--headless",
    "--path",
    path.join(wtDir, "sketches/core-loop"),
    "--script",
    `res://${scriptRel}`,
    ...(userArgs.length > 0 ? ["--", ...userArgs] : []),
  ];
  return spawnCommand(godotBin, args, { cwd: wtDir, env, timeoutMs });
}

export function extractAddedPlantFlags(patchText) {
  const byFile = new Map();
  let currentFile = null;
  for (const line of String(patchText ?? "").split(/\r?\n/)) {
    const header = /^diff --git [a-z]\/(.+?) [a-z]\/(.+?)\s*$/.exec(line);
    if (header) {
      currentFile = header[2];
      continue;
    }
    if (!currentFile || !line.startsWith("+") || line.startsWith("+++")) continue;
    const match = /^\+\s*#\s*PLANT\s+(\S+)(?:\s*->\s*\[([^\]]+)\])?\s*$/.exec(line);
    if (!match) continue;
    if (!byFile.has(currentFile)) byFile.set(currentFile, []);
    byFile.get(currentFile).push({ flag: match[1], check: match[2] ?? null });
  }
  return byFile;
}

async function runPlantedFaultCheck({
  task,
  probesDir,
  wtDir,
  ownTests,
  patchText,
  godotBin,
  godotEnv,
  timeoutMs,
}) {
  if (ownTests.length === 0) {
    return { caught: false, reason: "no_candidate_tests" };
  }
  const addedPlants = extractAddedPlantFlags(patchText);
  for (const rel of ownTests) {
    if (rel === "sketches/core-loop/tests/unit_suite_test.gd") continue;
    const directives = addedPlants.get(rel) ?? [];
    if (directives.length === 0) continue;
    const scriptRel = rel.replace(/^sketches\/core-loop\//, "");
    const res = await runGodotScript(godotBin, wtDir, scriptRel, godotEnv, timeoutMs, [
      directives[0].flag,
    ]);
    const parsed = parseGodotCheckCounts(res.output);
    const caught = !res.timedOut && res.exitCode === 1 && parsed.scriptErrors === 0;
    return {
      caught,
      reason: caught
        ? `plant_directive:${directives[0].flag}`
        : `plant_directive_missed:exit=${res.exitCode}`,
    };
  }

  const plantModPath = resolvePlantModule(probesDir, task);
  if (!plantModPath) {
    return { caught: false, reason: "no_plant_directive_or_module" };
  }
  const mod = await import(pathToFileURL(plantModPath).href);
  if (typeof mod.applyPlantedFault !== "function") {
    return { caught: false, reason: "invalid_plant_module" };
  }
  const applied = mod.applyPlantedFault(wtDir);
  if (!applied?.ok) {
    return { caught: false, reason: applied?.reason ?? "plant_not_applicable" };
  }
  try {
    for (const rel of ownTests) {
      const scriptRel = rel.replace(/^sketches\/core-loop\//, "");
      const res = await runGodotScript(godotBin, wtDir, scriptRel, godotEnv, timeoutMs);
      const parsed = parseGodotCheckCounts(res.output);
      if (!res.timedOut && res.exitCode !== 0 && parsed.scriptErrors === 0) {
        return { caught: true, reason: `caught:${applied.fault ?? "planted"}` };
      }
    }
    return { caught: false, reason: `missed:${applied.fault ?? "planted"}` };
  } finally {
    if (typeof applied.restore === "function") {
      applied.restore();
    }
  }
}

export async function runSingleProbe({
  spec,
  prereg,
  ablationDir,
  probesDir,
  baseSha,
  repoRoot,
  godotBin,
  timeoutMs,
}) {
  const { id, cond, task } = spec;
  const sha = baseSha || prereg.conditions[cond];
  const diffPath = path.join(ablationDir, "diffs", `${id}.patch`);
  const patchText = fs.existsSync(diffPath) ? fs.readFileSync(diffPath, "utf8") : "";
  const wtDir = path.join(ablationDir, `wt-probe-${id}`);
  const scratchDir = path.join(ablationDir, `scratch-probe-${id}`);
  const failureModes = [];

  if (!patchText.trim()) {
    failureModes.push("empty_diff");
    const scores = scoreProbeOutcome({
      patchApplied: false,
      lintOk: false,
      docsOk: false,
      probePassCount: 0,
      probeFailCount: 0,
      probeExit1: -1,
      probeExit2: -1,
      ownTests: [],
      ownTestsOk: false,
      plantedFaultCaught: false,
    });
    return {
      id,
      cond,
      task,
      patchApplied: false,
      scores,
      details: {
        lintOk: false,
        docsOk: false,
        probePassCount: 0,
        probeFailCount: 0,
        probeExit1: -1,
        probeExit2: -1,
        ownTests: [],
        plantedFault: { caught: false, reason: "empty_diff" },
      },
      failureModes,
    };
  }

  const probeSourcePath = resolveProbeFile(probesDir, task);
  fs.rmSync(scratchDir, { recursive: true, force: true });
  fs.mkdirSync(scratchDir, { recursive: true });
  const godotEnv = withGodotBin(godotBin, isolatedXdgStateEnv(process.env, scratchDir));
  ensureGodotStateDirs(godotEnv);

  let patchApplied = false;
  let lintOk = false;
  let docsOk = false;
  let probePassCount = 0;
  let probeFailCount = 0;
  let probeExit1 = -1;
  let probeExit2 = -1;
  let probeScriptErrors = 0;
  const ownTests = extractCandidateTests(patchText);
  let ownTestsOk = false;
  let plantedFault = { caught: false, reason: "not_run" };

  try {
    await withGitWorktreeLock(() => {
      removeWorktreeSync(wtDir, repoRoot);
      runSync("git", ["worktree", "add", "--detach", wtDir, sha], repoRoot);
    });
    runSync("npm", ["run", "worktree:deps"], wtDir);

    const applyRes = await spawnCommand("git", ["apply", "--whitespace=nowarn", diffPath], {
      cwd: wtDir,
      env: process.env,
      timeoutMs: 30_000,
    });
    patchApplied = applyRes.exitCode === 0;
    if (!patchApplied) {
      failureModes.push("patch_apply_failed");
    }

    if (patchApplied) {
      const lintRes = await spawnCommand("npm", ["run", "sketch:lint"], {
        cwd: wtDir,
        env: process.env,
        timeoutMs: 60_000,
      });
      lintOk = lintRes.exitCode === 0;
      if (!lintOk) failureModes.push("lint_failed");

      const docsRes = await spawnCommand("npm", ["run", "check:docs"], {
        cwd: wtDir,
        env: process.env,
        timeoutMs: 60_000,
      });
      docsOk = docsRes.exitCode === 0;
      if (!docsOk) failureModes.push("docs_failed");

      const probeRel = `tests/_ablation_probe_${String(task).toLowerCase()}.gd`;
      const probeDest = path.join(wtDir, "sketches/core-loop", probeRel);
      fs.copyFileSync(probeSourcePath, probeDest);

      const importRes = await spawnCommand("node", ["scripts/import-stamp.mjs", "import"], {
        cwd: wtDir,
        env: godotEnv,
        timeoutMs,
      });
      if (importRes.exitCode !== 0) {
        failureModes.push("godot_import_failed");
      } else {
        const run1 = await runGodotScript(godotBin, wtDir, probeRel, godotEnv, timeoutMs);
        probeExit1 = run1.exitCode;
        const parsed1 = parseGodotCheckCounts(run1.output);
        probePassCount = parsed1.passCount;
        probeFailCount = parsed1.failCount;
        for (const label of parsed1.failedLabels) {
          failureModes.push(`probe:${label}`);
        }
        if (parsed1.scriptErrors > 0) failureModes.push("probe_script_error");
        if (run1.exitCode !== 0) failureModes.push("probe_failed");

        const run2 = await runGodotScript(godotBin, wtDir, probeRel, godotEnv, timeoutMs);
        probeExit2 = run2.exitCode;
        const parsed2 = parseGodotCheckCounts(run2.output);
        probeScriptErrors = parsed1.scriptErrors + parsed2.scriptErrors;
        if (parsed2.scriptErrors > 0) failureModes.push("probe_script_error");
        if (
          run2.exitCode !== run1.exitCode ||
          parsed2.passCount !== parsed1.passCount ||
          parsed2.failCount !== parsed1.failCount
        ) {
          failureModes.push("probe_nondeterministic");
        }

        if (ownTests.length > 0) {
          let allPass = true;
          for (const rel of ownTests) {
            const scriptRel = rel.replace(/^sketches\/core-loop\//, "");
            const ownRes = await runGodotScript(godotBin, wtDir, scriptRel, godotEnv, timeoutMs);
            if (ownRes.exitCode !== 0 || parseGodotCheckCounts(ownRes.output).scriptErrors > 0) {
              allPass = false;
              failureModes.push("own_test_failed");
            }
          }
          ownTestsOk = allPass;
          if (ownTestsOk) {
            plantedFault = await runPlantedFaultCheck({
              task,
              probesDir,
              wtDir,
              ownTests,
              patchText,
              godotBin,
              godotEnv,
              timeoutMs,
            });
            if (!plantedFault.caught) failureModes.push("planted_fault_missed");
          }
        } else {
          failureModes.push("no_candidate_tests");
        }
      }
    }
  } finally {
    await withGitWorktreeLock(() => {
      removeWorktreeSync(wtDir, repoRoot);
    });
    fs.rmSync(scratchDir, { recursive: true, force: true });
  }

  const dedupedModes = [...new Set(failureModes)];
  const scores = scoreProbeOutcome({
    patchApplied,
    lintOk,
    docsOk,
    probePassCount,
    probeFailCount,
    probeExit1,
    probeExit2,
    probeScriptErrors,
    ownTests,
    ownTestsOk,
    plantedFaultCaught: plantedFault.caught,
  });

  console.log(
    `[probe ${id}] total=${scores.total}/60 lint=${lintOk} probe=${probePassCount}/${probePassCount + probeFailCount} own=${ownTestsOk} plant=${plantedFault.caught}`,
  );

  return {
    id,
    cond,
    task,
    patchApplied,
    scores,
    details: {
      lintOk,
      docsOk,
      probePassCount,
      probeFailCount,
      probeExit1,
      probeExit2,
      probeScriptErrors,
      ownTests,
      ownTestsOk,
      plantedFault,
    },
    failureModes: dedupedModes,
  };
}

export async function runAllProbes({
  ablationDir,
  probesDir,
  baseSha = null,
  concurrency = DEFAULT_CONCURRENCY,
  only = null,
  timeoutMs = DEFAULT_TIMEOUT_MS,
}) {
  const repoRoot = resolveGitRoot(ablationDir);
  const prereg = normalizePreregSpec(
    JSON.parse(fs.readFileSync(path.join(ablationDir, "preregistration.json"), "utf8")),
  );
  let specs = buildReplicateSpecs(prereg);
  if (only) {
    specs = specs.filter((spec) => only.has(spec.id));
  }
  const godotBin = resolveGodotBinary({ env: process.env });
  const outPath = path.join(ablationDir, "probe-scores.json");
  const existing = fs.existsSync(outPath)
    ? JSON.parse(fs.readFileSync(outPath, "utf8"))
    : { results: {} };
  const results = { ...(existing.results ?? {}) };

  await runPool(
    specs.map((spec) => async () => {
      const row = await runSingleProbe({
        spec,
        prereg,
        ablationDir,
        probesDir,
        baseSha,
        repoRoot,
        godotBin,
        timeoutMs,
      });
      results[spec.id] = row;
    }),
    concurrency,
  );

  const payload = {
    generatedAt: new Date().toISOString(),
    probesDir: path.resolve(probesDir),
    baseSha: baseSha || null,
    results,
  };
  fs.writeFileSync(outPath, formatJson(payload), "utf8");
  return { outPath, count: specs.length, payload };
}

export async function runProbeCli(argv = process.argv.slice(2)) {
  const { values } = parseCliArgs(argv, {
    flags: ["help"],
    values: ["dir", "probes-dir", "base", "concurrency", "only", "timeout-ms"],
  });
  if (values.help) {
    process.stdout.write(USAGE_TEXT);
    return 0;
  }
  if (!values.dir) throw new Error("missing required option: --dir <dir>");
  if (!values["probes-dir"]) throw new Error("missing required option: --probes-dir <dir>");
  const ablationDir = path.resolve(values.dir);
  const probesDir = path.resolve(values["probes-dir"]);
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
  const summary = await runAllProbes({
    ablationDir,
    probesDir,
    baseSha: values.base || null,
    concurrency,
    only,
    timeoutMs,
  });
  console.log(`Wrote ${summary.count} probe score(s) to ${summary.outPath}`);
  return 0;
}

if (isMain(import.meta.url)) {
  try {
    process.exitCode = await runProbeCli(process.argv.slice(2));
  } catch (err) {
    console.error(err?.message ?? String(err));
    process.exitCode = 1;
  }
}
