#!/usr/bin/env node
// quirk: tells whether GitHub's gate is green for exactly this commit. `npm run ci:state -- <pull request or full SHA>`, HEAD without one.
// quirk: exit 0: green. 1: red, running, or never started. 2: GitHub did not answer.

import { spawnSync } from "node:child_process";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";

const REPO = "bananahana720/scrapkeep";
const GATE = "CI gate";
const FINE = new Set(["success", "skipped", "neutral"]);

// quirk: one commit can have a gate of its pull request and one of its push. The later one may still find what the first did not.
export function judgeRuns(runs) {
  const gates = runs.filter((run) => run.name === GATE);
  const open = runs.filter((run) => run.status !== "completed").map((run) => run.name);
  const red = runs
    .filter((run) => run.status === "completed" && !FINE.has(run.conclusion))
    .map((run) => run.name);
  if (gates.some((run) => run.status === "completed" && run.conclusion !== "success") || red.length)
    return { state: "red", names: red };
  if (open.length) return { state: "running", names: open };
  if (!gates.length) return { state: "missing", names: [] };
  return { state: "green", names: [] };
}

export function saySha(sha, { state, names }) {
  const list = [...new Set(names)].slice(0, 6).join(", ");
  const words = {
    green: "the gate is green",
    red: `the gate is RED (${list})`,
    running: `GitHub is NOT DONE (${list})`,
    missing: "the gate never ran: a draft or a conflict with the trunk starts no game tests",
  };
  return `ci:state: ${sha.slice(0, 10)}: ${words[state]}`;
}

function askGitHub(route, filter, { spawn = spawnSync } = {}) {
  const ran = spawn("gh", ["api", route, "--jq", filter], { encoding: "utf8", timeout: 20_000 });
  if (ran.error || ran.status !== 0)
    throw new Error(`GitHub did not answer: ${ran.error?.message ?? String(ran.stderr).trim()}`);
  return ran.stdout.trim();
}

export function readRuns(sha, options) {
  const runs = [];
  for (let page = 1; ; page++) {
    const part = askGitHub(
      `repos/${REPO}/commits/${sha}/check-runs?per_page=100&page=${page}`,
      "[.check_runs[] | {name, status, conclusion, app: .app.slug}]",
      options,
    );
    const rows = JSON.parse(part);
    runs.push(...rows.filter((run) => run.app === "github-actions"));
    if (rows.length < 100) return runs;
  }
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

if (isMain(import.meta.url)) {
  try {
    const sha = shaOf(process.argv[2] ?? "HEAD");
    const found = judgeRuns(readRuns(sha));
    console.log(saySha(sha, found));
    process.exitCode = found.state === "green" ? 0 : 1;
  } catch (error) {
    console.error(`ci:state: ${error.message}`);
    process.exitCode = 2;
  }
}
