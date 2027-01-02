import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "../lib/cli.mjs";
import { ARTIFACT, TRUNK, pickImport, putInPlace } from "./trunk-import.mjs";

const workflow = readFileSync(path.join(REPO_ROOT, ".github/workflows/ci.yml"), "utf8");
const job = (name) =>
  workflow.split(/^(?= {2}[\w-]+:$)/m).find((text) => text.startsWith(`  ${name}:`));

const artifact = (id, created_at, run = {}, more = {}) => ({
  id,
  name: ARTIFACT,
  expired: false,
  created_at,
  workflow_run: { head_branch: TRUNK, repository_id: 1, head_repository_id: 1, ...run },
  ...more,
});

test("the newest import of this repository's trunk is taken, and nobody else's", () => {
  const trunk = [artifact(1, "2027-01-01T00:00:00Z"), artifact(2, "2027-01-02T00:00:00Z")];
  const others = [
    artifact(3, "2027-01-03T00:00:00Z", { head_branch: "claude/a" }),
    artifact(4, "2027-01-03T00:00:00Z", { head_repository_id: 2 }),
    artifact(5, "2027-01-03T00:00:00Z", {}, { expired: true }),
    artifact(6, "2027-01-03T00:00:00Z", {}, { name: "out" }),
    artifact(7, "2027-01-03T00:00:00Z", {}, { workflow_run: null }),
  ];
  assert.equal(pickImport([...trunk, ...others])?.id, 2);
  assert.equal(pickImport(others), null);
});

test("a good file takes the place of .godot, and a bad one leaves it alone", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "trunk-import-"));
  const game = path.join(dir, "game");
  const pack = (name, file) => {
    const from = path.join(dir, name);
    mkdirSync(path.join(from, ".godot"), { recursive: true });
    writeFileSync(path.join(from, ".godot", file), name);
    execFileSync("tar", ["-C", from, "-cf", path.join(from, "import.tar"), ".godot"]);
    execFileSync("zip", ["-q", "-j", `${from}.zip`, path.join(from, "import.tar")]);
    return `${from}.zip`;
  };
  try {
    mkdirSync(path.join(game, ".godot"), { recursive: true });
    writeFileSync(path.join(game, ".godot", "old"), "old");
    assert.throws(() => putInPlace(pack("unstamped", "other"), game), /no stamped import/);
    assert.ok(existsSync(path.join(game, ".godot", "old")));
    putInPlace(pack("good", "scrapkeep-import.json"), game);
    assert.deepEqual(readdirSync(path.join(game, ".godot")), ["scrapkeep-import.json"]);
    assert.deepEqual(readdirSync(game), [".godot"]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("both game jobs ask for the trunk's import before they use one, and a trunk push leaves it", () => {
  for (const name of ["godot-ready", "godot-affected"]) {
    const text = job(name);
    const asks = text.indexOf("node scripts/ci/trunk-import.mjs sketches/core-loop");
    assert.ok(asks > text.indexOf("id: import-cache"), `${name} asks after the cache`);
    assert.ok(asks < text.indexOf("uses: ./.github/actions/setup-godot"), `${name} asks in time`);
    assert.match(text, /^ {4}permissions:\n {6}contents: read\n {6}actions: read$/m, name);
  }
  assert.match(job("godot-affected"), new RegExp(`name: ${ARTIFACT}\\n`));
  assert.ok(job("godot-affected").includes(`github.ref == 'refs/heads/${TRUNK}'`));
});
