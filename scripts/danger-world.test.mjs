import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import { PARKS } from "./danger-runs.mjs";
import { attackers, attacks, placeTable } from "./danger-table.mjs";
import { side } from "./danger-compare.mjs";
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

const PARTS = [1, 2, 3].flatMap((world) =>
  [...Object.keys(PARKS).filter((p) => Math.ceil(PARKS[p] / 2) === world), "boss"].map((part) => [
    world,
    part,
  ]),
);

test("each part plays three bots with and without the weave on the same seed", () => {
  for (const [world, part] of PARTS) {
    const jobs = plan(world, part).filter((job) => job.carry);
    const bot = (job) => `${job.policy} ${job.seed} ${job.pilot}`;
    const straight = jobs.filter((j) => !j.weave).map(bot);
    assert.equal(straight.length, 3);
    assert.deepEqual(jobs.filter((j) => j.weave).map(bot), straight);
  }
  assert.equal(plan(1, "dam")[0].name, "dam-bare");
  assert.ok(!plan(2, "pit").some((job) => !job.carry));
});

test("every run that carries has a row, and only the Dam gets a longer time limit", () => {
  for (const [world, part] of PARTS)
    for (const job of plan(world, part)) {
      const args = gameArgs("x", job, 45);
      assert.equal(args.includes("--self-play-carry"), job.name !== "dam-bare");
      assert.equal(
        args.some((a) => a.startsWith("--self-play-stage-limit=")),
        part === "dam",
      );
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
  const job = plan(2, "pit").find((j) => j.name === "pit-1");
  const hit = { row: "hit", attack: "a", lost: 5, hp: 95, max: 100, place: "Pit", t: 2 };
  const rows = [{ ...got, missing: ["craft turn"] }, ...fight, hit];
  const { text, wrong } = report(2, "pit", [{ job, rows }], "abc");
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
      job: plan(2, "pit").find((j) => j.name === name),
      rows: [got, ...fight, hit, ...end],
    }));
  assert.match(
    report(2, "pit", played([]), "abc").text,
    /too few runs to say.*\n.*\n.*not counted/,
  );
  const finished = [{ row: "end", code: 0, outcome: "", place: "Pit", t: 6 }];
  assert.match(report(2, "pit", played(finished), "abc").text, /Pit: too hard/);
});

const blows = (over) => [
  { row: "s", place: "Flume", hp: 100, max: 100, t: 1 },
  {
    row: "hit",
    place: "Flume",
    attack: "a",
    lost: 5,
    armoured: 0,
    hp: 95,
    max: 100,
    speed: 20,
    seen: 1,
    ...over,
  },
  {
    row: "hit",
    place: "Flume",
    attack: "a",
    lost: 5,
    armoured: 0,
    hp: 90,
    max: 100,
    speed: 20,
    seen: 1,
  },
];
const said = (rows) =>
  /standing ball \(under 2 m\/s\) (\S+) %.*?s\) (\S+) %/.exec(placeTable([rows], "Flume")).slice(1);

test("a planted standing blow shows in the standing share and nowhere else", () => {
  assert.deepEqual(said(blows({})), ["0", "0"]);
  assert.deepEqual(said(blows({ speed: 1.7 })), ["50", "0"]);
});

test("a planted unseen blow shows in the unseen share and nowhere else", () => {
  assert.deepEqual(said(blows({ seen: 0.1 })), ["0", "50"]);
  assert.deepEqual(said(blows({ seen: undefined })), ["0", "0"]);
});

test("straight and weaving are filled from whole pairs only", () => {
  const rows = blows({});
  assert.match(placeTable([rows, rows], "Flume", [false, null]), /no fair pair/);
  assert.match(placeTable([rows, rows], "Flume", [false, true]), /1 fair pairs/);
});

test("a blow that slid off at speed found the ball, cost nothing and is no miss", () => {
  const at = { place: "Flume", attack: "Chaser lunge", by: "chaser" };
  const rows = [
    { row: "s", place: "Flume", hp: 100, max: 100, t: 1 },
    { ...at, row: "hit", lost: 10, armoured: 0, hp: 90, max: 100, speed: 12 },
    { ...at, row: "spared", why: "speed", speed: 24 },
    { ...at, row: "mark", id: "E01", t0: 2, outcome: "glanced" },
  ];
  const [chaser] = attackers([rows]);
  assert.deepEqual([chaser.found, chaser.cost, chaser.health], [2, 1, 10]);
  const [lunge] = attacks([rows]);
  assert.deepEqual([lunge.found, lunge.cost, lunge.landed, lunge.launched], [2, 1, 1, 1]);
});

test("settings stand side by side on the runs all of them have", () => {
  const run = (lost) => [
    { row: "s", place: "Pit", hp: 100, max: 100, t: 1 },
    { row: "hit", place: "Pit", by: "a", lost, hp: 100 - lost, max: 100, speed: 20, t: 2 },
    { row: "end", place: "Pit", outcome: "", code: 0, t: 2 },
  ];
  const cut = run(50).slice(0, -1);
  const text = side([
    { label: "0", runs: { "pit-1": run(0), "pit-2": run(0) } },
    { label: "0.4", runs: { "pit-1": run(8), "pit-2": cut } },
  ]);
  assert.match(text, /same 1 runs in each column: pit-1/);
  assert.match(text, /health lost per run\s+0\.0\s+8\.0/);
  assert.match(text, /left out, no complete result: pit-2/);
});
