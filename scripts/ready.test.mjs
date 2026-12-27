import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import {
  chmodSync,
  closeSync,
  mkdirSync,
  mkdtempSync,
  openSync,
  readFileSync,
  rmSync,
  symlinkSync,
  utimesSync,
  writeFileSync,
  writeSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { answer, callLines, decide, writtenRoots } from "../.agents/hooks/ready-stop.mjs";
import { checkReady } from "./hooks/pre-push.mjs";
import { closedBadlyAfterImport, isCleanImportPass } from "./import-stamp.mjs";
import {
  BROKEN,
  addedRows,
  allocator,
  allowedWarnings,
  brokenReferences,
  changedSettings,
  compareWarnings,
  importDigest,
  judge,
  lostListeners,
  main as runReady,
  movedRows,
  planParts,
  record,
  shrunk,
  verdictOf,
  widthFor,
  workSince,
} from "./ready.mjs";
import {
  changedSince,
  isGameFile,
  keyAt,
  keyNow,
  keyOf,
  readReceipt,
  rowsNow,
  writeReceipt,
} from "./lib/ready-state.mjs";

const SKETCH = "sketches/core-loop";
const PLAYED = "READY begins\nREADY done: scripts\nREADY end, 0 failed\n";
const game = { name: "game", reads: false };
const say = (log, more = {}) => judge({ part: game, log, code: 0, signal: null, ...more });

const testIn = (name, body) =>
  test(name, () => {
    const dir = mkdtempSync(path.join(os.tmpdir(), "ready-test-"));
    try {
      body(dir);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });

function put(root, rel, text) {
  mkdirSync(path.dirname(path.join(root, rel)), { recursive: true });
  writeFileSync(path.join(root, rel), text);
}

function repository(root) {
  const git = (...args) =>
    execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@example.com", ...args], {
      cwd: root,
      encoding: "utf8",
    }).trim();
  git("init", "-q");
  put(root, `${SKETCH}/src/ball.gd`, "extends Node\nsignal hit\nfunc roll():\n\tpass\n");
  put(root, `${SKETCH}/src/park.gd`, "extends Node\nfunc f(b):\n\tb.hit.connect(f)\n");
  put(
    root,
    `${SKETCH}/tests/ball_test.gd`,
    'const B = preload("res://src/ball.gd")\nfunc t(b):\n\tb.roll()\n',
  );
  put(root, "README.md", "x\n");
  git("add", "-A");
  git("commit", "-qm", "trunk");
  git("update-ref", "refs/remotes/origin/t3/trunk", "HEAD");
  return git;
}

test("a clean end is a pass, and an error line is red whatever the exit code says", () => {
  assert.deepEqual(say(PLAYED), {
    name: "game",
    faults: [],
    warnings: [],
    broken: null,
    without: [],
  });
  const log = `${PLAYED}SCRIPT ERROR: Invalid call. Nonexistent function 'jump' in base 'Nil'.\n          at: go (res://src/a.gd:8)\n`;
  assert.deepEqual(say(log).faults, [
    `SCRIPT ERROR: ${SKETCH}/src/a.gd:8  Invalid call. Nonexistent function 'jump' in base 'Nil'.`,
  ]);
});

test("a game that began and did not come to its end is red, an engine that never began is a broken check", () => {
  assert.match(say("READY begins\n").faults[0], /ended early \(exit 0\)/);
  assert.match(say("READY begins\n", { code: null, signal: "SIGSEGV" }).faults[0], /SIGSEGV/);
  const never = say("", { code: 1 });
  assert.deepEqual(never.faults, []);
  assert.match(never.broken, /did not start/);
  assert.match(say("READY begins\n", { timedOut: 120 }).broken, /120 s/);
  const hung = say("READY begins\nREADY done: scripts\n", { timedOut: 120 });
  assert.match(hung.faults[0], /the game hung/);
});

test("what the game itself found wanting, and what it leaves behind, is red", () => {
  assert.equal(say(`READY FAIL machines break (0 of 38)\n${PLAYED}`).faults.length, 1);
  const left = `${PLAYED}WARNING: 62 ObjectDB instances were leaked at exit (run with \`--verbose\` for details).\n`;
  assert.equal(say(left).faults.length, 1);
  assert.equal(
    judge({ part: { name: "tests-1", reads: true }, log: left, code: 0 }).faults.length,
    0,
  );
});

const OLD = `ERROR: Can't open dynamic library: /x/native/horde/bin/libhorde.linux.x86_64.so. Error: /lib/libm.so.6: version \`GLIBC_2.43' not found (required by /x/native/horde/bin/libhorde.linux.x86_64.so).
ERROR: Can't open GDExtension dynamic library: 'res://native/horde/horde.gdextension'.
ERROR: Error loading extension: 'res://native/horde/horde.gdextension'.
`;

test("only a native helper that this computer's C library is too old for may be missing, and it is named", () => {
  assert.deepEqual(say(OLD + PLAYED).faults, []);
  assert.deepEqual(say(OLD + PLAYED).without, ["horde"]);
  const gone = OLD.replace("version `GLIBC_2.43' not found", "cannot open shared object file");
  assert.equal(say(gone + PLAYED).faults.length, 3);
  const other = `${OLD}ERROR: Error loading extension: 'res://addons/other/other.gdextension'.\n`;
  assert.equal(say(other + PLAYED).faults.length, 1);
});

test("an import counts when the editor crashed only while it closed, for that one reason", () => {
  const whole = `${OLD}[ DONE ] loading_editor_layout\n`;
  const pass = { status: null, signal: "SIGABRT", uidCacheValid: true };
  assert.equal(closedBadlyAfterImport(whole), true);
  assert.equal(isCleanImportPass({ ...pass, output: whole }), true);
  assert.equal(isCleanImportPass({ ...pass, output: OLD }), false);
  assert.equal(isCleanImportPass({ ...pass, output: "[ DONE ] loading_editor_layout\n" }), false);
});

test("a warning is red unless it is listed, one more of a listed kind too, and the list only shrinks", () => {
  const log = (line) =>
    `WARNING: Integer division.\n     at: GDScript::reload (res://src/a.gd:${line})\n`;
  const { warnings } = say(log(3) + log(3) + log(9) + PLAYED);
  const key = "src/a.gd: Integer division.";
  assert.deepEqual(compareWarnings(warnings, { [key]: 2 }).fresh, []);
  assert.match(compareWarnings(warnings, { [key]: 1 }).fresh[0], /src\/a\.gd:9 .*2 here, 1 listed/);
  const { counts, gone } = compareWarnings(warnings, { [key]: 3, "src/b.gd: x": 1 });
  assert.equal(gone, 2);
  assert.deepEqual(shrunk({ [key]: 1, "src/b.gd: x": 1 }, counts), { [key]: 1 });
});

test("no work adds to the list or turns warnings off by itself", () => {
  assert.deepEqual(allowedWarnings({ a: 3, b: 1 }, { a: 2 }), { a: 2, b: 0 });
  assert.deepEqual(allowedWarnings({ a: 3 }, null), { a: 3 }, "before the trunk has a list");
  assert.equal(addedRows({ a: 3, b: 1 }, { a: 2, b: 1 }).length, 1);
  assert.equal(addedRows({ a: 3 }, null).length, 0);
  const moves = new Map([["src/a.gd", "src/b.gd"]]);
  assert.deepEqual(movedRows({ "src/a.gd: x: y": 2, "src/c.gd: x": 1 }, moves), {
    "src/b.gd: x: y": 2,
    "src/c.gd: x": 1,
  });
  const off = 'config/name="x"\n[debug]\ngdscript/warnings/enable=false\n';
  assert.equal(changedSettings(off, 'config/name="y"\n').length, 1);
  assert.equal(changedSettings('config/name="y"\n', off).length, 1);
  assert.equal(changedSettings(off, off).length, 0);
});

testIn("a scene that names a missing file or another file's UID is red", (dir) => {
  put(dir, "a.gd", "");
  put(dir, "a.gd.uid", "uid://right\n");
  const line = (uid, file) =>
    `[ext_resource type="Script" uid="uid://${uid}" path="res://${file}" id="1"]\n`;
  put(dir, "good.tscn", line("right", "a.gd"));
  put(dir, "wrong.tscn", line("wrong", "a.gd"));
  put(dir, "wrong_again.tscn", line("wrong2", "a.gd"));
  put(dir, "gone.tscn", line("right", "b.gd"));
  const faults = brokenReferences(dir, [
    "good.tscn",
    "wrong.tscn",
    "wrong_again.tscn",
    "gone.tscn",
  ]);
  assert.equal(faults.length, 3);
  assert.match(faults[0], /uid:\/\/wrong.*uid:\/\/right/);
  assert.match(faults[1], /uid:\/\/wrong2.*uid:\/\/right/);
  assert.match(faults[2], /b\.gd, which is not there/);
});

test("a signal that loses its last listener is red, one that never had any or still has one is not", () => {
  const ball = "signal hit\nsignal lonely\nsignal two\n";
  const before = [["src/park.gd", "func f():\n\tb.hit.connect(f)\n\tb.two.connect(f)\n"]];
  const now = new Map([
    ["src/ball.gd", ball],
    ["src/park.gd", 'func f():\n\tprint("#")\n\tpass # b.hit.connect(f)\n'],
    ["src/other.gd", "func f():\n\tawait b.two\n"],
  ]);
  const lost = lostListeners(now, before);
  assert.equal(lost.length, 1);
  assert.match(lost[0], /src\/ball\.gd {2}the signal hit /);
});

testIn(
  "a quick run plays the game and reads what the work touched; a full run reads everything",
  (work) => {
    const scripts = ["src/a.gd", "tests/b_test.gd", "tools/c.gd"];
    const names = (full, asked = []) =>
      planParts(work, { scripts, scenes: ["m.tscn"], asked, full }).map(({ name }) => name);
    assert.deepEqual(names(false), ["game", "changed-1"]);
    assert.deepEqual(names(true), ["game", "places", "tests-1"]);
    const fights = (full) =>
      planParts(work, { scripts, scenes: [], asked: [], full })
        .filter(({ args }) => args.some((arg) => arg.startsWith("--fight=")))
        .map(({ name }) => name);
    assert.deepEqual(fights(false), [], "what every task needs plays no fight");
    assert.deepEqual(fights(true), ["game"], "the pull request and the trunk do");
    for (const part of planParts(work, { scripts, scenes: [], asked: [], full: true }))
      assert.ok(part.args.includes("--table=park"), `${part.name} plays the park the player gets`);
  },
);

test("faults outweigh a broken part, and a broken part is no pass", () => {
  const fine = { name: "game", faults: [], broken: null };
  assert.equal(verdictOf([fine], []).verdict, "pass");
  assert.equal(verdictOf([fine, { ...fine, broken: "why" }], []).verdict, "broken");
  assert.equal(verdictOf([{ ...fine, broken: "why" }], ["x"]).verdict, "red");
});

test("no more games at once than cores and memory carry, and the allocator is only used where it is", () => {
  assert.equal(widthFor({ cores: 4, free: 64e9, parts: 7, platform: "linux" }), 4);
  assert.equal(widthFor({ cores: 16, free: 6e9, parts: 7, platform: "linux" }), 2);
  assert.equal(widthFor({ cores: 16, free: 1e9, parts: 7, platform: "linux" }), 1);
  assert.deepEqual(
    allocator({}, "linux", () => false),
    {},
  );
  assert.deepEqual(
    allocator({}, "darwin", () => true),
    {},
  );
  assert.deepEqual(
    allocator({ LD_PRELOAD: "x" }, "linux", () => true),
    {},
  );
  assert.match(allocator({}, "linux", () => true).LD_PRELOAD, /jemalloc/);
});

testIn(
  "the work since the trunk: the test that uses a changed name, and the signal nobody hears any more",
  (root) => {
    const git = repository(root);
    const since = () =>
      workSince(root, path.join(root, SKETCH), git("rev-parse", "origin/t3/trunk"));
    assert.deepEqual(since(), { asked: [], lost: [], alone: [] });
    put(root, `${SKETCH}/src/ball.gd`, "extends Node\nsignal hit\nfunc roll(speed):\n\tpass\n");
    put(root, `${SKETCH}/src/park.gd`, "extends Node\n");
    const { asked, lost, alone } = since();
    assert.deepEqual(asked, ["tests/ball_test.gd"]);
    assert.equal(lost.length, 1);
    assert.deepEqual(alone, []);
  },
);

testIn(
  "a changed base class adds an extending subclass to alone and planParts schedules it isolated",
  (root) => {
    const git = repository(root);
    put(root, `${SKETCH}/src/base.gd`, "class_name BaseThing\nextends Node\n");
    put(root, `${SKETCH}/tests/sub_test.gd`, "extends BaseThing\n");
    put(root, `${SKETCH}/src/leaf.gd`, "extends Node\n");
    git("add", "-A");
    git("commit", "-qm", "add base and sub");
    git("update-ref", "refs/remotes/origin/t3/trunk", "HEAD");
    const base = git("rev-parse", "origin/t3/trunk");

    put(root, `${SKETCH}/src/leaf.gd`, "extends Node\nvar n := 1\n");
    assert.deepEqual(workSince(root, path.join(root, SKETCH), base).alone, []);

    put(root, `${SKETCH}/src/base.gd`, "class_name BaseThing\nextends Node\nvar v := 1\n");
    assert.deepEqual(workSince(root, path.join(root, SKETCH), base).alone, ["tests/sub_test.gd"]);

    const work = path.join(root, "work");
    mkdirSync(work, { recursive: true });
    const parts = planParts(work, {
      scripts: ["src/base.gd", "tests/sub_test.gd"],
      scenes: [],
      asked: [],
      alone: ["tests/sub_test.gd"],
      full: true,
    });
    const alonePart = parts.at(-1);
    assert.equal(alonePart.name, "alone-1");
    assert.equal(alonePart.reads, true);
    const listArg = alonePart.args.find((arg) => arg.startsWith("--scripts="));
    assert.ok(listArg);
    assert.equal(
      readFileSync(listArg.slice("--scripts=".length), "utf8"),
      "res://tests/sub_test.gd",
    );
  },
);

testIn("the pass is for exactly these files, committed or not, and notes do not count", (root) => {
  const git = repository(root);
  const first = keyNow(root);
  assert.equal(first, keyAt(root, "HEAD"));
  put(root, `${SKETCH}/design-v3/notes.md`, "x");
  put(root, "README.md", "y\n");
  assert.equal(keyNow(root), first);
  put(root, `${SKETCH}/src/new.gd`, "extends Node\n");
  const second = keyNow(root);
  assert.notEqual(second, first);
  assert.equal(git("status", "--porcelain", "--", `${SKETCH}/src`), `?? ${SKETCH}/src/new.gd`);
  git("add", "-A");
  git("commit", "-qm", "new");
  assert.equal(keyAt(root, "HEAD"), second);
  assert.ok(isGameFile(`${SKETCH}/tests/a_test.gd`) && !isGameFile("scripts/a.mjs"));
});

testIn("only work of this session counts, and only when it differs from the trunk", (root) => {
  const git = repository(root);
  const start = Date.now() - 1000;
  git("update-ref", "refs/remotes/origin/t3/trunk", "HEAD");
  assert.equal(changedSince(root, start), false, "the trunk's own commit");
  put(root, "README.md", "z\n");
  assert.equal(changedSince(root, start), false, "no game file");
  put(root, `${SKETCH}/src/new.gd`, "extends Node\n");
  assert.equal(changedSince(root, start), true);
  assert.equal(changedSince(root, Date.now() + 60_000), false, "changed before the session");
  const old = new Date("2020-01-01");
  utimesSync(path.join(root, `${SKETCH}/src/new.gd`), old, old);
  assert.equal(changedSince(root, start), true, "moved here with an old time");
  git("add", "-A");
  git("commit", "-qm", "new");
  assert.equal(changedSince(root, start), true);
});

testIn("receipts are read back, and none is no pass", (folder) => {
  assert.equal(readReceipt("k", folder), null);
  writeReceipt("k", { verdict: "pass", full: true }, folder);
  assert.equal(readReceipt("k", folder).verdict, "pass");
});

testIn("a full red stays until a full pass, whatever is written in between", (folder) => {
  const red = () => Boolean(readReceipt("k", folder).fullRed);
  record("k", { verdict: "red", full: true }, folder);
  record("k", { verdict: "unfinished", why: "w" }, folder);
  record("k", { verdict: "broken", full: true }, folder);
  record("k", { verdict: "red", full: false }, folder);
  assert.equal(red(), true);
  record("k", { verdict: "pass", full: true }, folder);
  assert.equal(red(), false);
});

function session(dir) {
  const file = path.join(dir, "talk.jsonl");
  writeFileSync(file, `${JSON.stringify({ timestamp: "2026-01-01T00:00:00Z" })}\n`);
  return { cwd: process.cwd(), transcript_path: file };
}
const look = (receipt, changed = true) => ({
  look: {
    changedSince: () => changed,
    keyNow: () => "k",
    readReceipt: () => receipt,
    hasCheck: () => true,
  },
});

testIn(
  "a turn ends with a pass or with the word that it is not done, and with nothing else",
  (dir) => {
    const input = session(dir);
    assert.equal(decide(input, look(null)).decision, "block");
    assert.match(decide(input, look({ verdict: "red" })).reason, /is RED/);
    assert.match(decide(input, look({ verdict: "broken" })).reason, /itself is BROKEN/);
    assert.deepEqual(decide(input, look({ verdict: "pass" })), {});
    assert.match(
      decide(input, look({ verdict: "unfinished", why: "w" })).systemMessage,
      /NOT DONE.*w/,
    );
    assert.deepEqual(decide(input, look(null, false)), {}, "no game file changed");
    const waits = (command) => decide({ ...input, background_tasks: [{ command }] }, look(null));
    assert.deepEqual(waits("cpuq --cores 2 -- npm run sketch:fast"), {}, "its own job still runs");
    assert.equal(waits("python3 -m http.server").decision, "block", "a server reports nothing");
    assert.equal(waits("node scripts/preview-server.mjs").decision, "block");
    assert.equal(waits("tail -f /tmp/user-agent.log").decision, "block");
  },
);

testIn("a checkout from before the check is not held, only told", (dir) => {
  const options = look(null);
  options.look.hasCheck = () => false;
  const said = decide(session(dir), options);
  assert.equal(said.decision, undefined);
  assert.match(said.systemMessage, /older than the check; merge the trunk/);
});

testIn("what a subagent wrote counts for its session", (dir) => {
  const input = session(dir);
  put(dir, "talk/subagents/agent-1.jsonl", "not json\n");
  assert.equal(decide(input, look(null)).decision, "block");
  const call = {
    message: { content: [{ type: "tool_use", name: "Bash", input: { command: "cd /w/one" } }] },
  };
  assert.deepEqual(writtenRoots([JSON.stringify(call)], ["/w/one"]), ["/w/one"]);
});

// quirk: the logs are holes with a line end here and there, so they take no room on the disk.
testIn("logs longer than one text can be are read to their last line", (dir) => {
  const root = path.join(dir, "game");
  mkdirSync(root);
  const git = repository(root);
  git("worktree", "add", "-q", "--detach", path.join(dir, "other"));
  const other = git("worktree", "list", "--porcelain").match(/^worktree (.+other)$/m)[1];
  const call = { type: "tool_use", name: "Edit", input: { file_path: `${other}/é.gd` } };
  const last = JSON.stringify({ message: { content: [call] } });
  const logOf = (name, megabytes, end) => {
    put(dir, `talk/subagents/${name}.jsonl`, "\n");
    const at = openSync(path.join(dir, `talk/subagents/${name}.jsonl`), "r+");
    const size = megabytes * 1024 * 1024;
    for (let from = 0; from < size; from += 50_000_000) writeSync(at, "\n", from);
    writeSync(at, `\n${end}`, size);
    closeSync(at);
  };
  const input = { ...session(dir), cwd: root };
  const options = look(null);
  options.look.changedSince = (at) => at === other;
  const said = () => decide(input, options);
  for (const logs of [[300, 300], [600]]) {
    logs.forEach((size, i) => logOf(`agent-${i}`, size, ""));
    assert.deepEqual(said(), {}, "nothing was written");
    logOf(`agent-${logs.length - 1}`, logs.at(-1), last);
    assert.equal(said().decision, "block");
    assert.ok(said().reason.includes(`changed in ${other} `));
    rmSync(path.join(dir, "talk"), { recursive: true });
  }
});

testIn("a line that runs over the pieces a log is read in stays whole", (dir) => {
  const long = JSON.stringify({ kind: "tool_use", text: "é".repeat(5_000_000) });
  put(dir, "a.jsonl", `x${long}\n${"y".repeat(100)}\n\n${long}\n${long}`);
  assert.deepEqual([...callLines(path.join(dir, "a.jsonl"))], [`x${long}`, long, long]);
});

testIn("a stop hook whose git fails has checked nothing and says so", (dir) => {
  const input = session(dir);
  const said = (cwd) => answer(JSON.stringify({ ...input, cwd })).reason;
  assert.equal(said(dir), undefined, "no repository, nothing to check");
  assert.match(said(path.join(dir, "gone")), /BROKEN.*folder is gone/);
  const root = path.join(dir, "game");
  mkdirSync(root);
  repository(root);
  assert.equal(said(root), undefined);
  for (const file of [".git/index", ".git/config", ".git/HEAD"]) {
    const good = readFileSync(path.join(root, file));
    put(root, file, "[junk");
    assert.match(said(root), /BROKEN/, file);
    assert.match(said(path.join(root, SKETCH)), /BROKEN/, `${file}, seen from a subfolder`);
    put(root, file, good);
  }
  assert.equal(said(root), undefined);
  const bare = path.join(dir, "bare.git");
  execFileSync("git", ["init", "-q", "--bare", bare]);
  assert.equal(said(bare), undefined);
  put(bare, "config", "[junk");
  assert.match(said(bare), /BROKEN/, "a bare repository");
  symlinkSync(path.join(root, SKETCH), path.join(dir, "link"));
  put(root, ".git/HEAD", "junk");
  assert.match(said(path.join(dir, "link")), /BROKEN/, "seen through a link");
  const { PATH } = process.env;
  process.env.PATH = dir;
  try {
    assert.match(said(dir), /BROKEN/, "no git at all");
  } finally {
    process.env.PATH = PATH;
  }
});

testIn("without the list of checkouts the one at hand is still held", (root) => {
  const git = repository(root);
  put(root, "scripts/ready.mjs", "");
  git("worktree", "add", "-q", "--detach", path.join(root, "w"));
  put(root, `${SKETCH}/src/new.gd`, "extends Node\n");
  put(root, ".git/worktrees/w/commondir", "");
  assert.throws(() => git("worktree", "list"));
  const { decision, reason } = answer(
    JSON.stringify({ ...session(root), cwd: root, stop_hook_active: true }),
  );
  assert.equal(decision, "block");
  assert.match(reason, /Game files changed in.*BROKEN.*other checkouts/s);
});

testIn("a branch without a commit is no broken git", (root) => {
  const git = repository(root);
  const later = Date.now() + 60_000;
  git("checkout", "-q", "--orphan", "x");
  assert.equal(changedSince(root, later), false, "nothing changed since");
  assert.equal(changedSince(root, Date.now() - 60_000), true, "all of it is new");
});

testIn("a checkout that cannot be looked at does not hide what the others need", (dir) => {
  const root = path.join(dir, "game");
  mkdirSync(root);
  const git = repository(root);
  put(root, "scripts/ready.mjs", "");
  put(root, `${SKETCH}/src/new.gd`, "extends Node\n");
  const left = path.join(dir, "left");
  git("worktree", "add", "-q", "--detach", left);
  rmSync(left, { recursive: true });
  put(left, `${SKETCH}/a.gd`, "");
  const input = { ...session(dir), cwd: root };
  const call = { type: "tool_use", name: "Edit", input: { file_path: `${left}/a.gd` } };
  put(dir, "talk/subagents/a.jsonl", JSON.stringify({ message: { content: [call] } }));
  for (const stop_hook_active of [false, true]) {
    const { decision, reason } = answer(JSON.stringify({ ...input, stop_hook_active }));
    assert.equal(decision, "block");
    assert.ok(reason.includes(`changed in ${root} `) && /BROKEN.*left/.test(reason), reason);
  }
  rmSync(path.join(root, `${SKETCH}/src/new.gd`));
  assert.match(answer(JSON.stringify(input)).reason, /BROKEN.*left.*these were not checked/s);
  put(root, `${SKETCH}/src/new.gd`, "extends Node\n");
  rmSync(path.join(root, "scripts/ready.mjs"));
  assert.match(answer(JSON.stringify(input)).reason, /BROKEN.*NOT DONE.*older than the check/s);
  const again = answer(JSON.stringify({ ...input, stop_hook_active: true }));
  assert.equal(again.decision, undefined);
  assert.match(again.systemMessage, /BROKEN/);
});

testIn("from inside the git folder the written checkouts are found too", (dir) => {
  repository(dir);
  const call = { type: "tool_use", name: "Edit", input: { file_path: `${dir}/a.gd` } };
  const input = { ...session(dir), cwd: path.join(dir, ".git") };
  put(dir, "talk/subagents/a.jsonl", JSON.stringify({ message: { content: [call] } }));
  assert.equal(decide(input, look(null)).decision, "block");
});

testIn("work git cannot tell about is not taken for no work", (root) => {
  const git = repository(root);
  const start = Date.now() - 1000;
  git("update-ref", "-d", "refs/remotes/origin/t3/trunk");
  assert.equal(changedSince(root, start), true, "a commit without a known parent");
  assert.equal(changedSince(root, Date.now() + 60_000), false);
  put(root, ".git/index", "junk");
  assert.throws(() => changedSince(root, Date.now() + 60_000), /git diff failed/);
});

test("a broken stop hook says so once to the agent and never holds the session for good", () => {
  assert.equal(answer("{}").decision, "block");
  assert.match(answer("{}").reason, /BROKEN/);
  assert.equal(answer('{"stop_hook_active": true}').decision, undefined);
  assert.match(answer('{"stop_hook_active": true}').systemMessage, /BROKEN/);
});

test("the stop hook finds the other checkouts this session wrote into", () => {
  const call = (name, input) =>
    JSON.stringify({ message: { content: [{ type: "tool_use", name, input }] } });
  const lines = [
    call("Edit", { file_path: "/w/one/src/a.gd" }),
    call("Read", { file_path: "/w/two/src/a.gd" }),
    call("Bash", { command: "cd /w/three && git commit -m x" }),
    call("Bash", { command: "ls /w/two" }),
  ];
  assert.deepEqual(writtenRoots(lines, ["/w/one", "/w/two", "/w/three"]), ["/w/one", "/w/three"]);
  const there = (command) =>
    writtenRoots(
      [
        JSON.stringify({
          cwd: "/w/one",
          message: { content: [{ type: "tool_use", name: "Bash", input: { command } }] },
        }),
      ],
      ["/w/one", "/w/two", path.join(os.homedir(), "two")],
    );
  assert.deepEqual(there("cd ../two && sed -i s/a/b/ game.gd"), ["/w/two"]);
  assert.deepEqual(there("git -C ../two commit -am x"), ["/w/two"]);
  assert.deepEqual(there("cd ~/two && git commit -am x"), [path.join(os.homedir(), "two")]);
  for (const reads of [
    "du -sh /w/two 2>/dev/null",
    "head -3 /w/two/game.gd 2>&1 | grep x &> /dev/null",
    "git -C /w/two status --short 2>/dev/null; git -C ../two log -1",
  ])
    assert.deepEqual(there(reads), [], reads);
  for (const writes of [
    "echo x > /w/two/game.gd 2>/dev/null",
    "echo x >/dev/null; echo y >> /w/two/game.gd",
    "echo x >&2 > /w/two/game.gd",
    "echo x > /dev/null.d/../../w/two/a; cp a /w/two/game.gd 2>/dev/null",
    "git -C /w/two status && git -C /w/two commit -am x",
    "git -C /w/two show-ref; git -C /w/two apply a.diff",
    "rm /w/two/game.gd 2>/dev/null",
    "rsync -a a/ /w/two/a/ 2>&1 | tail -3",
    "npm --prefix /w/two run park:bake 2>&1 | tail",
    "git -C /w/two status --short; rm /w/two/game.gd",
    "git -C /w/two show HEAD:a | patch -d /w/two -p1",
    "git -C /w/two log -1 --output=/w/two/a.gd",
    "ls $(rm /w/two/game.gd) 2>/dev/null",
    "cd /w/two && git status",
  ])
    assert.deepEqual(there(writes), ["/w/two"], writes);
});

test("a push without a pass: named on our machines, refused from the cloud and to the trunk", () => {
  const push = (ref, receipt, cloud) => {
    const said = [];
    const ok = checkReady(`refs/heads/x ${"a".repeat(40)} refs/heads/${ref} ${"0".repeat(40)}\n`, {
      cloud,
      look: () => receipt,
      errLog: (line) => said.push(line),
    });
    return { ok, said: said.join("\n") };
  };
  const pass = { verdict: "pass" };
  const open = { verdict: "unfinished", why: "waits for a picture" };
  assert.deepEqual(push("claude/x", pass, true), { ok: true, said: "" });
  assert.equal(push("claude/x", null, false).ok, true);
  assert.match(push("claude/x", null, false).said, /NOT DONE/);
  assert.equal(push("claude/x", null, true).ok, false);
  assert.equal(push("claude/x", { verdict: "red" }, true).ok, false);
  assert.equal(push("claude/x", open, true).ok, true);
  assert.match(push("claude/x", open, true).said, /waits for a picture/);
  assert.equal(push("t3/trunk", pass, false).ok, false);
  assert.equal(push("t3/trunk", open, false).ok, false);
  assert.equal(push("t3/trunk", { ...pass, full: true }, false).ok, true);
});

testIn(
  "workSince in --full mode skips asked and tests textsAt while preserving lost and full alone coverage",
  (root) => {
    const git = repository(root);
    const sketchDir = path.join(root, SKETCH);
    put(
      root,
      `${SKETCH}/src/ball.gd`,
      "extends Node\nsignal hit\nsignal lonely\nfunc roll():\n\tpass\n",
    );
    put(root, `${SKETCH}/src/base.gd`, "class_name FullBase\nextends Node\n");
    put(
      root,
      `${SKETCH}/tests/sub_test.gd`,
      "extends FullBase\nfunc watch(b):\n\tb.lonely.connect(watch)\n",
    );
    put(root, `${SKETCH}/src/src_base.gd`, "class_name SrcBase\nextends Node\n");
    put(root, `${SKETCH}/src/src_child.gd`, "extends SrcBase\n");
    git("add", "-A");
    git("commit", "-qm", "add base classes and subclasses");
    git("update-ref", "refs/remotes/origin/t3/trunk", "HEAD");
    const fullBase = git("rev-parse", "origin/t3/trunk");

    put(
      root,
      `${SKETCH}/src/ball.gd`,
      "extends Node\nsignal hit\nsignal lonely\nfunc roll(speed):\n\tpass\n",
    );
    put(root, `${SKETCH}/src/park.gd`, "extends Node\n");
    put(root, `${SKETCH}/src/base.gd`, "class_name FullBase\nextends Node\nvar x := 1\n");

    const normal = workSince(root, sketchDir, fullBase);
    assert.deepEqual(normal.asked, ["tests/ball_test.gd"]);
    assert.equal(normal.lost.length, 1);
    assert.match(normal.lost[0], /the signal hit /);
    assert.deepEqual(normal.alone, ["tests/sub_test.gd"]);

    const fullWithTestSub = workSince(root, sketchDir, fullBase, { full: true });
    assert.deepEqual(fullWithTestSub.asked, []);
    assert.deepEqual(fullWithTestSub.lost, normal.lost);
    assert.deepEqual(fullWithTestSub.alone, ["tests/sub_test.gd"]);

    git("checkout", "--", `${SKETCH}/src`);
    put(root, `${SKETCH}/tests/sub_test.gd`, "extends FullBase\n");
    assert.deepEqual(workSince(root, sketchDir, fullBase, { full: true }), {
      asked: [],
      lost: [],
      alone: ["tests/sub_test.gd"],
    });

    git("checkout", "--", `${SKETCH}/tests`);
    put(root, `${SKETCH}/tests/ball_test.gd`, "# edited test only\n");
    assert.deepEqual(workSince(root, sketchDir, fullBase, { full: true }), {
      asked: [],
      lost: [],
      alone: [],
    });

    git("checkout", "--", `${SKETCH}/tests`);
    put(root, `${SKETCH}/src/src_base.gd`, "class_name SrcBase\nextends Node\nvar y := 1\n");
    put(root, `${SKETCH}/src/park.gd`, "extends Node\n");
    const fullWithSrcChild = workSince(root, sketchDir, fullBase, { full: true });
    assert.deepEqual(fullWithSrcChild.asked, []);
    assert.equal(fullWithSrcChild.lost.length, 1);
    assert.match(fullWithSrcChild.lost[0], /the signal hit /);
    assert.deepEqual(fullWithSrcChild.alone, ["src/src_child.gd"]);
  },
);

testIn(
  "workSince in --full mode short-circuits without reading scripts when no .gd file changed",
  (root) => {
    const git = repository(root);
    const sketchDir = path.join(root, SKETCH);
    const brokenLink = path.join(sketchDir, "tests", "unreadable_test.gd");
    symlinkSync(path.join(root, "does-not-exist.gd"), brokenLink);
    git("add", "-A");
    git("commit", "-qm", "commit unreadable test symlink");
    git("update-ref", "refs/remotes/origin/t3/trunk", "HEAD");
    const cleanBase = git("rev-parse", "origin/t3/trunk");

    assert.throws(() => readFileSync(brokenLink, "utf8"));
    assert.deepEqual(workSince(root, sketchDir, cleanBase, { full: true }), {
      asked: [],
      lost: [],
      alone: [],
    });

    put(root, "README.md", "updated\n");
    put(root, `${SKETCH}/notes.txt`, "not a gd script\n");
    assert.deepEqual(workSince(root, sketchDir, cleanBase, { full: true }), {
      asked: [],
      lost: [],
      alone: [],
    });
  },
);

test("keyOf(rowsNow) matches keyNow, and ready detects mid-run file mutations after Godot finishes", async () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "ready-toctou-"));
  const receipts = mkdtempSync(path.join(os.tmpdir(), "ready-receipts-"));
  try {
    const git = repository(root);
    put(root, `${SKETCH}/.gitignore`, ".godot/\n");
    put(root, `${SKETCH}/project.godot`, 'config/name="test"\n');
    put(root, "scripts/ready-warnings.json", "{}\n");
    git("add", "-A");
    git("commit", "-qm", "ready config");
    git("update-ref", "refs/remotes/origin/t3/trunk", "HEAD");

    const rows = rowsNow(root);
    assert.equal(keyOf(rows), keyNow(root));

    const mutateFlag = path.join(root, "mutate-now");
    const ballPath = path.join(root, `${SKETCH}/src/ball.gd`);
    const godot = path.join(root, "fake-godot");
    writeFileSync(
      godot,
      `#!/usr/bin/env node
const fs = require("node:fs");
if (fs.existsSync(${JSON.stringify(mutateFlag)})) {
  fs.appendFileSync(${JSON.stringify(ballPath)}, "\\n# mutated mid-run\\n");
}
process.stdout.write("READY begins\\nREADY done: scripts\\nREADY end, 0 failed\\n");
`,
    );
    chmodSync(godot, 0o755);

    const quiet = path.join(root, "no-quiet");
    const kept = path.join(root, SKETCH, ".godot", "scrapkeep-ready-import.txt");
    put(root, path.relative(root, kept), importDigest(root, rows));

    const beforeKey = keyNow(root);
    writeFileSync(mutateFlag, "1");
    const mutatedCode = await runReady(["--again"], {
      root,
      godot,
      receiptDir: receipts,
      quiet,
    });
    assert.equal(mutatedCode, BROKEN);
    assert.equal(readReceipt(beforeKey, receipts), null);

    rmSync(mutateFlag, { force: true });
    put(root, path.relative(root, kept), importDigest(root));
    const stableKey = keyNow(root);
    const passCode = await runReady(["--again"], {
      root,
      godot,
      receiptDir: receipts,
      quiet,
    });
    assert.equal(passCode, 0);
    assert.equal(readReceipt(stableKey, receipts)?.verdict, "pass");
  } finally {
    rmSync(root, { recursive: true, force: true });
    rmSync(receipts, { recursive: true, force: true });
  }
});
