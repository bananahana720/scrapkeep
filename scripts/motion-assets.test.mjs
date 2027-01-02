import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import { readGlb } from "./lib/glb-motion.mjs";
import { MAX_BONES, MORE_BONES, isFinger, rigFaults } from "./lib/motion-rigs.mjs";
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

test("a pilot's head has the same size at the start of every clip", { skip }, () => {
  const wrong = [];
  for (const file of files.filter((f) => /pilot_\w+_(anim|craft)\.glb$/.test(f))) {
    const rig = readGlb(path.join(ASSETS, file));
    const head = rig.node("head");
    const size = (clip) => rig.local(clip, 0)[head].s[0];
    const usual = size(rig.clips.get("idle_loop"));
    for (const clip of rig.clips.values())
      if (Math.abs(size(clip) / usual - 1) > 0.05)
        wrong.push(`${file} ${clip.name}: ${size(clip).toFixed(2)}, idle_loop ${usual.toFixed(2)}`);
  }
  assert.deepEqual(wrong, []);
});

function glbJson(file) {
  const bytes = readFileSync(file);
  return JSON.parse(bytes.subarray(20, 20 + bytes.readUInt32LE(12)).toString("utf8"));
}

test(
  `no skeleton has more than ${MAX_BONES} bones, and only pilots and grasping bosses have fingers`,
  { skip },
  () => {
    const all = readdirSync(ASSETS, { recursive: true })
      .filter((f) => f.endsWith(".glb"))
      .map((f) => f.split(path.sep).join("/"));
    let rigs = 0;
    const faults = [];
    for (const file of all) {
      const doc = glbJson(path.join(ASSETS, file));
      if (doc.skins?.length) rigs++;
      faults.push(...rigFaults(doc, file));
    }
    assert.ok(rigs > 100, `only ${rigs} models with a skeleton were found`);
    assert.deepEqual(faults, [], "limits and named exceptions: scripts/lib/motion-rigs.mjs");
    const gone = Object.keys(MORE_BONES).filter((file) => !all.includes(file));
    assert.deepEqual(gone, [], "no such model any more: take it out of MORE_BONES");
  },
);

test("a skeleton past the limit and a background figure with fingers are found", () => {
  const rig = (names) => ({
    nodes: names.map((name) => ({ name })),
    skins: [{ joints: names.map((_, i) => i) }],
  });
  const bones = (count) => rig(Array.from({ length: count }, (_, i) => `bone_${i}`));
  const who = "models/ambient/prospector.glb";
  assert.deepEqual(rigFaults(bones(MAX_BONES), who), []);
  assert.equal(rigFaults(bones(MAX_BONES + 1), who).length, 1);
  assert.equal(rigFaults(rig(["hand_l", "thumb_l"]), who).length, 1);
  assert.deepEqual(rigFaults(rig(["hand_l", "thumb_l"]), "models/pilot_rivet_craft.glb"), []);
  for (const name of [
    "Finger0_1",
    "LeftHandIndex1",
    "index_01_l",
    "f_ring.01.L",
    "RightHandMiddle2",
    "LThumb1",
    "RRing1",
    "middle_01_l",
    "DEF-f_ring.01.L",
  ])
    assert.ok(isFinger(name), name);
  for (const name of [
    "Ring0",
    "toes_l",
    "ChaserSpring",
    "M1.CoilRing",
    "ClawL",
    "hand.L",
    "curl.L",
  ])
    assert.ok(!isFinger(name), name);
});

test(
  "each headframe wheel is flat across one side of its box, with its hub on the node's origin, as headframe_rig.gd turns it",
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
        if (box[axle] >= 0.1 * Math.min(...across.map((a) => box[a])))
          faults.push(`${seen}, tilted: it would wobble as it turns`);
        if (across.some((a) => Math.abs(low[a] + high[a]) / 2 >= 0.01 * box[a]))
          faults.push(`${seen}, hub off its origin: it would swing`);
      }
    }
    assert.deepEqual(faults, []);
  },
);
