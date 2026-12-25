import assert from "node:assert/strict";
import { test } from "node:test";
import {
  earlyChoicesOf,
  faultsOf,
  LIMITS,
  report,
  rowsOf,
  shapeOf,
} from "./run-shape.mjs";

// Two parks and a boss, something new every 5 s, no fault in it.
function goodRun(change = () => true) {
  const rows = [];
  let t = 0;
  for (const [stage, boss] of [
    [1, false],
    [2, false],
    [2, true],
    [3, false],
  ]) {
    rows.push({
      t,
      row: boss ? "boss_arena_entered" : "stage_entered",
      stage,
      args: boss ? [] : [stage, false],
    });
    for (let i = 0; i < 60; i++, t++) {
      rows.push({
        t,
        row: "s",
        stage,
        hp: 80,
        max: 100,
        near: i % 2,
        top: 20,
        lines: 2,
        taken: 1,
      });
      if (i % 5 === 0) rows.push({ t, row: "world_fact", stage, args: ["x"] });
      if (i === 30) rows.push({ t, row: "tree_offered", stage, args: [] });
      if (i === 55)
        rows.push({
          t,
          row: boss ? "boss_defeated" : "beacon_unsealed",
          stage,
          args: [stage],
        });
    }
  }
  return rows.filter(change);
}
const words = (rows) =>
  faultsOf(shapeOf(rows)).map((f) => `${f.leg}: ${f.words}`);

test("a run in good shape has no fault, and the boss is a leg of its own", () => {
  const shape = shapeOf(goodRun());
  assert.deepEqual(
    shape.legs.map((l) => l.id),
    ["1", "2", "2 boss", "3"],
  );
  assert.deepEqual(faultsOf(shape), []);
  assert.match(report("good", shape, []), /good: 3:/);
});

test("the first choice before the ball rolls needs no look, one over the first view does", () => {
  const first = { t: 0, row: "tree_offered", stage: 1, args: [] };
  const looks = (rows) =>
    earlyChoicesOf(shapeOf(rows)).map((l) => `${l.leg}: ${l.words}`);
  assert.deepEqual(looks([goodRun()[0], first, ...goodRun().slice(1)]), []);
  const rows = goodRun();
  const at = rows.findIndex((r) => r.t === 63);
  rows.splice(at, 0, { t: 63, row: "tree_offered", stage: 2, args: [] });
  assert.deepEqual(looks(rows), [
    "2: a choice is owed 3.0 s after arriving; look when its card opens",
  ]);
  assert.deepEqual(words(rows), []);
});

test("an empty stretch, a standing ball, a long wait after the win and a wall of words are found", () => {
  assert.deepEqual(
    words(
      goodRun(
        (r) =>
          r.row === "s" ||
          r.row === "stage_entered" ||
          r.row === "boss_arena_entered" ||
          r.stage !== 3 ||
          r.t < 181,
      ),
    ),
    ["3: nothing new for 59 s"],
  );
  const stands = goodRun();
  for (const r of stands) if (r.row === "s" && r.t > 70 && r.t < 95) r.top = 0;
  assert.deepEqual(words(stands), ["2: the ball stands for 23 s"]);
  const waits = goodRun((r) => r.row !== "boss_defeated");
  waits.splice(
    waits.findIndex((r) => r.t === 130),
    0,
    { t: 130, row: "boss_defeated", stage: 2, args: [] },
  );
  assert.deepEqual(words(waits), [
    "2 boss: 49 s between the win and the next place",
  ]);
  const talks = goodRun();
  talks.find((r) => r.row === "s" && r.t === 200).lines = LIMITS.lines + 1;
  assert.deepEqual(words(talks), ["3: 6 lines of words at once"]);
});

test("a row cut off by the end of the game is left out", () => {
  assert.equal(rowsOf('{"t":1}\n{"t":2,"ro').length, 1);
});
