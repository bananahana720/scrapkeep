import assert from "node:assert/strict";
import { test } from "node:test";
import { finished } from "./run-arc.mjs";
import { ballNote, fits, partTable, runArgs, RUNS, verdict, whereArgs } from "./danger-runs.mjs";

test("a run to the Pit plays from the start and stops at its exit", () => {
  const args = runArgs("f", RUNS[3], whereArgs({ park: "pit" }));
  assert.ok(args.includes("--self-play-until=exit3"));
  assert.ok(args.includes("--self-play-weave"));
  assert.ok(!args.some((a) => a.startsWith("--self-play-from=")));
});

test("no run is started that would likely end past the budget", () => {
  assert.equal(fits(80, 20, 105), true);
  assert.equal(fits(90, 20, 105), false);
  assert.equal(fits(500, 90, 0), true);
});

test("a fresh start begins in the park, and a boss part goes straight into the fight", () => {
  assert.deepEqual(whereArgs({ park: "crown", fresh: true }), [
    "--self-play-from=6",
    "--self-play-until=exit6",
  ]);
  assert.deepEqual(whereArgs({ boss: 2 }), [
    "--self-play-from=4",
    "--self-play-boss=1",
    "--self-play-until=5",
  ]);
  assert.deepEqual(whereArgs({}), ["--self-play-until=exit1"]);
});

test("a boss part tables the fight, not the park the ball passed through", () => {
  const run = [
    { t: 0, row: "s", place: "Flume", hp: 100, max: 100 },
    { t: 1, row: "s", place: "Foreman", hp: 100, max: 100 },
    { t: 2, row: "hit", place: "Foreman", attack: "slam", lost: 30, armoured: 0, hp: 70, max: 100 },
  ];
  const said = partTable([run], { boss: 1 });
  assert.match(said, /^Foreman: rests on 1 runs/);
  assert.match(said, /slam/);
  assert.doesNotMatch(said, /Flume/);
});

test("the check is red when no attack is named or no health lost is recorded", () => {
  const hit = (attack, lost) => ({ row: "hit", attack, lost });
  assert.equal(verdict([[hit("slam", 12)]]), "");
  assert.equal(verdict([[{ row: "s" }]]), "no attack is named");
  assert.equal(verdict([[hit("", 12)]]), "no attack is named");
  assert.equal(verdict([[hit("slam", 0), hit("", 9)]]), "no health lost is recorded");
});

test("every fresh start says it overstates the danger, and the Dam does not", () => {
  assert.match(ballNote({ park: "crown", fresh: true }), /fresh ball, overstates the danger/);
  assert.match(ballNote({ boss: 1 }), /overstates/);
  assert.doesNotMatch(ballNote({ park: "dam" }), /overstates/);
});

test("a run is closed only once its result is written whole", () => {
  const second = '{"row":"s","t":1}\n';
  const end = '{"code":0,"outcome":"","row":"end","t":213.8}';
  assert.ok(finished(`${second}${end}\n`, "", 0, true));
  assert.ok(!finished(`${second}${end}`, "", 0, true));
  assert.ok(!finished(second, "240.01 2\n", 240, true));
  assert.ok(finished("", "239.00 1\n240.01 2\n", 240, false));
  assert.ok(!finished("", "239.00 1\n240.01 2", 240, false));
  assert.ok(!finished("", "239.00 1\n", 240, false));
});
