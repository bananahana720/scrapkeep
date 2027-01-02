import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  importedCopies,
  missingFromPack,
  packNames,
  probeDifferences,
} from "./export-pack-check.mjs";

function packOf(names, { before = 0 } = {}) {
  const head = Buffer.alloc(112);
  head.write("GDPC", 0, "latin1");
  head.writeUInt32LE(4, 4);
  head.writeBigUInt64LE(112n, 32);
  const count = Buffer.alloc(4);
  count.writeUInt32LE(names.length);
  const rows = names.map((name) => {
    const padded = Buffer.alloc(Math.ceil((name.length + 1) / 4) * 4);
    padded.write(name);
    const length = Buffer.alloc(4);
    length.writeUInt32LE(padded.length);
    return Buffer.concat([length, padded, Buffer.alloc(36)]);
  });
  const pack = Buffer.concat([head, count, ...rows]);
  if (!before) return pack;
  const tail = Buffer.alloc(12);
  tail.writeBigUInt64LE(BigInt(pack.length));
  tail.write("GDPC", 8, "latin1");
  return Buffer.concat([Buffer.alloc(before, 1), pack, tail]);
}

test("packNames reads a bare pack and one inside a program, and refuses anything else", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "export-pack-check-"));
  try {
    const file = path.join(dir, "game");
    const names = ["src/game.gdc", "assets/far/a.glb.import"];
    for (const options of [{}, { before: 4096 }]) {
      writeFileSync(file, packOf(names, options));
      assert.deepEqual([...packNames(file)], names);
    }
    writeFileSync(file, Buffer.alloc(200, 1));
    assert.throws(() => packNames(file), /holds no Godot pack/);
    writeFileSync(file, packOf(names).subarray(0, 140));
    assert.throws(() => packNames(file), /cut short/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const IMPORT =
  'dest_files=["res://.godot/imported/a.s3tc.ctex", "res://.godot/imported/a.etc2.ctex"]';
const files = [
  "src/game.gd",
  "src/game.gd.uid",
  "main.tscn",
  "assets/a.png",
  "assets/a.png.import",
  "assets/park/graph.bin",
  "tests/game_test.gd",
  "assets/a.LICENSE.txt",
];
const whole = [
  "src/game.gdc",
  "main.tscn.remap",
  "assets/a.png.import",
  ".godot/imported/a.s3tc.ctex",
  "assets/park/graph.bin",
];
const missing = (names) =>
  missingFromPack({ files, names: new Set(names), readImport: () => IMPORT });

test("a whole pack lacks nothing, and each file taken out of it is named", () => {
  assert.deepEqual(importedCopies(IMPORT), [
    ".godot/imported/a.s3tc.ctex",
    ".godot/imported/a.etc2.ctex",
  ]);
  assert.deepEqual(missing(whole), []);
  const without = (name) => missing(whole.filter((held) => held !== name));
  assert.deepEqual(without("src/game.gdc"), ["src/game.gd"]);
  assert.deepEqual(without("main.tscn.remap"), ["main.tscn"]);
  assert.deepEqual(without("assets/park/graph.bin"), ["assets/park/graph.bin"]);
  assert.deepEqual(without(".godot/imported/a.s3tc.ctex"), ["assets/a.png (its imported copy)"]);
});

test("a probe line that only the source prints is a difference, and a silent probe is no pass", () => {
  assert.deepEqual(probeDifferences("PROBE a 1\nother", "noise\nPROBE a 1"), []);
  assert.equal(probeDifferences("PROBE a 1", "PROBE a 2").length, 1);
  assert.equal(probeDifferences("", "").length, 1);
});
