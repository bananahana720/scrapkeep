import { execFileSync, spawn } from "node:child_process";
import { once } from "node:events";
import { createConnection } from "node:net";
import { createInterface } from "node:readline";
import { mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { hardenGamescopeLaunch } from "./dev-console.mjs";
import { BUDGET, HORDE_SCENES } from "./frametime-check.mjs";
import { isMain, parseCliArgs, REPO_ROOT, writeJsonAtomic } from "./lib/cli.mjs";
import { isolatedXdgStateEnv, resolveGodotBinary } from "./lib/godot-runtime.mjs";
import { gitMetadata } from "./lib/git.mjs";
import { keepAsked } from "./lib/run-state.mjs";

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

export function options(argv) {
  const { values: v } = parseCliArgs(argv, {
    flags: ["dry-run", "keep-state"],
    values: ["only", "passes", "warmup-s", "sample-s", "out", "max-load"],
  });
  const ids = v.only?.split(",") ?? targets.map((t) => t.id);
  const selected = ids.map((id) => targets.find((t) => t.id === id));
  if (selected.includes(undefined) || new Set(ids).size !== ids.length)
    throw new Error("Expected unique targets from " + targets.map((t) => t.id).join(", "));
  const passes = Number(v.passes ?? 3),
    warmup_s = Number(v["warmup-s"] ?? 4),
    sample_s = Number(v["sample-s"] ?? 5),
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
    targets: selected,
    passes,
    warmup_s,
    sample_s,
    maxLoad,
    out: path.resolve(v.out ?? local),
    dryRun: v["dry-run"],
  };
}

export function launch(dir) {
  const env = isolatedXdgStateEnv(
    { ...process.env, HOME: path.join(dir, "home"), XDG_STATE_HOME: path.join(dir, "state") },
    dir,
  );
  env.DISABLE_GAMESCOPE_WSI = "1";
  env.XDG_CACHE_HOME = path.resolve(dir, "../..", "shared-cache");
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

export function summarizeSample(sample, spec) {
  const { frames, ...meta } = sample;
  if (
    sample.id !== spec.id ||
    !sceneMatches(sample.scene, spec) ||
    (spec.mobs &&
      (sample.enemy_nodes !== spec.mobs ||
        !(sample.combat_s > 0 && sample.shots > 0 && sample.peak_bolts > 0))) ||
    sample.mobs !== (spec.mobs ?? 0) ||
    !(sample.drawn_frames > 0) ||
    sample.drawn_frames !== frames?.length ||
    !Array.isArray(frames) ||
    !frames.length
  )
    throw new Error("Missing scene or drawn frames for " + spec.id);
  if (
    !/RTX 4080\b/i.test(sample.adapter) ||
    sample.profile !== "default" ||
    sample.preset !== "high" ||
    sample.max_fps !== 0 ||
    ![0, 3].includes(sample.vsync) ||
    sample.size?.join("x") !== "1920x1080"
  )
    throw new Error("Wrong adapter, profile, preset, pacing or size: " + JSON.stringify(meta));
  const column = (key) =>
    frames
      .map((row) => {
        const value = row[key];
        if (!Number.isFinite(value) || value < 0 || (key !== "physics_ms" && value === 0))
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
  if (stats.physics_ms.median > Math.max(gpu, render)) limiter = "physics_step";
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

const failedLine = ({ id, pass, reason, kept }) =>
  `- ${id}, pass ${pass}: ${kept ? "numbers kept" : "nothing measured"}. ${reason}`;

export function markdown({ passes, summary, wallpaper_paused, failures = [] }) {
  const round = (n) => Number(n.toFixed(3));
  const value = ({ median: mid, min, max }) => `${round(mid)} [${round(min)}–${round(max)}]`;
  const band = (ok) => (ok ? "pass" : "over");
  const rows = [
    "# RTX 4080 baseline",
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
            r.gpu_ms,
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

async function capture(dir, spec, signal) {
  signal.throwIfAborted();
  const { command, args, env } = launch(dir);
  mkdirSync(env.XDG_CACHE_HOME, { recursive: true });
  for (const key of STATE_DIRS) mkdirSync(path.join(dir, key), { recursive: true });
  writeJsonAtomic(path.join(dir, "target.json"), spec);
  const child = spawn(command, args, { env, detached: true, stdio: ["ignore", "pipe", "pipe"] });
  let log = "";
  for (const pipe of [child.stdout, child.stderr])
    pipe.on("data", (chunk) => {
      log += chunk;
    });
  const deadline = AbortSignal.any([
    signal,
    AbortSignal.timeout(Math.ceil((180 + spec.sample_s + spec.warmup_s) * 1000)),
  ]);
  const stop = () => stopGroup(child, "SIGKILL");
  deadline.addEventListener("abort", stop);
  try {
    const [code] = await once(child, "close");
    signal.throwIfAborted();
    const sample = viewOutcome(dir, spec, { code, log, timedOut: deadline.aborted });
    if (!keepAsked())
      for (const key of STATE_DIRS) rmSync(path.join(dir, key), { recursive: true, force: true });
    return sample;
  } finally {
    deadline.removeEventListener("abort", stop);
    writeFileSync(path.join(dir, "run.log"), log);
  }
}

// quirk: Godot can print an ERROR only as it shuts down, after the frames are written.
export function viewOutcome(dir, spec, { code, log, timedOut }) {
  let sample;
  try {
    sample = JSON.parse(readFileSync(path.join(dir, "frames.json"), "utf8"));
  } catch {}
  const error = /^(?:SCRIPT ERROR|ERROR):.*/m.exec(log)?.[0];
  const wrong = timedOut
    ? "ran past its time limit"
    : code !== 0 || error
      ? `exit ${code}${error ? `, ${error}` : ""}`
      : sample
        ? null
        : "no frames were written";
  if (!wrong) return sample;
  throw viewFailure(`Capture failed for ${spec.id} (${wrong}), see ${dir}/run.log`, sample);
}

export function writeBaseline(dir, result) {
  writeJsonAtomic(path.join(dir, "baseline.json"), result);
  writeFileSync(path.join(dir, "baseline.md"), markdown(result));
}

async function main(config) {
  if (config.dryRun) {
    const { command, args } = launch(path.join(local, "<run>", "<pass>", "<id>"));
    console.log(JSON.stringify({ ...config, command, args }, null, 2));
    return;
  }
  return withInterrupts(async (signal) => {
    await withLock(signal, async () => {
      guardLoad(config.maxLoad);
      mkdirSync(local, { recursive: true });
      const revision = gitMetadata();
      const raw = mkdtempSync(path.join(local, "run-"));
      const socket = "/run/user/" + process.getuid() + "/omarchy-live-bg.sock";
      const result = await withWallpaperPaused(socket, async (wallpaper_paused) => {
        const data = await measure(config, (spec, pass) => {
          console.log(`Pass ${pass}/${config.passes} ${spec.id}`);
          return capture(path.join(raw, String(pass), spec.id), spec, signal);
        });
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
