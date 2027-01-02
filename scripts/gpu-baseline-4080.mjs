import { execFileSync, spawn } from "node:child_process";
import { once } from "node:events";
import { createConnection } from "node:net";
import { createInterface } from "node:readline";
import { mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { hardenGamescopeLaunch, softwareVulkanEnv } from "./dev-console.mjs";
import { BUDGET, HORDE_SCENES } from "./frametime-check.mjs";
import { isMain, parseCliArgs, REPO_ROOT, writeJsonAtomic } from "./lib/cli.mjs";
import { isolatedXdgStateEnv, resolveGodotBinary } from "./lib/godot-runtime.mjs";
import { gitMetadata } from "./lib/git.mjs";
import { claimState, settleState } from "./lib/run-state.mjs";

const viewFailure = (message, sample) => Object.assign(new Error(message), { view: true, sample });
const local = path.join(REPO_ROOT, "artifacts/local/gpu-baseline-4080");
const parks = ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"];
const targets = [
  ...parks.map((map, i) => ({ id: map, stage: i + 1, map })),
  { id: "park_slag_bowl", stage: 2, boss: "brindle" },
  { id: "waking_arena", stage: 4, boss: "waking" },
  { id: "mind_arena", stage: 6, boss: "mind" },
  { id: "camp" },
  { id: "meteor_crater", stage: 6 },
  ...[4, 5].map((stage, i) => {
    const id = ["s4_horde60", "s5_horde100"][i];
    const { packs, mobs } = HORDE_SCENES[id];
    return { id, stage, map: parks[stage - 1], packs, mobs };
  }),
];
const rides = [
  ...[...parks, "park_kilns", "park_track"].map((map, i) => ({
    id: `ride_${map}`,
    stage: i + 1,
    map,
    ride: true,
    ...(i < parks.length ? {} : { table: "beyond" }),
  })),
  ...[6, 25].map((packs) => ({
    id: `ride_fight_${packs * 4}`,
    stage: 5,
    map: "park_islands",
    packs,
    mobs: packs * 4,
    ride: true,
  })),
];

const FIGHTS = {
  real: "the park's own fight",
  respawn: "STRESS TEST, every fallen machine is replaced at once",
  undying: "STRESS TEST, no machine ever falls",
};

export function options(argv) {
  const { values: v } = parseCliArgs(argv, {
    flags: ["dry-run", "keep-state", "ride", "any-card", "counts-only", "looks", "films"],
    values: [
      "only",
      "passes",
      "warmup-s",
      "sample-s",
      "out",
      "max-load",
      "census-frames",
      "fight",
      "switch-rounds",
      "switch-only",
    ],
  });
  if (v.films) v.looks = true;
  if (v.looks && v["counts-only"]) throw new Error("Looks differ in time only: they need a card");
  if (v.looks && !v.ride) throw new Error("Looks are timed on a ride: add --ride");
  const ride = v.ride || v["counts-only"];
  const known = ride ? rides : targets;
  const ids = v.only?.split(",") ?? known.map((t) => t.id);
  const selected = ids.map((id) => known.find((t) => t.id === id));
  if (selected.includes(undefined) || new Set(ids).size !== ids.length)
    throw new Error("Expected unique targets from " + known.map((t) => t.id).join(", "));
  const fight = v.fight ?? "real";
  if (!Object.hasOwn(FIGHTS, fight))
    throw new Error("Expected a fight from " + Object.keys(FIGHTS).join(", "));
  const switchRounds = Number(v["switch-rounds"] ?? 0);
  if (!Number.isSafeInteger(switchRounds) || switchRounds < 0)
    throw new Error("Invalid switch rounds");
  const anyCard = v["any-card"] || v["counts-only"];
  const censusFrames = Number(v["census-frames"] ?? (v["counts-only"] ? 1 : 30));
  if (!Number.isSafeInteger(censusFrames) || censusFrames < 1)
    throw new Error("Invalid census frames");
  // quirk: the times of a picture arrive up to three pictures late, so a few would still be the other look's.
  if (v.looks && censusFrames < 10) throw new Error("Looks need 10 census frames or more");
  const passes = Number(v.passes ?? (ride ? 1 : 3)),
    warmup_s = Number(v["warmup-s"] ?? (v["counts-only"] ? 0 : 4)),
    sample_s = Number(v["sample-s"] ?? (v["counts-only"] ? 1 : 5)),
    maxLoad = Number(v["max-load"] ?? Math.min(40, os.cpus().length));
  if (
    !Number.isSafeInteger(passes) ||
    passes < 1 ||
    ![sample_s, maxLoad, warmup_s].every(Number.isFinite) ||
    sample_s <= 0 ||
    maxLoad <= 0 ||
    warmup_s < 0
  )
    throw new Error("Invalid pass count, duration or load limit");
  return {
    targets: selected.map((t) => ({
      ...t,
      fight: t.mobs ? fight : "none",
      ...(switchRounds
        ? { switch_rounds: switchRounds, switch_only: v["switch-only"]?.split(";") ?? [] }
        : {}),
      ...(ride ? { census_frames: censusFrames } : {}),
      ...(ride && v.looks ? { looks: true } : {}),
      ...(ride && v.films ? { films: true } : {}),
      ...(anyCard ? { any_card: true } : {}),
      ...(v["counts-only"] ? { counts_only: true } : {}),
    })),
    passes,
    warmup_s,
    sample_s,
    maxLoad,
    out: path.resolve(v.out ?? local),
    dryRun: v["dry-run"],
    countsOnly: v["counts-only"],
  };
}

// quirk: A computer without a card runs out of memory on the game's drawing programs. This driver stands before the software
// quirk: one, draws nothing and counts every copy it is asked for, which the engine does not.
function countingDriver(dir) {
  const folder = path.join(REPO_ROOT, "artifacts/local/count-driver");
  const library = path.join(folder, "count_driver.so");
  const source = path.join(REPO_ROOT, "tools/cloud/count_driver.c");
  mkdirSync(folder, { recursive: true });
  const build = ["-shared", "-fPIC", "-fvisibility=hidden", "-O1", "-o", library, source, "-ldl"];
  execFileSync("gcc", build, { stdio: "inherit" });
  const file = path.join(folder, "count_driver.json");
  writeJsonAtomic(file, {
    file_format_version: "1.0.1",
    ICD: { api_version: "1.4.354", library_arch: "64", library_path: library },
  });
  return { VK_DRIVER_FILES: file, COUNT_DRAWN: path.join(dir, "drawn") };
}

// quirk: Without the PC's own screen program: out of sight on a Mac, on a made-up screen on a Linux machine without a card.
function plainLaunch(dir, env) {
  const mac = process.platform === "darwin";
  const hidden = ["--embedded", "--rendering-driver", "metal", "--debug"];
  const game = [
    ...(mac ? [...hidden, "--skip-breakpoints", "--ignore-error-breaks"] : []),
    "--disable-vsync",
    "--audio-driver",
    "Dummy",
    "--resolution",
    "1920x1080",
    "--path",
    path.join(REPO_ROOT, "sketches/core-loop"),
    "--script",
    "res://tools/gpu_baseline.gd",
    "--",
    path.join(dir, "target.json"),
  ];
  if (mac) return { command: resolveGodotBinary(), args: game, env };
  const screen = ["-a", "-s", "-screen 0 1920x1080x24"];
  return {
    command: "xvfb-run",
    args: [...screen, resolveGodotBinary(), ...game],
    env: softwareVulkanEnv(env),
  };
}

export function launch(dir, { any_card: anyCard } = {}) {
  const env = isolatedXdgStateEnv(
    { ...process.env, HOME: path.join(dir, "home"), XDG_STATE_HOME: path.join(dir, "state") },
    dir,
  );
  env.DISABLE_GAMESCOPE_WSI = "1";
  env.XDG_CACHE_HOME = path.resolve(dir, "../..", "shared-cache");
  if (anyCard) return plainLaunch(dir, env);
  return hardenGamescopeLaunch(
    {
      wrapper: "gamescope",
      command: "gamescope",
      args: [
        "--backend",
        "headless",
        "-W",
        "1920",
        "-H",
        "1080",
        "-w",
        "1920",
        "-h",
        "1080",
        "-r",
        "1000",
        "--immediate-flips",
        "--prefer-vk-device",
        "10de:2704",
        "--",
        resolveGodotBinary(),
        "--gpu-index",
        "0",
        "--disable-vsync",
        "--audio-driver",
        "Dummy",
        "--resolution",
        "1920x1080",
        "--path",
        path.join(REPO_ROOT, "sketches/core-loop"),
        "--script",
        "res://tools/gpu_baseline.gd",
        "--",
        path.join(dir, "target.json"),
      ],
    },
    env,
  );
}

export function guardLoad(maxLoad, loadavg = os.loadavg()) {
  if (!(loadavg[0] < maxLoad))
    throw viewFailure("Load " + loadavg[0] + " reached limit " + maxLoad);
  const nproc =
    process.platform === "linux"
      ? Number(execFileSync("nproc", { encoding: "utf8" }))
      : os.availableParallelism();
  return { nproc, loadavg };
}

async function mpv(socketPath, request_id, command) {
  const socket = createConnection(socketPath);
  socket.setTimeout(3000, () => socket.destroy(new Error("Wallpaper IPC timeout")));
  const lines = createInterface({ input: socket });
  try {
    socket.write(JSON.stringify({ command, request_id }) + "\n");
    for await (const line of lines) {
      const reply = JSON.parse(line);
      if (reply.request_id !== request_id) continue;
      if (reply.error !== "success") throw new Error("Wallpaper: " + reply.error);
      return reply.data;
    }
    throw new Error("Wallpaper disconnected");
  } finally {
    lines.close();
    socket.destroy();
  }
}

function wallpaperRunning() {
  if (os.platform() !== "linux") return false;
  const running = execFileSync("ps", ["-u", String(process.getuid()), "-o", "comm="], {
    encoding: "utf8",
  });
  return /^mpvpaper(?:-live)?$/m.test(running);
}

export async function withWallpaperPaused(socketPath, job, running = wallpaperRunning) {
  const stopped = Symbol("stopped");
  const restore = 3;
  async function request(id, command) {
    try {
      return await mpv(socketPath, id, command);
    } catch (error) {
      if (
        id === restore &&
        (error.code === "ECONNRESET" || error.message === "Wallpaper disconnected")
      ) {
        console.warn("Wallpaper disconnected during restore. Pause state unconfirmed.");
        return;
      }
      const disconnected =
        ["ENOENT", "ECONNREFUSED"].includes(error.code) ||
        (id === restore && error.code === "EPIPE");
      if (!disconnected || running()) throw error;
      return stopped;
    }
  }

  const prior = await request(1, ["get_property", "pause"]);
  if (prior === stopped) return job("not_running");
  if (typeof prior !== "boolean") throw new Error("Invalid wallpaper pause state");
  try {
    const pause = await request(2, ["set_property", "pause", true]);
    return await job(pause === stopped ? "not_running" : true);
  } finally {
    if ((await request(restore, ["set_property", "pause", prior])) === stopped)
      console.warn("Wallpaper service stopped during capture. No pause state to restore.");
  }
}

function median(sorted) {
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
}

function sceneMatches(scene, spec) {
  if (spec.boss) return scene === "boss";
  if (spec.id === "camp") return scene === "title";
  if (spec.id === "meteor_crater") return scene === "lap";
  return scene === "stage" || scene === "beacon";
}

function crowdIsRight(sample, spec) {
  if (!spec.mobs) return sample.mobs === 0;
  const alive = spec.fight === "real" ? sample.mobs_at_start : sample.mobs;
  const fought = sample.combat_s > 0 && sample.shots > 0 && sample.peak_bolts > 0;
  return (
    sample.fight === spec.fight &&
    alive === spec.mobs &&
    (spec.fight === "real" || sample.enemy_nodes === spec.mobs) &&
    (spec.counts_only || fought)
  );
}

const sumOf = (rows, key) => rows.reduce((sum, row) => sum + row[key], 0);
const stepOf = (rows) => sumOf(rows, "physics_ms") / Math.max(1, sumOf(rows, "physics_ticks"));

export function eachSecond(frames) {
  const seconds = [];
  let clock = 0;
  for (const row of frames) {
    (seconds[Math.floor(clock / 1000)] ??= []).push(row);
    clock += row.frametime_ms;
  }
  let fallen = 0;
  let struck = 0;
  return Array.from(seconds, (rows) => {
    if (!rows) return null;
    const last = rows.at(-1);
    const row = {
      pictures: rows.length,
      p50_ms: median(rows.map((f) => f.frametime_ms).sort((a, b) => a - b)),
      step_ms: stepOf(rows),
      standing: last.standing,
      fell: last.fallen - fallen,
      hits: last.struck - struck,
    };
    ({ fallen, struck } = last);
    return row;
  });
}

export function summarizeSample(sample, spec) {
  const { frames, ...meta } = sample;
  if (
    sample.id !== spec.id ||
    !sceneMatches(sample.scene, spec) ||
    !crowdIsRight(sample, spec) ||
    !(sample.drawn_frames > 0) ||
    sample.drawn_frames !== frames?.length ||
    !Array.isArray(frames) ||
    !frames.length
  )
    throw new Error("Missing scene or drawn frames for " + spec.id);
  if (
    (!spec.any_card && !/RTX 4080\b/i.test(sample.adapter)) ||
    sample.profile !== "default" ||
    sample.preset !== "high" ||
    sample.max_fps !== 0 ||
    ![0, 3].includes(sample.vsync) ||
    sample.size?.join("x") !== "1920x1080"
  )
    throw new Error("Wrong adapter, profile, preset, pacing or size: " + JSON.stringify(meta));
  // quirk: Godot has no clock for the graphics time on a Mac and says 0 there.
  const mayBeZero = ["physics_ms", ...(spec.any_card ? ["gpu_ms"] : [])];
  const column = (key) =>
    frames
      .map((row) => {
        const value = row[key];
        if (!Number.isFinite(value) || value < 0 || (!mayBeZero.includes(key) && value === 0))
          throw new Error("Invalid " + key + " for " + spec.id);
        return value;
      })
      .sort((a, b) => a - b);
  const ms = column("frametime_ms"),
    calls = column("draw_calls"),
    primitives = column("primitives"),
    physics = column("physics_ms");
  const seconds = ms.reduce((a, b) => a + b, 0) / 1000;
  if (seconds + 0.000001 < spec.sample_s) throw new Error("Short sample for " + spec.id);
  const pct = (values, p) => values[Math.ceil(values.length * p) - 1];
  return {
    ...meta,
    frames: frames.length,
    seconds,
    p50_ms: median(ms),
    p95_ms: pct(ms, 0.95),
    p99_ms: pct(ms, 0.99),
    max_ms: ms.at(-1),
    over_16_7_ms: ms.filter((t) => t > BUDGET.p99Ms).length,
    over_33_ms: ms.filter((t) => t > 33).length,
    draw_calls: median(calls),
    p99_draw_calls: pct(calls, 0.99),
    primitives: median(primitives),
    max_primitives: primitives.at(-1),
    gpu_ms: median(column("gpu_ms")),
    render_cpu_ms: median(column("render_cpu_ms")),
    physics_ms: physics.reduce((a, b) => a + b, 0) / frames.length,
    physics_step_ms: stepOf(frames),
    ...(spec.mobs ? { each_second: eachSecond(frames) } : {}),
    p99_physics_ms: pct(physics, 0.99),
  };
}

function aggregate(rows) {
  const stats = {};
  for (const key of [
    "p50_ms",
    "p99_ms",
    "draw_calls",
    "primitives",
    "physics_ms",
    "p99_physics_ms",
    "gpu_ms",
    "render_cpu_ms",
    "max_ms",
    "over_33_ms",
  ]) {
    const values = rows.map((r) => r[key]).sort((a, b) => a - b);
    stats[key] = { median: median(values), min: values[0], max: values.at(-1) };
  }
  const gpu = stats.gpu_ms.median;
  const render = stats.render_cpu_ms.median;
  let limiter;
  if (gpu === 0) limiter = "unknown: no graphics clock";
  else if (stats.physics_ms.median > Math.max(gpu, render)) limiter = "physics_step";
  else if (render > gpu)
    limiter = stats.draw_calls.median > 700 ? "draw_call_submission" : "render_cpu";
  else limiter = stats.primitives.median > 400000 ? "geometry_primitives" : "shader_fill_or_gpu";
  return {
    ...stats,
    limiter,
    ceiling_ok: stats.p99_ms.median <= BUDGET.p99Ms,
    geometry_ok: stats.p99_ms.median <= 12.5,
  };
}

export async function measure(config, run, check = guardLoad) {
  const passes = [];
  const failures = [];
  const load = (pass) => {
    try {
      return check(config.maxLoad);
    } catch (error) {
      failures.push({ id: "load", pass, reason: error.message, kept: false });
      return { loadavg: os.loadavg() };
    }
  };
  for (let i = 1; i <= config.passes; i++) {
    const before = load(i);
    const results = {};
    for (const target of config.targets) {
      const spec = { ...target, warmup_s: config.warmup_s, sample_s: config.sample_s };
      let sample, reason;
      try {
        check(config.maxLoad);
        sample = await run(spec, i);
      } catch (error) {
        if (!error.view) throw error;
        ({ sample, message: reason } = error);
      }
      try {
        if (sample) results[target.id] = summarizeSample(sample, spec);
        if (sample && target.mobs) console.log(`${target.id}: ${fightLine(results[target.id])}`);
      } catch (error) {
        reason ??= error.message;
      }
      if (reason) failures.push({ id: target.id, pass: i, reason, kept: target.id in results });
    }
    passes.push({ pass: i, before, results, after: load(i) });
  }
  const summary = Object.fromEntries(
    config.targets
      .map(({ id }) => [id, passes.map((p) => p.results[id]).filter(Boolean)])
      .filter(([, rows]) => rows.length)
      .map(([id, rows]) => [id, aggregate(rows)]),
  );
  return { passes, summary, failures };
}

const TIMES = {
  gpu_ms: "GPU ms",
  render_cpu_ms: "Render CPU ms",
  frame_ms: "Frame ms",
};
const COUNTS = {
  draws: "Draw calls",
  triangles: "Triangles",
  shadow_draws: "Shadow draw calls",
  shadow_triangles: "Shadow triangles",
};
// quirk: every pass and every copy, seen by the counting driver. The engine counts a batch whose mesh has far levels once.
const CARD_COUNTS = {
  card_draws: "Draw calls, all passes",
  card_triangles: "Triangles, all passes",
};
const COST_KEYS = Object.keys({ ...COUNTS, ...CARD_COUNTS, ...TIMES });
const seenIn = (whole) => (row) =>
  whole.card_triangles
    ? { draws: row.card_draws, triangles: row.card_triangles }
    : { draws: row.draws + row.shadow_draws, triangles: row.triangles + row.shadow_triangles };
const countsOf = (whole) => (whole.card_triangles ? { ...COUNTS, ...CARD_COUNTS } : COUNTS);
const SOFTWARE = /llvmpipe|lavapipe|swiftshader/i;

// quirk: without a clock for the graphics time, what the whole picture takes less has to do.
const timesOf = ({ adapter, gpu_ms: gpu }) =>
  SOFTWARE.test(adapter) ? [] : gpu > 0 ? ["gpu_ms", "render_cpu_ms"] : ["frame_ms"];
// quirk: a stall falls into one pass and not into the next, so a time holds only where the passes agree.
const APART_MS = 1;
const APART_SHARE = 0.5;

function middleOf(rows, times, passes = rows.length) {
  const sorted = (key) => rows.map((row) => row[key]).sort((a, b) => a - b);
  const out = { ...rows[0] };
  for (const key of COST_KEYS) out[key] = median(sorted(key));
  if (passes < 2 || !times.length) return out;
  out.spread = times.map((key) => [sorted(key)[0], sorted(key).at(-1)]);
  out.seen = rows.length;
  out.apart =
    rows.length < passes ||
    times.some((key, i) => {
      const [low, high] = out.spread[i];
      return high - low > Math.max(APART_MS, Math.abs(out[key]) * APART_SHARE);
    });
  return out;
}

const farthest = (rows) =>
  Object.fromEntries(
    COST_KEYS.map((key) => [
      key,
      rows.map((row) => row[key]).reduce((a, b) => (Math.abs(b) > Math.abs(a) ? b : a)),
    ]),
  );

const byName = (tables, times) =>
  Object.fromEntries(
    [...new Set(tables.flatMap((table) => Object.keys(table)))].map((name) => [
      name,
      middleOf(tables.map((table) => table[name]).filter(Boolean), times, tables.length),
    ]),
  );

export function middlePictures(samples, times) {
  const places = new Map();
  for (const { cost } of samples)
    for (const picture of cost.pictures ?? []) {
      const place = `${picture.stop} ${picture.turn}`;
      places.set(place, [...(places.get(place) ?? []), picture]);
    }
  return [...places.values()].map((same) => {
    const unsteady = new Set(
      same.flatMap(({ parts }) => Object.keys(parts).filter((name) => parts[name].unsteady)),
    );
    const parts = byName(
      same.map((picture) => picture.parts),
      times,
    );
    for (const [name, row] of Object.entries(parts)) row.unsteady = unsteady.has(name);
    return {
      ...same[0],
      seen: same.length,
      whole: middleOf(
        same.map((picture) => picture.whole),
        [],
      ),
      drift: farthest(same.map((picture) => picture.drift)),
      parts,
      groups: byName(
        same.map((picture) => groupParts(picture.parts)),
        times,
      ),
      passes: byName(
        same.map((picture) => picture.passes),
        times,
      ),
    };
  });
}

const spreadCell = (row) =>
  (row.spread ?? []).map(([low, high]) => `${low.toFixed(2)} to ${high.toFixed(2)}`).join(", ") +
  (row.apart ? `, NOT USABLE${row.seen > 1 ? "" : ", seen in one pass"}` : "");

const total = (row, times) => times.reduce((sum, key) => sum + row[key], 0);

// quirk: what draws nothing costs nothing, whatever a stall of the machine says at that moment.
const drawn = (row) => row.draws + row.shadow_draws > 0;

export function rankParts({ parts, whole }, times) {
  const seen = seenIn(whole);
  const share = (row) =>
    (seen(row).draws / seen(whole).draws + seen(row).triangles / seen(whole).triangles) / 2;
  const weight = times.length ? (row) => total(row, times) : share;
  return Object.entries(parts)
    .filter(([, row]) => drawn(row))
    .map(([part, row]) => ({ part, ...row, share: share(row) }))
    .filter((row) => row.share > 0.001 || (times.length && weight(row) > 0.05))
    .sort((a, b) => Boolean(a.apart) - Boolean(b.apart) || weight(b) - weight(a));
}

export function groupParts(parts) {
  const groups = {};
  for (const [name, row] of Object.entries(parts)) {
    if (!drawn(row)) continue;
    const group = (groups[name.split("/")[0]] ??= Object.fromEntries(COST_KEYS.map((k) => [k, 0])));
    for (const key of COST_KEYS) group[key] += row[key];
  }
  return groups;
}

const SPREAD = "Between the passes";

function costTable(title, rows, counts, times, several) {
  const line = (row) => [
    row.part,
    `${Math.round(row.share * 100)} %`,
    ...Object.keys(counts).map((key) => row[key]),
    ...times.map((key) => row[key].toFixed(2)),
    ...(several ? [spreadCell(row)] : []),
  ];
  const head = [title, "Share", ...Object.values(counts)];
  head.push(...times.map((key) => TIMES[key]), ...(several ? [SPREAD] : []));
  return [
    "",
    `| ${head.join(" | ")} |`,
    `|---|${"---:|".repeat(head.length - 1)}`,
    ...rows.map((row) => `| ${line(row).join(" | ")} |`),
  ];
}

function pictureMarkdown(picture, times) {
  const { whole, drift } = picture;
  const several = times.length > 0 && picture.seen > 1;
  const from = picture.stop ? `From the ${picture.stop}, turned ${picture.turn}°` : "The fight";
  const moved = times.length ? ` and ${total(drift, times).toFixed(2)} ms` : "";
  const seen = seenIn(whole);
  const sum = (what) => Object.values(picture.parts).reduce((all, row) => all + seen(row)[what], 0);
  const held = (sum("triangles") / seen(whole).triangles) * 100;
  const unsteady = Object.values(picture.parts).filter((row) => row.unsteady).length;
  const doubt =
    unsteady || held > 105
      ? ` NOT RELIABLE: ${unsteady} parts were counted while the picture changed by itself, and the parts hold ${Math.round(held)} % of it.`
      : "";
  const blink = whole.blinking_triangles
    ? ` Some shadows are drawn again only now and then: up to ${whole.blinking_triangles} triangles more.`
    : "";
  const card = whole.card_triangles
    ? ` All passes together ask the card for ${whole.card_draws} draw calls and ${whole.card_triangles} triangles.`
    : "";
  const named = (what) => `${Math.round((sum(what) / seen(whole)[what]) * 100)} % of the ${what}`;
  const rows = [
    "",
    `### ${from}`,
    "",
    ...(picture.eye ? [`Camera at ${picture.eye}, looking along ${picture.looks}.`, ""] : []),
    `${whole.draws} draw calls and ${whole.triangles} triangles, for shadows ${whole.shadow_draws} and ${whole.shadow_triangles} more.${card} Meanwhile the picture moved by itself by ${drift.draws + drift.shadow_draws} draw calls, ${drift.triangles + drift.shadow_triangles} triangles${moved}. The parts below hold ${named("draws")} and ${named("triangles")}.${blink}${doubt}`,
    ...costTable(
      "Group",
      rankParts({ parts: picture.groups, whole }, times),
      countsOf(whole),
      times,
      several,
    ),
    ...costTable("Part", mainParts(rankParts(picture, times)), countsOf(whole), times, several),
  ];
  if (!times.length) return rows;
  const head = ["Whole picture without", ...times.map((key) => `${TIMES[key]} less`)];
  if (several) head.push(SPREAD);
  rows.push("", `| ${head.join(" | ")} |`, `|---|${"---:|".repeat(head.length - 1)}`);
  for (const [name, row] of Object.entries(picture.passes)) {
    const cells = [name, ...times.map((key) => row[key].toFixed(2))];
    if (several) cells.push(spreadCell(row));
    rows.push(`| ${cells.join(" | ")} |`);
  }
  if (!several)
    rows.push("", "Each place was taken apart once, so nothing tells a stall from a cost here.");
  return rows;
}

// quirk: the engine's counter can run below zero and then reads as millions of terabytes.
const megabytes = (mb) => (mb >= 0 && mb < 1e6 ? `${Math.round(mb)} MB` : "unknown");

const perSecond = (row) => (row.combat_s > 0 ? row.fallen / row.combat_s : 0).toFixed(1);

export function fightLine(row) {
  return `fight "${row.fight}", ${FIGHTS[row.fight]}. ${row.mobs_at_start} machines at the start, ${row.each_second.at(-1).standing} at the end, ${perSecond(row)} fall in a second of play.`;
}

function fightMarkdown(rows, timed) {
  const out = ["", ...rows.map((row) => `- Pass ${row.pass}: ${fightLine(row)}`)];
  if (!timed) return out;
  out.push(
    "",
    "| Second | Machines standing | Fell | Hits | Pictures | Picture ms | Step ms |",
    "|---|---:|---:|---:|---:|---:|---:|",
  );
  const longest = Math.max(...rows.map((row) => row.each_second.length));
  for (let i = 0; i < longest; i++) {
    const same = rows.map((row) => row.each_second[i]).filter(Boolean);
    if (!same.length) continue;
    const middle = (key, digits = 0) =>
      median(same.map((second) => second[key]).sort((a, b) => a - b)).toFixed(digits);
    const cells = [i + 1, middle("standing"), middle("fell"), middle("hits"), middle("pictures")];
    out.push(`| ${[...cells, middle("p50_ms", 1), middle("step_ms", 2)].join(" | ")} |`);
  }
  return out;
}

const mainParts = (rows) => [
  ...rows.filter((row) => !row.apart).slice(0, 12),
  ...rows.filter((row) => row.apart),
];

export function switchMarkdown(samples) {
  const noise = "nothing, for the noise";
  const rows = {};
  for (const { outside_steps: outside } of samples)
    for (const [name, saved] of Object.entries(outside.saved_ms))
      rows[name] = [...(rows[name] ?? []), ...saved].sort((a, b) => a - b);
  const slack = Math.max(...rows[noise].map(Math.abs));
  const { outside_ms: ms, work_ms: work, standing } = samples[0].outside_steps;
  const named = Object.entries(rows)
    .filter(([name]) => name !== noise)
    .map(([name, saved]) => ({ name, saved, middle: median(saved) }))
    .sort((a, b) => b.middle - a.middle);
  const enough = rows[noise].length >= 6;
  const clear = named.filter(({ saved }) => enough && saved[0] > slack);
  const scripts = Object.keys(samples[0].outside_steps.scripts_ms)
    .map((name) => {
      const taken = samples.map(({ outside_steps: outside }) => outside.scripts_ms[name] ?? 0);
      return { name, each: median(taken.sort((a, b) => a - b)) };
    })
    .sort((a, b) => b.each - a.each);
  const sum = scripts.reduce((before, { each }) => before + each, 0);
  const TOP = 15;
  return [
    "",
    "### What a picture takes outside the steps",
    "",
    `${ms.toFixed(2)} ms with ${standing} machines standing, ${work.toFixed(2)} of them before the engine begins to draw. Each thing was switched off and on again in the same running game. With nothing switched the same turns differ by up to ${slack.toFixed(2)} ms, ${enough ? `so only what saves more, in every turn, is listed: ${clear.length} of ${named.length} things` : "and fewer than six turns are too few to list any"}.`,
    "",
    "| Switched off | ms less | Between the turns |",
    "|---|---:|---:|",
    ...clear.map(
      ({ name, saved, middle }) =>
        `| ${name} | ${middle.toFixed(2)} | ${saved[0].toFixed(2)} to ${saved.at(-1).toFixed(2)} |`,
    ),
    "",
    `The ${scripts.length} scripts that work for every picture take ${sum.toFixed(2)} ms together, each timed by itself. The ${Math.min(TOP, scripts.length)} dearest:`,
    "",
    "| Script | ms a picture |",
    "|---|---:|",
    ...scripts.slice(0, TOP).map(({ name, each }) => `| ${name} | ${each.toFixed(2)} |`),
  ];
}

const looksTable = (looks) => [
  "",
  "Each time is that of the graphics card and of handing it the work, added up. Both overlap in a picture.",
  "",
  "| Drawn another way | Today ms | So ms | Saved ms | Saved in most turns |",
  "|---|---:|---:|---:|---:|",
  ...Object.entries(looks).map(([name, row]) => {
    const middle = (values) => median(values.toSorted((a, b) => a - b)).toFixed(2);
    const range = `${row.saved_least_ms.toFixed(2)} to ${row.saved_most_ms.toFixed(2)}`;
    const late = row.late ? ` (${row.late} blocks with unfinished programs)` : "";
    return `| ${name}${late} | ${middle(row.old_ms)} | ${middle(row.new_ms)} | ${row.saved_ms.toFixed(2)} | ${range} |`;
  }),
];

export function costMarkdown({ passes }) {
  const rows = [];
  const ids = new Set(passes.flatMap((pass) => Object.keys(pass.results)));
  for (const id of ids) {
    const samples = passes
      .filter((pass) => pass.results[id])
      .map(({ pass, results }) => ({ ...results[id], pass }));
    const taken = samples.filter((sample) => sample.cost);
    const fought = samples.filter((sample) => sample.each_second);
    const switched = samples.filter((sample) => sample.outside_steps);
    if (!taken.length && !fought.length && !switched.length) continue;
    const times = timesOf(samples[0]);
    const middle = (key) => median(samples.map((sample) => sample[key]).sort((a, b) => a - b));
    const speed = times.length
      ? `${Math.round(1000 / middle("p50_ms"))} FPS, middle ${middle("p50_ms").toFixed(1)} ms, slowest 1 % from ${middle("p99_ms").toFixed(1)} ms, ${middle("physics_step_ms").toFixed(2)} ms of calculation per step.`
      : "Drawn without a card: counts only, no times.";
    const memory = taken.length ? ` Textures ${megabytes(taken[0].texture_mb)}.` : "";
    rows.push("", `## ${id}`, "", speed + memory);
    if (fought.length) rows.push(...fightMarkdown(fought, times.length > 0));
    if (switched.length && times.length) rows.push(...switchMarkdown(switched));
    const looked = taken.find((sample) => sample.cost.looks);
    if (looked && times.length) rows.push(...looksTable(looked.cost.looks));
    const standing = taken.map((sample) => sample.cost.standing).filter(Boolean);
    if (fought.length && standing.length)
      rows.push("", `Taken apart with ${standing.join(", ")} machines standing.`);
    for (const picture of middlePictures(taken, times))
      rows.push(...pictureMarkdown(picture, times));
  }
  return rows;
}

const failedLine = ({ id, pass, reason, kept }) =>
  `- ${id}, pass ${pass}: ${kept ? "numbers kept" : "nothing measured"}. ${reason}`;

export function markdown({ passes, summary, wallpaper_paused, failures = [] }) {
  const round = (n) => Number(n.toFixed(3));
  const value = (row) =>
    row ? `${round(row.median)} [${round(row.min)}–${round(row.max)}]` : "no clock";
  const band = (ok) => (ok ? "pass" : "over");
  const rows = [
    `# ${Object.values(passes[0]?.results ?? {})[0]?.adapter ?? "RTX 4080"} baseline`,
    "",
    `${passes.length} interleaved passes · 1920×1080 · default profile · high preset · wallpaper paused ${wallpaper_paused}`,
    "",
    "Median [min–max] across passes. Bands use median p99. The longest median timing suggests the limiter. Draw calls and primitives refine the estimate. Physics mean and p99 include all rendered frames. Frames without a physics tick contribute zero. The limiter uses the per-pass physics mean.",
    "",
    "One-minute load average before → after",
    ...passes.map(
      ({ pass, before, after }) => `- Pass ${pass} · ${before.loadavg[0]} → ${after.loadavg[0]}`,
    ),
    "",
    "| Target | p50 ms | p99 ms | Draw calls | Primitives | Physics mean ms | Physics p99 ms | GPU ms | Render CPU ms | Max ms | >33 ms | ≤16.7 ms | ≤12.5 ms | Likely limiter |",
    "|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|---|---|",
  ];
  for (const [id, r] of Object.entries(summary)) {
    rows.push(
      "| " +
        [
          id,
          ...[
            r.p50_ms,
            r.p99_ms,
            r.draw_calls,
            r.primitives,
            r.physics_ms,
            r.p99_physics_ms,
            r.gpu_ms.max > 0 ? r.gpu_ms : null,
            r.render_cpu_ms,
            r.max_ms,
            r.over_33_ms,
          ].map(value),
          band(r.ceiling_ok),
          band(r.geometry_ok),
          r.limiter,
        ].join(" | ") +
        " |",
    );
  }
  for (const { pass, results } of passes)
    for (const [id, { fence_timeouts: waits }] of Object.entries(results))
      if (waits)
        rows.push(
          "",
          `Note: in pass ${pass} of ${id} the engine waited too long for a picture ${waits} times, as it does out of sight on a Mac. Don't trust its frame times.`,
        );
  rows.push(...costMarkdown({ passes }));
  if (failures.length)
    rows.push(
      "",
      "## Failed views",
      "",
      "This baseline is red. A view that kept its numbers is in the table: read its reason before you trust them.",
      "",
      ...failures.map(failedLine),
    );
  return rows.join("\n") + "\n";
}

const lockPath = "/tmp/scrapkeep-gpu-perf.lock";

function stopGroup(child, signal) {
  try {
    process.kill(-child.pid, signal);
  } catch (error) {
    if (error.code !== "ESRCH") throw error;
  }
}

export async function withLock(signal, job, file = lockPath) {
  signal.throwIfAborted();
  // quirk: A Mac has no flock, and no other measurement of ours waits for this lock there.
  if (process.platform === "darwin") return job();
  const lock = spawn(
    "flock",
    ["--exclusive", "--timeout", "3600", file, "sh", "-c", "echo acquired; cat >/dev/null"],
    { detached: true, stdio: ["pipe", "pipe", "inherit"] },
  );
  const closed = once(lock, "close");
  const abort = () => stopGroup(lock, "SIGTERM");
  signal.addEventListener("abort", abort);
  try {
    const acquired = await Promise.race([once(lock.stdout, "data"), closed.then(() => null)]);
    signal.throwIfAborted();
    if (!acquired) throw new Error("GPU lock unavailable");
    signal.removeEventListener("abort", abort);
    return await job();
  } finally {
    signal.removeEventListener("abort", abort);
    lock.stdin.end();
    await closed;
  }
}

const STATE_DIRS = ["home", "config", "state", "data"];

// quirk: A ride takes the picture apart as well, and a computer without a card draws some pictures a second at most.
const patience = (spec) => (spec.any_card ? 8 : spec.looks ? 5 : spec.ride ? 2 : 1);

const SWITCH_ROUND_S = 150;
const longest = (spec) =>
  180 + spec.sample_s + spec.warmup_s + (spec.switch_rounds ?? 0) * SWITCH_ROUND_S;

async function capture(dir, spec, signal) {
  signal.throwIfAborted();
  const { command, args, env } = launch(dir, spec);
  if (spec.counts_only) Object.assign(env, countingDriver(dir));
  mkdirSync(env.XDG_CACHE_HOME, { recursive: true });
  for (const key of STATE_DIRS) claimState(path.join(dir, key));
  writeJsonAtomic(path.join(dir, "target.json"), { ...spec, patience: patience(spec) });
  const child = spawn(command, args, { env, detached: true, stdio: ["ignore", "pipe", "pipe"] });
  let log = "";
  for (const pipe of [child.stdout, child.stderr])
    pipe.on("data", (chunk) => {
      log += chunk;
    });
  const deadline = AbortSignal.any([
    signal,
    AbortSignal.timeout(Math.ceil(longest(spec) * 1000 * patience(spec))),
  ]);
  const stop = () => stopGroup(child, "SIGKILL");
  deadline.addEventListener("abort", stop);
  try {
    const [code] = await once(child, "close");
    signal.throwIfAborted();
    const sample = viewOutcome(dir, spec, { code, log, timedOut: deadline.aborted });
    for (const key of STATE_DIRS) settleState(path.join(dir, key));
    return sample;
  } finally {
    deadline.removeEventListener("abort", stop);
    writeFileSync(path.join(dir, "run.log"), log);
  }
}

// quirk: out of sight on a Mac the system holds pictures back, and the engine reports the wait. Counts stay true. Some
// quirk: starts that had it while the game still loaded were drawn mostly black, so those do not count unseen.
const HIDDEN_MAC = /^ERROR: timeout waiting for fence/i;
const LOADED = "SCRAPKEEP_MENU_READY";
const BLACK_SHARE = 0.4;

function suspicion(spec, sample, log) {
  if (!spec.any_card || spec.counts_only || !sample) return null;
  const start = log.includes(LOADED) ? log.slice(0, log.indexOf(LOADED)) : log;
  if (sample.black_share > BLACK_SHARE)
    return `suspect, ${Math.round(sample.black_share * 100)} % of the picture is black, look at picture.png`;
  return start.split("\n").some((line) => HIDDEN_MAC.test(line))
    ? "suspect, the engine waited for a picture while the game loaded, look at picture.png"
    : null;
}
// quirk: Godot can print an ERROR only as it shuts down, after the frames are written.
export function viewOutcome(dir, spec, { code, log, timedOut }) {
  let sample;
  try {
    sample = JSON.parse(readFileSync(path.join(dir, "frames.json"), "utf8"));
  } catch {}
  const errors = [...log.matchAll(/^(?:SCRIPT ERROR|ERROR):.*/gm)].map(([line]) => line);
  const error = errors.find((line) => !HIDDEN_MAC.test(line));
  const late = errors.filter((line) => HIDDEN_MAC.test(line)).length;
  const ended = timedOut
    ? "ran past its time limit"
    : code !== 0 || error
      ? `exit ${code}${error ? `, ${error}` : ""}`
      : sample
        ? null
        : "no frames were written";
  const wrong = [suspicion(spec, sample, log), ended].filter(Boolean).join("; ");
  if (sample && late) sample.fence_timeouts = late;
  if (!wrong) return sample;
  throw viewFailure(`Capture failed for ${spec.id} (${wrong}), see ${dir}/run.log`, sample);
}

export function writeBaseline(dir, result) {
  writeJsonAtomic(path.join(dir, "baseline.json"), result);
  writeFileSync(path.join(dir, "baseline.md"), markdown(result));
}

const anyLoad = () => ({ loadavg: os.loadavg() });

async function main(config) {
  if (config.dryRun) {
    const { command, args } = launch(
      path.join(local, "<run>", "<pass>", "<id>"),
      config.targets[0],
    );
    console.log(JSON.stringify({ ...config, command, args }, null, 2));
    return;
  }
  return withInterrupts(async (signal) => {
    const alone = config.countsOnly ? (_signal, job) => job() : withLock;
    await alone(signal, async () => {
      if (!config.countsOnly) guardLoad(config.maxLoad);
      mkdirSync(local, { recursive: true });
      const revision = gitMetadata();
      const raw = mkdtempSync(path.join(local, "run-"));
      const socket = "/run/user/" + process.getuid() + "/omarchy-live-bg.sock";
      const result = await withWallpaperPaused(socket, async (wallpaper_paused) => {
        const run = (spec, pass) => {
          console.log(`Pass ${pass}/${config.passes} ${spec.id}`);
          return capture(path.join(raw, String(pass), spec.id), spec, signal);
        };
        const data = await measure(config, run, config.countsOnly ? anyLoad : guardLoad);
        return { ...revision, ...data, raw, config, wallpaper_paused };
      });
      signal.throwIfAborted();
      writeBaseline(config.out, result);
      console.log("Baseline written to " + config.out);
      if (result.failures.length) {
        console.error(["Failed views:", ...result.failures.map(failedLine)].join("\n"));
        process.exitCode = 1;
      }
    });
  });
}

export async function withInterrupts(job) {
  const controller = new AbortController();
  const cancel = () => controller.abort(new Error("Benchmark interrupted"));
  process.on("SIGINT", cancel);
  process.on("SIGTERM", cancel);
  try {
    return await job(controller.signal);
  } finally {
    process.off("SIGINT", cancel);
    process.off("SIGTERM", cancel);
  }
}

if (isMain(import.meta.url)) {
  try {
    await main(options(process.argv.slice(2)));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
