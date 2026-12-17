import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { DURATION_HINTS_MS, FFMPEG_TESTS } from "./ci/node-tests.mjs";

const root = fileURLToPath(new URL("../", import.meta.url));
const MUSIC = "scripts/music-checks.test.mjs";
const NO_PYTHON = "no python with numpy and soundfile";
const NO_FFMPEG = "ffmpeg not found";

// quirk: an empty HOME hides the ACE-Step venv; a stand-in python3 that exits 0 "imports" numpy and passes each check.
function musicChecksWithOnly(tools, { alongsideAFailure = false, withoutScipy = false } = {}) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "music-deps-"));
  try {
    for (const tool of tools) {
      const refuses =
        withoutScipy && tool === "python3" ? 'case "$*" in *scipy*) exit 1;; esac\n' : "";
      writeFileSync(path.join(dir, tool), `#!/bin/sh\n${refuses}exit 0\n`);
      chmodSync(path.join(dir, tool), 0o755);
    }
    const failing = path.join(dir, "failing.test.mjs");
    writeFileSync(
      failing,
      'import test from "node:test";\ntest("a failing test", () => { throw new Error("planted"); });\n',
    );
    const files = alongsideAFailure ? [MUSIC, failing] : [MUSIC];
    return spawnSync(process.execPath, ["--test", "--test-reporter=tap", ...files], {
      cwd: root,
      encoding: "utf8",
      env: { PATH: dir, HOME: dir },
    });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function verdicts(tap) {
  const out = {};
  for (const m of tap.matchAll(/^\s*ok \d+ - music checks: (.+?) passes.*?(?: # (SKIP.*))?$/gm))
    out[m[1]] = m[2] ?? "ok";
  return out;
}

test("music checks: with no python and no ffmpeg each check skips and names every missing tool it needs", () => {
  const run = musicChecksWithOnly([]);
  assert.equal(run.status, 0, run.stdout + run.stderr);
  assert.deepEqual(verdicts(run.stdout), {
    "loop seam": `SKIP ${NO_PYTHON}; ${NO_FFMPEG}`,
    "tempo grid": `SKIP ${NO_PYTHON}`,
    "pack tempo grid": `SKIP ${NO_PYTHON}`,
    "re-cut real bars": `SKIP ${NO_PYTHON}; ${NO_FFMPEG}`,
    "layer cuts": `SKIP ${NO_PYTHON}`,
    "key and mode": `SKIP ${NO_PYTHON}; ${NO_FFMPEG}`,
    "whole-take repack": `SKIP ${NO_PYTHON}`,
    "story stings": `SKIP ${NO_PYTHON}`,
    "maker mark": `SKIP ${NO_PYTHON}; ${NO_FFMPEG}`,
  });
});

test("music checks: with python and no ffmpeg the tempo check still runs", () => {
  const run = musicChecksWithOnly(["python3"]);
  assert.equal(run.status, 0, run.stdout + run.stderr);
  assert.deepEqual(verdicts(run.stdout), {
    "loop seam": `SKIP ${NO_FFMPEG}`,
    "tempo grid": "ok",
    "pack tempo grid": "ok",
    "re-cut real bars": `SKIP ${NO_FFMPEG}`,
    "layer cuts": "ok",
    "key and mode": `SKIP ${NO_FFMPEG}`,
    "whole-take repack": "ok",
    "story stings": "ok",
    "maker mark": `SKIP ${NO_FFMPEG}`,
  });
});

test("music checks: with python but no scipy only the three checks that need it skip, and say why", () => {
  const run = musicChecksWithOnly(["python3", "ffmpeg"], { withoutScipy: true });
  assert.equal(run.status, 0, run.stdout + run.stderr);
  assert.deepEqual(verdicts(run.stdout), {
    "loop seam": "ok",
    "tempo grid": "ok",
    "pack tempo grid": "ok",
    "re-cut real bars": "ok",
    "layer cuts": "SKIP no scipy in that python",
    "key and mode": "ok",
    "whole-take repack": "ok",
    "story stings": "SKIP no scipy in that python",
    "maker mark": "SKIP no scipy in that python",
  });
});

test("sketch-fast prints each skipped node test with its reason, also when another node test fails", async () => {
  const { reportNodeStage } = await import("./sketch-fast.mjs");
  const printed = (node) => {
    const lines = [];
    const stage = (name, ok) => (lines.push(`${ok ? "PASS" : "FAIL"} ${name}`), ok);
    return {
      ok: reportNodeStage(node, [MUSIC], { stage, log: (line) => lines.push(line) }),
      lines,
    };
  };
  const skips = [
    "  notes for node tests: 9 skipped",
    `    SKIP music checks: loop seam passes clean takes and fails planted faults (${NO_PYTHON})`,
    `    SKIP music checks: tempo grid passes clean takes and fails planted faults (${NO_PYTHON})`,
    `    SKIP music checks: pack tempo grid passes clean takes and fails planted faults (${NO_PYTHON})`,
    `    SKIP music checks: re-cut real bars passes clean takes and fails planted faults (${NO_PYTHON})`,
    `    SKIP music checks: layer cuts passes clean takes and fails planted faults (${NO_PYTHON})`,
    `    SKIP music checks: key and mode passes clean takes and fails planted faults (${NO_PYTHON})`,
    `    SKIP music checks: whole-take repack passes clean takes and fails planted faults (${NO_PYTHON})`,
    `    SKIP music checks: story stings passes clean takes and fails planted faults (${NO_PYTHON})`,
    `    SKIP music checks: maker mark passes clean takes and fails planted faults (${NO_PYTHON})`,
  ];
  assert.deepEqual(printed(musicChecksWithOnly(["ffmpeg"])), {
    ok: true,
    lines: ["PASS node tests", ...skips],
  });
  const failed = printed(musicChecksWithOnly(["ffmpeg"], { alongsideAFailure: true }));
  assert.equal(failed.ok, false);
  assert.equal(failed.lines[0], "FAIL node tests");
  for (const line of skips) assert.ok(failed.lines.includes(line), `missing: ${line}`);
  assert.deepEqual(printed(musicChecksWithOnly(["python3", "ffmpeg"])), {
    ok: true,
    lines: ["PASS node tests"],
  });
});

test("CI runs the music checks on the ffmpeg shard, which installs their Python packages", () => {
  assert.ok(FFMPEG_TESTS.includes(MUSIC), `${MUSIC} must pin to the ffmpeg shard`);
  assert.ok(DURATION_HINTS_MS[MUSIC] > 0, `${MUSIC} needs a duration hint`);
  const ci = readFileSync(path.join(root, ".github/workflows/ci.yml"), "utf8");
  const step = ci.slice(
    ci.indexOf("- name: Ensure ffprobe/ffmpeg"),
    ci.indexOf("- name: Run Node test shard"),
  );
  assert.match(step, /if: matrix\.shard == 1/);
  assert.match(step, /python3-numpy python3-soundfile/);
  // quirk: sudo resets the environment, so each apt-get carries DEBIAN_FRONTEND on its own command line.
  for (const call of step.match(/sudo [^\n]*apt-get[^\n]*/g))
    assert.match(call, /sudo DEBIAN_FRONTEND=noninteractive apt-get/, call);
});
