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
  const names = jobBlock("long-tests");
  assert.match(
    names,
    /&& !\(github\.base_ref == 'main' && startsWith\(github\.head_ref, 'stage\/'\)\)/,
  );
  // quirk: the shares of a pull request start only behind the job that is skipped for a promotion.
  assert.match(
    jobBlock("godot-affected"),
    /\(github\.event_name == 'pull_request' && needs\.lint\.result == 'success' && needs\.long-tests\.result == 'success'\)/,
  );
});

test("godot-affected still runs on ordinary pull requests and pushes", () => {
  assert.match(
    jobBlock("long-tests"),
    /if: >-\n\s+github\.event_name == 'pull_request'\n\s+&& needs\.changes\.outputs\.godot == 'true'/,
  );
  const job = jobBlock("godot-affected");
  assert.match(job, /needs\.changes\.outputs\.godot == 'true'/);
  assert.match(
    job,
    /&& \(github\.event_name == 'push'\n\s+\|\| \(github\.event_name == 'pull_request'/,
  );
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
  assert.ok(tightErrors.some((msg) => /timeout 900s < budget 1320s \+ 180s/.test(msg)));
});

function cacheOnlyPushProblems(job) {
  const problems = [];
  const name = job.match(/^ {4}name: (.*)$/m)?.[1] ?? "";
  if (!/^\$\{\{ github\.event_name == 'push' && '[^']*\(no tests\)' \|\| /.test(name))
    problems.push("a push that only fills the caches has to say so in its name");
  const step = job.split(/\n {6}- /).find((text) => text.includes("scripts/sketch-fast.mjs")) ?? "";
  if (!step.includes("\n        if: github.event_name == 'pull_request'\n"))
    problems.push("the affected tests have to run on every pull request, and only there");
  return problems;
}

test("a push fills the caches under a name that says no tests ran, and the merge queue runs godot-full", () => {
  const job = jobBlock("godot-affected");
  assert.deepEqual(cacheOnlyPushProblems(job), []);
  assert.deepEqual(cacheOnlyPushProblems(job.replace("(no tests)", "tests")), [
    "a push that only fills the caches has to say so in its name",
  ]);
  assert.deepEqual(
    cacheOnlyPushProblems(
      job.replace(
        "Run affected Godot tests\n        if: github.event_name == 'pull_request'",
        "Run affected Godot tests\n        if: github.event_name == 'push'",
      ),
    ),
    ["the affected tests have to run on every pull request, and only there"],
  );
  assert.match(jobBlock("godot-full"), /github\.event_name == 'merge_group'/);
});

test("workflow concurrency isolates pushes by run_id and godot-affected wires CI speed flags", () => {
  assert.match(
    workflow,
    /group: ci-\$\{\{ github\.workflow \}\}-\$\{\{ github\.event_name == 'pull_request' && format\('pr-\{0\}', github\.event\.pull_request\.number\) \|\| github\.event_name == 'workflow_dispatch' && inputs\.full_suite && 'full-suite' \|\| github\.run_id \}\}/,
  );
  const job = jobBlock("godot-affected");
  assert.match(
    job,
    /fromJson\(github\.event_name == 'push' && '\[1\]' \|\| needs\.changes\.outputs\.godot_matrix\)/,
  );
  assert.match(job, /--width "\$PLAN_WIDTH"/);
  assert.match(job, /--ci-godot-only/);
  assert.doesNotMatch(job, /--no-base-check/);
  assert.match(job, /--shard "\$\{MATRIX_SHARD\}\/\$\{GODOT_SHARDS\}"/);
  assert.match(job, /uses: actions\/cache\/restore@55cc8345863c7cc4c66a329aec7e433d2d1c52a9/);
  assert.match(job, /uses: actions\/cache\/save@55cc8345863c7cc4c66a329aec7e433d2d1c52a9/);
});

test("ci workflow avoids fetch-depth 0, shards node-tests to 2 with shard-1 ffmpeg, and shards godot-full to 12", () => {
  assert.doesNotMatch(workflow, /fetch-depth:\s*0\b/);
  const nodeJob = jobBlock("node-tests");
  assert.match(nodeJob, /shard:\s*\[1,\s*2\]/);
  assert.match(nodeJob, /--shard "\$\{\{ matrix\.shard \}\}\/2"/);
  assert.equal((nodeJob.match(/if:\s*matrix\.shard == 1/g) ?? []).length, 3);
  const fullJob = jobBlock("godot-full");
  assert.match(fullJob, /shard:\s*\[1,\s*2,.*12\]/);
  assert.match(fullJob, /--shard "\$\{\{ matrix\.shard \}\}\/12"/);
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

function jobBlockFrom(text, name) {
  const start = text.indexOf(`\n  ${name}:\n`);
  if (start < 0) return null;
  const rest = text.slice(start + 1);
  const next = rest.slice(1).search(/\n {2}[a-z][a-z0-9-]*:\n/);
  return next < 0 ? rest : rest.slice(0, next + 1);
}

function lintGuardProblems(text) {
  const problems = [];
  const lintJob = jobBlockFrom(text, "lint");
  if (!lintJob) return ["missing lint job"];
  const allEventChecks = [
    [
      "check:doubles",
      "node scripts/ci/check-budget.mjs --label check:doubles --budget 5 -- node scripts/double-keys.mjs",
    ],
    [
      "asked-constants",
      "node scripts/ci/check-budget.mjs --label asked-constants --budget 5 -- node scripts/asked-names.mjs --constants",
    ],
    [
      "sketch:ui-audit",
      "node scripts/ci/check-budget.mjs --label sketch:ui-audit --budget 5 -- node scripts/ui-audit.mjs",
    ],
    [
      "sketch:lint, first half",
      'node scripts/ci/check-budget.mjs --label sketch:lint-1 --budget 5 -- node --min-semi-space-size=64 scripts/sketch-lint.mjs --sketch core-loop --skip-model-check --skip-unused-names --first-half "$RUNNER_TEMP/lint-half"',
    ],
    [
      "sketch:lint, second half",
      'node scripts/ci/check-budget.mjs --label sketch:lint-2 --budget 5 -- node --min-semi-space-size=64 scripts/sketch-lint.mjs --sketch core-loop --skip-model-check --skip-unused-names --second-half "$RUNNER_TEMP/lint-half"',
    ],
    [
      "unused-names",
      "node scripts/ci/check-budget.mjs --label unused-names --budget 5 -- node scripts/unused-names.mjs",
    ],
    [
      "known-failing",
      "node scripts/ci/check-budget.mjs --label known-failing --budget 5 -- node scripts/known-failing.mjs --promotion",
    ],
  ];
  for (const [label, cmd] of allEventChecks) {
    if (!lintJob.includes(cmd)) problems.push(`lint missing ${label}`);
  }
  const prBlockMatch = lintJob.match(
    /if \[\[ "\$EVENT_NAME" == "pull_request" \]\]; then([\s\S]*?)fi/,
  );
  if (!prBlockMatch) {
    problems.push("lint missing pull_request guard block");
  } else {
    const prBlock = prBlockMatch[1];
    if (
      !prBlock.includes(
        'node scripts/ci/check-budget.mjs --label asked-names --budget 5 -- node scripts/asked-names.mjs --base "$PR_BASE_SHA"',
      )
    ) {
      problems.push("lint missing PR asked-names check");
    }
    if (
      !prBlock.includes(
        'node scripts/ci/check-budget.mjs --label gone-names --budget 5 -- node scripts/gone-names.mjs --base "$PR_BASE_SHA" --pr',
      )
    ) {
      problems.push("lint missing PR gone-names --pr check");
    }
    if (!prBlock.includes('scripts/ci/size-limits.mjs --base "$PR_BASE_SHA" --may-fetch')) {
      problems.push("lint missing PR size-limits check");
    }
  }
  if (lintJob.includes("deep-sweep.mjs")) {
    problems.push("lint must not wire advisory deep-sweep.mjs");
  }
  return problems;
}

function modelCheckProblems(text) {
  const problems = [];
  const changesJob = jobBlockFrom(text, "changes");
  if (!changesJob?.includes("models: ${{ steps.select.outputs.models }}")) {
    problems.push("changes missing models output");
  }
  const job = jobBlockFrom(text, "model-check");
  if (!job) return [...problems, "missing model-check job"];
  if (!/needs:\s*changes\b/.test(job)) problems.push("model-check must depend on changes");
  if (!job.includes("if: needs.changes.outputs.models == 'true'")) {
    problems.push("model-check missing conditional models output guard");
  }
  if (
    !job.includes(
      "node scripts/ci/check-budget.mjs --label model-check --budget 120 -- node scripts/model-check.mjs --no-cache",
    )
  ) {
    problems.push("model-check missing budgeted --no-cache run");
  }
  for (const required of [
    "sketches/core-loop/assets/models",
    "sketches/core-loop/assets/registry.json",
    "sketches/core-loop/src/presentation/spillway_scenery.gd",
    "sketches/core-loop/src/presentation/dig_scenery.gd",
    "sketches/core-loop/src/world/enemy_camp_bodies.gd",
  ]) {
    if (!job.includes(required)) problems.push(`model-check checkout missing ${required}`);
  }
  return problems;
}

function godotReadyProblems(text) {
  const problems = [];
  const job = jobBlockFrom(text, "godot-ready");
  if (!job) return ["missing godot-ready job"];
  if (
    !job.includes(
      "if: needs.changes.outputs.ready == 'true' && (github.event_name == 'pull_request' || (github.event_name == 'push' && github.ref == 'refs/heads/t3/trunk'))",
    )
  ) {
    problems.push("godot-ready must run on pull_request and push to refs/heads/t3/trunk");
  }
  if (!job.includes("BEFORE_SHA: ${{ github.event.before }}")) {
    problems.push("godot-ready missing BEFORE_SHA push base resolution");
  }
  if (!job.includes("0000000000000000000000000000000000000000")) {
    problems.push("godot-ready missing all-zero BEFORE_SHA fallback guard");
  }
  if (!job.includes("clean-on-push-miss: false")) {
    problems.push("godot-ready must set clean-on-push-miss: false");
  }
  if (job.includes("Save Godot import cache")) {
    problems.push("godot-ready must not duplicate Save Godot import cache");
  }
  if (!job.includes('node scripts/ready.mjs --full --base "$READY_BASE_SHA"')) {
    problems.push("godot-ready must pass $READY_BASE_SHA to ready.mjs");
  }
  return problems;
}

test("Tier 1 CI guards in lint, model-check and godot-ready hold and catch planted faults", () => {
  assert.deepEqual(lintGuardProblems(workflow), []);
  assert.deepEqual(modelCheckProblems(workflow), []);
  assert.deepEqual(godotReadyProblems(workflow), []);

  assert.ok(
    lintGuardProblems(workflow.replace(" --pr\n", "\n")).includes(
      "lint missing PR gone-names --pr check",
    ),
  );
  assert.ok(
    lintGuardProblems(workflow.replace("node scripts/ci/size-limits.mjs", "true")).includes(
      "lint missing PR size-limits check",
    ),
  );
  assert.ok(
    lintGuardProblems(workflow.replace("node scripts/double-keys.mjs", "true")).includes(
      "lint missing check:doubles",
    ),
  );
  assert.ok(
    lintGuardProblems(
      workflow.replace("node scripts/asked-names.mjs --constants", "true"),
    ).includes("lint missing asked-constants"),
  );
  assert.ok(
    lintGuardProblems(workflow.replace("node scripts/ui-audit.mjs", "true")).includes(
      "lint missing sketch:ui-audit",
    ),
  );
  assert.ok(
    lintGuardProblems(
      workflow.replace("node scripts/known-failing.mjs --promotion", "true"),
    ).includes("lint missing known-failing"),
  );
  assert.ok(
    lintGuardProblems(
      workflow.replace("--budget 5 -- node scripts/unused-names.mjs", "--budget 5 -- true"),
    ).includes("lint missing unused-names"),
    "sketch:lint leaves these names out here, so nothing else would look",
  );
  assert.ok(
    lintGuardProblems(
      workflow.replace(
        'node scripts/ci/check-budget.mjs --label asked-names --budget 5 -- node scripts/asked-names.mjs --base "$PR_BASE_SHA"\n',
        "",
      ),
    ).includes("lint missing PR asked-names check"),
  );

  assert.ok(
    modelCheckProblems(
      workflow.replace("node scripts/model-check.mjs --no-cache", "true"),
    ).includes("model-check missing budgeted --no-cache run"),
  );

  assert.ok(
    godotReadyProblems(
      workflow.replace("clean-on-push-miss: false", "clean-on-push-miss: true"),
    ).includes("godot-ready must set clean-on-push-miss: false"),
  );
  assert.ok(
    godotReadyProblems(
      workflow.replace(
        'node scripts/ready.mjs --full --base "$READY_BASE_SHA"',
        'node scripts/ready.mjs --full --base "$PR_BASE_SHA"',
      ),
    ).includes("godot-ready must pass $READY_BASE_SHA to ready.mjs"),
  );
  assert.ok(
    godotReadyProblems(
      workflow.replace(
        "|| (github.event_name == 'push' && github.ref == 'refs/heads/t3/trunk')",
        "",
      ),
    ).includes("godot-ready must run on pull_request and push to refs/heads/t3/trunk"),
  );
});

function pullBaseProblems(text) {
  const problems = [];
  if (!/^  PR_BASE_SHA: HEAD\^1$/m.test(text)) {
    problems.push("the workflow must set PR_BASE_SHA to HEAD^1 for every job");
  }
  if (/^ {3,}PR_BASE_SHA:/m.test(text)) problems.push("a job or step sets its own PR_BASE_SHA");
  if (/\$\{\{[^}]*pull_request\.base\.sha/.test(text)) {
    problems.push("pull_request.base.sha can be days old: compare with HEAD^1");
  }
  for (const name of ["lint", "node-tests", "godot-ready", "godot-affected"]) {
    const job = jobBlockFrom(text, name) ?? "";
    if (!job.includes("$PR_BASE_SHA")) problems.push(`${name} compares with nothing`);
    if (!/fetch-depth: 2\b/.test(job)) problems.push(`${name} needs fetch-depth: 2 to have HEAD^1`);
    // quirk: at a pull request's own head, HEAD^1 is only its last commit but one, and most of the change goes unseen.
    if (/^ +ref:/m.test(job)) problems.push(`${name} must check out the merge GitHub made`);
  }
  return problems;
}

test("a pull request is compared with today's trunk, so nobody else's change counts as its own", () => {
  assert.deepEqual(pullBaseProblems(workflow), []);
  const oldBase = "PR_BASE_SHA: ${{ github.event.pull_request.base.sha }}";
  assert.equal(pullBaseProblems(workflow.replace("PR_BASE_SHA: HEAD^1", oldBase)).length, 2);
  assert.ok(
    pullBaseProblems(
      workflow.replace("EVENT_NAME: ${{ github.event_name }}", `$&\n          ${oldBase}`),
    ).includes("a job or step sets its own PR_BASE_SHA"),
  );
  assert.ok(
    pullBaseProblems(workflow.replaceAll("fetch-depth: 2", "fetch-depth: 1")).includes(
      "lint needs fetch-depth: 2 to have HEAD^1",
    ),
  );
  assert.ok(
    pullBaseProblems(
      workflow.replaceAll("fetch-depth: 2", "fetch-depth: 2\n          ref: some-head"),
    ).includes("godot-affected must check out the merge GitHub made"),
  );
});
