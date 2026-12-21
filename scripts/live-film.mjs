#!/usr/bin/env node
import { execFileSync, spawn } from "node:child_process";
import { mkdirSync, openSync, closeSync, readFileSync, writeFileSync } from "node:fs";
import { once } from "node:events";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { launch } from "./lib/play-runtime.mjs";
import { privateSink } from "./lib/film-sink.mjs";

function gamescopeNode(pid, env) {
  const dump = JSON.parse(execFileSync("pw-dump", ["-N"], { env, maxBuffer: 1 << 28 }));
  const clients = new Set(
    dump
      .filter(
        (d) =>
          d.type?.endsWith(":Client") &&
          Number(
            d.info?.props?.["pipewire.sec.pid"] ?? d.info?.props?.["application.process.id"],
          ) === pid,
      )
      .map((d) => d.id),
  );
  return dump.find(
    (d) =>
      d.type?.endsWith(":Node") &&
      d.info?.props?.["node.name"] === "gamescope" &&
      clients.has(d.info.props["client.id"]),
  )?.info.props["object.serial"];
}

function pipeline(node, sink, film, fps) {
  return [
    "-e",
    "-q",
    "matroskamux",
    "name=m",
    "!",
    "filesink",
    "location=" + film,
    "pipewiresrc",
    "target-object=" + node,
    "do-timestamp=true",
    "keepalive-time=100",
    "!",
    "queue",
    "max-size-buffers=8",
    "!",
    "videoconvert",
    "!",
    "videorate",
    "!",
    "video/x-raw,framerate=" + fps + "/1,format=NV12",
    "!",
    "nvh264enc",
    "preset=p4",
    "rc-mode=vbr",
    "bitrate=14000",
    "max-bitrate=24000",
    "gop-size=60",
    "!",
    "h264parse",
    "!",
    "queue",
    "!",
    "m.",
    "pulsesrc",
    "device=" + sink + ".monitor",
    "!",
    "audio/x-raw,rate=48000,channels=2",
    "!",
    "audioconvert",
    "!",
    "opusenc",
    "bitrate=160000",
    "!",
    "queue",
    "!",
    "m.",
  ];
}

async function record([folder, seconds, ...rest]) {
  if (!folder || folder === "--help") {
    console.log(
      "Linux: node scripts/live-film.mjs <new folder> <seconds> [--size=1920x1080] [--fps=60] [--self-play ...]\nRequires gamescope, PipeWire, pactl and GStreamer with nvh264enc. Writes play.mkv and play.log.",
    );
    return;
  }
  if (process.platform !== "linux" || !(Number(seconds) > 0 && Number.isFinite(+seconds)))
    throw new Error("Expected Linux and a positive duration");
  const opts = Object.fromEntries(
    rest.filter((a) => /^--(size|fps)=/.test(a)).map((a) => a.slice(2).split("=")),
  );
  const game = rest.filter((a) => !/^--(size|fps)=/.test(a));
  const fps = Number(opts.fps ?? 60);
  if (!Number.isSafeInteger(fps) || fps <= 0) throw new Error("Invalid fps");
  const out = path.resolve(folder);
  mkdirSync(path.dirname(out), { recursive: true });
  mkdirSync(out);
  const env = {
    ...process.env,
    XDG_RUNTIME_DIR: process.env.XDG_RUNTIME_DIR || "/run/user/" + process.getuid(),
  };
  let reason = "";
  for (const signal of ["SIGINT", "SIGTERM", "SIGHUP"])
    process.on(signal, () => {
      reason = signal;
    });
  const sink = await privateSink(env);
  const logPath = path.join(out, "play.log");
  const film = path.join(out, "play.mkv");
  let recorder, finished, failed;
  try {
    const child = launch(out, { size: opts.size ?? "1920x1080", game, fps, sink: sink.name });
    sink.own(child.pid);
    child.on("error", (e) => {
      failed = e;
    });
    child.on("exit", (code) => {
      if (reason) return;
      reason = "game exit " + code;
      if (code !== 0) failed = new Error(reason);
    });
    const stopped = () => failed || reason;
    let node;
    for (let i = 0; i < 100 && !node && !stopped(); i++) {
      await sleep(200);
      node = gamescopeNode(child.pid, env);
    }
    if (failed) throw failed;
    if (!node) throw new Error(reason || "Could not find the gamescope PipeWire node");
    const log = openSync(logPath, "a");
    recorder = spawn("gst-launch-1.0", pipeline(node, sink.name, film, fps), {
      env,
      stdio: ["ignore", log, log],
      detached: true,
    });
    closeSync(log);
    if (recorder.pid) sink.own(recorder.pid);
    finished = once(recorder, "close").catch((e) => {
      failed = e;
    });
    const deadline = Date.now() + seconds * 1000;
    let ending;
    while (!stopped() && Date.now() < deadline) {
      if (recorder.exitCode !== null || recorder.signalCode)
        throw new Error("Recorder exited early. See " + logPath);
      if (
        !ending &&
        game.includes("--self-play") &&
        /self-play: (run won|run ended|stalled|menus stalled)/.test(readFileSync(logPath, "utf8"))
      )
        ending = Date.now() + 75000;
      if (ending && Date.now() >= ending) {
        reason = "self-play complete";
        break;
      }
      await sleep(500);
    }
    if (failed) throw failed;
    reason ||= "time limit";
  } finally {
    try {
      if (recorder) {
        recorder.kill("SIGINT");
        await Promise.race([finished, sleep(8000, null, { ref: false })]);
      }
    } finally {
      await sink.close();
    }
  }
  if (recorder.exitCode !== 0) throw new Error("Film did not finalize. See " + logPath);
  writeFileSync(path.join(out, "done.txt"), (reason || "time limit") + "\n");
  console.log(film);
}
record(process.argv.slice(2)).catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
