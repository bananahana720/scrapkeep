import test from "node:test";
import assert from "node:assert/strict";
import { findUnused, shrunkList, unusedFindings } from "./unused-names.mjs";

const found = (src, elsewhere = {}) =>
  findUnused({
    srcFiles: Object.entries(src).map(([rel, text]) => ({ rel, text })),
    otherFiles: Object.entries(elsewhere).map(([rel, text]) => ({ rel, text })),
  });
const names = (...args) => found(...args).map(({ name }) => name);

test("a function, constant, variable, signal or enum written once is a lead", () => {
  const src = {
    "src/a.gd":
      "class_name A\nconst LONE := 1\nsignal rang\nenum Kind { ONE }\n@export var idle := 2\nstatic func lost() -> int:\n\treturn lost()\n",
  };
  assert.deepEqual(names(src), ["LONE", "rang", "Kind", "idle", "lost"]);
  assert.deepEqual(found(src)[4], {
    rel: "src/a.gd",
    name: "lost",
    line: 6,
    why: "nothing uses it",
  });
});

test("a call, a string, a test, a scene and a script are uses; a comment is not", () => {
  const src = { "src/a.gd": "# grab\nfunc grab() -> void:\n\tpass\n" };
  assert.deepEqual(names(src), ["grab"]);
  for (const [rel, text] of [
    ["src/b.gd", "func _ready() -> void:\n\tgrab()\n"],
    ["src/b.gd", 'func _ready() -> void:\n\tcall("grab")\n'],
    ["src/b.gd", 'func _ready() -> void:\n\tprint("# 1\\ngrab")\n'],
  ])
    assert.deepEqual(names({ ...src, [rel]: text }), [], text);
  for (const [rel, text] of [
    ["tests/a_test.gd", "\ta.grab()\n"],
    ["assets/a.tscn", '[connection method="grab"]\n'],
    ["scripts/a.mjs", 'read("grab");\n'],
  ])
    assert.deepEqual(names(src, { [rel]: text }), [], text);
  assert.deepEqual(names(src, { "tests/a_test.gd": '\tprint("a") # grab\n' }), ["grab"]);
});

test("a name that only another lead uses is a lead too", () => {
  const src = { "src/a.gd": "const BASE := 1\nconst MORE := [BASE]\nconst USED := 2\n" };
  assert.deepEqual(names(src, { "tests/a_test.gd": "\tA.USED\n" }).sort(), ["BASE", "MORE"]);
  assert.deepEqual(names(src, { "tests/a_test.gd": "\tA.MORE + A.USED\n" }), []);
});

test("a variable that is written and never read is a lead, with the function that writes it", () => {
  const src = {
    "src/a.gd":
      "var heat := 0.0\nvar log: Array = []\nfunc warm(x: float) -> void:\n\theat = x\nfunc _ready() -> void:\n\twarm(1.0)\n\tself.heat += 2.0\n\tlog.append(1)\n",
  };
  assert.deepEqual(names(src).sort(), ["heat", "log", "warm"]);
  for (const read of ["\tif a.heat == 1.0:\n", "\tprint(a.heat)\n", '\ta.get("heat")\n'])
    assert.deepEqual(names(src, { "tests/a_test.gd": read }), ["log"], read);
});

test("what the engine calls is no lead, nor what says why it stays", () => {
  const src = {
    "src/a.gd":
      "func _ready() -> void:\n\tpass\n# quirk: unused: holds the picture in memory\nvar held := 1\nvar kept := 1 # quirk: unused: the same\nvar after := 1\n# quirk: unused:\nvar bare := 1\n",
  };
  assert.deepEqual(names(src), ["after", "bare"]);
});

test("a new name is red, a listed one is not, and the list only shrinks", () => {
  const now = [{ rel: "src/a.gd", name: "old", line: 3, why: "nothing uses it" }];
  const fresh = { rel: "src/a.gd", name: "fresh", line: 9, why: "nothing uses it" };
  const listed = { "src/a.gd": ["old"] };
  assert.deepEqual(unusedFindings(now, listed), []);
  const [red, ...more] = unusedFindings([...now, fresh], listed);
  assert.deepEqual([red.rule, red.line, more], ["L74", 9, []]);
  assert.match(red.message, /^fresh: nothing uses it/);
  assert.deepEqual(
    unusedFindings([fresh], listed).map((item) => item.rule),
    ["L74", "BASELINE"],
  );
  assert.deepEqual(shrunkList([...now, fresh], listed), listed);
  assert.deepEqual(shrunkList([fresh], listed), {});
});
