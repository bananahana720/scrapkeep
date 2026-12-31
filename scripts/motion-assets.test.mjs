import assert from "node:assert/strict";
import { readdirSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import { readGlb } from "./lib/glb-motion.mjs";
import { check, keyOf, withoutKnown } from "./motion-check.mjs";

// Every model in the game that moves. Left out: the parts of the companion put together (its parts are read alone) and the
// raw models the pilots were made from.
const ASSETS = path.join(REPO_ROOT, "sketches/core-loop/assets");
const files = readdirSync(ASSETS, { recursive: true })
  .filter((f) => f.endsWith(".glb") && !/assembled|_tripo/.test(f))
  .sort();

test("no model moves in a way that scripts/motion-known.json does not list", () => {
  let moving = 0;
  const fresh = [];
  for (const file of files) {
    const rig = readGlb(path.join(ASSETS, file));
    if (!rig.clips.size) continue;
    moving++;
    const report = withoutKnown(check(rig, { model: path.basename(file, ".glb") }));
    for (const clip of report.clips)
      for (const f of clip.faults)
        fresh.push(`${report.model}: ${keyOf(clip.name, f)} at ${f.at.toFixed(2)} s, ${f.text}`);
  }
  assert.ok(moving > 100, `only ${moving} models with clips were found`);
  assert.deepEqual(
    fresh,
    [],
    "node scripts/motion-check.mjs <file> says more. Mend it; a row in motion-known.json needs a reason in the pull request",
  );
});
