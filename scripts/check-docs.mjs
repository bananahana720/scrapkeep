import { spawnSync } from "node:child_process";
import { access, mkdir, readFile, readdir, writeFile } from "node:fs/promises";
import path from "node:path";

import { checkWeekly } from "./gate/weekly.mjs";
import { checkLedger } from "./known-failing.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";
import { sha256Hex } from "./lib/fs-walk.mjs";
import {
  collectMarkdownAnchors,
  extractLocalLinks,
  isValidLineAnchor,
  visibleMarkdownLines,
} from "./lib/markdown.mjs";
import { lexJsLike } from "./token-diff.mjs";
import { checkWaveState } from "./wave-state.mjs";

const scriptRoot = REPO_ROOT;
const limits =
  "Structural documentation checks only. No build, runtime, browser or remote check is implied; link targets are checked for existence and anchors, not for content correctness.";

function parseArguments(argv) {
  const options = { root: scriptRoot, report: null };
  for (let index = 0; index < argv.length; index++) {
    const flag = argv[index];
    const value = argv[index + 1];
    if (flag === "--root" && value) options.root = path.resolve(value);
    else if (flag === "--report" && value) options.report = path.resolve(value);
    else throw new Error("Unknown argument: " + flag);
    index++;
  }
  options.report ??= path.join(options.root, "artifacts/local/check-docs/report.json");
  return options;
}

async function exists(file) {
  try {
    await access(file);
    return true;
  } catch {
    return false;
  }
}

async function walk(root, directory, keep, skipDir = () => false) {
  const files = [];
  const absolute = path.join(root, directory);
  if (!(await exists(absolute))) return files;
  for (const item of await readdir(absolute, { withFileTypes: true })) {
    const file = path.posix.join(directory, item.name);
    if (item.isDirectory()) {
      if (skipDir(file)) continue;
      files.push(...(await walk(root, file, keep, skipDir)));
    } else if (item.isFile() && keep(file)) {
      files.push(file);
    }
  }
  return files;
}

const PRUNE_EXACT_DIRS = new Set([
  "artifacts/local",
  "tests/fixtures",
  "sketches/core-loop/addons",
]);
const PRUNE_DIR_NAMES = new Set([
  ".git",
  "node_modules",
  ".godot",
  "dist",
  "build",
  ".venv",
  "__pycache__",
]);

function shouldSkipDir(dir) {
  return (
    PRUNE_EXACT_DIRS.has(dir) ||
    dir === "artifacts/local" ||
    dir.endsWith("/artifacts/local") ||
    PRUNE_DIR_NAMES.has(path.posix.basename(dir))
  );
}

async function markdownFiles(root) {
  const files = await walk(root, "", (file) => file.endsWith(".md"), shouldSkipDir);
  return files.sort();
}

class Documents {
  constructor(root) {
    this.root = root;
    this.cache = new Map();
    this.existsCache = new Map();
    this.findings = [];
  }

  async hasFile(relativePath) {
    if (!this.existsCache.has(relativePath)) {
      this.existsCache.set(relativePath, await exists(path.join(this.root, relativePath)));
    }
    return this.existsCache.get(relativePath);
  }

  async load(file) {
    if (!this.cache.has(file)) {
      const content = await readFile(path.join(this.root, file), "utf8");
      const lines = visibleMarkdownLines(content);
      this.cache.set(file, {
        content,
        lines,
        lineCount: content.replace(/\r\n?/g, "\n").split("\n").length,
        anchors: collectMarkdownAnchors(content),
        sha256: sha256Hex(content),
      });
    }
    return this.cache.get(file);
  }

  fail(check, file, line, message) {
    this.findings.push({ check, level: "failure", file, line, message });
  }

  info(check, file, line, message) {
    this.findings.push({ check, level: "info", file, line, message });
  }
}

async function checkLinks(docs, file) {
  const { lines } = await docs.load(file);
  let checked = 0;
  for (const { line: number, target } of extractLocalLinks(lines)) {
    checked++;
    if (target.startsWith("/")) {
      docs.fail(
        "links",
        file,
        number,
        "non-portable absolute link: " +
          target +
          "; replace with a repo-relative path from this file",
      );
      continue;
    }
    const [rawPath, rawAnchor] = target.split("#");
    let anchor = "";
    let decodedPath = "";
    try {
      anchor = rawAnchor ? decodeURIComponent(rawAnchor) : "";
      decodedPath = rawPath ? decodeURIComponent(rawPath) : "";
    } catch {
      docs.fail("links", file, number, "malformed percent-encoding in link: " + target);
      continue;
    }
    let targetFile = file;
    if (decodedPath) {
      targetFile = path.posix.normalize(path.posix.join(path.posix.dirname(file), decodedPath));
      if (targetFile === ".." || targetFile.startsWith("../")) {
        docs.fail("links", file, number, "link escapes repository: " + target);
        continue;
      }
      if (!(await docs.hasFile(targetFile))) {
        docs.fail(
          "links",
          file,
          number,
          "missing link target: " + target + "; update to an existing repo-relative path",
        );
        continue;
      }
    }
    if (!anchor || !targetFile.endsWith(".md")) continue;
    const { anchors, lineCount } = await docs.load(targetFile);
    if (!anchors.has(anchor) && !isValidLineAnchor(anchor, lineCount))
      docs.fail(
        "links",
        file,
        number,
        "broken anchor: " + target + " (no heading or <a id> for #" + anchor + ")",
      );
  }
  return checked;
}

async function checkDocNpmScripts(docs, files) {
  const pkgPath = path.join(docs.root, "package.json");
  if (!(await exists(pkgPath))) return 0;
  let scripts;
  try {
    const pkg = JSON.parse(await readFile(pkgPath, "utf8"));
    scripts = new Set(Object.keys(pkg.scripts ?? {}));
  } catch {
    return 0;
  }
  let checked = 0;
  for (const file of files) {
    if (file.includes("/") && !file.startsWith("project-guide/handoff/")) continue;
    const { content } = await docs.load(file);
    const lines = content.replace(/\r\n?/g, "\n").split("\n");
    for (const [index, line] of lines.entries()) {
      for (const match of line.matchAll(/\bnpm run ([a-z0-9][a-z0-9:_-]*)/g)) {
        const scriptName = match[1];
        checked++;
        if (!scripts.has(scriptName)) {
          docs.fail(
            "npm-scripts",
            file,
            index + 1,
            `unknown npm script: npm run ${scriptName} (not in package.json#scripts)`,
          );
        }
      }
    }
  }
  return checked;
}

async function checkSkillsStage(docs) {
  const script = path.join(scriptRoot, "scripts/check-skills.mjs");
  if (!(await exists(script))) return 0;
  if (!(await exists(path.join(docs.root, ".agents/skills")))) return 0;
  const timeoutMs = 30_000;
  const result = spawnSync(process.execPath, [script, "--root", docs.root, "--json"], {
    encoding: "utf8",
    timeout: timeoutMs,
  });
  if (result.error?.code === "ETIMEDOUT") {
    docs.fail(
      "skills",
      "scripts/check-skills.mjs",
      0,
      "did not finish within " + timeoutMs / 1000 + "s and was killed",
    );
    return 0;
  }
  if (result.status === null) {
    docs.fail(
      "skills",
      "scripts/check-skills.mjs",
      0,
      "did not finish: " + (result.error?.message ?? result.signal),
    );
    return 0;
  }
  let findings;
  try {
    findings = JSON.parse(result.stdout);
  } catch {
    docs.fail(
      "skills",
      "scripts/check-skills.mjs",
      0,
      "did not print a JSON findings array (exit " +
        result.status +
        "): " +
        (result.stderr || result.stdout).slice(0, 200),
    );
    return 0;
  }
  for (const finding of findings) {
    const message = "[" + finding.check + "] " + finding.message;
    if (finding.level === "failure") docs.fail("skills", finding.file, finding.line, message);
    else docs.info("skills", finding.file, finding.line, message);
  }
  return findings.length;
}

async function checkAgentsStage(docs) {
  const script = path.join(scriptRoot, "scripts/check-agents.mjs");
  if (!(await exists(script))) return 0;
  if (!(await exists(path.join(docs.root, ".agents")))) return 0;
  const timeoutMs = 30_000;
  const result = spawnSync(process.execPath, [script, "--root", docs.root, "--json"], {
    encoding: "utf8",
    timeout: timeoutMs,
  });
  if (result.status === null) {
    docs.fail(
      "agents",
      "scripts/check-agents.mjs",
      0,
      "did not finish: " + (result.error?.message ?? result.signal),
    );
    return 0;
  }
  let findings;
  try {
    findings = JSON.parse(result.stdout);
  } catch {
    docs.fail(
      "agents",
      "scripts/check-agents.mjs",
      0,
      "did not print a JSON findings array (exit " +
        result.status +
        "): " +
        (result.stderr || result.stdout).slice(0, 200),
    );
    return 0;
  }
  for (const finding of findings) {
    const message = "[" + finding.check + "] " + finding.message;
    if (finding.level === "failure") docs.fail("agents", finding.file, finding.line, message);
    else docs.info("agents", finding.file, finding.line, message);
  }
  return findings.length;
}

async function checkWaveStateStage(docs) {
  const findings = await checkWaveState(docs.root);
  for (const finding of findings) {
    if (finding.level === "failure")
      docs.fail("wave-state", finding.file, finding.line, finding.message);
    else docs.info("wave-state", finding.file, finding.line, finding.message);
  }
  return findings.filter((finding) => finding.level === "failure").length;
}

const RULINGS_FILE = "project-guide/handoff/DECISIONS.md";
async function checkRulingLetters(docs) {
  try {
    await access(path.join(docs.root, RULINGS_FILE));
  } catch {
    return;
  }
  const { lines } = await docs.load(RULINGS_FILE);
  const seen = new Map();
  let replaced = false;
  for (const [index, line] of lines.entries()) {
    if (line.startsWith("## ")) replaced = /^## Replaced rulings\b/.test(line);
    if (replaced) continue;
    const match = /^\| Ruling ([a-z]{1,2})[,:]/.exec(line);
    if (!match) continue;
    const [, letter] = match;
    if (seen.has(letter))
      docs.fail(
        "rulings",
        RULINGS_FILE,
        index + 1,
        `ruling ${letter} already names the row on line ${seen.get(letter)}; give this ruling the next free letter`,
      );
    else seen.set(letter, index + 1);
  }
}

const SITTING_KIT_AREAS = "project-guide/handoff/sitting-kit/areas.js";
const RAW_CLI_FLAG_RE = /--[a-z][a-z0-9-]*=[^\s,;)"'`]*/g;
const INTERNAL_GD_RE = /\b[a-z][a-z0-9_]*\.gd\b/g;
const INTERNAL_SYMBOL_RE =
  /\b(?:Palette|WorldLook)\.[A-Za-z_]+\b|\b[A-Z]{2,}_[A-Z0-9_]{2,}\b|\b[a-z]+_[a-z]+_[a-z_]+\b/g;

function unquoteJsToken(raw) {
  if (!raw || raw.length < 2) return "";
  const first = raw[0];
  if (first === '"' && raw.endsWith('"')) {
    try {
      return JSON.parse(raw);
    } catch {
      return raw.slice(1, -1);
    }
  }
  if ((first === "'" && raw.endsWith("'")) || (first === "`" && raw.endsWith("`"))) {
    return raw.slice(1, -1);
  }
  return "";
}

async function checkSittingKitStage(docs) {
  if (!(await exists(path.join(docs.root, SITTING_KIT_AREAS)))) return 0;
  const source = await readFile(path.join(docs.root, SITTING_KIT_AREAS), "utf8");
  const tokens = lexJsLike(source);
  let findingsCount = 0;
  for (let i = 0; i + 2 < tokens.length; i++) {
    const keyTok = tokens[i];
    const keyName =
      keyTok.kind === "IDENT"
        ? keyTok.value
        : keyTok.kind === "STRING"
          ? unquoteJsToken(keyTok.value)
          : "";
    if (keyName !== "try" && keyName !== "where") continue;
    if (tokens[i + 1].kind !== "OP" || tokens[i + 1].value !== ":") continue;
    if (tokens[i + 2].kind !== "OP" || tokens[i + 2].value !== "[") continue;
    let depth = 1;
    let j = i + 3;
    while (j < tokens.length && depth > 0) {
      const tok = tokens[j];
      if (tok.kind === "OP" && tok.value === "[") depth++;
      else if (tok.kind === "OP" && tok.value === "]") depth--;
      else if (depth === 1 && tok.kind === "STRING") {
        const text = unquoteJsToken(tok.value);
        for (const cli of text.matchAll(RAW_CLI_FLAG_RE)) {
          docs.fail(
            "sitting-kit",
            SITTING_KIT_AREAS,
            tok.line,
            `raw CLI flag '${cli[0]}' in sitting-kit '${keyName}' prompt; describe player action instead`,
          );
          findingsCount++;
        }
        for (const gd of text.matchAll(INTERNAL_GD_RE)) {
          docs.fail(
            "sitting-kit",
            SITTING_KIT_AREAS,
            tok.line,
            `internal script filename '${gd[0]}' in sitting-kit '${keyName}' prompt; describe player-facing surface instead`,
          );
          findingsCount++;
        }
        for (const sym of text.matchAll(INTERNAL_SYMBOL_RE)) {
          docs.fail(
            "sitting-kit",
            SITTING_KIT_AREAS,
            tok.line,
            `internal code identifier '${sym[0]}' in sitting-kit '${keyName}' prompt; describe player-facing cue instead`,
          );
          findingsCount++;
        }
      }
      j++;
    }
    i = j - 1;
  }
  return findingsCount;
}

async function checkLedgerStage(docs) {
  const findings = await checkLedger(docs.root, { requireChecks: true });
  for (const finding of findings) {
    if (finding.level === "failure")
      docs.fail("known-failing", finding.file, finding.line, finding.message);
    else docs.info("known-failing", finding.file, finding.line, finding.message);
  }
  for (const finding of checkWeekly(docs.root)) {
    findings.push(finding);
    docs.fail("weekly-list", finding.file, finding.line, finding.message);
  }
  return findings.filter((finding) => finding.level === "failure").length;
}

async function main() {
  const options = parseArguments(process.argv.slice(2));
  const docs = new Documents(options.root);
  const files = await markdownFiles(options.root);
  let links = 0;
  for (const file of files) links += await checkLinks(docs, file);
  await checkDocNpmScripts(docs, files);
  const skillFindings = await checkSkillsStage(docs);
  const agentFindings = await checkAgentsStage(docs);
  const waveFindings = await checkWaveStateStage(docs);
  const sittingKitFindings = await checkSittingKitStage(docs);
  const ledgerFindings = await checkLedgerStage(docs);
  await checkRulingLetters(docs);
  const manifest = {};
  for (const file of [...docs.cache.keys()].sort()) manifest[file] = docs.cache.get(file).sha256;
  const failures = docs.findings.filter((finding) => finding.level === "failure");
  const report = {
    result: failures.length ? "fail" : "pass",
    root: options.root,
    checked: {
      files: files.length,
      links,
      skillFindings,
      agentFindings,
      waveFindings,
      sittingKitFindings,
      ledgerFindings,
    },
    failures: failures.length,
    findings: docs.findings,
    manifest,
    limits,
  };
  await mkdir(path.dirname(options.report), { recursive: true });
  await writeFile(options.report, JSON.stringify(report, null, 2) + "\n");
  for (const finding of docs.findings)
    console.log(
      finding.level.toUpperCase() +
        " " +
        finding.check +
        " " +
        finding.file +
        ":" +
        finding.line +
        " " +
        finding.message,
    );
  console.log(
    "check:docs " +
      report.result +
      ": " +
      files.length +
      " Markdown files, " +
      links +
      " local links, " +
      skillFindings +
      " skill findings, " +
      agentFindings +
      " agent findings, " +
      waveFindings +
      " wave-state findings, " +
      ledgerFindings +
      " known-failing findings, " +
      failures.length +
      " failures. Report: " +
      options.report,
  );
  console.log(limits);
  process.exitCode = failures.length ? 1 : 0;
}

try {
  await main();
} catch (error) {
  console.error("check:docs internal error: " + (error?.stack ?? error));
  process.exitCode = 2;
}
