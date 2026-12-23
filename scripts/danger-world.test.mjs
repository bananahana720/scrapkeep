import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import { PARKS } from "./danger-runs.mjs";
import { carried, gameArgs, judge, plan, report, wardenFight } from "./danger-world.mjs";

const ROWS = JSON.parse(
  readFileSync(path.join(import.meta.dirname, "../sketches/core-loop/tools/carry_rows.json")),
);

const second = (t, over = {}) => ({
  t,
  row: "s",
  place: "Pit",
  hp: 100,
  max: 100,
  cogs: 50,
  fight: false,
  ...over,
});

const fight = [
  second(1),
  second(2, { hp: 90, cogs: 60 }),
  second(3, { fight: true, hp: 70, crowd: [10, 45, 50] }),
  second(4, { fight: true, hp: 40, crowd: [10] }),
  second(5, { hp: 55, cogs: 200 }),
];

test("a world plays both its parks three times and its boss once, and only world 1 a new ball", () => {
  const names = (world) => plan(world).map((job) => job.name);
  assert.deepEqual(names(2).sort(), [
    "boss-2",
    "pit-1",
    "pit-2",
    "pit-3",
    "sinkhole-1",
    "sinkhole-2",
    "sinkhole-3",
  ]);
  assert.ok(names(1).includes("dam-bare"));
  assert.ok(!names(3).some((name) => name.includes("bare")));
});

test("every run that carries has a row, and the new-ball run carries nothing", () => {
  for (const world of [1, 2, 3])
    for (const job of plan(world)) {
      const args = gameArgs("x", job, 38);
      assert.equal(args.includes("--self-play-carry"), job.name !== "dam-bare");
      const key = job.part.boss ? `boss${job.part.boss}` : String(PARKS[job.part.park]);
      assert.ok(ROWS[key], key);
    }
});

test("a park is too hard or too easy only past the margin, or on two deaths", () => {
  assert.equal(judge([40, 50, 60], 0, 65), "too hard");
  assert.equal(judge([60, 60, 60], 2, 55), "too hard");
  assert.equal(judge([80, 85, 30], 0, 65), "too easy");
  assert.equal(judge([50, 60, 70], 1, 65), "not clearly off");
  assert.equal(judge([10], 1, 65), "too few runs to say");
});

test("the big fight keeps cogs and health on both sides and splits off the far machines", () => {
  const found = wardenFight(fight, "Pit");
  assert.deepEqual(found.before, { cogs: 60, hp: 90, max: 100 });
  assert.deepEqual(found.after, { cogs: 200, hp: 55, max: 100 });
  assert.deepEqual(found.near, [2, 3]);
  assert.deepEqual(found.outside, [1, 2]);
  assert.equal(wardenFight(fight, "Dam"), null);
});

test("a ball that did not carry its row turns the result red", () => {
  const got = { row: "carry", parts: [], max: 100, table: 100, turns: 0, picks: 0, missing: [] };
  assert.equal(carried([got]).wrong, "");
  assert.match(carried([{ ...got, missing: ["craft turn"] }]).wrong, /craft turn/);
  assert.match(carried([]).wrong, /no record/);
  const job = plan(2).find((j) => j.name === "pit-1");
  const hit = { row: "hit", attack: "a", lost: 5, hp: 95, max: 100, place: "Pit", t: 2 };
  const rows = [{ ...got, missing: ["craft turn"] }, ...fight, hit];
  const { text, wrong } = report(2, [{ job, rows }], "abc");
  assert.match(text, /^abc, world 2/);
  assert.match(text, /Pit: too few runs to say \(target 55 %/);
  assert.match(text, /more than 40 m from the Warden: 1 \(max 2\)/);
  assert.deepEqual(wrong, ["pit-1 not carried: craft turn"]);
});

test("a run cut by the clock is shown and left out of the verdict", () => {
  const got = { row: "carry", parts: [], max: 100, table: 100, turns: 0, picks: 0, missing: [] };
  const hit = { row: "hit", attack: "a", lost: 5, hp: 95, max: 100, place: "Pit", t: 2 };
  const played = (end) =>
    ["pit-1", "pit-2"].map((name) => ({
      job: plan(2).find((j) => j.name === name),
      rows: [got, ...fight, hit, ...end],
    }));
  assert.match(report(2, played([]), "abc").text, /too few runs to say.*\n.*\n.*not counted/);
  const finished = [{ row: "end", code: 0, outcome: "", place: "Pit", t: 6 }];
  assert.match(report(2, played(finished), "abc").text, /Pit: too hard/);
});
