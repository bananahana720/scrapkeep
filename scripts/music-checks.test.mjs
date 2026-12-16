import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const sketch = fileURLToPath(new URL("../sketches/core-loop/", import.meta.url));
// quirk: system python3 usually lacks NumPy, so the music tools run in the ACE-Step venv as scripts/music/mx does.
const python = [
  path.join(os.homedir(), ".local/share/ACE-Step-1.5/.venv/bin/python"),
  "python3",
].find((py) => spawnSync(py, ["-I", "-c", "import numpy, soundfile"]).status === 0);
const ffmpeg = spawnSync("ffmpeg", ["-version"]).status === 0;
const skip = (!python && "no python with numpy and soundfile") || (!ffmpeg && "ffmpeg not found");

for (const [name, file] of [
  ["loop seam", "design-v3/score/check_mix_test.py"],
  ["tempo grid", "tools/ace/grid_check_test.py"],
  ["key and mode", "tools/ace/key_check_test.py"],
]) {
  test(`music checks: ${name} passes clean takes and fails planted faults`, { skip }, () => {
    const result = spawnSync(python, ["-I", file], { cwd: sketch, encoding: "utf8" });
    assert.equal(result.status, 0, result.stdout + result.stderr);
  });
}
