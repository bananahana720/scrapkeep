import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";

const scriptRoot = REPO_ROOT;

const VALID_HOOK_EVENTS = new Set([
  "enabled",
  "SessionStart",
  "PreToolUse",
  "PostToolUse",
  "PreInvocation",
  "PostInvocation",
  "Stop",
]);
const ASTACK_PATTERN = /\bastack\b|\bA[- ]stack\b|\/home\/andrew\/\.config\/astack/i;
const LOCAL_PATH_PATTERN = /\/(?:Users|home)\/[A-Za-z0-9._-]+/;
const RETIRED_SCRIPT_TOKENS = [
  {
    pattern: /\bastack\b/i,
    message: "retired 'astack' reference; use pstack / ~/.local/share/tlc",
  },
  {
    pattern: /\bgpt-6-astra\b/,
    message: "retired 'gpt-6-astra' model pin; update to a current supported model",
  },
  {
    pattern: /\bclaude-opus-4-6\b/,
    message: "retired 'claude-opus-4-6' model pin; update to a current supported model",
  },
];
const RETIRED_SCRIPT_FAST_RE = /\bastack\b|\bgpt-6-astra\b|\bclaude-opus-4-6\b/i;
const SCRIPT_EXTS = new Set([".mjs", ".js", ".sh", ".py"]);
const SKIP_SCRIPT_DIRS = new Set([".git", "node_modules", ".venv", "__pycache__", "fixtures"]);
const ENTRYPOINT_FILES = ["AGENTS.md", "CLAUDE.md", "GEMINI.md"];
const MAX_ENTRYPOINT_BYTES = 4_096;
const MAX_ENTRYPOINT_LINES = 60;

function parseArguments(argv) {
  const options = { root: scriptRoot, json: false };
  for (let i = 0; i < argv.length; i += 1) {
    const flag = argv[i];
    if (flag === "--root") {
      const value = argv[i + 1];
      if (value === undefined) throw new Error("--root needs a directory");
      options.root = path.resolve(value);
      i += 1;
    } else if (flag === "--json") {
      options.json = true;
    } else {
      throw new Error("Unknown argument: " + flag);
    }
  }
  return options;
}

function readNormalized(file) {
  return readFileSync(file, "utf8").replace(/\r\n/g, "\n");
}

class Findings {
  constructor() {
    this.list = [];
  }
  fail(check, file, line, message) {
    this.list.push({ check, level: "failure", file, line, message });
  }
  warn(check, file, line, message) {
    this.list.push({ check, level: "warning", file, line, message });
  }
}

function checkHooksFile(findings, root) {
  const hooksRel = ".agents/hooks.json";
  const hooksPath = path.join(root, hooksRel);
  if (!existsSync(hooksPath)) return;
  let parsed;
  try {
    parsed = JSON.parse(readFileSync(hooksPath, "utf8"));
  } catch (err) {
    findings.fail("hooks", hooksRel, 1, `invalid JSON: ${err.message}`);
    return;
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    findings.fail("hooks", hooksRel, 1, "top-level hooks.json must be a JSON object");
    return;
  }
  for (const [hookName, spec] of Object.entries(parsed)) {
    if (!spec || typeof spec !== "object" || Array.isArray(spec)) {
      findings.fail("hooks", hooksRel, 1, `hook ${hookName} must be an object`);
      continue;
    }
    for (const [eventName, groups] of Object.entries(spec)) {
      if (!VALID_HOOK_EVENTS.has(eventName)) {
        findings.fail(
          "hooks",
          hooksRel,
          1,
          `hook ${hookName}: unknown event ${JSON.stringify(eventName)}`,
        );
        continue;
      }
      if (eventName === "enabled") continue;
      if (!Array.isArray(groups)) {
        findings.fail("hooks", hooksRel, 1, `hook ${hookName}.${eventName} must be an array`);
        continue;
      }
      for (const group of groups) {
        const handlers =
          eventName === "PreToolUse" || eventName === "PostToolUse" ? group?.hooks : [group];
        if (
          (eventName === "PreToolUse" || eventName === "PostToolUse") &&
          typeof group?.matcher !== "string"
        ) {
          findings.fail(
            "hooks",
            hooksRel,
            1,
            `hook ${hookName}.${eventName} entry missing string matcher`,
          );
        }
        if (!Array.isArray(handlers) || handlers.length === 0) {
          findings.fail(
            "hooks",
            hooksRel,
            1,
            `hook ${hookName}.${eventName} entry has no handlers`,
          );
          continue;
        }
        for (const handler of handlers) {
          if (typeof handler?.command !== "string" || !handler.command.trim()) {
            findings.fail(
              "hooks",
              hooksRel,
              1,
              `hook ${hookName}.${eventName} handler missing command`,
            );
            continue;
          }
          for (const m of handler.command.matchAll(/(?:^|\s)\.\/([^\s"'`]+)/g)) {
            const target = path.join(root, ".agents", m[1]);
            if (!existsSync(target)) {
              findings.fail(
                "hooks",
                hooksRel,
                1,
                `hook ${hookName}.${eventName} script does not exist: .agents/${m[1]}`,
              );
            }
          }
        }
      }
    }
  }
}

function walkAgentMarkdownFiles(root, dir, out = []) {
  const absDir = path.join(root, dir);
  if (!existsSync(absDir)) return out;
  for (const e of readdirSync(absDir, { withFileTypes: true })) {
    const rel = `${dir}/${e.name}`;
    if (e.isDirectory()) {
      walkAgentMarkdownFiles(root, rel, out);
    } else if (e.isFile() && e.name.endsWith(".md")) {
      if (rel.endsWith("/references/lessons.md")) continue;
      out.push(rel);
    }
  }
  return out;
}

function checkEntrypointsAndAstack(findings, root) {
  const entrypointLines = new Map();
  for (const entry of ENTRYPOINT_FILES) {
    const abs = path.join(root, entry);
    if (!existsSync(abs)) continue;
    const raw = readFileSync(abs);
    if (raw.byteLength > MAX_ENTRYPOINT_BYTES) {
      findings.fail(
        "entrypoints",
        entry,
        0,
        `${entry} exceeds ${MAX_ENTRYPOINT_BYTES} bytes (${raw.byteLength})`,
      );
    }
    const lines = raw.toString("utf8").replace(/\r\n/g, "\n").split("\n");
    entrypointLines.set(entry, lines);
    const lineCount =
      lines.length > 0 && lines[lines.length - 1] === "" ? lines.length - 1 : lines.length;
    if (lineCount > MAX_ENTRYPOINT_LINES) {
      findings.fail(
        "entrypoints",
        entry,
        lineCount,
        `${entry} exceeds ${MAX_ENTRYPOINT_LINES} lines (${lineCount})`,
      );
    }
  }

  const liveFiles = [...ENTRYPOINT_FILES, "README.md"];
  walkAgentMarkdownFiles(root, ".agents", liveFiles);

  for (const rel of [...new Set(liveFiles)].sort()) {
    let lines = entrypointLines.get(rel);
    if (!lines) {
      const abs = path.join(root, rel);
      if (!existsSync(abs)) continue;
      lines = readNormalized(abs).split("\n");
    }
    for (let i = 0; i < lines.length; i += 1) {
      if (ASTACK_PATTERN.test(lines[i])) {
        findings.fail(
          "astack",
          rel,
          i + 1,
          "dead astack reference in live configuration/skill/doc",
        );
      }
      if (LOCAL_PATH_PATTERN.test(lines[i])) {
        findings.fail(
          "local-path",
          rel,
          i + 1,
          "hardcoded local home path (/Users/ or /home/) in active agent doc",
        );
      }
    }
  }
}

function walkScriptFiles(root, dir, out = []) {
  const absDir = path.join(root, dir);
  if (!existsSync(absDir)) return out;
  for (const e of readdirSync(absDir, { withFileTypes: true })) {
    if (e.isDirectory()) {
      if (SKIP_SCRIPT_DIRS.has(e.name)) continue;
      walkScriptFiles(root, `${dir}/${e.name}`, out);
    } else if (e.isFile() && SCRIPT_EXTS.has(path.extname(e.name))) {
      const rel = `${dir}/${e.name}`;
      if (rel.includes(".test.") || rel === "scripts/check-agents.mjs") continue;
      out.push(rel);
    }
  }
  return out;
}

function checkScriptTokens(findings, root) {
  const files = [];
  for (const dir of ["scripts", "tools", "sketches/core-loop/tools"]) {
    walkScriptFiles(root, dir, files);
  }
  for (const rel of files.sort()) {
    const raw = readFileSync(path.join(root, rel), "utf8");
    if (!RETIRED_SCRIPT_FAST_RE.test(raw)) continue;
    const lines = raw.replace(/\r\n/g, "\n").split("\n");
    for (let i = 0; i < lines.length; i += 1) {
      for (const { pattern, message } of RETIRED_SCRIPT_TOKENS) {
        if (pattern.test(lines[i])) findings.fail("tokens", rel, i + 1, message);
      }
    }
  }
}

function checkClaudeSettings(findings, root) {
  const rel = ".claude/settings.json";
  const abs = path.join(root, rel);
  if (!existsSync(abs)) return;
  let parsed;
  try {
    parsed = JSON.parse(readNormalized(abs));
  } catch (err) {
    findings.fail("settings", rel, 0, `invalid JSON: ${err.message}`);
    return;
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    findings.fail("settings", rel, 0, "top-level .claude/settings.json must be a JSON object");
    return;
  }
  if (parsed.hooks && typeof parsed.hooks === "object" && !Array.isArray(parsed.hooks)) {
    for (const [eventName, groups] of Object.entries(parsed.hooks)) {
      if (!Array.isArray(groups)) continue;
      for (const group of groups) {
        const handlers = Array.isArray(group?.hooks) ? group.hooks : [];
        for (const handler of handlers) {
          if (typeof handler?.command !== "string") continue;
          for (const m of handler.command.matchAll(/"?\$CLAUDE_PROJECT_DIR"?\/([^\s"'`]+)/g)) {
            const target = path.join(root, m[1]);
            if (!existsSync(target)) {
              findings.fail("settings", rel, 0, `hook ${eventName} script does not exist: ${m[1]}`);
            }
          }
        }
      }
    }
  }
}

export async function checkAgents(root = scriptRoot) {
  const findings = new Findings();
  checkHooksFile(findings, root);
  checkEntrypointsAndAstack(findings, root);
  checkScriptTokens(findings, root);
  checkClaudeSettings(findings, root);
  const failures = findings.list.filter((f) => f.level === "failure").length;
  return {
    findings: findings.list,
    failures,
    warnings: findings.list.length - failures,
    passed: failures === 0,
  };
}

async function main() {
  let options;
  try {
    options = parseArguments(process.argv.slice(2));
  } catch (err) {
    console.error(err.message);
    process.exitCode = 2;
    return;
  }
  if (!existsSync(options.root)) {
    console.error("--root does not exist: " + options.root);
    process.exitCode = 2;
    return;
  }

  const { findings, failures, warnings } = await checkAgents(options.root);
  if (options.json) {
    console.log(JSON.stringify(findings, null, 2));
  } else {
    for (const f of findings) {
      console.log(`${f.level.toUpperCase()} ${f.check} ${f.file}:${f.line} ${f.message}`);
    }
    console.log(
      `check:agents ${failures ? "fail" : "pass"}: ${findings.length} findings (${failures} failures, ${warnings} warnings).`,
    );
  }
  process.exitCode = failures ? 1 : 0;
}

if (isMain(import.meta.url)) {
  try {
    await main();
  } catch (err) {
    console.error("check:agents internal error: " + (err?.stack ?? err));
    process.exitCode = 2;
  }
}
