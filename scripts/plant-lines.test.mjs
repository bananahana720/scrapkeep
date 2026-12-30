import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { judgePlantRun, parsePlantDirectives, unreadPlants } from "./plant-lines.mjs";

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
