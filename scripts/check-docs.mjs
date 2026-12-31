import { spawnSync } from "node:child_process";
import { access, mkdir, readFile, readdir, writeFile } from "node:fs/promises";
import path from "node:path";

import { checkWeekly } from "./gate/weekly.mjs";
import { checkLedger } from "./known-failing.mjs";
import { REPO_ROOT } from "./lib/cli.mjs";
import { sha256Hex } from "./lib/fs-walk.mjs";
import {
  collectMarkdownAnchors,
  validateLocalMarkdownLinks,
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

async function checkLinks(docs, files) {
  const { checkedLinks, failures } = await validateLocalMarkdownLinks({
    root: docs.root,
    files,
    hasFile: (relativePath) => docs.hasFile(relativePath),
    loadDoc: (file) => docs.load(file),
  });
  for (const failure of failures) {
    docs.fail("links", failure.file, failure.line, failure.message);
  }
  return checkedLinks;
}

async function checkDocNpmScripts(docs, files) {
  const pkgPath = path.join(docs.root, "package.json");
  if (!(await exists(pkgPath))) return 0;
  let scripts;
  try {
    const pkg = JSON.parse(await readFile(pkgPath, "utf8"));
    scripts = new Set(Object.keys(pkg.scripts ?? {}));
  } catch (error) {
    docs.fail("npm-scripts", "package.json", 1, `invalid package.json: ${error?.message ?? error}`);
    return 0;
  }
  let checked = 0;
  for (const file of files) {
    const { content } = await docs.load(file);
    const lines = content.replace(/\r\n?/g, "\n").split("\n");
    for (const [index, line] of lines.entries()) {
      for (const match of line.matchAll(/\bnpm run ([a-z0-9][a-z0-9:_-]*)(?![\w:*-])/g)) {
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

const NAMED_FILE =
  /(?<![\w*./<-])(?:res:\/\/|\.\/)?((?:[\w-]+\/)*[\w-][\w.-]*\.(?:mjs|gd|py|sh|tscn|tres))\b(?![\w(])/g;
const notCode = (dir) => /(?:^|\/)(?:\.godot|node_modules|__pycache__|addons)$/.test(dir);
const CODE_FOLDERS = ["scripts", "tests", "tools", "sketches/core-loop", ".agents", ".claude"];

async function checkNamedFiles(docs, files) {
  const named = [];
  for (const file of files) {
    const { content } = await docs.load(file);
    for (const [index, line] of content.split("\n").entries())
      for (const [, name] of line.matchAll(NAMED_FILE)) named.push({ file, line: index + 1, name });
  }
  if (!named.length) return 0;
  const paths = new Set();
  for (const folder of CODE_FOLDERS)
    for (const found of await walk(docs.root, folder, () => true, notCode)) {
      const parts = found.split("/");
      for (let i = 0; i < parts.length; i++) paths.add(parts.slice(i).join("/"));
    }
  for (const { file, line, name } of named)
    if (!name.startsWith("artifacts/") && !paths.has(name) && !(await docs.hasFile(name)))
      docs.fail("named-files", file, line, `names ${name}, which is not in the repository`);
  return named.length;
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
  const links = await checkLinks(docs, files);
  await checkDocNpmScripts(docs, files);
  await checkNamedFiles(docs, files);
  const agentFindings = await checkAgentsStage(docs);
  const waveFindings = await checkWaveStateStage(docs);
  const sittingKitFindings = await checkSittingKitStage(docs);
  const ledgerFindings = await checkLedgerStage(docs);
  const manifest = {};
  for (const file of [...docs.cache.keys()].sort()) manifest[file] = docs.cache.get(file).sha256;
  const failures = docs.findings.filter((finding) => finding.level === "failure");
  const report = {
    result: failures.length ? "fail" : "pass",
    root: options.root,
    checked: {
      files: files.length,
      links,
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
      agentFindings +
      " agent findings, " +
      waveFindings +
      " wave-state findings, " +
      sittingKitFindings +
      " sitting-kit findings, " +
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
