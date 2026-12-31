import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { parseArgs, planJobs, renderReport } from "./pack-pressure.mjs";

const modulePath = fileURLToPath(new URL("./pack-pressure.mjs", import.meta.url));

test("pack-pressure.mjs is safely importable even when process.argv contains unknown flags", () => {
  const res = spawnSync(
    process.execPath,
    [
      "--input-type=module",
      "-e",
      `const m = await import(${JSON.stringify(pathToFileURL(modulePath).href)}); console.log(typeof m.planJobs, typeof m.summarize);`,
      "--",
      "--unknown-caller-flag=1",
    ],
    { encoding: "utf8" },
  );
  assert.equal(res.status, 0, res.stderr + res.stdout);
  assert.equal(res.stdout.trim(), "function function");
  assert.ok(planJobs(["base"], [1], [1]).length > 0);
  assert.throws(() => parseArgs(["--bogus-option"]), /unknown option --bogus-option/);
});

test("renderReport emits a 12-column GFM markdown table with matching header, separator, and data columns", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "pack-pressure-report-"));
  try {
    const rows = [
      {
        id: "base-orbit-s1-seed1",
        variant: "base",
        kind: "orbit",
        stage: 1,
        seed: 1,
        row: { outcome: "died", game_seconds: 80, stages: [{ stage: 1, hull_lost: 100 }] },
      },
      {
        id: "base-skipper-seed1",
        variant: "base",
        kind: "skipper",
        seed: 1,
        row: {
          outcome: "won",
          game_seconds: 120,
          stage_reached: 2,
          stages: [
            { stage: 1, hull_lost: 10 },
            { stage: 2, hull_lost: 20 },
          ],
          panel_kills: [[1, "pack"]],
        },
      },
    ];
    writeFileSync(
      path.join(dir, "runs.ndjson"),
      rows.map((r) => JSON.stringify(r)).join("\n") + "\n",
    );
    const { md } = renderReport([dir]);
    const lines = md.trim().split("\n");
    assert.equal(lines.length, 3);
    const countCols = (line) => line.split("|").slice(1, -1).length;
    assert.equal(countCols(lines[0]), 12);
    assert.equal(countCols(lines[1]), 12);
    assert.equal(countCols(lines[2]), 12);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
