#!/usr/bin/env node

import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { discoverRepoTestFiles, resolveTestFiles } from "./ci/node-tests.mjs";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { ALL_ENV_KEYS } from "./lib/env-registry.mjs";
import { walkFiles } from "./lib/fs-walk.mjs";
import { lexJsLike } from "./token-diff.mjs";

export const GODOT_RUNTIME_OWNERS = new Set([
  "scripts/lib/godot-runtime.mjs",
  "scripts/godot-home.mjs",
]);

export const GODOT_ENV_KEYS = new Set(["GODOT_BIN", "XDG_DATA_HOME"]);

const ARCH_CHECKER_SELF = "scripts/check-node-arch.mjs";
const ENV_REGISTRY_PATH = "scripts/lib/env-registry.mjs";
const ALL_RULES = ["N1", "N2", "N3", "N5", "N6", "N7"];

const N7_PKILL_EXCLUDED = new Set(["scripts/check-node-arch.mjs", ".agents/hooks/safety-gate.mjs"]);
const N7_SCRIPT_EXTENSIONS = new Set([".js", ".mjs", ".cjs", ".sh", ".py"]);
const N7_PKILL_F_RE = /\bpkill\b[^\n;|&]*\s-[a-zA-Z0-9]*f\b/;
const N7_BLENDER_CPU_RE = /\bcycles\.device\s*=\s*["']CPU["']/;

const NON_TEST_SCAN_DIRS = [
  "scripts",
  "tools",
  "project-guide/handoff/sitting-kit",
  ".agents/hooks",
];

const ALL_JS_SCAN_DIRS = [
  "scripts",
  "tests",
  "tools",
  "project-guide/handoff/sitting-kit",
  ".agents/hooks",
];

const JS_EXTENSIONS = new Set([".js", ".mjs", ".cjs"]);
const SKIP_DIRS = new Set([".git", "node_modules", "dist", "artifacts", "fixtures", "legacy"]);

const ALLOWED_COMMENT_RE = /^\/\/\s*(?:oxlint-disable(?:-[a-z-]+)?\b|quirk:)/;

function isTestFileName(name) {
  return name.endsWith(".test.js") || name.endsWith(".test.mjs") || name.endsWith(".test.cjs");
}

function unquoteLiteral(raw) {
  if (!raw || raw.length < 2) return null;
  const first = raw[0];
  const last = raw[raw.length - 1];
  if ((first === '"' || first === "'" || first === "`") && first === last) {
    return raw.slice(1, -1);
  }
  return null;
}

function collectJsFiles(root, dirs, { excludeTests = false } = {}) {
  const out = [];
  for (const entry of readdirSync(root, { withFileTypes: true }).sort((a, b) =>
    a.name < b.name ? -1 : a.name > b.name ? 1 : 0,
  )) {
    if (!entry.isFile()) continue;
    if (!JS_EXTENSIONS.has(path.extname(entry.name))) continue;
    if (excludeTests && isTestFileName(entry.name)) continue;
    out.push(entry.name);
  }
  for (const relDir of dirs) {
    const absDir = path.join(root, relDir);
    if (!existsSync(absDir)) continue;
    for (const entry of walkFiles(absDir, {
      baseDir: root,
      extensions: JS_EXTENSIONS,
      skipDir: (_rel, name) => SKIP_DIRS.has(name),
    })) {
      if (!excludeTests || !isTestFileName(entry.rel)) out.push(entry.rel);
    }
  }
  return [...new Set(out)].sort();
}

export function collectNonTestJsFiles(root = REPO_ROOT) {
  return collectJsFiles(root, NON_TEST_SCAN_DIRS, { excludeTests: true });
}

export function collectAllJsFiles(root = REPO_ROOT) {
  return collectJsFiles(root, ALL_JS_SCAN_DIRS, { excludeTests: false });
}

export function scanRuleN2Source(source, relPath) {
  const normalized = relPath.split(path.sep).join("/");
  if (GODOT_RUNTIME_OWNERS.has(normalized) || normalized === ARCH_CHECKER_SELF) return [];
  const tokens = lexJsLike(source);
  const findings = [];
  for (let i = 0; i < tokens.length; i++) {
    const tok = tokens[i];
    if (tok.kind === "IDENT" && GODOT_ENV_KEYS.has(tok.value)) {
      findings.push({
        rule: "N2",
        file: normalized,
        line: tok.line,
        token: tok.value,
        detail: `direct ${tok.value} identifier outside scripts/lib/godot-runtime.mjs and scripts/godot-home.mjs`,
      });
      continue;
    }
    if (tok.kind === "STRING") {
      if (normalized === ENV_REGISTRY_PATH) continue;
      const inner = unquoteLiteral(tok.value);
      if (inner && GODOT_ENV_KEYS.has(inner)) {
        findings.push({
          rule: "N2",
          file: normalized,
          line: tok.line,
          token: inner,
          detail: `direct ${JSON.stringify(inner)} key literal outside scripts/lib/godot-runtime.mjs and scripts/godot-home.mjs`,
        });
      }
      continue;
    }
    if (
      tok.kind === "TEMPLATE_HEAD" &&
      /^`XDG_\$\{$/.test(tok.value) &&
      tokens[i - 1]?.kind === "OP" &&
      tokens[i - 1]?.value === "["
    ) {
      findings.push({
        rule: "N2",
        file: normalized,
        line: tok.line,
        token: "XDG_${...}_HOME",
        detail:
          "dynamic XDG_* computed env key outside scripts/lib/godot-runtime.mjs and scripts/godot-home.mjs",
      });
    }
  }
  return findings;
}

export function scanRuleN3Source(source, relPath) {
  const normalized = relPath.split(path.sep).join("/");
  const tokens = lexJsLike(source, { emitComments: true });
  const findings = [];
  for (const tok of tokens) {
    if (tok.kind !== "COMMENT") continue;
    if (ALLOWED_COMMENT_RE.test(tok.value)) continue;
    findings.push({
      rule: "N3",
      file: normalized,
      line: tok.line,
      token: tok.value.slice(0, 60).replace(/\n/g, " "),
      detail:
        "non-pragma prose comment violates /no-comments (only // lint:, // oxlint-disable*, or // quirk: allowed)",
    });
  }
  return findings;
}

export function extractProcessEnvReads(source) {
  const tokens = lexJsLike(source);
  const reads = [];
  for (let i = 0; i + 4 < tokens.length; i++) {
    if (
      tokens[i].kind === "IDENT" &&
      tokens[i].value === "process" &&
      tokens[i + 1].kind === "OP" &&
      tokens[i + 1].value === "." &&
      tokens[i + 2].kind === "IDENT" &&
      tokens[i + 2].value === "env"
    ) {
      const op = tokens[i + 3];
      const next = tokens[i + 4];
      if ((op.value === "." || op.value === "?.") && next.kind === "IDENT") {
        reads.push({ line: next.line, key: next.value });
      } else if (op.value === "[" && next.kind === "STRING") {
        const key = unquoteLiteral(next.value);
        if (key) reads.push({ line: next.line, key });
      }
    }
  }
  return reads;
}

export function scanRuleN5(root = REPO_ROOT, files = collectAllJsFiles(root)) {
  const findings = [];
  for (const relPath of files) {
    const source = readFileSync(path.join(root, relPath), "utf8");
    for (const { line, key } of extractProcessEnvReads(source)) {
      if (!ALL_ENV_KEYS.has(key)) {
        findings.push({
          rule: "N5",
          file: relPath,
          line,
          token: key,
          detail: `undeclared process.env.${key} read (register in scripts/lib/env-registry.mjs)`,
        });
      }
    }
  }
  return findings;
}

export function scanRuleN6Source(source, relPath) {
  const normalized = relPath.split(path.sep).join("/");
  if (!isTestFileName(normalized)) return [];
  const mkdtempMatch = /\bmkdtemp(?:Sync)?\s*\(/.exec(source);
  const offends = Boolean(mkdtempMatch) && !/\bfinally\s*\{/.test(source);
  if (!offends) return [];
  const line = source.slice(0, mkdtempMatch.index).split("\n").length;
  return [
    {
      rule: "N6",
      file: normalized,
      line,
      token: mkdtempMatch[0].replace(/\s*\($/, ""),
      detail: "Node test calls mkdtemp/mkdtempSync without a finally block to clean up temp dirs",
    },
  ];
}

export function scanRuleN6(root = REPO_ROOT, files = collectAllJsFiles(root)) {
  const findings = [];
  for (const relPath of files) {
    if (!isTestFileName(relPath)) continue;
    const source = readFileSync(path.join(root, relPath), "utf8");
    findings.push(...scanRuleN6Source(source, relPath));
  }
  return findings;
}

export function scanRuleN7Source(source, relPath) {
  const normalized = relPath.split(path.sep).join("/");
  const findings = [];
  if (
    (normalized.startsWith("scripts/") || normalized.startsWith(".agents/")) &&
    !N7_PKILL_EXCLUDED.has(normalized) &&
    !isTestFileName(normalized)
  ) {
    const lines = source.split("\n");
    for (let i = 0; i < lines.length; i++) {
      if (N7_PKILL_F_RE.test(lines[i])) {
        findings.push({
          rule: "N7",
          file: normalized,
          line: i + 1,
          token: "pkill -f",
          detail: "pkill -f is banned in scripts/ and .agents/ (can kill unrelated processes)",
        });
      }
    }
  }
  if (normalized.startsWith("tools/blender/") && normalized.endsWith(".py")) {
    const lines = source.split("\n");
    for (let i = 0; i < lines.length; i++) {
      const code = lines[i].replace(/#.*$/, "");
      if (N7_BLENDER_CPU_RE.test(code)) {
        findings.push({
          rule: "N7",
          file: normalized,
          line: i + 1,
          token: 'cycles.device = "CPU"',
          detail:
            'hardcoded cycles.device = "CPU" is banned in tools/blender/**/*.py; configure GPU/device dynamically',
        });
      }
    }
  }
  return findings;
}

export function scanRuleN7(root = REPO_ROOT) {
  const findings = [];
  for (const relDir of ["scripts", ".agents"]) {
    const absDir = path.join(root, relDir);
    if (!existsSync(absDir)) continue;
    for (const entry of walkFiles(absDir, {
      baseDir: root,
      extensions: N7_SCRIPT_EXTENSIONS,
      skipDir: (_rel, name) => SKIP_DIRS.has(name),
    })) {
      const source = readFileSync(path.join(root, entry.rel), "utf8");
      findings.push(...scanRuleN7Source(source, entry.rel));
    }
  }
  const blenderDir = path.join(root, "tools", "blender");
  if (existsSync(blenderDir)) {
    for (const entry of walkFiles(blenderDir, {
      baseDir: root,
      extensions: new Set([".py"]),
      skipDir: (_rel, name) => SKIP_DIRS.has(name),
    })) {
      const source = readFileSync(path.join(root, entry.rel), "utf8");
      findings.push(...scanRuleN7Source(source, entry.rel));
    }
  }
  return findings;
}

export function checkNodeArch(root = REPO_ROOT, { rules = ALL_RULES } = {}) {
  const ruleSet = new Set(rules);
  const findings = [];
  const allJsFiles = collectAllJsFiles(root);
  const nonTestJsFiles = collectNonTestJsFiles(root);

  if (ruleSet.has("N1")) {
    const pkg = JSON.parse(readFileSync(path.join(root, "package.json"), "utf8"));
    const registered = resolveTestFiles(String(pkg.scripts?.test ?? ""), root);
    const registeredSet = new Set(registered);
    for (const file of registered) {
      if (!existsSync(path.join(root, file))) {
        findings.push({
          rule: "N1",
          file: "package.json",
          line: 1,
          token: file,
          detail: `package.json#scripts.test entry does not exist: ${file}`,
        });
      }
    }
    for (const discovered of discoverRepoTestFiles(root)) {
      if (!registeredSet.has(discovered)) {
        findings.push({
          rule: "N1",
          file: discovered,
          line: 1,
          token: discovered,
          detail: "orphaned Node test file not matched by package.json#scripts.test",
        });
      }
    }
  }

  if (ruleSet.has("N2")) {
    for (const relPath of nonTestJsFiles) {
      const source = readFileSync(path.join(root, relPath), "utf8");
      findings.push(...scanRuleN2Source(source, relPath));
    }
  }

  if (ruleSet.has("N3")) {
    for (const relPath of allJsFiles) {
      const source = readFileSync(path.join(root, relPath), "utf8");
      findings.push(...scanRuleN3Source(source, relPath));
    }
  }

  if (ruleSet.has("N5")) {
    findings.push(...scanRuleN5(root, allJsFiles));
  }

  if (ruleSet.has("N6")) {
    findings.push(...scanRuleN6(root, allJsFiles));
  }

  if (ruleSet.has("N7")) {
    findings.push(...scanRuleN7(root));
  }

  return { findings, checkedFiles: allJsFiles.length };
}

export function formatNodeArchFindings(findings) {
  return findings.map((f) => `[${f.rule}] ${f.file}:${f.line} — ${f.detail}`).join("\n");
}

if (isMain(import.meta.url)) {
  const { values } = parseCliArgs(process.argv.slice(2), { values: ["root"] });
  const root = path.resolve(values.root ?? REPO_ROOT);
  const { findings, checkedFiles } = checkNodeArch(root);
  if (findings.length > 0) {
    console.error(`check-node-arch failed (${findings.length} finding(s)):`);
    console.error(formatNodeArchFindings(findings));
    process.exitCode = 1;
  } else {
    console.log(
      `Node architecture checks passed: ${checkedFiles} JS/MJS files (N1, N2, N3, N5, N6, N7).`,
    );
  }
}
