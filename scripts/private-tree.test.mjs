import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { gitExec, gitRun } from "./lib/git.mjs";
import { homesInTree } from "./lib/private-words.mjs";

const ROOT = fileURLToPath(new URL("..", import.meta.url));

test("no public file names a folder of somebody's home machine", () => {
  assert.deepEqual(
    homesInTree(ROOT),
    [],
    "write a path from the repository, ~ or local/ in its place",
  );
});

test("no public file holds the id of a job or a workspace of an account", () => {
  const ran = gitRun(
    [
      "grep",
      "-I",
      "-l",
      "-i",
      "-E",
      "(task|workspace|account)[ _/]?id[^a-z0-9]{1,6}[0-9a-f]{8}-[0-9a-f]{4}-",
    ],
    { cwd: ROOT },
  );
  assert.ok(!ran.error && ran.status <= 1, ran.stderr);
  const own = "scripts/fold-registry.test.mjs"; // quirk: it holds a made-up one.
  assert.deepEqual(
    ran.stdout.split("\n").filter((file) => file && file !== own),
    [],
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
    writeFileSync(
      path.join(root, "e.txt"),
      `C:${home("zorble", "\\")}\n${home("zorble", "%2f")}\n`,
    );
    gitExec(["add", "."], { cwd: root });
    assert.deepEqual(homesInTree(root), ["a.json:2", "b.sh:1", "d.mjs:1", "e.txt:1", "e.txt:2"]);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
