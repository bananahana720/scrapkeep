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
  const note = "tests/a_test.gd is the PR's red: GDScript error";
  assert.equal(judge(receipt([{ name: "tests", ok: false, pr_red: "a", note }])), null);
  for (const name of ["import", "boot", "godot", "quarantine", "new tests are quick"])
    assert.equal(
      judge(receipt([{ name, ok: false }])),
      null,
      `${name} can be this computer's fault`,
    );
});

test("a red names the test, and the published text stays short and plain", () => {
  const red = judge(receipt([{ name: "tests", ok: false, pr_red: "tests/a_test.gd" }]));
  assert.equal(red.state, "failure");
  assert.match(red.description, /tests: tests\/a_test\.gd/);
  const odd = judge(
    receipt([{ name: "tests", ok: false, pr_red: `<b>@all\n${"x".repeat(400)}` }]),
  ).description;
  assert.ok(odd.length < 140 && !/[<>@\n]/.test(odd), odd);
});

test("the branch's code gets no login, token or home of this account", () => {
  const command = testCommand({
    dir: "/w",
    sandbox: "/s",
    profile: "/w/sandbox.sb",
    node: "/n",
    godot: "/g",
    slots: 8,
    run: "1",
    pathText: "/bin",
  });
  assert.deepEqual(command.slice(0, 5), ["/s", "-f", "/w/sandbox.sb", "/usr/bin/env", "-i"]);
  assert.ok(command.includes("HOME=/w/work/home"));
  assert.ok(!command.some((word) => /TOKEN|SSH_AUTH/.test(word)));
});

function inWorkshop(work) {
  const dir = realpathSync(mkdtempSync(path.join(os.tmpdir(), "branch-tester-")));
  try {
    for (const name of ["bin", "origin", "src/scripts"])
      mkdirSync(path.join(dir, name), { recursive: true });
    work(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("the sandbox holds", { skip: process.platform !== "darwin" }, () =>
  inWorkshop((home) => {
    const dir = path.join(home, "tester");
    for (const name of ["work", "mirror.git", "packages"])
      mkdirSync(path.join(dir, name), { recursive: true });
    writeFileSync(path.join(home, "secret"), "x");
    writeFileSync(path.join(dir, "mirror.git/config"), "");
    const profile = path.join(dir, "sandbox.sb");
    // quirk: the profile shuts the account's home, which is a temp folder here, so the real one's preferences are shut by hand.
    const preferences = path.join(realpathSync(os.homedir()), "Library/Preferences");
    writeFileSync(
      profile,
      `${sandboxProfile({ dir, home, readable: [] })}(deny file-read* (subpath "${preferences}"))\n`,
    );
    const runs = (script) =>
      spawnSync("/usr/bin/sandbox-exec", ["-f", profile, "/bin/bash", "-c", script], {
        cwd: path.join(dir, "work"),
      }).status === 0;
    assert.ok(runs("echo a > file && cat file && ln file second && cat ../mirror.git/config"));
    assert.ok(runs("sleep 5 & kill $!"), "it may end its own processes");
    assert.ok(!runs(`cat ${home}/secret`), "reads the account's files");
    assert.ok(!runs(`ln ${home}/secret own`), "links the account's files into its folder");
    assert.ok(!runs(`ln -s ${home}/secret soft && cat soft`), "reads through a link");
    assert.ok(!runs(`echo a > ${dir}/state.json`), "writes beside its folder");
    assert.ok(!runs(`echo a > ${dir}/sandbox.sb`), "changes its own rules");
    assert.ok(!runs("echo a >> ../mirror.git/config"), "changes what the outer git reads");
    assert.ok(!runs("echo a > ../packages/x"), "changes the packages");
    assert.ok(!runs(`mv ${dir}/work ${dir}/other`), "swaps its folder");
    assert.ok(!runs("/usr/bin/curl -sm 5 https://github.com"), "reaches the network");
    assert.ok(!runs("/usr/bin/security list-keychains"), "asks the keychain");
    assert.ok(
      !runs("cp /usr/bin/security s && ./s find-generic-password -s none -w || ./s list-keychains"),
    );
    assert.ok(!runs("cp /bin/launchctl l && ./l submit -l branch-tester-probe -- /usr/bin/true"));
    assert.ok(!runs("cp /usr/bin/open o && ./o -g -j -a Calculator"), "starts an app");
    assert.ok(!runs("defaults write branch.tester.probe a 1"), "writes preferences");
    assert.ok(!runs("defaults read NSGlobalDomain"), "reads preferences");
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
    for (const name of ["package.json", "package-lock.json"])
      writeFileSync(path.join(dir, "src", name), "{}");
    writeFileSync(path.join(dir, "src/scripts/import-stamp.mjs"), "");
    writeFileSync(path.join(dir, "src/scripts/import-store.mjs"), 'console.log("own.png");');
    writeFileSync(
      path.join(dir, "src/scripts/sketch-fast.mjs"),
      `import { mkdirSync, writeFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
const head = execFileSync("git", ["rev-parse", "HEAD"], { encoding: "utf8" }).trim();
mkdirSync("artifacts/local/receipts", { recursive: true });
writeFileSync("artifacts/local/receipts/fast-x.json", JSON.stringify({ head, ok: false, wall_ms: 9, results: [{}],
  stages: [{ name: "tests", ok: false, pr_red: "tests/a_test.gd" }] }));
process.exit(1);
`,
    );
    sh("src", "git init -q -b t3/trunk . && git add . && git commit -qm base");
    sh(
      "src",
      "git push -q ../origin t3/trunk && git switch -qc branch && echo a > new && git add new",
    );
    sh(
      "src",
      "git commit -qm change && git switch -q t3/trunk && git merge -q --no-ff -m m branch",
    );
    sh("src", "git push -q ../origin HEAD:refs/pull/7/merge");
    const head = sh("src", "git rev-parse branch");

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
    tool("queue", '#!/bin/sh\nwhile [ "$1" != -- ]; do shift; done\nshift\nexec "$@"\n');
    // quirk: Linux has no sandbox-exec; this one only starts what follows "-f <profile>".
    tool("sandbox", '#!/bin/sh\nshift 2\nexec "$@"\n');
    const run = () =>
      spawnSync(
        process.execPath,
        [path.join(REPO_ROOT, "scripts/branch-tester.mjs"), "--repo", repo, "--dir", dir].concat([
          ...[
            "--godot",
            process.execPath,
            "--queue",
            path.join(dir, "bin/queue"),
            "--sandbox",
            path.join(dir, "bin/sandbox"),
            "--only",
            "7",
            "--from",
            path.join(dir, "origin"),
          ],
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

    // quirk: what an earlier branch or a run that was killed leaves behind.
    const clone = path.join(dir, "work/repo");
    const sketch = path.join(clone, "sketches/core-loop");
    mkdirSync(sketch, { recursive: true });
    for (const name of ["own.png", "stray.png"]) writeFileSync(path.join(sketch, name), "");
    writeFileSync(path.join(clone, ".git/index.lock"), "");
    rmSync(path.join(dir, "posted"));
    const again = run();
    assert.equal(again.status, 0, again.stderr);
    assert.ok(existsSync(path.join(dir, "posted")), "a leftover lock stopped the run");
    assert.ok(existsSync(path.join(sketch, "own.png")), "a picture of a present model is gone");
    assert.ok(!existsSync(path.join(sketch, "stray.png")), "a picture without its model stayed");

    rmSync(path.join(dir, "posted"));
    answer(pull(7));
    const stale = run();
    assert.match(stale.stderr, /no merge of/);
    assert.ok(!existsSync(path.join(dir, "posted")));
  }));
