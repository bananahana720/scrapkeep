#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { appendFileSync, mkdtempSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "../lib/cli.mjs";
import { gitExec, gitLines, gitOptional, gitRun } from "../lib/git.mjs";

export const DEFAULT_PROTECTED_BRANCHES = Object.freeze([
  "main",
  "cand/first-player-alpha",
  "t3/trunk",
]);

export const DEFAULT_PROTECTED_PREFIXES = Object.freeze([
  "cand/",
  "account-export",
  "wip/pc-export",
]);

export const DEFAULT_TRUNKS = Object.freeze(["main", "cand/first-player-alpha", "t3/trunk"]);
export const DEFAULT_SCRATCH_PREFIXES = Object.freeze(["scratch/"]);
export const DEFAULT_MERGED_GRACE_HOURS = 24;
export const DEFAULT_SCRATCH_STALE_DAYS = 7;
export const DEFAULT_CACHE_KEEP_PER_FAMILY = 2;
export const DEFAULT_CACHE_MIN_AGE_HOURS = 6;
export const DEFAULT_PUSH_BATCH_SIZE = 40;

const HOUR_MS = 60 * 60 * 1000;
const DAY_MS = 24 * HOUR_MS;

function toTimestampMs(value) {
  if (typeof value === "number") return value;
  const parsed = Date.parse(String(value ?? ""));
  return Number.isFinite(parsed) ? parsed : 0;
}

function toSet(values) {
  if (!values) return new Set();
  return values instanceof Set ? values : new Set(values);
}

export function isProtectedBranch(
  name,
  {
    protectedBranches = DEFAULT_PROTECTED_BRANCHES,
    protectedPrefixes = DEFAULT_PROTECTED_PREFIXES,
  } = {},
) {
  const exact = toSet(protectedBranches);
  if (exact.has(name)) return true;
  for (const prefix of protectedPrefixes) {
    if (name.startsWith(prefix)) return true;
  }
  return false;
}

export function planBranchPrune({
  refs,
  mergedByTrunk = {},
  openPrHeads = [],
  openPrBases = [],
  protectedBranches = DEFAULT_PROTECTED_BRANCHES,
  protectedPrefixes = DEFAULT_PROTECTED_PREFIXES,
  trunks = DEFAULT_TRUNKS,
  scratchPrefixes = DEFAULT_SCRATCH_PREFIXES,
  mergedGraceHours = DEFAULT_MERGED_GRACE_HOURS,
  scratchStaleDays = DEFAULT_SCRATCH_STALE_DAYS,
  nowMs = Date.now(),
}) {
  const prHeads = toSet(openPrHeads);
  const prBases = toSet(openPrBases);
  const trunkSets = new Map();
  for (const trunk of trunks) {
    if (mergedByTrunk[trunk]) trunkSets.set(trunk, toSet(mergedByTrunk[trunk]));
  }

  const mergedCutoffMs = nowMs - mergedGraceHours * HOUR_MS;
  const scratchCutoffMs = nowMs - scratchStaleDays * DAY_MS;

  const deleteList = [];
  const keepList = [];
  const skippedRecent = [];

  for (const ref of [...refs].sort((a, b) => (a.name < b.name ? -1 : a.name > b.name ? 1 : 0))) {
    const committedMs = toTimestampMs(ref.committedAt);

    if (
      isProtectedBranch(ref.name, { protectedBranches, protectedPrefixes }) ||
      prHeads.has(ref.name) ||
      prBases.has(ref.name)
    ) {
      keepList.push({ ...ref, reason: "pinned" });
      continue;
    }

    let mergedTrunk = null;
    for (const trunk of trunks) {
      if (trunkSets.get(trunk)?.has(ref.name)) {
        mergedTrunk = trunk;
        break;
      }
    }

    if (mergedTrunk) {
      if (committedMs > mergedCutoffMs) {
        skippedRecent.push({ ...ref, reason: `recent-merged:${mergedTrunk}` });
      } else {
        deleteList.push({
          ...ref,
          reason: mergedTrunk === "main" ? "merged-main" : `merged-trunk:${mergedTrunk}`,
        });
      }
      continue;
    }

    const isScratch = scratchPrefixes.some((prefix) => ref.name.startsWith(prefix));
    if (isScratch) {
      if (committedMs > scratchCutoffMs) {
        skippedRecent.push({ ...ref, reason: "recent-scratch" });
      } else {
        deleteList.push({ ...ref, reason: "stale-scratch" });
      }
      continue;
    }

    keepList.push({ ...ref, reason: "unmerged" });
  }

  return { deleteList, keepList, skippedRecent };
}

export function cacheFamilyKey(cache) {
  const key = String(cache.key ?? "");
  const godotImport = /^(.+-godot-import-v\d+-[^-]+-[^-]+-[0-9a-f]{64})-[0-9a-f]{40,64}$/.exec(key);
  if (godotImport) return godotImport[1];
  const godotCloud = /^(.+-godot-import-cloud-v\d+-[^-]+-[^-]+)-\d{4}-\d{2}-\d{2}$/.exec(key);
  if (godotCloud) return godotCloud[1];
  const gitFiles = /^(.+-git-files-(?:v\d+|cloud-v\d+)(?:-[^0-9].*)?)-\d{4}-\d{2}$/.exec(key);
  if (gitFiles) return gitFiles[1];
  return key;
}

export function planCachePrune({
  caches,
  liveBranches,
  keepPerFamily = DEFAULT_CACHE_KEEP_PER_FAMILY,
  minAgeHours = DEFAULT_CACHE_MIN_AGE_HOURS,
  nowMs = Date.now(),
}) {
  const liveSet = toSet(liveBranches);
  const cutoffMs = nowMs - minAgeHours * HOUR_MS;
  const deleteList = [];
  const keepList = [];
  const grouped = new Map();

  for (const cache of caches) {
    const ref = String(cache.ref ?? "");
    if (ref.startsWith("refs/heads/")) {
      const branch = ref.slice("refs/heads/".length);
      if (!liveSet.has(branch)) {
        deleteList.push({ ...cache, reason: "deleted-branch" });
        continue;
      }
    }
    const bucketKey = `${ref}\0${cacheFamilyKey(cache)}`;
    if (!grouped.has(bucketKey)) grouped.set(bucketKey, []);
    grouped.get(bucketKey).push(cache);
  }

  for (const bucket of grouped.values()) {
    const ordered = [...bucket].sort((a, b) => {
      const accessDiff = toTimestampMs(b.last_accessed_at) - toTimestampMs(a.last_accessed_at);
      if (accessDiff !== 0) return accessDiff;
      const createDiff = toTimestampMs(b.created_at) - toTimestampMs(a.created_at);
      if (createDiff !== 0) return createDiff;
      return Number(b.id ?? 0) - Number(a.id ?? 0);
    });
    for (let i = 0; i < ordered.length; i++) {
      const item = ordered[i];
      const lastUsedMs = toTimestampMs(item.last_accessed_at || item.created_at);
      if (i < keepPerFamily || lastUsedMs > cutoffMs) {
        keepList.push(item);
      } else {
        deleteList.push({ ...item, reason: "superseded" });
      }
    }
  }

  deleteList.sort((a, b) => Number(a.id ?? 0) - Number(b.id ?? 0));
  return { deleteList, keepList };
}

export function buildDeletePushArgs(batch, remote = "origin") {
  const args = ["push", remote];
  for (const item of batch) {
    args.push(`--force-with-lease=refs/heads/${item.name}:${item.sha}`);
  }
  for (const item of batch) {
    args.push(`:refs/heads/${item.name}`);
  }
  return args;
}

export function formatSummaryMarkdown({
  apply,
  branchPlan,
  cachePlan,
  branchResults = null,
  cacheResults = null,
}) {
  const lines = [];
  lines.push(`## Repo Hygiene (${apply ? "apply" : "dry-run"})`);
  lines.push("");

  if (branchPlan) {
    const counts = new Map();
    for (const item of branchPlan.deleteList) {
      counts.set(item.reason, (counts.get(item.reason) ?? 0) + 1);
    }
    lines.push("### Remote branches");
    lines.push(
      `- Candidates: **${branchPlan.deleteList.length}** | Kept: **${branchPlan.keepList.length}** | Grace-window skipped: **${branchPlan.skippedRecent.length}**`,
    );
    if (branchResults) {
      lines.push(
        `- Deleted: **${branchResults.deleted.length}** | Skipped/Failed: **${branchResults.failed.length}**`,
      );
    }
    for (const [reason, count] of [...counts.entries()].sort()) {
      lines.push(`  - \`${reason}\`: ${count}`);
    }
    if (branchPlan.deleteList.length > 0) {
      const shown = branchPlan.deleteList.slice(0, 50);
      lines.push("");
      lines.push("<details><summary>Branch SHA recovery manifest</summary>");
      lines.push("");
      lines.push("| Branch | SHA | Reason |");
      lines.push("|---|---|---|");
      for (const item of shown) {
        lines.push(`| \`${item.name}\` | \`${item.sha.slice(0, 12)}\` | \`${item.reason}\` |`);
      }
      if (branchPlan.deleteList.length > shown.length) {
        lines.push(`| _...and ${branchPlan.deleteList.length - shown.length} more_ | | |`);
      }
      lines.push("");
      lines.push("</details>");
    }
    lines.push("");
  }

  if (cachePlan) {
    const freedBytes = cachePlan.deleteList.reduce(
      (sum, item) => sum + Number(item.size_in_bytes ?? 0),
      0,
    );
    const keptBytes = cachePlan.keepList.reduce(
      (sum, item) => sum + Number(item.size_in_bytes ?? 0),
      0,
    );
    const fmtGiB = (bytes) => `${(bytes / 1073741824).toFixed(2)} GiB`;
    lines.push("### Actions caches");
    lines.push(
      `- Candidates: **${cachePlan.deleteList.length}** (${fmtGiB(freedBytes)}) | Kept: **${cachePlan.keepList.length}** (${fmtGiB(keptBytes)})`,
    );
    if (cacheResults) {
      lines.push(
        `- Deleted: **${cacheResults.deleted.length}** | Failed: **${cacheResults.failed.length}**`,
      );
    }
    lines.push("");
  }

  return lines.join("\n") + "\n";
}

function ghJson(args, { cwd = REPO_ROOT, spawn = spawnSync } = {}) {
  const ran = spawn("gh", args, {
    cwd,
    encoding: "utf8",
    maxBuffer: 64 * 1024 * 1024,
  });
  if (ran.error || ran.status !== 0) {
    const detail = ran.error?.message || (ran.stderr || ran.stdout || "").trim();
    throw new Error(`gh ${args.slice(0, 2).join(" ")} failed: ${detail}`.trim());
  }
  return JSON.parse(ran.stdout || "null");
}

function repoApiPrefix(repo) {
  return repo ? `repos/${repo}` : "repos/{owner}/{repo}";
}

function fetchOpenPulls(repo, opts) {
  const pages = ghJson(
    ["api", "--paginate", "--slurp", `${repoApiPrefix(repo)}/pulls?state=open&per_page=100`],
    opts,
  );
  return Array.isArray(pages) ? pages.flat() : [];
}

function fetchActionsCaches(repo, opts) {
  const pages = ghJson(
    ["api", "--paginate", "--slurp", `${repoApiPrefix(repo)}/actions/caches?per_page=100`],
    opts,
  );
  if (!Array.isArray(pages)) return [];
  return pages.flatMap((page) => page?.actions_caches ?? []);
}

function readGitMetadataFromRemote(remote, trunks, { cwd = REPO_ROOT } = {}) {
  const remoteUrl = gitExec(["remote", "get-url", remote], { cwd });
  const extraHeaders = gitOptional(
    ["config", "--get-all", "http.https://github.com/.extraheader"],
    {
      cwd,
    },
  );
  const tmpDir = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-hygiene-"));
  try {
    const cloneArgs = [];
    if (extraHeaders) {
      for (const header of extraHeaders.split("\n").filter(Boolean)) {
        cloneArgs.push("-c", `http.https://github.com/.extraheader=${header}`);
      }
    }
    cloneArgs.push("clone", "--bare", "--filter=tree:0", "--no-tags", remoteUrl, tmpDir);
    gitExec(cloneArgs, { cwd });

    const refLines = gitLines(
      [
        "--git-dir",
        tmpDir,
        "for-each-ref",
        "--format=%(refname:short)\t%(objectname)\t%(committerdate:iso-strict)",
        "refs/heads/",
      ],
      { cwd },
    );
    const refs = refLines.map((line) => {
      const [name, sha, committedAt] = line.split("\t");
      return { name, sha, committedAt };
    });

    const refSet = new Set(refs.map((r) => r.name));
    const mergedByTrunk = {};
    for (const trunk of trunks) {
      if (!refSet.has(trunk)) continue;
      const merged = gitLines(["--git-dir", tmpDir, "branch", "--merged", trunk], { cwd }).map(
        (line) => line.replace(/^\*\s*/, "").trim(),
      );
      mergedByTrunk[trunk] = merged;
    }

    return { refs, mergedByTrunk };
  } finally {
    rmSync(tmpDir, { recursive: true, force: true });
  }
}

function applyBranchDeletions(
  deleteList,
  { remote = "origin", batchSize = DEFAULT_PUSH_BATCH_SIZE, cwd = REPO_ROOT } = {},
) {
  const deleted = [];
  const failed = [];
  for (let i = 0; i < deleteList.length; i += batchSize) {
    const batch = deleteList.slice(i, i + batchSize);
    const ran = gitRun(buildDeletePushArgs(batch, remote), { cwd });
    const stderrLines = String(ran.stderr ?? "").split("\n");
    const deletedNames = new Set();
    for (const line of stderrLines) {
      const match = /^\s*-\s+\[deleted\]\s+(.+)$/.exec(line);
      if (match) deletedNames.add(match[1].trim());
    }
    for (const item of batch) {
      if (deletedNames.has(item.name)) {
        deleted.push(item);
      } else {
        failed.push({
          ...item,
          error:
            ran.error?.message ||
            stderrLines.filter((l) => l.includes(item.name)).join(" ") ||
            `exit ${ran.status}`,
        });
      }
    }
  }
  return { deleted, failed };
}

function applyCacheDeletions(deleteList, { repo = null, cwd = REPO_ROOT } = {}) {
  const deleted = [];
  const failed = [];
  const prefix = repoApiPrefix(repo);
  for (const cache of deleteList) {
    const ran = spawnSync("gh", ["api", "-X", "DELETE", `${prefix}/actions/caches/${cache.id}`], {
      cwd,
      encoding: "utf8",
    });
    if (!ran.error && ran.status === 0) {
      deleted.push(cache);
    } else {
      failed.push({
        ...cache,
        error: ran.error?.message || (ran.stderr || "").trim() || `exit ${ran.status}`,
      });
    }
  }
  return { deleted, failed };
}

function parsePositiveNumber(raw, fallback, flagName) {
  if (raw === undefined) return fallback;
  const num = Number(raw);
  if (!Number.isFinite(num) || num < 0) {
    throw new Error(`--${flagName} must be a non-negative number`);
  }
  return num;
}

function parseArgs(argv) {
  const { values } = parseCliArgs(argv, {
    flags: ["apply", "json", "skip-branches", "skip-caches"],
    values: [
      "repo",
      "remote",
      "merged-grace-hours",
      "scratch-stale-days",
      "cache-keep",
      "cache-min-age-hours",
      "batch-size",
      "summary-file",
    ],
    multi: ["trunk", "protect"],
  });
  return {
    apply: values.apply,
    json: values.json,
    skipBranches: values["skip-branches"],
    skipCaches: values["skip-caches"],
    repo: values.repo ?? null,
    remote: values.remote ?? "origin",
    mergedGraceHours: parsePositiveNumber(
      values["merged-grace-hours"],
      DEFAULT_MERGED_GRACE_HOURS,
      "merged-grace-hours",
    ),
    scratchStaleDays: parsePositiveNumber(
      values["scratch-stale-days"],
      DEFAULT_SCRATCH_STALE_DAYS,
      "scratch-stale-days",
    ),
    cacheKeep: parsePositiveNumber(
      values["cache-keep"],
      DEFAULT_CACHE_KEEP_PER_FAMILY,
      "cache-keep",
    ),
    cacheMinAgeHours: parsePositiveNumber(
      values["cache-min-age-hours"],
      DEFAULT_CACHE_MIN_AGE_HOURS,
      "cache-min-age-hours",
    ),
    batchSize: Math.max(
      1,
      Math.floor(parsePositiveNumber(values["batch-size"], DEFAULT_PUSH_BATCH_SIZE, "batch-size")),
    ),
    trunks: values.trunk.length > 0 ? values.trunk : [...DEFAULT_TRUNKS],
    protectedBranches: [...DEFAULT_PROTECTED_BRANCHES, ...values.protect],
    summaryFile: values["summary-file"] ?? process.env.GITHUB_STEP_SUMMARY ?? null,
  };
}

if (isMain(import.meta.url)) {
  try {
    const opts = parseArgs(process.argv.slice(2));
    let refs = [];
    let mergedByTrunk = {};
    let branchPlan = null;
    let branchResults = null;
    let cachePlan = null;
    let cacheResults = null;

    if (!opts.skipBranches || !opts.skipCaches) {
      const gitData = readGitMetadataFromRemote(opts.remote, opts.trunks);
      refs = gitData.refs;
      mergedByTrunk = gitData.mergedByTrunk;
    }

    if (!opts.skipBranches) {
      const openPulls = fetchOpenPulls(opts.repo);
      const openPrHeads = openPulls.map((pr) => pr?.head?.ref).filter(Boolean);
      const openPrBases = openPulls.map((pr) => pr?.base?.ref).filter(Boolean);
      branchPlan = planBranchPrune({
        refs,
        mergedByTrunk,
        openPrHeads,
        openPrBases,
        protectedBranches: opts.protectedBranches,
        trunks: opts.trunks,
        mergedGraceHours: opts.mergedGraceHours,
        scratchStaleDays: opts.scratchStaleDays,
      });
      if (opts.apply && branchPlan.deleteList.length > 0) {
        branchResults = applyBranchDeletions(branchPlan.deleteList, {
          remote: opts.remote,
          batchSize: opts.batchSize,
        });
      }
    }

    if (!opts.skipCaches) {
      const deletedSet = new Set((branchResults?.deleted ?? []).map((b) => b.name));
      const liveBranches = refs.map((r) => r.name).filter((name) => !deletedSet.has(name));
      const caches = fetchActionsCaches(opts.repo);
      cachePlan = planCachePrune({
        caches,
        liveBranches,
        keepPerFamily: opts.cacheKeep,
        minAgeHours: opts.cacheMinAgeHours,
      });
      if (opts.apply && cachePlan.deleteList.length > 0) {
        cacheResults = applyCacheDeletions(cachePlan.deleteList, { repo: opts.repo });
      }
    }

    const summary = formatSummaryMarkdown({
      apply: opts.apply,
      branchPlan,
      cachePlan,
      branchResults,
      cacheResults,
    });

    if (opts.summaryFile) {
      appendFileSync(opts.summaryFile, summary);
    }

    if (opts.json) {
      console.log(
        JSON.stringify(
          { apply: opts.apply, branchPlan, cachePlan, branchResults, cacheResults },
          null,
          2,
        ),
      );
    } else {
      process.stdout.write(summary);
    }
  } catch (error) {
    console.error(`prune-branches: ${error.message}`);
    process.exitCode = 1;
  }
}
