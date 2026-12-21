#!/usr/bin/env node
import {
  appendFileSync,
  cpSync,
  existsSync,
  mkdirSync,
  lstatSync,
  readFileSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";
import { setTimeout as sleep } from "node:timers/promises";
import { isPidAlive, parseSize, sendMailboxRequest, waitForReady } from "./dev-console.mjs";
import { launch, local, userDir } from "./lib/play-runtime.mjs";
import { fps, parseInputs } from "./lib/play-input.mjs";
import { frames } from "./lib/play-movie.mjs";
import { reach } from "./lib/play-reach.mjs";

const help = `Play Scrapkeep offscreen with Godot, ffmpeg and ImageMagick 7.
Use a new session name. Each act prints a strip, a full frame and a WAV. Time stops between acts.
If the title says Preparing, use "wait 4" until it changes. In pilot select, tap E to read each page.
Tap 1 to pick Sable, then choose a kit by number. Move with WASD. Shift boosts and Space jumps.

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
Start accepts --save <folder or reach name> and --size 1600x900. Only a copy is used.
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
      save: { type: "string" },
      stage: { type: "string" },
      debug: { type: "boolean", default: false },
      help: { type: "boolean" },
    },
  });
  if (values.help || !cmd) return console.log(help);
  if (cmd === "reach")
    return reach(values.stage ?? "", values.stage === "all" ? "" : name(values.save));
  const out = path.join(local, name(values.session));
  const cursor = path.join(out, "cursor.json");
  const record = (kind, doc) =>
    appendFileSync(path.join(out, kind + ".jsonl"), JSON.stringify(doc) + "\n");
  const timeoutMs = 300000;
  if (cmd === "start") {
    parseSize(values.size);
    let src;
    if (values.save) {
      src = existsSync(values.save)
        ? path.resolve(values.save)
        : path.join(local, "saves", name(values.save));
      if (!lstatSync(src).isDirectory()) throw new Error("Expected a save folder");
    }
    mkdirSync(local, { recursive: true });
    mkdirSync(out);
    if (src)
      cpSync(src, userDir(out), {
        recursive: true,
        filter: (file) => !lstatSync(file).isSymbolicLink(),
      });
    for (const file of ["inputs", "notes"]) writeFileSync(path.join(out, file + ".jsonl"), "");
    const child = launch(out, {
      size: values.size,
      engine: ["--write-movie", path.join(out, "play.avi"), "--fixed-fps", String(fps)],
      game: ["--agent-play=" + out],
    });
    child.unref();
    try {
      await waitForReady(out, { timeoutMs, pid: child.pid });
      const first = frames(out, { size: values.size });
      writeFileSync(cursor, JSON.stringify(first));
      console.log(first.final);
    } catch (e) {
      if (isPidAlive(child.pid)) process.kill(-child.pid, "SIGTERM");
      throw e;
    }
    return;
  }
  const prev = JSON.parse(readFileSync(cursor));
  const at = prev.total / fps;
  if (cmd === "stop") {
    const { pid } = JSON.parse(readFileSync(path.join(out, "ready.json")));
    if (isPidAlive(pid)) {
      await sendMailboxRequest(out, { stop: true });
      for (let i = 0; i < 600 && isPidAlive(pid); i++) await sleep(50);
      if (isPidAlive(pid)) throw new Error("Game still closing");
    }
    cpSync(userDir(out), path.join(out, "save"), {
      recursive: true,
      filter: (file) => !["logs", "shader_cache"].includes(path.basename(file)),
    });
    return console.log(out);
  }
  if (!input) throw new Error("Expected quoted inputs or note");
  if (cmd === "note") {
    record("notes", { at, text: input });
    return console.log(at.toFixed(2) + " s");
  }
  if (cmd !== "act") throw new Error(help);
  const steps = parseInputs(input);
  const size = parseSize(prev.size);
  for (const { click } of steps) {
    if (click && (click[0] >= size.width || click[1] >= size.height))
      throw new Error("Click outside " + size.text);
  }
  const duration = steps.reduce((total, step) => total + step.frames, 0);
  const response = await sendMailboxRequest(
    out,
    { steps, debug: values.debug },
    { timeoutMs: timeoutMs + ((duration * 1000) / fps) * 5 },
  );
  const result = frames(out, prev);
  writeFileSync(cursor, JSON.stringify(result));
  record("inputs", { at, end: result.total / fps, input });
  console.log(result.strip + "\n" + result.final + "\n" + result.wav);
  if (values.debug) console.log("ball", response.ball);
}
main().catch((err) => {
  console.error(err.message);
  process.exitCode = 1;
});
