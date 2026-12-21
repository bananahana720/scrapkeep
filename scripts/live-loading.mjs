// Run with node scripts/live-loading.mjs [--exe=.../core-loop.x86_64] [--cold-30] [--stage=6 --boss] [--plant-live-stall].
// The release needs tools included (npm run sketch:export -- --self-play).
import { spawn } from "node:child_process";
import { cpSync, mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import path from "node:path";
import { hardenGamescopeLaunch } from "./dev-console.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";
import { isolatedXdgStateEnv, resolveGodotBinary } from "./lib/godot-runtime.mjs";

const args = process.argv.slice(2);
const exe = args.find((a) => a.startsWith("--exe="))?.slice(6);
const stage = Number(args.find((a) => a.startsWith("--stage="))?.slice(8) ?? 2);
const boss = args.includes("--boss");
if (![2, 3, 4, 5, 6].includes(stage) || (boss && stage % 2))
  throw new Error("Choose stage 2–6 or a boss after stage 2, 4 or 6.");
const parent = path.join(REPO_ROOT, "artifacts/local/live-loading");
mkdirSync(parent, { recursive: true });
const dir = mkdtempSync(path.join(parent, "launch-"));
const env = isolatedXdgStateEnv(process.env, dir);
for (const key of ["XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"]) mkdirSync(env[key]);
const cold30 = args.includes("--cold-30");
const warm = args.find((a) => a.startsWith("--warm-from="))?.slice(12);
if (warm && cold30) throw new Error("--cold-30 requires a fresh cache.");
env.HOME = path.join(dir, "home");
mkdirSync(env.HOME);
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
      'echo LIVE_START; exec "$@"',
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
      ...(cold30 ? ["--cold-30"] : []),
      ...(boss ? ["--live-boss"] : []),
      ...(args.includes("--plant-live-stall") ? ["--plant-live-stall"] : []),
    ],
  },
  env,
);
const child = spawn(spec.command, spec.args, { env: spec.env, detached: true });
let output = "",
  video,
  started,
  previous,
  firstMotion,
  lastMotion,
  still = 0,
  at = 0;
const elapsed = () => Math.round(performance.now() - started);
function finishCapture() {
  if (lastMotion && elapsed() - lastMotion > still) {
    still = elapsed() - lastMotion;
    at = lastMotion;
  }
  video?.kill();
}
const timeout = setTimeout(
  () => {
    finishCapture();
    process.kill(-child.pid, "SIGKILL");
  },
  cold30 ? 240000 : 115000,
);
function capture(node) {
  // Sample the compositor independently. A motionless menu can still draw at 60 fps.
  video = spawn(
    "gst-launch-1.0",
    [
      "-q",
      "pipewiresrc",
      "path=" + node,
      "do-timestamp=true",
      "keepalive-time=100",
      "!",
      "videorate",
      "drop-only=true",
      "!",
      "video/x-raw,framerate=10/1",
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
      if (!started || !output.includes("SCRAPKEEP_TITLE_INTERACTIVE")) continue;
      const now = elapsed();
      if (previous) {
        let changed = 0;
        for (let i = 0; i < pixels; i++) if (Math.abs(previous[i] - frame[i]) > 4) changed++;
        if (changed >= pixels * 0.002) {
          if (lastMotion && now - lastMotion > still) {
            still = now - lastMotion;
            at = lastMotion;
          }
          firstMotion ??= now;
          lastMotion = now;
          previous = frame;
        }
      } else previous = frame;
    }
  });
}
for (const stream of [child.stdout, child.stderr])
  stream.on("data", (data) => {
    output += data;
    if (!started && output.includes("LIVE_START")) started = performance.now();
    const node = !video && /stream available on node ID: (\d+)/.exec(output);
    if (node) capture(node[1]);
    if (data.includes("LIVE_DONE")) finishCapture();
  });
const code = await new Promise((resolve) => child.on("close", resolve));
clearTimeout(timeout);
video?.kill();
writeFileSync(path.join(dir, "play.log"), output);
const ms = (name) => Number(new RegExp(name + " ms=(\\d+)").exec(output)?.[1]);
const menu = ms("SCRAPKEEP_MENU_READY"),
  control = ms("SCRAPKEEP_FIRST_CONTROL"),
  pick = ms("LIVE_PICK"),
  rolling = ms("LIVE_ROLL stage=1"),
  change = ms("LIVE_CHANGE"),
  roll = ms("LIVE_ROLL stage=" + stage),
  retry = ms("LIVE_RETRIED") - ms("LIVE_RETRY"),
  title = ms("LIVE_TITLE") - ms("LIVE_RETURN"),
  arena = boss ? ms("LIVE_ARENA stage=" + stage) - ms("LIVE_BOSS") : undefined;
// Include the very first draw after control and any long frame crossing the
// 30-second boundary. The normal 50 ms gameplay limit still applies after 3 s.
const coldFrames = [...output.matchAll(/LIVE_FRAME t=(\d+) gap=(\d+)/g)]
  .map((m) => ({ end: +m[1] / 1000, ms: +m[2] / 1000 }))
  .filter(({ end, ms: gap }) => end > control && end - gap < control + 30000);
const coldMaxMs = cold30 ? Math.max(0, ...coldFrames.map((f) => f.ms)) : undefined;
const plays = [...output.matchAll(/LIVE_PLAY stage=(\d+) samples=(\d+) max_us=(\d+)/g)].map(
  (m) => ({ stage: +m[1], samples: +m[2], maxMs: +m[3] / 1000 }),
);
console.log({
  dir,
  firstMotion,
  menu,
  firstControl: control,
  coldMaxMs,
  pilotToControl: control - pick,
  pilotToRoll: rolling - pick,
  stageChange: roll - change,
  arena,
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
  !(control > pick) ||
  !(rolling >= control) ||
  (cold30 && (coldMaxMs > 250 || !(change - control >= 30000))) ||
  (warm && rolling - pick >= 3000) ||
  !(roll > change) ||
  still > 1000 ||
  !(retry > 0 && title > 0) ||
  (boss && !(arena > 0)) ||
  plays.length !== (boss ? 3 : 2) ||
  plays.some((p, i) => p.stage !== (i === 0 ? 1 : stage) || !p.samples || p.maxMs > 50)
)
  process.exitCode = 1;
