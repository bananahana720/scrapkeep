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
  scanRuleN9Source,
  scanRuleN10,
  scanRuleN10Source,
  scanRuleN11Source,
} from "./check-node-arch.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";

test("live repository passes checkNodeArch Rules N1 through N11 with zero findings", () => {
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

test("Rule N9a catches unchecked spawnSync calls and allows checked or passed results", () => {
  const bad = [
    "function f() {",
    '  spawnSync("git", ["status"]);',
    '  const out = spawnSync("git", ["status"]).stdout;',
    '  const r = spawnSync("git", ["status"]);',
    "  console.log(r.stdout);",
    '  const { stdout } = spawnSync("git", ["status"]);',
    "  return [out, stdout];",
    "}",
  ].join("\n");
  const hits = scanRuleN9Source(bad, "scripts/planted.mjs");
  assert.deepEqual(
    hits.map((f) => [f.rule, f.line]),
    [
      ["N9", 2],
      ["N9", 3],
      ["N9", 4],
      ["N9", 6],
    ],
  );

  const clean = [
    "function ok(checkRun) {",
    '  const a = spawnSync("git", ["status"]);',
    '  if (a.error || a.status !== 0) throw new Error("bad");',
    '  const { status, stdout } = spawnSync("git", ["status"]);',
    '  if (status !== 0) return "";',
    '  const c = spawnSync("git", ["status"]);',
    "  checkRun(c);",
    '  if (spawnSync("git", ["status"]).status === 0) return stdout;',
    '  const m = this.cp.spawnSync("git", ["status"]);',
    "  if (m.status !== 0) throw new Error(m.stderr);",
    '  const b = spawnSync("git", ["status"])["status"];',
    '  return spawnSync("git", ["status"]);',
    "}",
  ].join("\n");
  assert.deepEqual(scanRuleN9Source(clean, "scripts/clean.mjs"), []);
  assert.deepEqual(scanRuleN9Source(bad, "scripts/planted.test.mjs"), []);
});

test("Rule N9a closes shadowing, destructuring alias/default, bracket, paren, and short-circuit bypasses", () => {
  const bypasses = [
    [
      "shadowed by inner function param",
      'function outer() { const r = spawnSync("git", ["status"]); use(r.stdout); function inner(r) { return r.status; } }',
    ],
    [
      "shadowed by nested block const",
      'function outer(c) { const r = spawnSync("git", ["status"]); if (c) { const r = other(); if (r.status) throw 1; } }',
    ],
    [
      "shadowed by arrow param",
      'function outer(list) { const r = spawnSync("git", ["status"]); list.map((r) => r.status); }',
    ],
    [
      "shadowed by bare arrow param",
      'function outer(list) { const r = spawnSync("git", ["status"]); list.map(r => r.status); }',
    ],
    [
      "destructuring alias named status",
      'function f() { const { stdout: status } = spawnSync("git", ["status"]); return status; }',
    ],
    [
      "destructuring default referencing error",
      'function f(fallback) { const { stdout = fallback.error } = spawnSync("git", ["status"]); return stdout; }',
    ],
    [
      "direct bracket stdout read",
      'function f() { return spawnSync("git", ["status"])["stdout"]; }',
    ],
    [
      "parenthesized direct stdout read",
      'function f() { return (spawnSync("git", ["status"])).stdout; }',
    ],
    ["parenthesized discard", 'function f() { (spawnSync("git", ["status"])); }'],
    [
      "statement-level short-circuit discard",
      'function f(cond) { cond && spawnSync("git", ["status"]); }',
    ],
    [
      "shadowed by braced for-of loop",
      'function outer(items) { const r = spawnSync("git", ["status"]); for (const r of items) { if (r.status) throw 1; } return r.stdout; }',
    ],
    [
      "shadowed by unbraced for-of loop",
      'function outer(items) { const r = spawnSync("git", ["status"]); for (const r of items) if (r.status) throw 1; return r.stdout; }',
    ],
    [
      "shadowed by for-in loop",
      'function outer(obj) { const r = spawnSync("git", ["status"]); for (let r in obj) { if (r.status) throw 1; } return r.stdout; }',
    ],
    [
      "shadowed by C-style for loop header",
      'function outer(next) { const r = spawnSync("git", ["status"]); for (let r = next(); r.status === 0; r = next()) { use(r); } return r.stdout; }',
    ],
    [
      "shadowed by multi-declarator C-style for loop header",
      'function outer() { const r = spawnSync("git", ["status"]); for (let i = 0, r = 0; i < 3; i++) { if (r.status) throw 1; } return r.stdout; }',
    ],
    [
      "statement-level ternary discard",
      'function f(cond) { cond ? spawnSync("git", ["a"]) : spawnSync("git", ["b"]); }',
    ],
  ];
  for (const [label, src] of bypasses) {
    const hits = scanRuleN9Source(src, "scripts/planted.mjs");
    assert.ok(hits.length >= 1, `${label}: expected N9 finding, got []`);
  }
  const cleanAfterFor = [
    'function f(items) { const r = spawnSync("git", ["status"]); for (const r of items) use(r); if (r.status !== 0) throw 1; }',
    'function g(c) { const r = spawnSync("git", ["status"]); if (c) { for (const item of r) use(item); if (r.status !== 0) throw 1; } }',
    'function h(retry) { const r = spawnSync("git", ["status"]); for (let i = 0; r.status !== 0 && i < 3; i++) { retry(); } }',
    'function j() { const r = spawnSync("git", ["status"]); for (let i = 0; i < r.stdout.length; i++) { if (r.status !== 0) throw new Error("fail"); } }',
    'function k() { const r = spawnSync("git", ["status"]); for (const { line = "" } of [r]) { if (r.status !== 0) throw new Error("fail"); } }',
    'function m() { const r = spawnSync("git", ["status"]); for (const [key = ""] of Object.entries(r)) { if (r.status !== 0) throw new Error("fail"); } }',
    'function n() { const r = spawnSync("git", ["status"]); for (const { a: { b = "" } = {} } of [r]) { if (r.status !== 0) throw new Error("fail"); } }',
  ].join("\n");
  assert.deepEqual(scanRuleN9Source(cleanAfterFor, "scripts/clean.mjs"), []);
});

test("Rule N9b catches detached spawn before SIGTERM/SIGINT handler (pre-8f1f9fd6c regression)", () => {
  const preFix = [
    "function runDrawn() {",
    '  const child = spawn("godot", [], { detached: true });',
    '  process.on("SIGTERM", onSignal);',
    "  return child;",
    "}",
  ].join("\n");
  assert.deepEqual(
    scanRuleN9Source(preFix, "scripts/gate/display-run.mjs").map((f) => [f.rule, f.line]),
    [["N9", 2]],
  );

  const postFix = [
    "function runDrawn() {",
    '  process.on("SIGINT", onSignal);',
    '  process.on("SIGTERM", onSignal);',
    '  const child = spawn("godot", [], { detached: true });',
    "  return child;",
    "}",
  ].join("\n");
  assert.deepEqual(scanRuleN9Source(postFix, "scripts/gate/display-run.mjs"), []);
});

test("Rule N10 catches empty catches and unguarded top-level await with strict downward ratchet", () => {
  const bad = [
    "function f() { try { work(); } catch {} }",
    "function g() { try { work(); } catch (e) {} }",
    "await boot();",
  ].join("\n");
  assert.deepEqual(
    scanRuleN10Source(bad, "scripts/planted.mjs").map((f) => [f.rule, f.kind, f.line]),
    [
      ["N10", "empty-catch", 1],
      ["N10", "empty-catch", 2],
      ["N10", "top-level-await", 3],
    ],
  );

  const bypasses = [
    [
      ".function property does not mark next block as fn",
      "const t = meta.function;\nif (ok) { await leaked(); }\n",
      "top-level-await",
    ],
    [
      "ASI single-stmt main guard ends at newline",
      "if (isMain(import.meta.url)) await main()\nawait leaked()\n",
      "top-level-await",
    ],
    [
      "concise arrow bounded by newline",
      "const fn = (v) => v + 1\nawait leaked()\n",
      "top-level-await",
    ],
    [
      "concise arrow bounded by comma declarator",
      "const fn = (v) => v + 1, res = await leaked();\n",
      "top-level-await",
    ],
    [
      "negated !isMain is not a main guard",
      "if (!isMain(import.meta.url)) { await leaked(); }\n",
      "top-level-await",
    ],
    [
      "compound negated ok && !isMain(import.meta.url) is not a main guard",
      "if (ok && !isMain(import.meta.url)) { await leaked(); }\n",
      "top-level-await",
    ],
    [
      "compound parenthesized negated ok && !(isMain(import.meta.url)) is not a main guard",
      "if (ok && !(isMain(import.meta.url))) { await leaked(); }\n",
      "top-level-await",
    ],
    [
      "semicolon-only catch is empty",
      "function f() { try { work(); } catch (e) { ; } }\n",
      "empty-catch",
    ],
    [
      "pragma-only catch is empty",
      "function f() { try { work(); } catch (e) { // lint: ignore\n} }\n",
      "empty-catch",
    ],
  ];
  for (const [label, src, expectedKind] of bypasses) {
    const hits = scanRuleN10Source(src, "scripts/planted.mjs");
    assert.ok(
      hits.some((f) => f.kind === expectedKind),
      `${label}: expected ${expectedKind}, got ${JSON.stringify(hits)}`,
    );
  }

  const clean = [
    "function ok() { try { work(); } catch (e) { console.error(e); } }",
    "const fn1 = async (dir) => ({ ...(await measure(dir)) });",
    'const obj = { async "bands-B"(step) { await step(); } };',
    "const fn2 = async () => arr.push(await next());",
    "const fn3 = async (v) =>\n  await fetch(v);",
    "const tmpl = `${1 + 2}`;",
    "if (isMain(import.meta.url)) await main();",
    "if (isMain(import.meta.url))\n  await main();",
    "if (isMain(import.meta.url)) { await main(); }",
    "if (ok && isMain(import.meta.url)) { await main(); }",
  ].join("\n");
  assert.deepEqual(scanRuleN10Source(clean, "scripts/clean.mjs"), []);

  const tmp = mkdtempSync(path.join(os.tmpdir(), "check-node-arch-n10-"));
  try {
    mkdirSync(path.join(tmp, "scripts"), { recursive: true });
    writeFileSync(path.join(tmp, "scripts", "a.mjs"), "function f() { try { x(); } catch {} }\n");
    assert.deepEqual(
      scanRuleN10(tmp, ["scripts/a.mjs"], {
        emptyCatchBaseline: { "scripts/a.mjs": 1 },
        tlaBaseline: {},
      }),
      [],
    );
    const raised = scanRuleN10(tmp, ["scripts/a.mjs"], {
      emptyCatchBaseline: {},
      tlaBaseline: {},
    });
    assert.equal(raised.length, 1);
    assert.match(raised[0].detail, /new empty catch/);
    const stale = scanRuleN10(tmp, ["scripts/a.mjs"], {
      emptyCatchBaseline: { "scripts/a.mjs": 2 },
      tlaBaseline: {},
    });
    assert.equal(stale.length, 1);
    assert.match(stale[0].detail, /dropped from 2 to 1/);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("Rule N11 bans hardcoded /home/<user> and /Users/<user> literals while allowing homedir, regexes, and exempt owners", () => {
  const bad = ['const a = "/home/alice/bin/godot";', "const b = `/Users/bob/${sub}/file`;"].join(
    "\n",
  );
  assert.deepEqual(
    scanRuleN11Source(bad, "scripts/planted.mjs").map((f) => [f.rule, f.line, f.token]),
    [
      ["N11", 1, "/home/alice"],
      ["N11", 2, "/Users/bob"],
    ],
  );

  const clean = [
    'const p = path.join(os.homedir(), ".local", "share");',
    'const r = "~/Projects/scrapkeep";',
    "const re = /\\/home\\/alice\\//;",
    'const msg = "avoid /home/ or /Users/ paths";',
  ].join("\n");
  assert.deepEqual(scanRuleN11Source(clean, "scripts/clean.mjs"), []);
  assert.deepEqual(scanRuleN11Source(bad, "scripts/lib/godot-runtime.mjs"), []);
  assert.deepEqual(scanRuleN11Source(bad, "scripts/planted.test.mjs"), []);
  assert.deepEqual(scanRuleN11Source(bad, "scripts/planted.test.ts"), []);
});

test("TypeScript .ts and .test.ts files are classified and scanned across rules", () => {
  assert.equal(scanRuleN6Source('const d = mkdtempSync("x");\n', "scripts/a.test.ts").length, 1);
  assert.deepEqual(
    scanRuleN6Source('const d = mkdtempSync("x"); try {} finally {}\n', "scripts/a.test.ts"),
    [],
  );
  assert.equal(scanRuleN2Source("const b = process.env.GODOT_BIN;\n", "scripts/a.ts").length, 1);
  assert.deepEqual(
    scanRuleN8Source('const env = godotStateEnv("/tmp/x");\n', "scripts/a.test.ts"),
    [],
  );
  assert.equal(scanRuleN3Source("// prose\nexport const x = 1;\n", "scripts/a.ts").length, 1);
  assert.deepEqual(
    scanRuleN3Source("// quirk: reason\nexport const x: number = 1;\n", "scripts/a.ts"),
    [],
  );
  const tmp = mkdtempSync(path.join(os.tmpdir(), "check-node-arch-ts-"));
  try {
    mkdirSync(path.join(tmp, "scripts"), { recursive: true });
    writeFileSync(
      path.join(tmp, "scripts", "bad.ts"),
      'const b = process.env.GODOT_BIN;\nexecSync("pkill -f godot");\n',
    );
    writeFileSync(
      path.join(tmp, "package.json"),
      JSON.stringify({ scripts: { test: "node --test scripts/*.test.ts" } }),
    );
    writeFileSync(
      path.join(tmp, "scripts", "ok.test.ts"),
      'const b = process.env.GODOT_BIN;\nconst d = mkdtempSync("x");\n',
    );
    const { findings } = checkNodeArch(tmp);
    const rules = new Set(findings.map((f) => `${f.rule}:${f.file}`));
    assert.ok(rules.has("N2:scripts/bad.ts"), formatNodeArchFindings(findings));
    assert.ok(!rules.has("N2:scripts/ok.test.ts"), formatNodeArchFindings(findings));
    assert.ok(rules.has("N7:scripts/bad.ts"), formatNodeArchFindings(findings));
    assert.ok(rules.has("N6:scripts/ok.test.ts"), formatNodeArchFindings(findings));
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("Rule N9 handles TypeScript typed LHS bindings on spawnSync", () => {
  const checkedSimple = [
    'import { spawnSync } from "node:child_process";',
    "const raw: MyRes = spawnSync('echo', ['hi']);",
    "if (raw.status !== 0) throw new Error('fail');",
  ].join("\n");
  assert.deepEqual(scanRuleN9Source(checkedSimple, "scripts/a.ts"), []);

  const uncheckedGeneric = [
    'import { spawnSync } from "node:child_process";',
    "const raw: Readonly<SpawnSyncReturns<string>> = spawnSync('echo', ['hi']);",
    "console.log(raw.stdout);",
  ].join("\n");
  assert.deepEqual(
    scanRuleN9Source(uncheckedGeneric, "scripts/a.ts").map((f) => [f.rule, f.token]),
    [["N9", "raw"]],
  );

  const uncheckedDestructured = [
    'import { spawnSync } from "node:child_process";',
    "const { stdout }: SpawnSyncReturns<string> = spawnSync('echo', ['hi']);",
    "console.log(stdout);",
  ].join("\n");
  assert.deepEqual(
    scanRuleN9Source(uncheckedDestructured, "scripts/a.ts").map((f) => [f.rule, f.token]),
    [["N9", "spawnSync"]],
  );

  const checkedInlineObjType = [
    'import { spawnSync } from "node:child_process";',
    "const raw: { status: number | null; stdout: string } = spawnSync('echo', ['hi']);",
    "if (raw.status !== 0) throw new Error('fail');",
  ].join("\n");
  assert.deepEqual(scanRuleN9Source(checkedInlineObjType, "scripts/a.ts"), []);
});

test("Rules N9 and N10 handle TypeScript return types with object braces and typed methods", () => {
  const cleanTsAsync = [
    "export async function runObj(): Promise<{ readonly ok: boolean }> {",
    "  return { ok: await work() };",
    "}",
    "export async function runUnion(): Promise<{ ok: true } | { ok: false }> {",
    "  return await work();",
    "}",
    "export async function runGeneric<T extends { id: string }>(x: T): Promise<Readonly<{ item: T }>> {",
    "  return { item: await load(x) };",
    "}",
    "class Worker {",
    "  async run(): Promise<void> {",
    "    await work();",
    "  }",
    "  async fetch<T>(): Promise<{ readonly data: T }> {",
    "    return { data: await get() };",
    "  }",
    "}",
    "const obj = {",
    "  async step(): Promise<boolean> {",
    "    return await next();",
    "  },",
    "};",
  ].join("\n");
  assert.deepEqual(scanRuleN10Source(cleanTsAsync, "scripts/a.ts"), []);

  const badTopLevelAwait = [
    "export async function run(): Promise<{ ok: boolean }> {",
    "  return { ok: true };",
    "}",
    "await work();",
  ].join("\n");
  assert.deepEqual(
    scanRuleN10Source(badTopLevelAwait, "scripts/a.ts").map((f) => [f.rule, f.kind, f.line]),
    [["N10", "top-level-await", 4]],
  );

  const badDetachedInTypedMethod = [
    'import { spawn } from "node:child_process";',
    "class Runner {",
    "  launch(): { readonly pid: number } {",
    "    const c = spawn('x', [], { detached: true });",
    "    process.on('SIGTERM', () => c.kill());",
    "    return { pid: c.pid ?? 0 };",
    "  }",
    "}",
  ].join("\n");
  assert.deepEqual(
    scanRuleN9Source(badDetachedInTypedMethod, "scripts/a.ts").map((f) => [f.rule, f.token]),
    [["N9", "spawn(detached)"]],
  );
});

test("Rule N9 flags unchecked spawnSync even when TypeScript typed parameters shadow the variable", () => {
  const shadowedCases = [
    [
      "typed arrow with return type",
      [
        'import { spawnSync, type SpawnSyncReturns } from "node:child_process";',
        'const r: SpawnSyncReturns<string> = spawnSync("echo", ["hi"]);',
        "const fn = (r: { status: number }): number => r.status;",
        "console.log(r.stdout, fn({ status: 0 }));",
      ].join("\n"),
    ],
    [
      "typed arrow without return type",
      [
        'import { spawnSync, type SpawnSyncReturns } from "node:child_process";',
        'const r: SpawnSyncReturns<string> = spawnSync("echo", ["hi"]);',
        "const fn = (r: { status: number }) => r.status;",
        "console.log(r.stdout, fn({ status: 0 }));",
      ].join("\n"),
    ],
    [
      "typed function parameter",
      [
        'import { spawnSync } from "node:child_process";',
        'const r = spawnSync("echo", ["hi"]);',
        "function check(r: { status: number }): number { return r.status; }",
        "console.log(r.stdout, check({ status: 0 }));",
      ].join("\n"),
    ],
    [
      "generic typed function parameter",
      [
        'import { spawnSync } from "node:child_process";',
        'const r = spawnSync("echo", ["hi"]);',
        "function check<T extends { status: number }>(r: T): number { return r.status; }",
        "console.log(r.stdout, check({ status: 0 }));",
      ].join("\n"),
    ],
    [
      "typed function with inline object return type",
      [
        'import { spawnSync } from "node:child_process";',
        'const r = spawnSync("echo", ["hi"]);',
        "function check(r: { status: number }): { ok: number } { return { ok: r.status }; }",
        "console.log(r.stdout, check({ status: 0 }));",
      ].join("\n"),
    ],
    [
      "typed class method with inline object return type",
      [
        'import { spawnSync } from "node:child_process";',
        'const r = spawnSync("echo", ["hi"]);',
        "class C { check<T extends { status: number }>(r: T): { ok: number } { return { ok: r.status }; } }",
        "console.log(r.stdout, new C().check({ status: 0 }));",
      ].join("\n"),
    ],
  ];
  for (const [label, src] of shadowedCases) {
    assert.deepEqual(
      scanRuleN9Source(src, "scripts/a.ts").map((f) => [f.rule, f.token]),
      [["N9", "r"]],
      label,
    );
  }

  const nonShadowingDestructure = [
    'import { spawnSync } from "node:child_process";',
    'const r = spawnSync("echo", ["hi"]);',
    "const fn = ({ r: alias }: { r: number }): number => alias + (r.status ?? 0);",
    "console.log(fn({ r: 1 }));",
  ].join("\n");
  assert.deepEqual(scanRuleN9Source(nonShadowingDestructure, "scripts/a.ts"), []);
});
