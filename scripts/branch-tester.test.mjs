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
import {
  CONTEXT,
  PARTS,
  PICK,
  REPEATS,
  WHOLE_CONTEXT,
  keptRuns,
  lostPart,
  myParts,
  nextPart,
  nodeFolder,
  partResult,
  pickPull,
  pickRun,
  sandboxProfile,
  sharesVerdict,
  testCommand,
  trunkOfDay,
  verdictOf,
  wholeContext,
  wholeVerdict,
} from "./branch-tester.mjs";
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
  const putOff = { [sha(2)]: now + 1, [sha(3)]: now + 1 };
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

test("a red game test is told beside another red stage, but not after a failed import", () => {
  const tests = { name: "tests", ok: false, pr_red: "tests/a_test.gd" };
  const beside = judge(receipt([{ name: "node tests", ok: false }, tests]));
  assert.equal(beside?.state, "failure");
  assert.ok(!beside.description.includes("node tests"), beside.description);
  for (const name of ["import", "boot", "godot"])
    assert.equal(judge(receipt([{ name, ok: false }, tests])), null, name);
});

test("computers that share a commit play every part once, and each names its own share", () => {
  const big = myParts("0,1/3");
  const small = myParts("2/3");
  assert.deepEqual([...big, ...small].sort(), [...PARTS].sort());
  assert.notEqual(wholeContext("0/2"), wholeContext("1/2"));
  assert.equal(wholeContext(), WHOLE_CONTEXT);
  for (const text of ["3/3", "1", "/3", "0/0", "40/50"])
    assert.throws(() => myParts(text), /--parts/, text);
});

test("all parts together hold every test once, and bots stay with the bots", () =>
  inWorkshop((dir) => {
    const names = Array.from({ length: 200 }, (_, i) => `made_up_${i}_test`);
    for (const [i, name] of names.entries())
      writeFileSync(
        path.join(dir, `${name}.gd`),
        i % 9 ? "" : "extends SceneTree\n# smoke: bots\n",
      );
    const played = PARTS.flatMap((part) => {
      const said = execFileSync(process.execPath, ["-e", PICK, dir, part], { encoding: "utf8" });
      const found = said.trim().split(",").filter(Boolean);
      for (const name of found)
        assert.equal(part.startsWith("bots"), names.indexOf(name) % 9 === 0, `${name} in ${part}`);
      return found;
    });
    assert.deepEqual(played.sort(), [...names].sort());
  }));

test("the status for every game test is green only when every share is", () => {
  const row = (share, state) => ({ context: wholeContext(share), state });
  const say = (...rows) => sharesVerdict(rows, "0,1/3");
  const half = row("0,1/3", "success");
  assert.deepEqual(say(half), { state: "pending", description: "Still open: share 2 of 3" });
  assert.equal(say(half, row("2/3", "pending")).state, "pending");
  assert.equal(say(half, row("2/3", "error")).state, "error");
  assert.equal(say(half, row("2/3", "success")).state, "success");
  assert.equal(
    say(half, row("2/4", "success"), { context: WHOLE_CONTEXT, state: "success" }).state,
    "pending",
  );
  const red = say(row("0,1/3", "failure"));
  assert.equal(red.state, "failure");
  assert.match(red.description, /Still open: share 2 of 3/);
  assert.ok(!half.context.startsWith(WHOLE_CONTEXT), "a share is named like the whole");
});

test("an unfinished run that was dealt out another way is begun anew", () => {
  const share = "0/1";
  const runs = {
    a: { parts: {}, repeats: REPEATS },
    b: { parts: {}, share },
    c: { parts: {}, share, repeats: REPEATS + 1 },
    d: { parts: {}, share, repeats: REPEATS },
    e: { done: true },
  };
  assert.deepEqual(Object.keys(keptRuns(runs)), ["d", "e"]);
});

test("the trunk alone is asked for only where whole runs are played", () => {
  const argv = ["scripts/branch-tester.mjs", "--repo", "o/r", "--dir", "/nowhere", "--trunk"];
  for (const more of [[], ["--whole", "--only", "7"]]) {
    const said = spawnSync(process.execPath, [...argv, "--godot", "/none", ...more], {
      cwd: REPO_ROOT,
      encoding: "utf8",
    });
    assert.notEqual(said.status, 0);
    assert.match(said.stderr, /--trunk needs --whole and goes without --only/);
  }
});

test("the trunk of a day is the same commit at every hour", () =>
  inWorkshop((dir) => {
    const git = (...args) => execFileSync("git", args, { cwd: dir, encoding: "utf8" });
    git("init", "-q", ".");
    const commit = (date, ...parents) => {
      const env = { ...process.env, GIT_AUTHOR_DATE: date, GIT_COMMITTER_DATE: date };
      for (const who of ["AUTHOR", "COMMITTER"])
        Object.assign(env, { [`GIT_${who}_NAME`]: "a", [`GIT_${who}_EMAIL`]: "a@b" });
      const tree = execFileSync("git", ["mktree"], { cwd: dir, encoding: "utf8", input: "" });
      const args = ["commit-tree", tree.trim(), "-m", "x", ...parents.flatMap((p) => ["-p", p])];
      return execFileSync("git", args, { cwd: dir, encoding: "utf8", env }).trim();
    };
    const old = commit("2026-01-01T10:00:00Z");
    const side = commit("2026-01-01T12:00:00Z", old);
    // quirk: a merge made just before midnight may be pushed after it.
    const merge = commit("2026-01-01T23:58:00Z", old, side);
    git("update-ref", "refs/heads/t3/trunk", merge);
    const at = (time) => trunkOfDay(git, Date.parse(time));
    assert.equal(at("2026-01-02T00:00:01Z"), old);
    assert.equal(at("2026-01-02T23:59:59Z"), old, "a late merge or its branch was taken");
    assert.equal(at("2026-01-03T00:00:01Z"), merge);
    assert.equal(at("2026-01-01T12:00:00Z"), "");
  }));

test("shares are refused where every computer would post to one status", () => {
  const argv = [
    "scripts/branch-tester.mjs",
    "--repo",
    "o/r",
    "--dir",
    "/nowhere",
    "--godot",
    "/none",
  ];
  const said = spawnSync(process.execPath, [...argv, "--parts", "0/2"], {
    cwd: REPO_ROOT,
    encoding: "utf8",
  });
  assert.notEqual(said.status, 0);
  assert.match(said.stderr, /--parts needs --whole/);
});

test("a begun batch is finished first, then the newest batch, then the rest", () => {
  const batch = (number, hour) =>
    pull(number, { title: `Batch ${number}`, updated_at: `2026-01-01T${hour}:00:00Z` });
  const single = pull(5, { title: "A door", updated_at: "2026-01-01T23:00:00Z" });
  const pulls = [single, batch(6, 10), batch(7, 11)];
  const pick = (runs, putOff = {}) => pickRun(pulls, { repo, now, runs, putOff })?.number;
  const begun = (number, title) => ({ [sha(number)]: { number, title, parts: {} } });
  assert.equal(pick({}), 7);
  assert.equal(pick(begun(6, "Batch 6")), 6);
  assert.equal(pick(begun(1, "Batch of a closed pull request")), 1);
  assert.equal(pick(begun(1, "A wall")), 7);
  assert.equal(pick(begun(6, "Batch 6"), { [sha(6)]: now + 1 }), 7);
  const done = { [sha(6)]: { done: true }, [sha(7)]: { done: true } };
  assert.equal(pick(done), 5);
  assert.equal(pick({ ...done, ...begun(1, "A wall") }), 1);
});

test("a whole run leaves drafts alone", () => {
  const draft = pull(4, { draft: true });
  assert.equal(pickPull([draft], { repo, now, drafts: false }), null);
  assert.equal(pickPull([draft], { repo, now }).number, 4);
});

test("only a folder of node's own is opened in the account's home", () => {
  assert.deepEqual(nodeFolder("/h/a/.local/node-v26.1.0-darwin-arm64/bin/node", "/h/a"), [
    "/h/a/.local/node-v26.1.0-darwin-arm64",
  ]);
  assert.deepEqual(nodeFolder("/opt/homebrew/bin/node", "/h/a"), []);
  for (const file of ["/h/a/bin/node", "/h/a/.local/bin/node"])
    assert.throws(() => nodeFolder(file, "/h/a"), /of node's own/, file);
});

const part = (change = {}) => ({ green: [], red: [], stopped: [], ...change });
const wholeRun = (change = {}, more = {}) => ({
  parts: {
    ...Object.fromEntries(PARTS.map((name) => [name, part({ green: ["ok_test"] })])),
    ...change,
  },
  ...more,
});
const [firstPart] = PARTS;

test("a whole run looks twice at what is not green, and then at the trunk below", () => {
  assert.equal(nextPart({ parts: {} }).part, firstPart);
  assert.equal(nextPart(wholeRun()), null);
  const open = { [firstPart]: part({ red: ["a_test"], stopped: ["b_test"] }) };
  assert.deepEqual(nextPart(wholeRun(open)).names, ["a_test", "b_test"]);
  assert.equal(nextPart(wholeRun({ ...open, again: part({ green: ["a_test", "b_test"] }) })), null);
  const again = part({ red: ["a_test"], green: ["b_test"] });
  const base = nextPart(wholeRun({ ...open, again }));
  assert.deepEqual([base.at, base.names], ["base", ["a_test"]]);
  assert.equal(nextPart(wholeRun({ ...open, again }, { onTrunk: true })), null);
});

test("many reds are repeated in groups, and a lost group hides only its own tests", () => {
  const names = Array.from({ length: 30 }, (_, i) => `t${i}_test`);
  const run = wholeRun({ [firstPart]: part({ red: names }) });
  const lost = "again 2/3";
  const played = [];
  for (let next; (next = nextPart(run)) && played.length < 20;) {
    played.push(next);
    run.parts[next.part] =
      next.part === lost
        ? lostPart(next)
        : part({ [next.at === "base" ? "green" : "red"]: next.names });
  }
  const named = (at) => played.filter((row) => row.at === at).flatMap((row) => row.names);
  assert.ok(played.every((row) => row.names.length <= 12));
  assert.deepEqual(named("merge").sort(), [...names].sort());
  const missing = played.find((row) => row.part === lost).names;
  assert.deepEqual(named("base").sort(), names.filter((name) => !missing.includes(name)).sort());
  assert.match(wholeVerdict(run).description, /^20 of \d+ new red/);
  const [bad, ...good] = played.filter((row) => row.at === "base");
  for (const row of good) run.parts[row.part] = part({ red: row.names });
  run.parts[bad.part] = lostPart(bad);
  assert.equal(wholeVerdict(run).state, "error");
});

test("a share of a run ends with its own parts and counts only those", () => {
  const mine = myParts("2/3");
  const share = "2/3";
  const run = {
    share,
    parts: Object.fromEntries(mine.map((name) => [name, part({ green: ["a"] })])),
  };
  assert.equal(nextPart(run), null);
  assert.equal(nextPart({ share, parts: {} }).part, mine[0]);
  assert.match(wholeVerdict(run).description, new RegExp(`in ${mine.length} game tests`));
});

test("a whole run blames a branch only for what its trunk passes, and never hides a missing answer", () => {
  const state = (change) => wholeVerdict(wholeRun(change)).state;
  const again = part({ red: ["a_test"] });
  assert.equal(state({}), "success");
  const twice = { [firstPart]: part({ red: ["a_test"] }), again };
  assert.equal(state({ ...twice, base: part({ green: ["a_test"] }) }), "failure");
  assert.equal(state({ ...twice, base: part({ red: ["a_test"] }) }), "success");
  assert.equal(state({ ...twice, base: part({ stopped: ["a_test"], lost: true }) }), "error");
  assert.equal(
    state({ ...twice, again: part({ stopped: ["a_test"] }), base: part({ green: ["a_test"] }) }),
    "error",
  );
  assert.equal(state({ [firstPart]: part({ lost: true }) }), "error");
});

test("one red, a slow trunk, a missing row or no test at all is no answer", () => {
  const a = ["a_test"];
  const state = (change) => wholeVerdict(wholeRun(change)).state;
  const redTwice = { [firstPart]: part({ red: a }), again: part({ red: a }) };
  assert.equal(state({ ...redTwice, base: part({ stopped: a }) }), "error");
  const redOnce = { [firstPart]: part({ stopped: a }), again: part({ red: a }) };
  assert.equal(state({ ...redOnce, base: part({ green: a }) }), "error");
  assert.equal(state({ [firstPart]: part({ red: a }), again: part() }), "error");
  assert.equal(state(Object.fromEntries(PARTS.map((name) => [name, part()]))), "error");
  const results = [{ label: "x res://tests/world_one_G_test.gd", ok: false }];
  assert.deepEqual(partResult({ head: sha(9), results }, { sha: sha(9) }).red, [
    "world_one_G_test",
  ]);
});

test("a part counts only on its own commit, and a stopped test is not red", () => {
  const row = (name, change) => ({ label: `core-loop res://tests/${name}.gd`, ...change });
  const results = [
    { label: "core-loop boot", ok: false },
    row("a_test", { ok: true }),
    row("b_test", { ok: false }),
    row("c_test", { ok: false, stopped: true }),
    row("d_test", { ok: false, quarantined: true }),
  ];
  const found = partResult({ head: sha(9), results }, { sha: sha(9) });
  assert.deepEqual(found, { green: ["a_test"], red: ["b_test"], stopped: ["c_test"] });
  assert.equal(partResult({ head: sha(8), results }, { sha: sha(9) }), null);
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
    for (const name of ["sketches/core-loop/tests"])
      mkdirSync(path.join(dir, "src", name), { recursive: true });
    for (const name of ["old_red_test", "new_red_test"])
      writeFileSync(path.join(dir, "src/sketches/core-loop/tests", `${name}.gd`), "");
    writeFileSync(path.join(dir, "src/sketches/core-loop/tests/bot_test.gd"), "# smoke: bots\n");
    // quirk: a stand-in that is red for the old test always, and for the new one where the branch's file "new" lies.
    writeFileSync(
      path.join(dir, "src/scripts/sketch-smoke.mjs"),
      `import { appendFileSync, existsSync, mkdirSync, writeFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
const head = execFileSync("git", ["rev-parse", "HEAD"], { encoding: "utf8" }).trim();
const names = process.argv.filter((word) => word.endsWith("_test"));
const ok = (name) => process.env.SMOKE_LONG_LIMITS === "1" &&
  (name === "bot_test" || (name === "new_red_test" && !existsSync("new")));
const label = process.argv[process.argv.indexOf("--receipt") + 1];
appendFileSync("../../solo", process.env.SMOKE_SOLO_JOBS + " " + names.join() + "\\n");
mkdirSync("artifacts/local/receipts", { recursive: true });
writeFileSync("artifacts/local/receipts/" + label + "-x.json", JSON.stringify({ head,
  results: names.map((name) => ({ label: "core-loop res://tests/" + name + ".gd", ok: ok(name) })) }));
`,
    );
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
    sh(
      "src",
      "git init -q -b t3/trunk . && git add . && GIT_COMMITTER_DATE=2026-01-01T00:00:00Z git commit -qm base",
    );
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
    sh(
      "src",
      'git push -q ../origin "$(git commit-tree "HEAD^{tree}" -p HEAD^1 -p branch -m later):refs/kept/later"',
    );

    const tool = (name, text) => {
      writeFileSync(path.join(dir, "bin", name), text);
      chmodSync(path.join(dir, "bin", name), 0o755);
    };
    const answer = (row) => writeFileSync(path.join(dir, "pulls.json"), JSON.stringify([row]));
    tool(
      "gh",
      `#!${process.execPath}
const fs = require("fs"), words = process.argv.slice(2), posted = "${dir}/posted";
if (words.includes("POST")) {
  fs.appendFileSync(posted, words.join(" ") + "\\n");
  // quirk: the other computer ends between this one's look at the shares and its sum.
  const late = "${dir}/late";
  const ended = / state=(?!pending)\\w+ -f context=Game/.test(fs.readFileSync(posted, "utf8"));
  if (ended && words.includes("context=${WHOLE_CONTEXT}") && fs.existsSync(late)) {
    fs.appendFileSync(posted, fs.readFileSync(late, "utf8"));
    fs.rmSync(late);
  }
  console.log("{}");
} else if (words.some((word) => word.includes("/status?"))) {
  const newest = new Map(fs.readFileSync(posted, "utf8").trim().split("\\n").map((line) => {
    const [, state, context] = /state=(\\w+) -f context=(.*) -f description=/.exec(line);
    return [context, { state, context }];
  }));
  console.log(JSON.stringify({ statuses: [...newest.values()] }));
} else console.log(fs.readFileSync("${dir}/pulls.json", "utf8"));
`,
    );
    tool("npm", "#!/bin/sh\nexit 0\n");
    tool("queue", '#!/bin/sh\nwhile [ "$1" != -- ]; do shift; done\nshift\nexec "$@"\n');
    // quirk: Linux has no sandbox-exec; this one only starts what follows "-f <profile>".
    tool("sandbox", '#!/bin/sh\nshift 2\nexec "$@"\n');
    const run = (...more) =>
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
          ...more,
        ]),
        {
          encoding: "utf8",
          env: { PATH: `${path.join(dir, "bin")}:${process.env.PATH}`, HOME: dir },
          timeout: 120_000,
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
    const whole = run("--whole");
    assert.equal(whole.status, 0, whole.stderr + whole.stdout);
    const said = readFileSync(path.join(dir, "posted"), "utf8");
    assert.ok(said.includes(WHOLE_CONTEXT) && said.includes("state=failure"), said);
    assert.match(said, /1 of 3 new red: new_red_test/);
    const widths = readFileSync(path.join(dir, "solo"), "utf8").trim().split("\n").sort();
    assert.deepEqual(
      widths,
      [
        "1 bot_test",
        "1 new_red_test,old_red_test",
        "1 new_red_test,old_red_test",
        "4 new_red_test",
        "4 old_red_test",
      ],
      "only a first look crowds the solo tests, and never the bots",
    );

    const wholeSaid = (text) =>
      text
        .trim()
        .split("\n")
        .filter((line) => line.includes(`context=${WHOLE_CONTEXT} -f`))
        .map((line) => /state=(\w+)/.exec(line)[1]);
    rmSync(path.join(dir, "posted"));
    const counts = ["0/2", "1/2"].map((share) => {
      rmSync(path.join(dir, "whole.json"));
      assert.equal(run("--whole", "--parts", share).status, 0);
      const lines = readFileSync(path.join(dir, "posted"), "utf8").trim().split("\n");
      const line = lines.filter((row) => row.includes(`context=${wholeContext(share)} -f`)).at(-1);
      return Number(/(?:\d+ of|in) (\d+) |$/.exec(line.split("description=")[1])[1] ?? 0);
    });
    const shared = readFileSync(path.join(dir, "posted"), "utf8");
    const halves = wholeSaid(shared);
    const [first, second] = shared.split("\n");
    assert.ok(first.includes(`state=pending -f context=${wholeContext("0/2")} -f`), first);
    assert.ok(second.includes(`state=pending -f context=${WHOLE_CONTEXT} -f`), second);
    assert.ok(!halves.includes("success"), halves.join());
    assert.equal(halves.at(-1), "failure");
    assert.equal(counts[0] + counts[1], 3, "the two shares leave a test out or play it twice");

    rmSync(path.join(dir, "posted"));
    rmSync(path.join(dir, "whole.json"));
    const other = `x state=success -f context=${wholeContext("1/2")} -f description=x\n`;
    writeFileSync(path.join(dir, "late"), other);
    assert.equal(run("--whole", "--parts", "0/2").status, 0);
    assert.ok(!existsSync(path.join(dir, "late")));
    const late = wholeSaid(readFileSync(path.join(dir, "posted"), "utf8")).at(-1);
    assert.notEqual(late, "pending", "a sum made before the other share ended was left standing");

    // quirk: a run that never starts leaves the receipt of the part before it, on the same commit.
    rmSync(path.join(dir, "posted"));
    rmSync(path.join(dir, "whole.json"));
    tool(
      "queue",
      '#!/bin/sh\ncase "$*" in\n*" again "*_test*) exit 1;;\n*" shard 2/30 "*) git --git-dir=' +
        path.join(dir, "origin") +
        ' update-ref refs/pull/7/merge refs/kept/later;;\nesac\nwhile [ "$1" != -- ]; do shift; done\nshift\nexec "$@"\n',
    );
    const moved = run("--whole");
    assert.equal(moved.status, 0, moved.stderr);
    assert.match(readFileSync(path.join(dir, "posted"), "utf8"), /state=error/);
    assert.equal(moved.stdout.split(" shard 1/30 starts").length, 2, "a new merge began it anew");

    const fresh = { updated_at: new Date().toISOString() };
    answer(pull(7, { head: { sha: head, repo: { full_name: repo } }, ...fresh }));
    sh(
      "src",
      'git push -q ../origin "$(git commit-tree "HEAD^{tree}" -p HEAD^1 -m today):refs/heads/t3/trunk"',
    );
    // quirk: without --only the program never ends by itself.
    for (const name of ["posted", "results.tsv"]) rmSync(path.join(dir, name));
    const left = JSON.parse(readFileSync(path.join(dir, "whole.json"), "utf8"));
    assert.equal(left[head].number, 7);
    left[head] = { ...left[head], done: false };
    writeFileSync(path.join(dir, "whole.json"), JSON.stringify(left));
    tool("queue", '#!/bin/sh\nwhile [ "$1" != -- ]; do shift; done\nshift\nexec "$@"\n');
    const trunk = spawnSync(
      "sh",
      [
        "-c",
        '"$@" & n=0; while [ $n -lt 600 ] && ! [ -e results.tsv ]; do sleep 0.1; n=$((n+1)); done; kill $!',
        "sh",
        process.execPath,
        ...[path.join(REPO_ROOT, "scripts/branch-tester.mjs"), "--repo", repo, "--dir", dir],
        ...["--godot", process.execPath, "--queue", path.join(dir, "bin/queue")],
        ...["--sandbox", path.join(dir, "bin/sandbox"), "--from", path.join(dir, "origin")],
        ...["--whole", "--trunk", "--parts", "0/10", "--free", "0"],
      ],
      {
        cwd: dir,
        encoding: "utf8",
        env: { PATH: `${path.join(dir, "bin")}:${process.env.PATH}`, HOME: dir },
      },
    );
    const row = readFileSync(path.join(dir, "results.tsv"), "utf8").split("\t");
    assert.deepEqual(row.slice(1, 3), ["trunk", sh("src", "git rev-parse t3/trunk^1")]);
    assert.ok(!existsSync(path.join(dir, "posted")), trunk.stdout);

    answer(pull(7));
    const stale = run();
    assert.match(stale.stderr, /no merge of/);
    assert.ok(!existsSync(path.join(dir, "posted")));
  }));
