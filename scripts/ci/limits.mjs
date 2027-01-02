#!/usr/bin/env node
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "../lib/cli.mjs";
import { gitExec, gitOptional } from "../lib/git.mjs";

const HELP = `node scripts/ci/limits.mjs --base <ref>

Red when a change gives a check more time, or lets a test wait for the clock.
A higher limit is Andrew's to give: the row in scripts/ci/limits-raised.tsv names the message with their yes.`;

export const WORKFLOWS = ["ci", "let-go", "batch-first", "nothing", "test-engine"].map(
  (name) => `.github/workflows/${name}.yml`,
);
const RAISED = "scripts/ci/limits-raised.tsv";
const CONSTANTS = {
  "scripts/sketch-fast.mjs": ["NEW_TEST_MAX_MS", "PULL_LONG_MS", "PULL_LIMIT_MS"],
  "scripts/sketch-smoke.mjs": [
    "TIMEOUT_MS",
    "MAX_TIMEOUT_MS",
    "MAX_BOT_TIMEOUT_MS",
    "BOT_TIMEOUT_MS",
  ],
  "scripts/ci/check-budget.mjs": ["REMEASURE_MAX_S"],
};
const GAME_TESTS = "sketches/core-loop/tests/";
const HEADER_RE = /^[-+]#\s*smoke:.*\btimeout=(\d+)s/;

// quirk: GitHub refuses a limit on a job that calls a workflow. The jobs of the called file have theirs, so it has to be read too.
const callsReadWorkflow = (text) => WORKFLOWS.includes(/^ {4}uses: \.\/(\S+)$/m.exec(text)?.[1]);

// quirk: a job without its own limit gets GitHub's 6 hours.
export const jobsWithoutLimit = (yaml) =>
  jobBlocks(yaml)
    .filter(
      ({ text }) =>
        !/^ {4}timeout-minutes: \d+$/m.test(text) &&
        !/^ {4}if: false$/m.test(text) &&
        !callsReadWorkflow(text),
    )
    .map(({ name }) => name);

function jobBlocks(yaml) {
  const at = yaml.search(/^jobs:$/m);
  if (at < 0) return [];
  return yaml
    .slice(at)
    .split(/^(?= {2}[\w-]+:$)/m)
    .slice(1)
    .map((text) => ({ name: /^ {2}([\w-]+):/.exec(text)[1], text }));
}

export function workflowLimits(yaml) {
  const limits = {};
  for (const { name, text } of jobBlocks(yaml)) {
    const minutes = /^ {4}timeout-minutes: (\d+)$/m.exec(text)?.[1];
    if (minutes) limits[`job ${name} (minutes)`] = Number(minutes);
    for (const [, quoted, plain, seconds] of text.matchAll(
      /--label (?:"([^"]+)"|(\S+)) --budget (\d+)/g,
    ))
      limits[`check ${(quoted ?? plain).replace(/\$\{\{.*/, "")} (seconds)`] = Number(seconds);
    const picked = /^ +budget=\$\(\((\d+) \*/m.exec(text)?.[1];
    if (picked) limits[`game tests a machine picks in ${name} (seconds)`] = Number(picked);
    const batch = /\bbudget=(\d+); fi$/m.exec(text)?.[1];
    if (batch) limits[`game tests of a batch in ${name} (seconds)`] = Number(batch);
  }
  return limits;
}

export function constantLimits(source, names) {
  const limits = {};
  for (const name of names) {
    const value = new RegExp(`^(?:export )?const ${name} = ([\\d_]+);`, "m").exec(source)?.[1];
    if (value) limits[name] = Number(value.replaceAll("_", ""));
  }
  return limits;
}

// quirk: a game test without a limit of its own has the default, so its first own limit can be a raise too.
export function headerLimits(diff, { plain = 180, bots = 1200 } = {}) {
  const before = {};
  const after = {};
  let name = "";
  let isNew = false;
  for (const line of diff.split("\n")) {
    if (line.startsWith("--- ")) isNew = line === "--- /dev/null";
    else if (line.startsWith("+++ ")) name = `${path.posix.basename(line.slice(4))} (seconds)`;
    const seconds = HEADER_RE.exec(line)?.[1];
    if (!seconds) continue;
    if (line[0] === "-") before[name] = Number(seconds);
    else {
      after[name] = Number(seconds);
      if (!isNew) before[name] ??= /\bbots\b/.test(line) ? bots : plain;
    }
  }
  return { before, after };
}

export function raised(before, after, allowed = []) {
  return Object.entries(after)
    .filter(([name, now]) => before[name] !== undefined && now > before[name])
    .filter(([name, now]) => !allowed.some((row) => row.name === name && row.to >= now))
    .map(([name, now]) => `${name}: ${before[name]} -> ${now}`);
}

export function gone(before, after, allowed = []) {
  return Object.keys(before)
    .filter((name) => after[name] === undefined && !allowed.some((row) => row.name === name))
    .map(
      (name) => `${name}: was ${before[name]}, and is no plain number any more or has another name`,
    );
}

export function readRaised(text) {
  return text
    .split("\n")
    .slice(1)
    .filter(Boolean)
    .map((line) => {
      const [name, to, yes] = line.split("\t");
      if (!name || !Number.isFinite(Number(to)) || !/^https:\/\//.test(yes ?? ""))
        throw new Error(`${RAISED}: "${line}" needs name, new limit and the link to Andrew's yes`);
      return { name, to: Number(to) };
    });
}

const WAITS =
  /\bOS\.delay_[mu]sec\(|\bcreate_timer\(|\bawait (?:sleep|delay|setTimeout)\(|\bAtomics\.wait\(|\bawait new Promise\(.*\bsetTimeout\(|^\+\s*setTimeout\((?:resolve|done|res|r),/;

export function addedWaits(diff) {
  const lines = diff.split("\n");
  // quirk: a line that only moved or got another indent is no new wait.
  const old = new Set(lines.filter((line) => line[0] === "-").map((line) => line.slice(1).trim()));
  const found = [];
  let file = "";
  for (const line of lines) {
    if (line.startsWith("+++ ")) file = line.slice(6);
    else if (
      line.startsWith("+") &&
      WAITS.test(line) &&
      !old.has(line.slice(1).trim()) &&
      !/(?:#|\/\/ quirk:) waits: \S/.test(line)
    )
      found.push(`${file}: ${line.slice(1).trim()}`);
  }
  return found;
}

export function check(base, { cwd = REPO_ROOT } = {}) {
  const old = (file) => gitOptional(["show", `${base}:${file}`], { cwd, trim: false }) ?? "";
  const now = (file) =>
    existsSync(path.join(cwd, file)) ? readFileSync(path.join(cwd, file), "utf8") : "";
  const allowed = readRaised(now(RAISED));
  const diff = (...files) =>
    gitExec(
      ["diff", "-U0", "--no-ext-diff", "--src-prefix=a/", "--dst-prefix=b/", base, "--", ...files],
      {
        cwd,
        trim: false,
      },
    );
  const more = [];
  const lost = [];
  const compare = (before, after) => {
    more.push(...raised(before, after, allowed));
    lost.push(...gone(before, after, allowed));
  };
  for (const file of WORKFLOWS) compare(workflowLimits(old(file)), workflowLimits(now(file)));
  for (const [file, names] of Object.entries(CONSTANTS))
    compare(constantLimits(old(file), names), constantLimits(now(file), names));
  const headers = headerLimits(diff(`${GAME_TESTS}*.gd`));
  more.push(...raised(headers.before, headers.after, allowed));
  return [
    ...more.map((line) => `more time than before: ${line}. Make it faster, or ask Andrew`),
    ...lost.map((line) => `a limit is gone: ${line}. Keep it, or give it a row in ${RAISED}`),
    ...WORKFLOWS.flatMap((file) =>
      jobsWithoutLimit(now(file)).map((job) => `${file}: job ${job} has no timeout-minutes`),
    ),
    ...addedWaits(diff("*.test.mjs", "*.test.js", `${GAME_TESTS}*.gd`)).map(
      (line) =>
        `waits for the clock: ${line}. Wait for the event, or say why at the end of the line: # waits: <why>, in JavaScript // quirk: waits: <why>`,
    ),
  ];
}

if (isMain(import.meta.url)) {
  const { values } = parseCliArgs(process.argv.slice(2), { flags: ["help"], values: ["base"] });
  if (values.help) console.log(HELP);
  else {
    const problems = check(values.base ?? "origin/t3/trunk");
    for (const line of problems) console.error(`limits: ${line}`);
    if (problems.length) process.exitCode = 1;
    else console.log("limits: no check got more time, no test got a new fixed wait");
  }
}
