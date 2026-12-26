import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import {
  mkdirSync,
  mkdtempSync,
  renameSync,
  rmSync,
  statSync,
  symlinkSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { filesPrint, keepPass, passBefore } from "./lib/same-files.mjs";
import { lintPrint } from "./sketch-lint.mjs";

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

test("a commit that parts the Hanging Isle's rock from its test undoes a kept pass, a commit of both does not", () => {
  const repo = mkdtempSync(path.join(os.tmpdir(), "same-files-"));
  const git = (...args) =>
    execFileSync("git", ["-C", repo, "-c", "user.name=t", "-c", "user.email=t@t", ...args]);
  const rock = "sketches/core-loop/assets/models/park/landmark_sky_island.glb";
  const check = "sketches/core-loop/tests/isle_tip_solid_test.gd";
  const put = (text) => {
    for (const file of [rock, check, "scripts/rule.mjs"]) {
      mkdirSync(path.dirname(path.join(repo, file)), { recursive: true });
      writeFileSync(path.join(repo, file), text);
    }
    git("add", "-A");
  };
  const print = () => lintPrint("core-loop", { repo });
  try {
    git("init", "-q");
    put("one");
    git("commit", "-qm", "start");
    put("two");
    const both = print();
    git("commit", "-qm", "both");
    assert.equal(print(), both);
    put("three");
    const staged = print();
    git("commit", "-qm", "rock", "--", rock);
    assert.notEqual(print(), staged);
    const gone = path.join(repo, "scripts/gone.mjs");
    symlinkSync("nowhere", gone);
    assert.equal(print(), null, "a file that cannot be read");
    rmSync(gone);
    assert.ok(print());
    rmSync(path.join(repo, ".git"), { recursive: true });
    assert.equal(print(), null, "no list from git");
  } finally {
    rmSync(repo, { recursive: true, force: true });
  }
});
