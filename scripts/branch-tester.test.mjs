import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  realpathSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { CONTEXT, pickPull, sandboxProfile, testCommand, verdictOf } from "./branch-tester.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";

const repo = "owner/game";
const now = Date.parse("2026-01-02T00:00:00Z");
const sha = (digit) => String(digit).repeat(40);
const pull = (number, change = {}) => ({
  number,
  state: "open",
  draft: false,
  updated_at: "2026-01-01T12:00:00Z",
  head: { sha: sha(number), repo: { full_name: repo } },
  base: { ref: "t3/trunk", repo: { full_name: repo } },
  ...change,
});

test("a fork's pull request is never picked, nor one whose fork is gone", () => {
  const fork = pull(1, { head: { sha: sha(1), repo: { full_name: "stranger/game" } } });
  const gone = pull(2, { head: { sha: sha(2), repo: null } });
  assert.equal(pickPull([fork, gone], { repo, now }), null);
  assert.equal(pickPull([fork, gone, pull(3)], { repo, now }).number, 3);
});

test("only an open pull request into the trunk with a full commit is picked", () => {
  const rows = [
    pull(1, { state: "closed" }),
    pull(2, { base: { ref: "main", repo: { full_name: repo } } }),
    pull(3, { head: { sha: "--upload-pack=x", repo: { full_name: repo } } }),
    pull(4, { number: "4:refs/heads/x" }),
    pull(5, { updated_at: "2025-12-01T00:00:00Z" }),
  ];
  for (const row of rows) assert.equal(pickPull([row], { repo, now }), null);
});

test("finished before draft, then the newest; judged and put-off ones wait", () => {
  const rows = [
    pull(1, { draft: true, updated_at: "2026-01-01T23:00:00Z" }),
    pull(2),
    pull(3, { updated_at: "2026-01-01T13:00:00Z" }),
  ];
  assert.equal(pickPull(rows, { repo, now }).number, 3);
  assert.equal(pickPull(rows, { repo, now, done: { [sha(3)]: 2 } }).number, 2);
  const putOff = { 2: now + 1, 3: now + 1 };
  assert.equal(pickPull(rows, { repo, now, putOff }).number, 1);
});

const receipt = (stages, change = {}) => ({
  head: sha(9),
  ok: stages.every((row) => row.ok),
  wall_ms: 121_000,
  results: [{}, {}],
  stages,
  ...change,
});
const judge = (value) => verdictOf(value, { sha: sha(9) });

test("only a verdict on this very commit is posted", () => {
  assert.equal(judge(receipt([{ name: "tests", ok: true }])).state, "success");
  assert.equal(judge(null), null);
  assert.equal(judge(receipt([{ name: "tests", ok: true }], { head: sha(8) })), null);
  assert.equal(judge(receipt([{ name: "tests", ok: true }], { results: [] })), null);
  assert.equal(judge(receipt([{ name: "tests", ok: false, no_verdict: true }])), null);
  assert.equal(judge(receipt([{ name: "tests", ok: true }], { ok: false })), null);
});

test("a red names the test, and the published text stays short and plain", () => {
  const red = judge(receipt([{ name: "tests", ok: false, pr_red: "tests/a_test.gd" }]));
  assert.equal(red.state, "failure");
  assert.match(red.description, /tests: tests\/a_test\.gd/);
  const odd = judge(receipt([{ name: `<b>@all\n${"x".repeat(400)}`, ok: false }])).description;
  assert.ok(odd.length < 140 && !/[<>@\n]/.test(odd), odd);
});

test("the branch's code gets no login, token or home of this account", () => {
  const command = testCommand({
    dir: "/w",
    profile: "/w/sandbox.sb",
    node: "/n",
    godot: "/g",
    slots: 8,
    pathText: "/bin",
  });
  assert.deepEqual(command.slice(0, 5), [
    "/usr/bin/sandbox-exec",
    "-f",
    "/w/sandbox.sb",
    "/usr/bin/env",
    "-i",
  ]);
  assert.ok(command.includes("HOME=/w/home"));
  assert.ok(!command.some((word) => /TOKEN|SSH_AUTH/.test(word)));
});

function inWorkshop(work) {
  const dir = realpathSync(mkdtempSync(path.join(os.tmpdir(), "branch-tester-")));
  try {
    for (const name of ["bin", "origin", "work/scripts"])
      mkdirSync(path.join(dir, name), { recursive: true });
    work(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("the sandbox holds", { skip: process.platform !== "darwin" }, () =>
  inWorkshop((home) => {
    const dir = path.join(home, "tester");
    mkdirSync(path.join(dir, "repo/.git/hooks"), { recursive: true });
    mkdirSync(path.join(dir, "home"));
    mkdirSync(path.join(dir, "tmp"));
    writeFileSync(path.join(home, "secret"), "x");
    writeFileSync(path.join(dir, "repo/.git/config"), "");
    const profile = path.join(dir, "sandbox.sb");
    writeFileSync(profile, sandboxProfile({ dir, home, readable: [] }));
    const runs = (script) =>
      spawnSync("/usr/bin/sandbox-exec", ["-f", profile, "/bin/sh", "-c", script], {
        cwd: path.join(dir, "repo"),
      }).status === 0;
    assert.ok(runs("echo a > file && cat file && mkdir -p .git/worktrees/x && echo a > ../tmp/t"));
    assert.ok(runs("sleep 5 & kill $!"), "it may end its own processes");
    assert.ok(!runs(`cat ${home}/secret`), "reads the account's files");
    assert.ok(!runs(`echo a > ${dir}/state.json`), "writes beside the clone");
    assert.ok(!runs(`echo a > ${dir}/sandbox.sb`), "changes its own rules");
    assert.ok(!runs("echo a >> .git/config"), "changes git's settings");
    assert.ok(!runs("echo a > .git/hooks/post-checkout"), "leaves a hook");
    assert.ok(!runs("mv .git git2"), "swaps the git folder");
    assert.ok(!runs(`mv ${dir}/repo ${dir}/tmp/repo`), "swaps the clone");
    assert.ok(!runs("/usr/bin/curl -sm 5 https://github.com"), "reaches the network");
    assert.ok(!runs("/usr/bin/security list-keychains"), "asks the keychain");
    assert.ok(!runs(`kill -0 ${process.pid}`), "signals others");
  }),
);

test("a run fetches GitHub's merge, posts the result once and a stale merge is not judged", () =>
  inWorkshop((dir) => {
    const sh = (cwd, script) =>
      execFileSync("sh", ["-ec", script], {
        cwd: path.join(dir, cwd),
        encoding: "utf8",
        env: {
          PATH: process.env.PATH,
          HOME: dir,
          GIT_AUTHOR_NAME: "a",
          GIT_AUTHOR_EMAIL: "a@b",
          GIT_COMMITTER_NAME: "a",
          GIT_COMMITTER_EMAIL: "a@b",
        },
      }).trim();
    sh("origin", "git init -q --bare -b t3/trunk .");
    writeFileSync(path.join(dir, "work/package-lock.json"), "{}");
    writeFileSync(
      path.join(dir, "work/scripts/sketch-fast.mjs"),
      `import { mkdirSync, writeFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
const head = execFileSync("git", ["rev-parse", "HEAD"], { encoding: "utf8" }).trim();
mkdirSync("artifacts/local/receipts", { recursive: true });
writeFileSync("artifacts/local/receipts/fast-x.json", JSON.stringify({ head, ok: false, wall_ms: 9, results: [{}],
  stages: [{ name: "tests", ok: false, pr_red: "tests/a_test.gd" }] }));
process.exit(1);
`,
    );
    sh("work", "git init -q -b t3/trunk . && git add . && git commit -qm base");
    sh(
      "work",
      "git push -q ../origin t3/trunk && git switch -qc branch && echo a > new && git add new",
    );
    sh(
      "work",
      "git commit -qm change && git switch -q t3/trunk && git merge -q --no-ff -m m branch",
    );
    sh("work", "git push -q ../origin HEAD:refs/pull/7/merge");
    const head = sh("work", "git rev-parse branch");
    sh(".", "git clone -q --no-checkout origin repo");

    const tool = (name, text) => {
      writeFileSync(path.join(dir, "bin", name), text);
      chmodSync(path.join(dir, "bin", name), 0o755);
    };
    const answer = (row) => writeFileSync(path.join(dir, "pulls.json"), JSON.stringify([row]));
    tool(
      "gh",
      `#!/bin/sh\ncase "$*" in *statuses*) echo "$*" >> ${dir}/posted; echo '{}';; *) cat ${dir}/pulls.json;; esac\n`,
    );
    tool("npm", "#!/bin/sh\nexit 0\n");
    // quirk: Linux has no sandbox-exec; the queue stands in for it here and starts what follows it.
    tool("queue", '#!/bin/sh\nwhile [ "$1" != /usr/bin/env ]; do shift; done\nexec "$@"\n');
    const run = () =>
      spawnSync(
        process.execPath,
        [path.join(REPO_ROOT, "scripts/branch-tester.mjs"), "--repo", repo, "--dir", dir].concat([
          ...["--godot", process.execPath, "--queue", path.join(dir, "bin/queue"), "--only", "7"],
        ]),
        {
          encoding: "utf8",
          env: { PATH: `${path.join(dir, "bin")}:${process.env.PATH}`, HOME: dir },
        },
      );
    answer(pull(7, { head: { sha: head, repo: { full_name: repo } } }));
    const good = run();
    assert.equal(good.status, 0, good.stderr);
    const posted = readFileSync(path.join(dir, "posted"), "utf8");
    assert.equal(posted.trim().split("\n").length, 1);
    assert.ok(posted.includes(`repos/${repo}/statuses/${head}`), posted);
    assert.ok(posted.includes("state=failure") && posted.includes(CONTEXT), posted);

    rmSync(path.join(dir, "posted"));
    answer(pull(7));
    const stale = run();
    assert.match(stale.stderr, /no merge of/);
    assert.ok(!existsSync(path.join(dir, "posted")));
  }));
