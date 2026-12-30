import assert from "node:assert/strict";
import { test } from "node:test";
import { oldMapStarts, rawWordFilters } from "./old-maps.mjs";
import { applyBaseline, lintL61 } from "./sketch-lint.mjs";

const HEAD = 'extends SceneTree\nconst Game := preload("res://src/game.gd")\n';
const starting = (...body) =>
  `${HEAD}var _game\nfunc _initialize() -> void:\n\t${body.join("\n\t")}\n`;
const game = (rel, ...body) => ({ rel, text: starting(...body) });
const reds = (...files) => oldMapStarts(files).map(({ rel, line }) => `${rel}:${line}`);
const NEW = "_game = Game.new()";
const ADD = "root.add_child(_game)";

test("a new test that names no table is red", () => {
  assert.deepEqual(reds(game("tests/a_test.gd", NEW, "_game.test_mode = true", ADD)), [
    "tests/a_test.gd:5",
  ]);
});

test("a test that names the park is green", () => {
  assert.deepEqual(reds(game("tests/a_test.gd", NEW, '_game.table = "park"', ADD)), []);
  assert.deepEqual(reds(game("tests/a_test.gd", NEW, '_game.set("table", "park")', ADD)), []);
  assert.deepEqual(reds(game("tests/a_test.gd", 'var g := Game.new(); g.table = "park"')), []);
});

test("an old map by name counts like no name", () => {
  for (const old of [
    '"default"',
    '"alpha"',
    '"slice"',
    '""',
    "null",
    "StageDefs",
    "Defs.AlphaDefs",
  ])
    assert.equal(reds(game("tests/a_test.gd", NEW, `_game.table = ${old}`)).length, 1, old);
});

test("a table passed in by the caller is green", () => {
  assert.deepEqual(reds(game("tests/a_test.gd", NEW, "_game.table = _table()")), []);
  assert.deepEqual(reds(game("tests/a_test.gd", NEW, "_game.table = table")), []);
});

test("a one-line reason is green, and an empty one is not", () => {
  assert.deepEqual(
    reds(game("tests/a_test.gd", "# old map: reads the three rows of the slice", NEW)),
    [],
  );
  assert.deepEqual(
    reds(game("tests/a_test.gd", `${NEW} # old map: reads the rows of the slice`)),
    [],
  );
  assert.equal(reds(game("tests/a_test.gd", "# old map:", NEW)).length, 1);
});

test("each start is judged by its own table", () => {
  const two = game("tests/a_test.gd", NEW, '_game.table = "park"', ADD, NEW, ADD);
  assert.deepEqual(reds(two), ["tests/a_test.gd:8"]);
  const other = game("tests/a_test.gd", NEW, "var b := Game.new()", 'b.table = "park"');
  assert.deepEqual(reds(other), ["tests/a_test.gd:5"]);
});

test("a game of its own class counts, one with a ground of its own does not", () => {
  const made = (body) => ({
    rel: "tests/a_test.gd",
    text: `${HEAD}class Mine extends Game:\n${body}\n\nfunc _initialize() -> void:\n\tvar g := Mine.new()\n`,
  });
  assert.equal(reds(made("\tvar x := 1")).length, 1);
  assert.equal(reds(made("\tfunc _chosen_table():\n\t\treturn YardTable")).length, 0);
});

const CHILD = game("tests/child_test.gd", NEW, ADD);
const launcher = (rel, args) => ({
  rel,
  text: `extends SceneTree\nfunc _initialize() -> void:\n\tChildRuns.run([{"script": "res://tests/child_test.gd", "args": [${args}]}], 30.0)\n`,
});

test("a child process started without a table is red, also through a parent test", () => {
  const own = "tests/child_test.gd:5";
  assert.deepEqual(reds(CHILD, launcher("tests/b_test.gd", '"--child"')), [
    own,
    "tests/b_test.gd:3",
  ]);
  assert.deepEqual(reds(CHILD, launcher("tests/b_test.gd", '"--table=park"')), [own]);
  assert.deepEqual(reds(CHILD, launcher("tests/b_test.gd", '"--table=alpha"')), [
    own,
    "tests/b_test.gd:3",
  ]);
  const heir = { rel: "tests/c_test.gd", text: 'extends "res://tests/child_test.gd"\n' };
  assert.deepEqual(reds(CHILD, heir), [own, "tests/c_test.gd:1"]);
  const script = {
    rel: "scripts/x.mjs",
    text: 'run(["--script", "res://tests/child_test.gd"]);\n',
  };
  assert.deepEqual(reds(CHILD, script), [own, "scripts/x.mjs:1"]);
});

test("the list of today's old maps may only shrink", () => {
  const check = (files, listed) =>
    applyBaseline(lintL61(files, "s"), { L61: listed }, () => true).map(({ rule }) => rule);
  const one = game("tests/a_test.gd", NEW, ADD);
  const two = game("tests/a_test.gd", NEW, ADD, NEW, ADD);
  assert.deepEqual(check([one], { "s/tests/a_test.gd": 1 }), []);
  assert.deepEqual(check([two], { "s/tests/a_test.gd": 1 }), ["L61", "L61"]);
  assert.deepEqual(check([one], { "s/tests/a_test.gd": 2 }), ["BASELINE"]);
  const mended = game("tests/a_test.gd", NEW, '_game.table = "park"');
  assert.deepEqual(check([mended], { "s/tests/a_test.gd": 1 }), ["BASELINE"]);
});

test("a test that takes the game's word for one of its parts is red", () => {
  const raw = "OS.get_cmdline_user_args()";
  assert.deepEqual(
    rawWordFilters(`var parts := ${raw}\nif parts.is_empty() or "a" in parts:`),
    [2],
  );
  assert.deepEqual(
    rawWordFilters(`var parts: PackedStringArray = ${raw}\nif parts.size() == 0:`),
    [2],
  );
  assert.deepEqual(rawWordFilters(`if ${raw}.is_empty():`), [1]);
});

test("a test that asks for its own words, or for a flag, is green", () => {
  assert.deepEqual(rawWordFilters("var parts := T.own_words()\nif parts.is_empty():"), []);
  assert.deepEqual(
    rawWordFilters('var args := OS.get_cmdline_user_args()\nif "--child" in args:'),
    [],
  );
  assert.deepEqual(rawWordFilters("# if OS.get_cmdline_user_args().is_empty():"), []);
});

test("a game is known by its name however far the name stands from it", () => {
  const far = `const Game :=${" ".repeat(300)}preload("res://src/game.gd")\nvar g = Game.new()\n`;
  assert.deepEqual(reds({ rel: "tests/a_test.gd", text: far }), ["tests/a_test.gd:2"]);
});

test("a cyclic extends chain settles cleanly with memoization alongside valid chains", () => {
  const cycleA = { rel: "tests/cycle_a.gd", text: 'extends "res://tests/cycle_b.gd"\n' };
  const cycleB = { rel: "tests/cycle_b.gd", text: 'extends "res://tests/cycle_a.gd"\n' };
  const tail = { rel: "tests/cycle_tail.gd", text: 'extends "res://tests/cycle_a.gd"\n' };
  const callsCycle = {
    rel: "scripts/call_cycle.mjs",
    text: 'run(["--script", "res://tests/cycle_tail.gd"]);\nrun(["--script", "res://tests/cycle_a.gd"]);\n',
  };
  assert.deepEqual(reds(cycleA, cycleB, tail, callsCycle), []);

  const heir = { rel: "tests/heir_test.gd", text: 'extends "res://tests/child_test.gd"\n' };
  const callsHeir = {
    rel: "scripts/call_heir.mjs",
    text: 'run(["--script", "res://tests/heir_test.gd"]);\nrun(["--script", "res://tests/cycle_b.gd"]);\n',
  };
  assert.deepEqual(reds(cycleA, cycleB, CHILD, heir, callsHeir), [
    "tests/child_test.gd:5",
    "tests/heir_test.gd:1",
    "scripts/call_heir.mjs:1",
  ]);
});
