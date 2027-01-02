import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { goesFirst, PLACES_ALONE, PLACES_BESIDE_A_BATCH, placesFor } from "./line.mjs";

const SCRIPT = fileURLToPath(new URL("./line.mjs", import.meta.url));
const [A, B, C, BATCH] = ["a", "b", "c", "d"].map((letter) => letter.repeat(40));
const all = ({ games, ready, node, models }) => [...games, ready, ...node, models];

test("the single pull requests share their places, fewer while a batch plays, and a batch waits for nobody", () => {
  for (const [batchRuns, count] of [
    [false, PLACES_ALONE],
    [true, PLACES_BESIDE_A_BATCH],
  ]) {
    const taken = [7, 8, 9, 10, 11, 12, 13].flatMap((number) =>
      all(placesFor({ first: false, number, runId: "5", batchRuns })),
    );
    assert.equal(new Set(taken).size, count);
  }
  const batch = all(placesFor({ first: true, number: 7, runId: "5", batchRuns: true }));
  assert.equal(new Set(batch).size, 12);
  assert.ok(batch.every((place) => place.startsWith("run-5-")));
});

test("a batch, a marked pull request, one into main and every push go first", () => {
  const pull = {
    event: "pull_request",
    baseRef: "t3/trunk",
    headRef: "some-work",
    ours: true,
    marked: false,
  };
  assert.equal(goesFirst(pull), false);
  assert.equal(goesFirst({ ...pull, headRef: "my/claude/batch-1" }), false);
  assert.equal(goesFirst({ ...pull, headRef: "claude/batch-1", ours: false }), false);
  for (const more of [
    { headRef: "claude/batch-41" },
    { headRef: "claude/join-batch-3" },
    { marked: true },
    { baseRef: "main" },
    { event: "push" },
  ])
    assert.equal(goesFirst({ ...pull, ...more }), true);
});

function withGithub(answers, body) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "line-"));
  try {
    writeFileSync(
      path.join(dir, "gh"),
      `#!${process.execPath}
const [, , , url, , filter] = process.argv;
const found = JSON.parse(require("node:fs").readFileSync(__dirname + "/answers", "utf8"))[url.replace("repos/{owner}/{repo}/", "")];
if (found === undefined) { console.error("HTTP 404"); process.exit(1); }
if (String(found).startsWith("HTTP")) { console.error(found); process.exit(1); }
const input = JSON.stringify(found);
const ran = require("node:child_process").spawnSync("jq", ["-rc", filter], { input, encoding: "utf8" });
if (ran.status !== 0) { console.error(ran.stderr); process.exit(1); }
console.log(ran.stdout);
`,
    );
    writeFileSync(path.join(dir, "answers"), JSON.stringify(answers));
    chmodSync(path.join(dir, "gh"), 0o755);
    const run = (what, env) => {
      return spawnSync(process.execPath, [SCRIPT, what], {
        encoding: "utf8",
        env: {
          ...process.env,
          EVENT_NAME: "pull_request",
          BASE_REF: "t3/trunk",
          GITHUB_RUN_ID: "5",
          HEAD_REPO: "us/game",
          GITHUB_REPOSITORY: "us/game",
          ...env,
          PATH: `${dir}${path.delimiter}${process.env.PATH}`,
        },
      });
    };
    body(run);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const PULLS = "pulls?state=open&sort=created&direction=desc&per_page=100";
const runsOf = (status) => `actions/workflows/ci.yml/runs?status=${status}&per_page=100`;
const inside = (sha) => `compare/${sha}...${BATCH}?per_page=1`;
const US = { full_name: "us/game" };
const pull = (
  number,
  ref,
  sha,
  { draft = false, state = "open", body = "", repo = US, base = "t3/trunk" } = {},
) => ({
  number,
  draft,
  state,
  body,
  head: { ref, sha, repo },
  base: { ref: base, repo: US },
});
const TEXT = `Carries #12 at ${A}\nCarries #13 at ${B}`;
const batch = (more) => pull(1, "claude/batch-9", BATCH, { body: TEXT, ...more });
const one = (more) => pull(12, "one", A, { draft: true, ...more });
const batchRun = (repo) => ({
  head_branch: "claude/batch-9",
  event: "pull_request",
  head_repository: repo,
  repository: US,
});
const onGithub = (...pulls) => ({
  [PULLS]: pulls.filter(({ state }) => state === "open"),
  ...Object.fromEntries(pulls.map((each) => [`pulls/${each.number}`, each])),
  [inside(A)]: { status: "ahead" },
  [inside(BATCH)]: { status: "identical" },
  [inside(C)]: { status: "diverged" },
  ...Object.fromEntries(
    ["queued", "in_progress", "pending"].map((status) => [runsOf(status), { workflow_runs: [] }]),
  ),
  [runsOf("in_progress")]: { workflow_runs: [batchRun(US)] },
});
const GITHUB = onGithub(
  batch(),
  one(),
  pull(13, "two", C),
  pull(14, "three", C, { body: `Carries #14 at ${C}` }),
);

test("one that an open batch carries is told so, and newer work on its branch is not", () => {
  withGithub(GITHUB, (run) => {
    const carried = (number, more) => {
      const { stdout, stderr, status } = run("place", {
        PR_NUMBER: number,
        HEAD_REF: "x",
        ...more,
      });
      assert.equal(status, 0, stderr);
      return /^carried=(.*)$/m.exec(stdout)[1];
    };
    assert.equal(carried("12"), "1");
    assert.equal(carried("13"), "");
    assert.equal(carried("14"), "");
    assert.equal(carried("1", { HEAD_REF: "claude/batch-9" }), "");
    assert.match(run("place", { PR_NUMBER: "14", HEAD_REF: "x" }).stdout, /"ready":"single-4"/);
  });
  withGithub(onGithub(batch({ draft: true }), one()), (run) =>
    assert.match(run("place", { PR_NUMBER: "12", HEAD_REF: "x" }).stdout, /^carried=$/m),
  );
});

test("a batch takes over what is inside it as it stands now, and nothing else", () => {
  withGithub(GITHUB, (run) => {
    const named = (number) => run("inside", { PR_NUMBER: number }).stdout;
    assert.equal(named("1"), "carried=[12]\n");
    assert.equal(named("14"), "carried=[]\n");
  });
  withGithub(onGithub(batch({ draft: true }), one()), (run) =>
    assert.equal(run("inside", { PR_NUMBER: "1" }).stdout, "carried=[]\n"),
  );
  withGithub(onGithub(batch({ body: `Carries #12 at ${A}` }), one({ state: "closed" })), (run) =>
    assert.equal(run("inside", { PR_NUMBER: "1" }).stdout, "carried=[]\n"),
  );
  withGithub({ ...GITHUB, "pulls/12": undefined }, (run) =>
    assert.equal(run("inside", { PR_NUMBER: "1" }).status, 1),
  );
});

test("the batch takes the very place that a pull request's run stands in", () => {
  const read = (name) =>
    readFileSync(new URL(`../../.github/workflows/${name}.yml`, import.meta.url), "utf8");
  assert.match(read("ci"), /^name: CI$/m);
  assert.match(read("ci"), /^ {2}group: ci-\$\{\{ github\.workflow \}\}-.*format\('pr-\{0\}'/m);
  assert.match(read("batch-first"), /^ {6}group: ci-CI-pr-\$\{\{ matrix\.number \}\}$/m);
});

test("a copy of the repository cannot name its branch like a batch and silence our tests", () => {
  withGithub(onGithub(batch({ repo: { full_name: "them/game" } }), one()), (run) => {
    assert.match(run("place", { PR_NUMBER: "12", HEAD_REF: "x" }).stdout, /^carried=$/m);
    assert.equal(run("inside", { PR_NUMBER: "1" }).stdout, "carried=[]\n");
  });
});

test("a batch ends neither itself, nor a batch inside it, nor a pull request into main", () => {
  const body = `Carries #1 at ${BATCH}\nCarries #12 at ${A}`;
  for (const other of [one({ base: "main" }), pull(12, "claude/batch-8", A)])
    withGithub(onGithub(batch({ body }), other), (run) =>
      assert.equal(run("inside", { PR_NUMBER: "1" }).stdout, "carried=[]\n"),
    );
});

test("a hundred long texts of strangers do not fill up the answer", () => {
  const long = Array.from({ length: 98 }, (_, at) =>
    pull(100 + at, "x", C, { body: "a".repeat(65_000) }),
  );
  withGithub({ ...GITHUB, [PULLS]: [...long, batch()] }, (run) =>
    assert.match(run("place", { PR_NUMBER: "12", HEAD_REF: "x" }).stdout, /^carried=1$/m),
  );
});

test("a run of a copy does not take places away", () => {
  const ready = (repo) => {
    let said = "";
    const github = { ...GITHUB, [runsOf("in_progress")]: { workflow_runs: [batchRun(repo)] } };
    withGithub(github, (run) => {
      said = run("place", { PR_NUMBER: "14", HEAD_REF: "x" }).stdout;
    });
    return /"ready":"([^"]+)"/.exec(said)[1];
  };
  assert.equal(ready(US), `single-${22 % PLACES_BESIDE_A_BATCH}`);
  assert.equal(ready({ full_name: "them/game" }), `single-${22 % PLACES_ALONE}`);
});
