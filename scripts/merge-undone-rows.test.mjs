import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { gitExec, gitRun } from "./lib/git.mjs";
import { renderUndone, undoneRows } from "./merge-undone-rows.mjs";

const FILE = "sketches/core-loop/src/world/park/park_isle.json";

const park = (rings, lamps) =>
  `${JSON.stringify({ ring_rows: [{ id: "ring_line", at: rings }], lamp_rows: lamps }, null, 1)}\n`;

function merged({ trunk, branch, resolved }) {
  const root = mkdtempSync(path.join(os.tmpdir(), "undone-rows-"));
  try {
    const who = ["-c", "user.name=t", "-c", "user.email=t@example.com"];
    const git = (...args) => gitExec([...who, ...args], { cwd: root });
    const commit = (text) => {
      writeFileSync(path.join(root, FILE), text);
      git("add", "-A");
      git("commit", "-qm", "rows");
    };
    git("init", "-q", "-b", "trunk");
    mkdirSync(path.join(root, path.dirname(FILE)), { recursive: true });
    commit(park(1, []));
    git("checkout", "-qb", "branch");
    commit(branch);
    git("checkout", "-q", "trunk");
    commit(trunk);
    git("checkout", "-q", "branch");
    gitRun([...who, "merge", "--no-commit", "trunk"], { cwd: root });
    if (resolved) writeFileSync(path.join(root, FILE), resolved);
    git("add", "-A");
    return undoneRows(root);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

test("a trunk repair dropped for the branch's own row is named", () => {
  const found = merged({ trunk: park(2, []), branch: park(3, []), resolved: park(3, []) });
  assert.deepEqual(found, [
    { file: FILE, row: "ring_rows ring_line", lost: "what the merged-in side did" },
  ]);
  assert.match(renderUndone(found), /a park row .*\n.*park_isle\.json {2}ring_rows ring_line: /);
});

test("a row one side added and the merge left out is named", () => {
  const found = merged({
    trunk: park(1, [{ id: "gate_lamp" }]),
    branch: park(3, []),
    resolved: park(3, []),
  });
  assert.deepEqual(
    found.map(({ row }) => row),
    ["lamp_rows gate_lamp"],
  );
});

test("an honest merge says nothing", () => {
  const lamp = [{ id: "gate_lamp" }];
  assert.deepEqual(merged({ trunk: park(2, []), branch: park(1, lamp) }), []);
  assert.deepEqual(merged({ trunk: park(2, []), branch: park(3, []), resolved: park(4, []) }), []);
  assert.equal(renderUndone([]), "");
});
