import assert from "node:assert/strict";
import { existsSync, mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { bakeKey, clearStaleBakes, keepBakes } from "./bake-stamp.mjs";

test("baked shaders are dropped only when a shader changed or no export finished", () => {
  const project = mkdtempSync(path.join(os.tmpdir(), "bake-stamp-"));
  try {
    const at = (rel) => path.join(project, rel);
    const folders = [".godot/exported", ".godot/shader_cache", ".godot/imported"];
    const fill = () => folders.forEach((dir) => mkdirSync(at(dir), { recursive: true }));
    const left = () => folders.map((dir) => existsSync(at(dir)));
    const inputs = { presetText: "preset", godot: "godot:1" };
    const run = () => {
      const key = bakeKey(project, inputs);
      return [key, clearStaleBakes(project, key)];
    };
    mkdirSync(at("shaders/sub"), { recursive: true });
    writeFileSync(at("shaders/sub/a.gdshaderinc"), "one");
    fill();

    keepBakes(project, run()[0], inputs);
    fill();
    assert.equal(run()[1], "kept");
    assert.deepEqual(left(), [true, true, true]);

    keepBakes(project, run()[0], inputs);
    fill();
    writeFileSync(at("shaders/sub/a.gdshaderinc"), "two");
    run();
    assert.deepEqual(left(), [false, true, true]);

    // quirk: that export broke off: no keepBakes
    fill();
    run();
    assert.deepEqual(left(), [false, false, true]);

    const [key] = run();
    writeFileSync(at("shaders/sub/a.gdshaderinc"), "during");
    keepBakes(project, key, inputs);
    writeFileSync(at("shaders/sub/a.gdshaderinc"), "two");
    assert.equal(run()[1], "no finished export before");

    rmSync(at(".godot"), { recursive: true });
    mkdirSync(at("elsewhere"));
    symlinkSync(at("elsewhere"), at(".godot"), "junction");
    fill();
    assert.throws(run, /\.godot is a link/);
    assert.deepEqual(left(), [true, true, true]);
  } finally {
    rmSync(project, { recursive: true, force: true });
  }
});
