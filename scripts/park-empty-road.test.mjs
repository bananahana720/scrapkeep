import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import {
  EMPTY_M,
  KINDS,
  NOT_COUNTED,
  PARKS,
  distance,
  emptyStretches,
  gdConst,
  measure,
  readPark,
  samplesOf,
  seenFrom,
  shortest,
  sourceLine,
  thingsOf,
  walk,
} from "./park-empty-road.mjs";

const road = (...zs) => zs.map((z) => ({ at: [0, 0, z], ride: "" }));
const thing = (kind, x, z, y = 0) => ({ kind, id: `${kind}_${x}_${z}`, of: "", line: [[x, y, z]] });
const every100 = [0, 100, 200, 300, 400, 500, 600, 700, 800].map((z) => thing("cache", 10, z));

function graphOf(nodes, links) {
  const off = [0];
  const [to, length, ride] = [[], [], []];
  for (let a = 0; a < nodes.length; a++) {
    for (const [from, target, name] of links.filter((link) => link[0] === a)) {
      to.push(target);
      length.push(Math.hypot(...nodes[from].map((v, i) => v - nodes[target][i])));
      ride.push(name === undefined ? -1 : name);
    }
    off.push(to.length);
  }
  const [x, y, z] = [0, 1, 2].map((axis) => nodes.map((node) => node[axis]));
  return { start: 0, end: nodes.length - 1, names: ["ramp"], x, y, z, off, to, length, ride };
}

function park(more = {}) {
  return {
    map: "park_test",
    play_rect: [-200, -200, 400, 1400],
    spawn: { at: [0, 0] },
    landmark: { id: "mark", at: [0, 1000], size: [10, 10, 10], beacon: [0, 1000], bay_dock: {} },
    routes: [],
    park_rows: [],
    activity_rows: [],
    contraption_rows: [],
    ...more,
  };
}

test("a road with a thing every 100 m has no empty stretch", () => {
  assert.deepEqual(emptyStretches(samplesOf(road(0, 800)), every100), []);
});

test("a planted gap is found, with its start and its end", () => {
  const planted = every100.filter((row) => row.line[0][2] !== 400 && row.line[0][2] !== 500);
  const [gap, ...others] = emptyStretches(samplesOf(road(0, 800)), planted);
  assert.equal(others.length, 0);
  assert.ok(Math.abs(gap.start[2] - 338) <= 8, `starts at ${gap.start[2]}`);
  assert.ok(Math.abs(gap.end[2] - 562) <= 8, `ends at ${gap.end[2]}`);
  assert.ok(Math.abs(gap.length - 224) <= 12, `${gap.length} m long`);
});

test("one missing thing leaves 125 m or less, and that is no empty stretch", () => {
  const planted = every100.filter((row) => row.line[0][2] !== 400);
  assert.deepEqual(emptyStretches(samplesOf(road(0, 800)), planted), []);
  assert.equal(emptyStretches(samplesOf(road(0, 800)), planted, 100).length, 1);
});

test("a gap at the very start and one up to the Warden both count", () => {
  const gaps = emptyStretches(samplesOf(road(0, 800)), [thing("cache", 0, 400)]);
  assert.deepEqual(
    gaps.map((gap) => Math.round(gap.start[2] / 10) * 10).sort((a, b) => a - b),
    [0, 440],
  );
  assert.ok(gaps.every((gap) => gap.length > EMPTY_M));
});

test("a thing far above or below the road does not fill it", () => {
  const samples = samplesOf(road(0, 300));
  assert.equal(emptyStretches(samples, [thing("cache", 0, 150, 60)]).length, 1);
  assert.equal(emptyStretches(samples, [thing("cache", 0, 150, 10)]).length, 0);
});

test("a rail lies beside the road along its whole length", () => {
  assert.equal(
    distance(
      [0, 0, 50],
      [
        [30, 0, 0],
        [30, 0, 100],
      ],
    ),
    30,
  );
  assert.equal(
    distance(
      [0, 0, 120],
      [
        [0, 0, 0],
        [0, 0, 100],
      ],
    ),
    20,
  );
});

test("a road with ramps only is not empty, but has nothing to stop for", () => {
  const ramps = every100.map((row) => ({ ...row, kind: "ramp" }));
  const way = measure("test", road(0, 800), ramps);
  assert.equal(way.length, 800);
  assert.equal(way.seconds, 32);
  assert.equal(way.empty.length, 0);
  assert.equal(way.no_stop[0].length, 800);
  assert.equal(way.first.beside.length, 4);
});

test("the way follows the graph, passes a named place and knows what is a throw", () => {
  const nodes = [
    [0, 0, 0],
    [0, 0, 100],
    [80, 0, 100],
    [0, 0, 200],
    [0, 0, 400],
  ];
  const graph = graphOf(nodes, [
    [0, 1],
    [1, 3],
    [1, 2],
    [2, 3],
    [3, 4, 0],
  ]);
  assert.equal(shortest(graph, 0).dist[4], 400);
  assert.deepEqual(
    walk(graph, []).points.map((p) => p.at),
    [0, 1, 3, 4].map((n) => nodes[n]),
  );
  const aside = walk(graph, [[80, 100]]);
  assert.equal(aside.missed, 0);
  assert.ok(aside.points.some((p) => p.at[0] === 80));
  const gaps = emptyStretches(samplesOf(aside.points), [thing("cache", 0, 200)]);
  assert.deepEqual(
    gaps.map((gap) => gap.air_m > 100),
    [false, true],
  );
  assert.equal(walk(graph, [[500, 500]]).missed, 1);
});

test("a machine of an unknown kind stops the tool", () => {
  const rows = park({ contraption_rows: [{ id: "new", kind: "catapult", at: [0, 0] }] });
  assert.throws(() => thingsOf(rows), /catapult/);
});

test("a nest that sleeps does not stand there", () => {
  const nest = (id, dormant) => ({ id, dormant, enemy: "chaser", post: { at: [0, 0] } });
  const list = thingsOf(park({ home_rows: [nest("up", false), nest("asleep", true)] }));
  assert.deepEqual(
    list.filter((row) => row.kind === "nest").map((row) => row.id),
    ["up"],
  );
});

test("reads a table out of a script", () => {
  const text =
    'const A := 1\nconst ROWS := {\n\t"m": [{"at": Vector2(-3.5, 4), "on": true}], # "x"\n\t2: [CAMP, {}],\n}\n';
  assert.deepEqual(gdConst(text, "ROWS"), { m: [{ at: [-3.5, 4], on: true }], 2: [null, {}] });
  assert.throws(() => gdConst(text, "GONE"), /no const GONE/);
});

test("every kind names a line of the code that is still there", () => {
  for (const [kind, row] of Object.entries(KINDS)) {
    assert.match(sourceLine(REPO_ROOT, row.built).where, /\.gd:\d+$/, kind);
    const seen = seenFrom(REPO_ROOT, kind);
    if (seen) assert.ok(seen.metres > 0, `${kind} is drawn from ${seen.metres}`);
  }
  for (const [, file, text] of NOT_COUNTED) sourceLine(REPO_ROOT, [file, text]);
});

test("the committed parks: the way is as long as the bake says, and a planted gap is found", () => {
  for (const id of PARKS) {
    const read = readPark(REPO_ROOT, id);
    const file = path.join(REPO_ROOT, "sketches/core-loop/assets/park", id, "graph.json");
    const bake = JSON.parse(readFileSync(file, "utf8"));
    assert.equal(read.graph.x.length, bake.nodes);
    const metres = shortest(read.graph, read.graph.start).dist[read.graph.end];
    assert.ok(Math.abs(metres - bake.spawn_beacon_m) < 1, `${id}: ${metres}`);
    const samples = samplesOf(walk(read.graph, []).points);
    const middle = samples[samples.length >> 1].at;
    const cleared = read.things.filter((row) => distance(middle, row.line) > 200);
    const gaps = emptyStretches(samples, cleared);
    assert.ok(
      gaps.some((gap) =>
        samples.some(
          (s) => s.at === middle && gap.from <= s.along && s.along <= gap.from + gap.length,
        ),
      ),
      `${id}: no gap round ${middle}`,
    );
  }
});

test("in the air only the distance on the map counts, on the ground the height does too", () => {
  const below = [thing("cache", 0, 100, -60)];
  const flight = [road(0)[0], { at: [0, 0, 200], ride: "throw" }];
  assert.equal(emptyStretches(samplesOf(road(0, 200)), below).length, 1);
  assert.equal(emptyStretches(samplesOf(flight), below).length, 0);
});

test("things stand where a headless start of the game showed them", () => {
  const seen = [
    ["park_flume", "ramp", "tally_field_kicker", [-195, 38, 80]],
    ["park_flume", "ramp", "bench_coping_kicker", [-4.8, 5, 438]],
    ["park_islands", "smash", "fin_cloths", [0, 114, -236]],
    ["park_crown", "smash", "yard_peg_1", [-76, 63.6, -198]],
    ["park_sinkhole", "tube", "corkscrew_1", [0, -76, -116]],
    ["park_sinkhole", "tube", "ring_tube_3", [-70.2, -90.3, 277.3]],
    ["park_pit", "blast", "west_face", [-201.5, -60, 108]],
    ["park_dam", "crew", "bank_crew", [71.5, 132.3, -146]],
  ];
  for (const [park, kind, id, at] of seen) {
    const rows = readPark(REPO_ROOT, park).things.filter((t) => t.kind === kind && t.id === id);
    const off = Math.min(...rows.map((row) => distance(at, row.line)));
    assert.ok(off < 8, `${park} ${id} is ${off} m off`);
  }
});
