import assert from "node:assert/strict";
import { test } from "node:test";
import { judge, range, readRows, replay } from "./pace-health.mjs";

const blow = (t, hull, stage = 2) => ({
  k: "blow",
  t,
  stage,
  hull,
  source: "warden",
  attack: "W08",
});
const tick = (t, calm, fight, stage = 2) => ({
  k: "tick",
  t,
  stage,
  max_hp: 100,
  mended: [calm, fight],
});
const end = { k: "end", outcome: "won", t: 9, stage: 6 };

test("blows, mending and pieces add up, and health stops at full", () => {
  const rows = [
    tick(0, 0, 0),
    blow(1, 40),
    tick(2, 6, 3),
    { k: "mend", t: 3, stage: 2, amount: 15, max_hp: 100 },
    tick(4, 60, 0),
    end,
  ];
  assert.equal(replay(rows).dead, false);
  assert.equal(replay(rows).lowest[2], 0.6);
  assert.equal(replay([tick(0, 0, 0), tick(1, 50, 0), blow(2, 99.5), end]).dead, false);
});

test("a lever changes only its own part", () => {
  const rows = [tick(0, 0, 0), blow(1, 60), tick(2, 20, 0), blow(3, 50), end];
  assert.equal(replay(rows).dead, false);
  assert.equal(replay(rows, { calm: 0.25 }).dead, true);
  assert.equal(replay(rows, { fight: 0 }).dead, false);
  assert.equal(replay(rows, { size: 1.5 }).t, 3);
  const pieces = [
    tick(0, 0, 0),
    blow(1, 90),
    { k: "mend", t: 2, stage: 2, amount: 15, max_hp: 100 },
    blow(3, 20),
    end,
  ];
  assert.equal(replay(pieces).dead, false);
  assert.equal(replay(pieces, { piece: 0 }).dead, true);
});

test("the verdict names park, killer and range", () => {
  const live = [tick(0, 0, 0), end];
  const die = [tick(0, 0, 0), blow(0.5, 1, 5), blow(1, 100, 5), end];
  const verdict = judge([live, die, die, die]);
  assert.deepEqual(
    [verdict.won, verdict.parks, verdict.killers],
    [1, { 5: 3 }, { "warden:W08": 3 }],
  );
  const [low, high] = range(10, 40);
  assert.ok(low > 0.13 && low < 0.15 && high > 0.39 && high < 0.41);
});

test("a line cut off at the end is left out", () => {
  assert.equal(readRows('{"k":"tick"}\n{"k":"bl').length, 1);
});

test("mending in a fight and health paid away both count", () => {
  const rows = [tick(0, 0, 0), blow(1, 60), tick(2, 0, 20), blow(3, 50), end];
  assert.equal(replay(rows).dead, false);
  assert.equal(replay(rows, { fight: 0 }).dead, true);
  const paid = [tick(0, 0, 0), { k: "paid", t: 1, stage: 2, amount: 60 }, blow(2, 50), end];
  assert.equal(replay(paid).dead, true);
  assert.equal(replay(paid.toSpliced(1, 1)).dead, false);
});

test("armour pays only while scrap lasts, and a quarter of the scrap knocked off is gone", () => {
  const hit = (t) => ({ ...blow(t, 10), armoured: 10 });
  const heft = (mass) => ({ ...tick(0, 0, 0), heft: 1 + mass / 450 });
  assert.equal(replay([heft(4500), hit(1), end], { size: 2 }).lowest[2].toFixed(2), "0.80");
  assert.equal(replay([heft(100), hit(1), end], { size: 2 }).lowest[2].toFixed(2), "0.70");
  assert.equal(replay([heft(300), hit(1), hit(2), end], { size: 2 }).lowest[2].toFixed(2), "0.57");
  assert.equal(replay([heft(250), hit(1), hit(2), end], { size: 2 }).lowest[2].toFixed(2), "0.53");
});

test("a blow never kills from full health", () => {
  const rows = [tick(0, 0, 0), blow(1, 60), end];
  assert.equal(replay(rows, { size: 2 }).dead, false);
  assert.equal(replay(rows, { size: 2 }).lowest[2], 0.01);
});

test("a cap stops a blow growing past its share, and leaves a blow that was bigger already", () => {
  const low = (hull, size) =>
    replay([tick(0, 0, 0), blow(1, hull), end], { size, cap: 0.6 }).lowest[2].toFixed(2);
  assert.deepEqual([low(20, 2), low(44, 2), low(70, 2)], ["0.60", "0.40", "0.30"]);
});
