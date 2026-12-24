#!/usr/bin/env node
import { execFileSync, spawn } from "node:child_process";
import {
  appendFileSync,
  existsSync,
  mkdirSync,
  openSync,
  closeSync,
  readFileSync,
  writeFileSync,
} from "node:fs";
import { once } from "node:events";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { copySave, savePath, userDir, launch } from "./lib/play-runtime.mjs";
import { checkRenderLog } from "./lib/render-errors.mjs";
import { KEEP_SWITCH, settleState } from "./lib/run-state.mjs";
import { privateSink } from "./lib/film-sink.mjs";
import { botFinished, STALL_SECONDS, stallWatch } from "./lib/film-stall.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";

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
    console.log(`node scripts/live-film.mjs <new folder> <seconds> [--smooth] [--save=folder] [--size=1920x1080] [--fps=60] [--keep-state] [--self-play ...]
A film that ended well removes <new folder>/state. It stays after an error, a stall, a script error or a stop
by hand, with --keep-state, and when the run continued from --save.
Live Linux recording includes loading and hitches. Needs gamescope, PipeWire, pactl, GStreamer with nvh264enc, ffmpeg and ffprobe.
Use --self-play --self-play-keys=1 --self-play-eyes=1 to play from the title. The time limit includes menus.
A recorder that takes no new picture for ${STALL_SECONDS} s ends the film with an error.
Read motion.txt before judging motion. Any 30 s play window under 50 new pictures/s marks the MKV unfit.
Smooth uses the bot, counts seconds in play, and writes 60 fps Ogg video with sound. Loading times and hitches are not real.
  node scripts/live-film.mjs artifacts/local/live 180 --save=stage1
  node scripts/live-film.mjs artifacts/local/smooth 30 --smooth --save=boss4
Omit --save in smooth mode for a fresh run. Save names come from agent-play reach. A folder path also works.`);
    return;
  }
  const smooth = rest.includes("--smooth");
  if (
    (!smooth && process.platform !== "linux") ||
    !(Number(seconds) > 0 && Number.isFinite(+seconds))
  )
    throw new Error("Expected Linux and a positive duration");
  const opts = Object.fromEntries(
    rest.filter((a) => /^--(size|fps|save)=/.test(a)).map((a) => a.slice(2).split("=")),
  );
  const game = rest.filter(
    (a) => !["--smooth", KEEP_SWITCH].includes(a) && !/^--(size|fps|save)=/.test(a),
  );
  if (game.includes("--save")) throw new Error("Use --save=folder");
  const fps = Number(opts.fps ?? 60);
  if (!Number.isSafeInteger(fps) || fps <= 0) throw new Error("Invalid fps");
  const src = opts.save && savePath(opts.save);
  if (src && !existsSync(path.join(src, "run.json"))) throw new Error("Missing run.json in " + src);
  await enterQueue({ cores: CORES.drawn, kind: "drawn", label: "film" });
  const out = path.resolve(folder);
  mkdirSync(path.dirname(out), { recursive: true });
  mkdirSync(out);
  const size = opts.size ?? "1920x1080";
  if (smooth || opts.save) {
    if (!game.includes("--self-play")) game.push("--self-play");
    for (const setting of ["keys=1", "eyes=1", "until=win"]) {
      if (!game.some((arg) => arg.startsWith("--self-play-" + setting.split("=")[0] + "=")))
        game.push("--self-play-" + setting);
    }
  }
  if (src) {
    copySave(src, path.join(userDir(out), "self-play-film"));
    game.push("--self-play-save=film", "--self-play-continue=1");
  }
  const logPath = path.join(out, "play.log");
  const state = path.join(out, "state");
  if (smooth) {
    if (fps !== 60) throw new Error("Smooth mode uses 60 fps");
    const film = path.join(out, "play.ogv");
    const warning =
      "Smooth 60 fps. Loading times and hitches are not real. Judge them only in live mode.";
    console.log(warning);
    let child;
    const stop = () => {
      try {
        process.kill(-child.pid, "SIGTERM");
      } catch {}
    };
    process.once("SIGINT", stop);
    process.once("SIGTERM", stop);
    child = launch(out, {
      size,
      engine: ["--write-movie", film, "--fixed-fps", "60"],
      game: [...game, "--film-timeline=" + Math.ceil(seconds * 60)],
    });
    const [code] = await once(child, "exit");
    process.off("SIGINT", stop);
    process.off("SIGTERM", stop);
    checkRenderLog(logPath);
    if (code !== 0 || !existsSync(film))
      throw new Error("Smooth capture failed. See " + out + "/play.log");
    writeFileSync(path.join(out, "done.txt"), warning + "\n");
    settleState(state, { logs: [logPath] });
    console.log(film);
    return;
  }
  game.push("--film-timeline=0");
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
  const film = path.join(out, "play.mkv");
  let recorder, finished, failed, started;
  try {
    if (reason) throw new Error(reason);
    const child = launch(out, { size, game, fps, sink: sink.name });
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
    started = Date.now() / 1000;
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
    const stalled = stallWatch(fps);
    let ending;
    while (!stopped() && Date.now() < deadline) {
      if (recorder.exitCode !== null || recorder.signalCode)
        throw new Error("Recorder exited early. See " + logPath);
      const text = readFileSync(logPath, "utf8");
      const now = Date.now() / 1000;
      if (stalled(now, text)) {
        failed = new Error(
          `The recorder took no new picture for ${STALL_SECONDS} s, so the film ends at ${(now - started).toFixed(0)} s. The game was still running.`,
        );
        appendFileSync(logPath, "live-film: " + failed.message + "\n");
        reason = "recorder stalled";
        break;
      }
      if (!ending && game.includes("--self-play") && botFinished(text, game))
        ending = Date.now() + 75000;
      if (ending && Date.now() >= ending) {
        reason = "self-play complete";
        break;
      }
      await sleep(500);
    }
    reason ||= "time limit";
  } finally {
    try {
      if (recorder) {
        recorder.kill("SIGINT");
        await Promise.race([finished, sleep(8000, null, { ref: false })]);
      }
    } finally {
      await sink.close();
      if (existsSync(logPath)) checkRenderLog(logPath);
    }
  }
  if (recorder.exitCode !== 0) throw new Error("Film did not finalize. See " + logPath);
  writeFileSync(path.join(out, "done.txt"), (reason || "time limit") + "\n");
  const { reportMotion } = await import("./lib/film-motion.mjs");
  await reportMotion(film, logPath, started, fps);
  if (failed) throw failed;
  const stuck = /self-play: (menus )?stalled/.test(readFileSync(logPath, "utf8"));
  settleState(state, { ok: !stuck && !reason.startsWith("SIG"), logs: [logPath] });
}
record(process.argv.slice(2)).catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
