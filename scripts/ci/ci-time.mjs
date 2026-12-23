#!/usr/bin/env node

import { execFile } from "node:child_process";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { promisify } from "node:util";
import {
  REPO_ROOT,
  formatJson,
  isMain,
  parseCliArgs,
  runPool,
  writeJsonAtomic,
} from "../lib/cli.mjs";
import { gitLines } from "../lib/git.mjs";

const WORKFLOW = "ci.yml";
const SKETCH_DIR = "sketches/core-loop";
const TIMINGS_FILE = path.join(REPO_ROOT, "scripts", "ci", "godot-ci-timings.json");
const EVENTS = ["pull_request", "push"];
const MAX_REQUESTS = 8;
const MIN_RUNS = 5;
const TOP_ROWS = 8;
const PAGE_SIZE = 100;
const GH_MAX_BUFFER = 256 * 1024 * 1024;
const GH_TRIES = 3;
const NEEDS_SLACK_MS = 2000;
const TRANSIENT_RE = /HTTP 5\d\d|HTTP 429|timed out|timeout|EOF|connection reset/i;
const PASS_RE = /^\S+Z PASS (tests\/\w+\.gd) exit=0 (\d+(?:\.\d+)?)s(?: \(quarantined\))?$/;
const USAGE =
  "usage: ci-time.mjs report [--days 7] [--limit 100] [--branch b] [--target 300] [--json]\n" +
  "       ci-time.mjs timings [--days 7] [--log-dir DIR]";

const byCodePoint = (a, b) => (a < b ? -1 : a > b ? 1 : 0);
const seconds = (from, to) => Math.max(0, (Date.parse(to) - Date.parse(from)) / 1000);

export function percentile(values, p) {
  if (values.length === 0) return null;
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.max(0, Math.ceil(p * sorted.length) - 1)];
}

export function median(values) {
  if (values.length === 0) return null;
  const sorted = [...values].sort((a, b) => a - b);
  const mid = sorted.length >> 1;
  return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
}

export function formatSeconds(value) {
  if (value === null) return "-";
  const whole = Math.round(value);
  return whole < 60
    ? `${whole}s`
    : `${Math.floor(whole / 60)}m${String(whole % 60).padStart(2, "0")}s`;
}

function positiveNumber(name, raw, fallback, { integer = false } = {}) {
  if (raw === undefined) return fallback;
  const value = Number(raw);
  if (!Number.isFinite(value) || value <= 0 || (integer && !Number.isInteger(value))) {
    throw new Error(`--${name} must be a positive ${integer ? "whole number" : "number"}`);
  }
  return value;
}

export function parseCiTimeArgs(argv) {
  const [command, ...rest] = argv;
  if (command === "report") {
    const { values } = parseCliArgs(rest, {
      flags: ["json"],
      values: ["days", "limit", "branch", "target"],
    });
    return {
      command,
      days: positiveNumber("days", values.days, 7),
      limit: positiveNumber("limit", values.limit, 100, { integer: true }),
      branch: values.branch ?? null,
      target: positiveNumber("target", values.target, 300),
      json: values.json,
    };
  }
  if (command === "timings") {
    const { values } = parseCliArgs(rest, { values: ["days", "log-dir"] });
    return {
      command,
      days: positiveNumber("days", values.days, 7),
      logDir: values["log-dir"] ?? null,
    };
  }
  throw new Error(USAGE);
}

export function ghReader({ exec = promisify(execFile), now = Date.now } = {}) {
  const gh = async (args) => {
    for (let attempt = 1; ; attempt++) {
      try {
        const { stdout } = await exec("gh", args, {
          cwd: REPO_ROOT,
          encoding: "utf8",
          maxBuffer: GH_MAX_BUFFER,
        });
        return stdout;
      } catch (error) {
        const detail = String(error.stderr || error.message).trim();
        if (attempt >= GH_TRIES || !TRANSIENT_RE.test(detail)) {
          throw new Error(`gh ${args.slice(0, 2).join(" ")} failed: ${detail}`, { cause: error });
        }
      }
    }
  };
  const api = async (route) =>
    JSON.parse(await gh(["api", `repos/{owner}/{repo}/actions/${route}`]));
  return {
    async listRuns({ days, limit, branch = null }) {
      const since = new Date(now() - days * 86_400_000).toISOString().replace(/\.\d+Z$/, "Z");
      const query = new URLSearchParams({
        status: "completed",
        created: `>=${since}`,
        per_page: String(PAGE_SIZE),
        ...(branch ? { branch } : {}),
      });
      const runs = [];
      for (let page = 1; runs.length < limit; page++) {
        const body = await api(`workflows/${WORKFLOW}/runs?${query}&page=${page}`);
        runs.push(...body.workflow_runs);
        if (body.workflow_runs.length < PAGE_SIZE) break;
      }
      return runs.slice(0, limit);
    },
    firstAttempt: (runId) => api(`runs/${runId}/attempts/1`),
    async firstAttemptJobs(runId) {
      const jobs = [];
      for (let page = 1; ; page++) {
        const body = await api(`runs/${runId}/attempts/1/jobs?per_page=${PAGE_SIZE}&page=${page}`);
        jobs.push(...body.jobs);
        if (body.jobs.length < PAGE_SIZE) return jobs;
      }
    },
    runLog: (runId) => gh(["run", "view", String(runId), "--log"]),
  };
}

export async function readRuns(reader, options) {
  const listed = (await reader.listRuns(options)).filter((run) => EVENTS.includes(run.event));
  return runPool(
    listed.map((run) => async () => {
      const retried = (run.run_attempt ?? 1) > 1;
      const { conclusion } = retried ? await reader.firstAttempt(run.id) : run;
      const jobs = conclusion === "cancelled" ? [] : await reader.firstAttemptJobs(run.id);
      return {
        id: run.id,
        event: run.event,
        branch: run.head_branch,
        createdAt: run.created_at,
        retried,
        conclusion,
        jobs,
      };
    }),
    MAX_REQUESTS,
  );
}

const jobFamily = (name) => name.replace(/ \(.*\)$/, "");
const stepFamily = (name) => name.replace(/\b\d+(?=\/\d+\b)/, "*");
const ranJobs = (run) =>
  run.jobs.filter((job) => job.conclusion !== "skipped" && job.started_at && job.completed_at);
const ranSteps = (job) =>
  (job.steps ?? []).filter(
    (step) => step.conclusion !== "skipped" && step.started_at && step.completed_at,
  );

export function runSeconds(run) {
  const ends = ranJobs(run).map((job) => Date.parse(job.completed_at));
  if (ends.length === 0) return null;
  return seconds(run.createdAt, new Date(Math.max(...ends)).toISOString());
}

export function holdUp(run) {
  const jobs = ranJobs(run);
  const latest = (list) =>
    list.reduce(
      (best, job) =>
        !best || Date.parse(job.completed_at) > Date.parse(best.completed_at) ? job : best,
      null,
    );
  const chain = [];
  let job = latest(jobs);
  while (job) {
    chain.push(job);
    const readyBy = Date.parse(job.created_at ?? job.started_at) + NEEDS_SLACK_MS;
    job = latest(
      jobs.filter((other) => !chain.includes(other) && Date.parse(other.completed_at) <= readyBy),
    );
  }
  const parts = chain.flatMap((link) => [
    {
      job: link.name,
      step: "waiting for a runner",
      seconds: seconds(link.created_at ?? link.started_at, link.started_at),
    },
    ...ranSteps(link).map((step) => ({
      job: link.name,
      step: step.name,
      seconds: seconds(step.started_at, step.completed_at),
    })),
  ]);
  return parts.reduce((best, part) => (!best || part.seconds > best.seconds ? part : best), null);
}

function slowest(runs, measure) {
  const samples = new Map();
  for (const run of runs) {
    const perRun = new Map();
    for (const [name, value] of measure(run)) {
      perRun.set(name, Math.max(value, perRun.get(name) ?? 0));
    }
    for (const [name, value] of perRun) {
      if (!samples.has(name)) samples.set(name, []);
      samples.get(name).push(value);
    }
  }
  return [...samples]
    .map(([name, values]) => ({
      name,
      n: values.length,
      medianS: median(values),
      p90S: percentile(values, 0.9),
    }))
    .sort((a, b) => b.p90S - a.p90S || b.medianS - a.medianS || byCodePoint(a.name, b.name))
    .slice(0, TOP_ROWS);
}

const jobTimes = (run) =>
  ranJobs(run).map((job) => [jobFamily(job.name), seconds(job.started_at, job.completed_at)]);
const stepTimes = (run) =>
  ranJobs(run).flatMap((job) =>
    ranSteps(job).map((step) => [
      `${jobFamily(job.name)} / ${stepFamily(step.name)}`,
      seconds(step.started_at, step.completed_at),
    ]),
  );

function summarize(runs, targetS) {
  const walls = runs.map((run) => run.wallS);
  const p90S = percentile(walls, 0.9);
  const verdict = runs.length < MIN_RUNS ? "too few runs" : p90S < targetS ? "under" : "over";
  return { n: runs.length, medianS: median(walls), p90S, verdict };
}

export function buildReport(runs, targetS) {
  const events = {};
  for (const event of EVENTS) {
    const mine = runs.filter((run) => run.event === event);
    const kept = mine.filter((run) => run.conclusion !== "cancelled");
    const measured = kept
      .map((run) => ({ ...run, wallS: runSeconds(run) }))
      .filter((run) => run.wallS !== null);
    events[event] = {
      green: summarize(
        measured.filter((run) => run.conclusion === "success"),
        targetS,
      ),
      all: summarize(measured, targetS),
      cancelled: mine.length - kept.length,
      withoutJobs: kept.length - measured.length,
      retried: mine.filter((run) => run.retried).length,
      slowestJobs: slowest(measured, jobTimes),
      slowestSteps: slowest(measured, stepTimes),
      overTarget: measured
        .filter((run) => run.wallS >= targetS)
        .sort((a, b) => b.wallS - a.wallS)
        .map((run) => ({
          id: run.id,
          branch: run.branch,
          conclusion: run.conclusion,
          wallS: run.wallS,
          heldUpBy: holdUp(run),
        })),
    };
  }
  const created = runs.map((run) => run.createdAt).sort(byCodePoint);
  return { targetS, from: created[0] ?? null, to: created.at(-1) ?? null, events };
}

export function reportExit(report) {
  const verdicts = Object.values(report.events).flatMap(({ green, all }) => [
    green.verdict,
    all.verdict,
  ]);
  if (verdicts.includes("over")) return 1;
  return verdicts.includes("under") ? 0 : 2;
}

export function formatReport(report) {
  const target = formatSeconds(report.targetS);
  const lines = [
    `${WORKFLOW} runs created ${report.from ?? "-"} to ${report.to ?? "-"}, target ${target}`,
    "run created to last job done, first attempts only, nearest-rank p90",
  ];
  const statLine = (label, stat) =>
    `  ${label.padEnd(15)} n=${String(stat.n).padEnd(4)} median ${formatSeconds(stat.medianS).padEnd(7)} p90 ${formatSeconds(stat.p90S).padEnd(7)} ${stat.verdict === "too few runs" ? stat.verdict : `${stat.verdict} ${target}`}`;
  const table = (title, rows) => {
    if (rows.length === 0) return;
    lines.push(`  ${title} (slowest leg of each run, all completed runs)`);
    for (const row of rows) {
      lines.push(
        `    median ${formatSeconds(row.medianS).padEnd(7)} p90 ${formatSeconds(row.p90S).padEnd(7)} n=${String(row.n).padEnd(4)} ${row.name}`,
      );
    }
  };
  const judged = { over: [], under: [], "too few runs": [] };
  for (const [event, data] of Object.entries(report.events)) {
    judged[data.green.verdict].push(`${event} green`);
    judged[data.all.verdict].push(`${event} all`);
    lines.push("", event, statLine("green", data.green), statLine("all completed", data.all));
    lines.push(
      `  left out: ${data.cancelled} cancelled, ${data.withoutJobs} without a finished job; ${data.retried} re-run, read at the first attempt`,
    );
    table("slowest jobs", data.slowestJobs);
    table("slowest steps", data.slowestSteps);
    if (data.overTarget.length > 0) lines.push(`  runs at or over ${target}`);
    for (const run of data.overTarget) {
      const held = run.heldUpBy;
      lines.push(
        `    ${formatSeconds(run.wallS).padEnd(7)} ${run.id} ${run.conclusion} ${run.branch}: ${held.job} / ${held.step} ${formatSeconds(held.seconds)}`,
      );
    }
  }
  lines.push("");
  if (judged.over.length > 0) lines.push(`p90 over ${target}: ${judged.over.join(", ")}`);
  if (judged.under.length > 0) lines.push(`p90 under ${target}: ${judged.under.join(", ")}`);
  if (judged["too few runs"].length > 0) {
    lines.push(`too few runs, not judged: ${judged["too few runs"].join(", ")}`);
  }
  return `${lines.join("\n")}\n`;
}

export function parseGodotTimings(log) {
  const samples = [];
  for (const line of log.split("\n")) {
    const [job, , ...text] = line.split("\t");
    if (!job.startsWith("Godot ")) continue;
    const match = PASS_RE.exec(text.join("\t").trimEnd());
    if (match) samples.push([match[1], Math.round(Number(match[2]) * 1000)]);
  }
  return samples;
}

export function mergeTimings(previous, logs, exists) {
  const samples = new Map();
  const used = [];
  for (const { id, text } of logs) {
    const found = parseGodotTimings(text);
    if (found.length > 0) used.push(Number(id));
    for (const [name, ms] of found) {
      if (!samples.has(name)) samples.set(name, []);
      samples.get(name).push(ms);
    }
  }
  if (used.length === 0) throw new Error(`no Godot PASS lines in ${logs.length} logs`);
  const merged = { ...previous?.tests };
  for (const [name, values] of samples) merged[name] = Math.round(median(values));
  const names = Object.keys(merged).sort(byCodePoint);
  const kept = names.filter((name) => exists(name));
  used.sort((a, b) => a - b);
  return {
    timings: {
      source: `${WORKFLOW} run logs: median PASS time per test over ${used.length} runs, ${used[0]} to ${used.at(-1)}; tests without a new sample keep their older time`,
      tests: Object.fromEntries(kept.map((name) => [name, merged[name]])),
    },
    logsUsed: used.length,
    measured: kept.filter((name) => samples.has(name)).length,
    dropped: names.length - kept.length,
  };
}

export function readSavedLogs(dir) {
  return readdirSync(dir)
    .map((file) => ({ file, id: /^r_(\d+)\.txt$/.exec(file)?.[1] }))
    .filter(({ id }) => id)
    .sort((a, b) => Number(a.id) - Number(b.id))
    .map(({ file, id }) => ({ id, text: readFileSync(path.join(dir, file), "utf8") }));
}

export async function fetchLogs(reader, options, errLog) {
  const runs = await reader.listRuns(options);
  const logs = await runPool(
    runs.map((run) => async () => {
      try {
        return { id: run.id, text: await reader.runLog(run.id) };
      } catch (error) {
        errLog(`ci-time: no log for run ${run.id}: ${error.message}`);
        return null;
      }
    }),
    MAX_REQUESTS,
  );
  return logs.filter(Boolean);
}

function trackedTests() {
  const found = gitLines(["ls-files", "--", `${SKETCH_DIR}/tests`])
    .filter((file) => file.endsWith(".gd"))
    .map((file) => file.slice(SKETCH_DIR.length + 1));
  if (found.length === 0) throw new Error(`git tracks no tests under ${SKETCH_DIR}/tests`);
  return new Set(found);
}

export async function runCiTime(
  argv,
  {
    reader = ghReader(),
    timingsFile = TIMINGS_FILE,
    tests = trackedTests,
    out = (text) => process.stdout.write(text),
    errLog = console.error,
  } = {},
) {
  try {
    const options = parseCiTimeArgs(argv);
    if (options.command === "report") {
      const report = buildReport(await readRuns(reader, options), options.target);
      out(options.json ? formatJson(report) : formatReport(report));
      return reportExit(report);
    }
    const logs = options.logDir
      ? readSavedLogs(options.logDir)
      : await fetchLogs(reader, { days: options.days, limit: 1000 }, errLog);
    const previous = existsSync(timingsFile) ? JSON.parse(readFileSync(timingsFile, "utf8")) : null;
    const known = tests();
    const { timings, logsUsed, measured, dropped } = mergeTimings(previous, logs, (name) =>
      known.has(name),
    );
    writeJsonAtomic(timingsFile, timings);
    out(
      `${path.relative(REPO_ROOT, timingsFile)}: ${measured} tests timed from ${logsUsed} of ${logs.length} logs, ${Object.keys(timings.tests).length} rows, ${dropped} dropped\n`,
    );
    return 0;
  } catch (error) {
    errLog(`ci-time: ${error.message}`);
    return 2;
  }
}

if (isMain(import.meta.url)) {
  process.exitCode = await runCiTime(process.argv.slice(2));
}
