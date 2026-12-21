// Offscreen integration check. Use the same earned stage 1 save for both starts.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync, statSync } from "node:fs";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { local } from "./lib/play-runtime.mjs";
import { fps } from "./lib/play-input.mjs";

const save = process.argv[2] ?? "stage1";
const cli = path.join(import.meta.dirname, "agent-play.mjs");
const sequence = ["W 1.2", "W+Space 0.2; W 0.6", "look 25 -5 over 0.5 while W; W 0.5"];
async function play(gap, session) {
  const out = path.join(local, session);
  const cmd = (action, ...args) =>
    execFileSync(process.execPath, [cli, action, "--session", session, ...args], {
      encoding: "utf8",
    }).trim();
  console.log(out);
  const position = [];
  cmd("start", "--save", save, "--size", "960x540");
  try {
    cmd("act", "wait 25; tap C; wait 1");
    const movie = path.join(out, "play.avi");
    const cursor = () => JSON.parse(readFileSync(path.join(out, "cursor.json")));
    const start = cursor().total;
    for (const input of sequence) {
      if (gap && position.length) {
        const before = statSync(movie).size;
        await sleep(gap);
        assert.equal(statSync(movie).size, before, "movie advanced during idle");
      }
      const before = cursor().total;
      const response = cmd("act", "--debug", input);
      const ball = /ball \(([^)]+)\)/.exec(response);
      assert.ok(ball, "expected a player");
      position.push(ball[1].split(",").map(Number));
      const { wav, total } = cursor();
      const bytes = execFileSync("ffmpeg", ["-loglevel", "error", "-i", wav, "-f", "s16le", "-"]);
      assert.equal(bytes.length, ((total - before) * 48000 * 4) / fps);
      assert.ok(
        bytes.some((b) => b !== 0),
        "silent clip",
      );
    }
    assert.notDeepEqual(position[0], position.at(-1), "ball did not roll");
    const result = { frames: cursor().total - start, position };
    console.log(JSON.stringify(result));
    return result;
  } finally {
    cmd("stop");
  }
}
const prefix = "gap-" + process.pid;
const uninterrupted = await play(0, prefix + "-normal");
const delayed = await play(12000, prefix + "-delayed");
assert.deepEqual(delayed, uninterrupted);
console.log("PASS: same movement and film length with two 12-second gaps");
