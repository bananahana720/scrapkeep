import assert from "node:assert/strict";
import { test } from "node:test";
import { listed, places } from "./robots.mjs";

const row = (robot, kind, at, stage = 1) => ({
  robot,
  kind,
  at,
  stage,
  flow: "stage",
  goal: "road",
});

test("near reports of one kind in one park are one place, worst first", () => {
  const found = places([
    row("a", "stuck", [0, 0, 0]),
    row("a", "stuck", [4, 0, 3]),
    row("a", "objective", [0, 0, 0]),
    row("b", "fell", [100, 0, 0]),
    row("b", "stuck", [0, 0, 0], 2),
    row("b", "wedged", [50, 0, 0]),
    row("c", "wedged", [51, 0, 0]),
  ]);
  assert.deepEqual(
    found.map(({ park, kind, times, robots }) => [park, kind, times, robots.join()]),
    [
      [1, "wedged", 2, "b,c"],
      [1, "fell", 1, "b"],
      [1, "stuck", 2, "a"],
      [2, "stuck", 1, "b"],
    ],
  );
  assert.match(listed(found), /--stage 2, .* --at=0,0,0 /);
  assert.match(listed([]), /No robot was caught/);
});
