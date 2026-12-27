import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { looksAfterItself, unimported } from "./import-fresh.mjs";

const SKETCH = "sketches/core-loop";
const copyOf = (rel) =>
  `${path.basename(rel)}-${createHash("md5").update(`res://${rel}`).digest("hex")}.scn`;

function checkout(assets, imported, run) {
  const root = mkdtempSync(path.join(os.tmpdir(), "import-fresh-"));
  const env = { ...process.env };
  for (const key of Object.keys(env)) if (key.startsWith("GIT_")) delete env[key];
  const put = (rel, body = "x") => {
    const file = path.join(root, SKETCH, rel);
    mkdirSync(path.dirname(file), { recursive: true });
    writeFileSync(file, body);
  };
  try {
    for (const rel of assets) put(rel);
    for (const rel of imported) put(`.godot/imported/${copyOf(rel)}`);
    for (const args of [
      ["init", "-q"],
      ["add", "-A", "-f", "--", ".", `:!${SKETCH}/.godot`],
    ]) {
      assert.equal(spawnSync("git", args, { cwd: root, env }).status, 0);
    }
    return run(root, put);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

const start = (root, ...command) =>
  spawnSync(
    process.execPath,
    [path.join(import.meta.dirname, "import-fresh.mjs"), root, "--", ...command],
    { encoding: "utf8" },
  );

test("a job does not start where a model has arrived since the last import", () => {
  checkout(["assets/a.glb", "assets/new.glb"], ["assets/a.glb"], (root) => {
    const ran = start(root, "bash", "handover.sh");
    assert.equal(ran.status, 75, ran.stderr);
    assert.match(ran.stderr, /DID NOT RUN: 1 .*never imported/);
    assert.match(ran.stderr, /assets\/new\.glb/);
  });
});

test("an imported checkout runs, whatever it keeps out of the import", () => {
  const assets = ["assets/a.glb", "docs/shot.png", "assets/raw.png"];
  checkout(assets, ["assets/a.glb"], (root, put) => {
    put("docs/.gdignore", "");
    put("assets/raw.png.import", '[remap]\n\nimporter="keep"\n');
    spawnSync("git", ["add", "-A", "-f", "--", `${SKETCH}/docs`], { cwd: root });
    assert.deepEqual(unimported(root), []);
    assert.equal(start(root, "bash", "handover.sh").status, 0);
  });
});

test("a job that imports for itself, or needs no import, is left alone", () => {
  checkout(["assets/a.glb"], [], (root) => {
    const script = path.join(root, "imports-first.sh");
    writeFileSync(script, "godot --headless --path . --import\ngodot -s tests/a_test.gd\n");
    for (const command of [
      ["bash", script],
      ["node", "scripts/sketch-smoke.mjs", "--test", "a"],
      ["npm", "run", "sketch:load", "--", "--all"],
      ["npm", "run", "sketch:ready"],
      ["node", "scripts/ready.mjs", "--full"],
      ["node", "scripts/import-stamp.mjs", "import"],
    ]) {
      assert.ok(looksAfterItself(command), command.join(" "));
      assert.equal(start(root, ...command).status, 0, command.join(" "));
    }
    assert.equal(start(root, "godot", "--headless", "-s", "tests/a_test.gd").status, 75);
  });
});
