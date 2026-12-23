import assert from "node:assert/strict";
import { test } from "node:test";
import {
  ending,
  fallen,
  fights,
  hitSizes,
  lows,
  page,
  placeTable,
  replay,
  volleys,
} from "./danger-table.mjs";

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

test("each fight is counted apart, with what came back into it", () => {
  const heal = { t: 3.5, row: "heal", place: "Dam", cause: "piece", offered: 15, gained: 15 };
  const rows = [
    second(0, 100, { gauge: 1 }),
    second(1, 100, { fight: true, gauge: 1 }),
    { ...hit(1.5, 30, 70), armoured: 12 },
    second(2, 70, { fight: true, gauge: 0.5, mended: 2, armour_back: { drops: 4 } }),
    heal,
    second(4, 87, { fight: true, gauge: 0.99 }),
    second(5, 87),
    second(30, 90, { fight: true }),
  ];
  const [first, later] = fights(rows);
  assert.deepEqual(
    [first.lost, first.armourLost, first.pieces, first.overTime, first.back.drops, first.low],
    [30, 12, 15, 2, 4, 0.7],
  );
  assert.equal(first.full, 2 / 3);
  assert.equal(later.lost, 0);
  assert.match(page([rows]), /Warden and boss fights/);
  assert.match(page([rows]), /CALCULATED, not played/);
});

test("big hits and small ones are counted apart", () => {
  const blow = (big, hot, planned) => ({
    ...hit(1, planned, 50),
    big,
    hot,
    planned,
    scaled: hot ? planned * 1.5 : planned,
  });
  const [big, small] = hitSizes([
    [blow(true, true, 20), blow(false, false, 4), blow(false, true, 6)],
  ]);
  assert.deepEqual([big.size, big.hits, big.hot, big.scaled], ["big", 1, 1, 30]);
  assert.deepEqual(
    [small.size, small.hits, small.hot, small.planned, small.scaled],
    ["small", 2, 1, 10, 13],
  );
});

test("a run that was stopped or timed out is not a death", () => {
  const end = (outcome, code) => [second(1, 80), { t: 2, row: "end", place: "Dam", outcome, code }];
  assert.equal(ending(end("died", 1)).how, "health at zero");
  assert.equal(ending(end("fight_capped", 3)).how, "bot's time limit");
  assert.equal(ending(end("", -1)).how, "stopped");
  assert.equal(ending([second(1, 80)]).how, "stopped");
  assert.equal(ending([...end("", -1), { row: "stopped" }]).how, "stopped: solid contact");
  assert.equal(ending(end("won", 0)).how, "won");
});

test("a ball held in one spot for two minutes is stuck, one that travels or fights is not", () => {
  const path = (z, extra = {}) =>
    Array.from({ length: 200 }, (_, t) =>
      second(t, 80, { at: [6, -3, z(t)], goal: "Find the Warden", flow: "stage", ...extra }),
    );
  const held = path((t) => 435 + (t % 3));
  assert.equal(ending(held).how, "stuck");
  assert.match(ending(held).where, /around 6 -3 436/);
  assert.equal(ending([...held, { t: 199, row: "end", outcome: "lost" }]).how, "stuck");
  assert.equal(ending(path((t) => 2 * t)).how, "stopped");
  assert.equal(ending(path(() => 435, { fight: true })).how, "stopped");
  assert.equal(ending(path(() => 435).slice(0, 100)).how, "stopped");
});

test("machines that fell to automatic fire alone are counted by place and fight", () => {
  const fell = (how, scrap, fight = false) => ({ row: "fell", place: "Dam", how, scrap, fight });
  const rows = fallen([[fell("automatic alone", 3), fell("ball", 1), fell("shot", 2, true)]]);
  const park = rows.find((r) => r.place === "Dam" && r.part === "park");
  assert.deepEqual(
    [park.machines, park.how["automatic alone"], park.autoScrap, park.scrap],
    [2, 1, 3, 4],
  );
  assert.equal(rows.find((r) => r.place === "all" && r.part === "fight").machines, 1);
});

test("one place's attacks, straight and weaving runs side by side", () => {
  const blow = (attack, lost) => ({ ...hit(1, lost, 100 - lost), attack });
  const straight = [second(0, 100), blow("Dam steam vent", 30)];
  const weaving = [second(0, 100), blow("Dam steam vent", 10), blow("Dam falling timber", 4)];
  const text = placeTable([straight, weaving], "Dam", [false, true]);
  assert.match(text, /rests on 2 runs[\s\S]*weaving: 1 fair pairs/);
  assert.match(
    text,
    /\*Dam steam vent\s+20\.0\s+91\s+0\.0\s+1\.0\s+1\.0\s+-\s+-\s+0\s+-\s+30\.0\s+10\.0/,
  );
  assert.equal(placeTable([straight], "Flume"), "Flume: no run has reached it");
});
