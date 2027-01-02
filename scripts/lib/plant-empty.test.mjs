import assert from "node:assert/strict";
import test from "node:test";
import { addedFunctions, blankOf, emptied, plantEmpty } from "./plant-empty.mjs";

const rig = "src/rig.gd";
const old = "func turn() -> void:\n\tspin()\n";
const now = `${old}\n\nstatic func speed_of(a: Dictionary = {}) -> float: # fast\n\treturn 2.0\n\n\nfunc hidden():\n\tpass\n`;

test("only functions the change adds are asked, those the test calls first", () => {
  const found = addedFunctions(
    [
      { file: "src/other.gd", old: "", now: "func speed_of():\n\tpass\n" },
      { file: rig, old, now },
    ],
    'const Rig := preload("res://src/rig.gd")\n# hidden() is not called\ncheck(Rig.speed_of() > 1.0)',
  );
  assert.deepEqual(
    found.map(({ name, isNamed }) => [name, isNamed]),
    [
      ["speed_of", true],
      ["speed_of", false],
      ["hidden", false],
    ],
  );
  assert.deepEqual(addedFunctions([{ file: "a.json", old: "", now }], ""), []);
});

test("an emptied function gives back the blank of its type and loads", () => {
  assert.match(
    emptied(rig, now, "speed_of"),
    /-> float: # fast\n\tif true:\n\t\treturn 0\.0\n\treturn 2\.0/,
  );
  assert.equal(blankOf("Array[Vector2]"), " []");
  assert.equal(blankOf("PackedVector2Array"), " PackedVector2Array()");
  assert.equal(blankOf("EnemyBase"), " null");
  assert.equal(blankOf("void"), "");
  const tool = "export function a(\n  b,\n  { c = 1 } = {},\n) {\n  return b;\n}\n";
  assert.match(emptied("a.mjs", tool, "a"), /\) \{\n {2}return;\n {2}return b;/);
  const tsTool =
    "export function format<T>(\n  x: T,\n): { readonly value: T } {\n  return { value: x };\n}\n";
  assert.match(emptied("a.ts", tsTool, "format"), /: \{ readonly value: T \} \{\n {2}return;/);
  assert.deepEqual(
    addedFunctions(
      [{ file: "scripts/lib/a.ts", old: "", now: tsTool }],
      'import { format } from "./a.ts"; format(1);',
    ),
    [{ file: "scripts/lib/a.ts", name: "format", isNamed: true }],
  );
});

const go = async (runs, functions = [{ name: "a", isNamed: true }]) => {
  let isPlanted = false;
  const answer = await plantEmpty("t", functions, {
    log: () => {},
    plant: () => {
      isPlanted = true;
      return () => (isPlanted = false);
    },
    runOne: async () => runs.shift(),
  });
  assert.equal(isPlanted, false);
  return answer;
};

test("a check that misses the fault is deaf, a script that does not load says nothing", async () => {
  const two = [
    { name: "a", isNamed: true },
    { name: "b", isNamed: false },
  ];
  assert.equal(await go([{ ok: false }]), "red");
  assert.equal(await go([{ ok: true }]), "deaf");
  assert.equal(await go([{ ok: true }, { ok: false }], two), "red");
  assert.equal(await go([{ ok: false, output: "Parse Error: x" }]), "none");
  assert.equal(await go([{ ok: false, timedOut: true }]), "none");
  assert.equal(await go([{ ok: true }], [two[1]]), "none");
  const four = ["first", "setUp", "warm", "last"].map((name) => ({ name, isNamed: true }));
  const green = () => [{ ok: true }, { ok: true }, { ok: true }, { ok: true }];
  assert.equal(await go(green(), four), "none");
  assert.equal(await go(green(), four.slice(1)), "deaf");
});
