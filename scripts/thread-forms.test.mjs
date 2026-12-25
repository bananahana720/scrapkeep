import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import test from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import { sketchSources } from "./source-names.mjs";
import { lintThreadForms } from "./thread-forms.mjs";

const sketch = path.join(REPO_ROOT, "sketches", "core-loop");
const real = (rel) => readFileSync(path.join(sketch, rel), "utf8");

function found(scripts) {
  const texts = Object.fromEntries(
    Object.entries(scripts).map(([rel, lines]) => [rel, lines.join("\n")]),
  );
  return lintThreadForms(Object.keys(texts), (rel) => texts[rel]).map(
    ({ rel, line, message }) => `${rel}:${line} ${message.split(" on a thread")[0].split(";")[0]}`,
  );
}

const onThread = (...body) => ({
  "src/a.gd": [
    "var field: Object",
    "const SIDE := 8",
    "func go() -> void:",
    "\tWorkerThreadPool.add_group_task(_work, 4)",
    "func _work(i: int) -> void:",
    ...body.map((line) => `\t${line}`),
  ],
});
const forms = (...body) => found(onThread(...body)).map((item) => item.replace(/^\S+ /, ""));

test("a null test on an object is named, whatever type the object declares", () => {
  assert.deepEqual(forms("if field != null:", "\tpass"), ["compares with null"]);
  assert.deepEqual(forms("return null == field"), ["compares with null"]);
  assert.deepEqual(forms("if not field:", "\tpass"), ["negates an object"]);
  assert.deepEqual(
    forms(
      "if is_instance_valid(field) and not is_instance_valid(field):",
      "\tpass",
      "if field:",
      "\tpass",
      "return typeof(field) == TYPE_NIL",
      'print("field != null") # field != null',
    ),
    [],
  );
});

test("each whole-number division and remainder is named, and no other division", () => {
  assert.deepEqual(found(onThread("var x := i % SIDE", "var z := i / SIDE")), [
    "src/a.gd:6 takes a whole-number remainder",
    "src/a.gd:7 divides whole numbers",
  ]);
  assert.deepEqual(
    forms("var cells: PackedInt32Array", "var k := cells[i]", "return (k + 1) % cells.size()"),
    ["takes a whole-number remainder"],
  );
  assert.deepEqual(
    forms(
      "var x := posmod(i, SIDE)",
      "var z := floori(float(i) / SIDE)",
      "var half := i >> 1",
      "var odd := i & 1",
      "var part := i / 2.0",
      "const QUARTER := SIDE / 4",
      'var text := "%d of %d" % [i, SIDE]',
    ),
    [],
  );
});

test("a sum or comparison on a raw Dictionary field is named until the field gets a type", () => {
  assert.deepEqual(forms("var row := {}", 'if row["kind"] == "rock":', "\tpass"), [
    "computes with a raw Dictionary field",
  ]);
  assert.deepEqual(forms("var row := {}", 'var at: float = 2.0 * row["x"]'), [
    "computes with a raw Dictionary field",
  ]);
  assert.deepEqual(forms("var row := {}", 'match row["kind"]:', '\t"rock":', "\t\tpass"), [
    "matches on a raw Dictionary field",
  ]);
  assert.deepEqual(
    forms(
      "var row := {}",
      'if String(row["kind"]) == "rock":',
      "\tpass",
      'var at := 2.0 * float(row["x"])',
      'var here := (row["at"] as Vector2) + Vector2.ONE',
      'var kind: String = row["kind"]',
      'return [1] + ["text"]',
    ),
    [],
  );
});

test("the same line on the main thread is nobody's concern", () => {
  assert.deepEqual(
    found({
      "src/a.gd": ["var field: Object", "func go() -> void:", "\tif field != null:", "\t\tpass"],
    }),
    [],
  );
});

test("the check follows calls into other scripts, bound functions, lambdas and lists of jobs", () => {
  const other = [
    "class_name Other",
    "static func shape(at: Object) -> bool:",
    "\treturn at != null",
  ];
  const named = ["src/b.gd:3 compares with null"];
  const start = (...lines) =>
    found({
      "src/a.gd": ['const B := preload("res://src/b.gd")', "func go() -> void:", ...lines],
      "src/b.gd": other,
    });
  assert.deepEqual(start("\tWorkerThreadPool.add_task(B.shape.bind(self))"), named);
  assert.deepEqual(start("\tWorkerThreadPool.add_task(func(): Other.shape(self), true)"), named);
  assert.deepEqual(
    start(
      "\tvar work := func() -> void:",
      "\t\tB.shape(self)",
      "\tWorkerThreadPool.add_task(work)",
    ),
    named,
  );
  assert.deepEqual(
    start(
      "\tvar jobs := []",
      "\tjobs.append(B.shape.bind(self))",
      "\tWorkerThreadPool.add_group_task(_one.bind(jobs), 1)",
      "func _one(i: int, jobs: Array) -> void:",
      "\tjobs[i].call()",
    ),
    named,
  );
  assert.deepEqual(start("\tvar job := pick()", "\tWorkerThreadPool.add_task(job)"), [
    "src/a.gd:4 starts a thread on something this check cannot follow",
  ]);
});

test("a call through two dots is followed, and stays in the calling script when that has such a method", () => {
  const scripts = {
    "src/a.gd": [
      "func go(state: State) -> void:",
      "\tWorkerThreadPool.add_task(_load.bind(state))",
      "static func _load(state: State) -> void:",
      "\tstate.surface.load_park(state.id)",
      "\tstate.ground.height_at(1.0)",
      "class Copy:",
      "\tfunc height_at(x: float) -> float:",
      "\t\treturn x",
    ],
    "src/b.gd": [
      "var works: Texture",
      "func load_park(id: String) -> void:",
      "\tif works != null:",
      "\t\tpass",
      "func height_at(x: float) -> float:",
      "\treturn x if works != null else 0.0",
    ],
  };
  assert.deepEqual(found(scripts), ["src/b.gd:3 compares with null"]);
});

test("a function handed to whoever starts the task is followed", () => {
  const handed = (call) =>
    found({
      "src/a.gd": [
        'const B := preload("res://src/b.gd")',
        "func go() -> void:",
        call,
        "func request_build(job) -> void:",
        "\tWorkerThreadPool.add_task(func(): _work(job))",
        "func _work(job) -> void:",
        "\t(job as Callable).call()",
      ],
      "src/b.gd": ["static func shape(at: Object) -> bool:", "\treturn at != null"],
    });
  assert.deepEqual(handed("\trequest_build(B.shape.bind(self))"), [
    "src/b.gd:2 compares with null",
  ]);
  assert.deepEqual(handed("\trequest_build(B.shape(self))"), []);
});

test("a lock all threads share covers what it calls, a lock per object does not", () => {
  const locked = (lock) =>
    found({
      "src/a.gd": [
        lock,
        "func go() -> void:",
        "\tWorkerThreadPool.add_group_task(_work, 4)",
        "func _work(i: int) -> void:",
        "\t_gate.lock()",
        "\t_check(i)",
        "\t_gate.unlock()",
        "func _check(i) -> bool:",
        "\treturn i != null",
      ],
    });
  assert.deepEqual(locked("static var _gate := Mutex.new()"), []);
  assert.deepEqual(locked("var _gate := Mutex.new()"), ["src/a.gd:9 compares with null"]);
});

test("a look-up with a raw Dictionary field is named, going through one is not", () => {
  assert.deepEqual(
    forms("var row := {}", "var list := [row]", 'if "tall" in row["tags"] or row["kind"] in list:'),
    ["looks something up with a raw Dictionary field"],
  );
  assert.deepEqual(
    forms(
      "var row := {}",
      'for tag: String in row["tags"]:',
      '\tif (row["tags"] as Array).has(tag) or String(row["kind"]) in ["a", "b"]:',
      "\t\tpass",
    ),
    [],
  );
});

test("the check follows a call on a new object and a Thread of its own", () => {
  const made = (start) =>
    found({
      "src/a.gd": [
        'const B := preload("res://src/b.gd")',
        "var reader: Thread",
        "func go() -> void:",
        start,
        "func _work() -> void:",
        "\tB.new().carve(self)",
        ...["c", "d", "e"].flatMap((name) => [
          `class ${name}:`,
          "\tfunc carve() -> void:",
          "\t\tpass",
        ]),
      ],
      "src/b.gd": ["func carve(at: Object) -> bool:", "\treturn at != null"],
    });
  const named = ["src/b.gd:2 compares with null"];
  assert.deepEqual(made("\tWorkerThreadPool.add_task(_work)"), named);
  assert.deepEqual(made("\treader.start(_work)"), named);
  assert.deepEqual(made("\tother.start(_work)"), []);
});

for (const [rel, safe, unsafe] of [
  ["src/world/scatter.gd", "if not is_instance_valid(field):", "if field == null:"],
  ["src/combat/sector_carver.gd", "if typeof(faces) != TYPE_NIL:", "if faces != null:"],
  [
    "src/presentation/park_props.gd",
    '(inst["tags"] as Array).has("tall")',
    '"tall" in inst["tags"]',
  ],
  ["src/world/terrain.gd", "if is_instance_valid(read[n])", "if read[n] != null"],
])
  test(`${unsafe} is named when it comes back to the real ${path.basename(rel)}`, () => {
    const text = real(rel);
    assert.equal(text.split(safe).length, 2);
    const line = text.slice(0, text.indexOf(safe)).split("\n").length;
    const at = (source) =>
      lintThreadForms(sketchSources(sketch), (name) => (name === rel ? source : real(name))).filter(
        (item) => item.rel === rel && item.line === line,
      );
    assert.deepEqual(at(text), []);
    assert.equal(at(text.replace(safe, unsafe)).length, 1);
  });
