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
} from "./check-node-arch.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";

test("live repository passes checkNodeArch Rules N1 and N2 with zero findings", () => {
  const { findings, checkedFiles } = checkNodeArch(REPO_ROOT);
  assert.equal(
    findings.length,
    0,
    `Unexpected Node architecture findings:\n${formatNodeArchFindings(findings)}`,
  );
  assert.ok(checkedFiles >= 60, `Expected >=60 non-test JS/MJS files, got ${checkedFiles}`);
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

    const { findings } = checkNodeArch(tmp);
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
