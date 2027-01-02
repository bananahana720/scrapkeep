import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

const LATE = "ERROR: timeout waiting for fence";
const lost = (loader, main) =>
  `PROOF lost: ${loader} of 720 meshes from loader threads, ${main} of 120 from the main thread. late=1.6`;

function run(asItIs, mended, after = "") {
  const home = mkdtempSync(path.join(os.tmpdir(), "mac-engine-"));
  const engines = path.join(home, ".cache/scrapkeep-engine/mac");
  mkdirSync(engines, { recursive: true });
  for (const [name, lines] of Object.entries({
    "godot-as-it-is": asItIs,
    "godot-mended": mended,
  }))
    writeFileSync(
      path.join(engines, name),
      `#!/bin/sh\ncat <<'END'\n${lines.join("\n")}\nEND\n${after}\n`,
      {
        mode: 0o755,
      },
    );
  try {
    const script = path.join(import.meta.dirname, "prove.sh");
    return spawnSync("bash", [script, path.join(home, "out"), "1"], {
      env: { ...process.env, HOME: home, HUNG_AFTER: after ? "1" : "120" },
      timeout: 20_000,
      encoding: "utf8",
    });
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
}

const prove = (asItIs, mended) => run(asItIs, mended).status;

test("the engine proof passes only when the card was late and the mended engine lost nothing", () => {
  const stock = [LATE, lost(9, 3)];
  assert.equal(prove(stock, [LATE, lost(0, 0)]), 0);
  assert.equal(prove(stock, [LATE, lost(1, 0)]), 1, "a mesh from a loader thread is lost");
  assert.equal(prove(stock, [LATE, lost(0, 1)]), 1, "a mesh from the main thread is lost");
  assert.equal(prove(stock, [lost(0, 0)]), 1, "the card was never late");
  assert.equal(prove(stock, [LATE]), 1, "the mended engine gave no answer");
  assert.equal(prove(["crashed with signal 11"], [LATE, lost(0, 0)]), 1, "the other one crashed");
  const stopped = "ERROR: Metal command buffer failed (code 2): stopped";
  assert.equal(prove(stock, [LATE, stopped, lost(0, 0)]), 1, "the system stopped the work");
});

test("an engine that hangs is ended and listed as hung, even after a good answer", () => {
  const good = [LATE, lost(0, 0)];
  const { status, stdout } = run(good, good, "exec sleep 60");
  assert.equal(status, 1);
  assert.match(stdout, /godot-as-it-is 1: hung/);
  assert.match(stdout, /godot-mended 1: hung/);
  assert.doesNotMatch(stdout, /PROOF|no answer/);
});
