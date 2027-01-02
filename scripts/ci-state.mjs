#!/usr/bin/env node
// quirk: a red part is told in the words it wrote for GitHub (scripts/lib/say-red.mjs), also while the rest still runs.

import { spawnSync } from "node:child_process";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";

const HELP = `npm run ci:state -- [pull request or full SHA]

Tells whether GitHub's gate is green for exactly this commit, HEAD without an argument.
Exit 0: green. 1: red, running, or never started. 2: no answer, from GitHub or for a word that names no commit.`;

const REPO = "bananahana720/scrapkeep";
const GATE = "CI gate";
const CARRIED = /^CI gate for a part of batch (\d+)/;
export const FULL_RUNS = "Play stopped tests to their end";
const FINE = new Set(["success", "skipped", "neutral"]);

// quirk: only a pull request's run plays the affected game tests; the gate of a bare push is green without them, and a
// quirk: draft's gate has another name. A newer run replaces an older one, whose cancelled jobs stay on the commit for ever.
export function judgeRuns(runs) {
  const newest = new Map();
  for (const run of runs) {
    const held = newest.get(run.event);
    if (!held || run.id > held.id) newest.set(run.event, run);
  }
  const pull = newest.get("pull_request");
  const looked = [pull, newest.get("push")].filter(Boolean);
  const jobs = looked.flatMap((run) => run.jobs);
  const ended = jobs.filter((job) => job.status === "completed");
  const red = ended.filter((job) => !FINE.has(job.conclusion));
  if (red.length)
    return {
      state: "red",
      names: red.map((job) => job.name),
      red: red.filter((job) => job.conclusion === "failure").map(({ id, name }) => ({ id, name })),
      isOpen: red.some((job) => job.failedSteps?.includes(FULL_RUNS)),
    };
  const open = jobs.filter((job) => job.status !== "completed").map((job) => job.name);
  if (open.length || looked.some((run) => run.status !== "completed"))
    return { state: "running", names: open };
  const gate = pull?.jobs.find((job) => job.name === GATE);
  const batch = pull?.jobs.map((job) => CARRIED.exec(job.name)?.[1]).find(Boolean);
  if (batch) return { state: "carried", names: [], batch };
  return { state: gate?.conclusion === "success" ? "green" : "missing", names: [] };
}

export function saySha(sha, { state, names, isOpen, batch }) {
  const list = names.length ? ` (${[...new Set(names)].slice(0, 6).join(", ")})` : "";
  const words = {
    green: "the gate is green",
    red: `GitHub's tests are RED${list}`,
    running: `GitHub's tests are NOT DONE${list}`,
    carried: `its own run played no test, because batch #${batch} carries it: ask for the batch`,
    missing:
      "no pull request ran the game tests on it: a draft or a conflict with the trunk starts none",
  };
  const open = isOpen
    ? `. A test that was stopped for time did not pass its full run either (step "${FULL_RUNS}"): a fault may hide there`
    : "";
  return `ci:state: ${sha.slice(0, 10)}: ${words[state]}${open}`;
}

function askGitHub(route, filter, { spawn = spawnSync } = {}) {
  const ran = spawn("gh", ["api", route, "--jq", filter], { encoding: "utf8", timeout: 20_000 });
  if (ran.error || ran.status !== 0)
    throw new Error(`GitHub did not answer: ${ran.error?.message ?? String(ran.stderr).trim()}`);
  return ran.stdout.trim();
}

function readAll(route, filter, options) {
  const all = [];
  for (let page = 1; ; page++) {
    const rows = JSON.parse(askGitHub(`${route}per_page=100&page=${page}`, filter, options));
    all.push(...rows);
    if (rows.length < 100) return all;
  }
}

export function readRuns(sha, options) {
  const runs = readAll(
    `repos/${REPO}/actions/workflows/ci.yml/runs?head_sha=${sha}&`,
    "[.workflow_runs[] | {id, event, status}]",
    options,
  );
  return runs.map((run) => ({
    ...run,
    jobs: readAll(
      `repos/${REPO}/actions/runs/${run.id}/jobs?`,
      '[.jobs[] | {id, name, status, conclusion, failedSteps: [.steps[]? | select(.conclusion == "failure") | .name]}]',
      options,
    ),
  }));
}

export function sayReds(red, options) {
  return red.flatMap(({ id, name }) => {
    const said = JSON.parse(
      askGitHub(
        `repos/${REPO}/check-runs/${id}/annotations?per_page=50`,
        '[.[] | select(.annotation_level == "failure" and .title != "") | .title + ": " + .message]',
        options,
      ),
    );
    return said.map((text) => `  ${name}: ${text}`);
  });
}

function shaOf(word) {
  if (/^\d{1,6}$/.test(word)) return askGitHub(`repos/${REPO}/pulls/${word}`, ".head.sha");
  const ran = spawnSync("git", ["rev-parse", "--verify", `${word}^{commit}`], {
    cwd: REPO_ROOT,
    encoding: "utf8",
  });
  if (ran.status === 0) return ran.stdout.trim();
  if (/^[0-9a-f]{40}$/.test(word)) return word;
  throw new Error(`${word} is no pull request, no full SHA and no commit here`);
}

export function exitOf({ state }) {
  return state === "green" ? 0 : 1;
}

function main(word = "HEAD") {
  if (word === "--help" || word === "-h") {
    console.log(HELP);
    return 0;
  }
  try {
    const sha = shaOf(word);
    const found = judgeRuns(readRuns(sha));
    console.log(saySha(sha, found));
    for (const line of sayReds(found.red ?? [])) console.log(line);
    return exitOf(found);
  } catch (error) {
    console.error(`ci:state: ${error.message}`);
    return 2;
  }
}

if (isMain(import.meta.url)) process.exitCode = main(process.argv[2]);
