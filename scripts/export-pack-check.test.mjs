import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  emptySigns,
  librariesMissing,
  macPack,
  missingFromPack,
  openPack,
  probeDifferences,
  wordBreaksMissing,
} from "./export-pack-check.mjs";

function packOf(files, { before = 0 } = {}) {
  const head = Buffer.alloc(112);
  head.write("GDPC", 0, "latin1");
  head.writeUInt32LE(4, 4);
  const texts = Object.values(files).map((text) => Buffer.from(text));
  const body = Buffer.concat(texts);
  head.writeBigUInt64LE(112n, 24);
  head.writeBigUInt64LE(BigInt(112 + body.length), 32);
  const count = Buffer.alloc(4);
  count.writeUInt32LE(texts.length);
  let at = 0;
  const rows = Object.keys(files).map((name, i) => {
    const length = Math.ceil((name.length + 1) / 4) * 4;
    const row = Buffer.alloc(4 + length + 36);
    row.writeUInt32LE(length);
    row.write(name, 4);
    row.writeBigUInt64LE(BigInt(at), 4 + length);
    row.writeBigUInt64LE(BigInt(texts[i].length), 12 + length);
    at += texts[i].length;
    return row;
  });
  const pack = Buffer.concat([head, body, count, ...rows]);
  if (!before) return pack;
  const tail = Buffer.alloc(12);
  tail.writeBigUInt64LE(BigInt(pack.length));
  tail.write("GDPC", 8, "latin1");
  return Buffer.concat([Buffer.alloc(before, 1), pack, tail]);
}

test("openPack reads a bare pack and one inside a program, and refuses anything else", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "export-pack-check-"));
  try {
    const file = path.join(dir, "game");
    const files = { "src/game.gdc": "code", "assets/far/a.glb.import": "where it stands" };
    for (const options of [{}, { before: 4096 }]) {
      writeFileSync(file, packOf(files, options));
      const pack = openPack(file);
      assert.deepEqual([...pack.names], Object.keys(files));
      assert.equal(pack.text("assets/far/a.glb.import"), "where it stands");
      pack.close();
    }
    writeFileSync(file, Buffer.alloc(200, 1));
    assert.throws(() => openPack(file), /holds no Godot pack/);
    writeFileSync(file, packOf(files).subarray(0, 140));
    assert.throws(() => openPack(file), /cut short/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const asPack = (files) => ({ names: new Set(Object.keys(files)), text: (name) => files[name] });
const without = (files, name) =>
  Object.fromEntries(Object.entries(files).filter(([n]) => n !== name));
const SHIPPED = {
  "src/game.gdc": "",
  "main.tscn.remap": '[remap]\npath="res://.godot/exported/main.scn"',
  ".godot/exported/main.scn": "",
  "assets/a.png.import":
    '[remap]\npath.s3tc="res://.godot/imported/a.s3tc.ctex"\npath.etc2="res://.godot/imported/a.etc2.ctex"',
  ".godot/imported/a.s3tc.ctex": "",
  "assets/park/graph.bin": "",
  "addons/ground/ground.gdextension":
    '[libraries]\nlinux.release.x86_64 = "res://addons/ground/bin/libground.so"',
};

test("a whole pack lacks nothing, and each file taken out of it is named", () => {
  const files = [
    "src/game.gd",
    "src/game.gd.uid",
    "main.tscn",
    "assets/a.png",
    "assets/a.png.import",
    "assets/park/graph.bin",
    "addons/ground/ground.gdextension",
    "addons/ground/bin/libground.so",
    "tests/game_test.gd",
    "assets/a.LICENSE.txt",
  ];
  const found = (pack) => [
    ...missingFromPack({ files, names: asPack(pack).names }),
    ...emptySigns(asPack(pack)),
  ];
  assert.deepEqual(found(SHIPPED), []);
  for (const [name, named] of Object.entries({
    "src/game.gdc": "src/game.gd",
    "main.tscn.remap": "main.tscn",
    ".godot/exported/main.scn": "main.tscn.remap",
    "assets/a.png.import": "assets/a.png",
    ".godot/imported/a.s3tc.ctex": "assets/a.png.import",
    "assets/park/graph.bin": "assets/park/graph.bin",
    "addons/ground/ground.gdextension": "addons/ground/ground.gdextension",
  }))
    assert.deepEqual(found(without(SHIPPED, name)), [named]);
});

test("a library must stand beside the program", () => {
  const linux = (...beside) => ({ system: "linux", beside });
  assert.deepEqual(librariesMissing(asPack(SHIPPED), linux("game", "libground.so")), []);
  assert.deepEqual(librariesMissing(asPack(SHIPPED), linux("game")), [
    "addons/ground/ground.gdextension",
  ]);
});

test("a Mac app needs the libraries for a Mac, and its pack is found in Resources", () => {
  const text =
    '[libraries]\nlinux.release.x86_64 = "res://bin/libground.so"\nmacos.release = "res://bin/libground.framework"';
  const pack = asPack({ "ground.gdextension": text });
  const mac = (...beside) => librariesMissing(pack, { system: "macos", beside });
  assert.deepEqual(mac("libground.framework"), []);
  assert.deepEqual(mac("libground.so"), ["ground.gdextension"]);
  const app = mkdtempSync(path.join(os.tmpdir(), "mac-pack-"));
  try {
    for (const folder of ["MacOS", "Resources"]) mkdirSync(path.join(app, folder));
    writeFileSync(path.join(app, "Resources/Game.pck"), "");
    assert.equal(macPack(path.join(app, "MacOS/Game")), path.join(app, "Resources/Game.pck"));
  } finally {
    rmSync(app, { recursive: true, force: true });
  }
});

test("a probe line that only the source prints is a difference, and a silent probe is no pass", () => {
  assert.deepEqual(probeDifferences("PROBE a 1\nother", "noise\nPROBE a 1"), []);
  assert.equal(probeDifferences("PROBE a 1", "PROBE a 2").length, 2);
  assert.equal(probeDifferences("PROBE a 1", "PROBE a 1\nPROBE b").length, 1);
  assert.equal(probeDifferences("", "").length, 1);
});

test("a pack without the word-break data is told", () => {
  assert.deepEqual(wordBreaksMissing(new Set(["project.binary"])), ["icudt_godot.dat"]);
  assert.deepEqual(wordBreaksMissing(new Set(["icudt_godot.dat"])), []);
  const project = path.join(import.meta.dirname, "../sketches/core-loop/project.godot");
  assert.match(readFileSync(project, "utf8"), /^locale\/include_text_server_data=true$/m);
});
