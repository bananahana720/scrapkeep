import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import test from "node:test";

const src = path.resolve(import.meta.dirname, "../sketches/core-loop/src");
const TURNS = /camera\.snap\(|camera\.yaw\s*[-+*]?=(?!=)/;

// How often a file may set the view by itself. The boss files and the last ride place the ball for `_arrive` in
// flow.gd, which sets the view after them; the others start anew (the title, Camp).
const MAY = {
  "core/flow.gd": 5,
  "boss/boss.gd": 1,
  "boss/colossal_boss.gd": 1,
  "presentation/great_boss.gd": 1,
  "world/victory_lap.gd": 1,
  "world/launch.gd": 1,
  "world/camp_hub.gd": 2,
  "game.gd": 3,
};

function sources() {
  const out = {};
  for (const entry of readdirSync(src, { recursive: true })) {
    const file = entry.split(path.sep).join("/");
    if (file.endsWith(".gd") && !file.startsWith("dev/"))
      out[file] = readFileSync(path.join(src, entry), "utf8");
  }
  return out;
}

function faults(files) {
  const found = [];
  for (const [file, text] of Object.entries(files)) {
    const lines = text
      .split("\n")
      .filter((line) => TURNS.test(line.replace(/#.*/, ""))).length;
    if (lines > (MAY[file] ?? 0))
      found.push(`${file}: ${lines} lines set the view, ${MAY[file] ?? 0} may`);
  }
  return found;
}

test("an arrival turns the view only through _arrive in flow.gd", () => {
  assert.deepEqual(
    faults(sources()),
    [],
    "Let _arrive in flow.gd turn the view. This search counts lines per file: one line swapped for another in the same file is only seen by tests/arrival_view_test.gd.",
  );
});

test("a planted line that turns the view is seen", () => {
  const files = sources();
  files["boss/mind.gd"] += "\n\tctx.camera.snap(Vector3.FORWARD)\n";
  files["world/launch.gd"] += "\n\t_camera.yaw = 0.0\n";
  assert.equal(faults(files).length, 2);
});
