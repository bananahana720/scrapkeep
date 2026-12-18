import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import os from "node:os";
import path from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";

const sketch = fileURLToPath(new URL("../sketches/core-loop/", import.meta.url));
// quirk: system python3 usually lacks NumPy, so the music tools run in the ACE-Step venv as scripts/music/mx does.
const python = [
  path.join(os.homedir(), ".local/share/ACE-Step-1.5/.venv/bin/python"),
  "python3",
].find((py) => spawnSync(py, ["-I", "-c", "import numpy, soundfile"]).status === 0);
const missing = {
  python: !python && "no python with numpy and soundfile",
  scipy:
    python &&
    spawnSync(python, ["-I", "-c", "import scipy"]).status !== 0 &&
    "no scipy in that python",
  ffmpeg: spawnSync("ffmpeg", ["-version"]).status !== 0 && "ffmpeg not found",
};

function run(file) {
  return new Promise((resolve) => {
    // quirk: side by side, each NumPy process starts a BLAS thread per core: 13 s on 32 threads, 3.4 s with one.
    const child = spawn(python, ["-I", file], {
      cwd: sketch,
      env: {
        ...process.env,
        OMP_NUM_THREADS: "1",
        OPENBLAS_NUM_THREADS: "1",
        MKL_NUM_THREADS: "1",
      },
    });
    let said = "";
    child.stdout.on("data", (chunk) => (said += chunk));
    child.stderr.on("data", (chunk) => (said += chunk));
    child.on("close", (status) => resolve({ status, said }));
  });
}

describe("music checks", { concurrency: true }, () => {
  for (const [name, file, needs] of [
    ["loop seam", "design-v3/score/check_mix_test.py", ["python", "ffmpeg"]],
    ["tempo grid", "tools/ace/grid_check_test.py", ["python"]],
    ["pack tempo grid", "tools/ace/pack_grid_test.py", ["python"]],
    ["re-cut real bars", "tools/ace/recut_real_bars_test.py", ["python", "ffmpeg"]],
    ["layer cuts", "tools/ace/cut_layers_test.py", ["python", "scipy"]],
    ["key and mode", "tools/ace/key_check_test.py", ["python", "ffmpeg"]],
    ["whole-take repack", "tools/ace/package_phase_tracks_test.py", ["python"]],
    ["story stings", "tools/ace/spillway_stingers_test.py", ["python", "scipy"]],
    ["maker mark", "tools/ace/package_mark_test.py", ["python", "ffmpeg", "scipy"]],
  ]) {
    const skip =
      needs
        .map((need) => missing[need])
        .filter(Boolean)
        .join("; ") || false;
    test(
      `music checks: ${name} passes clean takes and fails planted faults`,
      { skip },
      async () => {
        const { status, said } = await run(file);
        assert.equal(status, 0, said);
      },
    );
  }
});
