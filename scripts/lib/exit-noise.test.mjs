import assert from "node:assert/strict";
import { test } from "node:test";
import { gameFaults } from "../export-play-check.mjs";
import { faultOf } from "../whole-run.mjs";
import { firstError, withoutTeardownNoise } from "./exit-noise.mjs";

const SHADERS =
  "ERROR: 6 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.";
const OTHERS = [
  "ERROR: Failed loading resource: res://a.tres.",
  "SCRIPT ERROR: Invalid call.",
  "ERROR: 2 RID allocations of type 'N13RendererDummy11MeshStorage9DummyMeshE' were leaked at exit.",
  "ERROR: 5 resources still in use at exit (run with --verbose for details).",
  SHADERS.replace(" at exit.", " in park 2."),
];

test("only the stand-in shaders a Mac frees too late are let through", () => {
  assert.equal(firstError(`played\n${SHADERS}\n   at: ~RID_Alloc\n`, "darwin"), undefined);
  assert.equal(firstError(`played\n${SHADERS}\r\n`, "darwin"), undefined);
  assert.equal(firstError(SHADERS, "linux"), SHADERS);
  for (const other of OTHERS) assert.equal(firstError(`${SHADERS}\n${other}\n`, "darwin"), other);
});

test("the export check and the whole run read errors by that rule", () => {
  const run = { log: `done\n${SHADERS}\n`, code: 0 };
  assert.deepEqual(gameFaults(run, /^done/, "darwin"), []);
  assert.deepEqual(gameFaults(run, /^done/, "linux"), [`says ${SHADERS}`]);
  const leg = `self-play: stage 1 entered at 0.01 s\nself-play: stage 2 entered at 9.00 s\n${SHADERS}\n`;
  assert.equal(faultOf(leg, 0, 1, 6, "", "darwin"), "");
  assert.equal(faultOf(leg, 0, 1, 6, "", "linux"), SHADERS);
});

test("a short test's output also loses what it left behind on a Mac, and nothing else", () => {
  const text = `${SHADERS}\n${OTHERS.join("\n")}\n`;
  assert.equal(withoutTeardownNoise(text, "linux"), text);
  const kept = withoutTeardownNoise(text, "darwin");
  assert.match(kept, /^ERROR: Failed loading/);
  assert.match(kept, /^SCRIPT ERROR/m);
  assert.doesNotMatch(kept, /at exit/);
});
