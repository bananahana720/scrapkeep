import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  addedLines,
  blobLineCount,
  parseFuncs,
  passThroughs,
  quotedKeysIn,
  reachIns,
  report,
  stringKeys,
  sweep,
  wideSignatures,
} from "./deep-sweep.mjs";
import { gitCatFileBatch, gitExec, gitOptional, parseGitCatFileBatch } from "./lib/git.mjs";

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

test("gitCatFileBatch decodes multi-byte UTF-8 without desync, handles missing specs, and deduplicates stdin", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-catfile-"));
  try {
    gitExec(["init", "-q"], { cwd: tmp });
    gitExec(["config", "user.name", "test"], { cwd: tmp });
    gitExec(["config", "user.email", "test@example.invalid"], { cwd: tmp });

    const utf8Text = '# dash — dot · umlaut ü\nvar label := "a—b·cü"\n';
    const afterText = 'extends Node\nvar next_key = "ok"\n';
    const noNewlineText = "var single_line = 1";
    const crlfText = "line1\r\nline2\r\n";
    const doubleNewlineText = "line1\n\n";

    writeFileSync(path.join(tmp, "utf8.gd"), utf8Text);
    writeFileSync(path.join(tmp, "after.gd"), afterText);
    writeFileSync(path.join(tmp, "empty.gd"), "");
    writeFileSync(path.join(tmp, "no_nl.gd"), noNewlineText);
    writeFileSync(path.join(tmp, "crlf.gd"), crlfText);
    writeFileSync(path.join(tmp, "double_nl.gd"), doubleNewlineText);
    gitExec(["add", "."], { cwd: tmp });
    gitExec(["commit", "-q", "-m", "fixtures"], { cwd: tmp });

    const specs = [
      "HEAD:utf8.gd",
      "HEAD:missing_first.gd",
      "HEAD:after.gd",
      "HEAD:empty.gd",
      "HEAD:no_nl.gd",
      "HEAD:missing_second.gd",
      "HEAD:crlf.gd",
      "HEAD:double_nl.gd",
      "HEAD:utf8.gd",
    ];
    const blobs = gitCatFileBatch(specs, { cwd: tmp });
    assert.equal(blobs.get("HEAD:utf8.gd"), utf8Text);
    assert.equal(blobs.get("HEAD:missing_first.gd"), null);
    assert.equal(blobs.get("HEAD:after.gd"), afterText);
    assert.equal(blobs.get("HEAD:empty.gd"), "");
    assert.equal(blobs.get("HEAD:no_nl.gd"), noNewlineText);
    assert.equal(blobs.get("HEAD:missing_second.gd"), null);
    assert.equal(blobs.get("HEAD:crlf.gd"), crlfText);
    assert.equal(blobs.get("HEAD:double_nl.gd"), doubleNewlineText);

    for (const spec of [...new Set(specs)]) {
      const legacy = gitOptional(["show", spec], { cwd: tmp, trim: false });
      const legacyCount = legacy === null ? 0 : legacy.split("\n").length;
      assert.equal(blobLineCount(blobs.get(spec)), legacyCount, `line count parity for ${spec}`);
    }
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }

  let spawnCalls = 0;
  let capturedOpts = null;
  const mockBody = Buffer.from("—·ü\n", "utf8");
  const mockBuf = Buffer.concat([
    Buffer.from(`1111111111111111111111111111111111111111 blob ${mockBody.length}\n`, "utf8"),
    mockBody,
    Buffer.from("\nHEAD:nope.gd missing\n", "utf8"),
  ]);
  const deduped = gitCatFileBatch(["HEAD:a.gd", "HEAD:a.gd", "HEAD:nope.gd"], {
    spawn: (_cmd, _args, opts) => {
      spawnCalls++;
      capturedOpts = opts;
      return { status: 0, stdout: mockBuf, stderr: Buffer.alloc(0) };
    },
  });
  assert.equal(spawnCalls, 1);
  assert.equal(capturedOpts.encoding, undefined);
  assert.equal(capturedOpts.input, "HEAD:a.gd\nHEAD:nope.gd\n");
  assert.equal(deduped.get("HEAD:a.gd"), "—·ü\n");
  assert.equal(deduped.get("HEAD:nope.gd"), null);

  let emptySpawnCalls = 0;
  const emptyResult = gitCatFileBatch([], {
    spawn: () => {
      emptySpawnCalls++;
      return { status: 0, stdout: Buffer.alloc(0), stderr: Buffer.alloc(0) };
    },
  });
  assert.equal(emptySpawnCalls, 0);
  assert.equal(emptyResult.size, 0);

  assert.throws(
    () => parseGitCatFileBatch(Buffer.from("truncated-no-newline", "utf8"), ["HEAD:a.gd"]),
    /truncated header/,
  );
  assert.throws(
    () =>
      parseGitCatFileBatch(
        Buffer.from("1111111111111111111111111111111111111111 blob 99\nshort", "utf8"),
        ["HEAD:a.gd"],
      ),
    /truncated body/,
  );
});

test("sweep gates linesAt strictly behind GIANT_LINES", () => {
  const smallFile = "sketches/core-loop/src/small.gd";
  const smallSrc = { [smallFile]: "extends Node\nvar x = 1\n" };
  const smallDiff = `+++ b/${smallFile}\n@@ -0,0 +1,2 @@\n+extends Node\n+var x = 1\n`;
  let smallLinesAtCalls = 0;
  const smallPreloads = [];
  const smallFindings = sweep({
    base: "base-sha",
    head: "head-sha",
    read: (f) => smallSrc[f] ?? "",
    diff: smallDiff,
    listSrc: () => Object.keys(smallSrc),
    linesAt: () => {
      smallLinesAtCalls++;
      return 0;
    },
    preload: (ref, files) => smallPreloads.push({ ref, files }),
  });
  assert.equal(smallLinesAtCalls, 0);
  assert.equal(
    smallPreloads.some((p) => p.ref === "base-sha"),
    false,
  );
  assert.deepEqual(smallFindings, []);

  const giantFile = "sketches/core-loop/src/giant.gd";
  const giantBody = `${"var x = 1\n".repeat(1550)}`;
  const giantSrc = { [giantFile]: giantBody };
  const giantDiff = `+++ b/${giantFile}\n@@ -0,0 +1,1 @@\n+var x = 1\n`;
  const linesAtCalls = [];
  const giantPreloads = [];
  const giantFindings = sweep({
    base: "base-sha",
    head: "head-sha",
    read: (f) => giantSrc[f] ?? "",
    diff: giantDiff,
    listSrc: () => Object.keys(giantSrc),
    linesAt: (ref, file) => {
      linesAtCalls.push([ref, file]);
      return 1400;
    },
    preload: (ref, files) => giantPreloads.push({ ref, files }),
  });
  assert.deepEqual(linesAtCalls, [["base-sha", giantFile]]);
  assert.equal(
    giantPreloads.some((p) => p.ref === "base-sha" && p.files.includes(giantFile)),
    true,
  );
  assert.deepEqual(giantFindings, [
    {
      rule: "D5",
      path: giantFile,
      line: 1,
      message: "1400 -> 1551 lines; look for a module to split out",
    },
  ]);
});

test("sweep skips listSrc and allSrc preload lazily when no unowned string key exists", () => {
  const file = "sketches/core-loop/src/x.gd";
  const other = "sketches/core-loop/src/other.gd";
  const owner = "sketches/core-loop/src/core/event_kinds.gd";
  const src = {
    [file]: 'var k = "enemy_killed"\n',
    [other]: 'var o = "enemy_killed"\n',
    [owner]: 'const K := ["enemy_killed"]\n',
  };
  const diff = `+++ b/${file}\n@@ -0,0 +1,1 @@\n+var k = "enemy_killed"\n`;
  let listSrcCalls = 0;
  const preloads = [];
  const reads = [];
  const findings = sweep({
    base: "b",
    head: "h",
    read: (f) => {
      reads.push(f);
      return src[f] ?? "";
    },
    diff,
    listSrc: () => {
      listSrcCalls++;
      return Object.keys(src);
    },
    linesAt: () => 0,
    preload: (ref, files) => preloads.push({ ref, files }),
  });
  assert.deepEqual(findings, []);
  assert.equal(listSrcCalls, 0);
  assert.deepEqual(preloads, [{ ref: "h", files: [file, owner] }]);
  assert.equal(reads.includes(other), false);

  const leakSrc = {
    ...src,
    [file]: 'var k = "unowned_key"\n',
    "sketches/core-loop/src/y.gd": 'var y = "prefix"unowned_key"suffix"\n',
    "sketches/core-loop/src/z.gd": 'var z = ""unowned_key""\n',
  };
  const leakDiff = `+++ b/${file}\n@@ -0,0 +1,1 @@\n+var k = "unowned_key"\n`;
  let leakListCalls = 0;
  const leakPreloads = [];
  const leakFindings = sweep({
    base: "b",
    head: "h",
    read: (f) => leakSrc[f] ?? "",
    diff: leakDiff,
    listSrc: () => {
      leakListCalls++;
      return Object.keys(leakSrc);
    },
    linesAt: () => 0,
    preload: (ref, files) => leakPreloads.push({ ref, files }),
  });
  assert.equal(leakListCalls, 1);
  assert.equal(leakPreloads.length, 2);
  assert.deepEqual(leakPreloads[1], { ref: "h", files: Object.keys(leakSrc) });
  assert.equal(leakFindings.length, 1);
  assert.equal(leakFindings[0].rule, "D4");
  assert.match(leakFindings[0].message, /"unowned_key" is spelled in 3 src files/);
});

test("quotedKeysIn matches adjacent quotes identically to String.includes", () => {
  const keys = new Set(["run_seed", "stage_index"]);
  assert.deepEqual([...quotedKeysIn('foo "a"run_seed"b" bar', keys)], ["run_seed"]);
  assert.deepEqual([...quotedKeysIn('""run_seed""', keys)], ["run_seed"]);
  assert.deepEqual([...quotedKeysIn('"run_seed"stage_index"', keys)].sort(), [
    "run_seed",
    "stage_index",
  ]);
  assert.deepEqual([...quotedKeysIn('var s = "\\"run_seed\\""', keys)], []);
  assert.deepEqual([...quotedKeysIn('var s = "\\"run_seed"', keys)], ["run_seed"]);
});
