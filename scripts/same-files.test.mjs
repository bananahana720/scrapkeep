import assert from "node:assert/strict";
import {
  mkdirSync,
  mkdtempSync,
  renameSync,
  rmSync,
  statSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { filesPrint, keepPass, passBefore } from "./lib/same-files.mjs";

test("every way to change what is read gives another print, and reading gives none", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "same-files-"));
  const at = (rel) => path.join(dir, rel);
  try {
    mkdirSync(at("game/.godot"), { recursive: true });
    writeFileSync(at("game/a.gd"), "one\n");
    const seen = new Set([filesPrint([at("game")])]);
    const isNew = (what) => {
      const print = filesPrint([at("game")]);
      assert.ok(!seen.has(print), what);
      seen.add(print);
    };
    assert.ok(seen.has(filesPrint([at("game")])), "nothing done");
    writeFileSync(at("game/.godot/cache"), "x");
    assert.ok(seen.has(filesPrint([at("game")])), "Godot's own folder");

    const { atime, mtime } = statSync(at("game/a.gd"));
    writeFileSync(at("game/a.gd"), "two\n");
    utimesSync(at("game/a.gd"), atime, mtime);
    isNew("same size, old time put back");
    writeFileSync(at("game/b.gd"), "");
    isNew("a new file");
    mkdirSync(at("game/empty"));
    isNew("a new folder");
    renameSync(at("game/b.gd"), at("game/c.gd"));
    isNew("another name");
    rmSync(at("game/c.gd"));
    isNew("a file gone");
    assert.notEqual(filesPrint([at("game")], ["list"]), filesPrint([at("game")], ["other"]));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a kept pass counts only for its own print, and a damaged one for none", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "same-files-"));
  const file = path.join(dir, "kept", "pass.json");
  try {
    assert.equal(passBefore(file, "p"), null);
    keepPass(file, "p", ["all fine"], 5);
    assert.deepEqual(passBefore(file, "p"), { print: "p", at: 5, lines: ["all fine"] });
    assert.equal(passBefore(file, "q"), null);
    writeFileSync(file, '{"print": "p"');
    assert.equal(passBefore(file, "p"), null);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
