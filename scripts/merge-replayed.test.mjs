import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { replayNotice, replayedFiles } from "./merge-replayed.mjs";

test("only the file Git solved from memory is named, not the one solved by hand", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "replayed-"));
  const settings = [
    "user.name=t",
    "user.email=t@t",
    "rerere.enabled=true",
    "rerere.autoupdate=true",
  ]
    .concat("core.hooksPath=/dev/null")
    .flatMap((value) => ["-c", value]);
  const git = (...args) =>
    execFileSync("git", ["-C", dir, ...settings, ...args], { stdio: "pipe" });
  const merge = (branch) => spawnSync("git", ["-C", dir, ...settings, "merge", branch]);
  const write = (file, middle) => writeFileSync(path.join(dir, file), `first\n${middle}\nlast\n`);
  const commit = (message) => {
    git("add", "-A");
    git("commit", "-qm", message);
  };
  try {
    git("init", "-q", "-b", "main");
    write("old.gd", "base");
    write("new.gd", "base");
    commit("base");
    git("switch", "-qc", "side");
    write("old.gd", "side");
    commit("side");
    git("switch", "-q", "main");
    write("old.gd", "main");
    commit("main");
    git("branch", "keep");
    merge("side");
    assert.deepEqual(replayedFiles(dir), []);
    write("old.gd", "both");
    commit("solved by hand");

    git("switch", "-qc", "again", "keep");
    write("new.gd", "again");
    commit("again");
    git("switch", "-qc", "other", "side");
    write("new.gd", "other");
    commit("other");
    git("switch", "-q", "again");
    merge("other");
    assert.deepEqual(replayedFiles(dir), ["old.gd"]);
    assert.match(replayNotice(["old.gd"]), /this file from memory.*\n.*\n {2}old\.gd/);
    assert.equal(replayNotice([]), "");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
