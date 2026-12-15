import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  GODOT_RUNTIME_OWNERS,
  checkNodeArch,
  formatNodeArchFindings,
  scanRuleN2Source,
  scanRuleN3Source,
  scanRuleN4Source,
  scanRuleN5,
  scanRuleN6Source,
  scanRuleN7Source,
} from "./check-node-arch.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";

test("live repository passes checkNodeArch Rules N1 through N5 with zero findings", () => {
  const { findings, checkedFiles } = checkNodeArch(REPO_ROOT);
  assert.equal(
    findings.length,
    0,
    `Unexpected Node architecture findings:\n${formatNodeArchFindings(findings)}`,
  );
  assert.ok(checkedFiles >= 180, `Expected >=180 JS/MJS files, got ${checkedFiles}`);
});

test("Rule N2 allows canonical owners and human-facing diagnostic strings", () => {
  for (const owner of GODOT_RUNTIME_OWNERS) {
    assert.deepEqual(
      scanRuleN2Source('export const x = process.env.GODOT_BIN ?? env["XDG_DATA_HOME"];', owner),
      [],
    );
  }
  const prose = [
    'throw new Error("set GODOT_BIN to Godot 4.7.2 or install Godot 4.7.2");',
    "console.error(`XDG_DATA_HOME would be outside ${root}; set $GODOT_BIN`);",
    "const msg = `XDG_${label} check failed`;",
  ].join("\n");
  assert.deepEqual(scanRuleN2Source(prose, "scripts/some-tool.mjs"), []);
});

test("Rule N2 catches property, destructuring, object-key, string-key, and dynamic XDG env bypasses", () => {
  const bad = [
    "const a = process.env.GODOT_BIN;",
    "const b = env?.XDG_DATA_HOME;",
    "const { GODOT_BIN } = env;",
    "const next = { ...env, XDG_DATA_HOME: dir };",
    'const c = env["GODOT_BIN"];',
    "const d = Reflect.get(env, 'XDG_DATA_HOME');",
    "env[`XDG_${kind}_HOME`] = out;",
  ].join("\n");
  const findings = scanRuleN2Source(bad, "scripts/rogue.mjs");
  assert.equal(findings.length, 7);
  assert.deepEqual(
    findings.map((f) => [f.rule, f.line, f.token]),
    [
      ["N2", 1, "GODOT_BIN"],
      ["N2", 2, "XDG_DATA_HOME"],
      ["N2", 3, "GODOT_BIN"],
      ["N2", 4, "XDG_DATA_HOME"],
      ["N2", 5, "GODOT_BIN"],
      ["N2", 6, "XDG_DATA_HOME"],
      ["N2", 7, "XDG_${...}_HOME"],
    ],
  );
});

test("Rule N3 allows pragmas, quirks, regexes, and URLs while catching prose comments", () => {
  const allowed = [
    "// lint: allow-rule",
    "// oxlint-disable-next-line no-console",
    "// quirk: macOS ignores XDG_DATA_HOME",
    'const url = "https://example.test/a/b";',
    "const re = /^public\\//;",
  ].join("\n");
  assert.deepEqual(scanRuleN3Source(allowed, "scripts/clean.mjs"), []);

  const bad = ["const x = 1;", "// narrative comment explaining x", "/* block comment */"].join(
    "\n",
  );
  const findings = scanRuleN3Source(bad, "scripts/noisy.mjs");
  assert.deepEqual(
    findings.map((f) => [f.rule, f.line]),
    [
      ["N3", 2],
      ["N3", 3],
    ],
  );
});

test("Rule N4 blocks cross-proof/server/sketch imports and enforces Orchard DAG layering", () => {
  assert.deepEqual(
    scanRuleN4Source(
      'import { sim } from "./simulation.js";\nimport { m } from "./models.js";',
      "src/orchard/scene.js",
    ),
    [],
  );
  assert.deepEqual(scanRuleN4Source('import { x } from "./campaign.js";', "src/game.js"), []);

  assert.equal(
    scanRuleN4Source('import { x } from "./orchard/simulation.js";', "src/main.js").length,
    1,
  );
  assert.equal(
    scanRuleN4Source('import { x } from "../game.js";', "src/orchard/scene.js").length,
    1,
  );
  assert.equal(
    scanRuleN4Source('import { x } from "../src/game.js";', "server/index.js").length,
    1,
  );
  assert.equal(
    scanRuleN4Source('import { x } from "../sketches/core-loop/foo.js";', "src/main.js").length,
    1,
  );
  assert.equal(
    scanRuleN4Source('import { x } from "./scene.js";', "src/orchard/simulation.js").length,
    1,
  );
  assert.equal(
    scanRuleN4Source('import { x } from "./main.js";', "src/orchard/scene.js").length,
    1,
  );
  assert.equal(
    scanRuleN4Source('const p = import("./models.js");', "src/orchard/simulation.js").length,
    1,
  );
});

test("Rule N5 catches undeclared process.env reads and .env.example parity drift", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "check-node-arch-n5-"));
  try {
    mkdirSync(path.join(tmp, "server"), { recursive: true });
    mkdirSync(path.join(tmp, "scripts"), { recursive: true });
    writeFileSync(path.join(tmp, ".env.example"), "PORT=8787\nEXTRA_KEY=1\n");
    writeFileSync(
      path.join(tmp, "server", "index.js"),
      "export const p = process.env.PORT ?? process.env.MYSTERY_SERVER;\n",
    );
    writeFileSync(
      path.join(tmp, "scripts", "tool.mjs"),
      "export const t = process.env.UNREGISTERED_SCRIPT_VAR;\n",
    );
    const findings = scanRuleN5(tmp, ["server/index.js", "scripts/tool.mjs"]);
    assert.ok(findings.some((f) => f.token === "EXTRA_KEY" && f.file === ".env.example"));
    assert.ok(findings.some((f) => f.token === "MYSTERY_SERVER" && f.file === "server/index.js"));
    assert.ok(
      findings.some((f) => f.token === "UNREGISTERED_SCRIPT_VAR" && f.file === "scripts/tool.mjs"),
    );
    assert.ok(findings.some((f) => f.token === "HOST" && f.file === ".env.example"));
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("checkNodeArch flags orphaned tests (N1) and unallowlisted runtime env reads (N2) in a fixture repo", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "check-node-arch-"));
  try {
    mkdirSync(path.join(tmp, "scripts", "lib"), { recursive: true });
    mkdirSync(path.join(tmp, "scripts", "nested"), { recursive: true });
    writeFileSync(
      path.join(tmp, "package.json"),
      JSON.stringify({ scripts: { test: "node --test scripts/*.test.mjs" } }),
    );
    writeFileSync(path.join(tmp, "scripts", "ok.test.mjs"), "export default 1;\n");
    writeFileSync(path.join(tmp, "scripts", "nested", "orphan.test.mjs"), "export default 2;\n");
    writeFileSync(
      path.join(tmp, "scripts", "lib", "godot-runtime.mjs"),
      "export const bin = process.env.GODOT_BIN;\n",
    );
    writeFileSync(
      path.join(tmp, "scripts", "leak.mjs"),
      "export const data = process.env.XDG_DATA_HOME;\n",
    );

    const { findings } = checkNodeArch(tmp, { rules: ["N1", "N2"] });
    assert.deepEqual(
      findings.map((f) => [f.rule, f.file, f.line]),
      [
        ["N1", "scripts/nested/orphan.test.mjs", 1],
        ["N2", "scripts/leak.mjs", 1],
      ],
    );
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("Rule N6 flags Node tests calling mkdtemp/mkdtempSync without finally cleanup", () => {
  const bad = [
    'import { mkdtempSync } from "node:fs";',
    'const dir = mkdtempSync("/tmp/planted-");',
  ].join("\n");
  const hits = scanRuleN6Source(bad, "scripts/planted.test.mjs", new Set());
  assert.equal(hits.length, 1);
  assert.equal(hits[0].rule, "N6");

  const clean = [
    'import { mkdtempSync, rmSync } from "node:fs";',
    'const dir = mkdtempSync("/tmp/planted-");',
    "try { console.log(dir); } finally { rmSync(dir, { recursive: true, force: true }); }",
  ].join("\n");
  assert.deepEqual(scanRuleN6Source(clean, "scripts/planted.test.mjs", new Set()), []);
  assert.deepEqual(scanRuleN6Source(bad, "scripts/non-test.mjs", new Set()), []);

  const stillOffendingBaselined = scanRuleN6Source(
    bad,
    "scripts/legacy.test.mjs",
    new Set(["scripts/legacy.test.mjs"]),
  );
  assert.deepEqual(stillOffendingBaselined, []);

  const staleFixed = scanRuleN6Source(
    clean,
    "scripts/legacy.test.mjs",
    new Set(["scripts/legacy.test.mjs"]),
  );
  assert.equal(staleFixed.length, 1);
  assert.equal(staleFixed[0].rule, "N6");
  assert.equal(staleFixed[0].token, "N6_TEMP_CLEANUP_BASELINE");
  assert.match(staleFixed[0].detail, /stale N6_TEMP_CLEANUP_BASELINE entry/);

  const tmp = mkdtempSync(path.join(os.tmpdir(), "check-node-arch-n6-stale-"));
  try {
    mkdirSync(path.join(tmp, "scripts"), { recursive: true });
    writeFileSync(path.join(tmp, "scripts", "fixed.test.mjs"), clean + "\n");
    writeFileSync(path.join(tmp, "scripts", "still-bad.test.mjs"), bad + "\n");
    const { findings } = checkNodeArch(tmp, {
      rules: ["N6"],
      n6Baseline: new Set([
        "scripts/fixed.test.mjs",
        "scripts/still-bad.test.mjs",
        "scripts/removed.test.mjs",
      ]),
    });
    assert.deepEqual(
      findings.map((f) => [f.rule, f.file, f.token]),
      [
        ["N6", "scripts/fixed.test.mjs", "N6_TEMP_CLEANUP_BASELINE"],
        ["N6", "scripts/removed.test.mjs", "N6_TEMP_CLEANUP_BASELINE"],
      ],
    );
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("Rule N7 bans pkill -f in scripts/.agents and hardcoded cycles.device CPU in tools/blender", () => {
  const badShell = "pkill -f godot\n";
  assert.equal(scanRuleN7Source(badShell, "scripts/planted.sh").length, 1);
  assert.equal(scanRuleN7Source(badShell, ".agents/hooks/other.mjs").length, 1);
  assert.deepEqual(scanRuleN7Source("pkill -9 godot\n", "scripts/planted.sh"), []);
  assert.deepEqual(scanRuleN7Source(badShell, "scripts/planted.test.mjs"), []);

  const badBlender = 'bpy.context.scene.cycles.device = "CPU"\n';
  const blenderHits = scanRuleN7Source(badBlender, "tools/blender/render.py");
  assert.equal(blenderHits.length, 1);
  assert.equal(blenderHits[0].rule, "N7");

  const goodBlender = 'bpy.context.scene.cycles.device = "GPU"\n# cycles.device = "CPU"\n';
  assert.deepEqual(scanRuleN7Source(goodBlender, "tools/blender/render.py"), []);
});
