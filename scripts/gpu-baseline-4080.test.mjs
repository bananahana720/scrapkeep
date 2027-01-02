import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { once } from "node:events";
import { createServer } from "node:net";
import { createInterface } from "node:readline";
import { mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import { configuredXdgDataHome } from "./lib/godot-runtime.mjs";
import {
  costMarkdown,
  eachSecond,
  groupParts,
  guardLoad,
  markdown,
  rankParts,
  viewOutcome,
  launch,
  writeBaseline,
  measure,
  options,
  summarizeSample,
  withInterrupts,
  withLock,
  withWallpaperPaused,
} from "./gpu-baseline-4080.mjs";

async function temporary(job) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "gpu-test-"));
  try {
    return await job(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

for (const [prior, interrupt] of [
  [false, null],
  [true, null],
  [false, "SIGTERM"],
  [false, "SIGINT"],
]) {
  test(`mpv restores pause=${prior} after ${interrupt ?? "a failed job"}`, () =>
    temporary(async (dir) => {
      const socket = path.join(dir, "omarchy-live-bg.sock");
      const calls = [];
      const server = createServer((conn) => {
        createInterface({ input: conn }).on("line", (line) => {
          const { request_id, command } = JSON.parse(line);
          calls.push([request_id, ...command]);
          conn.write('{"event":"idle"}\n');
          conn.end(JSON.stringify({ request_id, data: prior, error: "success" }) + "\n");
        });
      });
      server.listen(socket);
      await once(server, "listening");
      try {
        await assert.rejects(
          withInterrupts((signal) =>
            withWallpaperPaused(socket, (paused) => {
              assert.equal(paused, true);
              assert.equal(calls.length, 2);
              if (interrupt) {
                process.emit(interrupt);
                signal.throwIfAborted();
                assert.fail("interrupt ignored");
              }
              throw new Error("sample failed");
            }),
          ),
          interrupt ? /Benchmark interrupted/ : /sample failed/,
        );
        assert.deepEqual(calls, [
          [1, "get_property", "pause"],
          [2, "set_property", "pause", true],
          [3, "set_property", "pause", prior],
        ]);
      } finally {
        server.close();
      }
    }));
}

for (const stop of ["during capture", "during restore"])
  test(`wallpaper service stopping ${stop} preserves the receipt`, () =>
    temporary(async (dir) => {
      const socket = path.join(dir, "wallpaper.sock");
      const server = createServer((conn) => {
        createInterface({ input: conn }).on("line", (line) => {
          const { request_id } = JSON.parse(line);
          if (request_id === 3) return conn.end();
          conn.end(JSON.stringify({ request_id, data: false, error: "success" }) + "\n");
        });
      });
      server.listen(socket);
      await once(server, "listening");
      try {
        const receipt = await withWallpaperPaused(
          socket,
          async (paused) => {
            assert.equal(paused, true);
            if (stop === "during restore") return "complete";
            const closed = once(server, "close");
            server.close();
            await closed;
            return "complete";
          },
          () => false,
        );
        assert.equal(receipt, "complete");
      } finally {
        if (server.listening) server.close();
      }
    }));

test(
  "stale wallpaper sockets are safe only when the process is gone",
  { skip: process.platform !== "linux" },
  () =>
    temporary(async (dir) => {
      const socket = path.join(dir, "wallpaper.sock");
      const stale = socket + ".stale";
      const server = createServer();
      server.listen(socket);
      await once(server, "listening");
      renameSync(socket, stale);
      const closed = once(server, "close");
      server.close();
      await closed;
      assert.equal(
        await withWallpaperPaused(
          stale,
          (state) => state,
          () => false,
        ),
        "not_running",
      );
      await assert.rejects(
        withWallpaperPaused(
          stale,
          () => assert.fail(),
          () => true,
        ),
        { code: "ECONNREFUSED" },
      );
    }),
);

test("absent wallpaper and load guard", async () => {
  assert.equal(
    await withWallpaperPaused(
      "/missing/omarchy-live-bg.sock",
      (s) => s,
      () => false,
    ),
    "not_running",
  );
  assert.throws(() => guardLoad(40, [40]), /Load/);
  assert.throws(() => guardLoad(40, [45]), /Load/);
  const loadSample = guardLoad(40, [39.99]);
  assert.equal(loadSample.loadavg[0], 39.99);
  assert.ok(Number.isInteger(loadSample.nproc) && loadSample.nproc > 0);
});

test(
  "exclusive lock survives a rejected job and releases on exit",
  { skip: process.platform !== "linux" },
  () =>
    temporary(async (dir) => {
      const file = path.join(dir, "lock");
      const signal = new AbortController().signal;
      const order = [];
      let next;
      await assert.rejects(
        withLock(
          signal,
          async () => {
            order.push(1);
            next = withLock(signal, () => order.push(3), file);
            await new Promise((resolve) => setTimeout(resolve, 40));
            order.push(2);
            throw new Error("failed");
          },
          file,
        ),
        /failed/,
      );
      await next;
      assert.deepEqual(order, [1, 2, 3]);
    }),
);

test("isolated, uncapped gamescope with only a probe input after --", () => {
  const dir = "/tmp/example/1/camp";
  const { env, command, args } = launch(dir);
  assert.equal(env.XDG_CACHE_HOME, "/tmp/example/shared-cache");
  assert.equal(launch("/tmp/example/2/park_dam").env.XDG_CACHE_HOME, env.XDG_CACHE_HOME);
  assert.equal(command, "gamescope");
  assert.equal(env.DISABLE_GAMESCOPE_WSI, "1");
  assert.deepEqual(args.slice(0, 6), ["--backend", "headless", "-W", "1920", "-H", "1080"]);
  const separator = args.indexOf("--");
  assert.deepEqual(args.slice(separator - 5, separator), [
    "-r",
    "1000",
    "--immediate-flips",
    "--prefer-vk-device",
    "10de:2704",
  ]);
  assert.ok(args.indexOf("--gpu-index") > separator);
  assert.equal(args[args.indexOf("--gpu-index") + 1], "0");
  assert.ok(args.includes("--disable-vsync"));
  assert.ok(!args.some((a) => a.startsWith("--fixed-fps")));
  assert.equal(args[args.indexOf("--resolution") + 1], "1920x1080");
  assert.equal(args[args.indexOf("--audio-driver") + 1], "Dummy");
  assert.deepEqual(args.slice(args.lastIndexOf("--") + 1), [dir + "/target.json"]);
  assert.deepEqual(
    [env.HOME, configuredXdgDataHome(env), env.XDG_CONFIG_HOME, env.XDG_STATE_HOME],
    ["home", "data", "config", "state"].map((s) => dir + "/" + s),
  );
});

function sample(spec, ms = 10) {
  return {
    id: spec.id,
    scene: spec.boss ? "boss" : ({ camp: "title", meteor_crater: "lap" }[spec.id] ?? "stage"),
    adapter: "NVIDIA GeForce RTX 4080",
    profile: "default",
    preset: "high",
    size: [1920, 1080],
    vsync: 0,
    max_fps: 0,
    mobs: spec.mobs ?? 0,
    mobs_at_start: spec.mobs ?? 0,
    enemy_nodes: spec.mobs ?? 0,
    fight: spec.fight,
    fallen: 2,
    peak_bolts: 3,
    shots: 6,
    combat_s: 1,
    drawn_frames: 100,
    frames: Array.from({ length: 100 }, (_, i) => ({
      frametime_ms: i === 99 ? 45 : i === 98 ? ms + 5 : ms,
      primitives: 200000 + i,
      draw_calls: 700 + i,
      physics_ms: i / 10,
      physics_ticks: 1,
      standing: spec.mobs ?? 0,
      fallen: 0,
      struck: 0,
      gpu_ms: 4,
      render_cpu_ms: 6,
    })),
  };
}

test("default interleaved passes preserve per-pass tails and ranges", async () => {
  const config = options(["--sample-s", "0.5"]);
  assert.equal(config.warmup_s, 4);
  assert.equal(config.maxLoad, Math.min(40, os.cpus().length));
  const ids = [
    "park_dam",
    "park_flume",
    "park_pit",
    "park_sinkhole",
    "park_islands",
    "park_crown",
    "park_slag_bowl",
    "waking_arena",
    "mind_arena",
    "camp",
    "meteor_crater",
    "s4_horde60",
    "s5_horde100",
  ];
  const order = [];
  const result = await measure(
    config,
    (spec, pass) => {
      order.push(spec.id);
      return sample(spec, [10, 14, 9][pass - 1]);
    },
    () => ({ loadavg: [1, 2, 3], nproc: 32 }),
  );
  assert.deepEqual(order, [...ids, ...ids, ...ids]);
  const row = result.passes[0].results.park_dam;
  assert.deepEqual(
    [row.frames, row.p50_ms, row.p95_ms, row.p99_ms, row.max_ms, row.over_16_7_ms, row.over_33_ms],
    [100, 10, 10, 15, 45, 1, 1],
  );
  assert.deepEqual(
    [
      row.draw_calls,
      row.p99_draw_calls,
      row.primitives,
      row.max_primitives,
      row.physics_ms,
      row.p99_physics_ms,
    ],
    [749.5, 798, 200049.5, 200099, 4.95, 9.8],
  );
  assert.equal(result.passes[0].results.s4_horde60.mobs, 60);
  assert.equal(result.passes[0].results.s5_horde100.mobs, 100);
  const stats = result.summary.park_dam;
  assert.deepEqual(stats.p99_ms, { median: 15, min: 14, max: 19 });
  assert.deepEqual(stats.p50_ms, { median: 10, min: 9, max: 14 });
  assert.equal(stats.limiter, "draw_call_submission");
  assert.deepEqual(
    [stats.gpu_ms.median, stats.render_cpu_ms.median, stats.max_ms.max, stats.over_33_ms.median],
    [4, 6, 45, 1],
  );
  assert.equal(stats.ceiling_ok, true);
  assert.equal(stats.geometry_ok, false);
  await temporary((dir) => {
    writeBaseline(dir, { ...result, wallpaper_paused: true });
    const json = JSON.parse(readFileSync(path.join(dir, "baseline.json"), "utf8"));
    assert.deepEqual(json.summary.park_dam, stats);
    assert.equal(json.passes[2].after.nproc, 32);
    const report = readFileSync(path.join(dir, "baseline.md"), "utf8");
    assert.match(report, /Physics mean ms .*Physics p99 ms/);
    assert.equal(stats.p99_physics_ms.median, 9.8);
    assert.match(report, /GPU ms .*Render CPU ms .*Max ms .*>33 ms/);
    assert.match(report, /Pass 1.*1 → 1/);
    assert.match(
      readFileSync(path.join(dir, "baseline.md"), "utf8"),
      /park_dam .*15 \[14–19\].*pass .*over/,
    );
  });
});

test("CLI filters and numeric bounds", () => {
  const config = options([
    "--only",
    "camp,mind_arena",
    "--passes",
    "1",
    "--warmup-s",
    "0",
    "--max-load",
    "8",
    "--out",
    "/tmp/x",
    "--dry-run",
  ]);
  assert.deepEqual(
    config.targets.map((t) => t.id),
    ["camp", "mind_arena"],
  );
  assert.deepEqual(
    [config.passes, config.warmup_s, config.sample_s, config.maxLoad, config.out, config.dryRun],
    [1, 0, 5, 8, "/tmp/x", true],
  );
  for (const args of [
    ["--only", "camp,camp"],
    ["--only", "oops"],
    ["--passes", "1.5"],
    ["--sample-s", "0"],
    ["--max-load", "NaN"],
    ["--fixed-fps", "30"],
  ])
    assert.throws(() => options(args));
});

test("missing work, wrong launch conditions and invalid counters fail closed", () => {
  const spec = { id: "park_dam", sample_s: 1 };
  for (const fault of [
    { frames: [] },
    { drawn_frames: 0 },
    { id: "park_pit" },
    { scene: "title" },
    { adapter: "llvmpipe" },
    { max_fps: 30 },
    { vsync: 1 },
    { vsync: 2 },
    { profile: "sitting" },
    { preset: "low" },
    { size: [1280, 720] },
    { mobs: 1 },
  ]) {
    assert.throws(() => summarizeSample({ ...sample(spec), ...fault }, spec));
  }
  for (const fault of [
    { draw_calls: 0 },
    { frametime_ms: 0 },
    { primitives: 0 },
    { physics_ms: NaN },
    { gpu_ms: -1 },
    { render_cpu_ms: NaN },
  ]) {
    const data = sample(spec);
    Object.assign(data.frames[3], fault);
    assert.throws(() => summarizeSample(data, spec));
  }
  assert.throws(() => summarizeSample(sample(spec), { ...spec, sample_s: 5 }), /Short/);
});

test("mailbox is uncapped and horde receipts need live enemies and weapon activity", () => {
  const spec = { id: "s4_horde60", mobs: 60, sample_s: 1, fight: "respawn" };
  const data = { ...sample(spec), vsync: 3 };
  assert.equal(summarizeSample(data, spec).vsync, 3);
  const thinned = { mobs: 2, enemy_nodes: 5, fight: "real" };
  const real = { ...spec, fight: "real" };
  assert.equal(summarizeSample({ ...data, ...thinned }, real).mobs, 2);
  assert.throws(() => summarizeSample({ ...data, ...thinned, mobs_at_start: 59 }, real));
  assert.throws(() => summarizeSample({ ...data, fight: "real" }, spec));
  for (const fault of [{ enemy_nodes: 98 }, { combat_s: 0 }, { shots: 0 }, { peak_bolts: 0 }])
    assert.throws(() => summarizeSample({ ...data, ...fault }, spec));
});

test("physics cost includes zero-tick frames and counts multi-tick time once", () => {
  const spec = { id: "camp", sample_s: 1 };
  const data = sample(spec);
  for (const [i, frame] of data.frames.entries()) {
    frame.physics_ticks = i % 4 === 0 ? 2 : 0;
    frame.physics_ms = frame.physics_ticks * 4;
  }
  const row = summarizeSample(data, spec);
  assert.equal(row.physics_ms, 2);
  assert.equal(row.p99_physics_ms, 8);
});

test("the longest measured stage drives limiter estimates", async () => {
  const config = options(["--only", "camp", "--passes", "1", "--sample-s", "0.5"]);
  for (const [metrics, expected] of [
    [{ physics_ms: 8, primitives: 500000 }, "physics_step"],
    [{ gpu_ms: 9, primitives: 500000 }, "geometry_primitives"],
    [{ gpu_ms: 9 }, "shader_fill_or_gpu"],
    [{ render_cpu_ms: 8, draw_calls: 200 }, "render_cpu"],
  ]) {
    const result = await measure(
      config,
      (spec) => {
        const data = sample(spec);
        for (const row of data.frames) Object.assign(row, metrics);
        return data;
      },
      () => ({ loadavg: [1] }),
    );
    assert.equal(result.summary.camp.limiter, expected);
  }
});

test("one failed view does not throw the measured ones away", () =>
  temporary(async (dir) => {
    const spec = { id: "park_dam" };
    const kept = { id: "park_dam", frames: [] };
    writeFileSync(path.join(dir, "frames.json"), JSON.stringify(kept));
    assert.deepEqual(viewOutcome(dir, spec, { code: 0, log: "", timedOut: false }), kept);
    const late = "ERROR: indexing did not unpair geometries from light";
    for (const [result, said] of [
      [{ code: 0, log: `ok\n${late}\n`, timedOut: false }, /unpair geometries/],
      [{ code: 139, log: "", timedOut: false }, /exit 139/],
      [{ code: null, log: "", timedOut: true }, /time limit/],
    ])
      assert.throws(
        () => viewOutcome(dir, spec, result),
        (error) => error.view && said.test(error.message) && error.sample.id === "park_dam",
      );
    const fence = "ERROR: timeout waiting for fence\n   at: wait (metal3.cpp:54)\n";
    const mac = { ...spec, any_card: true };
    const loaded = "SCRAPKEEP_MENU_READY ms=1\n";
    const see = (log) => viewOutcome(dir, mac, { code: 0, log, timedOut: false });
    assert.equal(see(loaded + fence + fence).fence_timeouts, 2);
    assert.throws(() => see(fence + loaded), /suspect, the engine waited/);
    for (const [share, good] of [
      [0.02, true],
      [0.75, false],
    ]) {
      writeFileSync(path.join(dir, "frames.json"), JSON.stringify({ ...kept, black_share: share }));
      if (good) assert.equal(see(loaded).black_share, share);
      else
        assert.throws(
          () => see(loaded),
          (error) =>
            /75 % of the picture is black/.test(error.message) &&
            error.sample.black_share === share,
        );
    }
    assert.throws(
      () => viewOutcome(dir, spec, { code: 0, log: fence + late, timedOut: false }),
      /unpair geometries/,
    );
    assert.throws(
      () => see(`${loaded}${late}\n`),
      /\(suspect, 75 % of the picture is black, .*; exit 0, ERROR: indexing/,
    );
    rmSync(path.join(dir, "frames.json"));
    assert.throws(
      () => viewOutcome(dir, spec, { code: 0, log: "", timedOut: false }),
      /no frames were written/,
    );
  }));

test("measure keeps what it measured, names the failed views and stops for anything else", async () => {
  const config = options([
    "--only",
    "camp,park_dam,park_pit,mind_arena",
    "--passes",
    "2",
    "--sample-s",
    "0.5",
  ]);
  const late = (spec) =>
    Object.assign(new Error("ERROR at shutdown"), { view: true, sample: sample(spec) });
  const run = (spec, pass) => {
    if (spec.id === "park_dam") throw late(spec);
    if (spec.id === "park_pit") throw Object.assign(new Error("time limit"), { view: true });
    if (spec.id === "mind_arena" && pass === 2) return { ...sample(spec), adapter: "llvmpipe" };
    return sample(spec);
  };
  const result = await measure(config, run, () => ({ loadavg: [1] }));
  assert.deepEqual(Object.keys(result.summary).sort(), ["camp", "mind_arena", "park_dam"]);
  assert.deepEqual(
    result.failures.map((f) => [f.id, f.pass, f.kept]),
    [
      ["park_dam", 1, true],
      ["park_pit", 1, false],
      ["park_dam", 2, true],
      ["park_pit", 2, false],
      ["mind_arena", 2, false],
    ],
  );
  const page = markdown({ ...result, wallpaper_paused: true });
  assert.match(page, /## Failed views/);
  assert.match(page, /- park_pit, pass 1: nothing measured\. time limit/);
  assert.match(page, /- park_dam, pass 1: numbers kept\. ERROR at shutdown/);
  assert.match(page, /\| camp \|/);
  await assert.rejects(
    measure(
      config,
      () => {
        throw new Error("Benchmark interrupted");
      },
      () => ({ loadavg: [1] }),
    ),
    /interrupted/,
  );
});

test("a ride takes every park and two fights, and only the flags change what a target carries", () => {
  const plain = options([]);
  assert.equal(plain.targets.length, 13);
  assert.ok(plain.targets.every((t) => !t.ride && !t.any_card && !t.counts_only));
  assert.ok(plain.targets.every((t) => !("census_frames" in t)));
  const ride = options(["--ride"]);
  const parks = "dam flume pit sinkhole islands crown kilns track".split(" ");
  assert.deepEqual(
    ride.targets.map((t) => [t.id, t.map, t.stage, t.mobs]),
    [
      ...parks.map((park, i) => [`ride_park_${park}`, `park_${park}`, i + 1, undefined]),
      ["ride_fight_24", "park_islands", 5, 24],
      ["ride_fight_100", "park_islands", 5, 100],
    ],
  );
  assert.ok(ride.targets.every((t) => t.ride && t.census_frames === 30 && !t.any_card));
  assert.throws(() => options(["--only", "ride_park_dam"]), /Expected unique targets/);
  const [any] = options(["--ride", "--any-card"]).targets;
  assert.deepEqual([any.any_card, any.counts_only, any.census_frames], [true, undefined, 30]);
  const counts = options(["--ride", "--counts-only"]);
  assert.ok(counts.targets.every((t) => t.any_card && t.counts_only && t.census_frames === 1));
  assert.deepEqual([counts.passes, counts.warmup_s, counts.sample_s], [1, 0, 1]);
  assert.throws(() => options(["--ride", "--census-frames", "0"]), /census/);
});

test("another card passes only when the target allows any card", () => {
  const spec = { id: "ride_park_dam", sample_s: 1 };
  const other = { ...sample(spec), adapter: "llvmpipe" };
  assert.throws(() => summarizeSample(other, spec), /Wrong adapter/);
  assert.equal(summarizeSample(other, { ...spec, any_card: true }).adapter, "llvmpipe");
  assert.throws(() => summarizeSample({ ...other, preset: "low" }, { ...spec, any_card: true }));
});

const cost = (draws, triangles, gpu_ms, render_cpu_ms) => ({
  draws,
  triangles,
  shadow_draws: draws,
  shadow_triangles: triangles,
  card_draws: 0,
  card_triangles: 0,
  gpu_ms,
  render_cpu_ms,
  frame_ms: gpu_ms * 2,
});
const noCompiler = () => {
  try {
    execFileSync("gcc", ["--version"], { stdio: "ignore" });
    return process.platform !== "linux" && "the counting driver is for Linux only";
  } catch {
    return "no gcc here to build the counting driver";
  }
};

test("the counting driver counts every copy of a draw", { skip: noCompiler() }, () =>
  temporary((dir) => {
    const driver = path.join(REPO_ROOT, "tools/cloud/count_driver.c");
    const [source, program, drawn] = ["main.c", "main", "drawn"].map((name) =>
      path.join(dir, name),
    );
    writeFileSync(
      source,
      `#include ${JSON.stringify(driver)}
static void real(void) { exit(4); }
int main(void) {
  open_count();
  ((void (*)(void *, uint32_t, uint32_t, uint32_t, uint32_t))replaced("vkCmdDraw", real))(0, 6, 5, 7, 9);
  ((void (*)(void *, uint32_t, uint32_t, uint32_t, int32_t, uint32_t))replaced("vkCmdDrawIndexed", real))(0, 300, 40, 7, 8, 9);
  return 0;
}
`,
    );
    execFileSync("gcc", ["-o", program, source, "-ldl"], { stdio: "pipe" });
    execFileSync(program, { env: { ...process.env, COUNT_DRAWN: drawn } });
    const counted = readFileSync(drawn);
    assert.deepEqual([counted.readBigUInt64LE(0), counted.readBigUInt64LE(8)], [2n, 4010n]);
  }),
);

const CLOCKS = ["gpu_ms", "render_cpu_ms"];
const picture = {
  stop: "goal",
  turn: 90,
  whole: cost(100, 1000, 8, 4),
  drift: cost(0, 0, 0, 0),
  parts: {
    "props/Shed": cost(50, 500, 0.5, 0.5),
    "plants/Flora": cost(10, 100, 3, 0.25),
    "plants/Cottonwoods": cost(20, 200, 1, 0.5),
  },
  passes: { glow: cost(0, 0, 0.75, 0.25) },
};

test("parts rank by time on a card and by share without one, and group by kind", () => {
  const names = (parts, timed) =>
    rankParts({ parts, whole: picture.whole }, timed ? CLOCKS : []).map((row) => row.part);
  assert.deepEqual(names(picture.parts, true), [
    "plants/Flora",
    "plants/Cottonwoods",
    "props/Shed",
  ]);
  assert.deepEqual(names(picture.parts, false), [
    "props/Shed",
    "plants/Cottonwoods",
    "plants/Flora",
  ]);
  assert.equal(rankParts(picture, [])[0].share, 0.5);
  const seen = (row, card_draws, card_triangles) => ({ ...row, card_draws, card_triangles });
  const copies = {
    whole: seen(picture.whole, 200, 10000),
    parts: {
      "props/Shed": seen(picture.parts["props/Shed"], 100, 1000),
      "plants/Flora": seen(picture.parts["plants/Flora"], 20, 8000),
    },
  };
  assert.deepEqual(
    rankParts(copies, []).map((row) => [row.part, row.share.toFixed(2)]),
    [
      ["plants/Flora", "0.45"],
      ["props/Shed", "0.30"],
    ],
  );
  const haze = { ...picture.parts, "effects/haze": cost(0, 0, 4, 0) };
  assert.ok(!names(haze, true).includes("effects/haze"));
  assert.ok(!("effects" in groupParts(haze)));
  const groups = groupParts(picture.parts);
  assert.deepEqual(groups, { props: picture.parts["props/Shed"], plants: cost(30, 300, 4, 0.75) });
  assert.deepEqual(names(groups, true), ["plants", "props"]);
});

test("looks are timed in turns with today's and only on a card", () => {
  const looks = ["--ride", "--any-card", "--looks", "--only", "ride_fight_24"];
  assert.equal(options(looks).targets[0].looks, true);
  assert.equal(options(looks.toSpliced(2, 1)).targets[0].looks, undefined);
  for (const flag of ["--looks", "--films"]) {
    assert.throws(() => options(["--counts-only", flag]), /need a card/);
    assert.throws(() => options([flag]), /add --ride/);
  }
  assert.throws(() => options([...looks, "--census-frames", "3"]), /10 census frames/);
  const filmed = options(looks.with(2, "--films")).targets[0];
  assert.deepEqual([filmed.looks, filmed.films], [true, true]);
  const spec = { id: "ride_park_dam", sample_s: 1, any_card: true };
  const row = { old_ms: [24, 90, 23], new_ms: [19, 20, 18], saved_ms: 5, saved_least_ms: 4 };
  const timed = { looks: { "edges: off": { ...row, saved_most_ms: 6 } } };
  const data = { ...sample(spec), adapter: "Apple M1", texture_mb: 512, cost: timed };
  for (const frame of data.frames) Object.assign(frame, { physics_ms: 3, physics_ticks: 2 });
  const results = { [spec.id]: summarizeSample(data, spec) };
  const page = costMarkdown({ passes: [{ results }] }).join("\n");
  assert.match(page, /\| edges: off \| 24\.00 \| 19\.00 \| 5\.00 \| 4\.00 to 6\.00 \|/);
});

test("the cost page gives times only for a real card", () => {
  const spec = { id: "ride_park_dam", sample_s: 1, any_card: true };
  const page = (adapter, gpuMs) => {
    const data = { ...sample(spec), adapter, texture_mb: 512, cost: { pictures: [picture] } };
    for (const frame of data.frames)
      Object.assign(frame, {
        physics_ms: 3,
        physics_ticks: 2,
        ...(gpuMs === undefined ? {} : { gpu_ms: gpuMs }),
      });
    return costMarkdown({ passes: [{ results: { [spec.id]: summarizeSample(data, spec) } }] }).join(
      "\n",
    );
  };
  const counted = page("llvmpipe (LLVM 20.1)");
  assert.match(counted, /counts only, no times/);
  assert.match(counted, /\| props\/Shed \| 50 % \| 50 \| 500 \| 50 \| 500 \|\n/);
  assert.doesNotMatch(counted, /FPS| ms\b/);
  assert.doesNotMatch(counted, /all passes/i);
  const shedRow = picture.parts["props/Shed"];
  Object.assign(picture.whole, { card_draws: 200, card_triangles: 10000 });
  Object.assign(shedRow, { card_draws: 100, card_triangles: 1000 });
  const byCard = page("llvmpipe (LLVM 20.1)");
  assert.match(byCard, /ask the card for 200 draw calls and 10000 triangles/);
  assert.match(byCard, /\| Draw calls, all passes \| Triangles, all passes \|\n/);
  assert.match(byCard, /\| props\/Shed \| 30 % \| 50 \| 500 \| 50 \| 500 \| 100 \| 1000 \|$/m);
  for (const row of [picture.whole, shedRow])
    Object.assign(row, { card_draws: 0, card_triangles: 0 });
  const timed = page("NVIDIA GeForce RTX 4080");
  assert.match(timed, /100 FPS, middle 10\.0 ms.* 1\.50 ms of calculation per step/);
  assert.match(timed, /\| Whole picture without .*\n.*\n\| glow \| 0\.75 \| 0\.25 \|/);
  assert.doesNotMatch(timed, /counts only/);
  assert.match(timed, /hold 80 % of the draws and 80 % of the triangles/);
  const mac = page("Apple M1", 0);
  assert.doesNotMatch(mac, /Don't trust/);
  picture.eye = "(1.0, 2.0, 3.0)";
  picture.looks = "(0.00, -0.30, -0.95)";
  assert.match(page("Apple M1", 0), /Camera at \(1\.0, 2\.0, 3\.0\), looking along/);
  delete picture.eye;
  assert.match(mac, /\| Shadow triangles \| Frame ms \|\n/);
  assert.match(mac, /\| glow \| 1\.50 \|/);
  assert.doesNotMatch(mac, /GPU ms/);
  assert.doesNotMatch(mac, /NOT RELIABLE/);
  const shed = picture.parts["props/Shed"];
  shed.unsteady = true;
  assert.match(page("Apple M1", 0), /NOT RELIABLE: 1 parts/);
  delete shed.unsteady;
  shed.shadow_triangles = 1500;
  assert.match(page("Apple M1", 0), /NOT RELIABLE: 0 parts.* hold 130 %/);
  shed.shadow_triangles = 500;
});

test("a stall in one pass neither leads the cost table nor hides", () => {
  const spec = { id: "ride_park_dam", sample_s: 1, any_card: true };
  let number = 0;
  const pass = (shed, flora, more = {}) => {
    const parts = {
      ...more,
      "props/Shed": cost(50, 500, shed, 0),
      "plants/Flora": cost(10, 100, flora, 0),
      "props/Empty": cost(0, 0, 50, 0),
    };
    const passes = { glow: cost(0, 0, shed, 0) };
    const data = {
      ...sample(spec),
      texture_mb: 1,
      cost: { pictures: [{ ...picture, parts, passes }] },
    };
    return { pass: ++number, results: { [spec.id]: summarizeSample(data, spec) } };
  };
  const page = costMarkdown({ passes: [pass(50, 2), pass(4, 2.2), pass(3, 1.9)] }).join("\n");
  assert.match(page, /\| props\/Shed \|.* 4\.00 \| 0\.00 \| 3\.00 to 50\.00, .*NOT USABLE \|/);
  assert.match(page, /\| plants\/Flora \|.* 2\.00 \| 0\.00 \| 1\.90 to 2\.20, 0\.00 to 0\.00 \|/);
  assert.ok(page.indexOf("plants/Flora") < page.indexOf("props/Shed"));
  assert.match(page, /\| glow \| 4\.00 .*NOT USABLE/);
  assert.doesNotMatch(page, /Empty/);
  assert.doesNotMatch(page, /taken apart once/);
  const steady = Object.fromEntries(
    Array.from({ length: 13 }, (_, i) => [`props/Steady${i}x`, cost(20, 200, 0.5 + i / 100, 0)]),
  );
  const cliffs = (ms) => ({ ...steady, "terrain/Cliffs": cost(30, 300, ms, 0) });
  const long = costMarkdown({
    passes: [
      pass(1, 1, { ...cliffs(3), "effects/danger": cost(1, 10, 50, 0) }),
      pass(1, 1, cliffs(5)),
      pass(1, 1, cliffs(8)),
    ],
  }).join("\n");
  assert.match(long, /\| terrain\/Cliffs \|.* 5\.00 \|.*NOT USABLE \|/);
  assert.match(long, /\| effects\/danger \|.*NOT USABLE, seen in one pass \|/);
  assert.ok(long.indexOf("effects/danger") > long.indexOf("props/Steady12x"));
  const one = costMarkdown({ passes: [pass(50, 2)] }).join("\n");
  assert.match(one, /taken apart once/);
  assert.doesNotMatch(one, /NOT USABLE|Between the passes/);
});

test("the park's own fight is the standard, and every result says which fight it was", async () => {
  const fights = (argv) => options(argv).targets.map((target) => target.fight);
  assert.deepEqual(fights(["--only", "park_dam,s4_horde60"]), ["none", "real"]);
  assert.deepEqual(fights(["--ride", "--only", "ride_fight_24"]), ["real"]);
  assert.deepEqual(fights(["--only", "s4_horde60", "--fight", "respawn"]), ["respawn"]);
  assert.throws(() => options(["--fight", "toString"]), /real, respawn, undying/);
  const page = async (fight) => {
    const config = options([
      "--only",
      "s4_horde60",
      "--passes",
      "1",
      "--sample-s",
      "2",
      "--fight",
      fight,
    ]);
    const run = (spec) => {
      const data = { ...sample(spec), combat_s: 2, fallen: 40, drawn_frames: 20 };
      data.frames = Array.from({ length: 20 }, (_, i) => ({
        ...data.frames[0],
        frametime_ms: 100,
        physics_ticks: 2,
        physics_ms: i < 10 ? 20 : 6,
        standing: i < 10 ? 58 : 20,
        fallen: i < 10 ? 2 : 40,
        struck: i * 10,
      }));
      return data;
    };
    const result = await measure(config, run, () => ({ loadavg: [1] }));
    return markdown({ ...result, wallpaper_paused: true });
  };
  const real = await page("real");
  assert.match(
    real,
    /fight "real", the park's own fight\. 60 machines at the start, 20 at the end, 20\.0 fall/,
  );
  assert.match(
    real,
    /\| 1 \| 58 \| 2 \| 90 \| 10 \| 100\.0 \| 10\.00 \|\n\| 2 \| 20 \| 38 \| 100 \| 10 \| 100\.0 \| 3\.00 \|/,
  );
  assert.match(
    await page("respawn"),
    /fight "respawn", STRESS TEST, every fallen machine is replaced/,
  );
});

test("a long stall keeps its place among the seconds, and a failed pass keeps its number", async () => {
  const row = (ms) => ({
    frametime_ms: ms,
    physics_ms: 1,
    physics_ticks: 1,
    standing: 9,
    fallen: 0,
    struck: 0,
  });
  const seconds = eachSecond([row(500), row(2600), row(500)]);
  assert.deepEqual(
    seconds.map((second) => second?.pictures ?? 0),
    [2, 0, 0, 1],
  );
  const config = options(["--only", "s4_horde60", "--passes", "2", "--sample-s", "0.5"]);
  const run = (spec, pass) => {
    if (pass === 1) throw Object.assign(new Error("time limit"), { view: true });
    return sample(spec);
  };
  const page = markdown({
    ...(await measure(config, run, () => ({ loadavg: [1] }))),
    wallpaper_paused: true,
  });
  assert.match(page, /- Pass 2: fight "real"/);
  assert.doesNotMatch(page, /- Pass 1: fight/);
});

test("what a picture takes outside the steps is listed only above the noise", () => {
  const spec = { id: "ride_park_dam", sample_s: 1, any_card: true };
  const saved_ms = {
    "nothing, for the noise": [0.1, -0.2, 0.05, 0, 0.1, -0.1],
    "ALL scripts of a picture": [4, 4.2, 3.9],
    "layer: Hud": [0.6, 0.5, 0.7],
    "engine: Timer": [0.9, 0.01, 0.8],
    "shadows of the sun": [0.1, 0.1, 0.1],
  };
  const scripts_ms = { vfx: 0.2, hud: 1.03 };
  const outside_steps = { standing: 1, outside_ms: 8, work_ms: 5, rounds: 3, saved_ms, scripts_ms };
  const data = {
    ...sample(spec),
    texture_mb: 17592186041028,
    cost: { pictures: [] },
    outside_steps,
  };
  const page = (more) =>
    costMarkdown({
      passes: [{ pass: 1, results: { [spec.id]: summarizeSample({ ...data, ...more }, spec) } }],
    }).join("\n");
  assert.match(page({}), /differ by up to 0\.20 ms.*: 2 of 4 things/);
  assert.match(
    page({}),
    /\| ALL scripts of a picture \| 4\.00 \| 3\.90 to 4\.20 \|\n\| layer: Hud \| 0\.60 \| 0\.50 to 0\.70 \|\n\n/,
  );
  assert.match(
    page({}),
    /2 scripts .* 1\.23 ms together[^]*\| hud \| 1\.03 \|\n\| vfx \| 0\.20 \|$/,
  );
  assert.match(page({}), /Textures unknown\./);
  assert.match(page({ texture_mb: 48.2 }), /Textures 48 MB\./);
  assert.doesNotMatch(page({ adapter: "llvmpipe" }), /outside the steps/);
  const few = { ...saved_ms, "nothing, for the noise": [0.1, -0.2, 0.05] };
  const short = page({ outside_steps: { ...outside_steps, saved_ms: few } });
  assert.match(short, /fewer than six turns/);
  assert.doesNotMatch(short, /\| layer: Hud/);
  const [target] = options(["--ride", "--switch-rounds", "3"]).targets;
  assert.equal(target.switch_rounds, 3);
  assert.deepEqual(target.switch_only, []);
  const [some] = options([
    "--ride",
    "--switch-rounds",
    "3",
    "--switch-only",
    "layer: Hud;engine: Timer",
  ]).targets;
  assert.deepEqual(some.switch_only, ["layer: Hud", "engine: Timer"]);
  assert.ok(!("switch_rounds" in options([]).targets[0]));
  assert.throws(() => options(["--switch-rounds", "x"]), /switch rounds/);
});
