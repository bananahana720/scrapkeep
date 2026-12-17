import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { DURATION_HINTS_MS, FFMPEG_TESTS } from "./ci/node-tests.mjs";

const root = fileURLToPath(new URL("../", import.meta.url));
const MUSIC = "scripts/music-checks.test.mjs";
const NO_PYTHON = "no python with numpy and soundfile";
const NO_FFMPEG = "ffmpeg not found";

// TAP from music-checks.test.mjs run with HOME empty (no ACE-Step venv) and PATH holding only stand-ins for `tools`,
// each a script that exits 0: python3 then imports numpy and soundfile and passes every music test it runs.
function musicChecks(tools) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "music-deps-"));
  try {
    for (const tool of tools) {
      writeFileSync(path.join(dir, tool), "#!/bin/sh\nexit 0\n");
      chmodSync(path.join(dir, tool), 0o755);
    }
    return spawnSync(
      process.execPath,
      ["--test", "--test-reporter=tap", MUSIC],
      {
        cwd: root,
        encoding: "utf8",
        env: { PATH: dir, HOME: dir },
      },
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

// name -> "ok" or "SKIP <reason>" for each music check in the TAP.
function verdicts(tap) {
  const out = {};
  for (const m of tap.matchAll(
    /^\s*ok \d+ - music checks: (.+?) passes.*?(?: # (SKIP.*))?$/gm,
  ))
    out[m[1]] = m[2] ?? "ok";
  return out;
}

test("music checks: with no python and no ffmpeg each check skips and names every missing tool it needs", () => {
  const run = musicChecks([]);
  assert.equal(run.status, 0, run.stdout + run.stderr);
  assert.deepEqual(verdicts(run.stdout), {
    "loop seam": `SKIP ${NO_PYTHON}; ${NO_FFMPEG}`,
    "tempo grid": `SKIP ${NO_PYTHON}`,
    "key and mode": `SKIP ${NO_PYTHON}; ${NO_FFMPEG}`,
  });
});

test("music checks: with python and no ffmpeg the tempo check still runs", () => {
  const run = musicChecks(["python3"]);
  assert.equal(run.status, 0, run.stdout + run.stderr);
  assert.deepEqual(verdicts(run.stdout), {
    "loop seam": `SKIP ${NO_FFMPEG}`,
    "tempo grid": "ok",
    "key and mode": `SKIP ${NO_FFMPEG}`,
  });
});

test("sketch-fast prints each skipped node test with its reason", async () => {
  const { nodeSkipLines } = await import("./sketch-fast.mjs");
  assert.deepEqual(nodeSkipLines(musicChecks(["ffmpeg"]).stdout), [
    "  notes for node tests: 3 skipped",
    `    SKIP music checks: loop seam passes clean takes and fails planted faults (${NO_PYTHON})`,
    `    SKIP music checks: tempo grid passes clean takes and fails planted faults (${NO_PYTHON})`,
    `    SKIP music checks: key and mode passes clean takes and fails planted faults (${NO_PYTHON})`,
  ]);
  assert.deepEqual(
    nodeSkipLines(musicChecks(["python3", "ffmpeg"]).stdout),
    [],
  );
});

test("CI runs the music checks on the ffmpeg shard, which installs their Python packages", () => {
  assert.ok(
    FFMPEG_TESTS.includes(MUSIC),
    `${MUSIC} must pin to the ffmpeg shard`,
  );
  assert.ok(DURATION_HINTS_MS[MUSIC] > 0, `${MUSIC} needs a duration hint`);
  const ci = readFileSync(path.join(root, ".github/workflows/ci.yml"), "utf8");
  const step = ci.slice(
    ci.indexOf("- name: Ensure ffprobe/ffmpeg"),
    ci.indexOf("- name: Run Node test shard"),
  );
  assert.match(step, /if: matrix\.shard == 1/);
  assert.match(step, /python3-numpy python3-soundfile/);
});
