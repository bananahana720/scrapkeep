import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import {
  allStalePlants,
  judgePlantRun,
  parsePlantDirectives,
  stalePlants,
  unreadPlants,
} from "./plant-lines.mjs";

const read = (line) => parsePlantDirectives(line)[0];

test("a PLANT line gives its arguments and every check it names", () => {
  const source = [
    "extends SceneTree",
    "# PLANT --plant-deployed -> [W1-126 one disc seats at the committed centre]",
    "# PLANT --plant-bare",
    "# --planted is internal only",
    "# Plant a stopped ball first.",
    "const T := preload('res://tests/support/t.gd')",
  ].join("\r\n");
  assert.deepEqual(parsePlantDirectives(source), [
    {
      line: 2,
      args: ["--plant-deployed"],
      checks: ["W1-126 one disc seats at the committed centre"],
    },
    { line: 3, args: ["--plant-bare"], checks: [] },
  ]);
  const both = ["the rope creaks", "it stops a ball, twice"];
  for (const names of ["[A], [B]", "[A] [B]", "[A],[B]"])
    assert.deepEqual(
      read(`# PLANT --plant-dumb -> ${names.replace("A", both[0]).replace("B", both[1])}`).checks,
      both,
    );
  assert.deepEqual(read("# PLANT --case=won --plant-held -> [far ahead]").args, [
    "--case=won",
    "--plant-held",
  ]);
});

test("a remark may follow the names", () => {
  for (const remark of [
    ", nobody listens",
    ": every frame (60 Hz)",
    " : the cliff",
    " and more: x",
  ])
    assert.deepEqual(read(`# PLANT --plant-a -> [one]${remark}`), {
      line: 1,
      args: ["--plant-a"],
      checks: ["one"],
    });
});

test("a PLANT line nobody can read is a problem and never silence", () => {
  for (const [line, why] of [
    ["# PLANT", /no plant flag/],
    ["# PLANT: --plant-a", /no plant flag/],
    ["# PLANT plant-a -> [one]", /no plant flag/],
    ["# PLANT --plant-a turns it red", /neither an arrow/],
    ["# PLANT --plant-a ->", /no \[name/],
    ["# PLANT --plant-a -> (b) a wall", /no \[name/],
    ["# PLANT --plant-a -> [one]   --plant-b -> [two]", /two plants/],
    ["# PLANT --plant-a -> [one], --plant-b", /two plants/],
    ["# PLANT --plant-a -> [one], [two", /bracket/],
    ["# PLANT --plant-a -> [one] and [two]", /bracket/],
  ])
    assert.match(read(line).problem, why, line);
});

test("unread lines are named with file and line", () => {
  const folder = mkdtempSync(path.join(os.tmpdir(), "plant-lines-"));
  try {
    writeFileSync(
      path.join(folder, "a_test.gd"),
      "# PLANT --plant-a -> [one]\n# PLANT --plant-b -> two\n",
    );
    const [only, ...more] = unreadPlants(folder);
    assert.equal(more.length, 0);
    assert.equal(only.rel, "a_test.gd");
    assert.equal(only.line, 2);
    assert.match(only.message, /never runs/);
  } finally {
    rmSync(folder, { recursive: true });
  }
});

test("a plant is caught when the run is red and every named check fails", () => {
  const red = { ok: false, exit: 1, timedOut: false, scriptErrors: 0, checks: ["one", "two"] };
  const caught = { caught: true, reason: null };
  assert.deepEqual(judgePlantRun(red, ["one"]), caught);
  assert.deepEqual(judgePlantRun(red, ["two", "one"]), caught);
  assert.deepEqual(judgePlantRun(red), caught);
  const perRate = { ...red, checks: ["120 Hz: the gate shuts", "it opens at 60 Hz"] };
  assert.deepEqual(judgePlantRun(perRate, ["the gate shuts", "it opens"]), caught);
  assert.equal(judgePlantRun(red, ["on"]).caught, false);
  for (const [run, checks, why] of [
    [red, ["one", "three"], /expected failing check \[three\]/],
    [red, ["three", "four"], /\[three\] \[four\]/],
    [{ ...red, ok: true, exit: 0, checks: [] }, ["one"], /expected exit 1/],
    [{ ...red, scriptErrors: 1 }, ["one"], /script error/],
    [{ ...red, exit: null, timedOut: true }, ["one"], /timed out/],
  ]) {
    const judged = judgePlantRun(run, checks);
    assert.equal(judged.caught, false);
    assert.match(judged.reason, why);
  }
});

const staleIn = (body, more = {}) =>
  stalePlants("tests/a_test.gd", new Map(Object.entries({ "tests/a_test.gd": body, ...more }))).map(
    ({ line, say }) => `${line} ${say}`,
  );

test("a plant whose flag, check or text is gone is named without a run", () => {
  const asks = 'if T.plant_active("--plant-late"):\n\tpass\n';
  const check = 't.check("%d Hz: the gate shuts at %.1f m" % [hz, at], ok)\n';
  const line = (flag, name) => `# PLANT --plant-${flag} -> [${name}]\n`;
  assert.deepEqual(staleIn(line("late", "60 Hz: the gate shuts at 3.0 m") + asks + check), []);
  assert.deepEqual(staleIn(line("late", "the gate shuts") + asks + check), []);
  assert.deepEqual(staleIn(line("early", "the gate shuts") + asks + check), [
    "1 nothing asks for --plant-early",
  ]);
  assert.deepEqual(staleIn(line("late", "the door is closed") + asks + check), [
    "1 no check is called [the door is closed]",
  ]);
  const built = 'for id in ["slag"]:\n\tT.plant_active("--plant-stop-" + id)\n';
  assert.deepEqual(staleIn(line("stop-slag", "the gate shuts") + built + check), []);
  assert.equal(staleIn(line("stop-crane", "the gate shuts") + built + check).length, 1);
  const plant =
    'const Gate := preload("res://src/gate.gd")\n_plant(Gate, "\\tshut()", "\\tpass")\n';
  assert.deepEqual(staleIn(plant, { "src/gate.gd": "func a():\n\tshut()\n" }), []);
  assert.match(staleIn(plant, { "src/gate.gd": "func a():\n\tclose()\n" })[0], /no longer holds/);
});

test("no planted fault of the game is outdated", () => {
  assert.deepEqual(allStalePlants(path.join(REPO_ROOT, "sketches", "core-loop")), []);
});

test("a plant that breaks the script is caught by the check that asks for no script error", () => {
  const run = { ok: false, exit: 1, scriptErrors: 2, checks: [] };
  assert.equal(judgePlantRun(run, ["out: no script error"]).caught, true);
  assert.equal(judgePlantRun(run, ["the gate shuts"]).caught, false);
});
