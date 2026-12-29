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
  scanRuleN5,
  scanRuleN6Source,
  scanRuleN7Source,
  scanRuleN8Source,
} from "./check-node-arch.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";

test("live repository passes checkNodeArch Rules N1 through N7 with zero findings", () => {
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

test("Rule N5 catches undeclared process.env reads", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "check-node-arch-n5-"));
  try {
    mkdirSync(path.join(tmp, "scripts"), { recursive: true });
    writeFileSync(
      path.join(tmp, "scripts", "tool.mjs"),
      "export const ok = process.env.GODOT_BIN;\nexport const t = process.env.UNREGISTERED_SCRIPT_VAR;\n",
    );
    const findings = scanRuleN5(tmp, ["scripts/tool.mjs"]);
    assert.equal(findings.length, 1);
    assert.ok(
      findings.some((f) => f.token === "UNREGISTERED_SCRIPT_VAR" && f.file === "scripts/tool.mjs"),
    );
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
  const hits = scanRuleN6Source(bad, "scripts/planted.test.mjs");
  assert.equal(hits.length, 1);
  assert.equal(hits[0].rule, "N6");

  const clean = [
    'import { mkdtempSync, rmSync } from "node:fs";',
    'const dir = mkdtempSync("/tmp/planted-");',
    "try { console.log(dir); } finally { rmSync(dir, { recursive: true, force: true }); }",
  ].join("\n");
  assert.deepEqual(scanRuleN6Source(clean, "scripts/planted.test.mjs"), []);
  assert.deepEqual(scanRuleN6Source(bad, "scripts/non-test.mjs"), []);

  const tmp = mkdtempSync(path.join(os.tmpdir(), "check-node-arch-n6-"));
  try {
    mkdirSync(path.join(tmp, "scripts"), { recursive: true });
    writeFileSync(path.join(tmp, "scripts", "clean.test.mjs"), clean + "\n");
    writeFileSync(path.join(tmp, "scripts", "leaking.test.mjs"), bad + "\n");
    const { findings } = checkNodeArch(tmp, { rules: ["N6"] });
    assert.deepEqual(
      findings.map((f) => [f.rule, f.file, f.token]),
      [["N6", "scripts/leaking.test.mjs", "mkdtempSync"]],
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

test("Rule N8 names a script that gives the game a private folder and never removes it", () => {
  const leaves = [
    'import { godotStateEnv } from "./lib/godot-runtime.mjs";',
    "const env = godotStateEnv(dir);",
  ].join("\n");
  assert.deepEqual(
    scanRuleN8Source(leaves, "scripts/planted.mjs").map((f) => [f.rule, f.line, f.token]),
    [["N8", 2, "godotStateEnv"]],
  );
  for (const cleaner of ["claimState(dir);", "settleState(dir);", "rmSync(dir);"])
    assert.deepEqual(scanRuleN8Source(`${leaves}\n${cleaner}`, "scripts/planted.mjs"), []);
  assert.equal(scanRuleN8Source(`${leaves}\n// settleState(dir)`, "scripts/planted.mjs").length, 1);
  assert.deepEqual(scanRuleN8Source(leaves.split("\n")[0], "scripts/planted.mjs"), []);
  assert.deepEqual(scanRuleN8Source(leaves, "scripts/planted.test.mjs"), []);
  assert.deepEqual(
    scanRuleN8Source(leaves, "scripts/planted.mjs", new Map([["scripts/planted.mjs", "why"]])),
    [],
  );
});

test("single-lex checkNodeArch matches standalone N2/N3/N5/N8 with comments before regexes and inline comments", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "check-node-arch-parity-"));
  try {
    mkdirSync(path.join(tmp, "scripts"), { recursive: true });
    mkdirSync(path.join(tmp, "tests"), { recursive: true });
    writeFileSync(path.join(tmp, "package.json"), JSON.stringify({ scripts: { test: "" } }));

    const scriptSrc = [
      "const r =",
      "  // quirk: regex right after comment",
      "  /foo\\/bar'GODOT_BIN/g;",
      "const y = return /* prose */ /abc\\/def/g;",
      "const bad = process /* prose2 */ .env.UNREGISTERED_PARITY_VAR;",
      "env[/* quirk: xdg */ `XDG_${kind}_HOME`] = out;",
      "const state = godotStateEnv /* prose3 */ (dir);",
    ].join("\n");
    writeFileSync(path.join(tmp, "scripts", "quirky.mjs"), scriptSrc + "\n");

    const helperSrc = [
      "export const bin = process.env.GODOT_BIN;",
      "export const state = godotStateEnv(dir);",
      "export const extra = process.env.UNREGISTERED_HELPER_VAR;",
      "// prose in tests helper",
    ].join("\n");
    writeFileSync(path.join(tmp, "tests", "helper.mjs"), helperSrc + "\n");

    const { findings } = checkNodeArch(tmp, { rules: ["N2", "N3", "N5", "N8"] });
    const standalone = [
      ...scanRuleN2Source(scriptSrc + "\n", "scripts/quirky.mjs"),
      ...scanRuleN3Source(scriptSrc + "\n", "scripts/quirky.mjs"),
      ...scanRuleN3Source(helperSrc + "\n", "tests/helper.mjs"),
      ...scanRuleN5(tmp, ["scripts/quirky.mjs", "tests/helper.mjs"]),
      ...scanRuleN8Source(scriptSrc + "\n", "scripts/quirky.mjs"),
    ];

    assert.deepEqual(findings, standalone);
    assert.deepEqual(
      findings.map((f) => [f.rule, f.file, f.line, f.token]),
      [
        ["N2", "scripts/quirky.mjs", 6, "XDG_${...}_HOME"],
        ["N3", "scripts/quirky.mjs", 4, "/* prose */"],
        ["N3", "scripts/quirky.mjs", 5, "/* prose2 */"],
        ["N3", "scripts/quirky.mjs", 6, "/* quirk: xdg */"],
        ["N3", "scripts/quirky.mjs", 7, "/* prose3 */"],
        ["N3", "tests/helper.mjs", 4, "// prose in tests helper"],
        ["N5", "scripts/quirky.mjs", 5, "UNREGISTERED_PARITY_VAR"],
        ["N5", "tests/helper.mjs", 3, "UNREGISTERED_HELPER_VAR"],
        ["N8", "scripts/quirky.mjs", 7, "godotStateEnv"],
      ],
    );
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});
