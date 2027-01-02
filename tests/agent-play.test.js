import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";
import {
  appendFileSync,
  readdirSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { setTimeout as sleep } from "node:timers/promises";
import { copySave, local } from "../scripts/lib/play-runtime.mjs";
import { privateSink } from "../scripts/lib/film-sink.mjs";
import { parseInputs, placed } from "../scripts/lib/play-input.mjs";
import { frames } from "../scripts/lib/play-movie.mjs";

test("chords preserve shared keys and spread a look over the requested frames", () => {
  assert.deepEqual(
    parseInputs("W 1.5; W+Space 0.2; look 40 -5 over 0.6 while W; LMB 0.8; wait 0.5"),
    [
      { keys: ["W"], frames: 45 },
      { keys: ["W", "SPACE"], frames: 6 },
      { keys: ["W"], frames: 18, look: [40, -5] },
      { keys: ["LMB"], frames: 24 },
      { keys: [], frames: 15 },
    ],
  );
});
test("clicks and repeated taps include a release", () => {
  assert.deepEqual(parseInputs("click 800 215; tap 1; tap 1"), [
    { keys: ["LMB"], click: [800, 215], frames: 3 },
    { keys: [], frames: 1 },
    { keys: ["1"], frames: 3 },
    { keys: [], frames: 1 },
    { keys: ["1"], frames: 3 },
    { keys: [], frames: 1 },
  ]);
});
test("invalid programs fail before any input is sent", () => {
  for (const bad of [
    "W 1; god on",
    "W+ 1",
    "wait -2",
    "W Infinity",
    "tap",
    "look 4 NaN over 1",
    "look 2 4 over 1 while",
    "click -1 3",
    "tap Z junk",
    "wait 0",
  ])
    assert.throws(() => parseInputs(bad), bad);
});

async function inTemporaryFolder(name, run) {
  const dir = mkdtempSync(path.join(os.tmpdir(), name));
  try {
    await run(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function withFakePulse(run) {
  return inTemporaryFolder("film-test-", (dir) => {
    writeFileSync(path.join(dir, "pactl"), '#!/bin/sh\necho "$@" >> "$CALLS"\necho 127\n', {
      mode: 0o755,
    });
    return run({
      ...process.env,
      PATH: dir + ":" + process.env.PATH,
      CALLS: path.join(dir, "calls"),
    });
  });
}

test("normal close unloads the exact private module", () =>
  withFakePulse(async (env) => {
    const guard = await privateSink(env);
    await guard.close();
    assert.deepEqual(readFileSync(env.CALLS, "utf8").trim().split("\n"), [
      "load-module module-null-sink sink_name=" +
        guard.name +
        " sink_properties=device.description=" +
        guard.name,
      "unload-module 127",
    ]);
  }));
test("the private module is unloaded even if the recorder is killed", () =>
  withFakePulse(async (env) => {
    const file = new URL("../scripts/lib/film-sink.mjs", import.meta.url);
    const recorder = spawn(
      process.execPath,
      [
        "--input-type=module",
        "-e",
        `import {privateSink} from "${file}";console.log((await privateSink(process.env)).name)`,
      ],
      { env },
    );
    await once(recorder.stdout, "data");
    recorder.kill("SIGKILL");
    await once(recorder, "exit");
    for (let i = 0; i < 100 && !readFileSync(env.CALLS, "utf8").includes("unload-module"); i++)
      await sleep(25);
    assert.match(readFileSync(env.CALLS, "utf8"), /unload-module 127\n$/);
  }));

test("motion windows skip loading and menus and count repeated pictures", async () => {
  const { measure } = await import("../scripts/lib/film-motion.mjs");
  const black = Buffer.alloc(100),
    white = Buffer.alloc(100, 255);
  const gray = Buffer.alloc(100);
  gray[0] = 1;
  const film = [
    white,
    black,
    gray,
    black,
    white,
    black,
    ...Array(20).fill(white),
    ...Array.from({ length: 59 }, (_, i) => (i % 2 ? black : white)),
  ];
  const rows = await measure(film, 2, [
    { at: 0.5, playing: true },
    { at: 3, playing: false },
    { at: 13, playing: true },
  ]);
  assert.deepEqual(rows, [
    { start: 0.5, end: 40.5, playSeconds: 30, picturesPerSecond: 58 / 30, longestGapMs: 1500 },
    { start: 40.5, end: 42.5, playSeconds: 2, picturesPerSecond: 2, longestGapMs: 500 },
  ]);
});

test("save copies are independent and exclude links, logs and graphics caches", () =>
  inTemporaryFolder("save-test-", (dir) => {
    const source = path.join(dir, "source"),
      target = path.join(dir, "copy");
    mkdirSync(source);
    const discarded = ["logs", "vulkan", "metal", "shader_cache"];
    for (const name of discarded) mkdirSync(path.join(source, name));
    writeFileSync(path.join(source, "run.json"), "original");
    symlinkSync("run.json", path.join(source, "link"));
    copySave(source, target);
    writeFileSync(path.join(target, "run.json"), "changed");
    assert.equal(readFileSync(path.join(source, "run.json"), "utf8"), "original");
    for (const name of [...discarded, "link"]) assert.ok(!existsSync(path.join(target, name)));
  }));

test("a picture that is still being written waits for the next look", () =>
  inTemporaryFolder("movie-test-", (dir) => {
    const header = Buffer.alloc(332);
    header.writeUInt32LE(48000, 308);
    header.writeUInt16LE(16, 318);
    header.write("movi", 328);
    const chunk = (id, bytes, size = bytes.length) => {
      const head = Buffer.alloc(8);
      head.write(id);
      head.writeUInt32LE(size, 4);
      return Buffer.concat([head, bytes]);
    };
    const whole = [chunk("01wb", Buffer.alloc(4)), chunk("00db", Buffer.from("first picture!"))];
    const cut = [chunk("01wb", Buffer.alloc(4)), chunk("00db", Buffer.from("half"), 20)];
    writeFileSync(path.join(dir, "play.avi"), Buffer.concat([header, ...whole, ...cut]));
    const seen = frames(dir);
    assert.equal(seen.total, 1);
    assert.equal(seen.pos, 332 + Buffer.concat(whole).length);
    assert.equal(readFileSync(seen.final, "utf8"), "first picture!");
  }));

test("an acknowledged act survives a partial picture and the next act catches up once", async () => {
  mkdirSync(local, { recursive: true });
  const dir = mkdtempSync(path.join(local, "partial-"));
  const movie = path.join(dir, "play.avi");
  const cursor = path.join(dir, "cursor.json");
  const header = Buffer.alloc(332);
  header.writeUInt32LE(48000, 308);
  header.writeUInt16LE(16, 318);
  header.write("movi", 328);
  const drawn_by = "a renderer on a driver, a card";
  const picture = Buffer.from("00db\x04\0\0\0test");
  const inputs = () =>
    readFileSync(path.join(dir, "inputs.jsonl"), "utf8")
      .trim()
      .split("\n")
      .map((row) => JSON.parse(row));
  async function act(input, flush) {
    const child = spawn(
      process.execPath,
      ["scripts/agent-play.mjs", "act", "--session", path.basename(dir), input],
      {
        env: { ...process.env, PATH: dir + ":" + process.env.PATH },
      },
    );
    const exit = once(child, "close");
    let errors = "";
    child.stderr.on("data", (data) => {
      errors += data;
      if (flush && errors.includes("Retrying")) {
        flush();
        flush = null;
      }
    });
    const inbox = path.join(dir, "in");
    const request = () => readdirSync(inbox).find((name) => name.endsWith(".req.json"));
    while (!request() && child.exitCode === null && child.signalCode === null) await sleep(10);
    const file = request();
    assert.ok(file, "the command ended without a request: " + errors);
    const { id } = JSON.parse(readFileSync(path.join(inbox, file)));
    rmSync(path.join(inbox, file));
    writeFileSync(path.join(dir, "out", id + ".res.json"), JSON.stringify({ drawn_by }));
    assert.equal((await exit)[0], 0, errors);
    assert.deepEqual(readdirSync(inbox), []);
    return errors;
  }
  try {
    mkdirSync(path.join(dir, "in"));
    writeFileSync(path.join(dir, "ready.json"), JSON.stringify({ ready: true, pid: process.pid }));
    writeFileSync(cursor, JSON.stringify({ total: 30, pos: 332, size: "1600x900" }));
    writeFileSync(movie, Buffer.concat([header, picture.subarray(0, -2)]));
    writeFileSync(path.join(dir, "ffmpeg"), "#!/bin/sh\ncat >/dev/null\n", { mode: 0o755 });
    assert.match(await act("W 0.03"), /Input played and saved/);
    assert.deepEqual(inputs(), [{ at: 1, end: 31 / 30, input: "W 0.03", drawn_by }]);
    assert.equal(JSON.parse(readFileSync(cursor)).pos, 332);
    appendFileSync(movie, Buffer.concat([picture.subarray(-2), picture.subarray(0, -2)]));
    assert.match(
      await act("D 0.03", () => appendFileSync(movie, picture.subarray(-2))),
      /Retrying/,
    );
    assert.deepEqual(inputs(), [
      { at: 1, end: 31 / 30, input: "W 0.03", drawn_by },
      { at: 31 / 30, end: 32 / 30, input: "D 0.03", drawn_by },
    ]);
    const seen = JSON.parse(readFileSync(cursor));
    assert.equal(seen.pos, 332 + 2 * picture.length);
    assert.equal(seen.total, 32);
    assert.equal(readFileSync(seen.final, "utf8"), "test");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a place for the ball names x, z, heading and speed", () => {
  assert.deepEqual(placed("-12.5,30"), [-12.5, 30, 0, null, 0]);
  assert.deepEqual(placed("1,2,90,20"), [1, 2, 90, null, 20]);
  for (const wrong of ["", "1", "1,a", "1,2,3,4,5"]) assert.throws(() => placed(wrong), /Use --at/);
});
