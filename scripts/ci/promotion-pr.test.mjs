import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { parseArgs } from "../sketch-fast.mjs";

const workflow = readFileSync(new URL("../../.github/workflows/ci.yml", import.meta.url), "utf8");

function jobBlock(name, source = workflow) {
  const start = source.indexOf(`\n  ${name}:\n`);
  assert.ok(start >= 0, `job ${name} exists`);
  const rest = source.slice(start + 1);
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

function jobSteps(job) {
  const parts = job.split(/\n {6}- name:\s*/);
  return parts.slice(1).map((part) => {
    const nl = part.indexOf("\n");
    return {
      name: (nl < 0 ? part : part.slice(0, nl)).trim(),
      body: nl < 0 ? "" : part.slice(nl + 1),
    };
  });
}

function prCacheSaveFaults(source) {
  const faults = [];
  if (/uses:\s*actions\/cache@/.test(source)) {
    faults.push("combined actions/cache@ saves on pull_request; split into restore + gated save");
  }

  const expectedSaves = [
    ["lint", "Save node_modules cache"],
    ["node-tests", "Save apt ffmpeg cache"],
    ["godot-affected", "Save repository file cache"],
    ["godot-affected", "Save Godot import cache"],
  ];

  for (const [jobName, stepName] of expectedSaves) {
    const step = jobSteps(jobBlock(jobName, source)).find((entry) => entry.name === stepName);
    if (!step || !/uses:\s*actions\/cache\/save@/.test(step.body)) {
      faults.push(`${jobName}: missing actions/cache/save step "${stepName}"`);
      continue;
    }
    const cond = step.body.match(/^\s*if:\s*(.+)$/m)?.[1] ?? "";
    if (!cond.includes("github.event_name == 'push'") || cond.includes("pull_request")) {
      faults.push(`${jobName}: "${stepName}" is not gated off pull_request (if: ${cond})`);
    }
  }

  for (const jobName of [
    "changes",
    "lint",
    "docs",
    "node-tests",
    "godot-affected",
    "completeness-live",
    "godot-full",
    "ci-gate",
  ]) {
    for (const step of jobSteps(jobBlock(jobName, source))) {
      if (!/uses:\s*actions\/cache\/save@/.test(step.body)) continue;
      const cond = step.body.match(/^\s*if:\s*(.+)$/m)?.[1] ?? "";
      if (!cond.includes("github.event_name == 'push'") || cond.includes("pull_request")) {
        faults.push(`${jobName}: ungated cache save "${step.name}"`);
      }
    }
  }

  const nodeJob = jobBlock("node-tests", source);
  if (/nm-cache|\bnpm ci\b/.test(nodeJob)) {
    faults.push("node-tests still restores or installs unused node_modules");
  }
  const dpkgLine = nodeJob.match(/[^\n]*\bdpkg\b[^\n]*/)?.[0] ?? "";
  if (!dpkgLine.includes(">/dev/null") || dpkgLine.includes("2>&1")) {
    faults.push(`node-tests dpkg must silence stdout without hiding stderr: ${dpkgLine.trim()}`);
  }

  const godotJob = jobBlock("godot-affected", source);
  const keepStep = jobSteps(godotJob).find(
    (entry) => entry.name === "Keep the cached repository files readable for later git commands",
  );
  if (
    !keepStep ||
    !keepStep.body.includes("EVENT_NAME: ${{ github.event_name }}") ||
    !/elif \[\[ "\$EVENT_NAME" == "push" \]\]; then/.test(keepStep.body)
  ) {
    faults.push("godot-affected stages packfiles on pull_request cache misses");
  }

  return faults;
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

test("workflow concurrency coalesces pushes per branch without cancelling main and godot-affected wires CI speed flags", () => {
  assert.match(
    workflow,
    /group: ci-\$\{\{ github\.workflow \}\}-\$\{\{ github\.event_name == 'pull_request' && format\('pr-\{0\}', github\.event\.pull_request\.number\) \|\| github\.event_name == 'push' && github\.ref \|\| github\.run_id \}\}/,
  );
  assert.match(
    workflow,
    /cancel-in-progress: \$\{\{ github\.event_name == 'pull_request' \|\| \(github\.event_name == 'push' && startsWith\(github\.ref, 'refs\/heads\/stage\/'\)\) \}\}/,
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

test("ci workflow avoids fetch-depth 0, shards node-tests to 2 with shard-1 ffmpeg, excludes park .bin, and restores git-files in godot-full", () => {
  assert.doesNotMatch(workflow, /fetch-depth:\s*0\b/);
  const lintJob = jobBlock("lint");
  assert.match(lintJob, /!\/sketches\/core-loop\/assets\/park\/\*\*\/\*\.bin/);
  const nodeJob = jobBlock("node-tests");
  assert.match(nodeJob, /name: Node unit tests \(\$\{\{ matrix\.shard \}\}\/2\)/);
  assert.match(nodeJob, /shard:\s*\[1,\s*2\]/);
  assert.match(nodeJob, /--label "node-tests-\$\{\{ matrix\.shard \}\}\/2"/);
  assert.match(nodeJob, /--shard "\$\{\{ matrix\.shard \}\}\/2"/);
  assert.match(nodeJob, /!\/sketches\/core-loop\/assets\/park\/\*\*\/\*\.bin/);
  assert.equal((nodeJob.match(/if:\s*matrix\.shard == 1/g) ?? []).length, 4);
  const liveJob = jobBlock("completeness-live");
  assert.match(liveJob, /fetch-depth:\s*1\b/);
  assert.doesNotMatch(liveJob, /fetch-depth:\s*2\b/);
  const fullJob = jobBlock("godot-full");
  assert.match(fullJob, /shard:\s*\[1,\s*2,.*16\]/);
  assert.match(fullJob, /--shard "\$\{\{ matrix\.shard \}\}\/16"/);
  assert.match(fullJob, /restore-keys:\s*\$\{\{ format\('\{0\}-git-files-v1-', runner\.os\) \}\}/);
  assert.match(fullJob, /GIT_ALTERNATE_OBJECT_DIRECTORIES:\s*\$\{\{ runner\.temp \}\}\/git-files/);
  assert.match(fullJob, /\.git\/objects\/info\/alternates/);
  assert.doesNotMatch(fullJob, /uses:\s*actions\/cache\/save@/);
  assert.match(jobBlock("godot-affected"), /-godot-import-v3-/);
  assert.match(fullJob, /-godot-import-v3-/);
  const setupGodot = readFileSync(
    new URL("../../.github/actions/setup-godot/action.yml", import.meta.url),
    "utf8",
  );
  assert.match(setupGodot, /import-stamp\.mjs check --restore-sidecars/);
});

test("pull_request runs never save apt-ffmpeg, node_modules, or git-files caches", () => {
  assert.deepEqual(prCacheSaveFaults(workflow), []);

  for (const [label, planted] of [
    [
      "combined actions/cache@ on node_modules",
      workflow.replace(
        "uses: actions/cache/restore@55cc8345863c7cc4c66a329aec7e433d2d1c52a9",
        "uses: actions/cache@55cc8345863c7cc4c66a329aec7e433d2d1c52a9",
      ),
    ],
    [
      "ungated node_modules save",
      workflow.replace(
        "if: (github.event_name == 'push' || github.event_name == 'workflow_dispatch') && steps.nm-cache.outputs.cache-hit != 'true'",
        "if: steps.nm-cache.outputs.cache-hit != 'true'",
      ),
    ],
    [
      "ungated apt-ffmpeg save",
      workflow.replace(
        "if: matrix.shard == 1 && (github.event_name == 'push' || github.event_name == 'workflow_dispatch') && steps.ffmpeg-cache.outputs.cache-hit != 'true'",
        "if: matrix.shard == 1 && steps.ffmpeg-cache.outputs.cache-hit != 'true'",
      ),
    ],
    [
      "ungated git-files save",
      workflow.replace(
        "if: github.event_name == 'push' && steps.git-files.outputs.cache-matched-key == '' && matrix.shard == 1",
        "if: steps.git-files.outputs.cache-matched-key == '' && matrix.shard == 1",
      ),
    ],
    [
      "unconditional packfile copy on PR miss",
      workflow.replace('elif [[ "$EVENT_NAME" == "push" ]]; then', "else"),
    ],
    [
      "noisy dpkg stdout",
      workflow.replace(
        'dpkg --force-unsafe-io --no-triggers -i "$DEB_DIR"/*.deb >/dev/null',
        'dpkg --force-unsafe-io --no-triggers -i "$DEB_DIR"/*.deb',
      ),
    ],
  ]) {
    assert.notEqual(planted, workflow, `planted fault did not mutate workflow: ${label}`);
    assert.ok(prCacheSaveFaults(planted).length > 0, `expected fault to be caught: ${label}`);
  }
});
