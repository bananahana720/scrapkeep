import assert from "node:assert/strict";
import { test } from "node:test";
import { fits, PARKS, runArgs, RUNS } from "./danger-runs.mjs";

test("a run to the Pit plays from the start and stops at its exit", () => {
  const args = runArgs("f", RUNS[3], PARKS.pit);
  assert.ok(args.includes("--self-play-until=exit3"));
  assert.ok(args.includes("--self-play-weave"));
  assert.ok(!args.some((a) => a.startsWith("--self-play-from=")));
});

test("no run is started that would likely end past the budget", () => {
  assert.equal(fits(80, 20, 105), true);
  assert.equal(fits(90, 20, 105), false);
  assert.equal(fits(500, 90, 0), true);
});
