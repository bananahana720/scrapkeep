import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { setTimeout as sleep } from "node:timers/promises";

import {
  agentPlayFlags,
  copySave,
  launch,
  played,
  root,
  shareShaders,
  userDir,
} from "./play-runtime.mjs";

test("two sessions share compiled shaders, and a copied save leaves them behind", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "play-runtime-"));
  try {
    const store = path.join(dir, "store");
    const [first, second] = ["first", "second"].map((name) => path.join(dir, name));
    const env = {};
    shareShaders(first, env, store);
    shareShaders(second, env, store);
    shareShaders(second, env, store);
    writeFileSync(path.join(userDir(first), "shader_cache", "a.cache"), "compiled");
    assert.equal(
      readFileSync(path.join(userDir(second), "shader_cache", "a.cache"), "utf8"),
      "compiled",
    );
    const given = new Map(Object.entries(env));
    assert.equal(given.get("__GL_SHADER_DISK_CACHE_PATH"), path.join(store, "driver-16g"));
    assert.equal(
      given.get("__GL_SHADER_DISK_CACHE_SIZE"),
      String(16 * 1024 ** 3),
      "the folder is named after its limit",
    );

    assert.equal(given.get("MESA_SHADER_CACHE_DIR"), path.join(store, "driver-16g"));

    writeFileSync(path.join(userDir(first), "profile.json"), "{}");
    const target = path.join(dir, "target");
    copySave(userDir(first), target);
    assert.equal(readFileSync(path.join(target, "profile.json"), "utf8"), "{}");
    assert.throws(() => readFileSync(path.join(target, "shader_cache", "a.cache")));

    const old = path.join(dir, "old");
    mkdirSync(path.join(userDir(old), "shader_cache"), { recursive: true });
    shareShaders(old, env, store);
    assert.throws(() => readFileSync(path.join(userDir(old), "shader_cache", "a.cache")));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("an exported program is started without a project, not even its folder", async () => {
  const out = mkdtempSync(path.join(os.tmpdir(), "play-runtime-"));
  try {
    const program = path.join(out, "program");
    writeFileSync(program, '#!/bin/sh\necho "$@"\n', { mode: 0o755 });
    assert.equal(
      await played(launch(path.join(out, "a"), { program, headless: true, game: ["--x"] })),
      0,
    );
    const said = readFileSync(path.join(out, "a/play.log"), "utf8");
    assert.match(said, /--headless.* -- --x/);
    assert.doesNotMatch(said, /--path/);
  } finally {
    rmSync(out, { recursive: true, force: true });
  }
});

test("an agent's session plays on the save it was given, not on the folder for developer flags", () => {
  const rule = readFileSync(path.join(root, "sketches/core-loop/src/core/save_folder.gd"), "utf8");
  const real = /^const REAL := "(--[a-z-]+)"$/m.exec(rule)?.[1];
  assert.ok(real, "save_folder.gd names the flag that asks for the save itself");
  assert.ok(agentPlayFlags("/out").includes(real));
  assert.deepEqual(agentPlayFlags("/out", { stage: "7", ground: "heat" }), [
    real,
    "--agent-play=/out",
    "--ground=heat",
    "--begin-stage=7",
    "--table=beyond",
  ]);
});

for (const signal of ["SIGHUP", "SIGTERM", "SIGINT"])
  test(`a game ends with the script that waits for it after ${signal}`, async () => {
    const waits = `import { spawn } from "node:child_process";
      import { played } from ${JSON.stringify(new URL("./play-runtime.mjs", import.meta.url).href)};
      const game = spawn("sleep", ["30"], { detached: true, stdio: ["ignore", "inherit", "ignore"] });
      const over = played(game);
      console.log(game.pid);
      await over;`;
    const script = spawn(process.execPath, ["--input-type=module", "-e", waits], {
      stdio: ["ignore", "pipe", "inherit"],
    });
    const [line] = await once(script.stdout, "data");
    // quirk: the game holds the script's output open, so the output closes only when both are gone.
    const gone = once(script.stdout, "close").then(() => true);
    script.kill(signal);
    const ended = await Promise.race([gone, sleep(5000, false)]);
    if (!ended) process.kill(Number(line));
    assert.ok(ended);
  });
