#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { judgeRuns, readRuns, saySha } from "../ci-state.mjs";
import { filterFormatTargets } from "../ci/format-changed.mjs";
import { isMeasured } from "../ci/size-limits.mjs";
import { lastPushed, localCommits, refusePush } from "../commit-identity.mjs";
import { ensureNodeModules } from "../ensure-node-modules.mjs";
import { REPO_ROOT, isMain } from "../lib/cli.mjs";
import { gitLines, gitOptional } from "../lib/git.mjs";
import { holdsNeverPublic } from "../lib/never-public.mjs";
import { loadPrivateWords, scanCommits } from "../lib/private-words.mjs";
import { takePlace } from "../lib/push-places.mjs";
import { quietFile, quietUntil } from "../lib/quiet.mjs";
import { CHECKER, isGameFile, keyAt, readReceipt } from "../lib/ready-state.mjs";
import { NOT_COMPLETE } from "../load-check.mjs";
import { lostAssets } from "../merge-lost-assets.mjs";

const root = REPO_ROOT;
const TRUNK_HERE = "origin/t3/trunk";
const ZERO_SHA = "0000000000000000000000000000000000000000";
export const HOOK_BUDGET_S = 60;
export const HIGH_LOAD_RATIO = 0.5;
const GUARDS_MS = 20_000;

export function isHighLoad({ loadStart, loadEnd, cpus }) {
  if (!Number.isFinite(cpus) || cpus <= 0) return false;
  const peak = Math.max(
    Number.isFinite(loadStart) ? loadStart : 0,
    Number.isFinite(loadEnd) ? loadEnd : 0,
  );
  return peak >= cpus * HIGH_LOAD_RATIO;
}

const KNOWN_FAILING_LEDGER = "project-guide/handoff/KNOWN-FAILING.tsv";
const DOCS_OR_PKG =
  /(?:\.md$|^package(?:-lock)?\.json$|^project-guide\/handoff\/(?:KNOWN-FAILING\.tsv|WEEKLY\.tsv|UI-FINDINGS\.tsv|PLAY-FINDINGS\.tsv))/;
const UI_AUDIT_TRIGGER =
  /^(?:project-guide\/handoff\/UI-FINDINGS\.tsv|sketches\/core-loop\/design-v3\/ui-audit\/principles\.json|scripts\/ui-audit\.mjs)$/;
const BRIEFS_TRIGGER = /(?:^|\/)sound\/briefs\/|^scripts\/brief-check\.mjs$/;

export function parsePushStdin(text) {
  const ranges = [];
  for (const raw of (text || "").split("\n")) {
    const line = raw.trim();
    if (!line) continue;
    const [, localSha, , remoteSha] = line.split(/\s+/);
    if (!localSha || localSha === ZERO_SHA) continue;
    ranges.push({ localSha, remoteSha: remoteSha && remoteSha !== ZERO_SHA ? remoteSha : null });
  }
  return ranges;
}

// quirk: such a branch only carries a commit to the machines that test it, lint and load check run there.
export function onlyCloudTrials(text) {
  const targets = (text || "")
    .split("\n")
    .map((line) => line.trim().split(/\s+/))
    .filter(([, localSha]) => localSha && localSha !== ZERO_SHA)
    .map(([, , remoteRef]) => remoteRef);
  return targets.length > 0 && targets.every((ref) => ref?.startsWith("refs/heads/scratch/cloud-"));
}

export function changedFilesForRange(
  { localSha, remoteSha },
  { cwd = root, spawn = spawnSync } = {},
) {
  const args = remoteSha
    ? ["diff", "--no-renames", "--name-only", `${remoteSha}..${localSha}`]
    : [
        "log",
        "--no-renames",
        "--name-only",
        "--pretty=format:",
        "-m",
        "--first-parent",
        localSha,
        "--not",
        "--remotes",
      ];
  return [...new Set(gitLines(args, { cwd, spawn }))];
}

export function writtenFiles(revisions, { cwd = root } = {}) {
  if (!revisions.length) return new Set();
  return new Set(
    gitLines(["log", "-c", "--no-renames", "--name-only", "--pretty=format:", ...revisions], {
      cwd,
    }),
  );
}

export function planHookChecks(changedFiles, exists = (f) => existsSync(path.join(root, f))) {
  const jsFiles = filterFormatTargets(changedFiles, exists);
  const hasSketch = changedFiles.some((f) => f.startsWith("sketches/core-loop/"));
  const hasDocsOrPkg = changedFiles.some((f) => DOCS_OR_PKG.test(f));
  const hasUiAudit = changedFiles.some((f) => UI_AUDIT_TRIGGER.test(f));
  const hasBriefs = changedFiles.some((f) => BRIEFS_TRIGGER.test(f));
  const hasKnownFailing = changedFiles.includes(KNOWN_FAILING_LEDGER);
  const scripts = changedFiles.filter(
    (f) => f.startsWith("sketches/core-loop/") && f.endsWith(".gd"),
  );
  return { jsFiles, scripts, hasSketch, hasDocsOrPkg, hasUiAudit, hasBriefs, hasKnownFailing };
}

export function checkPushedPrivate(
  revisions,
  { cwd = root, env = process.env, errLog = console.error } = {},
) {
  if (!revisions.length) return true;
  const { words, problem } = loadPrivateWords(cwd, env);
  if (problem) errLog(`pre-push[private]: ${problem}`);
  const commits = gitLines(["rev-list", ...revisions], { cwd });
  const leaks = scanCommits(cwd, { commits, words });
  if (!leaks.length) return true;
  errLog("pre-push[private]: the repository is public and this push would publish:");
  for (const { where, why } of leaks.slice(0, 20)) errLog(`  ${where} ${why}`);
  if (leaks.length > 20) errLog(`  and ${leaks.length - 20} more`);
  errLog(
    "Nothing was sent. Take it out of every commit that holds it: make a new branch from the last",
  );
  errLog("pushed commit and commit the clean files there. A pushed commit cannot be taken back.");
  return false;
}

// quirk: a notice and no stop, because a merge often takes one side's model on purpose.
export function noticeLostAssets(revisions, { cwd = root, errLog = console.error } = {}) {
  try {
    for (const line of lostAssets(revisions, { cwd })) errLog(`pre-push[assets]: ${line}`);
  } catch (error) {
    errLog(`pre-push[assets]: the merges were not read: ${error.message}`);
  }
}

export function checkPushedIdentity(revisions, { cwd = root, errLog = console.error } = {}) {
  const shas = localCommits(revisions, { cwd });
  if (!shas.length) return true;
  const tip = revisions[0].split("..").at(-1);
  errLog(refusePush(shas, lastPushed(tip, { cwd })));
  return false;
}

export function checkNeverPublic(tips, { cwd = root, list, errLog = console.error } = {}) {
  if (!holdsNeverPublic(tips, { cwd, list })) return true;
  errLog("pre-push[never-public]: this branch holds a commit that must never become public.");
  errLog(
    "Nothing was sent. Make a new branch from the trunk and bring only your own commits there,",
  );
  errLog("then push that one. Do not send this branch in any other way.");
  return false;
}

const SHARED = new Set(["refs/heads/t3/trunk", "refs/heads/main"]);

// quirk: a feature branch may carry unfinished work. On our machines the stop hook asks for the pass, so there a missing one
// quirk: is only named. A session in the cloud runs no hooks but git's, so there the push asks for it, or for the
// quirk: plain word that the work is not done. Nothing reaches the branch everybody starts from without a full pass.
export function checkReady(
  text,
  {
    cwd = root,
    cloud = process.env.CLAUDE_CODE_REMOTE === "true",
    look = (sha) => readReceipt(keyAt(cwd, sha)),
    errLog = console.error,
  } = {},
) {
  let ok = true;
  for (const line of (text || "").split("\n")) {
    const [, sha, remoteRef] = line.trim().split(/\s+/);
    if (!remoteRef || sha === ZERO_SHA) continue;
    const shared = SHARED.has(remoteRef);
    const receipt = look(sha);
    if (receipt?.verdict === "pass" && (receipt.full || !shared)) continue;
    const said = receipt?.verdict === "unfinished" ? ` (${receipt.why})` : "";
    const stops = shared || (cloud && !said);
    if (stops) ok = false;
    const run = `npm run sketch:ready${shared ? " -- --full" : ""}`;
    errLog(
      `pre-push[ready]: ${sha.slice(0, 10)} has no ${shared ? "full " : ""}pass of the ready check${said}, so ${stops ? `nothing was sent to ${remoteRef}` : "its work is NOT DONE"}. Run: ${run}`,
    );
    if (stops && !shared)
      errLog(`To send work that is not done: ${run} -- --unfinished "<why>", then push again.`);
  }
  return ok;
}

const TRUNK = "refs/heads/t3/trunk";

// quirk: twice in one day a batch joined the trunk while GitHub still tested it, and the reds it found then stood in every
// quirk: pull request after it. Curing a red trunk needs a way past, so a written reason opens it and is said aloud.
export function checkTrunkGate(
  text,
  {
    reason = process.env.TRUNK_WITHOUT_GATE ?? "",
    ask = (sha) => judgeRuns(readRuns(sha)),
    errLog = console.error,
  } = {},
) {
  let ok = true;
  for (const line of (text || "").split("\n")) {
    const [, sha, remoteRef] = line.trim().split(/\s+/);
    if (remoteRef !== TRUNK || sha === ZERO_SHA) continue;
    let said;
    try {
      const found = ask(sha);
      if (found.state === "green") continue;
      said = saySha(sha, found);
    } catch (error) {
      said = error.message;
    }
    if (reason.trim().length >= 20) {
      errLog(`pre-push[gate]: ${said}. Sent all the same, because: ${reason.trim()}`);
      errLog("Write this reason and the red names into the batch's pull request.");
      continue;
    }
    ok = false;
    errLog(`pre-push[gate]: ${said}. Nothing was sent to the trunk.`);
    errLog("Still running: wait. Red: cure it. No run: open a pull request that joins cleanly.");
    errLog("Only when nothing but reds of the trunk itself is left, name them and push again with");
    errLog('TRUNK_WITHOUT_GATE="<which tests are red, and why this push does not cause them>"');
  }
  return ok;
}

function runStep(label, cmd, args, { cwd = root, spawn = spawnSync, stdio = "inherit" } = {}) {
  const t0 = performance.now();
  const ran = spawn(cmd, args, { cwd, stdio, encoding: "utf8" });
  if (ran.stdout) process.stdout.write(ran.stdout);
  const ms = Math.round(performance.now() - t0);
  if (ran.error) {
    console.error(`pre-push[${label}]: failed to start ${cmd}: ${ran.error.message}`);
    return { ok: false, ms };
  }
  return { ok: ran.status === 0, status: ran.status, ms, stdout: String(ran.stdout ?? "") };
}

function binPath(name, cwd = root) {
  return path.join(
    cwd,
    "node_modules",
    ".bin",
    process.platform === "win32" ? `${name}.cmd` : name,
  );
}

export function missingGuards(output) {
  const said = String(output ?? "");
  if (!/^(?:PASS|FAIL) tests say what they guard/m.test(said)) return null;
  return [...said.matchAll(/^ {2}to say: (.+)$/gm)].map(([, line]) => line);
}

// quirk: the check reads the files that lie here, so it speaks only for a push of the commit that is checked out.
export function guardsBase(unpublished, { cwd = root, lines = gitLines } = {}) {
  const at = (ref) => {
    try {
      return lines(["rev-parse", "--verify", "--quiet", `${ref}^{commit}`], { cwd })[0] ?? null;
    } catch {
      return null;
    }
  };
  const tip = unpublished[0]?.split("..").at(-1);
  return tip && at(tip) === at("HEAD") && at("origin/t3/trunk") ? "origin/t3/trunk" : null;
}

export function executeHookPlan(
  plan,
  {
    cwd = root,
    exists = existsSync,
    spawn = spawnSync,
    ensureModules = ensureNodeModules,
    errLog = console.error,
  } = {},
) {
  let ok = true;
  let loadMs = 0;
  const ranLabels = [];

  if (plan.jsFiles.length > 0) {
    ensureModules(cwd);
    const oxfmt = binPath("oxfmt", cwd);
    const oxlint = binPath("oxlint", cwd);
    if (!exists(oxfmt) || !exists(oxlint)) {
      ok = false;
      ranLabels.push("oxfmt/oxlint(missing)");
      errLog("pre-push: node_modules/.bin/{oxfmt,oxlint} missing; run npm ci to enable JS checks");
    } else {
      ranLabels.push(`oxfmt(${plan.jsFiles.length})`);
      const r1 = runStep(
        "oxfmt",
        oxfmt,
        ["-c", path.join(cwd, "scripts/ci/oxfmt.json"), "--check", ...plan.jsFiles],
        { cwd, spawn },
      );
      if (!r1.ok) ok = false;

      ranLabels.push(`oxlint(${plan.jsFiles.length})`);
      const r2 = runStep(
        "oxlint",
        oxlint,
        ["-c", path.join(cwd, "scripts/ci/oxlint.json"), ...plan.jsFiles],
        { cwd, spawn },
      );
      if (!r2.ok) ok = false;
    }
  }
  if (plan.jsFiles.length > 0 && !plan.hasDocsOrPkg) {
    ranLabels.push("check:node-arch");
    const r = runStep(
      "check:node-arch",
      process.execPath,
      [path.join(cwd, "scripts/check-node-arch.mjs")],
      { cwd, spawn },
    );
    if (!r.ok) ok = false;
  }
  if (plan.hasSketch) {
    ranLabels.push("sketch:lint");
    const r = runStep(
      "sketch:lint",
      process.execPath,
      [path.join(cwd, "scripts/sketch-lint.mjs"), "--sketch", "core-loop"],
      { cwd, spawn },
    );
    if (!r.ok) ok = false;
  }
  if (plan.hasDocsOrPkg) {
    ranLabels.push("check:project");
    const r1 = runStep(
      "check:project",
      process.execPath,
      [path.join(cwd, "scripts/check-project.mjs")],
      {
        cwd,
        spawn,
      },
    );
    if (!r1.ok) ok = false;

    ranLabels.push("check:docs");
    const r2 = runStep("check:docs", process.execPath, [path.join(cwd, "scripts/check-docs.mjs")], {
      cwd,
      spawn,
    });
    if (!r2.ok) ok = false;
  }
  if (plan.hasUiAudit) {
    ranLabels.push("sketch:ui-audit");
    const r = runStep(
      "sketch:ui-audit",
      process.execPath,
      [path.join(cwd, "scripts/ui-audit.mjs")],
      { cwd, spawn },
    );
    if (!r.ok) ok = false;
  }
  if (plan.hasBriefs) {
    ranLabels.push("check:briefs");
    const r = runStep(
      "check:briefs",
      process.execPath,
      [path.join(cwd, "scripts/brief-check.mjs")],
      { cwd, spawn },
    );
    if (!r.ok) ok = false;
  }
  if (plan.hasKnownFailing) {
    ranLabels.push("known-failing");
    const r = runStep(
      "known-failing",
      process.execPath,
      ["--test", path.join(cwd, "scripts/known-failing.test.mjs")],
      { cwd, spawn },
    );
    if (!r.ok) ok = false;
  }

  if (plan.sizesAgainst) {
    ranLabels.push("size-limits");
    const r = runStep(
      "size-limits",
      process.execPath,
      [path.join(cwd, "scripts/ci/size-limits.mjs"), "--base", plan.sizesAgainst],
      { cwd, spawn },
    );
    if (!r.ok) ok = false;
  }

  if (plan.goneSince) {
    ranLabels.push("gone-names");
    const r = runStep(
      "gone-names",
      process.execPath,
      [path.join(cwd, "scripts/gone-names.mjs"), "--base", plan.goneSince],
      { cwd, spawn },
    );
    if (!r.ok) ok = false;
  }

  if (plan.guardsSince) {
    const args = ["--guards-only", "--base", plan.guardsSince];
    const ran = spawn(process.execPath, [path.join(cwd, "scripts/sketch-fast.mjs"), ...args], {
      cwd,
      encoding: "utf8",
      timeout: GUARDS_MS,
    });
    const missing = missingGuards(ran.stdout);
    // quirk: GitHub compares with the pull request's own base and without files git does not know, so this may speak of a
    // quirk: line that is fine there. It tells and holds nothing back.
    const found = missing?.length ? `${missing.length} to say, compared with the trunk` : "";
    ranLabels.push(missing ? `test-guards${found && `(${found})`}` : "test-guards(not read)");
    for (const line of missing ?? []) errLog(`pre-push[test-guards]: ${line}`);
  }

  if (plan.scripts?.length > 0) {
    const r = runStep(
      "load",
      process.execPath,
      [path.join(cwd, "scripts/load-check.mjs"), ...plan.scripts],
      { cwd, spawn, stdio: ["inherit", "pipe", "inherit"] },
    );
    const unread = /(\d+) scripts NOT reached/.exec(r.stdout)?.[1];
    const left = unread ? `, ${unread} scripts NOT reached: npm run sketch:load -- --all` : "";
    ranLabels.push(`load(${plan.scripts.length}${left})`);
    loadMs = r.ms;
    // quirk: a load check that could not read everything does not hold the push back; it is named instead.
    if (!r.ok && r.status !== NOT_COMPLETE) ok = false;
  }

  return { ok, ranLabels, loadMs };
}

export function evaluateHookOutcome({
  ok,
  elapsedS,
  budgetS = HOOK_BUDGET_S,
  loadStart,
  loadEnd,
  cpus,
  ranLabels = [],
}) {
  const elapsedDisplay =
    elapsedS > budgetS && elapsedS.toFixed(2) === budgetS.toFixed(2)
      ? elapsedS.toFixed(3)
      : elapsedS.toFixed(2);
  const summary = ranLabels.length > 0 ? ranLabels.join(", ") : "no matching files";
  if (!ok) {
    return {
      exitCode: 1,
      status: "FAIL",
      message: `pre-push: FAIL in ${elapsedDisplay}s (${summary})`,
    };
  }
  if (elapsedS > budgetS) {
    if (isHighLoad({ loadStart, loadEnd, cpus })) {
      const peak = Math.max(
        Number.isFinite(loadStart) ? loadStart : 0,
        Number.isFinite(loadEnd) ? loadEnd : 0,
      );
      return {
        exitCode: 0,
        status: "PASS_UNDER_LOAD",
        message: `pre-push: PASS_UNDER_LOAD (${elapsedDisplay}s > ${budgetS}s; load=${peak.toFixed(2)}/${cpus}; ${summary})`,
      };
    }
    return {
      exitCode: 1,
      status: "OVER_BUDGET",
      message: `pre-push: OVER_BUDGET (${elapsedDisplay}s > ${budgetS}s; ${summary})`,
    };
  }
  return {
    exitCode: 0,
    status: "PASS",
    message: `pre-push: PASS in ${elapsedDisplay}s / ${budgetS}s (${summary})`,
  };
}

export function parseHookArgs(argv) {
  const opts = { base: null };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--base") {
      if (i + 1 >= argv.length || !argv[i + 1] || argv[i + 1].startsWith("-")) {
        throw new Error("--base requires a ref");
      }
      opts.base = argv[++i];
    } else {
      throw new Error(`unknown argument: ${argv[i]}`);
    }
  }
  return opts;
}

function refuseWhileMeasuring() {
  const quiet = quietUntil(quietFile());
  if (!quiet) return;
  const time = quiet.toTimeString().slice(0, 5);
  console.error(`pre-push: REFUSED, this computer is measuring until ${time}. Nothing was checked`);
  console.error("or sent. Push again after that time.");
  process.exit(1);
}

if (isMain(import.meta.url)) {
  const started = performance.now();
  const loadStart = os.loadavg()[0];
  const cpus = os.cpus().length;
  refuseWhileMeasuring();
  try {
    const opts = parseHookArgs(process.argv.slice(2));
    let files = [];
    let unpublished = [];
    let tips = [];
    let trial = false;
    let pushed = "";
    if (opts.base) {
      files = gitLines(["diff", "--no-renames", "--name-only", `${opts.base}...HEAD`]);
      unpublished = [`${opts.base}..HEAD`];
      tips = ["HEAD"];
    } else {
      const stdin = process.stdin.isTTY ? "" : readFileSync(0, "utf8");
      pushed = stdin;
      const ranges = parsePushStdin(stdin);
      trial = onlyCloudTrials(stdin);
      tips = ranges.map((range) => range.localSha);
      files = [...new Set(ranges.flatMap((range) => changedFilesForRange(range)))];
      if (ranges.length) {
        unpublished = [...ranges.map((range) => range.localSha), "--not", "--remotes"];
      }
    }

    if (!checkNeverPublic(tips)) process.exit(1);
    if (trial) {
      const sent = checkPushedIdentity(unpublished) && checkPushedPrivate(unpublished);
      console.error(`pre-push: ${sent ? "PASS" : "FAIL"} (cloud trial: private and identity only)`);
      process.exit(sent ? 0 : 1);
    }
    if (!checkTrunkGate(pushed)) process.exit(1);
    let waitedMs = 0;
    if (files.length) {
      const held = takePlace(path.join(path.dirname(quietFile()), "push-places"));
      process.on("exit", held.release);
      for (const signal of ["SIGINT", "SIGTERM", "SIGHUP"])
        process.on(signal, () => process.exit(1));
      waitedMs = held.waitedMs;
      refuseWhileMeasuring();
    }

    const plan = planHookChecks(files);
    if (
      files.some(isMeasured) &&
      gitOptional(["rev-parse", "--verify", "-q", TRUNK_HERE], { cwd: root })
    )
      plan.sizesAgainst = TRUNK_HERE;
    // quirk: a merge of the trunk changes hundreds of scripts that were loaded when they were
    // quirk: pushed there, so only what these commits wrote themselves is loaded again.
    // quirk: a merge can take a name away or bring a use of one, with no script of its own written.
    if (plan.scripts.length) {
      const tip = unpublished[0]?.split("..").at(-1);
      plan.goneSince = opts.base ?? (tip ? lastPushed(tip, { cwd: root }) : null);
    }
    const written = writtenFiles(unpublished);
    plan.scripts = plan.scripts.filter((file) => written.has(file));
    if (plan.scripts.length) plan.guardsSince = guardsBase(unpublished);
    const named = checkPushedIdentity(unpublished);
    const clean = checkPushedPrivate(unpublished);
    const ready =
      !files.some((file) => isGameFile(file) || CHECKER.includes(file)) || checkReady(pushed);
    noticeLostAssets(unpublished);
    const checked = executeHookPlan(plan);
    const ok = named && clean && ready && checked.ok;
    const ranLabels = [...(unpublished.length ? ["private"] : []), ...checked.ranLabels];
    const { loadMs } = checked;
    const loadEnd = os.loadavg()[0];
    const elapsedS = (performance.now() - started - loadMs - waitedMs) / 1000;
    const outcome = evaluateHookOutcome({
      ok,
      elapsedS,
      budgetS: HOOK_BUDGET_S,
      loadStart,
      loadEnd,
      cpus,
      ranLabels,
    });
    if (outcome.exitCode === 0) {
      console.log(outcome.message);
    } else {
      console.error(outcome.message);
    }
    process.exitCode = outcome.exitCode;
  } catch (error) {
    console.error(`pre-push: ${error.message}`);
    process.exitCode = 2;
  }
}
