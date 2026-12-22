import assert from "node:assert/strict";
import test from "node:test";
import { coldLaunch } from "./lib/live-loading.mjs";

const probe = "LIVE_PIPELINES per_frame=1\nSCRAPKEEP_FIRST_CONTROL ms=1000\n";
const frame = (end, gap, draw) =>
  `LIVE_FRAME t=${end} gap=${gap} draw=500 canvas=0 mesh=0 surface=2 on_demand=${draw} background=3 build_us=0\n`;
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
