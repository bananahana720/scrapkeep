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

test("every job of a pull request run fits the 20 jobs a free runner account runs at once", () => {
  const root = path.resolve(path.dirname(affectedScript), "..", "..");
  const workflow = readFileSync(path.join(root, ".github/workflows/ci.yml"), "utf8");
  const nodeJob = workflow.match(/\n  node-tests:\n((?:(?: {4}.*)?\n)+?)(?=  \S|$)/)?.[1] ?? "";
  const nodeShards = JSON.parse(nodeJob.match(/\n {8}shard: (\[[\d, ]+\])/)?.[1] ?? "[]").length;
  assert.equal(nodeShards, 2, "node-tests must list 2 shards");
  const liveJob =
    workflow.match(/\n  completeness-live:\n((?:(?: {4}.*)?\n)+?)(?=  \S|$)/)?.[1] ?? "";
  const proofBlock = liveJob.match(/\n {8}proof:\n((?: {10}.*\n)+)/)?.[1] ?? "";
  const liveJobs = (proofBlock.match(/\n? {10}- name: /g) ?? []).length;
  assert.equal(liveJobs, 2, "completeness-live must list its 2 proof jobs");
  const wide = classifyAffected(["sketches/core-loop/src/game.gd", ".github/workflows/ci.yml"]);
  const jobs = (godotShards) =>
    ["changes", "lint"].length +
    Number(wide.docs) +
    nodeShards +
    (wide.node ? liveJobs : 0) +
    godotShards;
  assert.equal(jobs(wide.godot_shards), 11);
  assert.ok(jobs(wide.godot_shards) <= 20, `${jobs(wide.godot_shards)} jobs at once`);
});
