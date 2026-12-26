import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  addedLines,
  parseCatFileBatch,
  parseFuncs,
  passThroughs,
  reachIns,
  readGitBlobs,
  report,
  stringKeys,
  sweep,
  wideSignatures,
} from "./deep-sweep.mjs";
import { gitExec } from "./lib/git.mjs";

const GD = `extends Node

func hit(target: Node, amount: float) -> void:
	return combat.hit(target, amount)

func hit_twice(target, amount):
	combat.hit(target, amount)
	combat.hit(target, amount)

func _private_forward(a):
	return other.go(a)

func reorder(a, b):
	return other.go(b, a)

func wide(a, b, c: bool, d: bool, e := false, f = 1):
	pass
`;

test("parseFuncs reads names, params and bodies", () => {
  const funcs = parseFuncs(GD);
  assert.deepEqual(
    funcs.map((f) => f.name),
    ["hit", "hit_twice", "_private_forward", "reorder", "wide"],
  );
  assert.deepEqual(
    funcs[0].params.map((p) => p.name),
    ["target", "amount"],
  );
  assert.equal(funcs[1].body.length, 2);
});

test("passThroughs flags only a public one-line forward with the same args in order", () => {
  const hits = passThroughs(parseFuncs(GD));
  assert.equal(hits.length, 1);
  assert.match(hits[0].message, /^hit\(\) only forwards to combat\.hit/);
});

test("wideSignatures flags six params or three bools", () => {
  const hits = wideSignatures(parseFuncs(GD));
  assert.equal(hits.length, 1);
  assert.match(hits[0].message, /wide\(\) takes 6 params \(3 bool\)/);
});

test("reachIns flags another object's underscore member, not self or comments", () => {
  const hits = reachIns([
    [1, "\tvar x = boss._phase"],
    [2, "\tself._phase = 1"],
    [3, "\t# boss._phase"],
    [4, '\tw.get("_state")'],
    [5, "\tvar y = _local"],
  ]);
  assert.deepEqual(
    hits.map((h) => h.line),
    [1, 4],
  );
});

test("stringKeys collects snake_case literals", () => {
  assert.deepEqual(
    [...stringKeys([[1, 'd["run_seed"] = d.get("stage_index", 0) + "plain"']])].sort(),
    ["run_seed", "stage_index"],
  );
});

test("addedLines maps hunks to new line numbers", () => {
  const diff = "+++ b/a.gd\n@@ -3,0 +4,2 @@\n+one\n+two\n+++ b/b.gd\n@@ -1 +1 @@\n-old\n+new\n";
  const files = addedLines(diff);
  assert.deepEqual(files.get("a.gd"), [
    [4, "one"],
    [5, "two"],
  ]);
  assert.deepEqual(files.get("b.gd"), [[1, "new"]]);
});

test("sweep reports new wrappers, leaks and growth on added code only", () => {
  const file = "sketches/core-loop/src/x.gd";
  const src = {
    [file]: GD + '\nvar k = "run_seed"\n',
    "sketches/core-loop/src/y.gd": 'x["run_seed"]',
    "sketches/core-loop/src/z.gd": 'y["run_seed"]',
  };
  const diff = `+++ b/${file}\n@@ -0,0 +1,4 @@\n+extends Node\n+\n+func hit(target: Node, amount: float) -> void:\n+\treturn combat.hit(target, amount)\n@@ -0,0 +22,1 @@\n+var k = "run_seed"\n`;
  const findings = sweep({
    base: "b",
    head: "h",
    read: (f) => src[f] ?? "",
    diff,
    listSrc: () => Object.keys(src),
    linesAt: () => 0,
  });
  assert.deepEqual(findings.map((f) => f.rule).sort(), ["D1", "D4"]);
  const text = report({ base: "aaaaaaaaaa", head: "bbbbbbbbbb", findings });
  assert.match(text, /## D1 Pass-through wrappers \(1\)/);
  assert.match(text, /"run_seed" is spelled in 3 src files/);
});

test("sweep skips string keys that the event schema owns", () => {
  const file = "sketches/core-loop/src/x.gd";
  const src = {
    [file]: 'var k = "enemy_killed"\n',
    "sketches/core-loop/src/y.gd": '"enemy_killed"',
    "sketches/core-loop/src/z.gd": '"enemy_killed"',
    "sketches/core-loop/src/core/event_kinds.gd": 'const K := ["enemy_killed"]',
  };
  const diff = `+++ b/${file}\n@@ -0,0 +1,1 @@\n+var k = "enemy_killed"\n`;
  const findings = sweep({
    base: "b",
    head: "h",
    read: (f) => src[f] ?? "",
    diff,
    listSrc: () => Object.keys(src),
    linesAt: () => 0,
  });
  assert.deepEqual(findings, []);
});

test("reachIns follows a chain of owners and a member of another object held on self", () => {
  const hits = reachIns([
    [1, "\tgame.flow.warden._age = 0.0"],
    [2, "\tself.director._home_at(site)"],
    [3, "\tself._age = 1.0"],
    [4, "\tlocks._wave.clear()"],
    [5, "\tsuper._ready()"],
  ]);
  assert.deepEqual(
    hits.map((h) => [h.line, h.message]),
    [
      [1, "reaches into game.flow.warden._age"],
      [2, "reaches into director._home_at"],
      [4, "reaches into locks._wave"],
    ],
  );
});

test("sweep reads a tool script for reach-ins only", () => {
  const tool = "sketches/core-loop/tools/trial.gd";
  const diff = `+++ b/${tool}\n@@ -0,0 +1,2 @@\n+func run(a, b, c, d, e, f, g):\n+\tdirector._place_pack()\n`;
  const findings = sweep({
    base: "b".repeat(40),
    head: "h".repeat(40),
    read: () => "",
    diff,
    listSrc: () => [],
    linesAt: () => 0,
  });
  assert.deepEqual(
    findings.map((f) => [f.rule, f.path, f.line]),
    [["D2", tool, 2]],
  );
});

test("reachIns follows a chain that starts at the file's own private field", () => {
  const hits = reachIns([
    [1, "\t_game.flow._set_state(2)"],
    [2, "\tself._game = game"],
    [3, "\tvar a = _local"],
    [4, "\tself._game.flow._set_state(2)"],
  ]);
  assert.deepEqual(
    hits.map((h) => [h.line, h.message]),
    [
      [1, "reaches into _game.flow._set_state"],
      [4, "reaches into _game.flow._set_state"],
    ],
  );
});

function batchEntry(oid, body) {
  const payload = Buffer.from(body, "utf8");
  return Buffer.concat([
    Buffer.from(`${oid} blob ${payload.length}\n`, "utf8"),
    payload,
    Buffer.from("\n", "utf8"),
  ]);
}

test("parseCatFileBatch slices multi-byte UTF-8 blobs by byte length without desyncing", () => {
  const first = 'const TITLE := "Scrapkeep — Drift · Über"\n';
  const second = 'var label := "next_blob — · ü"';
  const empty = "";
  const fourth = 'var tail := "after_empty"\n';
  assert.ok(Buffer.byteLength(first, "utf8") > first.length);
  const stream = Buffer.concat([
    batchEntry("1".repeat(40), first),
    batchEntry("2".repeat(40), second),
    batchEntry("3".repeat(40), empty),
    batchEntry("4".repeat(40), fourth),
  ]);
  const parsed = parseCatFileBatch(stream, ["a.gd", "b.gd", "c.gd", "d.gd"]);
  assert.equal(parsed.get("a.gd"), first);
  assert.equal(parsed.get("b.gd"), second);
  assert.equal(parsed.get("c.gd"), empty);
  assert.equal(parsed.get("d.gd"), fourth);
});

test("parseCatFileBatch maps missing entries to null without shifting subsequent blobs", () => {
  const middle = 'const NOTE := "em—dash · ümlaut"\n';
  const after = 'var ok := "still_aligned"\n';
  const stream = Buffer.concat([
    Buffer.from("deadbeef:first_missing.gd missing\n", "utf8"),
    batchEntry("a".repeat(40), middle),
    Buffer.from("deadbeef:dir/with space.gd missing\n", "utf8"),
    batchEntry("b".repeat(40), after),
    Buffer.from("deadbeef:last_missing.gd missing\n", "utf8"),
  ]);
  const parsed = parseCatFileBatch(stream, [
    "first_missing.gd",
    "middle.gd",
    "dir/with space.gd",
    "after.gd",
    "last_missing.gd",
  ]);
  assert.equal(parsed.get("first_missing.gd"), null);
  assert.equal(parsed.get("middle.gd"), middle);
  assert.equal(parsed.get("dir/with space.gd"), null);
  assert.equal(parsed.get("after.gd"), after);
  assert.equal(parsed.get("last_missing.gd"), null);
});

test("parseCatFileBatch rejects truncated or malformed batch output", () => {
  assert.throws(
    () => parseCatFileBatch(Buffer.from(`${"a".repeat(40)} blob 10\nshort\n`, "utf8"), ["x.gd"]),
    /truncated body/,
  );
  assert.throws(
    () => parseCatFileBatch(Buffer.from("not-a-valid-header\n", "utf8"), ["x.gd"]),
    /malformed header/,
  );
  assert.throws(() => parseCatFileBatch(Buffer.alloc(0), ["x.gd"]), /ended early/);
});

test("readGitBlobs reads real UTF-8 and missing blobs via git cat-file --batch", () => {
  const emptyResult = readGitBlobs("HEAD", [], {
    spawn: () => {
      throw new Error("should not spawn git for empty file list");
    },
  });
  assert.equal(emptyResult.size, 0);

  let seenOpts = null;
  readGitBlobs("HEAD", ["missing.gd"], {
    spawn: (_cmd, _args, opts) => {
      seenOpts = opts;
      return { status: 0, stdout: Buffer.from("HEAD:missing.gd missing\n", "utf8"), stderr: "" };
    },
  });
  assert.equal(seenOpts.maxBuffer, 64 * 1024 * 1024);
  assert.equal(seenOpts.encoding, undefined);

  const dir = mkdtempSync(path.join(os.tmpdir(), "deep-sweep-catfile-"));
  try {
    gitExec(["init", "-q"], { cwd: dir });
    gitExec(["config", "user.name", "test"], { cwd: dir });
    gitExec(["config", "user.email", "test@example.invalid"], { cwd: dir });
    const utf8Text = 'const CAPTION := "A — B · ü"\nvar next_key := "run_seed"\n';
    const noNewline = 'const TAIL := "no_newline — · ü"';
    writeFileSync(path.join(dir, "utf8.gd"), utf8Text, "utf8");
    writeFileSync(path.join(dir, "empty.gd"), "", "utf8");
    writeFileSync(path.join(dir, "no_nl.gd"), noNewline, "utf8");
    gitExec(["add", "."], { cwd: dir });
    gitExec(["commit", "-q", "-m", "init"], { cwd: dir });
    const head = gitExec(["rev-parse", "HEAD"], { cwd: dir });

    const blobs = readGitBlobs(head, ["utf8.gd", "deleted.gd", "empty.gd", "no_nl.gd"], {
      cwd: dir,
    });
    assert.equal(blobs.get("utf8.gd"), utf8Text);
    assert.equal(blobs.get("deleted.gd"), null);
    assert.equal(blobs.get("empty.gd"), "");
    assert.equal(blobs.get("no_nl.gd"), noNewline);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("sweep skips linesAt for short files and skips D4 preload when no unowned key exists", () => {
  const file = "sketches/core-loop/src/short.gd";
  const src = {
    [file]: 'var x := 1\nvar k := "enemy_killed"\n',
    "sketches/core-loop/src/core/event_kinds.gd": 'const K := ["enemy_killed"]\n',
  };
  let linesAtCalls = 0;
  let listSrcCalls = 0;
  const preloadCalls = [];

  const noKeysDiff = `+++ b/${file}\n@@ -0,0 +1,1 @@\n+var x := 1\n`;
  assert.deepEqual(
    sweep({
      base: "b",
      head: "h",
      read: (f) => src[f] ?? "",
      diff: noKeysDiff,
      listSrc: () => {
        listSrcCalls++;
        return Object.keys(src);
      },
      linesAt: () => {
        linesAtCalls++;
        return 0;
      },
      preload: (files) => preloadCalls.push(files),
    }),
    [],
  );
  assert.equal(linesAtCalls, 0);
  assert.equal(listSrcCalls, 0);
  assert.deepEqual(preloadCalls, []);

  const ownedOnlyDiff = `+++ b/${file}\n@@ -0,0 +2,1 @@\n+var k := "enemy_killed"\n`;
  assert.deepEqual(
    sweep({
      base: "b",
      head: "h",
      read: (f) => src[f] ?? "",
      diff: ownedOnlyDiff,
      listSrc: () => {
        listSrcCalls++;
        return Object.keys(src);
      },
      linesAt: () => {
        linesAtCalls++;
        return 0;
      },
      preload: (files) => preloadCalls.push(files),
    }),
    [],
  );
  assert.equal(linesAtCalls, 0);
  assert.equal(listSrcCalls, 0);
  assert.deepEqual(preloadCalls, []);
});

test("sweep checks linesAt for giant files and lazily preloads allSrc for unowned D4 keys", () => {
  const giant = "sketches/core-loop/src/giant.gd";
  const giantText = `${"var pad := 1\n".repeat(1550)}var a := "first_key"\nvar b := "second_key"\n`;
  const src = {
    [giant]: giantText,
    "sketches/core-loop/src/b.gd": 'var pair := "first_key"second_key"\n',
    "sketches/core-loop/src/c.gd": 'var x := "first_key"\nvar y := "second_key"\n',
  };
  const diff = `+++ b/${giant}\n@@ -0,0 +1551,2 @@\n+var a := "first_key"\n+var b := "second_key"\n`;
  const linesAtCalls = [];
  const preloadCalls = [];
  const findings = sweep({
    base: "base_ref",
    head: "head_ref",
    read: (f) => src[f] ?? "",
    diff,
    listSrc: () => Object.keys(src),
    linesAt: (ref, file) => {
      linesAtCalls.push([ref, file]);
      return 1400;
    },
    preload: (files, ref) => preloadCalls.push([ref ?? "head", files]),
  });
  assert.deepEqual(linesAtCalls, [["base_ref", giant]]);
  assert.deepEqual(preloadCalls, [["head", Object.keys(src)]]);
  assert.deepEqual(
    findings.map((f) => [f.rule, f.message.slice(0, 12)]),
    [
      ["D5", "1400 -> 1553"],
      ["D4", '"first_key" '],
      ["D4", '"second_key"'],
    ],
  );
});
