import assert from "node:assert/strict";
import {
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
import test from "node:test";
import { bakeKey, clearStaleBakes, keepBakes } from "./bake-stamp.mjs";

const CACHE = ".godot/exported/123/file_cache";
const BAKED = [".godot/exported/123/baked.res", ".godot/shader_cache/baked.cache"];
const FILES = {
  "project.godot": "",
  "shaders/plain.gdshader": "one",
  "shaders/plain.gdshader.uid": "uid://plain\n",
  "shaders/far.gdshader": '#include "res://shaders/sub/mid.gdshaderinc"',
  "shaders/sub/mid.gdshaderinc": '#include "../deep.gdshaderinc"',
  "shaders/deep.gdshaderinc": "one",
  "path.tres": '[ext_resource path="res://shaders/plain.gdshader"]',
  "uid.tscn": '[ext_resource uid="uid://plain"]',
  "far.tres": '[ext_resource path="res://shaders/far.gdshader"]',
  "inner.tres": 'code = "#include \\"res://shaders/deep.gdshaderinc\\""',
  "other.tres": '[ext_resource path="res://shaders/other.gdshader"]',
};
const LISTED = [
  "path.tres",
  "uid.tscn",
  "far.tres",
  "inner.tres",
  "other.tres",
  "a.res",
  "b.scn",
  "c.material",
];

function withProject(check) {
  const project = mkdtempSync(path.join(os.tmpdir(), "bake-stamp-"));
  try {
    const at = (rel) => path.join(project, rel);
    const put = (rel, text) => {
      mkdirSync(path.dirname(at(rel)), { recursive: true });
      writeFileSync(at(rel), text);
    };
    const inputs = { presetText: "preset", godot: "godot:1" };
    const clear = () => {
      const key = bakeKey(project, inputs);
      return [key, clearStaleBakes(project, key)];
    };
    const bake = () => {
      put(CACHE, LISTED.map((rel) => `res://${rel}::md5::1::saved\n`).join(""));
      BAKED.forEach((rel) => put(rel, "baked"));
    };
    const finish = () => {
      const [key] = clear();
      bake();
      keepBakes(project, key, inputs);
    };
    const baked = () => BAKED.map((rel) => existsSync(at(rel)));
    const listed = () => readFileSync(at(CACHE), "utf8").match(/(?<=^res:\/\/)[^:]+/gm);
    Object.entries(FILES).forEach(([rel, text]) => put(rel, text));
    finish();
    check({ project, at, put, inputs, clear, bake, finish, baked, listed });
  } finally {
    rmSync(project, { recursive: true, force: true });
  }
}

test("a changed shader takes only the lines of its users and of binary files", () =>
  withProject(({ put, clear, finish, baked, listed }) => {
    assert.equal(clear()[1], "kept");
    assert.deepEqual(listed(), LISTED);

    finish();
    put("shaders/plain.gdshader", "two");
    clear();
    assert.deepEqual(listed(), ["far.tres", "inner.tres", "other.tres"]);
    assert.deepEqual(baked(), [true, true]);

    finish();
    put("shaders/deep.gdshaderinc", "two");
    clear();
    assert.deepEqual(listed(), ["path.tres", "uid.tscn", "other.tres"]);
    assert.deepEqual(baked(), [true, true]);
  }));

test("a made material that uses a changed shader loses its line, another keeps it", () =>
  withProject(({ project, put, inputs, listed }) => {
    const made = new Map([
      ["made/uses.tres", FILES["path.tres"]],
      ["made/other.tres", FILES["other.tres"]],
    ]);
    put(CACHE, [...made.keys()].map((rel) => `res://${rel}::md5::1::saved\n`).join(""));
    put("shaders/plain.gdshader", "two");
    clearStaleBakes(project, bakeKey(project, inputs), made);
    assert.deepEqual(listed(), ["made/other.tres"]);
  }));

test("a changed setting drops the export, a missing or old stamp the shader cache too", () =>
  withProject(({ put, inputs, clear, bake, finish, baked }) => {
    const changes = [
      () => put("project.godot", "two"),
      () => (inputs.presetText = "two"),
      () => (inputs.godot = "godot:2"),
    ];
    for (const change of changes) {
      change();
      clear();
      assert.deepEqual(baked(), [false, true]);
      finish();
    }

    // quirk: that export broke off: no keepBakes
    clear();
    bake();
    clear();
    assert.deepEqual(baked(), [false, false]);

    bake();
    put(".godot/scrapkeep-bake", "0a".repeat(32));
    clear();
    assert.deepEqual(baked(), [false, false]);
  }));

test("a shader changed and put back during the export leaves no stamp", () =>
  withProject(({ project, put, inputs, clear }) => {
    const [key] = clear();
    put("shaders/plain.gdshader", "during");
    keepBakes(project, key, inputs);
    put("shaders/plain.gdshader", "one");
    assert.equal(clear()[1], "no finished export before");
  }));

test("a linked .godot is refused and left whole", () =>
  withProject(({ at, clear, bake, baked, listed }) => {
    rmSync(at(".godot"), { recursive: true });
    mkdirSync(at("elsewhere"));
    symlinkSync(at("elsewhere"), at(".godot"), "junction");
    bake();
    writeFileSync(at(".godot/scrapkeep-bake"), "stamp");
    assert.throws(clear, /\.godot is a link/);
    assert.ok(existsSync(at(".godot/scrapkeep-bake")));
    assert.deepEqual(baked(), [true, true]);
    assert.deepEqual(listed(), LISTED);
  }));
