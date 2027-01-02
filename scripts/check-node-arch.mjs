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
  "scripts/lib/godot-runtime.ts",
  "scripts/godot-home.mjs",
]);

export const GODOT_ENV_KEYS = new Set(["GODOT_BIN", "XDG_DATA_HOME"]);

const ARCH_CHECKER_SELF = "scripts/check-node-arch.mjs";
const ENV_REGISTRY_PATH = "scripts/lib/env-registry.mjs";
const ALL_RULES = ["N1", "N2", "N3", "N5", "N6", "N7", "N8", "N9", "N10", "N11"];

const N8_FOLDER_MAKERS = new Set([
  "userDataEnv",
  "scratchHomeEnv",
  "isolatedXdgStateEnv",
  "isolatedHomeAndDataEnv",
  "buildGodotStateEnv",
  "godotStateEnv",
  "freshXdgProfileEnv",
  "withXdgDataHome",
]);
const N8_LEAVES_ITS_FOLDER = new Map([
  ["scripts/challenge/proc.mjs", "only builds the settings; gates and run settle the folder"],
  ["scripts/frametime-check.mjs", "a later run takes the folder's shader cache with --home"],
  ["scripts/live-loading.mjs", "a later run takes the folder's shader cache with --warm-from"],
  ["scripts/sketch-appimage.mjs", "installs into the player's own folder"],
  ["scripts/sketch-export-mac.mjs", "one per release build; states:clear lists it"],
]);
const N8_CLEANERS = new Set(["rmSync", "claimState", "settleState"]);

const N7_PKILL_EXCLUDED = new Set(["scripts/check-node-arch.mjs", ".agents/hooks/safety-gate.mjs"]);
const N7_SCRIPT_EXTENSIONS = new Set([".js", ".mjs", ".cjs", ".ts", ".sh", ".py"]);
const N7_PKILL_F_RE = /\bpkill\b[^\n;|&]*\s-[a-zA-Z0-9]*f\b/;
const N7_BLENDER_CPU_RE = /\bcycles\.device\s*=\s*["']CPU["']/;

const N9_STATUS_PROPS = new Set(["status", "error", "signal"]);
const N9_EXPR_PASS_PREV = new Set(["return", "=>", "(", ",", "[", "throw", "yield", "await"]);
const N9_GROUP_PAREN_PREV_KEYWORDS = new Set([
  "return",
  "throw",
  "await",
  "yield",
  "typeof",
  "void",
  "in",
  "of",
  "else",
  "case",
]);
const N9_CONTINUATION_OPS = new Set([
  "&&",
  "||",
  "??",
  "?",
  ":",
  "+",
  "-",
  "*",
  "/",
  "%",
  "=",
  "=>",
  "(",
  "[",
  ",",
  ".",
  "?.",
  "!",
  "...",
]);
const N9_SIG_NAMES = new Set(["SIGTERM", "SIGINT"]);
const CONTROL_PARENS = new Set(["if", "for", "while", "with", "switch", "catch"]);
const DECL_KEYWORDS = new Set(["const", "let", "var"]);
const CONTINUATION_KEYWORDS = new Set([
  "await",
  "return",
  "throw",
  "yield",
  "else",
  "case",
  "typeof",
  "void",
  "in",
  "of",
  "new",
]);
const CONTINUATION_NEXT_OPS = new Set([".", "?.", "&&", "||", "??", "?", ":"]);
const STMT_BOUNDARY_KEYWORDS = new Set([
  "const",
  "let",
  "var",
  "return",
  "if",
  "for",
  "while",
  "await",
  "export",
  "import",
  "throw",
  "try",
]);

export const N10_EMPTY_CATCH_BASELINE = Object.freeze({
  "scripts/alpha-rc.mjs": 4,
  "scripts/arrival-pictures.mjs": 1,
  "scripts/caisson-moments.mjs": 1,
  "scripts/challenge/lib.mjs": 1,
  "scripts/ci/check-budget.mjs": 1,
  "scripts/dev-console.mjs": 11,
  "scripts/frametime-check.mjs": 1,
  "scripts/gate/display-run.mjs": 1,
  "scripts/gate/stand-ins-receipt.mjs": 1,
  "scripts/gauntlet/page.mjs": 1,
  "scripts/gpu-baseline-4080.mjs": 1,
  "scripts/hooks/install.mjs": 1,
  "scripts/lib/play-movie.mjs": 1,
  "scripts/lib/queue.mjs": 1,
  "scripts/look-walk.mjs": 1,
  "scripts/play.mjs": 2,
  "scripts/preflight.mjs": 1,
  "scripts/redteam/eye.mjs": 1,
  "scripts/redteam/lib.mjs": 1,
  "scripts/stems-sync.mjs": 2,
  "scripts/waking-moments.mjs": 1,
  "scripts/worktree-sandbox.mjs": 4,
  "scripts/world2-tester.mjs": 1,
});

export const N10_TOP_LEVEL_AWAIT_BASELINE = Object.freeze({
  "scripts/challenge/gates.mjs": 1,
  "scripts/challenge/run.mjs": 2,
  "scripts/check-docs.mjs": 1,
  "scripts/crossing-check.mjs": 1,
  "scripts/live-loading.mjs": 2,
  "scripts/pickups-seen.mjs": 1,
  "scripts/redteam/run.mjs": 4,
  "scripts/roof-frames.mjs": 1,
});

const N11_EXEMPT = new Set([
  "scripts/lib/godot-runtime.mjs",
  "scripts/lib/godot-runtime.ts",
  ARCH_CHECKER_SELF,
]);
const N11_LOCAL_HOME_RE = /\/(?:home|Users)\/[A-Za-z0-9._-]+/;
const N11_STRING_KINDS = new Set(["STRING", "TEMPLATE_HEAD", "TEMPLATE_MID", "TEMPLATE_TAIL"]);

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

const JS_EXTENSIONS = new Set([".js", ".mjs", ".cjs", ".ts"]);
const SKIP_DIRS = new Set([".git", "node_modules", "dist", "artifacts", "fixtures", "legacy"]);

const ALLOWED_COMMENT_RE = /^\/\/\s*(?:oxlint-disable(?:-[a-z-]+)?\b|quirk:)/;

function isTestFileName(name) {
  return (
    name.endsWith(".test.js") ||
    name.endsWith(".test.mjs") ||
    name.endsWith(".test.cjs") ||
    name.endsWith(".test.ts")
  );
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

function findMatchingClose(tokens, openIdx, openVal, closeVal) {
  let depth = 0;
  for (let i = openIdx; i < tokens.length; i++) {
    const val = tokens[i].value;
    if (tokens[i].kind === "OP" && (val === openVal || (openVal === "{" && val === "${"))) {
      depth++;
    } else if (tokens[i].kind === "OP" && val === closeVal) {
      depth--;
      if (depth === 0) return i;
    }
  }
  return -1;
}

function findMatchingOpen(tokens, closeIdx, openVal, closeVal) {
  let depth = 0;
  for (let i = closeIdx; i >= 0; i--) {
    const val = tokens[i].value;
    if (tokens[i].kind === "OP" && val === closeVal) {
      depth++;
    } else if (tokens[i].kind === "OP" && (val === openVal || (openVal === "{" && val === "${"))) {
      depth--;
      if (depth === 0) return i;
    }
  }
  return -1;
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

function stripCommentTokens(tokens) {
  let hasComment = false;
  for (let i = 0; i < tokens.length; i++) {
    if (tokens[i].kind === "COMMENT") {
      hasComment = true;
      break;
    }
  }
  return hasComment ? tokens.filter((t) => t.kind !== "COMMENT") : tokens;
}

function resolvePrelexed(arg) {
  if (!arg) return null;
  return Array.isArray(arg) ? arg : (arg.tokens ?? null);
}

export function scanRuleN2Source(source, relPath, prelexedTokens = null) {
  const normalized = relPath.split(path.sep).join("/");
  if (GODOT_RUNTIME_OWNERS.has(normalized) || normalized === ARCH_CHECKER_SELF) return [];
  if (!source.includes("GODOT_BIN") && !source.includes("XDG_")) return [];
  const codeTokens = resolvePrelexed(prelexedTokens) ?? lexJsLike(source);
  const findings = [];
  for (let i = 0; i < codeTokens.length; i++) {
    const tok = codeTokens[i];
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
      codeTokens[i - 1]?.kind === "OP" &&
      codeTokens[i - 1]?.value === "["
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

export function scanRuleN3Source(source, relPath, prelexedTokens = null) {
  const normalized = relPath.split(path.sep).join("/");
  if (!source.includes("//") && !source.includes("/*")) return [];
  const allTokens = resolvePrelexed(prelexedTokens) ?? lexJsLike(source, { emitComments: true });
  const findings = [];
  for (const tok of allTokens) {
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

export function extractProcessEnvReads(source, prelexedTokens = null) {
  if (!source.includes("process") || !source.includes("env")) return [];
  const codeTokens = resolvePrelexed(prelexedTokens) ?? lexJsLike(source);
  const reads = [];
  for (let i = 0; i + 4 < codeTokens.length; i++) {
    if (
      codeTokens[i].kind === "IDENT" &&
      codeTokens[i].value === "process" &&
      codeTokens[i + 1].kind === "OP" &&
      codeTokens[i + 1].value === "." &&
      codeTokens[i + 2].kind === "IDENT" &&
      codeTokens[i + 2].value === "env"
    ) {
      const op = codeTokens[i + 3];
      const next = codeTokens[i + 4];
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

export function scanRuleN5Source(source, relPath, prelexedTokens = null) {
  if (!source.includes("process") || !source.includes("env")) return [];
  const findings = [];
  for (const { line, key } of extractProcessEnvReads(source, prelexedTokens)) {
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
  return findings;
}

export function scanRuleN5(root = REPO_ROOT, files = collectAllJsFiles(root)) {
  const findings = [];
  for (const relPath of files) {
    const source = readFileSync(path.join(root, relPath), "utf8");
    findings.push(...scanRuleN5Source(source, relPath));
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

export function scanRuleN6(root = REPO_ROOT, files = collectAllJsFiles(root), { tokenCache } = {}) {
  const findings = [];
  for (const relPath of files) {
    if (!isTestFileName(relPath)) continue;
    const source = tokenCache
      ? tokenCache.source(relPath)
      : readFileSync(path.join(root, relPath), "utf8");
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
    !isTestFileName(normalized) &&
    source.includes("pkill")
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
  if (
    normalized.startsWith("tools/blender/") &&
    normalized.endsWith(".py") &&
    source.includes("cycles.device")
  ) {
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

// quirk: 94 GB of finished runs' private game folders filled the disk in one night; states:clear only finds them later.
export function scanRuleN8Source(
  source,
  relPath,
  reasons = N8_LEAVES_ITS_FOLDER,
  prelexedTokens = null,
) {
  const normalized = relPath.split(path.sep).join("/");
  if (GODOT_RUNTIME_OWNERS.has(normalized) || isTestFileName(normalized)) return [];
  if (!source.includes("Env") && !source.includes("XdgDataHome")) return [];
  const codeTokens = resolvePrelexed(prelexedTokens) ?? lexJsLike(source);
  const called = (token, i) =>
    token.kind === "IDENT" &&
    codeTokens[i + 1]?.value === "(" &&
    codeTokens[i - 1]?.value !== "function";
  const made = codeTokens.find((token, i) => called(token, i) && N8_FOLDER_MAKERS.has(token.value));
  const removed = codeTokens.some((token, i) => called(token, i) && N8_CLEANERS.has(token.value));
  if (!made || removed || reasons.has(normalized)) return [];
  return [
    {
      rule: "N8",
      file: normalized,
      line: made.line,
      token: made.value,
      detail: `${made.value}() gives the game a private folder (100 to 230 MB a run) and nothing here removes it; claimState before and settleState after the run (scripts/lib/run-state.ts), or a row with the reason in N8_LEAVES_ITS_FOLDER`,
    },
  ];
}

export function scanRuleN8(
  root = REPO_ROOT,
  files = collectNonTestJsFiles(root),
  { tokenCache } = {},
) {
  return files.flatMap((rel) => {
    const source = tokenCache ? tokenCache.source(rel) : readFileSync(path.join(root, rel), "utf8");
    if (!source.includes("Env") && !source.includes("XdgDataHome")) return [];
    return scanRuleN8Source(
      source,
      rel,
      N8_LEAVES_ITS_FOLDER,
      tokenCache ? { tokens: tokenCache.codeTokens(rel) } : {},
    );
  });
}

const TS_TYPE_PREFIX_KEYWORDS = new Set([
  "readonly",
  "keyof",
  "typeof",
  "infer",
  "extends",
  "is",
  "asserts",
]);

const TS_TYPE_BLOCKERS = new Set([
  ";",
  "=",
  "return",
  "throw",
  "await",
  "yield",
  "const",
  "let",
  "var",
  "if",
  "for",
  "while",
  "switch",
  "case",
  "catch",
  "try",
  "else",
  "do",
  "export",
  "import",
]);

function angleOpenCount(tok) {
  if (tok?.kind !== "OP") return 0;
  if (tok.value === "<") return 1;
  if (tok.value === "<<") return 2;
  return 0;
}

function angleCloseCount(tok) {
  if (tok?.kind !== "OP") return 0;
  if (tok.value === ">") return 1;
  if (tok.value === ">>") return 2;
  if (tok.value === ">>>") return 3;
  return 0;
}

function createFnHeaderState() {
  return {
    active: false,
    headerAngle: 0,
    headerBrace: 0,
    parenDepth: 0,
    seenParen: false,
    inReturnType: false,
    typeAngle: 0,
    typeParen: 0,
    typeBracket: 0,
    typeBrace: 0,
    expectTypeAtom: false,
  };
}

function resetFnHeaderState(state) {
  state.active = true;
  state.headerAngle = 0;
  state.headerBrace = 0;
  state.parenDepth = 0;
  state.seenParen = false;
  state.inReturnType = false;
  state.typeAngle = 0;
  state.typeParen = 0;
  state.typeBracket = 0;
  state.typeBrace = 0;
  state.expectTypeAtom = false;
}

function stepFnHeader(state, tok) {
  if (!state.seenParen) {
    if (tok.kind === "OP") {
      if (tok.value === "{" || tok.value === "${") state.headerBrace++;
      else if (tok.value === "}") state.headerBrace = Math.max(0, state.headerBrace - 1);
      else if (state.headerBrace === 0) {
        const opens = angleOpenCount(tok);
        const closes = angleCloseCount(tok);
        if (opens > 0) state.headerAngle += opens;
        else if (closes > 0) state.headerAngle = Math.max(0, state.headerAngle - closes);
        else if (state.headerAngle === 0 && tok.value === "(") {
          state.seenParen = true;
          state.parenDepth = 1;
        }
      }
    }
    return "none";
  }
  if (state.parenDepth > 0) {
    if (tok.kind === "OP" && tok.value === "(") state.parenDepth++;
    else if (tok.kind === "OP" && tok.value === ")") state.parenDepth--;
    return "none";
  }
  if (!state.inReturnType) {
    if (tok.kind === "OP" && tok.value === ":") {
      state.inReturnType = true;
      state.expectTypeAtom = true;
      return "none";
    }
    if (tok.kind === "OP" && tok.value === "{") {
      state.active = false;
      return "fn-body";
    }
    if (tok.kind === "OP" && tok.value === ";") {
      state.active = false;
    }
    return "none";
  }
  if (tok.kind === "OP" && tok.value === "{") {
    if (
      state.typeAngle === 0 &&
      state.typeParen === 0 &&
      state.typeBracket === 0 &&
      state.typeBrace === 0 &&
      !state.expectTypeAtom
    ) {
      state.active = false;
      state.inReturnType = false;
      return "fn-body";
    }
    state.typeBrace++;
    state.expectTypeAtom = false;
    return "type-brace";
  }
  if (tok.kind === "OP" && tok.value === "}") {
    if (state.typeBrace > 0) state.typeBrace--;
    state.expectTypeAtom = false;
    return "none";
  }
  if (tok.kind === "OP" && tok.value === "(") {
    state.typeParen++;
    state.expectTypeAtom = true;
    return "none";
  }
  if (tok.kind === "OP" && tok.value === ")") {
    state.typeParen = Math.max(0, state.typeParen - 1);
    state.expectTypeAtom = false;
    return "none";
  }
  if (tok.kind === "OP" && tok.value === "[") {
    state.typeBracket++;
    state.expectTypeAtom = true;
    return "none";
  }
  if (tok.kind === "OP" && tok.value === "]") {
    state.typeBracket = Math.max(0, state.typeBracket - 1);
    state.expectTypeAtom = false;
    return "none";
  }
  const opens = angleOpenCount(tok);
  if (opens > 0) {
    state.typeAngle += opens;
    state.expectTypeAtom = true;
    return "none";
  }
  const closes = angleCloseCount(tok);
  if (closes > 0) {
    state.typeAngle = Math.max(0, state.typeAngle - closes);
    state.expectTypeAtom = false;
    return "none";
  }
  if (
    tok.kind === "OP" &&
    tok.value === ";" &&
    state.typeAngle === 0 &&
    state.typeParen === 0 &&
    state.typeBracket === 0 &&
    state.typeBrace === 0
  ) {
    state.active = false;
    state.inReturnType = false;
    return "none";
  }
  if (
    tok.kind === "OP" &&
    (tok.value === "|" ||
      tok.value === "&" ||
      tok.value === "=>" ||
      tok.value === "?" ||
      tok.value === ":" ||
      tok.value === ",")
  ) {
    state.expectTypeAtom = true;
    return "none";
  }
  if (tok.kind === "IDENT" && TS_TYPE_PREFIX_KEYWORDS.has(tok.value)) {
    state.expectTypeAtom = true;
    return "none";
  }
  state.expectTypeAtom = false;
  return "none";
}

function isTypedBindingStart(tokens, startIdx) {
  const before = tokens[startIdx - 1];
  if (!before) return false;
  if (before.kind === "IDENT" && DECL_KEYWORDS.has(before.value)) return true;
  if (before.kind === "OP" && before.value === "(") return true;
  if (before.kind !== "OP" || before.value !== ",") return false;
  let paren = 0;
  let brace = 0;
  let bracket = 0;
  for (let i = startIdx - 2; i >= 0; i--) {
    const t = tokens[i];
    if (t.kind === "OP") {
      if (t.value === ")") paren++;
      else if (t.value === "(") {
        if (paren === 0) return true;
        paren--;
      } else if (t.value === "}") brace++;
      else if (t.value === "{" || t.value === "${") {
        if (brace === 0) return false;
        brace--;
      } else if (t.value === "]") bracket++;
      else if (t.value === "[") {
        if (bracket === 0) return false;
        bracket--;
      } else if (paren === 0 && brace === 0 && bracket === 0 && t.value === ";") {
        return false;
      }
    } else if (
      paren === 0 &&
      brace === 0 &&
      bracket === 0 &&
      t.kind === "IDENT" &&
      DECL_KEYWORDS.has(t.value)
    ) {
      return true;
    }
  }
  return false;
}

function resolveAssignLhsIdx(tokens, assignIdx) {
  if (!tokens[assignIdx - 1]) return assignIdx - 1;
  let angle = 0;
  let paren = 0;
  let bracket = 0;
  let brace = 0;
  for (let i = assignIdx - 1; i >= 0; i--) {
    const tok = tokens[i];
    if (tok.kind !== "OP") continue;
    if (tok.value === ")") {
      paren++;
      continue;
    }
    if (tok.value === "(") {
      if (paren === 0) break;
      paren--;
      continue;
    }
    if (tok.value === "]") {
      bracket++;
      continue;
    }
    if (tok.value === "[") {
      if (bracket === 0) break;
      bracket--;
      continue;
    }
    if (tok.value === "}") {
      brace++;
      continue;
    }
    if (tok.value === "{" || tok.value === "${") {
      if (brace === 0) break;
      brace--;
      continue;
    }
    const closeAngles = angleCloseCount(tok);
    if (closeAngles > 0) {
      angle += closeAngles;
      continue;
    }
    const openAngles = angleOpenCount(tok);
    if (openAngles > 0) {
      if (angle < openAngles) break;
      angle -= openAngles;
      continue;
    }
    if (angle === 0 && paren === 0 && bracket === 0 && brace === 0) {
      if (tok.value === ":") {
        const candIdx = i - 1;
        const cand = tokens[candIdx];
        if (cand?.kind === "IDENT" && isTypedBindingStart(tokens, candIdx)) return candIdx;
        if (cand?.kind === "OP" && cand.value === "}") {
          const openBrace = findMatchingOpen(tokens, candIdx, "{", "}");
          if (openBrace > 0 && isTypedBindingStart(tokens, openBrace)) return candIdx;
        }
        break;
      }
      if (tok.value === ";" || tok.value === "=") break;
    }
  }
  return assignIdx - 1;
}

function canEndMethodReturnType(tok) {
  if (!tok) return false;
  if (tok.kind === "IDENT" || tok.kind === "STRING" || tok.kind === "NUMBER") return true;
  if (tok.kind !== "OP") return false;
  return (
    tok.value === ">" ||
    tok.value === ">>" ||
    tok.value === ">>>" ||
    tok.value === "]" ||
    tok.value === "}" ||
    tok.value === ")"
  );
}

function findMethodCloseParen(tokens, braceIdx) {
  const prev = tokens[braceIdx - 1];
  if (!prev) return -1;
  if (prev.kind === "OP" && prev.value === ")") return braceIdx - 1;
  if (!canEndMethodReturnType(prev)) return -1;
  let angle = 0;
  let paren = 0;
  let bracket = 0;
  let brace = 0;
  for (let i = braceIdx - 1; i >= 0; i--) {
    const tok = tokens[i];
    if (tok.kind === "OP") {
      if (tok.value === ")") {
        paren++;
        continue;
      }
      if (tok.value === "(") {
        if (paren === 0) return -1;
        paren--;
        continue;
      }
      if (tok.value === "]") {
        bracket++;
        continue;
      }
      if (tok.value === "[") {
        if (bracket === 0) return -1;
        bracket--;
        continue;
      }
      if (tok.value === "}") {
        brace++;
        continue;
      }
      if (tok.value === "{" || tok.value === "${") {
        if (brace === 0) return -1;
        brace--;
        continue;
      }
      const closeAngles = angleCloseCount(tok);
      if (closeAngles > 0) {
        angle += closeAngles;
        continue;
      }
      const openAngles = angleOpenCount(tok);
      if (openAngles > 0) {
        if (angle < openAngles) return -1;
        angle -= openAngles;
        continue;
      }
      if (angle === 0 && paren === 0 && bracket === 0 && brace === 0) {
        if (tok.value === ":") {
          const beforeColon = tokens[i - 1];
          return beforeColon?.kind === "OP" && beforeColon.value === ")" ? i - 1 : -1;
        }
        if (TS_TYPE_BLOCKERS.has(tok.value)) return -1;
      }
    } else if (
      angle === 0 &&
      paren === 0 &&
      bracket === 0 &&
      brace === 0 &&
      tok.kind === "IDENT" &&
      TS_TYPE_BLOCKERS.has(tok.value)
    ) {
      return -1;
    }
  }
  return -1;
}

function skipTypeParamsBack(tokens, idx) {
  const closeAngles = angleCloseCount(tokens[idx]);
  if (closeAngles === 0) return idx;
  let angle = closeAngles;
  let brace = 0;
  let paren = 0;
  let bracket = 0;
  for (let i = idx - 1; i >= 0; i--) {
    const tok = tokens[i];
    if (tok.kind !== "OP") continue;
    if (tok.value === "}") brace++;
    else if (tok.value === "{" || tok.value === "${") brace = Math.max(0, brace - 1);
    else if (tok.value === ")") paren++;
    else if (tok.value === "(") paren = Math.max(0, paren - 1);
    else if (tok.value === "]") bracket++;
    else if (tok.value === "[") bracket = Math.max(0, bracket - 1);
    else if (brace === 0 && paren === 0 && bracket === 0) {
      const ca = angleCloseCount(tok);
      if (ca > 0) angle += ca;
      const oa = angleOpenCount(tok);
      if (oa > 0) {
        angle -= oa;
        if (angle <= 0) return i - 1;
      }
    }
  }
  return -1;
}

function isMethodShorthandBrace(tokens, braceIdx) {
  const closeParen = findMethodCloseParen(tokens, braceIdx);
  if (closeParen < 0) return false;
  const openParen = findMatchingOpen(tokens, closeParen, "(", ")");
  if (openParen <= 0) return false;
  const nameIdx = skipTypeParamsBack(tokens, openParen - 1);
  if (nameIdx < 0) return false;
  const before = tokens[nameIdx];
  if (!before) return false;
  if (before.kind === "IDENT") return !CONTROL_PARENS.has(before.value);
  if (before.kind === "STRING" || before.kind === "NUMBER") return true;
  if (before.kind === "OP" && before.value === "]") return true;
  return false;
}

function destructuringHasStatusKey(tokens, openBrace, closeBrace) {
  let depth = 0;
  let expectKey = true;
  for (let j = openBrace + 1; j < closeBrace; j++) {
    const t = tokens[j];
    if (
      t.kind === "OP" &&
      (t.value === "(" || t.value === "[" || t.value === "{" || t.value === "${")
    ) {
      if (
        depth === 0 &&
        expectKey &&
        t.value === "[" &&
        tokens[j + 1]?.kind === "STRING" &&
        tokens[j + 2]?.kind === "OP" &&
        tokens[j + 2]?.value === "]"
      ) {
        const inner = unquoteLiteral(tokens[j + 1].value);
        if (inner && N9_STATUS_PROPS.has(inner)) return true;
        expectKey = false;
      }
      depth++;
      continue;
    }
    if (t.kind === "OP" && (t.value === ")" || t.value === "]" || t.value === "}")) {
      depth = Math.max(0, depth - 1);
      continue;
    }
    if (depth > 0) continue;
    if (t.kind === "OP" && t.value === ",") {
      expectKey = true;
      continue;
    }
    if (!expectKey) continue;
    if (t.kind === "OP" && t.value === "...") {
      expectKey = false;
      continue;
    }
    if (t.kind === "IDENT") {
      if (N9_STATUS_PROPS.has(t.value)) return true;
      expectKey = false;
      continue;
    }
    if (t.kind === "STRING") {
      const inner = unquoteLiteral(t.value);
      if (inner && N9_STATUS_PROPS.has(inner)) return true;
      expectKey = false;
      continue;
    }
    expectKey = false;
  }
  return false;
}

function bindingRangeDeclares(tokens, start, end, varName) {
  let inInit = false;
  let initDepth = 0;
  let inType = false;
  let typeDepth = 0;
  let typeAngle = 0;
  const patternStack = [];
  for (let j = start; j < end; j++) {
    const t = tokens[j];
    if (inType) {
      if (t.kind === "OP") {
        if (t.value === "(" || t.value === "[" || t.value === "{" || t.value === "${") {
          typeDepth++;
        } else if (t.value === ")" || t.value === "]" || t.value === "}") {
          if (typeDepth === 0) break;
          typeDepth--;
        } else if (typeDepth === 0) {
          const oa = angleOpenCount(t);
          if (oa > 0) {
            typeAngle += oa;
            continue;
          }
          const ca = angleCloseCount(t);
          if (ca > 0) {
            typeAngle = Math.max(0, typeAngle - ca);
            continue;
          }
          if (typeAngle === 0) {
            if (t.value === "=") {
              inType = false;
              inInit = true;
              initDepth = 0;
            } else if (t.value === ",") {
              inType = false;
            } else if (t.value === ";") {
              break;
            }
          }
        }
      } else if (t.kind === "IDENT" && typeDepth === 0 && typeAngle === 0) {
        if (t.value === "in" || t.value === "of") break;
      }
      continue;
    }
    if (inInit) {
      if (t.kind === "OP") {
        if (t.value === "(" || t.value === "[" || t.value === "{" || t.value === "${") {
          initDepth++;
        } else if (t.value === ")" || t.value === "]" || t.value === "}") {
          if (initDepth === 0) {
            inInit = false;
            patternStack.pop();
          } else {
            initDepth--;
          }
        } else if (t.value === ";" && initDepth === 0) {
          break;
        } else if (t.value === "," && initDepth === 0) {
          inInit = false;
        }
      }
      continue;
    }
    if (t.kind === "OP") {
      if (t.value === "(" || t.value === "[" || t.value === "{" || t.value === "${") {
        patternStack.push(t.value);
        continue;
      }
      if (t.value === ")" || t.value === "]" || t.value === "}") {
        patternStack.pop();
        continue;
      }
      if (t.value === ":" && patternStack.length === 0) {
        inType = true;
        typeDepth = 0;
        typeAngle = 0;
        continue;
      }
      if (t.value === "=") {
        inInit = true;
        initDepth = 0;
        continue;
      }
      if (t.value === ";" && patternStack.length === 0) break;
    }
    if (t.kind === "IDENT" && patternStack.length === 0) {
      const nextVal = tokens[j + 1]?.value;
      if (
        t.value === "in" ||
        (t.value === "of" && nextVal !== "=" && nextVal !== "," && nextVal !== ";")
      ) {
        break;
      }
    }
    if (t.kind === "IDENT" && t.value === varName) {
      const next = tokens[j + 1];
      const inObjectPattern = patternStack[patternStack.length - 1] === "{";
      if (inObjectPattern && next?.kind === "OP" && next.value === ":") continue;
      const prev = tokens[j - 1];
      if (prev?.kind === "OP" && (prev.value === "." || prev.value === "?.")) continue;
      return true;
    }
  }
  return false;
}

function skipTypeParamsForward(tokens, startIdx) {
  const firstOpen = angleOpenCount(tokens[startIdx]);
  if (firstOpen === 0) return startIdx;
  let angle = firstOpen;
  let brace = 0;
  let paren = 0;
  let bracket = 0;
  for (let j = startIdx + 1; j < tokens.length; j++) {
    const tok = tokens[j];
    if (tok.kind !== "OP") continue;
    if (tok.value === "{" || tok.value === "${") brace++;
    else if (tok.value === "}") {
      if (brace === 0) return -1;
      brace--;
    } else if (tok.value === "(") paren++;
    else if (tok.value === ")") {
      if (paren === 0) return -1;
      paren--;
    } else if (tok.value === "[") bracket++;
    else if (tok.value === "]") {
      if (bracket === 0) return -1;
      bracket--;
    } else if (brace === 0 && paren === 0 && bracket === 0) {
      const oa = angleOpenCount(tok);
      if (oa > 0) angle += oa;
      else {
        const ca = angleCloseCount(tok);
        if (ca > 0) {
          angle -= ca;
          if (angle <= 0) return j + 1;
        } else if (tok.value === ";") {
          return -1;
        }
      }
    }
  }
  return -1;
}

function skipReturnTypeForward(tokens, startIdx) {
  if (tokens[startIdx]?.kind !== "OP" || tokens[startIdx].value !== ":") return startIdx;
  let typeAngle = 0;
  let typeParen = 0;
  let typeBracket = 0;
  let typeBrace = 0;
  let expectTypeAtom = true;
  for (let j = startIdx + 1; j < tokens.length; j++) {
    const tok = tokens[j];
    const atTop = typeAngle === 0 && typeParen === 0 && typeBracket === 0 && typeBrace === 0;
    if (tok.kind === "OP") {
      if (tok.value === "{" || tok.value === "${") {
        if (atTop && !expectTypeAtom) return j;
        typeBrace++;
        expectTypeAtom = true;
        continue;
      }
      if (tok.value === "}") {
        if (typeBrace === 0) return -1;
        typeBrace--;
        expectTypeAtom = false;
        continue;
      }
      if (tok.value === "(") {
        typeParen++;
        expectTypeAtom = true;
        continue;
      }
      if (tok.value === ")") {
        if (typeParen === 0) return -1;
        typeParen--;
        expectTypeAtom = false;
        continue;
      }
      if (tok.value === "[") {
        typeBracket++;
        expectTypeAtom = true;
        continue;
      }
      if (tok.value === "]") {
        if (typeBracket === 0) return -1;
        typeBracket--;
        expectTypeAtom = false;
        continue;
      }
      if (typeBrace === 0 && typeParen === 0 && typeBracket === 0) {
        const oa = angleOpenCount(tok);
        if (oa > 0) {
          typeAngle += oa;
          expectTypeAtom = true;
          continue;
        }
        const ca = angleCloseCount(tok);
        if (ca > 0) {
          if (typeAngle < ca) return -1;
          typeAngle -= ca;
          expectTypeAtom = false;
          continue;
        }
      }
      if (atTop) {
        if (tok.value === "=>" && !expectTypeAtom) return j;
        if (TS_TYPE_BLOCKERS.has(tok.value)) return -1;
        if (
          tok.value === "|" ||
          tok.value === "&" ||
          tok.value === "?" ||
          tok.value === ":" ||
          tok.value === "," ||
          tok.value === "." ||
          tok.value === "..."
        ) {
          expectTypeAtom = true;
          continue;
        }
      }
      expectTypeAtom = false;
      continue;
    }
    if (atTop && tok.kind === "IDENT") {
      if (TS_TYPE_BLOCKERS.has(tok.value)) return -1;
      if (TS_TYPE_PREFIX_KEYWORDS.has(tok.value)) {
        expectTypeAtom = true;
        continue;
      }
    }
    expectTypeAtom = false;
  }
  return -1;
}

function findDeclStatementEnd(tokens, startIdx) {
  let depth = 0;
  for (let j = startIdx; j < tokens.length; j++) {
    const t = tokens[j];
    if (t.kind === "OP") {
      if (t.value === "(" || t.value === "[" || t.value === "{" || t.value === "${") {
        depth++;
      } else if (t.value === ")" || t.value === "]" || t.value === "}") {
        if (depth === 0) return j;
        depth--;
      } else if (t.value === ";" && depth === 0) {
        return j;
      }
    }
    if (j > startIdx && depth === 0 && t.line > tokens[j - 1].line) {
      const prev = tokens[j - 1];
      const prevContinues =
        (prev.kind === "OP" && N9_CONTINUATION_OPS.has(prev.value)) ||
        (prev.kind === "IDENT" && CONTINUATION_KEYWORDS.has(prev.value));
      const nextContinues = t.kind === "OP" && CONTINUATION_NEXT_OPS.has(t.value);
      if (!prevContinues && !nextContinues) return j;
    }
  }
  return tokens.length;
}

function skipConciseArrowBody(tokens, startIdx) {
  let depth = 0;
  for (let j = startIdx; j < tokens.length; j++) {
    const t = tokens[j];
    if (t.kind === "OP") {
      if (t.value === "(" || t.value === "[" || t.value === "{" || t.value === "${") {
        depth++;
        continue;
      }
      if (t.value === ")" || t.value === "]" || t.value === "}") {
        if (depth === 0) return j - 1;
        depth--;
        continue;
      }
      if ((t.value === "," || t.value === ";") && depth === 0) return j - 1;
    }
    if (j > startIdx && depth === 0 && t.line > tokens[j - 1].line) {
      const prev = tokens[j - 1];
      const prevContinues =
        (prev.kind === "OP" && N9_CONTINUATION_OPS.has(prev.value)) ||
        (prev.kind === "IDENT" && CONTINUATION_KEYWORDS.has(prev.value));
      const nextContinues = t.kind === "OP" && CONTINUATION_NEXT_OPS.has(t.value);
      if (!prevContinues && !nextContinues) return j - 1;
    }
  }
  return tokens.length - 1;
}

function skipSingleStatement(tokens, startIdx) {
  const tok = tokens[startIdx];
  if (!tok) return tokens.length - 1;
  if (tok.kind === "OP" && tok.value === "{") {
    const closeB = findMatchingClose(tokens, startIdx, "{", "}");
    return closeB >= 0 ? closeB : tokens.length - 1;
  }
  if (tok.kind === "OP" && tok.value === ";") return startIdx;
  if (tok.kind === "IDENT") {
    if (
      tok.value === "if" ||
      tok.value === "while" ||
      tok.value === "with" ||
      tok.value === "for"
    ) {
      let openP = startIdx + 1;
      if (
        tok.value === "for" &&
        tokens[openP]?.kind === "IDENT" &&
        tokens[openP].value === "await"
      ) {
        openP++;
      }
      if (tokens[openP]?.kind === "OP" && tokens[openP].value === "(") {
        const closeP = findMatchingClose(tokens, openP, "(", ")");
        if (closeP > openP) {
          let end = skipSingleStatement(tokens, closeP + 1);
          if (
            tok.value === "if" &&
            tokens[end + 1]?.kind === "IDENT" &&
            tokens[end + 1].value === "else"
          ) {
            end = skipSingleStatement(tokens, end + 2);
          }
          return end;
        }
      }
    }
    if (tok.value === "switch") {
      if (tokens[startIdx + 1]?.kind === "OP" && tokens[startIdx + 1].value === "(") {
        const closeP = findMatchingClose(tokens, startIdx + 1, "(", ")");
        if (
          closeP > startIdx + 1 &&
          tokens[closeP + 1]?.kind === "OP" &&
          tokens[closeP + 1].value === "{"
        ) {
          const closeB = findMatchingClose(tokens, closeP + 1, "{", "}");
          return closeB >= 0 ? closeB : tokens.length - 1;
        }
      }
    }
    if (tok.value === "try") {
      if (tokens[startIdx + 1]?.kind === "OP" && tokens[startIdx + 1].value === "{") {
        let end = findMatchingClose(tokens, startIdx + 1, "{", "}");
        if (end < 0) return tokens.length - 1;
        if (tokens[end + 1]?.kind === "IDENT" && tokens[end + 1].value === "catch") {
          let b = end + 2;
          if (tokens[b]?.kind === "OP" && tokens[b].value === "(") {
            const cp = findMatchingClose(tokens, b, "(", ")");
            if (cp > b) b = cp + 1;
          }
          if (tokens[b]?.kind === "OP" && tokens[b].value === "{") {
            end = findMatchingClose(tokens, b, "{", "}");
            if (end < 0) return tokens.length - 1;
          }
        }
        if (tokens[end + 1]?.kind === "IDENT" && tokens[end + 1].value === "finally") {
          if (tokens[end + 2]?.kind === "OP" && tokens[end + 2].value === "{") {
            end = findMatchingClose(tokens, end + 2, "{", "}");
            if (end < 0) return tokens.length - 1;
          }
        }
        return end;
      }
    }
    if (tok.value === "do") {
      let end = skipSingleStatement(tokens, startIdx + 1);
      if (
        tokens[end + 1]?.kind === "IDENT" &&
        tokens[end + 1].value === "while" &&
        tokens[end + 2]?.kind === "OP" &&
        tokens[end + 2].value === "("
      ) {
        const closeP = findMatchingClose(tokens, end + 2, "(", ")");
        if (closeP > end + 2) {
          end = closeP;
          if (tokens[end + 1]?.kind === "OP" && tokens[end + 1].value === ";") end++;
        }
      }
      return end;
    }
  }
  let depth = 0;
  for (let j = startIdx; j < tokens.length; j++) {
    const t = tokens[j];
    if (t.kind === "OP") {
      if (t.value === "(" || t.value === "[" || t.value === "{" || t.value === "${") {
        depth++;
        continue;
      }
      if (t.value === ")" || t.value === "]" || t.value === "}") {
        if (depth === 0) return j - 1;
        depth--;
        continue;
      }
      if (t.value === ";" && depth === 0) return j;
    }
    if (j > startIdx && depth === 0 && t.line > tokens[j - 1].line) {
      const prev = tokens[j - 1];
      const prevContinues =
        (prev.kind === "OP" && N9_CONTINUATION_OPS.has(prev.value)) ||
        (prev.kind === "IDENT" && CONTINUATION_KEYWORDS.has(prev.value));
      const nextContinues = t.kind === "OP" && CONTINUATION_NEXT_OPS.has(t.value);
      if (!prevContinues && !nextContinues) return j - 1;
    }
  }
  return tokens.length - 1;
}

function isPropertyAccess(tokens, idx) {
  const prev = tokens[idx - 1];
  return prev?.kind === "OP" && (prev.value === "." || prev.value === "?.");
}

function variableIsCheckedInBlock(tokens, startIdx, varName) {
  const braceStack = [];
  let pendingShadow = false;
  const isShadowed = () => braceStack.some((f) => f.shadowed);

  for (let i = startIdx; i < tokens.length; i++) {
    const tok = tokens[i];
    if (tok.kind === "OP" && (tok.value === "{" || tok.value === "${")) {
      braceStack.push({ shadowed: tok.value === "{" ? pendingShadow : false });
      if (tok.value === "{") pendingShadow = false;
      continue;
    }
    if (tok.kind === "OP" && tok.value === "}") {
      if (braceStack.length === 0) return false;
      braceStack.pop();
      continue;
    }

    if (
      tok.kind === "IDENT" &&
      tok.value === "function" &&
      !isPropertyAccess(tokens, i) &&
      tokens[i + 1]?.value !== ":"
    ) {
      let openP = i + 1;
      if (tokens[openP]?.kind === "OP" && tokens[openP].value === "*") openP++;
      if (tokens[openP]?.kind === "IDENT") openP++;
      openP = skipTypeParamsForward(tokens, openP);
      if (openP >= 0 && tokens[openP]?.kind === "OP" && tokens[openP].value === "(") {
        const closeP = findMatchingClose(tokens, openP, "(", ")");
        if (closeP > openP) {
          if (bindingRangeDeclares(tokens, openP + 1, closeP, varName)) {
            pendingShadow = true;
          }
          const bodyIdx = skipReturnTypeForward(tokens, closeP + 1);
          i =
            bodyIdx > closeP + 1 && tokens[bodyIdx]?.kind === "OP" && tokens[bodyIdx].value === "{"
              ? bodyIdx - 1
              : closeP;
          continue;
        }
      }
    }

    if (tok.kind === "IDENT" && tok.value === "catch" && !isPropertyAccess(tokens, i)) {
      if (tokens[i + 1]?.kind === "OP" && tokens[i + 1].value === "(") {
        const closeP = findMatchingClose(tokens, i + 1, "(", ")");
        if (closeP > i + 1) {
          if (bindingRangeDeclares(tokens, i + 2, closeP, varName)) {
            pendingShadow = true;
          }
          i = closeP;
          continue;
        }
      }
    }

    if (tok.kind === "OP" && tok.value === "(") {
      const closeP = findMatchingClose(tokens, i, "(", ")");
      if (closeP > i) {
        const afterRet = skipReturnTypeForward(tokens, closeP + 1);
        const afterTok = afterRet >= 0 ? tokens[afterRet] : undefined;
        if (afterTok?.kind === "OP" && afterTok.value === "=>") {
          if (bindingRangeDeclares(tokens, i + 1, closeP, varName)) {
            if (tokens[afterRet + 1]?.kind === "OP" && tokens[afterRet + 1].value === "{") {
              pendingShadow = true;
              i = afterRet;
            } else {
              i = skipConciseArrowBody(tokens, afterRet + 1);
            }
            continue;
          }
        } else if (
          afterTok?.kind === "OP" &&
          afterTok.value === "{" &&
          isMethodShorthandBrace(tokens, afterRet)
        ) {
          if (bindingRangeDeclares(tokens, i + 1, closeP, varName)) {
            pendingShadow = true;
          }
          i = afterRet - 1;
          continue;
        }
      }
    }

    if (
      tok.kind === "IDENT" &&
      tok.value === varName &&
      tokens[i + 1]?.kind === "OP" &&
      tokens[i + 1].value === "=>"
    ) {
      if (tokens[i + 2]?.kind === "OP" && tokens[i + 2].value === "{") {
        pendingShadow = true;
        i += 1;
      } else {
        i = skipConciseArrowBody(tokens, i + 2);
      }
      continue;
    }

    if (tok.kind === "IDENT" && tok.value === "for" && !isPropertyAccess(tokens, i)) {
      let openP = i + 1;
      if (tokens[openP]?.kind === "IDENT" && tokens[openP].value === "await") openP++;
      if (tokens[openP]?.kind === "OP" && tokens[openP].value === "(") {
        const closeP = findMatchingClose(tokens, openP, "(", ")");
        if (closeP > openP) {
          const declTok = tokens[openP + 1];
          if (
            declTok?.kind === "IDENT" &&
            DECL_KEYWORDS.has(declTok.value) &&
            bindingRangeDeclares(tokens, openP + 2, closeP, varName)
          ) {
            if (tokens[closeP + 1]?.kind === "OP" && tokens[closeP + 1].value === "{") {
              pendingShadow = true;
              i = closeP;
            } else {
              i = Math.max(closeP, skipSingleStatement(tokens, closeP + 1));
            }
            continue;
          }
        }
      }
    }

    if (
      braceStack.length > 0 &&
      tok.kind === "IDENT" &&
      DECL_KEYWORDS.has(tok.value) &&
      !isPropertyAccess(tokens, i)
    ) {
      const declEnd = findDeclStatementEnd(tokens, i + 1);
      if (bindingRangeDeclares(tokens, i + 1, declEnd, varName)) {
        braceStack[braceStack.length - 1].shadowed = true;
      }
      continue;
    }

    if (isShadowed()) continue;
    if (tok.kind !== "IDENT" || tok.value !== varName) continue;
    const prev = tokens[i - 1];
    const next = tokens[i + 1];
    if (prev?.kind === "OP" && (prev.value === "." || prev.value === "?.")) continue;
    if (next?.kind === "OP" && next.value === ":") continue;
    if (next?.kind === "OP" && next.value === "=") {
      if (braceStack.length === 0) return false;
      continue;
    }
    if (next?.kind === "OP" && (next.value === "." || next.value === "?.")) {
      const prop = tokens[i + 2];
      if (prop?.kind === "IDENT" && N9_STATUS_PROPS.has(prop.value)) return true;
      continue;
    }
    if (next?.kind === "OP" && next.value === "[") {
      const keyTok = tokens[i + 2];
      const inner = keyTok?.kind === "STRING" ? unquoteLiteral(keyTok.value) : null;
      if (inner && N9_STATUS_PROPS.has(inner)) return true;
      continue;
    }
    if (prev?.kind === "OP" && prev.value === "=") {
      const lhsPrev = tokens[i - 2];
      if (lhsPrev?.kind === "OP" && lhsPrev.value === "}") {
        const openBrace = findMatchingOpen(tokens, i - 2, "{", "}");
        if (openBrace >= 0) {
          if (destructuringHasStatusKey(tokens, openBrace, i - 2)) return true;
          continue;
        }
      }
      return true;
    }
    if (prev?.kind === "IDENT" && prev.value === "return") return true;
    if (
      prev?.kind === "OP" &&
      (prev.value === "=>" || prev.value === "..." || prev.value === "[")
    ) {
      return true;
    }
    if (prev?.kind === "OP" && prev.value === ":") return true;
    if (prev?.kind === "OP" && (prev.value === "(" || prev.value === ",")) {
      const isCallArg = next?.kind === "OP" && (next.value === ")" || next.value === ",");
      if (isCallArg) {
        if (prev.value === "(") {
          const callee = tokens[i - 2];
          if (callee?.kind === "IDENT" && CONTROL_PARENS.has(callee.value)) continue;
        }
        return true;
      }
    }
  }
  return false;
}

function hasDetachedTrueArg(tokens, openIdx, closeIdx) {
  for (let i = openIdx + 1; i + 2 < closeIdx; i++) {
    if (
      tokens[i].kind === "IDENT" &&
      tokens[i].value === "detached" &&
      tokens[i + 1].kind === "OP" &&
      tokens[i + 1].value === ":" &&
      tokens[i + 2].kind === "IDENT" &&
      tokens[i + 2].value === "true"
    ) {
      return true;
    }
  }
  return false;
}

function isSignalHandlerAt(tokens, i) {
  if (
    tokens[i].kind === "IDENT" &&
    tokens[i].value === "process" &&
    tokens[i + 1]?.kind === "OP" &&
    tokens[i + 1]?.value === "." &&
    tokens[i + 2]?.kind === "IDENT" &&
    (tokens[i + 2].value === "on" || tokens[i + 2].value === "once") &&
    tokens[i + 3]?.kind === "OP" &&
    tokens[i + 3]?.value === "("
  ) {
    const arg0 = tokens[i + 4];
    if (arg0?.kind === "STRING") {
      const inner = unquoteLiteral(arg0.value);
      if (inner && N9_SIG_NAMES.has(inner)) return true;
    }
    return false;
  }
  if (
    tokens[i].kind === "IDENT" &&
    tokens[i].value === "for" &&
    tokens[i + 1]?.kind === "OP" &&
    tokens[i + 1]?.value === "("
  ) {
    const closeParen = findMatchingClose(tokens, i + 1, "(", ")");
    if (closeParen < 0) return false;
    let mentionsSig = false;
    for (let j = i + 2; j < closeParen; j++) {
      if (tokens[j].kind === "STRING") {
        const inner = unquoteLiteral(tokens[j].value);
        if (inner && N9_SIG_NAMES.has(inner)) {
          mentionsSig = true;
          break;
        }
      }
    }
    if (!mentionsSig) return false;
    const bodyEnd =
      tokens[closeParen + 1]?.value === "{"
        ? findMatchingClose(tokens, closeParen + 1, "{", "}")
        : Math.min(tokens.length - 1, closeParen + 24);
    const limit = bodyEnd < 0 ? tokens.length - 1 : bodyEnd;
    for (let j = closeParen + 1; j + 3 <= limit; j++) {
      if (
        tokens[j].kind === "IDENT" &&
        tokens[j].value === "process" &&
        tokens[j + 1]?.value === "." &&
        (tokens[j + 2]?.value === "on" || tokens[j + 2]?.value === "once") &&
        tokens[j + 3]?.value === "("
      ) {
        return true;
      }
    }
  }
  return false;
}

function isGroupingOpenParen(tokens, openIdx) {
  if (openIdx <= 0) return true;
  const before = tokens[openIdx - 1];
  if (!before) return true;
  if (before.kind === "OP") {
    return before.value !== ")" && before.value !== "]";
  }
  if (before.kind === "IDENT") {
    return N9_GROUP_PAREN_PREV_KEYWORDS.has(before.value);
  }
  return false;
}

function findEnclosingValueContext(tokens, exprStart) {
  let pos = exprStart - 1;
  let ternaryNeedQuestion = 0;
  while (pos >= 0) {
    const t = tokens[pos];
    if (t.kind === "OP") {
      if (t.value === ")" || t.value === "]" || t.value === "}") {
        const open =
          t.value === ")"
            ? findMatchingOpen(tokens, pos, "(", ")")
            : t.value === "]"
              ? findMatchingOpen(tokens, pos, "[", "]")
              : findMatchingOpen(tokens, pos, "{", "}");
        if (open < 0) return null;
        pos = open - 1;
        continue;
      }
      if (t.value === ";") return null;
      if (t.value === "{" || t.value === "${") return null;
      if (t.value === "=") return { kind: "assign", idx: pos };
      if (t.value === "=>" || t.value === "[" || t.value === ",") return { kind: "pass", idx: pos };
      if (t.value === "(") {
        const callee = tokens[pos - 1];
        if (callee?.kind === "IDENT" && CONTROL_PARENS.has(callee.value)) return null;
        if (!isGroupingOpenParen(tokens, pos)) return { kind: "pass", idx: pos };
        pos--;
        continue;
      }
      if (t.value === ":") {
        let sawQ = false;
        let d = 0;
        for (let k = pos - 1; k >= 0; k--) {
          const kt = tokens[k];
          if (kt.kind === "OP") {
            if (kt.value === ")" || kt.value === "]" || kt.value === "}") d++;
            else if (
              kt.value === "(" ||
              kt.value === "[" ||
              kt.value === "{" ||
              kt.value === "${"
            ) {
              if (d === 0) break;
              d--;
            } else if (d === 0 && (kt.value === ";" || kt.value === ",")) {
              break;
            } else if (d === 0 && kt.value === "?") {
              sawQ = true;
              break;
            }
          }
        }
        if (sawQ) {
          ternaryNeedQuestion++;
          pos--;
          continue;
        }
        return { kind: "pass", idx: pos };
      }
      if (t.value === "?") {
        if (ternaryNeedQuestion > 0) ternaryNeedQuestion--;
        pos--;
        continue;
      }
      if (t.value === "&&" || t.value === "||" || t.value === "??") {
        pos--;
        continue;
      }
    }
    if (t.kind === "IDENT" && N9_EXPR_PASS_PREV.has(t.value)) {
      return { kind: "pass", idx: pos };
    }
    const next = tokens[pos + 1];
    if (next && next.line > t.line) {
      const tContinues =
        (t.kind === "OP" && N9_CONTINUATION_OPS.has(t.value)) ||
        (t.kind === "IDENT" && CONTINUATION_KEYWORDS.has(t.value));
      const nextContinues = next.kind === "OP" && CONTINUATION_NEXT_OPS.has(next.value);
      if (!tContinues && !nextContinues) return null;
    }
    pos--;
  }
  return null;
}

export function scanRuleN9Source(source, relPath, { tokens } = {}) {
  const normalized = relPath.split(path.sep).join("/");
  if (isTestFileName(normalized) || normalized === ARCH_CHECKER_SELF) return [];
  if (!source.includes("spawnSync") && !source.includes("detached")) return [];
  const codeTokens = tokens ?? lexJsLike(source);
  const findings = [];

  for (let i = 0; i < codeTokens.length; i++) {
    const tok = codeTokens[i];
    if (tok.kind !== "IDENT" || tok.value !== "spawnSync") continue;
    if (codeTokens[i + 1]?.kind !== "OP" || codeTokens[i + 1]?.value !== "(") continue;
    if (codeTokens[i - 1]?.kind === "IDENT" && codeTokens[i - 1]?.value === "function") continue;
    const closeIdx = findMatchingClose(codeTokens, i + 1, "(", ")");
    if (closeIdx < 0) continue;

    let callStart = i;
    while (
      callStart >= 2 &&
      codeTokens[callStart - 1]?.kind === "OP" &&
      (codeTokens[callStart - 1].value === "." || codeTokens[callStart - 1].value === "?.") &&
      codeTokens[callStart - 2]?.kind === "IDENT"
    ) {
      callStart -= 2;
    }

    let exprStart = callStart;
    let exprEnd = closeIdx;
    while (
      exprStart > 0 &&
      codeTokens[exprStart - 1]?.kind === "OP" &&
      codeTokens[exprStart - 1].value === "(" &&
      codeTokens[exprEnd + 1]?.kind === "OP" &&
      codeTokens[exprEnd + 1].value === ")" &&
      isGroupingOpenParen(codeTokens, exprStart - 1)
    ) {
      exprStart--;
      exprEnd++;
    }

    const after = codeTokens[exprEnd + 1];
    if (after?.kind === "OP" && (after.value === "." || after.value === "?.")) {
      const prop = codeTokens[exprEnd + 2];
      if (prop?.kind === "IDENT" && N9_STATUS_PROPS.has(prop.value)) continue;
      findings.push({
        rule: "N9",
        file: normalized,
        line: tok.line,
        token: `spawnSync().${prop?.value ?? "?"}`,
        detail: "spawnSync() property read directly without checking status, error, or signal",
      });
      continue;
    }
    if (after?.kind === "OP" && after.value === "[") {
      const keyTok = codeTokens[exprEnd + 2];
      const inner = keyTok?.kind === "STRING" ? unquoteLiteral(keyTok.value) : null;
      if (inner && N9_STATUS_PROPS.has(inner)) continue;
      findings.push({
        rule: "N9",
        file: normalized,
        line: tok.line,
        token: `spawnSync()[${keyTok?.value ?? "?"}]`,
        detail: "spawnSync() property read directly without checking status, error, or signal",
      });
      continue;
    }

    const before = codeTokens[exprStart - 1];
    let assignIdx = before?.kind === "OP" && before.value === "=" ? exprStart - 1 : -1;
    let passedViaOuter = false;

    if (assignIdx < 0) {
      if (before && N9_EXPR_PASS_PREV.has(before.value)) {
        if (
          before.value !== "(" ||
          !(
            codeTokens[exprStart - 2]?.kind === "IDENT" &&
            CONTROL_PARENS.has(codeTokens[exprStart - 2].value)
          )
        ) {
          passedViaOuter = true;
        }
      } else if (
        before?.kind === "OP" &&
        (before.value === "&&" ||
          before.value === "||" ||
          before.value === "??" ||
          before.value === "?" ||
          before.value === ":")
      ) {
        const ctx = findEnclosingValueContext(codeTokens, exprStart);
        if (ctx?.kind === "pass") {
          passedViaOuter = true;
        } else if (ctx?.kind === "assign") {
          assignIdx = ctx.idx;
        }
      }
    }

    if (assignIdx >= 0) {
      const lhsIdx = resolveAssignLhsIdx(codeTokens, assignIdx);
      const lhs = codeTokens[lhsIdx];
      if (lhs?.kind === "OP" && lhs.value === "}") {
        const openBrace = findMatchingOpen(codeTokens, lhsIdx, "{", "}");
        const hasCheck = openBrace >= 0 && destructuringHasStatusKey(codeTokens, openBrace, lhsIdx);
        if (!hasCheck) {
          findings.push({
            rule: "N9",
            file: normalized,
            line: tok.line,
            token: "spawnSync",
            detail: "destructured spawnSync() result ignores status, error, and signal",
          });
        }
        continue;
      }
      if (lhs?.kind === "IDENT") {
        const beforeLhs = codeTokens[lhsIdx - 1];
        if (beforeLhs?.kind === "OP" && (beforeLhs.value === "." || beforeLhs.value === "?.")) {
          continue;
        }
        if (!variableIsCheckedInBlock(codeTokens, exprEnd + 1, lhs.value)) {
          findings.push({
            rule: "N9",
            file: normalized,
            line: tok.line,
            token: lhs.value,
            detail: `spawnSync() result "${lhs.value}" never checks status, error, or signal`,
          });
        }
        continue;
      }
      continue;
    }

    if (passedViaOuter) continue;

    findings.push({
      rule: "N9",
      file: normalized,
      line: tok.line,
      token: "spawnSync",
      detail: "spawnSync() return value is discarded without checking status, error, or signal",
    });
  }

  if (source.includes("detached")) {
    const scopeStack = [{ firstDetachedSpawn: null, firstSigHandler: null }];
    const braceStack = [];
    const fnHeader = createFnHeaderState();

    const finishScope = (scope) => {
      if (
        scope.firstDetachedSpawn &&
        scope.firstSigHandler &&
        scope.firstDetachedSpawn.index < scope.firstSigHandler.index
      ) {
        findings.push({
          rule: "N9",
          file: normalized,
          line: scope.firstDetachedSpawn.line,
          token: "spawn(detached)",
          detail:
            "detached spawn() called before process SIGTERM/SIGINT handler is installed (install signal handlers before spawn)",
        });
      }
    };

    for (let i = 0; i < codeTokens.length; i++) {
      const tok = codeTokens[i];
      if (
        tok.kind === "IDENT" &&
        tok.value === "function" &&
        !isPropertyAccess(codeTokens, i) &&
        codeTokens[i + 1]?.value !== ":"
      ) {
        resetFnHeaderState(fnHeader);
        continue;
      }
      const fnAction = fnHeader.active ? stepFnHeader(fnHeader, tok) : "none";

      if (tok.kind === "OP" && (tok.value === "{" || tok.value === "${")) {
        let isFn = false;
        if (tok.value === "{") {
          const prev = codeTokens[i - 1];
          if (fnAction === "fn-body") {
            isFn = true;
          } else if (fnAction === "type-brace") {
            isFn = false;
          } else if (prev?.kind === "OP" && prev.value === "=>") {
            isFn = true;
          } else if (isMethodShorthandBrace(codeTokens, i)) {
            isFn = true;
          }
        }
        braceStack.push(isFn);
        if (isFn) scopeStack.push({ firstDetachedSpawn: null, firstSigHandler: null });
        continue;
      }

      if (tok.kind === "OP" && tok.value === "}") {
        const wasFn = braceStack.pop();
        if (wasFn && scopeStack.length > 1) {
          finishScope(scopeStack.pop());
        }
        continue;
      }

      const cur = scopeStack[scopeStack.length - 1];
      if (
        tok.kind === "IDENT" &&
        tok.value === "spawn" &&
        codeTokens[i + 1]?.kind === "OP" &&
        codeTokens[i + 1]?.value === "(" &&
        codeTokens[i - 1]?.value !== "function"
      ) {
        const closeIdx = findMatchingClose(codeTokens, i + 1, "(", ")");
        if (closeIdx > i && hasDetachedTrueArg(codeTokens, i + 1, closeIdx)) {
          cur.firstDetachedSpawn ??= { index: i, line: tok.line };
        }
      } else if (isSignalHandlerAt(codeTokens, i)) {
        cur.firstSigHandler ??= { index: i, line: tok.line };
      }
    }
    while (scopeStack.length > 0) finishScope(scopeStack.pop());
  }

  return findings;
}

function isConciseArrowAwait(tokens, awaitIdx) {
  let parenDepth = 0;
  let bracketDepth = 0;
  let braceDepth = 0;
  for (let i = awaitIdx - 1; i >= 0; i--) {
    const tok = tokens[i];
    const next = tokens[i + 1];
    if (
      parenDepth === 0 &&
      bracketDepth === 0 &&
      braceDepth === 0 &&
      next &&
      next.line > tok.line
    ) {
      const tokContinues =
        (tok.kind === "OP" && N9_CONTINUATION_OPS.has(tok.value)) ||
        (tok.kind === "IDENT" && CONTINUATION_KEYWORDS.has(tok.value));
      const nextContinues = next.kind === "OP" && CONTINUATION_NEXT_OPS.has(next.value);
      if (!tokContinues && !nextContinues) return false;
    }
    if (tok.kind === "OP") {
      if (tok.value === ")") {
        parenDepth++;
        continue;
      }
      if (tok.value === "(") {
        if (parenDepth > 0) parenDepth--;
        continue;
      }
      if (tok.value === "]") {
        bracketDepth++;
        continue;
      }
      if (tok.value === "[") {
        if (bracketDepth > 0) bracketDepth--;
        continue;
      }
      if (tok.value === "}") {
        braceDepth++;
        continue;
      }
      if (tok.value === "{" || tok.value === "${") {
        if (braceDepth > 0) {
          braceDepth--;
          continue;
        }
        return false;
      }
      if (parenDepth === 0 && bracketDepth === 0 && braceDepth === 0) {
        if (tok.value === "=>") return true;
        if (tok.value === ";" || tok.value === ",") return false;
      }
    } else if (
      tok.kind === "IDENT" &&
      parenDepth === 0 &&
      bracketDepth === 0 &&
      braceDepth === 0 &&
      STMT_BOUNDARY_KEYWORDS.has(tok.value)
    ) {
      return false;
    }
  }
  return false;
}

function conditionIsMainGuard(tokens, openParen, closeParen) {
  if (tokens[openParen + 1]?.kind === "OP" && tokens[openParen + 1].value === "!") {
    return false;
  }
  for (let i = openParen + 1; i < closeParen; i++) {
    const tok = tokens[i];
    if (
      tok.kind === "OP" &&
      tok.value === "!" &&
      tokens[i + 1]?.kind === "OP" &&
      tokens[i + 1].value === "("
    ) {
      const groupClose = findMatchingClose(tokens, i + 1, "(", ")");
      if (groupClose > i + 1 && groupClose < closeParen) {
        i = groupClose;
        continue;
      }
    }
    if (tok.kind === "IDENT" && tok.value === "isMain") {
      if (tokens[i - 1]?.kind === "OP" && tokens[i - 1].value === "!") {
        if (tokens[i + 1]?.kind === "OP" && tokens[i + 1].value === "(") {
          const callClose = findMatchingClose(tokens, i + 1, "(", ")");
          if (callClose > i + 1 && callClose < closeParen) i = callClose;
        }
        continue;
      }
      return true;
    }
    if (
      tok.kind === "OP" &&
      tok.value === "." &&
      tokens[i + 1]?.kind === "IDENT" &&
      tokens[i + 1]?.value === "meta"
    ) {
      if (tokens[i - 2]?.kind === "OP" && tokens[i - 2].value === "!") continue;
      return true;
    }
    if (
      tok.kind === "IDENT" &&
      tok.value === "main" &&
      tokens[i + 1]?.value !== "(" &&
      tokens[i - 1]?.value !== "."
    ) {
      if (tokens[i - 1]?.kind === "OP" && tokens[i - 1].value === "!") continue;
      return true;
    }
  }
  return false;
}

export function scanRuleN10Source(source, relPath, { tokens } = {}) {
  const normalized = relPath.split(path.sep).join("/");
  if (isTestFileName(normalized) || normalized === ARCH_CHECKER_SELF) return [];
  if (!source.includes("catch") && !source.includes("await")) return [];
  const codeTokens = tokens ?? lexJsLike(source);
  const findings = [];

  for (let i = 0; i < codeTokens.length; i++) {
    const tok = codeTokens[i];
    if (tok.kind !== "IDENT" || tok.value !== "catch") continue;
    let bodyIdx = i + 1;
    if (codeTokens[bodyIdx]?.kind === "OP" && codeTokens[bodyIdx]?.value === "(") {
      const closeParen = findMatchingClose(codeTokens, bodyIdx, "(", ")");
      if (closeParen < 0) continue;
      bodyIdx = closeParen + 1;
    }
    if (codeTokens[bodyIdx]?.kind === "OP" && codeTokens[bodyIdx]?.value === "{") {
      let inner = bodyIdx + 1;
      while (
        inner < codeTokens.length &&
        (codeTokens[inner].kind === "PRAGMA" ||
          (codeTokens[inner].kind === "OP" && codeTokens[inner].value === ";"))
      ) {
        inner++;
      }
      if (codeTokens[inner]?.kind === "OP" && codeTokens[inner]?.value === "}") {
        findings.push({
          rule: "N10",
          kind: "empty-catch",
          file: normalized,
          line: tok.line,
          token: "catch {}",
          detail: "empty catch block swallows errors silently",
        });
      }
    }
  }

  if (source.includes("await")) {
    const stack = [];
    const fnHeader = createFnHeaderState();
    let pendingMainGuard = false;
    let singleStmtMainGuardDepth = -1;
    let singleStmtStartIdx = -1;

    const inFn = () => stack.some((s) => s.isFn);
    const inMainGuard = () => singleStmtMainGuardDepth >= 0 || stack.some((s) => s.isMainGuard);

    for (let i = 0; i < codeTokens.length; i++) {
      const tok = codeTokens[i];

      if (singleStmtMainGuardDepth >= 0 && stack.length <= singleStmtMainGuardDepth) {
        if (tok.kind === "OP" && tok.value === ";") {
          singleStmtMainGuardDepth = -1;
          singleStmtStartIdx = -1;
          continue;
        }
        if (i > singleStmtStartIdx) {
          const prev = codeTokens[i - 1];
          if (prev && tok.line > prev.line) {
            const prevContinues =
              (prev.kind === "OP" && N9_CONTINUATION_OPS.has(prev.value)) ||
              (prev.kind === "IDENT" && CONTINUATION_KEYWORDS.has(prev.value));
            const nextContinues = tok.kind === "OP" && CONTINUATION_NEXT_OPS.has(tok.value);
            if (!prevContinues && !nextContinues) {
              singleStmtMainGuardDepth = -1;
              singleStmtStartIdx = -1;
            }
          }
        }
      }

      if (
        tok.kind === "IDENT" &&
        tok.value === "function" &&
        !isPropertyAccess(codeTokens, i) &&
        codeTokens[i + 1]?.value !== ":"
      ) {
        resetFnHeaderState(fnHeader);
        continue;
      }
      const fnAction = fnHeader.active ? stepFnHeader(fnHeader, tok) : "none";

      if (
        !inFn() &&
        tok.kind === "IDENT" &&
        tok.value === "if" &&
        codeTokens[i + 1]?.kind === "OP" &&
        codeTokens[i + 1]?.value === "("
      ) {
        const closeParen = findMatchingClose(codeTokens, i + 1, "(", ")");
        if (closeParen > i && conditionIsMainGuard(codeTokens, i + 1, closeParen)) {
          if (
            codeTokens[closeParen + 1]?.kind === "OP" &&
            codeTokens[closeParen + 1]?.value === "{"
          ) {
            pendingMainGuard = true;
          } else {
            singleStmtMainGuardDepth = stack.length;
            singleStmtStartIdx = closeParen + 1;
          }
          i = closeParen;
          continue;
        }
      }

      if (tok.kind === "OP" && (tok.value === "{" || tok.value === "${")) {
        let isFn = false;
        let isMainGuard = false;
        if (tok.value === "{") {
          const prev = codeTokens[i - 1];
          if (fnAction === "fn-body") {
            isFn = true;
          } else if (fnAction === "type-brace") {
            isFn = false;
          } else if (prev?.kind === "OP" && prev.value === "=>") {
            isFn = true;
          } else if (isMethodShorthandBrace(codeTokens, i)) {
            isFn = true;
          } else if (pendingMainGuard) {
            isMainGuard = true;
            pendingMainGuard = false;
          }
        }
        stack.push({ open: tok.value, isFn, isMainGuard });
        continue;
      }

      if (tok.kind === "OP" && tok.value === "}") {
        if (
          stack.length > 0 &&
          (stack[stack.length - 1].open === "{" || stack[stack.length - 1].open === "${")
        ) {
          stack.pop();
        }
        continue;
      }

      if (tok.kind === "OP" && tok.value === "(") {
        const prev = codeTokens[i - 1];
        const isArrowParen = prev?.kind === "OP" && prev.value === "=>";
        stack.push({ open: "(", isFn: isArrowParen, isMainGuard: false });
        continue;
      }

      if (tok.kind === "OP" && tok.value === ")") {
        if (stack.length > 0 && stack[stack.length - 1].open === "(") {
          stack.pop();
        }
        continue;
      }

      if (
        tok.kind === "IDENT" &&
        tok.value === "await" &&
        !(
          codeTokens[i - 1]?.kind === "OP" &&
          (codeTokens[i - 1].value === "." || codeTokens[i - 1].value === "?.")
        )
      ) {
        if (!inFn() && !inMainGuard() && !isConciseArrowAwait(codeTokens, i)) {
          findings.push({
            rule: "N10",
            kind: "top-level-await",
            file: normalized,
            line: tok.line,
            token: "await",
            detail:
              "unguarded top-level await executes side effects on module import; guard with isMain(import.meta.url)",
          });
        }
      }
    }
  }

  return findings;
}

function ratchetN10Kind(counts, baseline, label, baselineName) {
  const findings = [];
  const allFiles = new Set([...counts.keys(), ...Object.keys(baseline)]);
  for (const relPath of [...allFiles].sort()) {
    const actual = counts.get(relPath) ?? 0;
    const allowed = baseline[relPath] ?? 0;
    if (actual > allowed) {
      findings.push({
        rule: "N10",
        file: relPath,
        line: 1,
        token: label,
        detail:
          allowed === 0
            ? `new ${label} (${actual} site(s)); handle errors or guard CLI entry with isMain(import.meta.url)`
            : `${label} grew from ${allowed} to ${actual}; ${baselineName} only ratchets downward`,
      });
    } else if (actual < allowed) {
      findings.push({
        rule: "N10",
        file: relPath,
        line: 1,
        token: baselineName,
        detail:
          actual === 0
            ? `${label} dropped from ${allowed} to 0; remove "${relPath}" from ${baselineName}`
            : `${label} dropped from ${allowed} to ${actual}; lower ${baselineName}["${relPath}"] to ${actual}`,
      });
    }
  }
  return findings;
}

export function scanRuleN10(
  root = REPO_ROOT,
  files = collectNonTestJsFiles(root),
  {
    emptyCatchBaseline = N10_EMPTY_CATCH_BASELINE,
    tlaBaseline = N10_TOP_LEVEL_AWAIT_BASELINE,
    tokenCache,
  } = {},
) {
  const emptyCounts = new Map();
  const tlaCounts = new Map();
  for (const relPath of files) {
    const source = tokenCache
      ? tokenCache.source(relPath)
      : readFileSync(path.join(root, relPath), "utf8");
    if (!source.includes("catch") && !source.includes("await")) continue;
    const raw = scanRuleN10Source(
      source,
      relPath,
      tokenCache ? { tokens: tokenCache.codeTokens(relPath) } : {},
    );
    for (const item of raw) {
      if (item.kind === "empty-catch") {
        emptyCounts.set(relPath, (emptyCounts.get(relPath) ?? 0) + 1);
      } else if (item.kind === "top-level-await") {
        tlaCounts.set(relPath, (tlaCounts.get(relPath) ?? 0) + 1);
      }
    }
  }
  return [
    ...ratchetN10Kind(
      emptyCounts,
      emptyCatchBaseline,
      "empty catch block",
      "N10_EMPTY_CATCH_BASELINE",
    ),
    ...ratchetN10Kind(
      tlaCounts,
      tlaBaseline,
      "unguarded top-level await",
      "N10_TOP_LEVEL_AWAIT_BASELINE",
    ),
  ];
}

export function scanRuleN11Source(source, relPath, { tokens } = {}) {
  const normalized = relPath.split(path.sep).join("/");
  if (isTestFileName(normalized) || N11_EXEMPT.has(normalized)) return [];
  if (!source.includes("/home/") && !source.includes("/Users/")) return [];
  const codeTokens = tokens ?? lexJsLike(source);
  const findings = [];
  for (const tok of codeTokens) {
    if (!N11_STRING_KINDS.has(tok.kind)) continue;
    const hit = N11_LOCAL_HOME_RE.exec(tok.value);
    if (!hit) continue;
    findings.push({
      rule: "N11",
      file: normalized,
      line: tok.line,
      token: hit[0],
      detail: `hardcoded machine-local home path ${JSON.stringify(hit[0])}; derive from os.homedir(), path.join(), or ~/`,
    });
  }
  return findings;
}

export function scanRuleN7(root = REPO_ROOT, { sourcesByRel = null } = {}) {
  const findings = [];
  for (const relDir of ["scripts", ".agents"]) {
    const absDir = path.join(root, relDir);
    if (!existsSync(absDir)) continue;
    for (const entry of walkFiles(absDir, {
      baseDir: root,
      extensions: N7_SCRIPT_EXTENSIONS,
      skipDir: (_rel, name) => SKIP_DIRS.has(name),
    })) {
      if (N7_PKILL_EXCLUDED.has(entry.rel) || isTestFileName(entry.rel)) continue;
      const source =
        sourcesByRel?.get(entry.rel) ?? readFileSync(path.join(root, entry.rel), "utf8");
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

  const needN2 = ruleSet.has("N2");
  const needN3 = ruleSet.has("N3");
  const needN5 = ruleSet.has("N5");
  const needN6 = ruleSet.has("N6");
  const needN7 = ruleSet.has("N7");
  const needN8 = ruleSet.has("N8");
  const needN9 = ruleSet.has("N9");
  const needN10 = ruleSet.has("N10");
  const needN11 = ruleSet.has("N11");

  const n2Findings = [];
  const n3Findings = [];
  const n5Findings = [];
  const n6Findings = [];
  const n8Findings = [];
  const n9Findings = [];
  const n10EmptyCounts = needN10 ? new Map() : null;
  const n10TlaCounts = needN10 ? new Map() : null;
  const n11Findings = [];
  const sourcesByRel = needN7 ? new Map() : null;

  if (needN2 || needN3 || needN5 || needN6 || needN7 || needN8 || needN9 || needN10 || needN11) {
    for (const relPath of allJsFiles) {
      const isTest = isTestFileName(relPath);
      const isNonTest = !isTest && !relPath.startsWith("tests/");
      const runN2 =
        needN2 && isNonTest && !GODOT_RUNTIME_OWNERS.has(relPath) && relPath !== ARCH_CHECKER_SELF;
      const runN3 = needN3;
      const runN5 = needN5;
      const runN6 = needN6 && isTest;
      const runN8 = needN8 && isNonTest && !GODOT_RUNTIME_OWNERS.has(relPath);
      const runN9 = needN9 && isNonTest;
      const runN10 = needN10 && isNonTest;
      const runN11 = needN11 && isNonTest && !N11_EXEMPT.has(relPath);
      const cacheForN7 =
        needN7 &&
        (relPath.startsWith("scripts/") || relPath.startsWith(".agents/")) &&
        !N7_PKILL_EXCLUDED.has(relPath) &&
        !isTest;

      if (
        !runN2 &&
        !runN3 &&
        !runN5 &&
        !runN6 &&
        !runN8 &&
        !runN9 &&
        !runN10 &&
        !runN11 &&
        !cacheForN7
      )
        continue;

      const source = readFileSync(path.join(root, relPath), "utf8");
      if (cacheForN7) sourcesByRel.set(relPath, source);

      const doN2 = runN2 && (source.includes("GODOT_BIN") || source.includes("XDG_"));
      const doN3 = runN3 && (source.includes("//") || source.includes("/*"));
      const doN5 = runN5 && source.includes("process") && source.includes("env");
      const doN8 = runN8 && (source.includes("Env") || source.includes("XdgDataHome"));
      const doN9 = runN9 && (source.includes("spawnSync") || source.includes("detached"));
      const doN10 = runN10 && (source.includes("catch") || source.includes("await"));
      const doN11 = runN11 && (source.includes("/home/") || source.includes("/Users/"));
      const needCodeTokens = doN2 || doN5 || doN8 || doN9 || doN10 || doN11;

      let codeTokens = null;
      if (doN3) {
        const tokensWithComments = lexJsLike(source, { emitComments: true });
        n3Findings.push(...scanRuleN3Source(source, relPath, tokensWithComments));
        if (needCodeTokens) codeTokens = stripCommentTokens(tokensWithComments);
      } else if (needCodeTokens) {
        codeTokens = lexJsLike(source);
      }

      if (codeTokens) {
        if (doN2) n2Findings.push(...scanRuleN2Source(source, relPath, codeTokens));
        if (doN5) n5Findings.push(...scanRuleN5Source(source, relPath, codeTokens));
        if (doN8) {
          n8Findings.push(...scanRuleN8Source(source, relPath, N8_LEAVES_ITS_FOLDER, codeTokens));
        }
        if (doN9) n9Findings.push(...scanRuleN9Source(source, relPath, { tokens: codeTokens }));
        if (doN10) {
          for (const item of scanRuleN10Source(source, relPath, { tokens: codeTokens })) {
            if (item.kind === "empty-catch") {
              n10EmptyCounts.set(relPath, (n10EmptyCounts.get(relPath) ?? 0) + 1);
            } else if (item.kind === "top-level-await") {
              n10TlaCounts.set(relPath, (n10TlaCounts.get(relPath) ?? 0) + 1);
            }
          }
        }
        if (doN11) n11Findings.push(...scanRuleN11Source(source, relPath, { tokens: codeTokens }));
      }

      if (runN6) n6Findings.push(...scanRuleN6Source(source, relPath));
    }
  }

  if (needN2) findings.push(...n2Findings);
  if (needN3) findings.push(...n3Findings);
  if (needN5) findings.push(...n5Findings);
  if (needN6) findings.push(...n6Findings);
  if (needN7) findings.push(...scanRuleN7(root, { sourcesByRel }));
  if (needN8) findings.push(...n8Findings);
  if (needN9) findings.push(...n9Findings);
  if (needN10) {
    findings.push(
      ...ratchetN10Kind(
        n10EmptyCounts,
        N10_EMPTY_CATCH_BASELINE,
        "empty catch block",
        "N10_EMPTY_CATCH_BASELINE",
      ),
      ...ratchetN10Kind(
        n10TlaCounts,
        N10_TOP_LEVEL_AWAIT_BASELINE,
        "unguarded top-level await",
        "N10_TOP_LEVEL_AWAIT_BASELINE",
      ),
    );
  }
  if (needN11) findings.push(...n11Findings);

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
      `Node architecture checks passed: ${checkedFiles} JS/MJS files (${ALL_RULES.join(", ")}).`,
    );
  }
}
