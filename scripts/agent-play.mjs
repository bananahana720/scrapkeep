#!/usr/bin/env node
import { appendFileSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";
import { setTimeout as sleep } from "node:timers/promises";
import { isPidAlive, parseSize, sendMailboxRequest, waitForReady } from "./dev-console.mjs";
import { copySave, launch, local, savePath, userDir } from "./lib/play-runtime.mjs";
import { fps, parseInputs, placed } from "./lib/play-input.mjs";
import { pictures, PendingFrame } from "./lib/play-movie.mjs";
import { reach } from "./lib/play-reach.mjs";
import { settleState } from "./lib/run-state.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";

const help = `Play Scrapkeep offscreen with Godot and ffmpeg.
Use a new session name. Each act prints a strip, a full frame and a WAV. Time stops between acts.
If the button says "Starting", use "wait 4" until it changes. Space on the title rolls straight into the park.
P opens the pilot page: tap E to read each page, 1 to pick Sable, then choose a kit by number.
After a death any key goes on to the next morning and Tab opens the page with the numbers.
Move with WASD. Shift boosts and Space jumps.

1. Start fresh and press Play
  node scripts/agent-play.mjs start --session scout
  node scripts/agent-play.mjs act --session scout "tap Space; wait 1"
2. In the park, turn right and up while rolling. Leave a note and finish the film.
  node scripts/agent-play.mjs act --session scout "W 1.5; W+Space 0.2; look 40 -5 over 0.6 while W; LMB 0.8; wait 0.5"
  node scripts/agent-play.mjs note --session scout "Saw a ramp on the left"
  node scripts/agent-play.mjs stop --session scout
3. Earn and resume the first boss entrance
  node scripts/agent-play.mjs reach --stage boss2 --save brindle
  node scripts/agent-play.mjs start --session door --save brindle
  node scripts/agent-play.mjs act --session door "tap C; wait 2"

Hold keys or LMB, RMB, MMB for seconds. Use + to combine. Tap releases after 0.1 s.
Use "click 300 280" in screen pixels. Look uses degrees right/down. Use --debug on act for ball position.
Use "aim 900 400 over 0.3 while W" to turn the view until that screen pixel is in the middle.
Start accepts --save <folder or reach name>, --size 1600x900 and --fps 60 for judging motion. Only a copy is used.
Stop and reach remove their own state/ folder when the run ended well. It stays after a crash, a time limit or a
script error, when the session started from --save, and with --keep-state on start, stop or reach.
trace.csv has one row per physics tick: film frame, ball place, speed, hook. Events of the line stand between the rows.
Start with --yard <row> for a flat test ground with one pack on it, rolling at once. Hold R 0.6 s to start it
again. Rows: sketches/core-loop/src/dev/yard_table.gd. --seed <n> plays another fight.
Start accepts --ground heat for a grey test ground above the park, --ground round to roll beside the great ball, --ground climb
to push it uphill, or --ground <name> for the one in artifacts/local/grounds. There 0 starts again, 9 changes the lane,
8 the ground.
Start accepts --beyond for the stages no run reaches yet; --beyond --ground track is the great track,
--beyond --ground door goes through its last door into the fight. There 7 is the next phase, 5 the end of the climb.
Start accepts --stage 7 to begin a new run in that stage, also in one that no run reaches yet.
Use --at=x,z,heading,speed on act to set the ball down at a place first, facing that way (degrees; 0 is +z, 90 is -x)
and rolling at that speed. It is for looking at one place and is no proof that a player gets there.
Without a graphics card (xvfb-run on Linux) a start takes one or two minutes. The game then uses the low
graphics setting, a coarser world and five new pictures per second of play; the last picture of an act is always new.
Start --sharp draws every picture in full there, which takes many times as long: for a short look at one place.
Use gamescope on Linux or Metal on macOS. Stop before the interactive AVI reaches 4 GB.
Reach takes 1..6 or boss2, boss4, boss6. Use reach --stage all to earn stage1..stage6 and all bosses.
Use short acts in fights. Adjacent steps keep shared keys down, including across acts.
Sessions live in artifacts/local/first-player. Stop leaves play.avi with sound, inputs and notes in seconds, and save/.`;

function name(value) {
  if (!/^[a-zA-Z0-9][\w-]*$/.test(value ?? ""))
    throw new Error("Use a simple name with letters, digits, - or _");
  return value;
}
async function main() {
  const {
    values,
    positionals: [cmd, input],
  } = parseArgs({
    allowPositionals: true,
    options: {
      session: { type: "string" },
      size: { type: "string", default: "1600x900" },
      fps: { type: "string", default: String(fps) },
      save: { type: "string" },
      stage: { type: "string" },
      yard: { type: "string" },
      ground: { type: "string" },
      beyond: { type: "boolean" },
      seed: { type: "string", default: "1" },
      debug: { type: "boolean", default: false },
      at: { type: "string" },
      sharp: { type: "boolean", default: false },
      "keep-state": { type: "boolean" },
      help: { type: "boolean" },
    },
  });
  if (values.help || !cmd) return console.log(help);
  if (cmd === "reach") {
    await enterQueue({ cores: CORES.headless, kind: "headless", label: "reach" });
    return reach(values.stage ?? "", values.stage === "all" ? "" : name(values.save));
  }
  const out = path.join(local, name(values.session));
  const cursor = path.join(out, "cursor.json");
  const record = (kind, doc) =>
    appendFileSync(path.join(out, kind + ".jsonl"), JSON.stringify(doc) + "\n");
  const timeoutMs = 300000;
  // quirk: the first start on a computer without a graphics card builds every shader by processor.
  const startMs = 1500000;
  if (cmd === "start") {
    parseSize(values.size);
    if (!["30", "60", "90"].includes(values.fps)) throw new Error("Use --fps 30, 60 or 90");
    await enterQueue({ cores: CORES.drawn, kind: "drawn", label: "agent-play" });
    const src = values.save && savePath(values.save);
    mkdirSync(local, { recursive: true });
    mkdirSync(out);
    if (src) copySave(src, userDir(out));
    for (const file of ["inputs", "notes"]) writeFileSync(path.join(out, file + ".jsonl"), "");
    const child = launch(out, {
      size: values.size,
      engine: ["--write-movie", path.join(out, "play.avi"), "--fixed-fps", values.fps],
      game: [
        "--agent-play=" + out,
        ...(values.sharp ? ["--sharp"] : []),
        ...(values.yard ? ["--yard=" + values.yard, "--yard-seed=" + values.seed] : []),
        ...(values.ground ? ["--ground=" + name(values.ground)] : []),
        ...(values.stage ? ["--begin-stage=" + name(values.stage)] : []),
        ...(values.beyond || values.stage ? ["--table=beyond"] : []),
      ],
    });
    child.unref();
    const leave = () => {
      process.kill(-child.pid, "SIGTERM");
      process.exit(143);
    };
    process.on("SIGTERM", leave).on("SIGINT", leave);
    try {
      await waitForReady(out, { timeoutMs: startMs, pid: child.pid });
      const first = await pictures(out, { size: values.size, fps: +values.fps });
      writeFileSync(cursor, JSON.stringify(first));
      console.log(first.final);
    } catch (e) {
      if (isPidAlive(child.pid)) process.kill(-child.pid, "SIGTERM");
      throw e;
    }
    return;
  }
  const prev = JSON.parse(readFileSync(cursor));
  const played = prev.played ?? prev.total;
  const rate = prev.fps ?? fps;
  const at = played / rate;
  if (cmd === "stop") {
    const { pid } = JSON.parse(readFileSync(path.join(out, "ready.json")));
    const running = isPidAlive(pid);
    if (running) {
      await sendMailboxRequest(out, { stop: true });
      for (let i = 0; i < 600 && isPidAlive(pid); i++) await sleep(50);
      if (isPidAlive(pid)) throw new Error("Game still closing");
    }
    copySave(userDir(out), path.join(out, "save"));
    settleState(path.join(out, "state"), {
      ok: running,
      logs: [path.join(out, "play.log")],
    });
    return console.log(out);
  }
  if (!input) throw new Error("Expected quoted inputs or note");
  if (cmd === "note") {
    record("notes", { at, text: input });
    return console.log(at.toFixed(2) + " s");
  }
  if (cmd !== "act") throw new Error(help);
  const steps = parseInputs(input, rate);
  const size = parseSize(prev.size);
  for (const { click } of steps) {
    if (click && (click[0] >= size.width || click[1] >= size.height))
      throw new Error("Click outside " + size.text);
  }
  const duration = steps.reduce((total, step) => total + step.frames, 0);
  const response = await sendMailboxRequest(
    out,
    { steps, debug: values.debug, ...(values.at ? { warp: placed(values.at) } : {}) },
    { timeoutMs: timeoutMs + ((duration * 1000) / rate) * 5 },
  );
  // quirk: The game has advanced even if the AVI writer is still buffering a picture.
  prev.played = played + duration;
  record("inputs", { at, end: prev.played / rate, input });
  writeFileSync(cursor, JSON.stringify(prev));
  try {
    const result = await pictures(out, prev);
    writeFileSync(cursor, JSON.stringify({ ...result, played: prev.played }));
    console.log(result.strip + "\n" + result.final + "\n" + result.wav);
  } catch (err) {
    console.warn("Input played and saved. Do not repeat it.");
    if (!(err instanceof PendingFrame)) throw err;
    console.warn("The next act will pick up the missing pictures.");
  }
  if (response.untrue)
    console.log(response.untrue + ". Use --yard, or a computer with a graphics card.");
  if (values.debug)
    console.log(
      "ball",
      response.ball,
      "heading",
      response.heading,
      "pitch",
      response.pitch,
      response.state,
    );
  if (values.debug && response.near) console.log("near", JSON.stringify(response.near));
}
main().catch((err) => {
  console.error(err.message);
  process.exitCode = 1;
});
