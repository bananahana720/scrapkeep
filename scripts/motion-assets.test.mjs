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

// headframe_rig.gd turns each wheel about the thinnest side of its own mesh box, through its node's origin.
test(
  "each headframe wheel is flat across one side of its box, with its hub on the node's origin",
  { skip },
  () => {
    const faults = [];
    for (const level of ["", "_mid", "_far"]) {
      const file = `models/park/landmark_headframe${level}.glb`;
      const rig = readGlb(path.join(ASSETS, file));
      for (const name of ["sheave_l", "sheave_r"]) {
        const wheel = rig.nodes[rig.node(name)];
        assert.ok(wheel?.mesh !== undefined, `${file}: no wheel called ${name}`);
        const places = rig.gltf.meshes[wheel.mesh].primitives.flatMap((p) => [
          ...rig.numbers(p.attributes.POSITION),
        ]);
        const [low, high] = [Math.min, Math.max].map((pick) =>
          [0, 1, 2].map((axis) =>
            places.filter((_, i) => i % 3 === axis).reduce((a, b) => pick(a, b)),
          ),
        );
        const box = high.map((n, axis) => n - low[axis]);
        const axle = box.indexOf(Math.min(...box));
        const across = [0, 1, 2].filter((axis) => axis !== axle);
        const seen = `${file} ${name}: box ${box.map((n) => n.toFixed(2)).join(" x ")} m`;
        // A disc leaning off its mesh axes fills the thin side too, and would wobble as it turns.
        if (box[axle] >= 0.1 * Math.min(...across.map((a) => box[a])))
          faults.push(`${seen}, tilted`);
        if (across.some((a) => Math.abs(low[a] + high[a]) / 2 >= 0.01 * box[a]))
          faults.push(`${seen}, hub off its origin`);
      }
    }
    assert.deepEqual(faults, []);
  },
);
