import assert from "node:assert/strict";
import test from "node:test";
import { gameArgs, missing, parse, report, survey } from "./speed-survey.mjs";

const HEAD =
  "t_s,ms,stage,kind,x,z,machines,physics_ms,script_ms,render_cpu_ms,gpu_ms,draws,pipelines";
const row = (ms, { stage = 1, kind = "play", x = 0, z = 0 } = {}) =>
  `1.0,${ms},${stage},${kind},${x},${z},5,1,2,3,4,900,0`;
const table = (...rows) => parse(["# adapter=x", HEAD, ...rows].join("\n"));

test("a slow Warden fight does not hide in the numbers of its park", () => {
  const play = Array.from({ length: 990 }, () => row(5));
  const fight = Array.from({ length: 10 }, () => row(30, { kind: "warden" }));
  const { parks } = survey(table(...play, ...fight));
  assert.deepEqual(
    parks.map((one) => [one.kind, one.p99]),
    [
      ["play", 5],
      ["warden", 30],
    ],
  );
});

test("the slowest place is the one that costs most time, not the one with the longest picture", () => {
  const yard = Array.from({ length: 100 }, () => row(20, { x: 100 }));
  const { places, stops } = survey(
    table(...yard, row(200, { x: -100 }), row(300, { kind: "menu" })),
  );
  assert.equal(places[0].x, 100);
  assert.deepEqual(
    stops.map((one) => one.ms),
    [200],
  );
});

test("a park without enough of its Warden is still missing", () => {
  const long = (given) => Array.from({ length: 25 }, () => row(1000, given));
  const rows = table(
    ...long({ stage: 1 }),
    ...long({ stage: 1, kind: "warden" }),
    ...long({ stage: 2 }),
  );
  assert.deepEqual(missing(rows, 3), [2, 3]);
});

test("half a last line is left out", () => {
  assert.equal(table(row(5), "2.0,7,1,pl").length, 1);
});

test("the report says whether each part is within the limit", () => {
  const text = report(
    survey(table(row(12.5), row(12.6, { stage: 2 }), row(12, { stage: 3 }), row(17, { stage: 3 }))),
  );
  assert.deepEqual(
    [...text.matchAll(/^\| (\d) .*? \| (yes|no) \|/gm)].map((m) => m[1] + m[2]),
    ["1yes", "2no", "3no"],
  );
});

test("a single park is entered from its save when there is one", () => {
  const given = { csv: "/x.csv", seconds: 60.7, seed: 1, stage: 4 };
  assert.ok(gameArgs({ ...given, saved: true }).includes("--self-play-continue=1"));
  assert.ok(gameArgs({ ...given, saved: false }).includes("--self-play-from=4"));
  assert.ok(gameArgs(given).includes("--self-play-until=exit4"));
});
