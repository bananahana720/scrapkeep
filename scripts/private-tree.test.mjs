import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { gitExec } from "./lib/git.mjs";
import { homesInTree } from "./lib/private-words.mjs";

const ROOT = fileURLToPath(new URL("..", import.meta.url));

test("no public file names a folder of somebody's home machine", () => {
  assert.deepEqual(
    homesInTree(ROOT),
    [],
    "write a path from the repository, ~ or local/ in its place",
  );
});

test("a home folder is found in any text file, in each way of writing it, and a made-up one is not", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-homes-"));
  const home = (user, sign = "/") => ["", "home", user, "Projects"].join(sign);
  try {
    gitExec(["init", "-q"], { cwd: root });
    writeFileSync(path.join(root, "a.json"), `{\n "source": "${home("zorble")}/take.wav"\n}\n`);
    writeFileSync(path.join(root, "b.sh"), `score="/tmp/${home("zorble", "-")}-scrapkeep/score"\n`);
    writeFileSync(path.join(root, "c.md"), `${home("someone")}\n~/Projects\nlocal/take.wav\n`);
    writeFileSync(path.join(root, "d.mjs"), `/${home("zorble", "\\/")}/.test(name);\n`);
    gitExec(["add", "."], { cwd: root });
    assert.deepEqual(homesInTree(root), ["a.json:2", "b.sh:1", "d.mjs:1"]);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
