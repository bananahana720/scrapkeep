#!/usr/bin/env node
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { zstdDecompressSync } from "node:zlib";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { readGround } from "./park-places.mjs";

export const PARKS = [
  "park_dam",
  "park_flume",
  "park_pit",
  "park_sinkhole",
  "park_islands",
  "park_crown",
];
export const SPEED_MPS = 25;
export const NEAR_M = 40;
export const EMPTY_M = 125;
export const FIRST_M = 300;
const SAMPLE_M = 1;
const PATH_EVERY = 10;
const PROJECT = "sketches/core-loop";
const HELP = `Where a park's road offers nothing. Reads the committed park data, changes nothing.

  node scripts/park-empty-road.mjs [park_dam ...]

  --kinds    what counts, where the code builds it, from how far it is drawn
  --ways     every way in full, with what lies beside it
  --json     everything as JSON

A thing lies beside the road within ${NEAR_M} m, measured in space, so a rail far below does not
count. In the air (zips, throws, glides) only the map distance counts: the graph keeps no flight
height. A stretch longer than ${EMPTY_M} m (${EMPTY_M / SPEED_MPS} s at ${SPEED_MPS} m/s) without one is empty.
"stop" things are worth a halt: jobs, caches, fights, shops. "play" things are used in passing:
ramps, rails, hook posts, machines, pieces to smash. A stretch can be empty of both or of "stop".`;

const WORLD = "src/world/world.gd";
const JOBS = "src/world/activities.gd";
const MACHINES = "src/world/contraptions.gd";
const EXTRAS = "src/world/interact.gd";
const SITE_SEEN = [JOBS, "const SITE_VIEW_END_M := "];
const PROP_SEEN = [JOBS, "const PROP_VIEW_END_M := "];
const PART_SEEN = [MACHINES, "const PART_VIEW_END_M := "];
const PIECE_SEEN = ["src/world/destructibles.gd", "const VIEW_END_M := "];
const SMOKE_SEEN = ["src/presentation/site_markers.gd", "const FAR_GONE_M := "];
const SMOKE = "its smoke column fades from 450 m on; the thing itself has no draw limit";
const NO_LIMIT = "no draw limit set, read off in a headless start";
const ROW_DRAWN = "drawn from 700 to 900 m, read off in a headless start";

export const KINDS = {
  job: { use: "stop", built: [JOBS, "for authored in map.activity_sites:"], seen: SITE_SEEN },
  cache: { use: "stop", built: [JOBS, "func _build_cache(s: Site)"], seen: SITE_SEEN },
  room: {
    use: "stop",
    built: [JOBS, "for room_spec in Secrets.stage_room_sites("],
    seen: SITE_SEEN,
  },
  nest: {
    use: "stop",
    built: [WORLD, "func host_home_body(home_id: String)"],
    seen: SMOKE_SEEN,
    note: SMOKE,
  },
  crew: {
    use: "stop",
    built: [WORLD, "for kind in [Stoplogs, CanalRake, PigRun, HungLine"],
    seen: ["src/world/hung_machine.gd", "const AWAKE_M := "],
    note: "is not there at all before",
  },
  guard: { use: "stop", built: ["src/world/part_guard.gd", "return GuardRows.of("] },
  rogue: {
    use: "stop",
    built: [WORLD, "rogue = ctx.spawner.spawn_enemy(String(plan.kind)"],
    seen: SMOKE_SEEN,
    note: "only its smoke stands there; it comes when the ball is within its row's wakes_m",
  },
  warden: {
    use: "stop",
    built: ["src/world/park/park_map.gd", 'beacon = _v2(mark["beacon"])'],
    drawn: NO_LIMIT,
  },
  cage: {
    use: "stop",
    built: ["src/world/rescue_site.gd", "specs.append_array(map.rescue_sites)"],
    seen: SMOKE_SEEN,
    note: SMOKE,
  },
  rack: {
    use: "stop",
    built: ["src/build/hook_racks.gd", "func _raise_spot(at: Vector2, spot: Dictionary)"],
    seen: ["src/build/hook_racks.gd", "const BUILD_M := "],
    note: "is not there at all before; stands up to 22 m from its point; a gift rack only while the first part of the run is not taken",
  },
  stay: {
    use: "stop",
    built: ["src/world/stay_place.gd", 'return park.get("stay_rows", [])'],
    drawn: NO_LIMIT,
  },
  crate: {
    use: "stop",
    built: [
      EXTRAS,
      'queued.append({"d2": pat.distance_squared_to(spawn_at), "spec": spec, "relic_only": false})',
    ],
    drawn: NO_LIMIT,
  },
  relic: {
    use: "stop",
    built: [EXTRAS, "spot = Interactables.relic_spot_for(map_id)"],
    drawn: NO_LIMIT,
  },
  risk: {
    use: "stop",
    built: [EXTRAS, "for payload in RiskSites.risk_payloads(map_id, m.park):"],
    drawn: NO_LIMIT,
  },
  door: { use: "stop", built: [MACHINES, "item = _build_valve(spec)"], seen: PART_SEEN },
  ward: { use: "stop", built: ["src/core/secrets.gd", "static func ward_sites("], seen: PROP_SEEN },
  plate: {
    use: "play",
    built: [JOBS, "for spec in Secrets.plate_sites(map.park):"],
    seen: PROP_SEEN,
  },
  launcher: { use: "play", built: [MACHINES, "item = _build_launcher(spec)"], seen: PART_SEEN },
  lift: { use: "play", built: [MACHINES, "item = _build_lift(spec)"], seen: PART_SEEN },
  zip: { use: "play", built: [MACHINES, "item = _build_cable(spec)"], seen: PART_SEEN },
  thermal: { use: "play", built: [MACHINES, "item = _build_thermal(spec)"], seen: PART_SEEN },
  barge: { use: "play", built: [MACHINES, "item = _build_barge(spec)"], seen: PART_SEEN },
  slick: { use: "play", built: [MACHINES, "item = _build_glaze(spec, incremental)"] },
  tube: { use: "play", built: [MACHINES, 'item["tube"].build()'], drawn: NO_LIMIT },
  catch_wall: { use: "play", built: [MACHINES, 'item["wall"].build(spec, ground)'] },
  ramp: {
    use: "play",
    built: ["src/world/park/park_map.gd", 'if String(row["element"]) != "kicker":'],
    drawn: ROW_DRAWN,
  },
  rail: {
    use: "play",
    built: ["src/world/ride_rail.gd", "static func extract_map_rails(map)"],
    drawn: ROW_DRAWN,
  },
  hook_post: {
    use: "play",
    built: ["src/world/park/park_recipes.gd", "static func field_posts(rows: Array, zones: Array)"],
    note: "the tool leaves out the game's shuffle, a post is up to 7 m off",
  },
  smash: { use: "play", built: [WORLD, "func _host_destructibles(map)"], seen: PIECE_SEEN },
  machine: {
    use: "play",
    built: [WORLD, "for kind in [Stoplogs, CanalRake, PigRun, HungLine"],
    drawn: NO_LIMIT,
  },
  load: { use: "play", built: [WORLD, "falls = PitProps.new()"], drawn: NO_LIMIT },
  blast: { use: "play", built: [WORLD, "blasts = PitBlast.new()"], drawn: NO_LIMIT },
  throw: { use: "play", built: [WORLD, "for row in ThrowLine.rows_of("], drawn: NO_LIMIT },
  chute: {
    use: "play",
    built: [WORLD, 'for row in park.get("chute_rows", []):'],
    seen: ["src/world/flume_chute.gd", "const VIEW_END_M := "],
  },
  slabs: {
    use: "play",
    built: [WORLD, 'for row in park.get("domino_rows", []):'],
    seen: ["src/world/domino_view.gd", "const VIEW_END_M := "],
  },
  fender: {
    use: "play",
    built: [WORLD, "var fenders := FenderRows.of("],
    seen: ["src/world/fender_view.gd", "const VIEW_END_M := "],
  },
};

export const NOT_COUNTED = [
  [
    "two hidden finds per park",
    JOBS,
    "var finds := Secrets.find_sites(",
    "each stands in one of two places, by run",
  ],
  [
    "drawn rooms and caches",
    JOBS,
    "for drawn_spec in PocketDraw.stage_sites(",
    "places drawn per run",
  ],
  ["trade counter", JOBS, "TradePockets.stage_site(", "place drawn per run"],
  [
    "contract stand",
    EXTRAS,
    "TradePockets.stage_contract_devices(",
    "beside the relic, only in some runs",
  ],
  [
    "survey posts",
    "src/world/survey_posts.gd",
    "func build(stage: int, reserved: Array)",
    "on the scrap line, one row in some of the slots, by run",
  ],
  [
    "crates and weigh gate before the Warden",
    "src/world/bowl_approach.gd",
    "static func plan_for(map",
    "on the last 720 m of the scrap line, where the ground is level",
  ],
  [
    "works haulers",
    "src/world/neutral_works.gd",
    "func _pick_park_spots(",
    "a few machines at places drawn per run",
  ],
  [
    "packs that come to the ball",
    "src/world/director.gd",
    "func _timer_pack(",
    "by clock, anywhere",
  ],
  [
    "crew round the Warden",
    "src/world/stage_locks.gd",
    "func _land_sentry(",
    "comes when the ball is near the Warden",
  ],
  [
    "ropes of the islands' Warden",
    "src/combat/warden_islands.gd",
    "_view = Moorings.new()",
    "part of the last fight, their feet lie up to 180 m from it",
  ],
  [
    "floods, landings, storms",
    "src/world/event_director.gd",
    'for row in _park.get("event_rows", []):',
    "by clock",
  ],
  [
    "stocktake yards",
    JOBS,
    "func survival_spec(map, kind: String)",
    "option is off unless switched on",
  ],
  [
    "scrap line",
    "src/build/build.gd",
    "scrap.lay_trail(",
    "lies along the whole floor way, so it marks no place",
  ],
  [
    "props, litter, water, shape of the ground",
    "src/presentation/park_props.gd",
    "static func expand(",
    "to look at or to roll on",
  ],
];

export function sourceLine(root, [file, text]) {
  const lines = readFileSync(path.join(root, PROJECT, file), "utf8").split("\n");
  const at = lines.findIndex((line) => line.includes(text));
  if (at < 0) throw new Error(`${file} no longer has: ${text}`);
  return { where: `${file}:${at + 1}`, line: lines[at] };
}

export function seenFrom(root, kind) {
  const seen = KINDS[kind].seen;
  if (!seen) return null;
  const { where, line } = sourceLine(root, seen);
  return { metres: Number(line.split(":=")[1]), where };
}

export function gdConst(text, name) {
  const start = text.indexOf(`const ${name} := `);
  if (start < 0) throw new Error(`no const ${name}`);
  let at = start + `const ${name} := `.length;
  const skip = () => {
    for (;;) {
      while (/\s/.test(text[at] ?? "")) at++;
      if (text[at] !== "#") return;
      while (at < text.length && text[at] !== "\n") at++;
    }
  };
  const list = (close, item) => {
    at++;
    for (skip(); text[at] !== close; skip()) {
      if (at >= text.length) throw new Error(`const ${name} has no end`);
      item();
      skip();
      if (text[at] === ",") at++;
    }
    at++;
  };
  const value = () => {
    skip();
    if (text[at] === "{") {
      const out = {};
      list("}", () => {
        const key = value();
        skip();
        if (text[at] !== ":") throw new Error(`const ${name}: a key without a value`);
        at++;
        out[key] = value();
      });
      return out;
    }
    if (text[at] === "[" || text[at] === "(") {
      const out = [];
      list(text[at] === "[" ? "]" : ")", () => out.push(value()));
      return out;
    }
    const word = /"(?:[^"\\]|\\.)*"|-?\d+(?:\.\d+)?|[A-Za-z_][\w.]*/y;
    word.lastIndex = at;
    const hit = word.exec(text);
    if (!hit) throw new Error(`const ${name}: cannot read "${text.slice(at, at + 20)}"`);
    at = word.lastIndex;
    if (hit[0][0] === '"') return hit[0].slice(1, -1);
    if (/^[-\d]/.test(hit[0])) return Number(hit[0]);
    if (text[at] === "(") return value();
    return hit[0] === "true" ? true : hit[0] === "false" ? false : null;
  };
  return value();
}

function unpack(file) {
  const block = file.readUInt32LE(8);
  const length = file.readUInt32LE(12);
  const count = Math.floor(length / block) + 1;
  const parts = [];
  let at = 16 + 4 * count;
  for (let i = 0; i < count; i++) {
    const size = file.readUInt32LE(16 + 4 * i);
    if (size > 0) parts.push(zstdDecompressSync(file.subarray(at, at + size)));
    at += size;
  }
  return Buffer.concat(parts).subarray(0, length);
}

export function readGraph(file) {
  const bytes = unpack(file);
  if (bytes.toString("latin1", 0, 4) !== "SKPG") throw new Error("this is no park graph");
  const nodes = bytes.readUInt32LE(8);
  const edges = bytes.readUInt32LE(12);
  const nameCount = bytes.readUInt32LE(16);
  const start = bytes.readInt32LE(20);
  const end = bytes.readInt32LE(24);
  let at = 28;
  const names = [];
  for (let i = 0; i < nameCount; i++) {
    const size = bytes.readUInt32LE(at);
    names.push(bytes.toString("utf8", at + 4, at + 4 + size));
    at += 4 + size;
  }
  const column = (Type, count) => {
    const from = bytes.byteOffset + at;
    at += 4 * count;
    return new Type(bytes.buffer.slice(from, from + 4 * count));
  };
  const [x, y, z] = [0, 0, 0].map(() => column(Float32Array, nodes));
  const flags = column(Int32Array, nodes);
  column(Int32Array, nodes);
  column(Float32Array, nodes);
  column(Float32Array, nodes);
  const off = column(Int32Array, nodes + 1);
  const to = column(Int32Array, edges);
  const length = column(Float32Array, edges);
  const ride = column(Int32Array, edges);
  return { start, end, names, x, y, z, flags, off, to, length, ride };
}

export function shortest(graph, from, to = -1) {
  const count = graph.x.length;
  const dist = new Float64Array(count).fill(Infinity);
  const edge = new Int32Array(count).fill(-1);
  const prev = new Int32Array(count).fill(-1);
  const heap = [[0, from]];
  dist[from] = 0;
  const push = (item) => {
    let i = heap.push(item) - 1;
    while (i > 0 && heap[(i - 1) >> 1][0] > item[0]) {
      heap[i] = heap[(i - 1) >> 1];
      i = (i - 1) >> 1;
    }
    heap[i] = item;
  };
  const pop = () => {
    const top = heap[0];
    const last = heap.pop();
    if (heap.length === 0) return top;
    let i = 0;
    for (;;) {
      let child = 2 * i + 1;
      if (child >= heap.length) break;
      if (child + 1 < heap.length && heap[child + 1][0] < heap[child][0]) child++;
      if (heap[child][0] >= last[0]) break;
      heap[i] = heap[child];
      i = child;
    }
    heap[i] = last;
    return top;
  };
  while (heap.length > 0) {
    const [d, node] = pop();
    if (d > dist[node]) continue;
    if (node === to) break;
    for (let e = graph.off[node]; e < graph.off[node + 1]; e++) {
      const next = graph.to[e];
      if (d + graph.length[e] >= dist[next]) continue;
      dist[next] = d + graph.length[e];
      prev[next] = node;
      edge[next] = e;
      push([dist[next], next]);
    }
  }
  return { dist, prev, edge };
}

const pointOf = (graph, node) => [graph.x[node], graph.y[node], graph.z[node]];
const flat = (a, b) => Math.hypot(a[0] - b[0], a.at(-1) - b.at(-1));

function trace(graph, found, to) {
  const out = [];
  for (let node = to; found.prev[node] >= 0; node = found.prev[node]) {
    const ride = graph.ride[found.edge[node]];
    out.push({ at: pointOf(graph, node), ride: ride < 0 ? "" : graph.names[ride] });
  }
  return out.reverse();
}

function nodesNear(graph, at, reach) {
  const out = [];
  for (let node = 0; node < graph.x.length; node++) {
    if (graph.off[node] === graph.off[node + 1]) continue;
    const d = Math.hypot(graph.x[node] - at[0], graph.z[node] - at.at(-1));
    if (d <= reach) out.push([d, node]);
  }
  return out.sort((a, b) => a[0] - b[0]).map((pair) => pair[1]);
}

const STRAY = 1.6;
const STRAY_M = 40;

export function walk(graph, stops, end = graph.end) {
  const way = [{ at: pointOf(graph, graph.start), ride: "" }];
  let node = graph.start;
  let missed = 0;
  for (const stop of [...stops, null]) {
    const target = stop ? nodesNear(graph, stop, 12) : [end];
    const found = shortest(graph, node, stop ? -1 : end);
    const next = target.find((n) => {
      const direct = flat(pointOf(graph, node), pointOf(graph, n));
      return found.dist[n] <= (stop?.far ? Infinity : direct * STRAY + STRAY_M);
    });
    if (next === undefined && stop) {
      missed++;
      continue;
    }
    if (!Number.isFinite(found.dist[end]) && !stop) return null;
    way.push(...trace(graph, found, next ?? end));
    node = next ?? end;
  }
  return { points: way, missed };
}

export function samplesOf(points) {
  const out = [];
  let along = 0;
  for (let i = 1; i < points.length; i++) {
    const [a, b] = [points[i - 1].at, points[i].at];
    const size = flat(a, b);
    const steps = Math.max(1, Math.ceil(size / SAMPLE_M));
    for (let k = 0; k < steps; k++) {
      const t = k / steps;
      out.push({
        along: along + size * t,
        at: a.map((v, axis) => v + (b[axis] - v) * t),
        air: points[i].ride !== "",
      });
    }
    along += size;
  }
  out.push({ along, at: points.at(-1).at, air: false });
  return out;
}

export function distance(at, line) {
  let best = Infinity;
  for (let i = 0; i < Math.max(1, line.length - 1); i++) {
    const a = line[i];
    const b = line[i + 1] ?? a;
    const ab = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
    const size = ab[0] ** 2 + ab[1] ** 2 + ab[2] ** 2;
    const dot = (at[0] - a[0]) * ab[0] + (at[1] - a[1]) * ab[1] + (at[2] - a[2]) * ab[2];
    const t = size > 0 ? Math.min(1, Math.max(0, dot / size)) : 0;
    best = Math.min(
      best,
      Math.hypot(at[0] - a[0] - ab[0] * t, at[1] - a[1] - ab[1] * t, at[2] - a[2] - ab[2] * t),
    );
  }
  return best;
}

const near = ({ at, air }, { line }) =>
  (air
    ? distance(
        [at[0], 0, at[2]],
        line.map((p) => [p[0], 0, p[2]]),
      )
    : distance(at, line)) <= NEAR_M;

export function emptyStretches(samples, things, longer = EMPTY_M) {
  const out = [];
  let from = null;
  const close = (last) => {
    if (from && last.along - from.along > longer) {
      const inside = samples.filter((s) => s.along >= from.along && s.along < last.along);
      const air = inside.filter((s) => s.air).length / Math.max(1, inside.length);
      const length = last.along - from.along;
      const trail = [...inside.filter((_, i) => i % PATH_EVERY === 0), last].map((s) => s.at);
      out.push({
        length,
        from: from.along,
        start: from.at,
        end: last.at,
        air_m: length * air,
        trail,
      });
    }
    from = null;
  };
  let last = samples[0];
  for (const sample of samples) {
    if (things.some((thing) => near(sample, thing))) close(last);
    else from ??= sample;
    last = sample;
  }
  close(last);
  return out.sort((a, b) => b.length - a.length);
}

export function beside(samples, things) {
  const out = [];
  for (const thing of things) {
    const first = samples.find((s) => near(s, thing));
    if (first) out.push({ ...thing, along: first.along });
  }
  return out.sort((a, b) => a.along - b.along);
}

export function measure(name, points, things) {
  const samples = samplesOf(points);
  const length = samples.at(-1).along;
  const stops = things.filter((thing) => KINDS[thing.kind].use === "stop");
  const first = samples.filter((s) => s.along <= FIRST_M);
  return {
    name,
    length,
    seconds: length / SPEED_MPS,
    beside: beside(samples, things),
    empty: emptyStretches(samples, things),
    no_stop: emptyStretches(samples, stops),
    first: { beside: beside(first, things), empty: emptyStretches(first, things, 0).slice(0, 1) },
  };
}

const turn = (yaw) => [Math.sin((yaw * Math.PI) / 180), Math.cos((yaw * Math.PI) / 180)];

function box(row, margin) {
  const [ax, az] = turn(row.yaw_deg ?? 0);
  const [dx, dz] = [margin.x - row.at[0], margin.z - row.at[1]];
  return [Math.abs(dx * ax + dz * az), Math.abs(dx * az - dz * ax)];
}

const POST = { pitch: 20, room: 8, runout: 10, side: 6, lane: 20, edge: 12 };
const isField = (row) => /^(greybox:anchor_field|anchor_\w+)$/.test(row.recipe ?? "");

function spansPark(row, park) {
  const recipe = row.recipe ?? "";
  const band =
    row.edge_kit ||
    recipe === "" ||
    recipe === "scatter" ||
    /^(greybox:|mesa_shelf_edge)/.test(recipe);
  if (!band || !row.stamp || row.y != null) return false;
  const [sin, cos] = turn(row.yaw_deg ?? 0);
  return row.size[2] >= Math.abs(cos) * park.play_rect[2] + Math.abs(sin) * park.play_rect[3];
}

function hookPosts(park) {
  const rows = park.park_rows;
  const solid = [park.landmark];
  const middle = new Map([
    ["landmark", [park.landmark.beacon]],
    ["drop_in", [park.spawn.at]],
  ]);
  for (const row of park.activity_rows) middle.set(row.id, [row.at]);
  const ends = new Map(middle);
  for (const row of rows) {
    const [sin, cos] = turn(row.yaw_deg ?? 0);
    const half = row.size[0] / 2;
    middle.set(row.id, [row.at]);
    ends.set(row.id, [
      [row.at[0] - sin * half, row.at[1] - cos * half],
      [row.at[0] + sin * half, row.at[1] + cos * half],
    ]);
    const deck = row.element === "sky_island" && row.stamp === "canopy";
    if (
      !isField(row) &&
      !/^(ground|anchor_field)$/.test(row.element) &&
      !spansPark(row, park) &&
      !deck
    )
      solid.push(row);
  }
  const lanes = [];
  const lay = (chain, places) => {
    for (let i = 1; i < chain.length; i++) {
      const pairs = (places.get(chain[i - 1]) ?? []).flatMap((a) =>
        (places.get(chain[i]) ?? []).map((b) => [a, b]),
      );
      const best = pairs.sort((p, q) => flat(...p) - flat(...q))[0];
      if (best && flat(...best) > 0.001) lanes.push(best);
    }
  };
  lay(park.waymarks ?? [], middle);
  for (const route of park.routes) lay([route.from, ...route.via, route.to], ends);
  const free = (p) =>
    !lanes.some(([a, b]) => {
      const ab = [b[0] - a[0], b[1] - a[1]];
      const dot = (p[0] - a[0]) * ab[0] + (p[1] - a[1]) * ab[1];
      const t = Math.min(1, Math.max(0, dot / (ab[0] ** 2 + ab[1] ** 2)));
      return Math.hypot(p[0] - a[0] - ab[0] * t, p[1] - a[1] - ab[1] * t) <= POST.lane + 4;
    }) &&
    !solid.some((row) => {
      const [along, across] = box(row, { x: p[0], z: p[1] });
      return (
        along <= row.size[0] / 2 + 4 + POST.runout && across <= row.size[2] / 2 + 4 + POST.side
      );
    });
  const fields = [];
  for (const row of rows.filter(isField)) {
    const [half, wide] = [row.size[0] / 2, row.size[2] / 2];
    const [sin, cos] = turn(row.yaw_deg ?? 0);
    const deep = Math.floor((2 * half) / POST.pitch);
    const broad = Math.floor((2 * wide) / POST.pitch);
    const mine = [];
    const add = (p, gap) => {
      const [along, across] = box(row, { x: p[0], z: p[1] });
      if (along > half + 0.001 || across > wide + 0.001 || !free(p)) return;
      if (gap && mine.some((q) => flat(p, q) < gap)) return;
      mine.push(p);
    };
    for (let j = 0; j <= deep; j++) {
      const lz = (j - deep / 2) * POST.pitch;
      const first = (-broad * POST.pitch) / 2 + (j % 2) * (POST.pitch / 2);
      for (let lx = first; lx <= wide + 0.001; lx += POST.pitch)
        add([row.at[0] + cos * lx + sin * lz, row.at[1] - sin * lx + cos * lz], 0);
    }
    for (const [a, b] of lanes) {
      const size = flat(a, b);
      const dir = [(b[0] - a[0]) / size, (b[1] - a[1]) / size];
      const aside = POST.lane + 4.5;
      for (let s = 0; s <= size + 0.001; s += POST.edge)
        for (const side of [aside, -aside])
          add([a[0] + dir[0] * s - dir[1] * side, a[1] + dir[1] * s + dir[0] * side], POST.room);
    }
    fields.push({ id: row.id, posts: mine });
  }
  const kept = [];
  for (const field of fields.sort((a, b) => (b.posts.length === 1) - (a.posts.length === 1))) {
    const mine = field.posts.filter((p) => kept.every((q) => flat(p, q.at) >= POST.room));
    kept.push(...mine.map((at) => ({ id: field.id, at })));
  }
  return kept;
}

function railLine(row) {
  const isRail =
    row.verb === "grind" || (/^(grind_line|rail)$/.test(row.element) && row.verb !== "swing");
  const span = Math.max(row.size[0], row.size[2]);
  if (!isRail || span < 6 || row.size[1] > span) return null;
  const [sin, cos] = turn(row.yaw_deg ?? 0);
  const along = row.size[0] >= row.size[2] ? [sin, cos] : [cos, -sin];
  const high = (row.y ?? null) === null ? null : row.y + row.size[1] / 2;
  return [-span / 2, span / 2].map((s) => {
    const flatPoint = [row.at[0] + along[0] * s, row.at[1] + along[1] * s];
    return high === null ? flatPoint : [flatPoint[0], high, flatPoint[1]];
  });
}

function wallLine(spec) {
  const steps = 8;
  const out = [spec.from];
  const step = (spec.radius * Math.abs(spec.turn_deg) * Math.PI) / 180 / steps;
  for (let i = 0; i < steps; i++) {
    const [sin, cos] = turn(spec.heading_deg + (spec.turn_deg * (i + 0.5)) / steps);
    out.push([out[i][0] + sin * step, out[i][1] + cos * step]);
  }
  return out;
}

const TUBE_EASE_M = 24;

function tubeLine(spec) {
  const ahead = turn(spec.heading_deg);
  const [side, on] = turn(spec.yaw_deg);
  const [up, level] = turn(spec.rise_deg);
  const to = [
    level * (on * ahead[0] + side * ahead[1]),
    up,
    level * (on * ahead[1] - side * ahead[0]),
  ];
  const first = [ahead[0], 0, ahead[1]];
  const along = first[0] * to[0] + first[2] * to[2];
  const off = to.map((v, axis) => v - first[axis] * along);
  const size = Math.hypot(...off);
  const straight = spec.lead_m + spec.turn_m + TUBE_EASE_M + spec.tail_m;
  const at = (s) => spec.from.map((v, axis) => v + first[axis] * s);
  const out = [at(-spec.mouth[2]), at(straight)];
  if (size < 0.001) return out;
  const once = Math.acos(along);
  const bend = spec.return_m ? once * Math.round(Math.PI / once) : once;
  const steps = 8;
  const go = (angle, s, r) =>
    out
      .at(1)
      .map(
        (v, axis) =>
          v +
          (r * Math.sin(angle) + s * Math.cos(angle)) * first[axis] +
          ((r * (1 - Math.cos(angle)) + s * Math.sin(angle)) * off[axis]) / size,
      );
  for (let i = 1; i <= steps; i++) out.push(go((bend * i) / steps, 0, spec.bend_r));
  if (spec.return_m) out.push(go(bend, spec.return_m, spec.bend_r));
  return out;
}

function blastEdge(row, height) {
  const [sin, cos] = turn(row.yaw_deg);
  const [deep, , wide] = row.size;
  const top = height(row.at[0] - sin * 3, row.at[1] - cos * 3);
  const corner = (z, x) => [row.at[0] + sin * z + cos * x, top, row.at[1] + cos * z - sin * x];
  return [
    corner(0, -wide / 2),
    corner(deep, -wide / 2),
    corner(deep, wide / 2),
    corner(0, wide / 2),
    corner(0, -wide / 2),
  ];
}

const ON_GROUND = /^(lacing_peg|storm_kite|meter_cabinet|freight_bale|freight_barrel)$/;

export function thingsOf(park, extra = {}, height = () => 0) {
  const out = [];
  const add = (kind, id, points, of = "") => {
    const line = points.map((p) => (p.length === 3 ? p : [p[0], height(p[0], p[1]), p[1]]));
    out.push({ kind, id, of, line });
  };
  const one = (kind, rows, of = () => "") => {
    for (const row of rows ?? []) add(kind, row.id, [row.at], of(row));
  };
  const rowAt = new Map(park.park_rows.map((row) => [row.id, row.at]));
  for (const row of park.activity_rows ?? [])
    add(row.activity === "cracked_cache" ? "cache" : "job", row.id, [row.at], row.activity);
  add("warden", "warden", [park.landmark.beacon]);
  one("cage", park.rescue_rows);
  one("rack", park.ring_rows, (row) => row.kind);
  for (const row of park.home_rows ?? [])
    if (!row.dormant) add("nest", row.id, [row.post?.at ?? rowAt.get(row.site)], row.enemy);
  for (const row of park.crew_rows ?? []) add("crew", row.id, row.stand, row.kind);
  for (const row of park.hung_rows ?? []) add("crew", row.id, [row.at], row.kind);
  for (const row of [...(park.rake_rows ?? []), ...(park.stoplog_rows ?? [])])
    add("machine", row.id, [row.at]);
  for (const row of park.pig_rows ?? []) add("machine", row.id, [row.muzzle]);
  for (const row of park.tank_rows ?? []) add("machine", row.id, [row.run[0].slice(0, 2)]);
  for (const row of park.stay_rows ?? []) add("stay", row.id, [row.hit.at]);
  for (const spec of park.contraption_rows ?? []) {
    if (spec.kind === "cable") add("zip", spec.id, [spec.from, spec.to]);
    else if (spec.kind === "barge") add("barge", spec.id, [spec.a, spec.b]);
    else if (spec.kind === "water_tube") add("tube", spec.id, tubeLine(spec));
    else if (spec.kind === "catch_wall") add("catch_wall", spec.id, wallLine(spec));
    else if (spec.kind === "valve") add("door", spec.id, [spec.at, spec.door.at], spec.kind);
    else if (spec.kind === "cracked_wall") add("door", spec.id, [spec.at], spec.kind);
    else if (spec.kind === "glaze") {
      for (const [i, [x, z, yaw, size]] of spec.strips.entries()) {
        const [sin, cos] = turn(yaw);
        const ends = [-size / 2, size / 2].map((s) => [x + sin * s, z + cos * s]);
        add("slick", `${spec.id}_${i + 1}`, ends);
      }
    } else if (KINDS[spec.kind]) add(spec.kind, spec.id, [spec.at]);
    else
      throw new Error(`${park.map}: ${spec.id} is a ${spec.kind}, which this tool does not know`);
  }
  for (const row of park.park_rows) {
    const rail = railLine(row);
    if (rail) add("rail", row.id, rail);
    else if (row.element === "kicker" || row.verb === "launch")
      add("ramp", row.id, [row.y == null ? row.at : [row.at[0], row.y, row.at[1]]]);
    if ((extra.fragments ?? []).includes(row.fragment)) add("plate", row.id, [row.at]);
  }
  if ((extra.fragments ?? []).includes(park.landmark.fragment))
    add("plate", "landmark", [park.landmark.bay_dock.at]);
  for (const post of hookPosts(park)) add("hook_post", post.id, [post.at]);
  for (const row of park.destructible_rows ?? [])
    add("smash", row.id, [
      row.at.length === 3 && (row.ground_offset != null || ON_GROUND.test(row.family ?? ""))
        ? [row.at[0], row.at[2]]
        : row.at,
    ]);
  for (const row of park.smash_rows ?? [])
    for (const at of row.at)
      add("smash", row.id, [at.length > 3 ? [at[0], at[3], at[1]] : at.slice(0, 2)]);
  one("load", park.fall_rows, (row) => row.kind);
  for (const row of park.chute_rows ?? []) add("chute", row.id, row.points);
  for (const row of park.trough_rows ?? []) add("chute", row.id, row.points);
  for (const row of park.domino_rows ?? []) add("slabs", row.id, row.slabs);
  for (const row of extra.blasts ?? []) {
    add("blast", row.id, blastEdge(row, height));
    add("blast", `${row.id}_post`, [row.post]);
  }
  for (const row of extra.throws ?? []) one("throw", row.machines);
  for (const at of extra.fenders?.drums ?? []) add("fender", extra.fenders.id, [at]);
  one("guard", extra.guards);
  one("rogue", extra.sites?.rogue_places);
  for (const row of extra.sites?.risk_rows ?? [])
    add("risk", row.id, [row.payload.at], row.payload.kind);
  one("crate", extra.placements, (row) => row.device);
  if (extra.relic) add("relic", "relic", [extra.relic]);
  one("room", extra.rooms);
  one("ward", extra.wards);
  return out;
}

export function readPark(root, id) {
  const at = (file) => path.join(root, PROJECT, file);
  const json = (file) => (existsSync(at(file)) ? JSON.parse(readFileSync(at(file), "utf8")) : null);
  const rows = (file, name) => gdConst(readFileSync(at(file), "utf8"), name);
  const park = json(`src/world/park/${id}.json`);
  const ofPark = (table) =>
    Object.entries(table)
      .filter(([, row]) => row.map === id)
      .map(([key, row]) => ({ ...row, id: key }));
  const secrets = "src/core/secrets.gd";
  const defs = "src/core/park_defs.gd";
  const hasRow = new Set(park.park_rows.map((row) => row.id));
  const lore = readFileSync(at("src/core/lore_rows.gd"), "utf8");
  const extra = {
    sites: json(`assets/park/${id}/sites.json`),
    blasts: json(`src/world/park/blasts/${id}.json`)?.blast_rows,
    throws: json(`src/world/park/throws/${id}.json`)?.throw_rows,
    fenders: rows("src/world/fender_rows.gd", "ROWS")[id],
    guards: rows("src/world/guard_rows.gd", "ROWS")[id],
    placements: rows(defs, "PARK_PLACEMENTS")[id],
    relic: rows(defs, "PARK_RELIC_SPOTS")[id],
    rooms: [...ofPark(rows(secrets, "ROOMS")), ...ofPark(rows(secrets, "STAGE_ROOMS"))],
    wards: Object.entries(rows(secrets, "WARDS"))
      .filter(([, row]) => hasRow.has(row.site))
      .map(([key, row]) => ({ ...row, id: key })),
    fragments: [...lore.matchAll(/"fragment": "(\w+)"/g)].map((hit) => hit[1]),
  };
  const ground = readGround(readFileSync(at(`assets/park/${id}/ground.bin`)));
  return {
    id,
    park,
    lines: json(`assets/park/${id}/lines.json`),
    graph: readGraph(readFileSync(at(`assets/park/${id}/graph.bin`))),
    things: thingsOf(park, extra, (x, z) => ground.height(x, z)),
  };
}

const SIDE_KINDS = ["job", "cache", "cage", "room", "risk", "relic", "crate", "guard", "stay"];

export function waysOf({ park, lines, graph, things }) {
  const out = [];
  const add = (name, stops) => {
    const found = walk(graph, stops);
    if (found) out.push({ ...measure(name, found.points, things), missed: found.missed });
    else out.push({ name, unreachable: true });
  };
  add("shortest", []);
  const places = new Map([["landmark", park.landmark.beacon]]);
  for (const row of [...park.park_rows, ...park.activity_rows]) places.set(row.id, row.at);
  const seen = new Map();
  for (const [name, line] of [["scrap line", lines.floor ?? {}], ...Object.entries(lines.pilots)]) {
    const stops = (line.waypoints ?? [])
      .filter((stop) => stop !== "drop_in" && stop !== "landmark")
      .map((stop) => (typeof stop === "string" ? places.get(stop) : stop));
    if (stops.includes(undefined))
      throw new Error(`${park.map}: ${name} names a place that is not there`);
    const key = JSON.stringify(stops);
    if (stops.length > 0) seen.set(key, { stops, names: [...(seen.get(key)?.names ?? []), name] });
  }
  for (const { stops, names } of seen.values()) add(names.join(", "), stops);
  const onWay = new Set(out[0].beside.map((thing) => thing.id));
  const fromStart = shortest(graph, graph.start).dist;
  const sides = [];
  for (const thing of things) {
    if (!SIDE_KINDS.includes(thing.kind) || onWay.has(thing.id)) continue;
    const [x, , z] = thing.line[0];
    const node = nodesNear(graph, [x, z], 30).find((n) => Number.isFinite(fromStart[n]));
    if (node === undefined)
      out.push({ name: `side: ${thing.kind} ${thing.id}`, unreachable: true });
    else {
      const stop = Object.assign([graph.x[node], graph.z[node]], { far: true });
      sides.push({ thing, stop, dist: fromStart[node] });
    }
  }
  sides.sort((a, b) => a.dist - b.dist);
  for (const { thing, stop } of sides) add(`side: ${thing.kind} ${thing.id}`, [stop]);
  if (sides.length > 1)
    add(
      "side: all of them",
      sides.map((side) => side.stop),
    );
  return out;
}

const spot = (at) => `(${Math.round(at[0])}, ${Math.round(at.at(-1))})`;
const tally = (things) => {
  const count = new Map();
  for (const thing of things) count.set(thing.kind, (count.get(thing.kind) ?? 0) + 1);
  return [...count].map(([kind, n]) => `${kind} ${n}`).join(", ") || "nothing";
};
const sum = (stretches) => stretches.reduce((all, s) => all + s.length, 0);
const stretch = (s) =>
  `${Math.round(s.length)} m (${(s.length / SPEED_MPS).toFixed(1)} s) ${spot(s.start)} -> ${spot(s.end)}${s.air_m >= 1 ? `, ${Math.round(s.air_m)} m of it in the air` : ""}`;

function printWay(way, full) {
  if (way.unreachable) return console.log(`  ${way.name}: the graph has no way there and on`);
  console.log(
    `  ${way.name}: ${Math.round(way.length)} m, ${Math.round(way.seconds)} s; empty ${way.empty.length} times, ${Math.round(sum(way.empty))} m; nothing to stop for ${way.no_stop.length} times, ${Math.round(sum(way.no_stop))} m${way.missed ? `; ${way.missed} waypoint(s) not on the graph` : ""}`,
  );
  if (!full) return;
  console.log(`    beside it: ${tally(way.beside)}`);
  for (const s of way.empty) console.log(`    empty: ${stretch(s)}`);
  for (const s of way.no_stop) console.log(`    nothing to stop for: ${stretch(s)}`);
  const stop = way.first.beside.find((thing) => KINDS[thing.kind].use === "stop");
  console.log(`    first ${FIRST_M} m: ${tally(way.first.beside)}`);
  console.log(
    `    first ${FIRST_M} m: first thing to stop for ${stop ? `${stop.kind} beside the road after ${Math.round(stop.along)} m` : "none"}${way.first.empty[0] ? `; longest stretch with nothing ${stretch(way.first.empty[0])}` : ""}`,
  );
}

function printKinds(root) {
  for (const [kind, row] of Object.entries(KINDS)) {
    const seen = seenFrom(root, kind);
    console.log(
      `${kind} (${row.use}): built at ${sourceLine(root, row.built).where}; ${seen ? `${["rack", "crew"].includes(kind) ? "raised" : "drawn"} from ${seen.metres} m, ${seen.where}` : (row.drawn ?? "draw distance not settled")}${row.note ? `; ${row.note}` : ""}`,
    );
  }
  console.log("\nNot counted:");
  for (const [name, file, text, why] of NOT_COUNTED)
    console.log(`${name}: ${why}; ${sourceLine(root, [file, text]).where}`);
  console.log(
    "\nA draw distance is the farthest a thing can show. Whether rock stands in between is not settled here.",
  );
}

function main() {
  const { values, positionals } = parseCliArgs(process.argv.slice(2), {
    flags: ["help", "kinds", "ways", "json"],
    allowPositionals: true,
  });
  const wrong = positionals.filter((id) => !PARKS.includes(id));
  if (values.help || wrong.length > 0) {
    console.log(wrong.length > 0 ? `no such park: ${wrong.join(", ")}\n\n${HELP}` : HELP);
    process.exit(wrong.length > 0 ? 2 : 0);
  }
  if (values.kinds) return printKinds(REPO_ROOT);
  const parks = (positionals.length > 0 ? positionals : PARKS).map((id) => {
    const read = readPark(REPO_ROOT, id);
    return { park: id, things: read.things.length, ways: waysOf(read) };
  });
  if (values.json) return console.log(JSON.stringify(parks, null, 1));
  for (const { park, things, ways } of parks) {
    console.log(`${park}: ${things} things that stand in every run`);
    for (const way of ways)
      printWay(way, values.ways || way.name === "shortest" || way.name.startsWith("scrap line"));
  }
}

if (isMain(import.meta.url)) main();
