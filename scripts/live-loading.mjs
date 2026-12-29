import {
  coldLaunch,
  frameWindow,
  pictureGaps,
  pipelineTotals,
  rosterWindow,
} from "./lib/live-loading.mjs";
import {
  explain,
  filesUnder,
  firstStartVerdict,
  longFrames,
  mendRecording,
  parseSamples,
  standstills,
  standstillTable,
  threadLook,
} from "./lib/standstill.mjs";
import { spawn, spawnSync } from "node:child_process";
import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  statSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { hardenGamescopeLaunch } from "./dev-console.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";
import {
  ensureGodotStateDirs,
  isolatedXdgStateEnv,
  resolveGodotBinary,
} from "./lib/godot-runtime.mjs";

const args = process.argv.slice(2);
const goal = args.find((a) => a.startsWith("--first-start="))?.slice(14);
const plantStill = args.find((a) => a.startsWith("--plant-still="))?.slice(14);
if (goal && !["park", "flume", "brindle"].includes(goal))
  throw new Error("--first-start=park|flume|brindle");
const refill = args.some((a) => a.startsWith("--warm-from="));
if (goal && !refill) args.push("--cold-30");
if (goal === "flume") args.push("--ride");
if (goal === "brindle") args.push("--boss", "--before-boss=45");
if (args.includes("--help")) {
  console.log(
    "node scripts/live-loading.mjs [--exe=.../core-loop.x86_64] [--cold-30 | --warm-from=DIR] [--stage=6 --boss [--before-boss=SECONDS]] [--ride] [--early-play] [--why] [--film] [--plant-live-stall | --plant-menu-stall]",
  );
  console.log(
    "--why names what the game's threads and the driver did in every standstill over 0.3 s.",
  );
  console.log(
    "--first-start=park|brindle judges a first start on empty stores up to that place: no picture stands still for more than a second. --plant-still=PLACE stops the game for 1.5 s there, so the run must fail. Exit 75 means the machine was too full to tell.",
  );
  console.log(
    "--collect-materials, without --exe, writes the materials the game builds in code to assets/generated/code_materials.tres, which the export reads to ship their shaders finished, and one mesh of each kind loaded before the pilots to first_meshes.tres, which a first start asks the driver for.",
  );
  console.log(
    "--time-listeners names every listener of a new run or stage that takes over 2 ms after the pick.",
  );
  console.log("--trace-loads names every file at the moment its load starts, with its thread.");
  console.log(
    "--first-start=flume rides out of the first park into the Flume and prints a table: place, seconds, how long the picture stands still, longest stop. With --warm-from=last it is the same start on the stores the last such run filled. --exe=last takes the newest export of this checkout.",
  );
  console.log("Build the Linux proof executable with npm run sketch:export -- --self-play.");
  process.exit(0);
}
const newest = (folder, fits) => {
  const dirs = existsSync(folder) ? readdirSync(folder).map((name) => path.join(folder, name)) : [];
  const found = dirs.filter(fits).sort((a, b) => statSync(a).mtimeMs - statSync(b).mtimeMs);
  if (!found.length) throw new Error("Nothing fitting in " + folder);
  return found.at(-1);
};
const given = args.find((a) => a.startsWith("--exe="))?.slice(6);
const exe =
  given === "last"
    ? path.join(
        newest(path.join(REPO_ROOT, "artifacts/local/core-loop-export"), (d) =>
          existsSync(path.join(d, "core-loop.x86_64")),
        ),
        "core-loop.x86_64",
      )
    : given;
const stage = Number(args.find((a) => a.startsWith("--stage="))?.slice(8) ?? 2);
const film = args.includes("--film");
const beforeBoss = Number(args.find((a) => a.startsWith("--before-boss="))?.slice(14) ?? 0);
const why = args.includes("--why");
const SAMPLE_HZ = 99;
const ride = args.includes("--ride");
const earlyPlay = args.includes("--early-play");
if (ride && stage !== 2) throw new Error("--ride follows the Dam into stage 2.");
const boss = args.includes("--boss");
if (![2, 3, 4, 5, 6].includes(stage) || (boss && stage % 2))
  throw new Error("Choose stage 2–6 or a boss after stage 2, 4 or 6.");
const parent = path.join(REPO_ROOT, "artifacts/local/live-loading");
mkdirSync(parent, { recursive: true });
const warmGiven = args.find((a) => a.startsWith("--warm-from="))?.slice(12);
const warm =
  warmGiven === "last" ? newest(parent, (d) => existsSync(path.join(d, "filled"))) : warmGiven;
const dir = mkdtempSync(path.join(parent, "launch-"));
const env = isolatedXdgStateEnv(process.env, dir);
ensureGodotStateDirs(env);
const cold30 = args.includes("--cold-30");
if (warm && cold30) throw new Error("--cold-30 requires a fresh cache.");
env.HOME = path.join(dir, "home");
mkdirSync(env.HOME);
const stores = () => filesUnder(dir).filter(({ file }) => /cache|vulkan/.test(file));
Object.assign(env, { __GL_SHADER_DISK_CACHE_PATH: env.XDG_CACHE_HOME });
if (warm) {
  for (const cache of [
    "cache",
    "data/godot/app_userdata/core-loop/shader_cache",
    "data/godot/app_userdata/core-loop/vulkan",
  ]) {
    cpSync(path.join(warm, cache), path.join(dir, cache), { recursive: true });
  }
}
const storesBefore = stores();
if (!warm && storesBefore.length) throw new Error("A cold run needs empty shader stores.");
// quirk: A fresh machine has not read the game's file yet, so its copy in memory goes too.
if (!warm && exe) {
  const drop = spawnSync("dd", ["if=" + path.resolve(exe), "iflag=nocache", "count=0"]);
  if (drop.error || drop.status !== 0) {
    console.warn(
      `live-loading: dd nocache skipped (${drop.error?.message ?? `status ${drop.status}`})`,
    );
  }
}
const machine = () => ({
  load: +os.loadavg()[0].toFixed(1),
  freeGb: +(os.freemem() / 2 ** 30).toFixed(1),
});
const machineBefore = machine();
const spec = hardenGamescopeLaunch(
  {
    command: "gamescope",
    wrapper: "gamescope",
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
      "60",
      "--",
      "sh",
      "-c",
      'echo LIVE_START pid=$$; exec "$@"',
      "game",
      ...(exe
        ? [path.resolve(exe)]
        : [resolveGodotBinary(), "--path", path.join(REPO_ROOT, "sketches/core-loop")]),
      "--audio-driver",
      "Dummy",
      "--resolution",
      "1920x1080",
      "--",
      "--boot-profile",
      "--self-play",
      "--self-play-script=res://tools/live_loading.gd",
      "--live-stage=" + stage,
      ...(cold30 || goal ? ["--cold-30"] : []),
      ...(ride ? ["--live-ride"] : []),
      ...(earlyPlay ? ["--live-early-play"] : []),
      ...(boss ? ["--live-boss"] : []),
      ...(beforeBoss ? ["--live-before-boss=" + beforeBoss] : []),
      ...(args.includes("--collect-materials") ? ["--collect-materials"] : []),
      ...(args.includes("--time-listeners") ? ["--time-listeners"] : []),
      ...(args.includes("--trace-loads") ? ["--trace-loads"] : []),
      ...(args.includes("--plant-menu-stall") ? ["--plant-menu-stall"] : []),
      ...(args.includes("--plant-live-stall") ? ["--plant-live-stall"] : []),
    ],
  },
  env,
);
let child = null;
const onSignal = (sig) => {
  if (child?.pid) {
    try {
      process.kill(-child.pid, sig);
    } catch (error) {
      if (error.code !== "ESRCH") throw error;
    }
  }
  process.off("SIGINT", onSignal);
  process.off("SIGTERM", onSignal);
  process.kill(process.pid, sig);
};
process.on("SIGINT", onSignal);
process.on("SIGTERM", onSignal);
child = spawn(spec.command, spec.args, { env: spec.env, detached: true });
let output = "",
  video,
  started,
  startedMs,
  previous,
  firstMotion,
  lastMotion,
  still = 0,
  at = 0;
const changes = [];
const lines = [];
const looks = [];
let gamePid, sampler, looking;
function watchThreads(pid) {
  sampler = spawn(
    "perf",
    [
      ...["record", "-q", "-e", "cycles:u", "-F", String(SAMPLE_HZ), "-k", "CLOCK_MONOTONIC"],
      ...["-p", String(pid), "-o", path.join(dir, "perf.data")],
    ],
    { stdio: "ignore" },
  );
  looking = setInterval(() => {
    const look = threadLook(pid);
    if (look) looks.push({ at: elapsed(), ...look });
  }, 50);
}
const phases = [{ name: "title", at: 0, startup: true }];
const markers = new Map([
  ["LIVE_PILOT ms=", "pilot"],
  ["LIVE_PICK ms=", "launch"],
  ["SCRAPKEEP_FIRST_CONTROL ms=", "park"],
  ["LIVE_RIDE ms=", "ride"],
  ["LIVE_CHANGE ms=", "change"],
  ["LIVE_ROLL stage=" + stage + " ms=", "nextPark"],
  ...(goal === "flume" ? [["LIVE_PLAY stage=2 ", "end"]] : []),
  ["LIVE_BOSS ms=", "bossEntry"],
  ["LIVE_ARENA stage=", "boss"],
  ["LIVE_RETRY ms=", "retry"],
  ["LIVE_RETURN ms=", "return"],
]);
const elapsed = () => Math.round(performance.now() - started);
function finishCapture() {
  if (changes.length) changes.push(elapsed());
  if (lastMotion && elapsed() - lastMotion > still) {
    still = elapsed() - lastMotion;
    at = lastMotion;
  }
  video?.kill(film ? "SIGINT" : "SIGTERM");
}
const timeout = setTimeout(
  () => {
    finishCapture();
    process.kill(-child.pid, "SIGKILL");
  },
  args.includes("--collect-materials") || args.includes("--time-listeners")
    ? 480000
    : goal && warm
      ? 160000
      : cold30
        ? 440000
        : 115000,
);
function capture(node) {
  video = spawn(
    "gst-launch-1.0",
    [
      "-q",
      "-e",
      "pipewiresrc",
      "path=" + node,
      "do-timestamp=true",
      "keepalive-time=100",
      "!",
      ...(film
        ? [
            "tee",
            "name=live",
            "!",
            "queue",
            "max-size-buffers=8",
            "leaky=downstream",
            "!",
            "videoconvert",
            "!",
            "video/x-raw,format=NV12",
            "!",
            "nvh264enc",
            "preset=p4",
            "rc-mode=vbr",
            "bitrate=14000",
            "gop-size=60",
            "!",
            "h264parse",
            "!",
            "matroskamux",
            "!",
            "filesink",
            "location=" + path.join(dir, "play.mkv"),
            "live.",
            "!",
            "queue",
            "!",
          ]
        : []),
      "videorate",
      "drop-only=true",
      "!",
      "video/x-raw,framerate=20/1",
      "!",
      "videoconvertscale",
      "!",
      "video/x-raw,format=GRAY8,width=160,height=90",
      "!",
      "fdsink",
      "fd=1",
      "sync=false",
    ],
    {
      stdio: ["ignore", "pipe", "inherit"],
      env: { ...process.env, XDG_RUNTIME_DIR: spec.env.XDG_RUNTIME_DIR },
    },
  );
  let pending = Buffer.alloc(0);
  const pixels = 160 * 90;
  video.stdout.on("data", (chunk) => {
    pending = Buffer.concat([pending, chunk]);
    while (pending.length >= pixels) {
      const frame = pending.subarray(0, pixels);
      pending = pending.subarray(pixels);
      if (!started || (!previous && !frame.some((v) => v > 25))) continue;
      const now = elapsed();
      if (previous) {
        let changed = 0;
        for (let i = 0; i < pixels; i++) if (Math.abs(previous[i] - frame[i]) > 4) changed++;
        if (changed >= pixels * 0.002) {
          if (lastMotion && now - lastMotion > still) {
            still = now - lastMotion;
            at = lastMotion;
          }
          changes.push(now);
          firstMotion ??= now;
          lastMotion = now;
          previous = frame;
        }
      } else {
        changes.push(now);
        lastMotion = now;
        previous = frame;
      }
    }
  });
}
for (const stream of [child.stdout, child.stderr])
  stream.on("data", (data) => {
    output += data;
    const start = !started && /LIVE_START pid=(\d+)/.exec(output);
    if (start) {
      started = performance.now();
      startedMs = Number(process.hrtime.bigint()) / 1e6;
      gamePid = +start[1];
      if (why) watchThreads(gamePid);
    }
    if (started)
      for (const text of String(data).split("\n")) if (text) lines.push({ at: elapsed(), text });
    const node = !video && /stream available on node ID: (\d+)/.exec(output);
    if (node) capture(node[1]);
    if (started) {
      for (const [key, name] of markers) {
        if (!output.includes(key)) continue;
        phases.push({
          name,
          at: elapsed(),
          startup: name === "pilot" || name === "launch",
        });
        markers.delete(key);
        if (plantStill === name) {
          process.kill(gamePid, "SIGSTOP");
          setTimeout(() => process.kill(gamePid, "SIGCONT"), 1500);
        }
        if (name === "end") finishCapture();
        else if (goal !== "flume" && goal && name === (goal === "park" ? "change" : "retry")) {
          finishCapture();
          process.kill(-child.pid, "SIGKILL");
        }
      }
    }
    if (data.includes("LIVE_DONE") && goal !== "flume") finishCapture();
  });
const code = await new Promise((resolve) => child.on("close", resolve));
process.off("SIGINT", onSignal);
process.off("SIGTERM", onSignal);
clearTimeout(timeout);
clearInterval(looking);
if (sampler && sampler.exitCode === null) await new Promise((done) => sampler.on("close", done));
if (!video?.killed) video?.kill(film ? "SIGINT" : "SIGTERM");
writeFileSync(path.join(dir, "play.log"), output);
const ms = (name) => Number(new RegExp(name + " ms=(\\d+)").exec(output)?.[1]);
const menu = ms("SCRAPKEEP_MENU_READY"),
  press = ms("LIVE_PRESS"),
  accepted = ms("LIVE_ACCEPTED"),
  control = ms("SCRAPKEEP_FIRST_CONTROL"),
  pick = ms("LIVE_PICK"),
  rolling = ms("LIVE_ROLL stage=1"),
  change = ms("LIVE_CHANGE"),
  roll = ms("LIVE_ROLL stage=" + stage),
  retry = ms("LIVE_RETRIED") - ms("LIVE_RETRY"),
  title = ms("LIVE_TITLE") - ms("LIVE_RETURN"),
  arena = boss ? ms("LIVE_ARENA stage=" + stage) - ms("LIVE_BOSS") : undefined;
const cold = cold30 ? coldLaunch(output, control, change) : undefined;
const roster = rosterWindow(output, press, ms("LIVE_PILOT"), Boolean(warm));
const startupFrames = frameWindow(output, menu, control, 250);
const firstRollFrames = frameWindow(output, pick, rolling, 250);
const rideFrames = ride ? frameWindow(output, ms("LIVE_RIDE"), roll, 100) : undefined;
const plays = [...output.matchAll(/LIVE_PLAY stage=(\d+) samples=(\d+) max_us=(\d+)/g)].map(
  (m) => ({ stage: +m[1], samples: +m[2], maxMs: +m[3] / 1000 }),
);
const { stillByPhase, startupStill } = pictureGaps(changes, phases);
const compilations = pipelineTotals(output);
const still300 = standstills(changes, 300);
if (why) {
  const report = spawnSync(
    "perf",
    ["script", "-i", path.join(dir, "perf.data"), "-F", "tid,time,ip,dso"],
    { encoding: "utf8", maxBuffer: 2 ** 30 },
  );
  const samples =
    !report.error && report.status === 0 ? parseSamples(report.stdout ?? "", startedMs) : [];
  const seen = { looks, samples, lines, mainTid: gamePid, hz: SAMPLE_HZ };
  writeFileSync(
    path.join(dir, "why.json"),
    JSON.stringify(
      {
        samples: samples.length,
        stalls: still300.map((s) => explain(s, seen)),
      },
      null,
      1,
    ),
  );
  writeFileSync(path.join(dir, "looks.json"), JSON.stringify(looks));
}
const storesAfter = stores();
writeFileSync(
  path.join(dir, "stores.json"),
  JSON.stringify({ storesBefore, storesAfter }, null, 1),
);
writeFileSync(
  path.join(dir, "timeline.log"),
  lines.map((line) => String(line.at).padStart(7) + " " + line.text).join("\n"),
);
writeFileSync(
  path.join(dir, "motion.json"),
  JSON.stringify({ changes, phases, stillByPhase, compilations }),
);
if (goal) {
  const machines = [machineBefore, machine()];
  const { changes: picture, lostAt } = mendRecording(changes, longFrames(output));
  const end = picture.at(-1);
  if (lostAt)
    console.log(
      `The recording of the picture ended at ${lostAt} ms. From there on the game's own frames count.`,
    );
  if (goal === "flume") {
    const names = {
      title: "Launch to the pilots",
      pilot: "Pilots until the pick",
      launch: "Pick to first control",
      park: "First park",
      ride: "Ride up to the crest",
      change: "Crossing into the Flume",
      nextPark: "First seconds in the Flume",
    };
    const until = phases.find(({ name }) => name === "end")?.at ?? end;
    const rows = standstillTable(picture, phases, until).map((row) => [
      names[row.place] ?? row.place,
      row.seconds.toFixed(1),
      row.still.toFixed(1),
      row.longest.toFixed(1),
      String(row.overSecond),
    ]);
    const head = ["Place", "Seconds", "Stands still (s)", "Longest (s)", "Stops over 1 s"];
    const table = [head, head.map(() => "---"), ...rows].map((row) => `| ${row.join(" | ")} |`);
    const about = [
      `${warm ? "Stores filled from " + path.basename(warm) : "All shader stores empty"}, ${/SCRAPKEEP_BUILD (commit=\w+)/.exec(output)?.[1] ?? "no build line"}, ${exe ? "export" : "from the project"}`,
      `first picture ${(picture[0] / 1000).toFixed(1)} s, pilots ${(ms("LIVE_PILOT") / 1000).toFixed(1)} s, first control ${(control / 1000).toFixed(1)} s`,
    ];
    writeFileSync(path.join(dir, "table.md"), [...table, "", ...about, ""].join("\n"));
    console.log([...table, "", ...about].join("\n"));
    if (!warm && phases.some(({ name }) => name === "end") && code === 0)
      writeFileSync(path.join(dir, "filled"), "");
  }
  const result = firstStartVerdict({
    changes: picture,
    phases,
    goal: { park: "change", flume: "end" }[goal] ?? "retry",
    errors: output.match(/SCRIPT ERROR:|ERROR:/g)?.length ?? 0,
    machines,
    threads: os.availableParallelism(),
  });
  for (const reason of result.reasons) console.log(reason);
  console.log(
    `first start to ${goal}: ${result.verdict}, first picture ${picture[0]} ms, pilots ${ms("LIVE_PILOT")} ms, rolling ${control} ms, load ${machines.map((m) => m.load).join(" / ")}, free ${machines.map((m) => m.freeGb).join(" / ")} GB, ${dir}`,
  );
  process.exit({ PASS: 0, FAIL: 1 }[result.verdict] ?? 75);
}
console.log({
  dir,
  machine: [machineBefore, machine()],
  storeFiles: [storesBefore.length, storesAfter.length],
  standstills: still300.map(({ from, to }) => `${to - from} ms at ${from}`),
  stillByPhase,
  startupStill,
  startupFrames,
  firstRollFrames,
  roster,
  rideFrames,
  compilations,
  firstMotion,
  menu,
  playPressed: press,
  playResponse: accepted - press,
  playToPilot: ms("LIVE_PILOT") - press,
  firstControl: control,
  ...cold,
  pilotToControl: control - pick,
  pilotToRoll: rolling - pick,
  stageChange: roll - change,
  arena,
  arenaFinishedAhead: /LIVE_AHEAD finished=(\d)/.exec(output)?.[1],
  retry,
  title,
  still,
  at,
  plays,
});
if (
  code !== 0 ||
  /SCRIPT ERROR:|ERROR:/.test(output) ||
  !ms("LIVE_DONE") ||
  !firstMotion ||
  firstMotion > 2000 ||
  !(menu <= 5000) ||
  !startupFrames.passed ||
  !firstRollFrames.passed ||
  !roster.passed ||
  (earlyPlay &&
    (!/LIVE_PRESS ms=\d+ pending_load=1/.test(output) ||
      !(accepted >= press && accepted <= 5000))) ||
  !(control > pick) ||
  !(rolling >= control) ||
  (cold30 && !cold.passed) ||
  (warm && (rolling - pick > 2000 || output.includes("SCRAPKEEP_BOOT first_start=true"))) ||
  !(roll > change) ||
  (stage === 2 && roll - change >= 1000) ||
  (ride &&
    (!(change > ms("LIVE_RIDE")) ||
      !rideFrames.passed ||
      !(stillByPhase.ride <= 100 && stillByPhase.change < 100))) ||
  !compilations.stage1 ||
  startupStill > 500 ||
  still > 500 ||
  !(retry > 0 && title > 0) ||
  (boss && !(arena > 0)) ||
  plays.length !== (boss ? 3 : 2) ||
  plays.some((p, i) => p.stage !== (i === 0 ? 1 : stage) || !p.samples || p.maxMs > 50)
)
  process.exitCode = 1;
