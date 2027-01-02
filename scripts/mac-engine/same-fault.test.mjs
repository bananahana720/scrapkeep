import assert from "node:assert/strict";
import { test } from "node:test";
import { lost, unlike, waitPlaces, yardstick } from "./game/same-fault.mjs";

const usual = [
  ["model", "a", "fir"],
  ["model", "a", "fir's twin"],
  ["picture", "b", "sand"],
];
const starts = Array.from({ length: 20 }, (_, i) => [...usual, ["model", `own ${i}`, "sparks"]]);

test("a spoiled thing is told from one that was never made", () => {
  const same = yardstick(starts);
  assert.equal(same.size, 2, "what differs in every start is no yardstick");
  assert.deepEqual(lost(same, starts[0]), { spoiled: [], absent: [] });
  const spoiled = [usual[0], usual[1], ["picture", "x", "sand"]];
  assert.deepEqual(lost(same, spoiled), { spoiled: ["picture sand"], absent: [] });
  const own = (sum, at) => [["model", sum, `@Mesh@${at} of game.gd`]];
  const many = Array.from({ length: 10 }, (_, i) => own("c", i));
  assert.equal(lost(yardstick(many), own("x", 77)).spoiled.length, 1, "automatic numbers differ");
  assert.deepEqual(lost(same, usual.slice(1)), { spoiled: [], absent: ["model fir"] });
});

test("one spoiled start in ten does not move the yardstick", () => {
  const mixed = starts.map((held, i) =>
    i % 10 ? held : [...held.slice(0, 2), ["picture", "x", "sand"]],
  );
  assert.deepEqual(lost(yardstick(mixed), mixed[0]).spoiled, ["picture sand"]);
});

test("each wait that ran out is put where the game stood", () => {
  const log = `ERROR: timeout waiting for fence
   at: wait (metal.cpp:54)
   GDScript backtrace (most recent call first):
       [0] renew_map (res://src/ground.gd:12)
ERROR: timeout waiting for fence
   at: wait (metal.cpp:54)
ERROR: something else
       [0] no (res://src/other.gd:1)`;
  assert.deepEqual(waitPlaces(log), [
    "renew_map (res://src/ground.gd:12)",
    "outside the game's code",
  ]);
});

test("a dark, bright or too fast start is named, a usual one is not", () => {
  const start = (frame, light, black) => ({ frame, looks: { start: [light, black, 5, 1000] } });
  const all = Array.from({ length: 9 }, () => start(10, 100, 0.01));
  assert.deepEqual(unlike(all[0], all), []);
  assert.deepEqual(unlike(start(5, 130, 0.01), all), [
    "frame_ms 5 for 10",
    "start light 130 for 100",
  ]);
  assert.deepEqual(unlike(start(10, 30, 0.8), all), [
    "start light 30 for 100",
    "start black 0.8 for 0.01",
  ]);
});
