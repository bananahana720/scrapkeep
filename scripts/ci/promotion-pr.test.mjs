import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { parseArgs } from "../sketch-fast.mjs";

const workflow = readFileSync(new URL("../../.github/workflows/ci.yml", import.meta.url), "utf8");

function jobBlock(name) {
  const start = workflow.indexOf(`\n  ${name}:\n`);
  assert.ok(start >= 0, `job ${name} exists`);
  const rest = workflow.slice(start + 1);
  const next = rest.slice(1).search(/\n {2}[a-z][a-z0-9-]*:\n/);
  return next < 0 ? rest : rest.slice(0, next + 1);
}

function validateGodotAffectedBudget(job, minBudgetS) {
  const errors = [];
  const timeoutMatch = job.match(/^\s*timeout-minutes:\s*(\d+)/m);
  const budgetMatch = job.match(/check-budget\.mjs\s+--label\s+godot-affected\s+--budget\s+(\d+)/);
  if (!timeoutMatch) errors.push("missing timeout-minutes on godot-affected");
  if (!budgetMatch) errors.push("missing check-budget.mjs --label godot-affected --budget");
  if (errors.length > 0) return errors;
  const timeoutS = Number(timeoutMatch[1]) * 60;
  const budgetS = Number(budgetMatch[1]);
  if (budgetS < minBudgetS) {
    errors.push(`godot-affected budget ${budgetS}s < sketch-fast default ${minBudgetS}s`);
  }
  if (timeoutS < budgetS + 180) {
    errors.push(
      `godot-affected timeout ${timeoutS}s < budget ${budgetS}s + 180s import/cache headroom`,
    );
  }
  return errors;
}

test("godot-affected skips stage promotion pull requests into main", () => {
  const job = jobBlock("godot-affected");
  assert.match(job, /github\.event\.pull_request\.base\.ref == 'main'/);
  assert.match(job, /startsWith\(github\.event\.pull_request\.head\.ref, 'stage\/'\)/);
  assert.match(
    job,
    /&& !\(github\.event_name == 'pull_request' && .*base\.ref == 'main' && .*startsWith/,
  );
});

test("godot-affected still runs on ordinary pull requests and pushes", () => {
  const job = jobBlock("godot-affected");
  assert.match(job, /needs\.changes\.outputs\.godot == 'true'/);
  assert.match(job, /github\.event_name == 'pull_request' \|\| github\.event_name == 'push'/);
});

test("godot-affected budget matches sketch-fast default and leaves 180s job timeout headroom", () => {
  const minBudgetS = parseArgs([]).budgetS;
  assert.equal(minBudgetS, 900);
  const job = jobBlock("godot-affected");
  assert.deepEqual(validateGodotAffectedBudget(job, minBudgetS), []);

  const past480 = job
    .replace(/timeout-minutes:\s*\d+/, "timeout-minutes: 10")
    .replace(/--label godot-affected --budget \d+/, "--label godot-affected --budget 480");
  const past480Errors = validateGodotAffectedBudget(past480, minBudgetS);
  assert.ok(past480Errors.some((msg) => /480s < sketch-fast default 900s/.test(msg)));
  assert.ok(past480Errors.some((msg) => /timeout 600s < budget 480s \+ 180s/.test(msg)));

  const past240 = job
    .replace(/timeout-minutes:\s*\d+/, "timeout-minutes: 10")
    .replace(/--label godot-affected --budget \d+/, "--label godot-affected --budget 240");
  const past240Errors = validateGodotAffectedBudget(past240, minBudgetS);
  assert.ok(past240Errors.some((msg) => /240s < sketch-fast default 900s/.test(msg)));

  const tightTimeout = job.replace(/timeout-minutes:\s*\d+/, "timeout-minutes: 15");
  const tightErrors = validateGodotAffectedBudget(tightTimeout, minBudgetS);
  assert.ok(tightErrors.some((msg) => /timeout 900s < budget 900s \+ 180s/.test(msg)));
});

test("ci-gate accepts a skipped godot-affected and the merge queue still runs godot-full", () => {
  const gate = workflow.slice(workflow.indexOf("Require all active jobs green"));
  assert.match(gate, /"godot-affected:\$GODOT_AFFECTED_RESULT"/);
  assert.match(gate, /\$res" != "success" && "\$res" != "skipped"/);
  assert.match(jobBlock("godot-full"), /github\.event_name == 'merge_group'/);
});

test("workflow concurrency isolates pushes by run_id and godot-affected wires CI speed flags", () => {
  assert.match(
    workflow,
    /group: ci-\$\{\{ github\.workflow \}\}-\$\{\{ github\.event_name == 'pull_request' && format\('pr-\{0\}', github\.event\.pull_request\.number\) \|\| github\.run_id \}\}/,
  );
  const job = jobBlock("godot-affected");
  assert.match(
    job,
    /fromJson\(github\.event_name == 'push' && '\[1\]' \|\| needs\.changes\.outputs\.godot_matrix\)/,
  );
  assert.match(job, /--width "\$\(nproc\)"/);
  assert.match(job, /--ci-godot-only/);
  assert.match(job, /--shard "\$\{MATRIX_SHARD\}\/\$\{GODOT_SHARDS\}"/);
  assert.match(job, /uses: actions\/cache\/restore@55cc8345863c7cc4c66a329aec7e433d2d1c52a9/);
  assert.match(job, /uses: actions\/cache\/save@55cc8345863c7cc4c66a329aec7e433d2d1c52a9/);
});

test("ci workflow avoids fetch-depth 0, shards node-tests to 4 with shard-1 ffmpeg, and shards godot-full to 16", () => {
  assert.doesNotMatch(workflow, /fetch-depth:\s*0\b/);
  const nodeJob = jobBlock("node-tests");
  assert.match(nodeJob, /shard:\s*\[1,\s*2,\s*3,\s*4\]/);
  assert.match(nodeJob, /--shard "\$\{\{ matrix\.shard \}\}\/4"/);
  assert.equal((nodeJob.match(/if:\s*matrix\.shard == 1/g) ?? []).length, 3);
  const fullJob = jobBlock("godot-full");
  assert.match(fullJob, /shard:\s*\[1,\s*2,.*16\]/);
  assert.match(fullJob, /--shard "\$\{\{ matrix\.shard \}\}\/16"/);
  assert.match(jobBlock("godot-affected"), /-godot-import-v3-/);
  assert.match(fullJob, /-godot-import-v3-/);
  const setupGodot = readFileSync(
    new URL("../../.github/actions/setup-godot/action.yml", import.meta.url),
    "utf8",
  );
  assert.match(setupGodot, /import-stamp\.mjs check --restore-sidecars/);
});

function importSeedProblems(text) {
  const problems = [];
  const branches = text.match(/\n {2}push:\n {4}branches:\n((?: {6}.*\n)+)/)?.[1] ?? "";
  if (!/^ {6}- t3\/trunk$/m.test(branches)) problems.push("a push to t3/trunk starts nothing");
  const save = text.match(/- name: Save Godot import cache\n\s+if: (.*)\n/)?.[1] ?? "";
  if (!save.includes("github.event_name == 'push'")) problems.push("a push keeps no import");
  if (/refs\/heads\/main|ref_name == 'main'/.test(save))
    problems.push("only main keeps its import");
  return problems;
}

test("a push to the trunk keeps its import for the pull requests against it", () => {
  assert.deepEqual(importSeedProblems(workflow), []);
  assert.deepEqual(importSeedProblems(workflow.replace("      - t3/trunk\n", "")), [
    "a push to t3/trunk starts nothing",
  ]);
  assert.deepEqual(
    importSeedProblems(
      workflow.replace(
        "if: github.event_name == 'push' && steps.import-cache",
        "if: github.ref_name == 'main' && steps.import-cache",
      ),
    ),
    ["a push keeps no import", "only main keeps its import"],
  );
});
