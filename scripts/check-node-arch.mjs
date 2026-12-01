#!/usr/bin/env node

import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { discoverRepoTestFiles, resolveTestFiles } from "./ci/node-tests.mjs";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { walkFiles } from "./lib/fs-walk.mjs";
import { lexJsLike } from "./token-diff.mjs";

export const GODOT_RUNTIME_OWNERS = new Set([
  "scripts/lib/godot-runtime.mjs",
  "scripts/godot-home.mjs",
]);

export const GODOT_ENV_KEYS = new Set(["GODOT_BIN", "XDG_DATA_HOME"]);

const SCAN_ROOT_DIRS = [
  "scripts",
  "server",
  "src",
  "tools",
  "project-guide/handoff/sitting-kit",
  ".agents/hooks",
];

const JS_EXTENSIONS = new Set([".js", ".mjs", ".cjs"]);
const SKIP_DIRS = new Set([".git", "node_modules", "dist", "artifacts", "fixtures", "legacy"]);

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

export function collectNonTestJsFiles(root = REPO_ROOT) {
  const out = [];
  for (const entry of readdirSync(root, { withFileTypes: true }).sort((a, b) =>
    a.name < b.name ? -1 : a.name > b.name ? 1 : 0,
  )) {
    if (!entry.isFile()) continue;
    if (!JS_EXTENSIONS.has(path.extname(entry.name)) || isTestFileName(entry.name)) continue;
    out.push(entry.name);
  }
  for (const relDir of SCAN_ROOT_DIRS) {
    const absDir = path.join(root, relDir);
    if (!existsSync(absDir)) continue;
    for (const entry of walkFiles(absDir, {
      baseDir: root,
      extensions: JS_EXTENSIONS,
      skipDir: (_rel, name) => SKIP_DIRS.has(name),
    })) {
      if (!isTestFileName(entry.rel)) out.push(entry.rel);
    }
  }
  return out.sort();
}

const ARCH_CHECKER_SELF = "scripts/check-node-arch.mjs";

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

export function checkNodeArch(root = REPO_ROOT, { rules = ["N1", "N2"] } = {}) {
  const ruleSet = new Set(rules);
  const findings = [];
  let checkedFiles = 0;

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
    const files = collectNonTestJsFiles(root);
    checkedFiles = files.length;
    for (const relPath of files) {
      const source = readFileSync(path.join(root, relPath), "utf8");
      findings.push(...scanRuleN2Source(source, relPath));
    }
  }

  return { findings, checkedFiles };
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
    console.log(`Node architecture checks passed: ${checkedFiles} non-test JS/MJS files (N1, N2).`);
  }
}
