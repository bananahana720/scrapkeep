import assert from "node:assert/strict";
import test from "node:test";
import { compare, fit, readRun, realStage, report } from "./pace-sim.mjs";

const tick = (t, stage, more = {}) => ({
  k: "tick",
  t,
  stage,
  state: "stage",
  alive: 2,
  close: 1,
  near: 1,
  coming: 0,
  cap: 6,
  arrived: 0,
  heft: 1.5,
  ...more,
});

function run() {
  const rows = [{ k: "run", v: 1, policy: "skipper", pilot: "tarn", seed: 1, table: "park" }];
  for (let t = 1; t <= 60; t++) {
    if (t === 31) rows.push({ k: "beat", of: "warden_engaged", t: 30.5, stage: 1 });
    if (t === 51) rows.push({ k: "beat", of: "warden_beaten", t: 50.5, stage: 1 });
    rows.push(tick(t, 1, { close: t > 5 && t <= 25 ? 0 : 1, arrived: Math.floor(t / 10) }));
  }
  const machine = { stage: 1, state: "stage", worth: 32, elite: false };
  rows.push({
    k: "kill",
    t: 12,
    kind: "chaser",
    hp: 40,
    near_t: 4,
    spawned_t: 1,
    pack: -1,
    ...machine,
  });
  rows.push({
    k: "kill",
    t: 40,
    kind: "lobber",
    hp: 26,
    near_t: 32,
    spawned_t: 31,
    pack: 3,
    ...machine,
  });
  rows.push({ k: "cogs", t: 40.1, stage: 1, amount: 24, of: "pickup" });
  rows.push({ k: "end", t: 60, stage: 1, outcome: "stages_done" });
  const [first, ...rest] = rows;
  return [first, ...rest.sort((a, b) => a.t - b.t)].map((r) => `${JSON.stringify(r)}\n`).join("");
}

test("a run is cut at the Warden, and a kill counts in its own phase", () => {
  const park = readRun(run()).stages[1];
  assert.equal(park.met, 30.5);
  assert.equal(readRun(`${run()}{"k":"ti`).stages[1].met, 30.5);
  assert.deepEqual(
    park.kills.map((k) => k.phase),
    ["seek", "fight"],
  );
  assert.deepEqual(park.others, [[0, 40, 32]]);
  assert.equal(realStage(park, 1).longest_still_s, 20);
});

test("the player model keeps the times and the share of the pay picked up", () => {
  const { policies } = fit([readRun(run())]);
  const park = policies.skipper.stages[1];
  assert.equal(policies.skipper.picked_up, 24 / 64);
  assert.equal(park.fight_s[0], 20);
  assert.equal(park.rate.fight, 0.05);
  assert.deepEqual(park.heft, [1.5, 1.5, 1.5, 1.5, 1.5]);
});

const row = {
  seed: 1,
  stage: 1,
  seconds: 60,
  seek_s: 30,
  fight_s: 20,
  out_s: 10,
  boss_s: 0,
  still_s: 10,
  longest_still_s: 8,
  first_near_s: 2,
  close_mean: 2,
  close_most: 5,
  kill_s: 4,
  cap_full_s: 5,
  cap_full_out_s: 0,
  elites: 1,
  earned: 300,
  price: 300,
  bought: 1,
  longest_wait_s: 60,
  arrived: 20,
  kills: 10,
  alive_mean: 6,
};

test("the report names a park out of its bounds and no other", () => {
  assert.match(report({ "skipper-average": [row] }, 1), /- none/);
  const players = { policies: { skipper: { stages: { 1: { n: 4 } } } } };
  assert.match(report({ "skipper-average": [row] }, 1, players), /\| 1 \| 1 of 6 \| 4 \| 1 \|/);
  const still = report({ "skipper-average": [{ ...row, longest_still_s: 21 }] }, 1);
  assert.match(still, /park 1: 21 s with no machine/);
  const full = report({ "skipper-average": [{ ...row, cap_full_s: 30 }] }, 1);
  assert.match(full, /limit holds groups back 60 %/);
  const late = { ...row, cap_full_s: 30, cap_full_out_s: 30 };
  const text = report({ "skipper-average": [late] }, 1);
  assert.match(text, /- none/);
  assert.match(text, /\| 4 \| 0 % \|/);
});

test("the comparison shows how far off the model is", () => {
  const real = { ...row, still_share: 0.2, cap_full_share: 0.1 };
  const text = compare({ skipper: [real] }, { skipper: [{ ...real, kills: 15 }] });
  assert.match(text, /skipper kills \| 50 \| 50/);
  assert.match(text, /skipper arrived \| 0 \| 0/);
});
