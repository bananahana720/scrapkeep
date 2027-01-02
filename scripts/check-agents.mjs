import { existsSync, readFileSync, readdirSync, realpathSync, statSync } from "node:fs";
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
const ASTACK_PATTERN = /\bastack\b|\bA[- ]stack\b|\/home\/\w+\/\.config\/astack/i;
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
const RETIRED_SCRIPT_PREFILTER = new RegExp(
  RETIRED_SCRIPT_TOKENS.map(({ pattern }) => `(?:${pattern.source})`).join("|"),
  "i",
);
const SCRIPT_EXTS = new Set([".mjs", ".js", ".sh", ".py"]);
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

function normalizeLineEndings(text) {
  return text.includes("\r") ? text.replace(/\r\n/g, "\n") : text;
}

function readNormalized(file) {
  return normalizeLineEndings(readFileSync(file, "utf8"));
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

function walkAgentMarkdownFiles(absDir, dir, out = []) {
  for (const e of readdirSync(absDir, { withFileTypes: true })) {
    const rel = `${dir}/${e.name}`;
    if (e.isDirectory()) {
      walkAgentMarkdownFiles(path.join(absDir, e.name), rel, out);
    } else if (e.isFile() && e.name.endsWith(".md")) {
      if (rel.endsWith("/references/lessons.md")) continue;
      out.push(rel);
    }
  }
  return out;
}

function checkEntrypointsAndAstack(findings, root) {
  const entrypointText = new Map();
  for (const entry of ENTRYPOINT_FILES) {
    const abs = path.join(root, entry);
    if (!existsSync(abs)) {
      entrypointText.set(entry, null);
      continue;
    }
    const raw = readFileSync(abs);
    if (raw.byteLength > MAX_ENTRYPOINT_BYTES) {
      findings.fail(
        "entrypoints",
        entry,
        0,
        `${entry} exceeds ${MAX_ENTRYPOINT_BYTES} bytes (${raw.byteLength})`,
      );
    }
    const normalized = normalizeLineEndings(raw.toString("utf8"));
    entrypointText.set(entry, normalized);
    const lines = normalized.split("\n");
    if (lines.length > 0 && lines[lines.length - 1] === "") lines.pop();
    const lineCount = lines.length;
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
  const agentsDir = path.join(root, ".agents");
  if (existsSync(agentsDir)) walkAgentMarkdownFiles(agentsDir, ".agents", liveFiles);

  for (const rel of [...new Set(liveFiles)].sort()) {
    let text;
    if (entrypointText.has(rel)) {
      text = entrypointText.get(rel);
      if (text === null) continue;
    } else {
      const abs = path.join(root, rel);
      if (!existsSync(abs)) continue;
      text = readNormalized(abs);
    }
    if (!ASTACK_PATTERN.test(text) && !LOCAL_PATH_PATTERN.test(text)) continue;
    const lines = text.split("\n");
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

function walkScriptFiles(absDir, dir, out = []) {
  for (const e of readdirSync(absDir, { withFileTypes: true })) {
    const rel = `${dir}/${e.name}`;
    if (e.isDirectory()) {
      walkScriptFiles(path.join(absDir, e.name), rel, out);
    } else if (e.isFile() && SCRIPT_EXTS.has(path.extname(e.name))) {
      if (rel.includes(".test.") || rel === "scripts/check-agents.mjs") continue;
      out.push(rel);
    }
  }
  return out;
}

function checkScriptTokens(findings, root) {
  const files = [];
  for (const dir of ["scripts", "tools", "sketches/core-loop/tools"]) {
    const absDir = path.join(root, dir);
    if (existsSync(absDir)) walkScriptFiles(absDir, dir, files);
  }
  for (const rel of files.sort()) {
    const raw = readFileSync(path.join(root, rel), "utf8");
    if (!RETIRED_SCRIPT_PREFILTER.test(raw)) continue;
    const lines = normalizeLineEndings(raw).split("\n");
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

function checkSkillsConfig(findings, root) {
  const rel = ".agents/skills.json";
  const abs = path.join(root, rel);
  if (!existsSync(abs)) return;
  let parsed;
  try {
    parsed = JSON.parse(readNormalized(abs));
  } catch (err) {
    findings.fail("skills", rel, 1, `invalid JSON: ${err.message}`);
    return;
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    findings.fail("skills", rel, 1, "top-level .agents/skills.json must be a JSON object");
    return;
  }
  if (!Array.isArray(parsed.entries)) {
    findings.fail("skills", rel, 1, ".agents/skills.json entries must be an array");
    return;
  }
  const rootAbs = path.resolve(root);
  const rootReal = realpathSync(rootAbs);
  for (let i = 0; i < parsed.entries.length; i += 1) {
    const entry = parsed.entries[i];
    const p = typeof entry?.path === "string" ? entry.path.trim() : "";
    if (!p) {
      findings.fail("skills", rel, 1, `entries[${i}].path must be a non-empty string`);
      continue;
    }
    if (path.isAbsolute(p) || p.startsWith("~") || p.split(/[\\/]/).includes("..")) {
      findings.fail(
        "skills",
        rel,
        1,
        `entries[${i}].path must be a relative path inside the repository: ${p}`,
      );
      continue;
    }
    const target = path.resolve(rootAbs, p);
    const inside = path.relative(rootAbs, target);
    if (inside.startsWith("..") || path.isAbsolute(inside)) {
      findings.fail("skills", rel, 1, `entries[${i}].path escapes repository: ${p}`);
      continue;
    }
    if (!existsSync(target) || !statSync(target).isDirectory()) {
      findings.fail("skills", rel, 1, `entries[${i}].path directory does not exist: ${p}`);
      continue;
    }
    const relReal = path.relative(rootReal, realpathSync(target));
    if (relReal.startsWith("..") || path.isAbsolute(relReal)) {
      findings.fail("skills", rel, 1, `entries[${i}].path escapes repository: ${p}`);
    }
  }
}

export function checkAgents(root = scriptRoot) {
  const findings = new Findings();
  checkHooksFile(findings, root);
  checkSkillsConfig(findings, root);
  checkEntrypointsAndAstack(findings, root);
  checkScriptTokens(findings, root);
  checkClaudeSettings(findings, root);
  return findings.list;
}

function main() {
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

  const list = checkAgents(options.root);
  const failures = list.filter((f) => f.level === "failure");
  if (options.json) {
    console.log(JSON.stringify(list, null, 2));
  } else {
    for (const f of list) {
      console.log(`${f.level.toUpperCase()} ${f.check} ${f.file}:${f.line} ${f.message}`);
    }
    console.log(
      `check:agents ${failures.length ? "fail" : "pass"}: ${list.length} findings (${failures.length} failures, ${list.length - failures.length} warnings).`,
    );
  }
  process.exitCode = failures.length ? 1 : 0;
}

if (isMain(import.meta.url)) {
  try {
    main();
  } catch (err) {
    console.error("check:agents internal error: " + (err?.stack ?? err));
    process.exitCode = 2;
  }
}
