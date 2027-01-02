import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { classifyAffected } from "./affected.mjs";

const affectedScript = path.join(path.dirname(fileURLToPath(import.meta.url)), "affected.mjs");

test("full mode and empty changed-file list fail safe to full suite", () => {
  assert.deepEqual(classifyAffected([], { full: true }), {
    full: true,
    lint: true,
    docs: true,
    node: true,
    godot: true,
    ready: true,
    models: true,
    godot_shards: 1,
    godot_matrix: "[1]",
    changedCount: 0,
  });
  assert.equal(classifyAffected([]).full, true);
  assert.equal(classifyAffected([]).godot_shards, 1);
  assert.equal(classifyAffected([]).godot_matrix, "[1]");
});

test("docs-only change skips node and godot tests", () => {
  const res = classifyAffected(["project-guide/handoff/KNOWN-FAILING.tsv", "README.md"]);
  assert.equal(res.lint, true);
  assert.equal(res.docs, true);
  assert.equal(res.node, false);
  assert.equal(res.godot, false);
  assert.equal(res.godot_shards, 1);
  assert.equal(res.godot_matrix, "[1]");
});

test("godot sketch change triggers godot and node tests", () => {
  const small = classifyAffected(["sketches/core-loop/src/ui/badge.gd"]);
  assert.equal(small.godot, true);
  assert.equal(small.node, true);
  assert.equal(small.docs, false);
  assert.equal(small.godot_shards, 1);
  assert.equal(small.godot_matrix, "[1]");

  const hub = classifyAffected(["sketches/core-loop/src/game.gd"]);
  assert.equal(hub.godot, true);
  assert.equal(hub.godot_shards, 4);
  assert.equal(hub.godot_matrix, "[1,2,3,4]");

  const supportHub = classifyAffected(["sketches/core-loop/tests/support/source_scan.gd"]);
  assert.equal(supportHub.godot, true);
  assert.equal(supportHub.godot_shards, 4);
  assert.equal(supportHub.godot_matrix, "[1,2,3,4]");

  const park = classifyAffected(["sketches/core-loop/assets/park/park_dam/lines.json"]);
  assert.equal(park.godot, true);
  assert.equal(park.godot_shards, 4);
  assert.equal(park.godot_matrix, "[1,2,3,4]");

  const threeFiles = Array.from({ length: 3 }, (_, i) => `sketches/core-loop/src/ui/item_${i}.gd`);
  assert.equal(classifyAffected(threeFiles).godot_shards, 1);
  assert.equal(classifyAffected(threeFiles).godot_matrix, "[1]");

  const fourFiles = Array.from({ length: 4 }, (_, i) => `sketches/core-loop/src/ui/item_${i}.gd`);
  assert.equal(classifyAffected(fourFiles).godot_shards, 2);
  assert.equal(classifyAffected(fourFiles).godot_matrix, "[1,2]");

  const sevenFiles = Array.from({ length: 7 }, (_, i) => `sketches/core-loop/src/ui/item_${i}.gd`);
  assert.equal(classifyAffected(sevenFiles).godot_shards, 2);
  assert.equal(classifyAffected(sevenFiles).godot_matrix, "[1,2]");

  const eightFiles = Array.from({ length: 8 }, (_, i) => `sketches/core-loop/src/ui/item_${i}.gd`);
  assert.equal(classifyAffected(eightFiles).godot_shards, 4);
  assert.equal(classifyAffected(eightFiles).godot_matrix, "[1,2,3,4]");
});

test("sitting-kit, .agents/hooks, ui-audit, and weekly.mjs trigger node and docs surfaces", () => {
  assert.equal(classifyAffected(["project-guide/handoff/sitting-kit/serve.mjs"]).node, true);
  assert.equal(classifyAffected(["scripts/gate/weekly.mjs"]).docs, true);
  assert.equal(classifyAffected(["project-guide/handoff/UI-FINDINGS.tsv"]).docs, true);
  assert.equal(classifyAffected(["scripts/ingest-sitting.mjs"]).docs, true);
  const hookRes = classifyAffected([".agents/hooks/safety-gate.mjs"]);
  assert.equal(hookRes.node, true);
  assert.equal(hookRes.docs, true);
  assert.equal(hookRes.godot, false);
});

test("CLI --stdin writes github-output and rejects unknown arguments", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "affected-test-"));
  const out = path.join(tmp, "out.txt");
  try {
    const ran = spawnSync(process.execPath, [affectedScript, "--stdin", "--github-output", out], {
      input: "sketches/core-loop/src/game.gd\nREADME.md\n",
      encoding: "utf8",
    });
    assert.equal(ran.status, 0, ran.stderr);
    const parsed = JSON.parse(ran.stdout.trim());
    assert.equal(parsed.godot, true);
    assert.equal(parsed.docs, true);
    assert.equal(Object.hasOwn(parsed, "web"), false);
    assert.match(readFileSync(out, "utf8"), /godot=true/);
    assert.match(readFileSync(out, "utf8"), /godot_shards=4/);
    assert.match(readFileSync(out, "utf8"), /godot_matrix=\[1,2,3,4\]/);

    const bad = spawnSync(process.execPath, [affectedScript, "--bogus"], { encoding: "utf8" });
    assert.equal(bad.status, 2);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("composite actions under .github/actions trigger workflow surfaces and selector sparse checkout holds its imports", () => {
  const actionRes = classifyAffected([".github/actions/setup-godot/action.yml"]);
  assert.equal(actionRes.node, true);
  assert.equal(actionRes.docs, true);

  const root = path.resolve(path.dirname(affectedScript), "..", "..");
  const workflow = readFileSync(path.join(root, ".github/workflows/ci.yml"), "utf8");
  const body = workflow.match(/\n  changes:\n((?:(?: {4}.*)?\n)+?)(?=  \S|$)/)?.[1] ?? "";
  const block = body.match(/\n( +)sparse-checkout: \|\n((?:\1 {2}\S.*\n)+)/)?.[2] ?? "";
  const listed = block
    .split("\n")
    .map((line) => line.trim())
    .filter(Boolean);
  assert.ok(listed.includes("scripts/ci"), listed.join(", "));
  const relImportRe =
    /(?:^|[\s;(])(?:(?:import|export)\s[^;]*?\sfrom\s*|import\s*\(\s*|import\s+)(["'])(\.{1,2}\/[^"']+)\1/gm;
  const reached = new Set();
  const visit = (file) => {
    if (reached.has(file)) return;
    reached.add(file);
    const text = readFileSync(path.join(root, file), "utf8");
    for (const match of text.matchAll(relImportRe)) {
      visit(path.posix.normalize(path.posix.join(path.posix.dirname(file), match[2])));
    }
  };
  visit("scripts/ci/affected.mjs");
  const missing = [...reached].filter(
    (file) => !listed.some((entry) => file === entry || file.startsWith(`${entry}/`)),
  );
  assert.deepEqual(missing, []);
});

test("the ready check runs for a change to the game and for a change to the check alone", () => {
  assert.equal(classifyAffected(["sketches/core-loop/src/game.gd"]).ready, true);
  for (const file of [
    "scripts/ready.mjs",
    "scripts/ready-warnings.json",
    "scripts/load-check.mjs",
  ]) {
    const { ready, godot } = classifyAffected([file]);
    assert.deepEqual({ ready, godot }, { ready: true, godot: false }, file);
  }
  assert.equal(classifyAffected(["README.md"]).ready, false);
});

test("model-check runs when models, registry, grain maps, model-check or workflows change", () => {
  for (const file of [
    "sketches/core-loop/assets/models/foo.glb",
    "sketches/core-loop/assets/cosmetics/foo.glb",
    "scripts/motion-known.json",
    "scripts/motion-assets.test.mjs",
    "scripts/prop-stuff.test.mjs",
    "scripts/stoker-models.test.mjs",
    "sketches/core-loop/assets/shaders/park_prop.gdshader",
    "sketches/core-loop/tools/blender/park/props/kit.py",
    "sketches/core-loop/src/presentation/stoker_view.gd",
    "sketches/core-loop/src/world/crew_defs.gd",
    "scripts/lib/glb-motion.mjs",
    "scripts/model-check.mjs",
    "scripts/model-check.baseline.json",
    "sketches/core-loop/assets/registry.json",
    "sketches/core-loop/src/presentation/spillway_scenery.gd",
    "sketches/core-loop/src/presentation/dig_scenery.gd",
    "sketches/core-loop/src/world/enemy_camp_bodies.gd",
    ".github/workflows/ci.yml",
  ]) {
    assert.equal(classifyAffected([file]).models, true, file);
  }
  assert.equal(classifyAffected(["README.md"]).models, false);
  assert.equal(classifyAffected(["sketches/core-loop/src/ui/badge.gd"]).models, false);
});

test("a large batch gets 8 machines and 1800 s of tests, an ordinary pull request 260 s a machine", () => {
  const batch = (count) =>
    Array.from({ length: count }, (_, i) => `sketches/core-loop/src/a${i}.gd`);
  assert.equal(classifyAffected(batch(59)).godot_shards, 4);
  assert.equal(classifyAffected(batch(60)).godot_shards, 8);
  assert.equal(classifyAffected(batch(60)).godot_matrix, "[1,2,3,4,5,6,7,8]");
  const workflow = readFileSync(new URL("../../.github/workflows/ci.yml", import.meta.url), "utf8");
  const [lines] = workflow.match(/^ +budget=\$\(\(260 .*\n.*budget=1800; fi$/m);
  assert.match(workflow, /--base "\$PR_BASE_SHA" --budget "\$budget"/);
  const budgets = ["1", "2", "4", "8"].map((GODOT_SHARDS) =>
    spawnSync("bash", ["-c", `${lines}; echo $budget`], { env: { ...process.env, GODOT_SHARDS } })
      .stdout.toString()
      .trim(),
  );
  assert.deepEqual(budgets, ["260", "520", "1040", "1800"]);
});

test("only a batch branch asks for a slow new test to be named and not counted", () => {
  const workflow = readFileSync(new URL("../../.github/workflows/ci.yml", import.meta.url), "utf8");
  const [lines] = workflow.match(/^ +shard_args=\(\)\n[\s\S]*?shard_args\+=\(--joined\); fi$/m);
  assert.match(workflow, /--owe "[^"]+" "\$\{shard_args\[@\]\}"/);
  const args = (GITHUB_HEAD_REF, GODOT_SHARDS = "1") => {
    const env = { ...process.env, GITHUB_HEAD_REF, GODOT_SHARDS, MATRIX_SHARD: "2" };
    if (GITHUB_HEAD_REF === undefined) delete env.GITHUB_HEAD_REF;
    const script = `set -euo pipefail\n${lines}\necho "\${shard_args[@]}"`;
    const ran = spawnSync("bash", ["-c", script], { env, encoding: "utf8" });
    assert.equal(ran.status, 0, ran.stderr);
    return ran.stdout.trim();
  };
  for (const ref of ["claude/join-batch-26", "claude/batch-27", "claude/batch-28-six"]) {
    assert.equal(args(ref), "--joined", ref);
    assert.equal(args(ref, "8"), "--shard 2/8 --joined", ref);
  }
  for (const ref of ["claude/batchless", "claude/project-thread-x-batch-2", "", undefined]) {
    assert.equal(args(ref), "", String(ref));
    assert.equal(args(ref, "8"), "--shard 2/8", String(ref));
  }
});
