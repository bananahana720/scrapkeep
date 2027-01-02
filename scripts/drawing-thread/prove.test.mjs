import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

const GOOD = "echo 'proof: 9 steps, 9 pictures'";
const ERROR =
  "echo 'ERROR: This function (finalize) can only be called from the render thread.'";
const WAIT =
  "echo 'WARNING: Call to x causing RenderingServer synchronizations on every frame.'";

function prove(plain, mended) {
  const home = mkdtempSync(path.join(os.tmpdir(), "drawing-thread-"));
  const make = (name, body) => {
    writeFileSync(path.join(home, name), `#!/bin/sh\n${body}\n`, {
      mode: 0o755,
    });
    return path.join(home, name);
  };
  mkdirSync(path.join(home, "bin"));
  make("bin/xvfb-run", 'shift; exec "$@"');
  try {
    const script = path.join(import.meta.dirname, "prove.sh");
    return spawnSync("bash", [script, path.join(home, "out"), "9"], {
      env: {
        ...process.env,
        HOME: home,
        PATH: `${home}/bin:${process.env.PATH}`,
        PLAIN: make("plain", plain),
        MENDED: make("mended", mended),
      },
      timeout: 20_000,
      encoding: "utf8",
    }).status;
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
}

test("the proof passes only when the mended engine is clean and the plain one is not", () => {
  const faulty = `${GOOD}; ${ERROR}`;
  assert.equal(prove(faulty, GOOD), 0);
  assert.equal(prove(GOOD, GOOD), 1, "the plain engine does well too");
  assert.equal(prove(faulty, faulty), 1, "the mended engine prints an error");
  assert.equal(
    prove(faulty, `${GOOD}; ${WAIT}`),
    1,
    "the mended engine makes the game wait",
  );
  assert.equal(
    prove(faulty, `${GOOD}; exit 134`),
    1,
    "the mended engine aborts on closing",
  );
  assert.equal(prove(faulty, "true"), 1, "the mended engine gave no answer");
});
