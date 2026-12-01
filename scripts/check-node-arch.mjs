#!/usr/bin/env node

import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { discoverRepoTestFiles, resolveTestFiles } from "./ci/node-tests.mjs";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { ALL_ENV_KEYS, SERVER_ENV_KEYS, parseDotEnvKeys } from "./lib/env-registry.mjs";
import { walkFiles } from "./lib/fs-walk.mjs";
import { lexJsLike } from "./token-diff.mjs";

export const GODOT_RUNTIME_OWNERS = new Set([
  "scripts/lib/godot-runtime.mjs",
  "scripts/godot-home.mjs",
]);

export const GODOT_ENV_KEYS = new Set(["GODOT_BIN", "XDG_DATA_HOME"]);

export const ORCHARD_LAYER_ORDER = Object.freeze({
  "src/orchard/simulation.js": 0,
  "src/orchard/models.js": 1,
  "src/orchard/scene.js": 2,
  "src/orchard/main.js": 3,
});

const ARCH_CHECKER_SELF = "scripts/check-node-arch.mjs";
const ENV_REGISTRY_PATH = "scripts/lib/env-registry.mjs";
const ALL_RULES = ["N1", "N2", "N3", "N4", "N5"];

const NON_TEST_SCAN_DIRS = [
  "scripts",
  "server",
  "src",
  "tools",
  "project-guide/handoff/sitting-kit",
  ".agents/hooks",
];

const ALL_JS_SCAN_DIRS = [
  "src",
  "server",
  "scripts",
  "tests",
  "tools",
  "project-guide/handoff/sitting-kit",
  ".agents/hooks",
  ".agents/skills",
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

function extractImportSpecifiers(source) {
  const tokens = lexJsLike(source);
  const specifiers = [];
  for (let i = 0; i < tokens.length; i++) {
    const tok = tokens[i];
    if (tok.kind === "IDENT" && (tok.value === "import" || tok.value === "export")) {
      if (tok.value === "import" && tokens[i + 1]?.kind === "STRING") {
        const spec = unquoteLiteral(tokens[i + 1].value);
        if (spec) specifiers.push({ line: tok.line, spec });
        continue;
      }
      if (
        tok.value === "import" &&
        tokens[i + 1]?.kind === "OP" &&
        tokens[i + 1].value === "(" &&
        tokens[i + 2]?.kind === "STRING"
      ) {
        const spec = unquoteLiteral(tokens[i + 2].value);
        if (spec) specifiers.push({ line: tok.line, spec });
        continue;
      }
      for (let j = i + 1; j < tokens.length; j++) {
        if (tokens[j].kind === "OP" && tokens[j].value === ";") break;
        if (tokens[j].kind === "IDENT" && tokens[j].value === "from") {
          if (tokens[j + 1]?.kind === "STRING") {
            const spec = unquoteLiteral(tokens[j + 1].value);
            if (spec) specifiers.push({ line: tokens[j + 1].line, spec });
          }
          break;
        }
        if (
          j > i + 1 &&
          tokens[j].kind === "IDENT" &&
          (tokens[j].value === "import" || tokens[j].value === "export")
        ) {
          break;
        }
      }
    }
  }
  return specifiers;
}

function classifyWebBoundary(relPath) {
  if (relPath.startsWith("src/orchard/")) return "orchard";
  if (relPath.startsWith("src/")) return "yard";
  if (relPath.startsWith("server/")) return "server";
  if (relPath.startsWith("sketches/")) return "sketches";
  return "other";
}

export function scanRuleN4Source(source, relPath) {
  const normalized = relPath.split(path.sep).join("/");
  const sourceZone = classifyWebBoundary(normalized);
  if (sourceZone !== "yard" && sourceZone !== "orchard" && sourceZone !== "server") return [];
  const findings = [];
  for (const { line, spec } of extractImportSpecifiers(source)) {
    if (!spec.startsWith(".") && !spec.startsWith("/")) {
      if (spec.startsWith("sketches/")) {
        findings.push({
          rule: "N4",
          file: normalized,
          line,
          token: spec,
          detail: `${sourceZone} must not import from sketches/* (${spec})`,
        });
      }
      continue;
    }
    const target = spec.startsWith("/")
      ? spec.slice(1)
      : path.posix.normalize(path.posix.join(path.posix.dirname(normalized), spec));
    const targetZone = classifyWebBoundary(target);
    const isDevBrowserHarness =
      (normalized === "src/main.js" && target === "tests/browser-runner.js") ||
      (normalized === "src/orchard/main.js" && target === "tests/orchard-browser-runner.js");
    if (targetZone !== sourceZone && !isDevBrowserHarness) {
      findings.push({
        rule: "N4",
        file: normalized,
        line,
        token: spec,
        detail: `cross-boundary import from ${sourceZone} to ${targetZone} (${target})`,
      });
      continue;
    }
    if (
      sourceZone === "orchard" &&
      Object.hasOwn(ORCHARD_LAYER_ORDER, normalized) &&
      Object.hasOwn(ORCHARD_LAYER_ORDER, target)
    ) {
      const sourceRank = ORCHARD_LAYER_ORDER[normalized];
      const targetRank = ORCHARD_LAYER_ORDER[target];
      if (targetRank >= sourceRank) {
        findings.push({
          rule: "N4",
          file: normalized,
          line,
          token: spec,
          detail: `Orchard DAG violation: ${normalized} (layer ${sourceRank}) cannot import ${target} (layer ${targetRank})`,
        });
      }
    }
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
  const serverKeySet = new Set(SERVER_ENV_KEYS);
  const dotEnvPath = path.join(root, ".env.example");
  if (existsSync(dotEnvPath)) {
    const dotEnvKeys = parseDotEnvKeys(readFileSync(dotEnvPath, "utf8"));
    const dotEnvSet = new Set(dotEnvKeys);
    for (const key of dotEnvKeys) {
      if (!serverKeySet.has(key)) {
        findings.push({
          rule: "N5",
          file: ".env.example",
          line: 1,
          token: key,
          detail: `.env.example declares ${key}, which is missing from SERVER_ENV_KEYS in scripts/lib/env-registry.mjs`,
        });
      }
    }
    for (const key of SERVER_ENV_KEYS) {
      if (!dotEnvSet.has(key)) {
        findings.push({
          rule: "N5",
          file: ".env.example",
          line: 1,
          token: key,
          detail: `SERVER_ENV_KEYS declares ${key}, which is missing from .env.example`,
        });
      }
    }
  }

  const seenServerReads = new Set();
  for (const relPath of files) {
    const source = readFileSync(path.join(root, relPath), "utf8");
    const isServer = relPath.startsWith("server/");
    for (const { line, key } of extractProcessEnvReads(source)) {
      if (isServer) {
        seenServerReads.add(key);
        if (!serverKeySet.has(key)) {
          findings.push({
            rule: "N5",
            file: relPath,
            line,
            token: key,
            detail: `server/ reads undeclared process.env.${key} (add to .env.example and SERVER_ENV_KEYS)`,
          });
        }
      } else if (!ALL_ENV_KEYS.has(key)) {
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

  const hasServerFiles = files.some((rel) => rel.startsWith("server/"));
  if (hasServerFiles) {
    for (const key of SERVER_ENV_KEYS) {
      if (!seenServerReads.has(key)) {
        findings.push({
          rule: "N5",
          file: ".env.example",
          line: 1,
          token: key,
          detail: `.env.example / SERVER_ENV_KEYS declares ${key}, which is never read in server/`,
        });
      }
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

  if (ruleSet.has("N4")) {
    for (const relPath of nonTestJsFiles) {
      if (!relPath.startsWith("src/") && !relPath.startsWith("server/")) continue;
      const source = readFileSync(path.join(root, relPath), "utf8");
      findings.push(...scanRuleN4Source(source, relPath));
    }
  }

  if (ruleSet.has("N5")) {
    findings.push(...scanRuleN5(root, allJsFiles));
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
      `Node architecture checks passed: ${checkedFiles} JS/MJS files (N1, N2, N3, N4, N5).`,
    );
  }
}
