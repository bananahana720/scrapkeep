import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import {
  addedByHand,
  findUnused,
  partFindings,
  shrunkList,
  unusedFindings,
} from "./unused-names.mjs";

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
    ["tools/a.py", 'read("a.gd", "grab")\n'],
  ])
    assert.deepEqual(names(src, { [rel]: text }), [], text);
  assert.deepEqual(names(src, { "tests/a_test.gd": '\tprint("a") # grab\n' }), ["grab"]);
  assert.deepEqual(names(src, { "tools/a.py": "grab(cube)\n" }), ["grab"]);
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
  assert.deepEqual([red.rule, red.line, more], ["L75", 9, []]);
  assert.match(red.message, /^fresh: nothing uses it/);
  assert.deepEqual(
    unusedFindings([fresh], listed).map((item) => item.rule),
    ["L75", "BASELINE"],
  );
  assert.deepEqual(shrunkList([...now, fresh], listed), listed);
  assert.deepEqual(shrunkList([fresh], listed), {});
});

test("a name put together from a piece and a data row is used", () => {
  const src = {
    "src/a.gd":
      "func _build_shrine() -> void:\n\tpass\nfunc wash_row() -> void:\n\tpass\nfunc _built() -> void:\n\tpass\n",
  };
  assert.deepEqual(names(src), ["_build_shrine", "wash_row", "_built"]);
  const calls = [
    '\tCallable(self, "_build_" + String(b)).bind(1)\n\tcall(kind + "_row")\n',
    '\tcall("_build_%s" % b)\n\tcall(kind + "_row")\n',
  ];
  for (const text of calls) {
    assert.deepEqual(names({ ...src, "src/b.gd": text }), ["_built"], text);
    assert.deepEqual(names(src, { "tests/b_test.gd": text }), ["_built"], text);
  }
});

test("a write that does something else is no lead", () => {
  for (const text of [
    "var vol := 1.0: set = _set_vol\nfunc _ready() -> void:\n\tvol = 3.0\nfunc _set_vol(v: float) -> void:\n\tprint(v)\n",
    "@onready var box: ItemList = $Box\nfunc _ready() -> void:\n\tbox.clear()\n",
    "var out: Array = Registry.rows\nfunc _ready() -> void:\n\tout.append(1)\n",
    "var out: Array = []\nfunc _ready() -> void:\n\tout = Registry.rows\n\tout.append(1)\n",
  ])
    assert.deepEqual(names({ "src/a.gd": text }), [], text);
  const buys =
    "var last := {}\nfunc buy() -> void:\n\tlast = pay()\nfunc _ready() -> void:\n\tbuy()\nfunc pay() -> void:\n\tprint(1)\n";
  assert.deepEqual(names({ "src/a.gd": buys }), ["last"]);
  const limits = buys
    .replace("pay()\nfunc _r", "clampf(1.0, 0.0, 2.0)\nfunc _r")
    .replace("func pay() -> void:\n\tprint(1)\n", "");
  assert.deepEqual(names({ "src/a.gd": limits }).sort(), ["buy", "last"]);
});

test("a reason may run over two lines or stand above an annotation", () => {
  const src = {
    "src/a.gd":
      "# quirk: unused: holds the\n# picture in memory\nvar held := 1\n# quirk: unused: read by the editor\n@export\nvar shown := 1\nvar bare := 1\n",
  };
  assert.deepEqual(names(src), ["bare"]);
});

test("a name the trunk's list does not hold is red; one that moved with its file is not", () => {
  const before = { "src/a.gd": ["old", "gone"] };
  assert.deepEqual(addedByHand({ "src/b.gd": ["old"] }, before), []);
  const [red] = addedByHand({ "src/a.gd": ["old", "sneaked"] }, before);
  assert.deepEqual([red.rule, red.message.split(" ")[0]], ["L75", "sneaked"]);
});

test("a script that asks itself for a name it works out keeps its own", () => {
  const own = "func _tip() -> void:\n\tpass\nvar left := 1\n";
  const other = { "src/b.gd": "func _lost() -> void:\n\tpass\n" };
  for (const [ask, left] of [
    ['\tcall("_" + kind)\n', ["left"]],
    ['\tcall("_%s" % kind)\n', ["left"]],
    ["\tself.call_deferred(kind)\n", ["left"]],
    ["\tCallable(self, kind).call()\n", ["left"]],
    ["\tprint(get(kind))\n", ["_tip"]],
    ["\tpass # call(kind)\nvar by := 1:\n\tset(value):\n\t\tprint(by)\n", ["by", "_tip", "left"]],
    ['\tcall("print_it", kind)\n\tbox.call(kind)\n', ["_tip", "left"]],
  ]) {
    const src = { "src/a.gd": `func _ready() -> void:\n${ask}${own}`, ...other };
    assert.deepEqual(names(src), [...left, "_lost"], ask);
  }
});

test("a function that writes another object's property is no lead", () => {
  const src = {
    "src/a.gd":
      'var text := ""\nfunc paint(l: Label) -> void:\n\tl.text = "x"\nfunc _ready() -> void:\n\tpaint($L)\n',
  };
  assert.deepEqual(names(src), ["text"]);
});

test("the whole lint and the line of its own say the same: unused names, and names put on the list by hand", () => {
  const unused = [{ rel: "src/a.gd", name: "idle", line: 3, why: "nothing uses it" }];
  const listed = { "src/b.gd": ["sneaked"] };
  const rows = (trunkList) =>
    partFindings({ unused, trunkList }, listed).map(({ rule, rel }) => `${rule} ${rel}`);
  assert.deepEqual(rows(null), ["L75 src/a.gd", "BASELINE src/b.gd"]);
  assert.deepEqual(rows({}), ["L75 src/a.gd", "BASELINE src/b.gd", "L75 src/b.gd"]);
});

test("the line of its own fails on an unused name and passes without one", () => {
  const root = mkdtempSync(path.join(tmpdir(), "unused-names-"));
  try {
    const src = path.join(root, "sketches/core-loop/src");
    mkdirSync(src, { recursive: true });
    for (const file of ["project.godot", "main.tscn"])
      writeFileSync(path.join(src, "..", file), "");
    const run = (text) => {
      writeFileSync(path.join(src, "a.gd"), text);
      const script = path.join(import.meta.dirname, "unused-names.mjs");
      const { status, stdout } = spawnSync(process.execPath, [script, root], { encoding: "utf8" });
      return [status, /src\/a\.gd:\d+ (\w+): /.exec(stdout)?.[1]];
    };
    assert.deepEqual(run("class_name A\nvar idle := 1\n"), [1, "idle"]);
    assert.deepEqual(run("class_name A\n"), [0, undefined]);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
