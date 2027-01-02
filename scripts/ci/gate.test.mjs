import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { REPO_ROOT } from "../lib/cli.mjs";
import { classifyAffected } from "./affected.mjs";
import { JOB_RULES, jobWanted, judgeGate } from "./gate.mjs";

const read = (file) => readFileSync(path.join(REPO_ROOT, file), "utf8");
const workflow = read(".github/workflows/ci.yml");
const JOBS = Object.keys(JOB_RULES);

function planted(from, to) {
  assert.ok(workflow.includes(from), `ci.yml holds ${from}`);
  return workflow.replace(from, () => to);
}

function readJobs(text) {
  const parts = text.slice(text.indexOf("\njobs:\n") + 6).split(/^ {2}([\w-]+):.*\n/m);
  const jobs = {};
  for (let i = 1; i < parts.length; i += 2) jobs[parts[i]] = parts[i + 1];
  return jobs;
}

const GATE_IF = "${{ !cancelled() || github.base_ref == 'main' }}";

const jobLines = (text) =>
  text
    .slice(text.indexOf("\njobs:\n") + 7)
    .split("\n")
    .filter((line) => /^ {2}[^\s#]/.test(line));

const triggers = (text) =>
  [...text.match(/^on:\n((?: {2}.*\n|\n)+)/m)[1].matchAll(/^ {2}([\w-]+):/gm)].map(
    ([, name]) => name,
  );

function jobKey(block, key) {
  const [, first, more] =
    block.match(new RegExp(`^ {4}${key}:(.*)\\n((?: {6}.*\\n|\\n)*)`, "m")) ?? [];
  if (first === undefined) return undefined;
  const value = /^\s*[>|]?-?\s*$/.test(first) ? more : first.replace(/\s#.*/, "");
  return value.replace(/\s+/g, " ").trim();
}

const needsOf = (block) => (jobKey(block, "needs") ?? "").match(/[\w-]{2,}/g) ?? [];

function wiringProblems(text) {
  const jobs = readJobs(text);
  const gate = jobs["ci-gate"];
  const needs = needsOf(gate);
  const problems = [];
  for (const [name, block] of Object.entries(jobs)) {
    if (name !== "ci-gate" && !needs.includes(name))
      problems.push(`${name} is not in ci-gate's needs`);
    if (!["changes", "ci-gate"].includes(name) && !JOB_RULES[name])
      problems.push(`${name} has no row in JOB_RULES`);
    if (/^ {4}continue-on-error:/m.test(block))
      problems.push(`${name} reports success when it fails`);
  }
  for (const name of JOBS) if (!jobs[name]) problems.push(`the row ${name} has no job`);
  if (jobKey(gate, "if") !== GATE_IF)
    problems.push("ci-gate has to judge every run that no newer push replaced");
  if (/^ {6,8}(?:- )?(?:if|continue-on-error):/m.test(gate))
    problems.push("a step of ci-gate can be passed over");
  for (const line of jobLines(text))
    if (!/^ {2}[\w-]+:$/.test(line)) problems.push(`cannot read the job line "${line.trim()}"`);
  for (const name of triggers(text))
    if (!Object.values(SITUATIONS).some(({ github }) => github.event_name === name))
      problems.push(`the gate was never tried on the event ${name}`);
  return problems;
}

// quirk: GitHub's own startsWith ignores case.
const functions = {
  startsWith: (text, start) =>
    String(text ?? "")
      .toLowerCase()
      .startsWith(start.toLowerCase()),
  toJSON: JSON.stringify,
  success: () => true,
  failure: () => false,
  cancelled: () => false,
  always: () => true,
  format: (text, ...values) => text.replace(/\{(\d)\}/g, (_, at) => values[at] ?? ""),
};

function evaluate(expression, { github, inputs = {}, needs }) {
  const context = { github, inputs, needs, ...functions };
  // quirk: on GitHub a field of nothing is empty, not an error.
  const source = expression
    .replace(/^\$\{\{(.*)\}\}$/, "$1")
    .replaceAll(".pull_request.", ".pull_request?.")
    .replace(/\bneeds\.([\w-]+-[\w-]+)/g, 'needs["$1"]');
  return new Function(...Object.keys(context), `return (${source});`)(...Object.values(context));
}

const event = (event_name, ref, more) => ({
  github: { event_name, ref, base_ref: "", head_ref: "", event: {}, ...more },
});
// quirk: what the event says about draft can be old, so here it always says the opposite of what GitHub answers.
const pull = (base, head, draft = false) => ({
  ...event("pull_request", "refs/pull/7/merge", {
    base_ref: base,
    head_ref: head,
    event: { pull_request: { base: { ref: base }, head: { ref: head }, draft: !draft } },
  }),
  draft,
});
const dispatch = (full_suite) => ({
  ...event("workflow_dispatch", "refs/heads/t3/trunk"),
  inputs: { full_suite },
});
const SITUATIONS = {
  "pull request into the trunk": pull("t3/trunk", "some-work"),
  "pull request into main": pull("main", "some-work"),
  "draft into the trunk": pull("t3/trunk", "some-work", true),
  "draft into main": pull("main", "some-work", true),
  "stage promotion": pull("main", "stage/x"),
  "stage promotion, capital letter": pull("main", "Stage/x"),
  "push to main": event("push", "refs/heads/main"),
  "push to the trunk": event("push", "refs/heads/t3/trunk"),
  "push to a stage": event("push", "refs/heads/stage/x"),
  "merge queue": event("merge_group", "refs/heads/gh-readonly-queue/main/pr-7"),
  "full dispatch": dispatch(true),
  "small dispatch": dispatch(false),
};
const CHANGES = {
  everything: classifyAffected([], { full: true }),
  docs: classifyAffected(["README.md"]),
  script: classifyAffected(["scripts/sketch-fast.mjs"]),
  game: classifyAffected(["sketches/core-loop/src/ui/badge.gd"]),
  model: classifyAffected(["sketches/core-loop/assets/models/park/bench.glb"]),
  workflow: classifyAffected([".github/workflows/ci.yml"]),
  unrelated: classifyAffected(["LICENSE"]),
};

const asOutputs = (result, { draft = false } = {}) =>
  Object.fromEntries(
    Object.entries({ ...result, draft }).map(([key, value]) => [key, String(value)]),
  );
const runOf = ({ github, inputs }) => ({
  event: github.event_name,
  ref: github.ref,
  baseRef: github.base_ref,
  headRef: github.head_ref,
  fullSuite: inputs?.full_suite === true,
});

const OWED = '["tests/long_test.gd"]';
const planEnd = (run, outputs) =>
  jobWanted("long-tests", run, outputs)
    ? { result: "success", outputs: { owed: OWED } }
    : { result: "skipped", outputs: {} };

function ifProblems(text) {
  const problems = [];
  const jobs = readJobs(text);
  for (const [where, situation] of Object.entries(SITUATIONS)) {
    for (const [what, result] of Object.entries(CHANGES)) {
      const outputs = asOutputs(result, situation);
      const context = {
        ...situation,
        needs: {
          changes: { result: "success", outputs },
          lint: { result: "success" },
          "long-tests": planEnd(runOf(situation), outputs),
        },
      };
      for (const name of JOBS) {
        const runs = Boolean(evaluate(jobKey(jobs[name], "if") ?? "true", context));
        const wanted = jobWanted(name, runOf(situation), outputs);
        if (runs !== wanted)
          problems.push(`${name}, ${where}, ${what}: if: says ${runs}, gate says ${wanted}`);
      }
    }
  }
  return problems;
}

function gateNeeds(results = {}, outputs = {}) {
  const all = { ...asOutputs(CHANGES.everything), ...outputs };
  const needs = { changes: { result: "success", outputs: all } };
  for (const name of JOBS) needs[name] = { result: results[name] ?? "success", outputs: {} };
  return needs;
}
const needsIn = (where, results) =>
  gateNeeds(results, { draft: String(SITUATIONS[where].draft ?? false) });
const judge = (needs, where = "pull request into the trunk") =>
  judgeGate({ needs, run: runOf(SITUATIONS[where]) });
const whereNeeded = (name) => (name === "godot-full" ? "merge queue" : undefined);

test("every job of ci.yml is wired into the gate, and a forgotten one is caught", () => {
  assert.deepEqual(wiringProblems(workflow), []);
  assert.deepEqual(
    wiringProblems(planted("\n  ci-gate:\n", "\n  new-job:\n    needs: changes\n\n  ci-gate:\n")),
    ["new-job is not in ci-gate's needs", "new-job has no row in JOB_RULES"],
  );
  assert.deepEqual(wiringProblems(planted("  lint:\n", "  lint:\n    continue-on-error: true\n")), [
    "lint reports success when it fails",
  ]);
  assert.deepEqual(wiringProblems(planted(`    if: ${GATE_IF}\n`, "    if: always()\n")), [
    "ci-gate has to judge every run that no newer push replaced",
  ]);
  const step = "      - name: Require every job this run needed\n";
  for (const line of ["if: github.event_name == 'push'", "continue-on-error: true"])
    assert.deepEqual(wiringProblems(planted(step, `${step}        ${line}\n`)), [
      "a step of ci-gate can be passed over",
    ]);
  assert.deepEqual(wiringProblems(planted("\n  ci-gate:\n", '\n  "new-job":\n\n  ci-gate:\n')), [
    'cannot read the job line ""new-job":"',
  ]);
  assert.deepEqual(wiringProblems(planted("  merge_group:\n", "  merge_group:\n  schedule:\n")), [
    "the gate was never tried on the event schedule",
  ]);
});

const brokenValues = (text) =>
  text.split("\n").filter((line) => /^\s*(?:- )?[\w-]+: (?!["'|>#]).*?(?<!\s#.*): /.test(line));

test("no bare value of the workflow holds a colon and a space, which would make GitHub refuse the whole file", () => {
  assert.deepEqual(brokenValues(workflow), []);
  assert.deepEqual(brokenValues("name: CI\nrun-name: ${{ 'Draft: ' }}\n"), [
    "run-name: ${{ 'Draft: ' }}",
  ]);
});

test("the if: of every job says the same as the gate, and a wrong one is caught", () => {
  assert.deepEqual(ifProblems(workflow), []);
  for (const [name, from, to] of [
    ["docs", "outputs.docs == 'true'", "outputs.docs == 'yes'"],
    ["godot-ready", "changes.outputs.ready ==", "changes.outputs.raedy =="],
    ["godot-ready", "github.ref == 'refs/heads/t3/trunk'", "github.ref == 'refs/heads/trunk'"],
    ["long-tests", "&& !(github.base_ref == 'main'", "&& (github.base_ref == 'main'"],
    ["long-tests", "&& !(needs.changes.outputs.draft == 'true'", "&& !(false"],
    ["long-tests", "draft == 'true' && github.base_ref != 'main')", "draft == 'true')"],
    ["godot-affected", "(github.event_name == 'push'\n", "(github.event_name == 'x'\n"],
  ]) {
    const problems = ifProblems(planted(from, to));
    assert.ok(problems.length > 0, `${to} is caught`);
    for (const line of problems) assert.ok(line.startsWith(`${name}, `), line);
  }
});

test("the affected Godot tests wait for a green lint on a pull request, and the gate stays red without them", () => {
  const condition = (where, lint, changes = "success", plan = "success") =>
    Boolean(
      evaluate(jobKey(readJobs(workflow)["godot-affected"], "if"), {
        ...SITUATIONS[where],
        needs: {
          changes: { result: changes, outputs: asOutputs(CHANGES.everything) },
          lint: { result: lint },
          "long-tests": { result: where.startsWith("push") ? "skipped" : plan },
        },
      }),
    );
  for (const name of ["godot-affected", "godot-owed"])
    for (const first of JOB_RULES[name].after)
      assert.ok(needsOf(readJobs(workflow)[name]).includes(first), `${name} needs ${first}`);
  assert.equal(condition("pull request into the trunk", "success", "success", "failure"), false);
  for (const lint of ["failure", "cancelled", "skipped"]) {
    assert.equal(condition("pull request into the trunk", lint), false);
    assert.equal(condition("push to the trunk", lint), true);
    const { problems, notes } = judge(gateNeeds({ lint, "godot-affected": "skipped" }));
    assert.equal(problems.length, 1);
    assert.match(problems[0], /^lint /);
    assert.deepEqual(notes, ["godot-affected did not start: lint has to be green first"]);
  }
  assert.equal(condition("pull request into the trunk", "success"), true);
  for (const where of ["pull request into the trunk", "push to the trunk"])
    assert.equal(condition(where, "success", "failure"), false, where);
  const push = judge(
    gateNeeds({ lint: "failure", "godot-affected": "skipped" }),
    "push to the trunk",
  );
  assert.match(push.problems.join("\n"), /godot-affected was skipped, but this push needed it/);
});

test("a draft runs the quick checks only, says so in the gate's name, and marking it ready runs the rest", () => {
  const outputsOf = (where) => asOutputs(CHANGES.everything, SITUATIONS[where]);
  const jobsOf = (where) =>
    JOBS.filter((name) => jobWanted(name, runOf(SITUATIONS[where]), outputsOf(where)));
  const ready = jobsOf("pull request into the trunk");
  assert.deepEqual(
    jobsOf("draft into the trunk"),
    ready.filter((name) => !["long-tests", "godot-affected", "godot-owed"].includes(name)),
  );
  assert.ok(ready.includes("godot-affected"));
  assert.deepEqual(jobsOf("draft into main"), jobsOf("pull request into main"));
  assert.match(workflow, /^ {4}types: \[opened, synchronize, reopened, ready_for_review\]$/m);

  const name = jobKey(readJobs(workflow)["ci-gate"], "name");
  for (const [where, situation] of Object.entries(SITUATIONS))
    assert.equal(
      evaluate(name, { ...situation, needs: { changes: { outputs: outputsOf(where) } } }) !==
        "CI gate",
      where === "draft into the trunk",
      where,
    );
});

test("one that a batch carries never shows the name of a gate that played the tests", () => {
  const name = jobKey(readJobs(workflow)["ci-gate"], "name");
  for (const draft of ["true", "false"])
    assert.equal(
      evaluate(name, {
        ...SITUATIONS["pull request into the trunk"],
        needs: { changes: { outputs: { carried: "41", draft } } },
      }),
      "CI gate for a part of batch 41 (the batch plays its tests)",
    );
});

test("one that a batch carries chooses the lint alone", () => {
  const [, step] = /\n {6}- name: Classify diff\n([\s\S]*?)\n\n/.exec(readJobs(workflow).changes);
  assert.match(step, /^ {10}CARRIED: \$\{\{ steps\.line\.outputs\.carried \}\}$/m);
  const folder = mkdtempSync(path.join(tmpdir(), "gate-carried-"));
  const out = path.join(folder, "out");
  try {
    const { status, stderr } = spawnSync("bash", ["-c", step.slice(step.indexOf("run: |\n") + 7)], {
      encoding: "utf8",
      env: {
        ...process.env,
        CARRIED: "41",
        EVENT_NAME: "pull_request",
        GITHUB_OUTPUT: out,
        GITHUB_STEP_SUMMARY: path.join(folder, "summary"),
      },
    });
    assert.equal(status, 0, stderr);
    const outputs = Object.fromEntries(
      readFileSync(out, "utf8")
        .trim()
        .split("\n")
        .map((line) => line.split("=")),
    );
    const where = "pull request into the trunk";
    const wanted = (name) =>
      jobWanted(name, runOf(SITUATIONS[where]), { ...outputs, draft: "false" });
    assert.deepEqual(JOBS.filter(wanted), ["lint"]);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});

test("every job that holds a machine for long waits for a place in the line, and no place forgets who waits", () => {
  const places = {
    "model-check": ".models",
    "node-tests": ".node[strategy.job-index]",
    "godot-ready": ".ready",
    "godot-affected": ".games[strategy.job-index]",
    "godot-owed": ".long[strategy.job-index]",
  };
  const jobs = readJobs(workflow);
  for (const [name, place] of Object.entries(places)) {
    const line = jobKey(jobs[name], "concurrency") ?? "";
    assert.ok(line.startsWith(`group: \${{ fromJson(needs.changes.outputs.places)${place}`), name);
    // quirk: without it a third run in one place ends the one that waits, and that one's gate goes red.
    assert.ok(line.endsWith(" queue: max"), name);
  }
  for (const name of ["carried", "places"])
    assert.match(
      jobs.changes,
      new RegExp(`^ {6}${name}: \\$\\{\\{ steps\\.line\\.outputs\\.${name} \\}\\}$`, "m"),
    );
});

test("a machine that reads the week's repository files also reads the newer ones, and only a push writes them", () => {
  const readers = Object.entries(readJobs(workflow)).filter(([, block]) =>
    block.includes("-git-files-v2-"),
  );
  assert.equal(readers.length, 4);
  for (const [name, block] of readers) {
    assert.match(block, /restore-keys: \$\{\{ runner\.os \}\}-git-files-new-v1-/, name);
    assert.match(
      block,
      /GIT_ALTERNATE_OBJECT_DIRECTORIES: (\S+ \S+ \}\}\/git-files):\1-new\n/,
      name,
    );
    assert.match(
      block,
      /"\$FILES_DIR" "\$FILES_DIR-new" >> \.git\/objects\/info\/alternates/,
      name,
    );
  }
  const { "godot-affected": affected } = readJobs(workflow);
  const collect = affected.split(/\n {6}- /).find((step) => step.includes("id: newer"));
  assert.match(collect, /\n {8}if: github\.event_name == 'push' && /);
});

test("whether it is a draft is asked of GitHub when the run starts, and no answer is red", () => {
  const step = readJobs(workflow)
    .changes.split(/\n {6}- /)
    .find((text) => text.includes("id: draft"));
  assert.match(
    readJobs(workflow).changes,
    /^ {6}draft: \$\{\{ steps\.draft\.outputs\.draft \}\}$/m,
  );
  assert.doesNotMatch(workflow, /pull_request\.draft/);
  const script = step
    .slice(step.indexOf("run: |\n") + 7)
    .replace(/\$\{\{ github\.repository \}\}/, "me/it");
  const folder = mkdtempSync(path.join(tmpdir(), "gate-draft-"));
  const ask = (number, answer) => {
    const out = path.join(folder, "out");
    writeFileSync(out, "");
    writeFileSync(
      path.join(folder, "gh"),
      `#!/bin/sh\n[ "$2" = repos/me/it/pulls/7 ] && ${answer}\n`,
      {
        mode: 0o755,
      },
    );
    const { status } = spawnSync("bash", ["-c", script], {
      env: {
        ...process.env,
        PATH: `${folder}:${process.env.PATH}`,
        PR_NUMBER: number,
        GITHUB_OUTPUT: out,
      },
    });
    return [status, readFileSync(out, "utf8")];
  };
  try {
    assert.deepEqual(ask("7", "echo true"), [0, "draft=true\n"]);
    assert.deepEqual(ask("7", "echo false"), [0, "draft=false\n"]);
    assert.deepEqual(ask("", "echo true"), [0, "draft=false\n"]);
    for (const answer of ["exit 1", "echo null", "echo"])
      assert.deepEqual(ask("7", answer), [1, ""]);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});

test("a closed pull request ends its own CI run, but one joined when ready keeps it", () => {
  const letGo = read(".github/workflows/let-go.yml");
  const groupOf = (text, github) =>
    text
      .match(/^ {2}group: (.*)$/m)[1]
      .replace(/\$\{\{(.*?)\}\}/g, (_, expression) => evaluate(expression, { github }));
  const workflowName = workflow.match(/^name: (.*)$/m)[1];
  for (const [number, merged, draft, ends] of [
    [7, false, true, true],
    [8, false, false, true],
    [9, true, true, true],
    [10, true, false, false],
  ]) {
    const { github } = pull("t3/trunk", "some-work");
    Object.assign(github, { workflow: workflowName, run_id: 99 });
    github.event = { pull_request: { number, merged, draft } };
    assert.equal(groupOf(workflow, github), `ci-CI-pr-${number}`);
    assert.equal(groupOf(letGo, github), ends ? `ci-CI-pr-${number}` : "let-go-99");
  }
  assert.deepEqual(brokenValues(letGo), []);
  const settings = letGo.replace(/^ *#.*\n/gm, "").replace(/^ {2}group: .*\n/m, "");
  assert.equal(
    settings.slice(settings.indexOf("\non:")),
    `
on:
  pull_request:
    types: [closed]

concurrency:
  cancel-in-progress: true

permissions: {}

jobs:
  let-go:
    name: Nothing to run
    if: false
    runs-on: ubuntu-latest
    steps:
      - run: 'true'
`,
  );
});

test("every output the gate asks for is the one of the same name in changes", () => {
  const { changes } = readJobs(workflow);
  for (const { asks } of Object.values(JOB_RULES)) {
    if (asks)
      assert.ok(changes.includes(`\n      ${asks}: \${{ steps.select.outputs.${asks} }}\n`));
  }
});

test("the gate is green when a job was skipped for a good reason", () => {
  for (const name of JOBS.filter((job) => JOB_RULES[job].asks)) {
    const needs = gateNeeds({ [name]: "skipped" }, { [JOB_RULES[name].asks]: "false" });
    assert.deepEqual(judge(needs), {
      problems: [],
      notes: [`${name} did not run: not needed here`],
    });
  }
  const goodSkips = {
    "godot-ready": [
      "push to main",
      "push to a stage",
      "merge queue",
      "full dispatch",
      "small dispatch",
    ],
    "godot-affected": [
      "draft into the trunk",
      "stage promotion",
      "merge queue",
      "full dispatch",
      "small dispatch",
    ],
    "godot-full": [
      "pull request into the trunk",
      "pull request into main",
      "stage promotion",
      "push to main",
      "push to the trunk",
      "push to a stage",
      "small dispatch",
    ],
  };
  for (const [name, places] of Object.entries(goodSkips)) {
    for (const where of places)
      assert.deepEqual(judge(needsIn(where, { [name]: "skipped" }), where).problems, [], where);
  }
});

function assertOneLine({ problems }, name, says) {
  assert.equal(problems.length, 1, `${name}: ${JSON.stringify(problems)}`);
  assert.ok(problems[0].startsWith(`${name} `), problems[0]);
  assert.match(problems[0], says);
  assert.doesNotMatch(problems[0], /\n/);
}

test("the gate is red, in one line that names the job, for everything else", () => {
  for (const name of JOBS) {
    const where = whereNeeded(name);
    assertOneLine(judge(gateNeeds({ [name]: "skipped" }), where), name, /was skipped, but/);
    for (const result of ["failure", "cancelled"])
      assertOneLine(judge(gateNeeds({ [name]: result }), where), name, new RegExp(result));

    const without = gateNeeds();
    delete without[name];
    assertOneLine(judge(without, where), name, /not in the gate's needs/);

    const { asks } = JOB_RULES[name];
    if (!asks) continue;
    for (const answer of ["", undefined])
      assertOneLine(judge(gateNeeds({ [name]: "skipped" }, { [asks]: answer })), name, /no answer/);
  }
  assertOneLine(judge({ ...gateNeeds(), changes: { result: "failure" } }), "changes", /failure/);
  assertOneLine(judge({}), "changes", /no result/);
  assertOneLine(
    judge({ ...gateNeeds(), "new-job": { result: "success" } }),
    "new-job",
    /no row in JOB_RULES/,
  );
});

const gateBlock = readJobs(workflow)["ci-gate"];
const gateStep = gateBlock.slice(gateBlock.indexOf("- name: Require every job"));
const stepEnv = [...gateStep.matchAll(/^ {10}([A-Z_]+): (.*)$/gm)].map((found) => found.slice(1));

function runGate(where, skipped) {
  const context = { ...SITUATIONS[where], needs: needsIn(where, { [skipped]: "skipped" }) };
  const env = { ...process.env };
  for (const [name, expression] of stepEnv) env[name] = String(evaluate(expression, context) ?? "");
  return spawnSync(process.execPath, ["scripts/ci/gate.mjs"], {
    cwd: REPO_ROOT,
    encoding: "utf8",
    env,
  });
}

test("the command of the gate step, with the env of the step, ends 0 or 1", () => {
  assert.match(gateStep, /^ {8}run: node scripts\/ci\/gate\.mjs$/m);
  const green = runGate("stage promotion", "godot-affected");
  assert.equal(green.status, 0, green.stderr);
  const draft = runGate("draft into the trunk", "godot-affected");
  assert.equal(draft.status, 0, draft.stderr);
  for (const [where, skipped] of [
    ["push to the trunk", "godot-ready"],
    ["full dispatch", "godot-full"],
    ["pull request into the trunk", "godot-affected"],
    ["draft into main", "godot-affected"],
  ]) {
    const red = runGate(where, skipped);
    assert.equal(red.status, 1, red.stdout);
    assert.match(red.stderr, new RegExp(`^CI gate: ${skipped} was skipped.*\\n$`));
  }
});

test("the gate step sets the env the script reads and checks out what it imports", () => {
  const [, names] = read("scripts/ci/gate.mjs").match(/const \{([^}]+)\} = process\.env/);
  assert.deepEqual(stepEnv.map(([name]) => name).sort(), names.match(/\w+/g).sort());

  const files = new Set(["scripts/ci/gate.mjs"]);
  for (const file of files) {
    for (const [, target] of read(file).matchAll(/(?:from|import)\s*\(?\s*["'](\.[^"']+)["']/g))
      files.add(path.posix.join(path.posix.dirname(file), target));
  }
  const [, listed] = gateBlock.match(/sparse-checkout: \|\n((?: {12}.*\n)+)/);
  assert.deepEqual(listed.trim().split(/\s+/).sort(), [...files].sort());
});

// quirk: runs the step's own script with a node that only ends with the given code.
function exitOfStep(step, code) {
  const folder = mkdtempSync(path.join(tmpdir(), "gate-owed-"));
  try {
    writeFileSync(path.join(folder, "node"), `#!/bin/sh\nexit ${code}\n`, { mode: 0o755 });
    const script = step.slice(step.indexOf("run: |\n") + 7);
    return spawnSync("bash", ["--noprofile", "--norc", "-eo", "pipefail", "-c", script], {
      env: {
        ...process.env,
        PATH: `${folder}:${process.env.PATH}`,
        RUNNER_TEMP: folder,
        GITHUB_STEP_SUMMARY: path.join(folder, "summary"),
        PR_BASE_SHA: "HEAD^1",
        OWED_TEST: "tests/long_test.gd",
      },
    }).status;
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
}

function owedProblems(text) {
  const steps = readJobs(text)["godot-affected"].split(/^ {6}- /m);
  const at = steps.findIndex((step) => / --owe "/.test(step));
  if (at < 0) return ["no step writes the list of owed full runs"];
  const file = / --owe ("[^"]+")/.exec(steps[at])[1];
  const later = steps.slice(at + 1).find((step) => step.includes(`--full ${file} `));
  if (!later) return ["no later step plays the list of owed full runs"];
  const problems = [];
  if (/^ {8}continue-on-error:/m.test(later)) problems.push("the full runs may fail unseen");
  const ifOf = (step) => /^ {8}if: (.*)$/m.exec(step)?.[1] ?? "true";
  for (const [where, situation] of Object.entries(SITUATIONS)) {
    if (situation.github.event_name !== "pull_request") continue;
    const context = { ...situation, needs: {} };
    if (evaluate(ifOf(steps[at]), context) && !evaluate(ifOf(later), context))
      problems.push(`the full runs are skipped on a ${where}`);
  }
  if ([1, 124].some((code) => exitOfStep(later, code) !== code))
    problems.push("the full runs' exit code is lost");
  return problems;
}

test("the tests a pull request owes a full run are played by a later step that can turn it red", () => {
  assert.deepEqual(owedProblems(workflow), []);
  const name = "      - name: Play stopped tests to their end\n";
  const from = workflow.indexOf(name);
  const step = workflow.slice(from, workflow.indexOf("      - name: Prove the", from));
  const unplayed = ["no later step plays the list of owed full runs"];
  assert.deepEqual(owedProblems(planted(step, "")), unplayed);
  assert.deepEqual(
    owedProblems(planted('--full "$RUNNER_TEMP/owed-', '--full "$RUNNER_TEMP/other-')),
    unplayed,
  );
  assert.deepEqual(owedProblems(planted(name, `${name}        continue-on-error: true\n`)), [
    "the full runs may fail unseen",
  ]);
  const skipped = step.replace(/if: .*/, "if: github.event_name == 'push'");
  assert.ok(owedProblems(planted(step, skipped)).length > 0);
  assert.deepEqual(owedProblems(planted('exit "$code"', "exit 0")), [
    "the full runs' exit code is lost",
  ]);
});

function aloneProblems(text) {
  const { "long-tests": plan, "godot-affected": share, "godot-owed": owed } = readJobs(text);
  const problems = [];
  if (!plan.includes("\n      owed: ${{ steps.plan.outputs.owed }}\n"))
    problems.push("the list of long tests never leaves the job");
  const step = plan.split(/^ {6}- /m).find((one) => one.includes("\n        id: plan\n"));
  if (!step?.includes("printf 'owed=%s\\n")) problems.push("no step writes the list");
  for (const [name, flag] of [
    ["BUDGET", "--budget"],
    ["WIDTH", "--width"],
    ["OWED", "!="],
  ])
    if (!share.includes(` ${flag} "$PLAN_${name}"`))
      problems.push(`the shares plan without the ${name.toLowerCase()} of the list`);
  if (!owed.includes("test: ${{ fromJson(needs.long-tests.outputs.owed "))
    problems.push("the machines do not follow the list");
  const play = owed.split(/^ {6}- /m).at(-1);
  if (!play.includes("OWED_TEST: ${{ matrix.test }}") || !play.includes(" --full "))
    problems.push("the test is not played in full");
  if (/^ {8}(?:if|continue-on-error):/m.test(play)) problems.push("the test may be passed over");
  if ([1, 124].some((code) => exitOfStep(play, code) !== code))
    problems.push("the exit code is lost");
  return problems;
}

test("every long test a pull request owes gets a machine of its own that can turn it red", () => {
  assert.deepEqual(aloneProblems(workflow), []);
  const name = "      - name: Play this test to its end\n";
  for (const [from, to, says] of [
    ["      owed: ${{ steps.plan.outputs.owed }}\n", "", "the list of long tests never leaves"],
    [
      "        test: ${{ fromJson(needs.long-tests",
      "        test: ${{ fromJson(needs.x",
      "the mach",
    ],
    ['--width "$PLAN_WIDTH"', '--width "$(nproc)"', "the shares plan without the width"],
    ['!= "$PLAN_OWED"', '!= "$owed"', "the shares plan without the owed"],
    [name, `${name}        continue-on-error: true\n`, "the test may be passed over"],
  ])
    assert.ok(aloneProblems(planted(from, to))[0].startsWith(says), says);
  const at = workflow.indexOf(name);
  const open = workflow.slice(0, at) + workflow.slice(at).replace('exit "$code"', "exit 0");
  assert.deepEqual(aloneProblems(open), ["the exit code is lost"]);
});

test("only an empty list lets the gate pass without the long tests", () => {
  const skipped = (owed) => {
    const needs = gateNeeds({ "godot-owed": "skipped" });
    needs["long-tests"].outputs = owed === undefined ? {} : { owed };
    return judge(needs).problems.length;
  };
  assert.equal(skipped("[]"), 0);
  for (const owed of [undefined, "", "undefined", OWED]) assert.equal(skipped(owed), 1, owed);
});
