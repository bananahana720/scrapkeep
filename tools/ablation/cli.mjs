#!/usr/bin/env node

import { execFileSync, spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { REPO_ROOT, formatJson, isMain, parseCliArgs, runPool } from "../../scripts/lib/cli.mjs";
import {
  ensureGodotStateDirs,
  isolatedHomeAndDataEnv,
  isolatedXdgStateEnv,
  resolveGodotBinary,
  withGodotBin,
} from "../../scripts/lib/godot-runtime.mjs";
import { runJudgeCli } from "./judge.mjs";
import {
  buildBlindBundles,
  buildReplicateSpecs,
  buildTranscriptAudit,
  evaluateScorecard,
  findDisallowedConditionDiffs,
  isTrackedNonRootAgentDoc,
  normalizePreregSpec,
  renderCodexConfigToml,
} from "./lib.mjs";
import { runProbeCli } from "./probe.mjs";

const DEFAULT_CONCURRENCY = 1;
const MAX_CONCURRENCY = 6;
const DEFAULT_TIMEOUT_MS = 15 * 60 * 1000;

const USAGE_TEXT = [
  "Usage: node tools/ablation/cli.mjs <subcommand> [options]",
  "",
  "Subcommands:",
  "  verify --dir <dir>",
  "      Verify condition commit diffs touch only .md, .agents/, .claude/, or .codex/.",
  "  run --dir <dir> [--batches 1,2] [--only A-T1-r1] [--concurrency 1] [--timeout-ms 900000]",
  "      Run detached-worktree replicates (codex or claude) with isolated homes (concurrency 1..6).",
  "  audit --dir <dir>",
  "      Parse replicate transcripts and write <dir>/transcript-audit.json.",
  "  probe --dir <dir> --probes-dir <dir> [--base <sha>] [--concurrency 2] [--only A-T1-r1]",
  "      Apply replicate diffs in clean worktrees, run lint/docs/held-out probes, write probe-scores.json.",
  "  blind --dir <dir>",
  "      Create anonymized blind/cand-NN.{diff,json} and blind-bundles/cand-NN.md plus 0600 blind-key.json.",
  "  judge --dir <dir> [--model opus] [--concurrency 3] [--only cand-01]",
  "      Grade anonymized blind candidates with a restricted separate Claude judge.",
  "  score --dir <dir> [--dry-run]",
  "      Join automated probes and blinded judge scores; write scorecard.json and REPORT.md",
  "      (or print summary JSON to stdout with --dry-run without writing files).",
  "",
  "Options:",
  "  --help, -h    Show this usage message and exit 0.",
  "",
].join("\n");

let gitWorktreeQueue = Promise.resolve();

function withGitWorktreeLock(fn) {
  const next = gitWorktreeQueue.then(fn, fn);
  gitWorktreeQueue = next.catch(() => {});
  return next;
}

function readJsonFile(filePath) {
  return JSON.parse(fs.readFileSync(filePath, "utf8"));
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

function runAsync(cmd, args, cwd, env = process.env) {
  return new Promise((resolve, reject) => {
    const child = spawn(cmd, args, {
      cwd,
      env,
      stdio: ["ignore", "pipe", "pipe"],
    });
    let stdout = "";
    let stderr = "";
    child.stdout.on("data", (chunk) => {
      stdout += String(chunk);
    });
    child.stderr.on("data", (chunk) => {
      stderr += String(chunk);
    });
    child.on("error", reject);
    child.on("close", (code) => {
      if (code === 0) {
        resolve(stdout);
        return;
      }
      const err = new Error(`${cmd} ${args.join(" ")} failed (exit=${code}): ${stderr || stdout}`);
      err.stdout = stdout;
      err.stderr = stderr;
      err.code = code;
      reject(err);
    });
  });
}

function requireDirOption(values) {
  if (!values.dir) {
    throw new Error("missing required option: --dir <dir>");
  }
  return path.resolve(values.dir);
}

function parsePositiveInt(raw, fallback, name, max = Number.MAX_SAFE_INTEGER) {
  if (raw === undefined) return fallback;
  const parsed = Number(raw);
  if (!Number.isInteger(parsed) || parsed < 1 || parsed > max) {
    throw new Error(`--${name} must be an integer in 1..${max}, got ${raw}`);
  }
  return parsed;
}

function parseCsvSet(raw, transform = (value) => value) {
  if (!raw) return null;
  const items = raw
    .split(",")
    .map((part) => part.trim())
    .filter(Boolean)
    .map(transform);
  return items.length > 0 ? new Set(items) : null;
}

async function removeWorktree(wtDir, repoRoot) {
  if (!fs.existsSync(wtDir)) return;
  try {
    await runAsync("git", ["worktree", "remove", "--force", wtDir], repoRoot);
  } catch {
    fs.rmSync(wtDir, { recursive: true, force: true });
  }
}

function cmdVerify(argv) {
  const { values } = parseCliArgs(argv, { flags: ["help"], values: ["dir"] });
  if (values.help) {
    process.stdout.write(USAGE_TEXT);
    return 0;
  }
  const ablationDir = requireDirOption(values);
  const repoRoot = resolveGitRoot(ablationDir);
  const prereg = normalizePreregSpec(readJsonFile(path.join(ablationDir, "preregistration.json")));
  const entries = Object.entries(prereg.conditions);
  if (entries.length < 2) {
    throw new Error("preregistration.json must define at least 2 conditions to verify");
  }

  let failures = 0;
  for (let i = 0; i < entries.length; i += 1) {
    for (let j = i + 1; j < entries.length; j += 1) {
      const [nameA, shaA] = entries[i];
      const [nameB, shaB] = entries[j];
      const diffOut = runSync("git", ["diff", "--name-only", shaA, shaB], repoRoot).trim();
      const files = diffOut ? diffOut.split(/\r?\n/).filter(Boolean) : [];
      const violations = findDisallowedConditionDiffs(files);
      if (violations.length > 0) {
        failures += 1;
        console.error(
          `FAIL ${nameA} -> ${nameB}: ${violations.length} disallowed file(s):\n${violations.join("\n")}`,
        );
      } else {
        console.log(
          `PASS ${nameA} -> ${nameB}: ${files.length} files changed, 0 outside .md/.agents/.claude/.codex/`,
        );
      }
    }
  }
  return failures > 0 ? 1 : 0;
}

function isClaudeRunner(runner) {
  return String(runner ?? "")
    .trim()
    .toLowerCase()
    .startsWith("claude");
}

export function prepareClaudeIsolatedEnv({
  scratchHome,
  claudeConfigDir,
  godotBin,
  baseEnv = process.env,
  homeDir = os.homedir(),
  platform = process.platform,
}) {
  fs.rmSync(claudeConfigDir, { recursive: true, force: true });
  fs.mkdirSync(claudeConfigDir, { recursive: true, mode: 0o700 });

  const sourceClaudeDir = baseEnv?.CLAUDE_CONFIG_DIR || path.join(homeDir, ".claude");
  const credsSrc = path.join(sourceClaudeDir, ".credentials.json");
  let credentialsCopied = false;
  if (fs.existsSync(credsSrc)) {
    const credsDst = path.join(claudeConfigDir, ".credentials.json");
    fs.copyFileSync(credsSrc, credsDst);
    fs.chmodSync(credsDst, 0o600);
    credentialsCopied = true;
  }

  const sanitizedBase = { ...baseEnv };
  delete sanitizedBase.OMARCHY_AGENT_CLAUDE_HOME;
  delete sanitizedBase.CLAUDE_ENV_FILE;

  const xdgEnv = isolatedXdgStateEnv(sanitizedBase, scratchHome);
  const isolateHome = credentialsCopied || platform !== "darwin";
  const env = withGodotBin(godotBin, {
    ...xdgEnv,
    ...(isolateHome ? { HOME: scratchHome } : {}),
    CLAUDE_CONFIG_DIR: claudeConfigDir,
  });
  ensureGodotStateDirs(env);
  return { env, claudeConfigDir, credentialsCopied, isolatedHome: isolateHome };
}

export function buildExecutorInvocation({
  prereg,
  wtDir,
  prompt,
  isolatedEnv,
  codexHome,
  claudeConfigDir,
}) {
  if (isClaudeRunner(prereg.runner)) {
    const settingsJson = JSON.stringify({
      enabledPlugins: { "pstack@cursor-plugins": false },
      disableAllHooks: true,
      autoMemoryEnabled: false,
      enabledMcpjsonServers: [],
    });
    return {
      cmd: "claude",
      args: [
        "-p",
        "--model",
        prereg.model,
        "--output-format",
        "stream-json",
        "--verbose",
        "--dangerously-skip-permissions",
        "--no-session-persistence",
        "--strict-mcp-config",
        "--setting-sources",
        "project",
        "--settings",
        settingsJson,
        prompt,
      ],
      env: {
        ...isolatedEnv,
        ...(claudeConfigDir ? { CLAUDE_CONFIG_DIR: claudeConfigDir } : {}),
      },
    };
  }
  return {
    cmd: "codex",
    args: [
      "exec",
      "--json",
      "--ephemeral",
      "--ignore-rules",
      "--dangerously-bypass-approvals-and-sandbox",
      "-C",
      wtDir,
      prompt,
    ],
    env: {
      ...isolatedEnv,
      CODEX_HOME: codexHome,
    },
  };
}

async function runSingleReplicate({
  spec,
  prereg,
  ablationDir,
  repoRoot,
  authSrc,
  godotBin,
  timeoutMs,
  transcriptsDir,
  diffsDir,
  metaDir,
}) {
  const { id, cond, task, rep } = spec;
  const sha = prereg.conditions[cond];
  const prompt = prereg.tasks[task];
  const wtDir = path.join(ablationDir, `wt-${id}`);
  const scratchHome = path.join(ablationDir, `scratch-home-${id}`);
  const codexHome = path.join(ablationDir, `codex-home-${id}`);
  const claudeConfigDir = path.join(ablationDir, `claude-config-${id}`);
  const transcriptPath = path.join(transcriptsDir, `${id}.jsonl`);
  const stderrPath = path.join(transcriptsDir, `${id}.stderr.log`);
  const diffPath = path.join(diffsDir, `${id}.patch`);
  const metaPath = path.join(metaDir, `${id}.json`);
  const useClaude = isClaudeRunner(prereg.runner);

  fs.rmSync(scratchHome, { recursive: true, force: true });
  fs.mkdirSync(scratchHome, { recursive: true });

  const isolatedEnv = useClaude
    ? prepareClaudeIsolatedEnv({
        scratchHome,
        claudeConfigDir,
        godotBin,
        baseEnv: process.env,
      }).env
    : withGodotBin(godotBin, isolatedHomeAndDataEnv(scratchHome, process.env));
  ensureGodotStateDirs(isolatedEnv);
  const startedAt = Date.now();
  let exitCode = -1;
  let timedOut = false;
  let setupError = null;

  try {
    try {
      if (!useClaude) {
        fs.rmSync(codexHome, { recursive: true, force: true });
        fs.mkdirSync(codexHome, { recursive: true, mode: 0o700 });
        const authDst = path.join(codexHome, "auth.json");
        fs.copyFileSync(authSrc, authDst);
        fs.chmodSync(authDst, 0o600);
        fs.writeFileSync(path.join(codexHome, "config.toml"), renderCodexConfigToml(prereg), {
          encoding: "utf8",
          mode: 0o600,
        });
      }
      await withGitWorktreeLock(async () => {
        await removeWorktree(wtDir, repoRoot);
        await runAsync("git", ["worktree", "add", "--detach", wtDir, sha], repoRoot);
      });
      await runAsync("npm", ["run", "worktree:deps"], wtDir);
      await runAsync("node", ["scripts/import-stamp.mjs", "import"], wtDir, isolatedEnv);
    } catch (err) {
      setupError = String(err?.stderr || err?.message || err);
    }

    if (!setupError) {
      const outStream = fs.createWriteStream(transcriptPath);
      const errStream = fs.createWriteStream(stderrPath);
      const invocation = buildExecutorInvocation({
        prereg,
        wtDir,
        prompt,
        isolatedEnv,
        codexHome,
        claudeConfigDir,
      });

      await new Promise((resolve) => {
        const child = spawn(invocation.cmd, invocation.args, {
          cwd: wtDir,
          env: invocation.env,
          stdio: ["ignore", "pipe", "pipe"],
        });

        child.stdout.pipe(outStream);
        child.stderr.pipe(errStream);

        let killTimer = null;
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
          exitCode = code ?? -1;
          outStream.end(() => errStream.end(resolve));
        });
      });

      try {
        await runAsync("git", ["add", "-N", "sketches/core-loop/", "scripts/"], wtDir);
      } catch {
        setupError = setupError ?? null;
      }

      let diffText = "";
      let changedFiles = [];
      try {
        diffText = await runAsync(
          "git",
          [
            "-c",
            "diff.mnemonicPrefix=false",
            "-c",
            "diff.noprefix=false",
            "diff",
            "--no-ext-diff",
            "--no-color",
            sha,
            "--",
            "sketches/core-loop/",
            "scripts/",
          ],
          wtDir,
        );
        const names = (
          await runAsync(
            "git",
            ["diff", "--name-only", sha, "--", "sketches/core-loop/", "scripts/"],
            wtDir,
          )
        ).trim();
        changedFiles = names ? names.split(/\r?\n/).filter(Boolean) : [];
      } catch {
        diffText = "";
        changedFiles = [];
      }
      fs.writeFileSync(diffPath, diffText, "utf8");

      const wallMs = Date.now() - startedAt;
      const meta = {
        id,
        cond,
        task,
        rep,
        sha,
        exitCode,
        timedOut,
        setupError,
        wallMs,
        diffBytes: Buffer.byteLength(diffText, "utf8"),
        changedFiles,
      };
      fs.writeFileSync(metaPath, formatJson(meta), "utf8");
      console.log(
        `[${id}] exit=${exitCode} timeout=${timedOut} wall=${(wallMs / 1000).toFixed(1)}s files=${changedFiles.length} diff=${meta.diffBytes}B`,
      );
    } else {
      const wallMs = Date.now() - startedAt;
      const meta = {
        id,
        cond,
        task,
        rep,
        sha,
        exitCode: -1,
        timedOut: false,
        setupError,
        wallMs,
        diffBytes: 0,
        changedFiles: [],
      };
      fs.writeFileSync(metaPath, formatJson(meta), "utf8");
      console.error(`[${id}] SETUP_ERROR: ${setupError}`);
    }
  } finally {
    await withGitWorktreeLock(async () => {
      await removeWorktree(wtDir, repoRoot);
    });
    fs.rmSync(scratchHome, { recursive: true, force: true });
    fs.rmSync(codexHome, { recursive: true, force: true });
    fs.rmSync(claudeConfigDir, { recursive: true, force: true });
  }
}

async function cmdRun(argv) {
  const { values } = parseCliArgs(argv, {
    flags: ["help"],
    values: ["dir", "batches", "only", "concurrency", "timeout-ms"],
  });
  if (values.help) {
    process.stdout.write(USAGE_TEXT);
    return 0;
  }
  const ablationDir = requireDirOption(values);
  const repoRoot = resolveGitRoot(ablationDir);
  const prereg = normalizePreregSpec(readJsonFile(path.join(ablationDir, "preregistration.json")));
  const batches = parseCsvSet(values.batches, (value) => {
    const num = Number(value);
    if (!Number.isInteger(num) || num < 1) {
      throw new Error(`--batches entries must be positive integers, got ${value}`);
    }
    return num;
  });
  const only = parseCsvSet(values.only);
  const concurrency = parsePositiveInt(
    values.concurrency,
    DEFAULT_CONCURRENCY,
    "concurrency",
    MAX_CONCURRENCY,
  );
  const timeoutMs = parsePositiveInt(values["timeout-ms"], DEFAULT_TIMEOUT_MS, "timeout-ms");

  let specs = buildReplicateSpecs(prereg);
  if (batches) specs = specs.filter((spec) => batches.has(spec.batch));
  if (only) specs = specs.filter((spec) => only.has(spec.id));

  const transcriptsDir = path.join(ablationDir, "transcripts");
  const diffsDir = path.join(ablationDir, "diffs");
  const metaDir = path.join(ablationDir, "meta");
  fs.mkdirSync(transcriptsDir, { recursive: true });
  fs.mkdirSync(diffsDir, { recursive: true });
  fs.mkdirSync(metaDir, { recursive: true });

  const godotBin = resolveGodotBinary({ env: process.env });
  const useClaude = isClaudeRunner(prereg.runner);
  const sourceCodexHome = process.env.CODEX_HOME || path.join(os.homedir(), ".codex");
  const authSrc = path.join(sourceCodexHome, "auth.json");
  if (!useClaude && !fs.existsSync(authSrc)) {
    throw new Error(`Missing Codex auth file at ${authSrc}`);
  }

  const condCount = Object.keys(prereg.conditions).length;
  if (concurrency > condCount && specs.length > condCount) {
    console.log(
      `=== Starting Interleaved Pool (${specs.length} replicates, concurrency=${concurrency}): ${specs.map((x) => x.id).join(", ")} ===`,
    );
    await runPool(
      specs.map(
        (spec) => () =>
          runSingleReplicate({
            spec,
            prereg,
            ablationDir,
            repoRoot,
            authSrc,
            godotBin,
            timeoutMs,
            transcriptsDir,
            diffsDir,
            metaDir,
          }),
      ),
      concurrency,
    );
    console.log(`=== Finished Interleaved Pool ===`);
    return 0;
  }

  const byBatch = new Map();
  for (const spec of specs) {
    if (!byBatch.has(spec.batch)) byBatch.set(spec.batch, []);
    byBatch.get(spec.batch).push(spec);
  }

  for (const [batchNum, items] of [...byBatch.entries()].sort((a, b) => a[0] - b[0])) {
    console.log(`=== Starting Batch ${batchNum}: ${items.map((x) => x.id).join(", ")} ===`);
    await runPool(
      items.map(
        (spec) => () =>
          runSingleReplicate({
            spec,
            prereg,
            ablationDir,
            repoRoot,
            authSrc,
            godotBin,
            timeoutMs,
            transcriptsDir,
            diffsDir,
            metaDir,
          }),
      ),
      concurrency,
    );
    console.log(`=== Finished Batch ${batchNum} ===`);
  }
  return 0;
}

function cmdAudit(argv) {
  const { values } = parseCliArgs(argv, { flags: ["help"], values: ["dir"] });
  if (values.help) {
    process.stdout.write(USAGE_TEXT);
    return 0;
  }
  const ablationDir = requireDirOption(values);
  const repoRoot = resolveGitRoot(ablationDir);
  const prereg = normalizePreregSpec(readJsonFile(path.join(ablationDir, "preregistration.json")));

  const report = buildTranscriptAudit({
    prereg,
    readTranscript: (id) => {
      const filePath = path.join(ablationDir, "transcripts", `${id}.jsonl`);
      return fs.existsSync(filePath) ? fs.readFileSync(filePath, "utf8") : "";
    },
    readMeta: (id) => {
      const filePath = path.join(ablationDir, "meta", `${id}.json`);
      return fs.existsSync(filePath) ? readJsonFile(filePath) : null;
    },
    readDiff: (id) => {
      const filePath = path.join(ablationDir, "diffs", `${id}.patch`);
      return fs.existsSync(filePath) ? fs.readFileSync(filePath, "utf8") : "";
    },
    listTrackedDocs: (sha) => {
      const out = runSync("git", ["ls-tree", "-r", "--name-only", sha], repoRoot).trim();
      const files = out ? out.split(/\r?\n/).filter(Boolean) : [];
      return files.filter(isTrackedNonRootAgentDoc);
    },
    listAllTrackedFiles: (sha) => {
      const out = runSync("git", ["ls-tree", "-r", "--name-only", sha], repoRoot).trim();
      return out ? out.split(/\r?\n/).filter(Boolean) : [];
    },
  });

  const outPath = path.join(ablationDir, "transcript-audit.json");
  fs.writeFileSync(outPath, formatJson(report), "utf8");
  console.log(
    `Wrote ${outPath} (replicates=${report.totalReplicates}, leaks=${report.leakCount}, externalHostConfigOpens=${report.externalHostConfigOpenCount ?? 0})`,
  );
  return report.leakCount > 0 ? 1 : 0;
}

function cmdBlind(argv) {
  const { values } = parseCliArgs(argv, { flags: ["help"], values: ["dir"] });
  if (values.help) {
    process.stdout.write(USAGE_TEXT);
    return 0;
  }
  const ablationDir = requireDirOption(values);
  const repoRoot = resolveGitRoot(ablationDir);
  const prereg = normalizePreregSpec(readJsonFile(path.join(ablationDir, "preregistration.json")));
  const probeScores = readJsonFile(path.join(ablationDir, "probe-scores.json"));

  const repoDirName = path.basename(repoRoot);
  const extraTokens = repoDirName.length >= 6 && repoDirName !== "scrapkeep" ? [repoDirName] : [];

  const result = buildBlindBundles({
    prereg,
    probeScores,
    readDiff: (id) => {
      const diffPath = path.join(ablationDir, "diffs", `${id}.patch`);
      return fs.existsSync(diffPath) ? fs.readFileSync(diffPath, "utf8") : "";
    },
    extraTokens,
  });

  if (result.leakErrors.length > 0) {
    for (const leak of result.leakErrors) {
      console.error(`BLINDING LEAK in ${leak.candId} matching ${leak.pattern}: ${leak.match}`);
    }
    console.error(`FAIL: ${result.leakErrors.length} blinding leak(s) detected`);
    return 1;
  }

  const privateDir = path.join(ablationDir, "private");
  const bundlesDir = path.join(ablationDir, "blind-bundles");
  const blindDir = path.join(ablationDir, "blind");
  fs.mkdirSync(privateDir, { recursive: true, mode: 0o700 });
  fs.mkdirSync(bundlesDir, { recursive: true });
  fs.mkdirSync(blindDir, { recursive: true });

  for (const entry of fs.readdirSync(bundlesDir)) {
    if (/^cand-\d+\.md$/.test(entry)) {
      fs.rmSync(path.join(bundlesDir, entry), { force: true });
    }
  }
  for (const entry of fs.readdirSync(blindDir)) {
    if (/^cand-\d+\.(?:diff|json)$/.test(entry)) {
      fs.rmSync(path.join(blindDir, entry), { force: true });
    }
  }

  const candIds = Object.keys(result.bundles).sort();
  for (const candId of candIds) {
    fs.writeFileSync(path.join(bundlesDir, `${candId}.md`), result.bundles[candId], "utf8");
    fs.writeFileSync(path.join(blindDir, `${candId}.diff`), result.diffs[candId], "utf8");
    fs.writeFileSync(
      path.join(blindDir, `${candId}.json`),
      formatJson(result.meta[candId]),
      "utf8",
    );
  }

  const keyPath = path.join(privateDir, "blind-key.json");
  fs.writeFileSync(keyPath, formatJson({ createdAt: new Date().toISOString(), key: result.key }), {
    encoding: "utf8",
    mode: 0o600,
  });
  fs.chmodSync(keyPath, 0o600);

  console.log(
    `PASS: Wrote ${candIds.length} blind bundles to ${bundlesDir} and ${blindDir}, and sealed key in ${keyPath} (0 leaks)`,
  );
  return 0;
}

function cmdScore(argv) {
  const { values } = parseCliArgs(argv, { flags: ["help", "dry-run"], values: ["dir"] });
  if (values.help) {
    process.stdout.write(USAGE_TEXT);
    return 0;
  }
  const ablationDir = requireDirOption(values);
  const prereg = normalizePreregSpec(readJsonFile(path.join(ablationDir, "preregistration.json")));
  const probeScores = readJsonFile(path.join(ablationDir, "probe-scores.json"));
  const transcriptAudit = readJsonFile(path.join(ablationDir, "transcript-audit.json"));
  const blindKey = readJsonFile(path.join(ablationDir, "private", "blind-key.json"));

  const keyMap = blindKey?.key ?? blindKey;
  const judgeScores = {};
  for (const candId of Object.keys(keyMap)) {
    const judgePath = path.join(ablationDir, "judge-scores", `${candId}.json`);
    judgeScores[candId] = readJsonFile(judgePath);
  }

  const report = evaluateScorecard({
    prereg,
    probeScores,
    transcriptAudit,
    blindKey,
    judgeScores,
  });

  if (values["dry-run"]) {
    const drySummary = {
      generatedAt: report.generatedAt,
      replicateCount: report.rows.length,
      summary: report.summary,
      verdicts: report.verdicts,
      recurringFailureModes: report.recurringFailureModes,
    };
    process.stdout.write(formatJson(drySummary));
    return 0;
  }

  const scorecardPath = path.join(ablationDir, "scorecard.json");
  const reportPath = path.join(ablationDir, "REPORT.md");
  const persisted = {
    generatedAt: report.generatedAt,
    preregistrationVersion: prereg.version,
    runner: prereg.runner,
    model: prereg.model,
    judge: prereg.rubric?.blinded_judge?.judge_cli ?? null,
    summary: report.summary,
    verdicts: report.verdicts,
    recurringFailureModes: report.recurringFailureModes,
    rows: report.rows,
  };
  fs.writeFileSync(scorecardPath, formatJson(persisted), "utf8");
  fs.writeFileSync(reportPath, report.markdown, "utf8");
  console.log(`Wrote ${scorecardPath} and ${reportPath}`);
  console.log(formatJson(report.verdicts).trimEnd());
  return 0;
}

export async function runCli(argv = process.argv.slice(2)) {
  if (argv.length === 0 || argv[0] === "--help" || argv[0] === "-h") {
    process.stdout.write(USAGE_TEXT);
    return 0;
  }
  const [subcommand, ...rest] = argv;
  if (subcommand === "verify") return cmdVerify(rest);
  if (subcommand === "run") return cmdRun(rest);
  if (subcommand === "audit") return cmdAudit(rest);
  if (subcommand === "probe") return runProbeCli(rest);
  if (subcommand === "blind") return cmdBlind(rest);
  if (subcommand === "judge") return runJudgeCli(rest);
  if (subcommand === "score") return cmdScore(rest);
  console.error(`Unknown subcommand: ${subcommand}\n`);
  process.stderr.write(USAGE_TEXT);
  return 2;
}

if (isMain(import.meta.url)) {
  try {
    process.exitCode = await runCli(process.argv.slice(2));
  } catch (err) {
    console.error(err?.message ?? String(err));
    process.exitCode = 1;
  }
}
