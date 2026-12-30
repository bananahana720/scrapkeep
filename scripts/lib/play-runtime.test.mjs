import assert from "node:assert/strict";
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { copySave, shareShaders, userDir } from "./play-runtime.mjs";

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
