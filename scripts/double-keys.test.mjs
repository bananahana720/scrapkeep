import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { spawnSync } from "node:child_process";
import { REPO_ROOT } from "./lib/cli.mjs";
import { conflictMarks, doubleKeys } from "./double-keys.mjs";

const JOINED = `const ROWS := {
	"hook_went_slack": {"sound": "hook_slack", "priority": 1},  # "hook_went_slack": from one branch
	"rope_cut": {"sound": "snap", "priority": 2},
	"hook_went_slack": {"sound": "hook_slack", "priority": 1},
}
`;

test("a row that two branches both added is found with both its lines", () => {
  assert.deepEqual(doubleKeys(JOINED), [{ key: '"hook_went_slack"', line: 4, first: 2 }]);
});

test("the same key in two different dictionaries is no double", () => {
  assert.deepEqual(
    doubleKeys('const A := {"x": {"n": 1}, "y": {"n": 1}}\nconst B := {"x": 1}\n'),
    [],
  );
});

test("keys that are names, numbers or calls are compared whole", () => {
  assert.deepEqual(
    doubleKeys("var a := {Kind.HIT: 1, Kind.MISS: 2, Vector2i(0, 1): 3, Vector2i(1, 0): 4}"),
    [],
  );
  assert.equal(doubleKeys("var a := {Kind.HIT: 1, Kind.HIT: 2}").length, 1);
  assert.equal(doubleKeys("var a := {Vector2i(0, 1): 3, Vector2i(0, 1): 4}").length, 1);
});

test("colons and commas inside a value, a text or a function do not count as keys", () => {
  assert.deepEqual(
    doubleKeys('var a := {"x": "b: 1, b: 2", "y": [1, 1], "z": func(n: int): return n}'),
    [],
  );
  assert.equal(doubleKeys('var a := {\n"x": """two\nlines""",\n"x": 1}')[0].line, 4);
});

test("a conflict mark left in is found, a line of equal signs in a comment is not", () => {
  assert.deepEqual(
    conflictMarks("a\n<<<<<<< HEAD\nb\n=======\nc\n>>>>>>> other\n# =======\n"),
    [2, 4, 6],
  );
});

test("the command is red on a file with a planted double and green without it", () => {
  const folder = mkdtempSync(path.join(tmpdir(), "double-keys-"));
  try {
    const run = () =>
      spawnSync(process.execPath, [path.join(REPO_ROOT, "scripts/double-keys.mjs"), folder], {
        encoding: "utf8",
      });
    writeFileSync(path.join(folder, "rows.gd"), JOINED);
    const red = run();
    assert.equal(red.status, 1);
    assert.match(
      red.stdout,
      /rows\.gd:4 "hook_went_slack" stands in this dictionary already, at line 2/,
    );
    writeFileSync(path.join(folder, "rows.gd"), JOINED.replace(/\t"hook_went_slack".*\n\}/, "}"));
    assert.equal(run().status, 0);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});

test("braces in comments, strings and triple-quoted strings before a dictionary preserve exact lines", () => {
  const src = [
    "# { comment brace",
    'const S := "{ string brace"',
    'const M := """line3 {',
    "line4",
    'line5"""',
    "const D := {",
    '\t"a": 1,',
    '\t"b": 2,',
    '\t"a": 3,',
    "}",
  ].join("\n");
  assert.deepEqual(doubleKeys(src), [{ key: '"a"', line: 9, first: 7 }]);
});

test("nested dictionaries with duplicates in both inner and outer report exact line numbers", () => {
  const src = [
    "const OUTER := {",
    '\t"a": {',
    '\t\t"x": 1,',
    '\t\t"x": 2,',
    "\t},",
    '\t"a": 3,',
    "}",
  ].join("\n");
  assert.deepEqual(doubleKeys(src), [
    { key: '"x"', line: 4, first: 3 },
    { key: '"a"', line: 6, first: 2 },
  ]);
});
