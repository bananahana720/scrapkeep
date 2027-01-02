import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";

const ROLLS_MPS = 15;
const FAST_MPS = 24;
const CLIMBS_MPS = 11;
const NEAR_M = 40;
const EMPTY_S = 8;
const CLIMB_EMPTY_S = 6;
const MOUTH_M = 6;
const LONGEST_PIER_M = 20;
const CLEAR_M = 12;
const SOLID = ["grind_line", "anchor_field"];
const ROADS = {
  park_flume: [
    [67, 211],
    [206, 440],
  ],
  park_sinkhole: [
    [-100, -273],
    [-84, -149],
  ],
  park_crown: [
    [116, 174],
    [72, 194],
    [23, 220],
    [2, 323],
  ],
};
const CLIMBS = {
  park_track: [
    [
      [14, -4],
      [10, 64],
    ],
    [
      [4, 306],
      [-1, 400],
    ],
  ],
};
const PAIRS = [
  ["park_flume", "spill_line", [ROLLS_MPS, FAST_MPS]],
  ["park_track", "climb_line", [CLIMBS_MPS]],
];

const read = (file) => readFileSync(path.join(REPO_ROOT, "sketches/core-loop/src", file), "utf8");
const parkOf = (id) => JSON.parse(read(`world/park/${id}.json`));
const number = (file, name) =>
  Number(read(file).match(new RegExp(`^const ${name} := ([\\d.]+)$`, "m"))[1]);
const apart = (a, b) => Math.hypot(a[0] - b[0], a.at(-1) - b.at(-1));

const placeOf = (row) => row.at ?? row.slabs?.[0] ?? row.points[0];
const unlitAt = (park) => [...(park.hung_rows ?? []), ...park.activity_rows].map(placeOf);

function playedAt(id) {
  const park = parkOf(id);
  const rows = Object.values(park).filter(Array.isArray).flat();
  const shots = JSON.parse(read("world/table_shots.json"))[id].map((shot) => {
    const row = typeof shot === "string" ? rows.find((one) => one.id === shot) : shot;
    assert.ok(row, `${id}: the shot ${shot} has no row`);
    return row;
  });
  return [...shots.map(placeOf), ...unlitAt(park)];
}

function gapTo(row, spot) {
  const yaw = ((row.yaw_deg ?? 0) * Math.PI) / 180;
  const [dx, dz] = [spot[0] - row.at[0], spot[1] - row.at[1]];
  const along = Math.abs(dx * Math.cos(yaw) - dz * Math.sin(yaw)) - row.size[0] / 2;
  const across = Math.abs(dx * Math.sin(yaw) + dz * Math.cos(yaw)) - row.size[2] / 2;
  return Math.hypot(Math.max(0, along), Math.max(0, across));
}

function longestEmptyS(road, places, mps) {
  let [empty, longest] = [0, 0];
  for (let i = 1; i < road.length; i++) {
    const [from, to] = [road[i - 1], road[i]];
    const steps = Math.ceil(apart(from, to));
    for (let step = 0; step < steps; step++) {
      const at = from.map((value, axis) => value + ((to[axis] - value) * (step + 0.5)) / steps);
      const near = places.some((place) => apart(place, at) <= NEAR_M);
      empty = near ? 0 : empty + apart(from, to) / steps / mps;
      longest = Math.max(longest, empty);
    }
  }
  return longest;
}

for (const [id, road] of Object.entries(ROADS)) {
  test(`${id}: a rolling ball always has something to play with soon`, () => {
    const empty = longestEmptyS(road, playedAt(id), ROLLS_MPS);
    assert.ok(empty <= EMPTY_S, `${empty.toFixed(1)} s with nothing within ${NEAR_M} m`);
  });
}

for (const [id, roads] of Object.entries(CLIMBS))
  for (const road of roads)
    test(`${id}: a ball climbing from ${road[0]} has something to play with soon, unlit`, () => {
      const empty = longestEmptyS(road, unlitAt(parkOf(id)), CLIMBS_MPS);
      assert.ok(empty <= CLIMB_EMPTY_S, `${empty.toFixed(1)} s with nothing within ${NEAR_M} m`);
    });

test("no pier or outcrop stands in the mouth of a lit shot", () => {
  const blocked = [];
  for (const [id, shots] of Object.entries(JSON.parse(read("world/table_shots.json"))))
    for (const shot of shots.filter((one) => typeof one !== "string"))
      for (const row of parkOf(id).park_rows.filter(
        (one) =>
          SOLID.includes(one.element) && Math.max(one.size[0], one.size[2]) <= LONGEST_PIER_M,
      ))
        if (gapTo(row, shot.at) < MOUTH_M) blocked.push(`${id} ${shot.id}: ${row.id}`);
  assert.deepEqual(blocked, []);
});

test("no lit shot stands at a camp", () => {
  const crowded = [];
  for (const [id, shots] of Object.entries(JSON.parse(read("world/table_shots.json")))) {
    const park = parkOf(id);
    for (const shot of shots.filter((one) => typeof one !== "string")) {
      for (const camp of (park.home_rows ?? []).filter((row) => row.post))
        if (apart(shot.at, camp.post.at) < CLEAR_M) crowded.push(`${id} ${shot.id}: ${camp.id}`);
    }
  }
  assert.deepEqual(crowded, []);
});

for (const [id, line, speeds] of PAIRS) {
  test(`${id}: the machine rammed low can be thrown at the high one on a beat`, () => {
    const rows = parkOf(id).hung_rows ?? [];
    const low = rows.find((row) => row.id === `${line}_low`);
    const high = rows.find((row) => row.id === `${line}_high`);
    assert.ok(low && high, "the pair is gone");
    const reach = number("combat/machine_throw.gd", "REACH_M");
    const ring = number("combat/machine_throw.gd", "RING_S");
    const beat =
      (number("presentation/harmony.gd", "STEP") *
        number("presentation/harmony.gd", "STEPS_PER_BEAT")) /
      number("presentation/harmony.gd", "RATE");
    const yaw = (low.yaw_deg * Math.PI) / 180;
    const [dx, dz] = [high.at[0] - low.at[0], high.at[1] - low.at[1]];
    const ahead = dx * Math.sin(yaw) + dz * Math.cos(yaw);
    const aside = dx * Math.cos(yaw) - dz * Math.sin(yaw);
    for (const slid of [-low.slides, 0, low.slides]) {
      const inReach = ahead - Math.sqrt(reach ** 2 - (aside - slid) ** 2);
      for (const mps of speeds) {
        const open = Math.min(ring, ahead / mps) - Math.max(0, inReach / mps);
        assert.ok(
          open >= beat,
          `${mps} m/s, ${slid} m aside: ${open.toFixed(2)} s, a beat is ${beat.toFixed(2)} s`,
        );
      }
    }
  });
}
