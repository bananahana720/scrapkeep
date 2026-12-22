import assert from "node:assert/strict";
import { test } from "node:test";
import { lows, page, replay, volleys } from "./danger-table.mjs";

const second = (t, hp, extra = {}) => ({
  t,
  row: "s",
  place: "Dam",
  hp,
  max: 100,
  mend: 6,
  wait: 5,
  roll: 1,
  fight: false,
  ...extra,
});
const hit = (t, lost, hp) => ({
  t,
  row: "hit",
  place: "Dam",
  attack: "Dam jet",
  boss: true,
  lost,
  armoured: 0,
  hp,
  max: 100,
});

// Forty health lost at second 1, then the slow mend from second 6 on.
const run = [
  second(0, 100),
  hit(1, 40, 60),
  ...Array.from({ length: 6 }, (_, i) => second(i + 1, 60, { fight: true, mend: 3 })),
  { t: 7.5, row: "heal", place: "Dam", cause: "piece", offered: 15, gained: 15 },
  ...Array.from({ length: 4 }, (_, i) => second(i + 7, 75)),
];

test("lowest health is read from seconds and blows", () => {
  assert.equal(lows(run).Dam.low, 0.6);
  assert.equal(lows([second(0, 100), hit(0.5, 55, 45), second(1, 100)]).Dam.low, 0.45);
});

test("healing rules are played back over the same blows", () => {
  const twice = [...run.slice(0, -4), hit(8, 40, 0), second(8, 0), second(9, 0)];
  const played = replay(twice).Dam.low;
  assert.ok(replay(twice, { piece: 8 / 15 }).Dam.low < played - 0.06);
  assert.ok(replay(twice, { delay: 8 / 5 }).Dam.low <= played);
  assert.ok(replay(twice, { stillInFights: true }).Dam.low <= played);
  assert.equal(replay([second(0, 30), hit(1, 40, 0), second(1, 100)]).Dam.deaths, 1);
});

test("marks laid together are one launch, landed if any did", () => {
  const mark = (t0, outcome) => ({ id: "waking_cave_in", t0, outcome });
  const out = volleys([mark(1, "out of reach"), mark(1.2, "landed"), mark(5, "out of reach")]);
  assert.deepEqual(
    out.map((v) => [v.marks.length, v.landed]),
    [
      [2, true],
      [1, false],
    ],
  );
});

test("a Warden attack that rarely lands is marked on the page", () => {
  const marks = Array.from({ length: 6 }, (_, i) => ({
    row: "mark",
    place: "Dam",
    id: "dam_steam",
    attack: "Dam steam vent",
    boss: true,
    aim: "aimed",
    t0: i * 3,
    v0: 20,
    outcome: i ? "out of reach" : "landed",
    strike: { edge: i ? 4 : -1, side: i ? "behind" : "on" },
  }));
  const text = page([[second(0, 100), ...marks]]);
  assert.match(text, /! Dam steam vent\s+6\s+1\s+17/);
  assert.match(text, /Dam\s+1\s+100\s+100\s+0\s+0/);
});
