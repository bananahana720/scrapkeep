import test from "node:test";
import assert from "node:assert/strict";
import { changedFilesSince, filterFormatTargets, parseFormatArgs } from "./format-changed.mjs";

test("filterFormatTargets keeps only existing JS/MJS/TS files in supported roots", () => {
  const existing = new Set([
    "scripts/ci/check-budget.mjs",
    "scripts/lib/exec.ts",
    "tests/play.test.js",
    "project-guide/handoff/sitting-kit/serve.mjs",
    ".agents/hooks/safety-gate.mjs",
    "README.md",
    "sketches/core-loop/src/game.gd",
    "artifacts/local/tmp.js",
  ]);
  const res = filterFormatTargets(
    [
      "scripts/ci/check-budget.mjs",
      "scripts/ci/check-budget.mjs",
      "scripts/lib/exec.ts",
      "tests/play.test.js",
      "project-guide/handoff/sitting-kit/serve.mjs",
      ".agents/hooks/safety-gate.mjs",
      "README.md",
      "sketches/core-loop/src/game.gd",
      "artifacts/local/tmp.js",
      "scripts/deleted.mjs",
    ],
    (f) => existing.has(f),
  );
  assert.deepEqual(res, [
    ".agents/hooks/safety-gate.mjs",
    "project-guide/handoff/sitting-kit/serve.mjs",
    "scripts/ci/check-budget.mjs",
    "scripts/lib/exec.ts",
    "tests/play.test.js",
  ]);
});

test("changedFilesSince uses --no-renames and surfaces spawn errors", () => {
  let seenArgs = null;
  const files = changedFilesSince("origin/main", {
    spawn: (_cmd, args) => {
      seenArgs = args;
      return { status: 0, stdout: "scripts/a.mjs\nscripts/b.mjs\n" };
    },
  });
  assert.ok(seenArgs.includes("--no-renames"));
  assert.deepEqual(files, ["scripts/a.mjs", "scripts/b.mjs"]);

  assert.throws(
    () =>
      changedFilesSince("origin/main", {
        spawn: () => ({ status: null, error: new Error("ENOENT") }),
      }),
    /ENOENT/,
  );
});

test("parseFormatArgs validates --all, --base and requires input", () => {
  assert.throws(() => parseFormatArgs([]), /pass --all/);
  assert.throws(() => parseFormatArgs(["--base"]), /--base requires/);
  assert.throws(() => parseFormatArgs(["--base", "--write"]), /--base requires/);
  assert.deepEqual(parseFormatArgs(["--base", "origin/main", "--write"]), {
    base: "origin/main",
    all: false,
    write: true,
    files: [],
  });
  assert.deepEqual(parseFormatArgs(["--all"]), {
    base: null,
    all: true,
    write: false,
    files: [],
  });
});
