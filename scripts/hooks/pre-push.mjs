#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import {
  existsSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import {
  KNOWN_FAILING_LEDGER,
  isGodotPath,
  isDocsPath,
  isPackagePath,
  isSkillPath,
  treeFiles,
} from "../ci/affected.mjs";
import { filterFormatTargets } from "../ci/format-changed.mjs";
import { datedRecordPaths } from "../dated-records.mjs";
import { ensureNodeModules } from "../ensure-node-modules.mjs";
import { isMain } from "../lib/cli.mjs";
import { REPO_ROOT, cwdDecidesRepository, git, nulSeparated } from "../lib/git.mjs";
import { processLive } from "../lib/proc.mjs";
import {
  BASELINE_PATH,
  baselineGrowth,
  formatFinding,
  readBaselineAt,
  renamesSince,
} from "../sketch-lint.mjs";

const root = REPO_ROOT;
const SHA = /^(?:[0-9a-f]{40}|[0-9a-f]{64})$/;
const ZERO_SHA = /^0+$/;
export const HOOK_BUDGET_S = 9;
export const HIGH_LOAD_RATIO = 0.5;

export function isHighLoad({ loadStart, loadEnd, cpus }) {
  if (!Number.isFinite(cpus) || cpus <= 0) return false;
  const peak = Math.max(
    Number.isFinite(loadStart) ? loadStart : 0,
    Number.isFinite(loadEnd) ? loadEnd : 0,
  );
  return peak >= cpus * HIGH_LOAD_RATIO;
}

const BRIEFS_TRIGGER = /(?:^|\/)sound\/briefs\/|^scripts\/brief-check\.mjs$/;

export function parsePushStdin(text) {
  if (typeof text !== "string")
    throw new Error("no push on standard input: pipe in git's ref lines, or pass --base <ref>");
  const ranges = [];
  for (const raw of text.split("\n")) {
    const line = raw.trim();
    if (!line) continue;
    const fields = line.split(/\s+/);
    const [, localSha, remoteRef, remoteSha] = fields;
    if (fields.length !== 4 || !SHA.test(localSha) || !SHA.test(remoteSha))
      throw new Error(`cannot read the push line "${line}"`);
    if (ZERO_SHA.test(localSha)) continue;
    ranges.push({ localSha, remoteRef, remoteSha: ZERO_SHA.test(remoteSha) ? null : remoteSha });
  }
  return ranges;
}

export function changedFilesForRange(
  { localSha, remoteSha },
  { cwd = root, spawn = spawnSync } = {},
) {
  const args = remoteSha
    ? ["diff", "--no-renames", "--name-only", "-z", `${remoteSha}..${localSha}`]
    : [
        "log",
        "--no-renames",
        "--name-only",
        "-z",
        "--pretty=format:",
        "-m",
        "--first-parent",
        localSha,
        "--not",
        "--remotes",
      ];
  return [...new Set(nulSeparated(git(args, { cwd, spawn, trim: false })))];
}

const LANDING_LINE = /^(?:stage\/.+|entropy\/gate)$/;

const pushedBranch = (remoteRef) => /^refs\/heads\/(.+)$/.exec(remoteRef ?? "")?.[1];

function remoteBranches({ cwd, spawn }) {
  const refs = git(
    [
      "for-each-ref",
      "--format=%(refname)%00%(refname:lstrip=3)%00%(symref:lstrip=3)",
      "refs/remotes/",
    ],
    { cwd, spawn },
  )
    .split("\n")
    .filter(Boolean)
    .map((line) => line.split("\0"));
  const defaults = new Set(
    refs.filter(([, name, target]) => name === "HEAD" && target).map(([, , target]) => target),
  );
  return { refs, defaults };
}

function landingBase({ localSha, remoteRef }, { cwd = root, spawn = spawnSync } = {}) {
  const branch = pushedBranch(remoteRef);
  if (branch === undefined || LANDING_LINE.test(branch)) return null;
  const { refs, defaults } = remoteBranches({ cwd, spawn });
  if (defaults.size === 0 || defaults.has(branch)) return null;
  const lines = refs
    .filter(([, name]) => defaults.has(name) || LANDING_LINE.test(name))
    .map(([ref]) => ref);
  return soleMergeBase(localSha, lines, { cwd, spawn });
}

export function mainBase(
  { localSha, remoteRef },
  { cwd = root, spawn = spawnSync, errLog = console.error } = {},
) {
  const branch = pushedBranch(remoteRef);
  if (branch === undefined || !LANDING_LINE.test(branch)) return null;
  const { refs, defaults } = remoteBranches({ cwd, spawn });
  const lines = refs.filter(([, name]) => defaults.has(name)).map(([ref]) => ref);
  const base = soleMergeBase(localSha, lines, { cwd, spawn });
  if (base === null)
    errLog(
      `pre-push: did not compare the lint lists of ${localSha} with the remote's default branch: ${
        lines.length === 0
          ? noDefaultReason({ cwd, spawn })
          : `it has no single merge base with ${lines.join(", ")}`
      }`,
    );
  return base;
}

function noDefaultReason({ cwd, spawn }) {
  let target;
  try {
    target = git(["symbolic-ref", "-q", "refs/remotes/origin/HEAD"], { cwd, spawn });
  } catch (error) {
    if (error.status === 1 && !error.stderr.trim())
      return "the remote names no default branch (git remote set-head origin --auto)";
    throw error;
  }
  if (!/^refs\/\S+$/.test(target))
    throw new Error(`git symbolic-ref gave no ref for origin/HEAD: ${JSON.stringify(target)}`);
  return `origin/HEAD names ${target}, which this clone does not have (git fetch origin, or git remote set-head origin --auto)`;
}

function soleMergeBase(localSha, lines, { cwd, spawn }) {
  if (lines.length === 0) return null;
  let bases;
  try {
    bases = git(["merge-base", "--all", localSha, ...lines], { cwd, spawn }).split("\n");
  } catch (error) {
    if (error.status === 1 && !error.stderr.trim()) return null;
    throw error;
  }
  if (!bases.every((sha) => SHA.test(sha)))
    throw new Error(`git merge-base gave no commit id for ${localSha}: ${JSON.stringify(bases)}`);
  return bases.length === 1 ? bases[0] : null;
}

export function rangeBase(range, { cwd = root, spawn = spawnSync } = {}) {
  const landed = landingBase(range, { cwd, spawn });
  if (landed) return landed;
  const { localSha, remoteSha } = range;
  if (remoteSha) return remoteSha;
  const oldest = git(["rev-list", "--first-parent", localSha, "--not", "--remotes"], {
    cwd,
    spawn,
  })
    .split("\n")
    .filter(Boolean)
    .pop();
  return oldest ? `${oldest}^` : localSha;
}

export function pushedChanges(
  ranges,
  { cwd = root, spawn = spawnSync, errLog = console.error } = {},
) {
  return ranges.map((range) => {
    const tree = treeFiles(range.localSha, { cwd, spawn, env: cwdDecidesRepository() });
    const files = changedFilesForRange(range, { cwd, spawn });
    const exists = (file) => tree.has(file);
    return {
      ...planHookChecks(files, exists),
      base: rangeBase(range, { cwd, spawn }),
      mainBase: mainBase(range, { cwd, spawn, errLog }),
      head: range.localSha,
      files,
      exists,
      modes: tree,
    };
  });
}

export function workingTreeDrift(pushed, { cwd = root, spawn = spawnSync } = {}) {
  const differs = new Set();
  for (const { head, files, exists } of pushed) {
    const tracked = nulSeparated(
      git(["diff", "--no-renames", "--name-only", "-z", head], { cwd, spawn, trim: false }),
    );
    const restored = files.filter((file) => !exists(file) && existsSync(path.join(cwd, file)));
    for (const file of [...tracked, ...restored]) differs.add(file);
  }
  return [...differs].sort();
}

const REGULAR_FILE = new Set(["100644", "100755"]);
const MODE_NAMES = { 120000: "a symbolic link", 160000: "a submodule" };

export function readPushedFiles(head, files, { modes, cwd = root, spawn = spawnSync } = {}) {
  if (!(modes instanceof Map))
    throw new Error("readPushedFiles needs the pushed tree's file modes");
  for (const file of files) {
    if (/[\n\r]/.test(file))
      throw new Error(`cannot ask git for ${JSON.stringify(file)}: the path holds a line break`);
    const mode = modes.get(file);
    if (mode === undefined) throw new Error(`${head}:${file} is not in the pushed tree`);
    if (!REGULAR_FILE.has(mode))
      throw new Error(
        `${head}:${file} has mode ${mode}${MODE_NAMES[mode] ? ` (${MODE_NAMES[mode]})` : ""}; the hook checks only regular files (100644, 100755)`,
      );
  }
  const input = Buffer.from(files.map((file) => `${head}:${file}\n`).join(""));
  const out = git(["cat-file", "--batch"], {
    cwd,
    trim: false,
    spawn: (cmd, args, options) => {
      const ran = spawn(cmd, args, { ...options, input, encoding: "buffer" });
      return { ...ran, stderr: ran.stderr ? String(ran.stderr) : "" };
    },
  });
  if (!Buffer.isBuffer(out)) throw new Error(`git cat-file --batch for ${head} gave no output`);
  let at = 0;
  const contents = files.map((file) => {
    const end = out.indexOf(10, at);
    const header = end < 0 ? "" : out.toString("utf8", at, end);
    const [, type, size] = header.match(/^[0-9a-f]+ (\S+) (\d+)$/) ?? [];
    if (type !== "blob")
      throw new Error(`git cat-file cannot show ${head}:${file}: ${header || "no reply"}`);
    const from = end + 1;
    at = from + Number(size) + 1;
    if (out[at - 1] !== 10) throw new Error(`git cat-file cut ${head}:${file} short`);
    return out.subarray(from, at - 1);
  });
  if (at !== out.length)
    throw new Error(`git cat-file --batch for ${head} gave more than was asked`);
  return contents;
}

export function planHookChecks(changedFiles, exists) {
  if (typeof exists !== "function")
    throw new Error("planHookChecks needs the pushed tree's file test");
  const jsFiles = filterFormatTargets(changedFiles, exists);
  const hasSketch = changedFiles.some(isGodotPath);
  const hasDocsOrPkg = changedFiles.some((f) => isDocsPath(f, exists) || isPackagePath(f));
  const hasSkills = changedFiles.some((f) => isSkillPath(f) || f === "scripts/check-skills.mjs");
  const hasBriefs = changedFiles.some((f) => BRIEFS_TRIGGER.test(f));
  const hasKnownFailing = changedFiles.includes(KNOWN_FAILING_LEDGER);
  const hasBaseline = changedFiles.includes(BASELINE_PATH);
  return { jsFiles, hasSketch, hasDocsOrPkg, hasSkills, hasBriefs, hasKnownFailing, hasBaseline };
}

const COPY_NAME = /^copy-([1-9]\d*)-[A-Za-z0-9]{6}$/;
export const STALE_COPY_MS = 60_000;

export function copyFolder({ tmp = os.tmpdir(), uid = process.getuid?.() } = {}) {
  const folder = path.join(
    tmp,
    uid === undefined ? "scrapkeep-pre-push" : `scrapkeep-pre-push-${uid}`,
  );
  try {
    mkdirSync(folder, { mode: 0o700 });
  } catch (error) {
    if (error.code !== "EEXIST") throw error;
  }
  const stat = lstatSync(folder);
  const wrong = !stat.isDirectory()
    ? "is not a folder"
    : uid !== undefined && stat.uid !== uid
      ? `belongs to user ${stat.uid}, not to this user (${uid})`
      : uid !== undefined && (stat.mode & 0o022) !== 0
        ? `can be written by other users (mode ${(stat.mode & 0o777).toString(8)})`
        : null;
  if (wrong) {
    throw new Error(
      `${folder} ${wrong}; the hook keeps its copies of pushed files there. Remove it, or set TMPDIR to a folder only you can write`,
    );
  }
  return folder;
}

export function removeStaleCopies({ errLog = console.error, ...where } = {}) {
  const folder = copyFolder(where);
  for (const name of readdirSync(folder)) {
    const pid = COPY_NAME.exec(name)?.[1];
    if (pid === undefined || processLive(pid) !== false) continue;
    const dir = path.join(folder, name);
    const stat = lstatSync(dir, { throwIfNoEntry: false });
    if (!stat?.isDirectory() || Date.now() - stat.mtimeMs < STALE_COPY_MS) continue;
    try {
      rmSync(dir, { recursive: true, force: true });
    } catch (error) {
      errLog(`pre-push: left the stale copy ${dir}: ${error.message}`);
    }
  }
}

function runStep(label, cmd, args, { cwd = root, spawn = spawnSync } = {}) {
  const t0 = performance.now();
  const ran = spawn(cmd, args, { cwd, stdio: "inherit" });
  const ms = Math.round(performance.now() - t0);
  if (ran.error) {
    console.error(`pre-push[${label}]: failed to start ${cmd}: ${ran.error.message}`);
    return { ok: false, ms };
  }
  return { ok: ran.status === 0, ms };
}

function binPath(name, cwd = root) {
  return path.join(
    cwd,
    "node_modules",
    ".bin",
    process.platform === "win32" ? `${name}.cmd` : name,
  );
}

export function executeHookPlan(
  plans,
  {
    cwd = root,
    exists = existsSync,
    spawn = spawnSync,
    ensureModules = ensureNodeModules,
    errLog = console.error,
    readPushed = (head, files, modes) => readPushedFiles(head, files, { modes, cwd, spawn }),
    readBaseline = (ref) => readBaselineAt(ref, { cwd }),
    readRenames = (base, head) => renamesSince(base, head, { cwd }),
    drift = () => [],
    dated = () => ({ ok: true, ranLabels: [] }),
  } = {},
) {
  let ok = true;
  const ranLabels = [];
  const any = (key) => plans.some((plan) => plan[key]);
  const scripted = plans.filter((plan) => plan.jsFiles.length > 0);

  if (scripted.length > 0) {
    ensureModules(cwd);
    const oxfmt = binPath("oxfmt", cwd);
    const oxlint = binPath("oxlint", cwd);
    const count = scripted.reduce((sum, plan) => sum + plan.jsFiles.length, 0);
    if (!exists(oxfmt) || !exists(oxlint)) {
      ok = false;
      ranLabels.push("oxfmt/oxlint(missing)");
      errLog("pre-push: node_modules/.bin/{oxfmt,oxlint} missing; run npm ci to enable JS checks");
    } else {
      ranLabels.push(`oxfmt(${count})`, `oxlint(${count})`);
      for (const plan of scripted) {
        const copy = mkdtempSync(path.join(copyFolder(), `copy-${process.pid}-`));
        try {
          const contents = readPushed(plan.head, plan.jsFiles, plan.modes);
          plan.jsFiles.forEach((file, i) => {
            mkdirSync(path.dirname(path.join(copy, file)), { recursive: true });
            writeFileSync(path.join(copy, file), contents[i]);
          });
          const steps = [
            ["oxfmt", oxfmt, ["-c", path.join(cwd, "scripts/ci/oxfmt.json"), "--check"]],
            ["oxlint", oxlint, ["-c", path.join(cwd, "scripts/ci/oxlint.json")]],
          ];
          for (const [label, bin, args] of steps)
            if (!runStep(label, bin, [...args, ...plan.jsFiles], { cwd: copy, spawn }).ok)
              ok = false;
        } finally {
          rmSync(copy, { recursive: true, force: true });
        }
      }
    }
  }
  const onDisk = [];
  const step = (label, ...argv) => {
    ranLabels.push(label);
    onDisk.push(label);
    if (!runStep(label, process.execPath, argv, { cwd, spawn }).ok) ok = false;
  };
  const script = (file) => path.join(cwd, "scripts", file);
  if (any("hasSketch")) step("sketch:lint", script("sketch-lint.mjs"), "--sketch", "core-loop");
  if (any("hasDocsOrPkg")) {
    step("check:project", script("check-project.mjs"));
    step("check:docs", script("check-docs.mjs"));
  }
  if (any("hasSkills")) step("check:skills", script("check-skills.mjs"));
  if (any("hasBriefs")) step("check:briefs", script("brief-check.mjs"));
  const compared = plans.flatMap((plan) => [
    ...(plan.hasBaseline ? [{ base: plan.base, head: plan.head }] : []),
    ...(plan.mainBase && plan.mainBase !== plan.base
      ? [{ base: plan.mainBase, head: plan.head, main: true }]
      : []),
  ]);
  if (compared.length > 0) {
    ranLabels.push("baseline");
    for (const { base, head, main } of compared) {
      const grew = baselineGrowth(readBaseline(base), readBaseline(head), readRenames(base, head));
      if (main && grew.length > 0)
        errLog(
          `pre-push: the lint lists of ${head} grew against its merge base with the remote's default branch, ${base}:`,
        );
      for (const item of grew) errLog(formatFinding(item));
      if (grew.length > 0) ok = false;
    }
  }
  if (any("hasKnownFailing")) step("known-failing", "--test", script("known-failing.test.mjs"));
  const records = dated();
  ranLabels.push(...records.ranLabels);
  onDisk.push(...records.ranLabels);
  if (!records.ok) ok = false;
  if (onDisk.length > 0) {
    const differs = drift();
    if (differs.length > 0)
      errLog(
        `pre-push: ${onDisk.join(", ")} read the files on disk, which differ from what this push holds in ${differs.length} file(s): ${differs.slice(0, 8).join(", ")}${differs.length > 8 ? ", ..." : ""}`,
      );
  }

  return { ok, ranLabels };
}

export function runDatedRecords(
  files,
  ranges,
  { cwd = root, spawn = spawnSync, watched = datedRecordPaths(cwd) } = {},
) {
  if (ranges.length === 0 || (watched && !files.some((f) => watched.has(f)))) {
    return { ok: true, ranLabels: [] };
  }
  let ok = true;
  for (const { base, head } of ranges) {
    const r = runStep(
      "dated-records",
      process.execPath,
      [path.join(cwd, "scripts/dated-records.mjs"), "--base", base, "--head", head],
      { cwd, spawn },
    );
    if (!r.ok) ok = false;
  }
  return { ok, ranLabels: [`dated-records(${ranges.length})`] };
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

if (isMain(import.meta.url)) {
  const started = performance.now();
  const loadStart = os.loadavg()[0];
  const cpus = os.cpus().length;
  try {
    const opts = parseHookArgs(process.argv.slice(2));
    removeStaleCopies();
    const ranges = opts.base
      ? [
          {
            localSha: git(["rev-parse", "HEAD"]),
            remoteSha: git(["merge-base", opts.base, "HEAD"]),
          },
        ]
      : parsePushStdin(process.stdin.isTTY ? null : readFileSync(0, "utf8"));
    const pushed = pushedChanges(ranges);
    const { ok, ranLabels } = executeHookPlan(pushed, {
      drift: () => workingTreeDrift(pushed),
      dated: () =>
        runDatedRecords(
          [...new Set(pushed.flatMap((range) => range.files))],
          pushed.map(({ base, head }) => ({ base, head })),
        ),
    });
    const loadEnd = os.loadavg()[0];
    const elapsedS = (performance.now() - started) / 1000;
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
