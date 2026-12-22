import assert from "node:assert/strict";
import test from "node:test";
import {
  coldLaunch,
  frameWindow,
  pictureGaps,
  pipelineTotals,
  rosterWindow,
} from "./lib/live-loading.mjs";

const probe = "LIVE_PIPELINES per_frame=1\nSCRAPKEEP_FIRST_CONTROL ms=1000\n";
const frame = (end, gap, draw) =>
  `LIVE_FRAME t=${end} gap=${gap} draw=500 canvas=0 mesh=0 surface=2 on_demand=${draw} background=3 build_us=0\n`;
test("the startup limit includes slow title frames and the draw crossing control", () => {
  const menu = "SCRAPKEEP_BOOT menu frame gap=251000 draw=900 surface=4 ms=1800\n";
  assert.deepEqual(frameWindow(menu, 1500, 3000, 250), { maxMs: 251, passed: false });
  assert.equal(frameWindow(frame(3200000, 250001, 0), 1500, 3000, 250).passed, false);
  assert.equal(frameWindow(frame(3200000, 250000, 0), 1500, 3000, 250).passed, true);
});
test("the ride limit covers ascent and excludes a later boss frame", () => {
  const slow = frame(8500000, 100001, 0);
  const boss = frame(13000000, 850000, 0);
  assert.equal(frameWindow(slow + boss, 8000, 11000, 100).passed, false);
  assert.equal(frameWindow(boss, 8000, 11000, 100).passed, true);
  assert.equal(frameWindow(boss, NaN, 11000, 100).passed, false);
});
test("a draw-time compile fails even when the frame takes only 5 ms", () => {
  const check = (draw) => coldLaunch(probe + frame(1006000, 5000, draw), 1000, 31000);
  assert.equal(check(0).passed, true);
  assert.equal(check(1).passed, false);
  assert.deepEqual(check(1).pipelines, { canvas: 0, mesh: 0, surface: 2, draw: 1, background: 3 });
});
test("the cold window includes stalls crossing either end, and excludes loads outside it", () => {
  const external = probe + frame(999999, 400000, 2) + frame(31400000, 399999, 4);
  assert.equal(coldLaunch(external, 1000, 32000).passed, true);
  for (const end of [1005000, 31300000]) {
    const result = coldLaunch(external + frame(end, 400000, 0), 1000, 32000);
    assert.equal(result.passed, false);
    assert.equal(result.longFrames.length, 1);
    assert.equal(result.coldMaxMs, 400);
  }
});
test("a truncated run or export without the pipeline probe cannot pass", () => {
  assert.equal(coldLaunch(probe, 1000, 30999).passed, false);
  assert.equal(coldLaunch(frame(1006000, 5000, 0), 1000, 31000).passed, false);
});

test("the last loading draw can share the control marker's millisecond", () => {
  const sameTick = frame(1000009, 889226, 1);
  assert.equal(coldLaunch(sameTick + probe, 1000, 31000).passed, true);
  assert.equal(coldLaunch(probe + sameTick, 1000, 31000).passed, false);
});

test("a menu freeze crossing a phase boundary cannot disappear into two short waits", () => {
  const phases = [
    { name: "title", at: 0, startup: true },
    { name: "pilot", at: 600, startup: true },
    { name: "park", at: 1200 },
  ];
  assert.deepEqual(pictureGaps([100, 200, 1050, 1150, 1200, 2100], phases), {
    startupStill: 850,
    stillByPhase: { title: 850, pilot: 850, park: 900 },
  });
});
test("pipeline snapshots are cumulative and never double count a reused material", () => {
  const counts = "canvas=4 mesh=2 surface=11 draw=1 background=15";
  const totals = pipelineTotals(
    "LIVE_TOTAL pilot " + counts + "\nLIVE_TOTAL stage1 " + counts + "\n",
  );
  assert.equal(totals.stage1.total, 33);
  assert.deepEqual(totals.pilot, totals.stage1);
});

test("the spray includes the whole frozen frame straddling the crest and the landing", () => {
  const phases = [
    { name: "ride", at: 0 },
    { name: "change", at: 75 },
    { name: "nextPark", at: 130 },
  ];
  assert.equal(pictureGaps([50, 500], phases).stillByPhase.change, 450);
});

test("the roster gets one warm second and a 100 ms frame limit on either cache", () => {
  const late = frame(2050000, 100001, 0);
  assert.equal(rosterWindow(late, 1000, 2000, false).passed, false);
  assert.equal(rosterWindow(late, 1000, 2000, true).passed, false);
  assert.equal(rosterWindow("", 1000, 2000, true).passed, true);
  assert.equal(rosterWindow("", 1000, 2001, true).passed, false);
  assert.equal(rosterWindow("", 1000, 2001, false).passed, true);
  assert.equal(rosterWindow("", 1000, NaN, false).passed, false);
});
