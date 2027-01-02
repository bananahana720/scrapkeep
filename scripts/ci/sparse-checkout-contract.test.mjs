import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";

const workflow = readFileSync(new URL("../../.github/workflows/ci.yml", import.meta.url), "utf8");

export function extractJobBlock(workflowText, jobName) {
  const start = workflowText.indexOf(`\n  ${jobName}:\n`);
  if (start < 0) return null;
  const rest = workflowText.slice(start + 1);
  const next = rest.slice(1).search(/\n {2}[a-z][a-z0-9-]*:\n/);
  return next < 0 ? rest : rest.slice(0, next + 1);
}

export function extractSparseRules(workflowText, jobName) {
  const job = extractJobBlock(workflowText, jobName);
  if (!job) throw new Error(`missing job ${jobName}`);
  if (!/sparse-checkout-cone-mode:\s*false\b/.test(job)) {
    throw new Error(`job ${jobName} must set sparse-checkout-cone-mode: false`);
  }
  const match = job.match(/\n( +)sparse-checkout: \|\n((?:\1 {2}.*\n)+)/);
  if (!match) throw new Error(`job ${jobName} missing sparse-checkout block`);
  return match[2]
    .split("\n")
    .map((line) => line.trim())
    .filter((line) => line.length > 0 && !line.startsWith("#"));
}

function escapeRegex(text) {
  return text.replace(/[.+^${}()|[\]\\]/g, "\\$&");
}

function globToPattern(glob) {
  let out = "";
  for (let i = 0; i < glob.length; i += 1) {
    if (glob.startsWith("**/", i)) {
      out += "(?:.*/)?";
      i += 2;
    } else if (glob.startsWith("**", i)) {
      out += ".*";
      i += 1;
    } else if (glob[i] === "*") {
      out += "[^/]*";
    } else if (glob[i] === "?") {
      out += "[^/]";
    } else {
      out += escapeRegex(glob[i]);
    }
  }
  return out;
}

function ruleMatches(rawRule, relPath) {
  const anchored = rawRule.startsWith("/");
  const body = anchored ? rawRule.slice(1) : rawRule;
  if (body.endsWith("/")) {
    const dir = body.slice(0, -1);
    if (anchored || dir.includes("/")) {
      const prefix = globToPattern(dir);
      return new RegExp(`^${prefix}(?:/.*)?$`).test(relPath);
    }
    const seg = globToPattern(dir);
    return new RegExp(`(?:^|/)${seg}(?:/.*)?$`).test(relPath);
  }
  const pat = globToPattern(body);
  if (anchored || body.includes("/")) {
    return new RegExp(`^${pat}(?:/.*)?$`).test(relPath);
  }
  return new RegExp(`(?:^|/)${pat}(?:/.*)?$`).test(relPath);
}

export function matchesSparseRules(rules, relPath) {
  let included = false;
  for (const raw of rules) {
    const line = raw.trim();
    if (!line || line.startsWith("#")) continue;
    const negated = line.startsWith("!");
    const rule = negated ? line.slice(1) : line;
    if (ruleMatches(rule, relPath)) {
      included = !negated;
    }
  }
  return included;
}

const CONTRACTS = {
  changes: {
    included: [
      "scripts/ci/affected.mjs",
      "scripts/ci/contract-packs.mjs",
      "scripts/lib/cli.mjs",
      "scripts/lib/cli.ts",
      "scripts/lib/git.mjs",
      "scripts/lib/git.ts",
    ],
    excluded: [
      "sketches/core-loop/assets/audio/sfx/test.wav",
      "sketches/core-loop/assets/models/park/props/dam/barrel.glb",
    ],
  },
  lint: {
    included: [
      "package.json",
      "package-lock.json",
      "AGENTS.md",
      "README.md",
      "docs/README.md",
      ".agents/hooks.json",
      ".agents/hooks/safety-gate.mjs",
      "scripts/sketch-lint.mjs",
      "scripts/check-python.ts",
      "scripts/ci/ruff.toml",
      "scripts/ci/tsconfig.json",
      "scripts/lib/cli.ts",
      "scripts/lib/git.ts",
      "scripts/lib/fs-walk.ts",
      "scripts/lib/exec.ts",
      "scripts/lib/godot-runtime.ts",
      "scripts/lib/run-state.ts",
      "scripts/lib/godot-runner.ts",
      "scripts/lib/shard.ts",
      "scripts/gate/formal-configs.ts",
      "scripts/double-keys.mjs",
      "scripts/asked-names.mjs",
      "scripts/gone-names.mjs",
      "scripts/ui-audit.mjs",
      "scripts/known-failing.mjs",
      "scripts/brief-check.mjs",
      "project-guide/handoff/UI-FINDINGS.tsv",
      "project-guide/handoff/KNOWN-FAILING.tsv",
      "project-guide/handoff/sitting-kit/serve.mjs",
      "sketches/core-loop/project.godot",
      "sketches/core-loop/export_presets.cfg",
      "sketches/core-loop/src/game.gd",
      "sketches/core-loop/tests/unit_suite_test.gd",
      "sketches/core-loop/tools/test_batch_driver.gd",
      "sketches/core-loop/design-v3/ui-audit/principles.json",
      "sketches/core-loop/design-v3/sound/briefs/take-brindles-bolero.json",
      "sketches/core-loop/assets/registry.json",
      "sketches/core-loop/assets/park/park_crown/bake.json",
      "sketches/core-loop/assets/models/park/anchor_basalt_a.glb",
      "sketches/core-loop/assets/models/park/liner_bench2_camp_lane.glb",
      "sketches/core-loop/assets/models/park/props/dam/manifest.json",
      "sketches/core-loop/assets/models/bosses/boss_mind_base_MindCastWear.png.import",
      "sketches/core-loop/assets/textures/pbr/nb3_ancient_enamel_ceramic_normal.png.import",
      "sketches/core-loop/assets/textures/surfaces/foundry_ah.webp.import",
      "sketches/core-loop/addons/terrain_3d/src/asset_dock.gd",
      "sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so",
    ],
    excluded: [
      "sketches/core-loop/assets/textures/pbr/nb3_ancient_enamel_ceramic_normal.png",
      "sketches/core-loop/assets/textures/surfaces/foundry_ah.webp",
      "sketches/core-loop/assets/models/camp/bean_a.glb.import",
      "sketches/core-loop/assets/models/park/props/dam/barrel.glb",
      "sketches/core-loop/assets/audio/sfx/test.wav",
      "sketches/core-loop/assets/sky/sky.hdr",
      "sketches/core-loop/assets/fonts/font.ttf",
    ],
  },
  "node-tests": {
    included: [
      "package.json",
      "scripts/ci/node-tests.mjs",
      "scripts/ci/ruff.toml",
      "scripts/ci/tsconfig.json",
      "scripts/check-python.ts",
      "scripts/lib/cli.ts",
      "scripts/lib/git.ts",
      "scripts/lib/fs-walk.ts",
      "scripts/lib/exec.ts",
      "scripts/lib/godot-runtime.ts",
      "scripts/lib/run-state.ts",
      "scripts/lib/godot-runner.ts",
      "scripts/lib/shard.ts",
      "scripts/gate/formal-configs.ts",
      "tests/check-docs.test.js",
      ".agents/hooks/safety-gate.mjs",
      "project-guide/handoff/sitting-kit/serve.test.mjs",
      "project-guide/handoff/KNOWN-FAILING.tsv",
      "project-guide/handoff/UI-FINDINGS.tsv",
      "sketches/core-loop/assets/models/park/half_pipe_concrete.glb",
      "sketches/core-loop/assets/models/park/liner_weir_chute.glb",
      "sketches/core-loop/assets/models/park/props/dam/manifest.json",
      "sketches/core-loop/assets/textures/surfaces/foundry_ah.webp.import",
      "sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so",
    ],
    excluded: [
      "sketches/core-loop/assets/textures/pbr/nb3_ancient_enamel_ceramic_normal.png",
      "sketches/core-loop/assets/models/park/props/dam/barrel.glb",
      "sketches/core-loop/assets/audio/sfx/test.wav",
    ],
  },
  "model-check": {
    included: [
      "scripts/model-check.mjs",
      "scripts/model-check.baseline.json",
      "scripts/lib/cli.mjs",
      "scripts/lib/cli.ts",
      "scripts/lib/fs-walk.mjs",
      "scripts/lib/fs-walk.ts",
      "scripts/motion-assets.test.mjs",
      "scripts/motion-check.mjs",
      "scripts/motion-known.json",
      "scripts/motion-limits.json",
      "scripts/lib/glb-motion.mjs",
      "scripts/lib/motion-against.mjs",
      "scripts/lib/motion-measure.mjs",
      "scripts/lib/motion-rigs.mjs",
      "scripts/lib/say-red.mjs",
      "scripts/ci/check-budget.mjs",
      "sketches/core-loop/assets/registry.json",
      "sketches/core-loop/assets/models/park/props/dam/barrel.glb",
      "sketches/core-loop/assets/cosmetics/any.glb",
      "sketches/core-loop/src/presentation/spillway_scenery.gd",
      "sketches/core-loop/src/presentation/dig_scenery.gd",
      "sketches/core-loop/src/world/enemy_camp_bodies.gd",
    ],
    excluded: [
      "sketches/core-loop/assets/audio/sfx/test.wav",
      "sketches/core-loop/assets/textures/pbr/nb3_ancient_enamel_ceramic_normal.png",
    ],
  },
  "ci-gate": {
    included: ["scripts/ci/gate.mjs", "scripts/lib/cli.mjs", "scripts/lib/cli.ts"],
    excluded: ["sketches/core-loop/assets/audio/sfx/test.wav"],
  },
};

export function validateSparseCheckout(workflowText) {
  const violations = [];
  for (const [jobName, spec] of Object.entries(CONTRACTS)) {
    let rules;
    try {
      rules = extractSparseRules(workflowText, jobName);
    } catch (error) {
      violations.push(error.message);
      continue;
    }
    for (const rel of spec.included) {
      if (!matchesSparseRules(rules, rel)) {
        violations.push(`${jobName}: required path excluded by sparse-checkout: ${rel}`);
      }
    }
    for (const rel of spec.excluded) {
      if (matchesSparseRules(rules, rel)) {
        violations.push(`${jobName}: heavy binary path leaked into sparse-checkout: ${rel}`);
      }
    }
  }
  return violations;
}

test("ci.yml sparse-checkout blocks satisfy lint, node-tests and model-check path contracts", () => {
  assert.deepEqual(validateSparseCheckout(workflow), []);
});

const ROOT = path.resolve(import.meta.dirname, "../..");
const isFile = (rel) => existsSync(path.join(ROOT, rel)) && statSync(path.join(ROOT, rel)).isFile();
const PLACES = ["", "sketches/core-loop/", "scripts/", "scripts/lib/"];

// quirk: a file named in full is found; one whose name is put together from parts is not.
function filesReadBy(workflowText, jobName, read) {
  const runs = extractJobBlock(workflowText, jobName).matchAll(/\bscripts\/[\w./-]+\.mjs\b/g);
  const scripts = new Set([...runs].map(([file]) => file).filter(isFile));
  const files = new Set(scripts);
  for (const script of scripts) {
    const text = read(script);
    for (const [, to] of text.matchAll(/(?:\bfrom|\bimport)\s*\(?\s*["'](\.[^"']+)["']/g))
      scripts.add(path.posix.join(path.posix.dirname(script), to));
    for (const [, name] of text.matchAll(/["'`]([\w./-]+\.(?:gd|json|mjs|glb|tsv))["'`]/g))
      for (const place of PLACES)
        if (isFile(place + name)) files.add(path.posix.normalize(place + name));
  }
  return [...new Set([...files, ...scripts])].sort();
}

const unseenBy = (
  workflowText,
  jobName,
  read = (file) => readFileSync(path.join(ROOT, file), "utf8"),
) => {
  const rules = extractSparseRules(workflowText, jobName);
  return filesReadBy(workflowText, jobName, read).filter((rel) => !matchesSparseRules(rules, rel));
};

test("the model job checks out every file its scripts name, and one that is missing is caught here", () => {
  assert.deepEqual(unseenBy(workflow, "model-check"), []);
  for (const gone of [
    "sketches/core-loop/src/presentation/stoker_view.gd",
    "scripts/lib/say-red.mjs",
  ])
    assert.deepEqual(unseenBy(workflow.replace(`            /${gone}\n`, ""), "model-check"), [
      gone,
    ]);
});

test("the test that needs every model runs in the job that has them, and only the job without them skips it", () => {
  assert.match(
    extractJobBlock(workflow, "model-check"),
    /node --test scripts\/motion-assets\.test\.mjs/,
  );
  assert.doesNotMatch(extractJobBlock(workflow, "model-check"), /MODELS_IN_OTHER_JOB/);
  assert.equal(workflow.split("MODELS_IN_OTHER_JOB").length, 2);
  assert.match(extractJobBlock(workflow, "node-tests"), /MODELS_IN_OTHER_JOB: model-check/);
});

test("matchesSparseRules matches real git sparse-checkout check-rules --no-cone", (t) => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "sparse-contract-"));
  try {
    const init = spawnSync("git", ["init", "-q"], { cwd: tmp, encoding: "utf8" });
    assert.equal(init.status, 0, init.stderr);
    const probe = spawnSync("git", ["sparse-checkout", "check-rules", "-h"], {
      cwd: tmp,
      encoding: "utf8",
    });
    if (probe.status !== 0 && probe.status !== 129) {
      t.skip("git sparse-checkout check-rules unavailable");
      return;
    }

    for (const [jobName, spec] of Object.entries(CONTRACTS)) {
      const rules = extractSparseRules(workflow, jobName);
      const rulesFile = path.join(tmp, `${jobName}.rules`);
      writeFileSync(rulesFile, `${rules.join("\n")}\n`);
      const paths = [...spec.included, ...spec.excluded];
      const checked = spawnSync(
        "git",
        ["sparse-checkout", "check-rules", "--no-cone", "--rules-file", rulesFile],
        { cwd: tmp, input: `${paths.join("\n")}\n`, encoding: "utf8" },
      );
      assert.equal(checked.status, 0, checked.stderr);
      const gitMatched = new Set(checked.stdout.split("\n").filter(Boolean));
      for (const rel of paths) {
        assert.equal(
          matchesSparseRules(rules, rel),
          gitMatched.has(rel),
          `${jobName}: JS matcher diverged from git check-rules on ${rel}`,
        );
      }
    }
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("planted faults removing critical sparse-checkout rules are caught", () => {
  const faults = [
    [
      "lint",
      "/sketches/core-loop/assets/textures/**/*.import",
      /nb3_ancient_enamel_ceramic_normal\.png\.import/,
    ],
    [
      "lint",
      "/sketches/core-loop/assets/models/**/*.import",
      /boss_mind_base_MindCastWear\.png\.import/,
    ],
    ["lint", "!/sketches/core-loop/assets/models/**/*.glb.import", /bean_a\.glb\.import/],
    ["lint", "/sketches/core-loop/assets/models/park/anchor_*.glb", /anchor_basalt_a\.glb/],
    ["lint", "/sketches/core-loop/assets/models/park/liner_*.glb", /liner_bench2_camp_lane\.glb/],
    [
      "lint",
      "/sketches/core-loop/assets/models/park/props/*/manifest.json",
      /props\/dam\/manifest\.json/,
    ],
    ["lint", "/sketches/core-loop/addons/terrain_3d/src/", /asset_dock\.gd/],
    ["lint", "!/sketches/core-loop/assets/textures/", /nb3_ancient_enamel_ceramic_normal\.png/],
    [
      "node-tests",
      "/sketches/core-loop/assets/models/park/half_pipe_concrete.glb",
      /half_pipe_concrete\.glb/,
    ],
    ["node-tests", "/sketches/core-loop/assets/textures/**/*.import", /foundry_ah\.webp\.import/],
    ["model-check", "/sketches/core-loop/assets/models/", /barrel\.glb/],
  ];
  for (const [jobName, line, expectedPattern] of faults) {
    const job = extractJobBlock(workflow, jobName);
    assert.ok(job?.includes(line), `${jobName} should contain ${line}`);
    const mutatedJob = job.replace(`            ${line}\n`, "");
    const mutatedWorkflow = workflow.replace(job, mutatedJob);
    const violations = validateSparseCheckout(mutatedWorkflow);
    assert.ok(
      violations.some((msg) => msg.startsWith(`${jobName}:`) && expectedPattern.test(msg)),
      `expected violation for removing ${line} from ${jobName}; got ${JSON.stringify(violations)}`,
    );
  }
});

test("each job that proves a check does it once, and the sketch lint in the job with the files it reads", () => {
  for (const [job, half] of [
    ["lint", "lint"],
    ["node-tests", "node"],
    ["godot-affected", "godot"],
  ]) {
    const run = `run: node scripts/prove-check.mjs --${half} --base`;
    assert.equal(workflow.split(run).length, 2, half);
    assert.ok(extractJobBlock(workflow, job).includes(run), job);
  }
});
