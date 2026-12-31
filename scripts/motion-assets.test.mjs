import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import { readGlb } from "./lib/glb-motion.mjs";
import { check, keyOf, withoutKnown } from "./motion-check.mjs";

const ASSETS = path.join(REPO_ROOT, "sketches/core-loop/assets");
const files = readdirSync(ASSETS, { recursive: true })
  .filter((f) => f.endsWith(".glb") && !/assembled|_tripo/.test(f))
  .sort();

const elsewhere = process.env.MODELS_IN_OTHER_JOB;
const skip = elsewhere ? `no models in this checkout; the job ${elsewhere} runs it` : false;

test(
  "no model moves in a way that scripts/motion-known.json does not list, or worse than it lists",
  { skip },
  () => {
    let moving = 0;
    const fresh = [];
    const gone = [];
    const known = JSON.parse(
      readFileSync(path.join(REPO_ROOT, "scripts/motion-known.json"), "utf8"),
    );
    for (const file of files) {
      const rig = readGlb(path.join(ASSETS, file));
      if (!rig.clips.size) continue;
      moving++;
      const report = withoutKnown(check(rig, { model: path.basename(file, ".glb") }), known);
      gone.push(...report.gone.map((key) => `${report.model}: ${key}`));
      delete known[report.model];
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
    assert.deepEqual(gone, [], "mended: take these rows out of scripts/motion-known.json");
    assert.deepEqual(Object.keys(known), [], "no such model any more: take it out");
  },
);
