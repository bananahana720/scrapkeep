import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, realpathSync, statSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { mayChangeGitHub } from "./github-reads.mjs";
import { isSiblingCheckout } from "./sibling-checkout.mjs";
import { queueRefusal, shellWords } from "./queue-rule.mjs";

// quirk: The pattern also covers the folders above the saves; engine builds and export templates in there stay open for tools.
const LIVE_SAVE_SEGMENT =
  /(?:\.local\/share\/godot|Library\/Application(?:\\|\s)+Support\/Godot)(?:\/app|\/?(?:$|[\s"'`;|&()<>*?{[]))/i;
const SCRATCH_ARTIFACTS_PREFIX = /(?:^|\/)artifacts\/local(?:\/|$)/;
const ANTIGRAVITY_BRAIN_RE = /(?:^|\/)(?:\.gemini\/antigravity|antigravity-acp)\/brain(?:\/|$)/;
const SHARED_CONFIG_PATH_RE = /^\/(?:home|Users)\/[^/]+\/(\.config|\.claude)(?:\/|$)/;
const DOT_GODOT_SEGMENT = /(?:^|\/)\.godot(?:\/|$)/;
const DOT_GODOT_TRANSFER_CMDS = new Set(["cp", "rsync", "mv", "ln"]);
const ENV_ASSIGN_RE = /^([A-Za-z_][A-Za-z0-9_]*)=(.*)$/;
const SAVE_ISOLATION_VAR_RE = /^(?:HOME|XDG_DATA_HOME)$/;
const GODOT_BIN_CMD_RE = /^(?:godot4?|godot[_-]?v?\d.*)$/i;
const GODOT_BIN_VAR_RE = /^\$(?:GODOT_BIN|\{GODOT_BIN(?:[:?+-][^}]*)?\})$/;
const RSYNC_FILTER_VALUE_FLAGS = new Set(["--exclude", "--exclude-from", "--filter", "-f"]);
const ENGINE_VERSION_LINE_RE = /^(?:config_version|config\/features|3d\/physics_engine)\s*=/;
const ENGINE_VERSION_TEXT_RE =
  /(?:^|[\r\n])\s*(?:config_version|config\/features|3d\/physics_engine)\s*=/;
const GIT_MUTATING_SUBCOMMANDS = new Set([
  "add",
  "am",
  "apply",
  "branch",
  "checkout",
  "cherry-pick",
  "clean",
  "commit",
  "config",
  "merge",
  "mv",
  "pull",
  "rebase",
  "reset",
  "restore",
  "revert",
  "rm",
  "stash",
  "switch",
  "tag",
]);
const GIT_WORK_KEEPING_SUBCOMMANDS = new Set([
  "add",
  "am",
  "apply",
  "cherry-pick",
  "commit",
  "merge",
  "mv",
  "pull",
  "revert",
]);
const REMOVE_CMDS = new Set(["rm", "rmdir", "mv"]);
const DIRECT_MUTATE_CMDS = new Set(["rm", "mkdir", "rmdir", "touch", "truncate", "tee"]);
const MODE_MUTATE_CMDS = new Set(["chmod", "chown", "chgrp"]);
const DEST_MUTATE_CMDS = new Set(["cp", "mv", "ln", "rsync", "install"]);
const PARENT_TRAVERSAL = /(?:^|\/)\.\.(?:\/|$)/;
const SHELL_EXPANSION = /[{}*$?[\]`\\'"]/;
const NPM_PUBLISH = /\bnpm\s+publish\b/;
const GH_REPO_DELETE = /\bgh\s+repo\s+delete\b/;
const PKILL_F = /\bpkill\b[^\n;|&]*\s-[a-zA-Z0-9]*f\b/;
const NPM_PKG_MUTATE =
  /\bnpm\s+(?:install|i|uninstall|remove|rm|add|update|up|pkg\s+(?:set|delete))(?:\s|$)/;

const FILE_WRITE_TOOLS = new Set([
  "edit_file",
  "write_file",
  "write_to_file",
  "replace_file_content",
  "multi_replace_file_content",
  "Edit",
  "Write",
  "MultiEdit",
  "NotebookEdit",
]);

const SHELL_TOOLS = new Set(["run_command", "Bash"]);

const FILE_READ_SEARCH_TOOLS = new Set([
  "read_file",
  "view_file",
  "view_file_outline",
  "view_code_item",
  "grep_search",
  "find_by_name",
  "list_dir",
  "Read",
  "Grep",
  "Glob",
]);

const GIT_GLOBAL_VALUE_FLAGS = new Set([
  "-C",
  "-c",
  "--git-dir",
  "--work-tree",
  "--namespace",
  "--super-prefix",
  "--config-env",
  "--exec-path",
]);

function allow(reason = "Allowed by Scrapkeep PreToolUse safety gate.") {
  return { decision: "allow", reason };
}

function deny(reason) {
  return { decision: "deny", reason };
}

function ask(reason) {
  return { decision: "ask", reason };
}

function splitShellSegments(commandLine) {
  const str = String(commandLine);
  const segments = [];
  let cur = "";
  let inSingle = false;
  let inDouble = false;
  for (let i = 0; i < str.length; i += 1) {
    const ch = str[i];
    if (inSingle) {
      cur += ch;
      if (ch === "'") inSingle = false;
      continue;
    }
    if (inDouble) {
      cur += ch;
      if (ch === "\\" && i + 1 < str.length) {
        cur += str[i + 1];
        i += 1;
      } else if (ch === '"') {
        inDouble = false;
      }
      continue;
    }
    if (ch === "\\" && i + 1 < str.length) {
      cur += ch + str[i + 1];
      i += 1;
      continue;
    }
    if (ch === "'") {
      inSingle = true;
      cur += ch;
      continue;
    }
    if (ch === '"') {
      inDouble = true;
      cur += ch;
      continue;
    }
    if (ch === "\n" || ch === ";") {
      if (cur.trim()) segments.push(cur.trim());
      cur = "";
      continue;
    }
    if (ch === "&" && str[i + 1] === "&") {
      if (cur.trim()) segments.push(cur.trim());
      cur = "";
      i += 1;
      continue;
    }
    if (ch === "|") {
      if (cur.trim()) segments.push(cur.trim());
      cur = "";
      if (str[i + 1] === "|") i += 1;
      continue;
    }
    cur += ch;
  }
  if (cur.trim()) segments.push(cur.trim());
  return segments;
}

function tokenize(segment) {
  const tokens = [];
  const re = /"((?:\\.|[^"])*)"|'([^']*)'|((?:\\.|[^\s"'])+)/g;
  let m;
  while ((m = re.exec(segment)) !== null) {
    tokens.push(m[1] ?? m[2] ?? m[3]);
  }
  return tokens;
}

function isAllowedScratchSavePath(part) {
  if (PARENT_TRAVERSAL.test(part) || SHELL_EXPANSION.test(part) || part.startsWith("~")) {
    return false;
  }
  const scratchMatch = SCRATCH_ARTIFACTS_PREFIX.exec(part);
  if (!scratchMatch) return false;
  const liveMatch = LIVE_SAVE_SEGMENT.exec(part);
  if (!liveMatch) return true;
  return scratchMatch.index < liveMatch.index;
}

function touchesLiveSaveFilePath(filePath) {
  const str = String(filePath).replace(/\\/g, "/");
  if (!LIVE_SAVE_SEGMENT.test(str)) return false;
  return !isAllowedScratchSavePath(str);
}

function touchesLiveSavePath(text) {
  const str = String(text);
  if (!LIVE_SAVE_SEGMENT.test(str)) return false;
  let sawLivePart = false;
  for (const token of tokenize(str)) {
    for (const part of token.split(/[=<>|;&()]+/).filter(Boolean)) {
      if (!LIVE_SAVE_SEGMENT.test(part)) continue;
      sawLivePart = true;
      if (isAllowedScratchSavePath(part)) continue;
      return true;
    }
  }
  return !sawLivePart;
}

function isPlainObject(value) {
  return Boolean(value) && typeof value === "object" && !Array.isArray(value);
}

function applyFileEditArgs(beforeText, args) {
  const fullContent = args.Content ?? args.CodeContent ?? args.content;
  if (typeof fullContent === "string") {
    return args.Append === true ? beforeText + fullContent : fullContent;
  }
  if (typeof args.Target === "string" && typeof args.Replacement === "string") {
    if (!beforeText.includes(args.Target)) return null;
    return beforeText.replaceAll(args.Target, args.Replacement);
  }
  if (typeof args.TargetContent === "string" && typeof args.ReplacementContent === "string") {
    if (!beforeText.includes(args.TargetContent)) return null;
    return beforeText.replaceAll(args.TargetContent, args.ReplacementContent);
  }
  if (Array.isArray(args.Edits) && args.Edits.length > 0) {
    let cur = beforeText;
    for (const edit of args.Edits) {
      const target = edit?.Target;
      const replacement = edit?.Replacement;
      if (typeof target !== "string" || typeof replacement !== "string" || !cur.includes(target)) {
        return null;
      }
      cur = cur.replaceAll(target, replacement);
    }
    return cur;
  }
  if (Array.isArray(args.ReplacementChunks) && args.ReplacementChunks.length > 0) {
    let cur = beforeText;
    for (const chunk of args.ReplacementChunks) {
      const target = chunk?.TargetContent;
      const replacement = chunk?.ReplacementContent;
      if (typeof target !== "string" || typeof replacement !== "string" || !cur.includes(target)) {
        return null;
      }
      cur = cur.replaceAll(target, replacement);
    }
    return cur;
  }
  if (typeof args.old_string === "string" && typeof args.new_string === "string") {
    if (!beforeText.includes(args.old_string)) return null;
    return beforeText.replaceAll(args.old_string, args.new_string);
  }
  if (Array.isArray(args.edits) && args.edits.length > 0) {
    let cur = beforeText;
    for (const edit of args.edits) {
      const target = edit?.old_string;
      const replacement = edit?.new_string;
      if (typeof target !== "string" || typeof replacement !== "string" || !cur.includes(target)) {
        return null;
      }
      cur = cur.replaceAll(target, replacement);
    }
    return cur;
  }
  return null;
}

function isPackageJsonScriptsOnlyEdit(absPath, args) {
  if (!absPath || !existsSync(absPath)) return false;
  let beforeText;
  let beforeJson;
  try {
    beforeText = readFileSync(absPath, "utf8");
    beforeJson = JSON.parse(beforeText);
  } catch {
    return false;
  }
  if (!isPlainObject(beforeJson)) return false;
  const afterText = applyFileEditArgs(beforeText, args);
  if (afterText === null) return false;
  let afterJson;
  try {
    afterJson = JSON.parse(afterText);
  } catch {
    return false;
  }
  if (!isPlainObject(afterJson)) return false;
  const keys = new Set([...Object.keys(beforeJson), ...Object.keys(afterJson)]);
  keys.delete("scripts");
  return [...keys].every(
    (key) => JSON.stringify(beforeJson[key]) === JSON.stringify(afterJson[key]),
  );
}

function extractEngineVersionSignature(text) {
  return String(text)
    .replace(/\r\n/g, "\n")
    .split("\n")
    .map((line) => line.trim())
    .filter((line) => ENGINE_VERSION_LINE_RE.test(line))
    .join("\n");
}

function collectEditStrings(args) {
  const out = [];
  for (const key of [
    "Content",
    "CodeContent",
    "content",
    "Target",
    "Replacement",
    "TargetContent",
    "ReplacementContent",
    "old_string",
    "new_string",
  ]) {
    if (typeof args[key] === "string") out.push(args[key]);
  }
  if (Array.isArray(args.Edits)) {
    for (const edit of args.Edits) {
      if (typeof edit?.Target === "string") out.push(edit.Target);
      if (typeof edit?.Replacement === "string") out.push(edit.Replacement);
    }
  }
  if (Array.isArray(args.ReplacementChunks)) {
    for (const chunk of args.ReplacementChunks) {
      if (typeof chunk?.TargetContent === "string") out.push(chunk.TargetContent);
      if (typeof chunk?.ReplacementContent === "string") out.push(chunk.ReplacementContent);
    }
  }
  if (Array.isArray(args.edits)) {
    for (const edit of args.edits) {
      if (typeof edit?.old_string === "string") out.push(edit.old_string);
      if (typeof edit?.new_string === "string") out.push(edit.new_string);
    }
  }
  return out;
}

function isProjectGodotEngineVersionEdit(absPath, args) {
  if (absPath && existsSync(absPath)) {
    try {
      const beforeText = readFileSync(absPath, "utf8");
      const afterText = applyFileEditArgs(beforeText, args);
      if (afterText !== null) {
        return (
          extractEngineVersionSignature(beforeText) !== extractEngineVersionSignature(afterText)
        );
      }
    } catch {
      return true;
    }
  }
  return collectEditStrings(args).some((s) => ENGINE_VERSION_TEXT_RE.test(s));
}

function expandHomePath(rawPath, homeDir = os.homedir()) {
  const norm = String(rawPath).replace(/\\/g, "/");
  if (norm === "~" || norm === "$HOME" || norm === "${HOME}") return homeDir;
  if (norm.startsWith("~/")) return path.join(homeDir, norm.slice(2));
  if (norm.startsWith("$HOME/")) return path.join(homeDir, norm.slice("$HOME/".length));
  if (norm.startsWith("${HOME}/")) return path.join(homeDir, norm.slice("${HOME}/".length));
  return norm;
}

function isInsideDir(targetAbs, dirAbs) {
  const rel = path.relative(path.resolve(dirAbs), path.resolve(targetAbs));
  return rel === "" || (!rel.startsWith("..") && !path.isAbsolute(rel));
}

function findRepoRootForPath(absPath) {
  let start = path.resolve(absPath);
  try {
    if (!existsSync(start) || !statSync(start).isDirectory()) {
      start = path.dirname(start);
    }
  } catch {
    start = path.dirname(start);
  }
  return findRepoRoot(start);
}

function isInsideTmp(absPath) {
  return (
    isInsideDir(absPath, "/tmp") ||
    isInsideDir(absPath, "/private/tmp") ||
    isInsideDir(absPath, os.tmpdir())
  );
}

function classifyExternalWriteTarget(rawPath, baseCwd, repoRoot, how = {}) {
  const text = String(rawPath ?? "").trim();
  if (!text) return null;
  if (text === "/dev/null" || text.startsWith("/dev/") || /^&\d+$/.test(text)) return null;
  const normRaw = text.replace(/\\/g, "/");
  const homeDir = os.homedir();
  const expanded = expandHomePath(normRaw, homeDir);
  const absPath = path.isAbsolute(expanded)
    ? path.resolve(expanded)
    : path.resolve(baseCwd || process.cwd(), expanded);
  const absNorm = absPath.replace(/\\/g, "/");

  if (repoRoot && isInsideDir(absPath, repoRoot)) return null;
  if (ANTIGRAVITY_BRAIN_RE.test(absNorm)) return null;

  if (isInsideDir(absPath, path.join(homeDir, ".config"))) {
    return "Shared config under ~/.config requires explicit user approval before modification.";
  }
  if (isInsideDir(absPath, path.join(homeDir, ".claude"))) {
    return "Shared config under ~/.claude requires explicit user approval before modification.";
  }
  const sharedMatch = SHARED_CONFIG_PATH_RE.exec(absNorm);
  if (sharedMatch) {
    return `Shared config under ~/${sharedMatch[1]} requires explicit user approval before modification.`;
  }
  if (absNorm === "/etc" || absNorm.startsWith("/etc/")) {
    return "System files under /etc require explicit user approval before modification.";
  }

  if (
    !PARENT_TRAVERSAL.test(normRaw) &&
    !normRaw.startsWith("~") &&
    !normRaw.startsWith("$HOME") &&
    !normRaw.startsWith("${HOME}") &&
    SCRATCH_ARTIFACTS_PREFIX.test(absNorm)
  ) {
    return null;
  }

  if (isInsideTmp(absPath) && (!repoRoot || !isInsideTmp(repoRoot))) {
    return null;
  }

  const targetRepo = findRepoRootForPath(absPath);
  if (targetRepo && repoRoot && path.resolve(targetRepo) !== path.resolve(repoRoot)) {
    if (!how.discards && isSiblingCheckout(absPath, targetRepo, repoRoot, how)) return null;
    return "Modifying another git repository outside this repo root requires explicit user approval.";
  }

  if (isInsideTmp(absPath)) {
    return null;
  }

  return null;
}

function extractSegmentCommand(segment, words = tokenize) {
  const tokens = words(segment);
  const envVars = new Set();
  let i = 0;
  while (i < tokens.length) {
    const tok = tokens[i];
    const assign = ENV_ASSIGN_RE.exec(tok);
    if (assign) {
      envVars.add(assign[1]);
      i += 1;
      continue;
    }
    if (tok === "env") {
      i += 1;
      while (i < tokens.length) {
        const sub = tokens[i];
        if (sub === "--") {
          i += 1;
          break;
        }
        if (sub === "-u" || sub === "--unset" || sub === "-C" || sub === "--chdir") {
          i += 2;
          continue;
        }
        if (sub.startsWith("-")) {
          i += 1;
          continue;
        }
        const envAssign = ENV_ASSIGN_RE.exec(sub);
        if (envAssign) {
          envVars.add(envAssign[1]);
          i += 1;
          continue;
        }
        break;
      }
      continue;
    }
    if (tok === "sudo" || tok === "nohup") {
      i += 1;
      while (i < tokens.length && tokens[i].startsWith("-")) i += 1;
      continue;
    }
    if (tok === "command" && tokens[i + 1] && !tokens[i + 1].startsWith("-")) {
      i += 1;
      continue;
    }
    break;
  }
  if (i >= tokens.length) {
    return { envVars, cmdToken: "", cmdName: "", args: [], tokens };
  }
  const cmdToken = tokens[i];
  const cmdName = path.posix.basename(cmdToken.replace(/\\/g, "/"));
  return { envVars, cmdToken, cmdName, args: tokens.slice(i + 1), tokens };
}

function isGodotCommand(cmdToken, cmdName) {
  if (!cmdToken) return false;
  return GODOT_BIN_VAR_RE.test(cmdToken) || GODOT_BIN_CMD_RE.test(cmdName);
}

function hasDotGodotTransferArg(cmdName, args) {
  for (let i = 0; i < args.length; i += 1) {
    const a = String(args[i]);
    if (cmdName === "rsync") {
      if (RSYNC_FILTER_VALUE_FLAGS.has(a)) {
        i += 1;
        continue;
      }
      if (
        a.startsWith("--exclude=") ||
        a.startsWith("--exclude-from=") ||
        a.startsWith("--filter=") ||
        (a.startsWith("-f") && a.length > 2)
      ) {
        continue;
      }
    }
    if (DOT_GODOT_SEGMENT.test(a.replace(/\\/g, "/"))) {
      return true;
    }
  }
  return false;
}

function extractShellRedirects(segment) {
  const str = String(segment);
  const targets = [];
  let inSingle = false;
  let inDouble = false;
  for (let i = 0; i < str.length; i += 1) {
    const ch = str[i];
    if (inSingle) {
      if (ch === "'") inSingle = false;
      continue;
    }
    if (inDouble) {
      if (ch === "\\" && i + 1 < str.length) {
        i += 1;
      } else if (ch === '"') {
        inDouble = false;
      }
      continue;
    }
    if (ch === "\\" && i + 1 < str.length) {
      i += 1;
      continue;
    }
    if (ch === "'") {
      inSingle = true;
      continue;
    }
    if (ch === '"') {
      inDouble = true;
      continue;
    }
    if (ch !== ">") continue;
    const prev = i > 0 ? str[i - 1] : "";
    if (prev === "-" || prev === "=" || prev === ">") continue;
    let j = i + 1;
    if (str[j] === ">" || str[j] === "|") j += 1;
    while (j < str.length && /\s/.test(str[j])) j += 1;
    if (j >= str.length) break;
    let word = "";
    if (str[j] === '"' || str[j] === "'") {
      const quote = str[j];
      j += 1;
      while (j < str.length && str[j] !== quote) {
        if (quote === '"' && str[j] === "\\" && j + 1 < str.length) {
          word += str[j + 1];
          j += 2;
        } else {
          word += str[j];
          j += 1;
        }
      }
      if (j < str.length && str[j] === quote) j += 1;
    } else {
      while (j < str.length && !/[\s;|&<>()]/.test(str[j])) {
        if (str[j] === "\\" && j + 1 < str.length) {
          word += str[j + 1];
          j += 2;
        } else {
          word += str[j];
          j += 1;
        }
      }
    }
    if (word) targets.push(word);
    i = j - 1;
  }
  return targets;
}

function extractShellMutationTargets(segment, parsed, git) {
  const targets = extractShellRedirects(segment);

  const { cmdName, args } = parsed;
  if (DIRECT_MUTATE_CMDS.has(cmdName)) {
    for (const a of args) {
      if (!a.startsWith("-")) targets.push(a);
    }
  } else if (MODE_MUTATE_CMDS.has(cmdName)) {
    const positionals = args.filter((a) => !a.startsWith("-"));
    targets.push(...positionals.slice(1));
  } else if (DEST_MUTATE_CMDS.has(cmdName)) {
    let targetDir = null;
    const positionals = [];
    for (let i = 0; i < args.length; i += 1) {
      const a = args[i];
      if ((a === "-t" || a === "--target-directory") && i + 1 < args.length) {
        targetDir = args[i + 1];
        i += 1;
        continue;
      }
      if (a.startsWith("--target-directory=")) {
        targetDir = a.slice("--target-directory=".length);
        continue;
      }
      if (
        cmdName === "install" &&
        (a === "-m" || a === "-o" || a === "-g") &&
        i + 1 < args.length
      ) {
        i += 1;
        continue;
      }
      if (a.startsWith("-")) continue;
      positionals.push(a);
    }
    if (cmdName === "mv") {
      targets.push(...positionals);
      if (targetDir) targets.push(targetDir);
    } else if (targetDir) {
      targets.push(targetDir);
    } else if (positionals.length > 0) {
      targets.push(positionals[positionals.length - 1]);
    }
  } else if (
    cmdName === "sed" &&
    args.some(
      (a) =>
        a === "-i" || a === "--in-place" || a.startsWith("--in-place=") || /^-[a-zA-Z]*i/.test(a),
    )
  ) {
    for (let i = 0; i < args.length; i += 1) {
      const a = args[i];
      if (a === "-e" || a === "-f") {
        i += 1;
        continue;
      }
      if (a.startsWith("-")) continue;
      if (!/^s[/|#]/.test(a)) targets.push(a);
    }
  } else if (
    cmdName === "perl" &&
    args.some((a) => a === "-i" || a.startsWith("-i") || /^-[a-zA-Z]*i/.test(a))
  ) {
    for (let i = 0; i < args.length; i += 1) {
      const a = args[i];
      if (a === "-e" || a === "-E") {
        i += 1;
        continue;
      }
      if (a.startsWith("-")) continue;
      targets.push(a);
    }
  } else if (cmdName === "dd") {
    for (const a of args) {
      if (a.startsWith("of=")) targets.push(a.slice(3));
    }
  }

  if (git?.cDir && GIT_MUTATING_SUBCOMMANDS.has(git.subcommand)) {
    targets.push(git.cDir);
  }

  return targets;
}

function parseGitInvocation(parsed) {
  if (parsed.cmdName !== "git") return null;
  const tokens = parsed.args;

  let cDir = null;
  let i = 0;
  while (i < tokens.length) {
    const tok = tokens[i];
    if (tok === "--") {
      i += 1;
      break;
    }
    if (GIT_GLOBAL_VALUE_FLAGS.has(tok)) {
      if (tok === "-C" && i + 1 < tokens.length) {
        cDir = cDir ? path.join(cDir, tokens[i + 1]) : tokens[i + 1];
      }
      i += 2;
      continue;
    }
    if (tok.startsWith("-C") && tok.length > 2) {
      const val = tok.slice(2);
      cDir = cDir ? path.join(cDir, val) : val;
      i += 1;
      continue;
    }
    if (
      tok.startsWith("--git-dir=") ||
      tok.startsWith("--work-tree=") ||
      tok.startsWith("--namespace=") ||
      tok.startsWith("--exec-path=") ||
      tok.startsWith("--config-env=")
    ) {
      i += 1;
      continue;
    }
    if (tok.startsWith("-")) {
      i += 1;
      continue;
    }
    return { subcommand: tok, args: tokens.slice(i + 1), cDir };
  }
  return null;
}

function isForcePushArgs(args) {
  let seenRemote = false;
  for (let i = 0; i < args.length; i += 1) {
    const a = args[i];
    if (
      a === "--force" ||
      a === "-f" ||
      /^-[a-zA-Z]*f[a-zA-Z]*$/.test(a) ||
      a === "--force-with-lease" ||
      a === "--force-if-includes" ||
      a.startsWith("--force-with-lease=")
    ) {
      return true;
    }
    if (
      a === "-o" ||
      a === "--push-option" ||
      a === "--repo" ||
      a === "--receive-pack" ||
      a === "--exec"
    ) {
      i += 1;
      continue;
    }
    if (a.startsWith("-")) continue;
    if (!seenRemote) {
      seenRemote = true;
      continue;
    }
    if (a.startsWith("+")) return true;
  }
  return false;
}

function isPushToMainArgs(args) {
  const positionals = [];
  for (let i = 0; i < args.length; i += 1) {
    const a = args[i];
    if (
      a === "--repo" ||
      a === "--receive-pack" ||
      a === "--exec" ||
      a === "-o" ||
      a === "--push-option"
    ) {
      i += 1;
      continue;
    }
    if (a.startsWith("-")) continue;
    positionals.push(a);
  }
  if (positionals.length <= 1) return true;
  const refspecs = positionals.slice(1);
  return refspecs.some(
    (ref) =>
      ref === "main" ||
      ref.endsWith(":main") ||
      ref === "refs/heads/main" ||
      ref.endsWith(":refs/heads/main"),
  );
}

const GIT_TIMEOUT_MS = 3000;

function findRepoRoot(startDir) {
  let dir = path.resolve(startDir);
  for (;;) {
    if (existsSync(path.join(dir, ".git"))) return dir;
    const parent = path.dirname(dir);
    if (parent === dir) return null;
    dir = parent;
  }
}

export function defaultInspectProjectGodot(
  repoDir,
  { checkWorkingTree = false, spawn = spawnSync } = {},
) {
  if (!repoDir) return false;
  let repoRoot = findRepoRoot(repoDir);
  if (!repoRoot) {
    const top = spawn("git", ["-C", repoDir, "rev-parse", "--show-toplevel"], {
      encoding: "utf8",
      timeout: GIT_TIMEOUT_MS,
    });
    repoRoot = top.status === 0 && top.stdout.trim() ? top.stdout.trim() : repoDir;
  }
  const wtPath = path.join(repoRoot, "sketches/core-loop/project.godot");
  if (existsSync(wtPath)) {
    const wtText = readFileSync(wtPath, "utf8");
    if (!wtText.includes("McpBridge")) return false;
    if (checkWorkingTree) return true;
  }
  const diff = spawn(
    "git",
    ["-C", repoRoot, "diff", "--cached", "--name-only", "--", "sketches/core-loop/project.godot"],
    { encoding: "utf8", timeout: GIT_TIMEOUT_MS },
  );
  if (diff.status === 0 && diff.stdout.trim()) {
    const show = spawn("git", ["-C", repoRoot, "show", ":sketches/core-loop/project.godot"], {
      encoding: "utf8",
      timeout: GIT_TIMEOUT_MS,
    });
    if (show.status === 0 && show.stdout.includes("McpBridge")) return true;
  }
  return false;
}

const COMMIT_VALUE_FLAGS = new Set([
  "-m",
  "--message",
  "-F",
  "--file",
  "-C",
  "--reuse-message",
  "-c",
  "--reedit-message",
  "--author",
  "--date",
  "--cleanup",
  "-t",
  "--template",
  "-u",
  "--untracked-files",
  "--fixup",
  "--squash",
  "-S",
  "--gpg-sign",
]);

function commitMayReadWorkingTree(args) {
  let afterDash = false;
  for (let i = 0; i < args.length; i += 1) {
    const a = args[i];
    if (afterDash) return true;
    if (a === "--") {
      afterDash = true;
      continue;
    }
    if (
      a === "-a" ||
      a === "--all" ||
      a === "-i" ||
      a === "--include" ||
      a === "-o" ||
      a === "--only" ||
      a === "--pathspec-from-file" ||
      a.startsWith("--pathspec-from-file=") ||
      (/^-[a-zA-Z]+$/.test(a) && (a.includes("a") || a.includes("i") || a.includes("o")))
    ) {
      return true;
    }
    if (COMMIT_VALUE_FLAGS.has(a)) {
      i += 1;
      continue;
    }
    if (a.startsWith("-")) continue;
    return true;
  }
  return false;
}

export function isClaudeCodePayload(payload) {
  return Boolean(
    payload &&
    typeof payload === "object" &&
    !payload.toolCall &&
    (typeof payload.tool_name === "string" || payload.hook_event_name === "PreToolUse"),
  );
}

export function formatHookOutput(payload, result) {
  if (!isClaudeCodePayload(payload)) {
    return result;
  }
  if (result.decision === "allow") {
    return null;
  }
  return {
    hookSpecificOutput: {
      hookEventName: "PreToolUse",
      permissionDecision: result.decision,
      permissionDecisionReason: result.reason,
    },
  };
}

export function queueHere(env = process.env, home = os.homedir()) {
  if (!existsSync(path.join(home, ".local", "bin", "cpuq"))) return null;
  return { held: Boolean(env.CPUQ_HELD) };
}

export function evaluateHook(
  payload,
  { inspectProjectGodot = defaultInspectProjectGodot, queue = null } = {},
) {
  const toolName = payload?.toolCall?.name ?? payload?.tool_name ?? "";
  const args = payload?.toolCall?.args ?? payload?.tool_input ?? {};
  const cwd = payload?.cwd ?? "";

  if (FILE_READ_SEARCH_TOOLS.has(toolName)) {
    const candidatePaths = [
      args.Path,
      args.path,
      args.AbsolutePath,
      args.FilePath,
      args.file_path,
      args.SearchPath,
      args.SearchDirectory,
      args.DirectoryPath,
    ].filter((value) => typeof value === "string" && value.length > 0);
    if (candidatePaths.some((value) => touchesLiveSaveFilePath(value))) {
      return deny(
        "Denied: never access live Godot saves in app_userdata or list the folders above them. Use artifacts/local/ instead.",
      );
    }
    return allow();
  }

  if (FILE_WRITE_TOOLS.has(toolName)) {
    const targetPath = String(
      args.Path ??
        args.path ??
        args.AbsolutePath ??
        args.TargetFile ??
        args.target_file ??
        args.file_path ??
        args.notebook_path ??
        "",
    );
    const normPath = targetPath.replace(/\\/g, "/");
    if (touchesLiveSaveFilePath(targetPath)) {
      return deny(
        "Denied: never modify live Godot saves in app_userdata or list the folders above them. Use artifacts/local/ instead.",
      );
    }
    if (normPath === "package-lock.json" || normPath.endsWith("/package-lock.json")) {
      return ask(
        "Modifying package-lock.json changes locked dependencies and requires explicit user approval.",
      );
    }
    const baseCwd = cwd || process.cwd();
    const absPath = path.isAbsolute(targetPath)
      ? path.resolve(targetPath)
      : path.resolve(baseCwd, targetPath);
    if (normPath === "package.json" || normPath.endsWith("/package.json")) {
      if (!isPackageJsonScriptsOnlyEdit(absPath, args)) {
        return ask(
          "Modifying package.json fields outside scripts changes dependencies or metadata and requires explicit user approval.",
        );
      }
    }
    if (
      normPath === ".github/actions/setup-godot/action.yml" ||
      normPath.endsWith("/.github/actions/setup-godot/action.yml")
    ) {
      return ask(
        "Modifying Godot engine setup (.github/actions/setup-godot/action.yml) requires explicit user approval.",
      );
    }
    if (
      normPath === "sketches/core-loop/project.godot" ||
      normPath.endsWith("/sketches/core-loop/project.godot")
    ) {
      if (isProjectGodotEngineVersionEdit(absPath, args)) {
        return ask(
          "Changing Godot engine version or physics engine settings in sketches/core-loop/project.godot requires explicit user approval.",
        );
      }
    }
    const repoRoot = findRepoRoot(baseCwd);
    const externalReason = classifyExternalWriteTarget(targetPath, baseCwd, repoRoot);
    if (externalReason) {
      return ask(externalReason);
    }
    return allow();
  }

  if (SHELL_TOOLS.has(toolName)) {
    const cmd = String(args.CommandLine ?? args.commandLine ?? args.command ?? "");
    if (NPM_PUBLISH.test(cmd)) {
      return deny("Denied: npm publish is blocked.");
    }
    if (GH_REPO_DELETE.test(cmd)) {
      return deny("Denied: deleting a GitHub repository (gh repo delete) is blocked.");
    }
    if (PKILL_F.test(cmd)) {
      return deny("Denied: pkill -f is blocked because it can kill unrelated processes.");
    }
    if (touchesLiveSavePath(cmd)) {
      return deny(
        "Denied: never access or modify live Godot saves under ~/.local/share/godot/app_userdata or list the folders above them. Set XDG_DATA_HOME/HOME under artifacts/local/.",
      );
    }

    const segments = splitShellSegments(cmd);
    const baseCwd = cwd || process.cwd();
    const repoRoot = findRepoRoot(baseCwd);
    let sawGitAdd = false;
    let exportedSaveIsolation = false;
    const assignedEnvVars = new Set();
    let askReason = null;
    let bareGodot = false;

    for (const seg of segments) {
      const parsed = extractSegmentCommand(seg);
      if (!parsed.cmdToken) {
        for (const k of parsed.envVars) assignedEnvVars.add(k);
        continue;
      }
      if (parsed.cmdName === "export") {
        for (const a of parsed.args) {
          if (a.startsWith("-")) continue;
          const m = ENV_ASSIGN_RE.exec(a);
          if (m && SAVE_ISOLATION_VAR_RE.test(m[1])) {
            exportedSaveIsolation = true;
          } else if (SAVE_ISOLATION_VAR_RE.test(a) && assignedEnvVars.has(a)) {
            exportedSaveIsolation = true;
          }
        }
      }

      if (
        DOT_GODOT_TRANSFER_CMDS.has(parsed.cmdName) &&
        hasDotGodotTransferArg(parsed.cmdName, parsed.args)
      ) {
        return deny(
          "Denied: never copy, move, or link .godot across worktrees. Run node scripts/import-stamp.mjs import instead.",
        );
      }

      const readings = [parsed, extractSegmentCommand(seg, shellWords)];
      const godot = readings.find((r) => isGodotCommand(r.cmdToken, r.cmdName));
      if (godot) {
        const isInfoOnly = godot.args.some(
          (a) => a === "--version" || a === "--help" || a === "-h",
        );
        const hasSaveIsolation =
          exportedSaveIsolation ||
          readings.some((r) => [...r.envVars].some((k) => SAVE_ISOLATION_VAR_RE.test(k)));
        if (!isInfoOnly && !hasSaveIsolation) {
          bareGodot = true;
          askReason ??=
            "Bare godot invocation without HOME or XDG_DATA_HOME save isolation can touch live Godot saves; use npm run / node scripts/ or isolate HOME/XDG_DATA_HOME under artifacts/local/.";
        }
      }

      const git = parseGitInvocation(parsed);
      for (const target of extractShellMutationTargets(seg, parsed, git)) {
        const externalReason = classifyExternalWriteTarget(target, baseCwd, repoRoot, {
          discards: Boolean(git) && !GIT_WORK_KEEPING_SUBCOMMANDS.has(git.subcommand),
          removes: REMOVE_CMDS.has(parsed.cmdName),
        });
        if (externalReason) {
          askReason ??= externalReason;
        }
      }

      if (!git) continue;

      if (git.subcommand === "add") {
        sawGitAdd = true;
        continue;
      }

      if (git.subcommand === "push") {
        if (isForcePushArgs(git.args)) {
          return deny(
            "Denied: force-push or history rewrite is blocked without explicit user approval.",
          );
        }
        const pushPos = [];
        for (let i = 0; i < git.args.length; i += 1) {
          const a = git.args[i];
          if (
            a === "--repo" ||
            a === "--receive-pack" ||
            a === "--exec" ||
            a === "-o" ||
            a === "--push-option"
          ) {
            i += 1;
            continue;
          }
          if (!a.startsWith("-")) pushPos.push(a);
        }
        const hasColonDelete = pushPos.slice(1).some((ref) => ref.startsWith(":"));
        if (
          git.args.some(
            (a) => a === "--delete" || a === "-d" || /^-[a-zA-Z]*d[a-zA-Z]*$/.test(a),
          ) ||
          hasColonDelete
        ) {
          askReason ??=
            "Confirm before deleting a remote branch with git push --delete or :<branch>.";
        }
        if (isPushToMainArgs(git.args)) {
          askReason ??=
            "Confirm before pushing directly to main or running an unqualified git push.";
        }
        continue;
      }

      if (git.subcommand === "commit") {
        const repoDir = git.cDir ? path.resolve(baseCwd, git.cDir) : baseCwd;
        const stagesAll = sawGitAdd || commitMayReadWorkingTree(git.args);
        if (inspectProjectGodot(repoDir, { checkWorkingTree: stagesAll })) {
          return deny(
            "Denied: McpBridge is present/staged in sketches/core-loop/project.godot. Call godot stop_project and remove McpBridge before committing.",
          );
        }
        if (git.args.includes("--amend")) {
          askReason ??= "Confirm before running git commit --amend (rewrites commit history).";
        }
        continue;
      }

      if (git.subcommand === "rebase") {
        askReason ??= "Confirm before running git rebase (rewrites commit history).";
      }
      if (git.subcommand === "reset" && git.args.includes("--hard")) {
        askReason ??= "Confirm before running git reset --hard.";
      }
      if (
        git.subcommand === "branch" &&
        git.args.some(
          (a) =>
            a === "-D" ||
            a === "-f" ||
            a === "--force" ||
            a === "-M" ||
            a === "-C" ||
            /^-[a-zA-Z]*[DfMC][a-zA-Z]*$/.test(a),
        )
      ) {
        askReason ??= "Confirm before force-deleting or overwriting a local branch.";
      }
    }

    const refusal =
      queue &&
      queueRefusal(cmd, {
        ...queue,
        root: repoRoot,
        isolation: SAVE_ISOLATION_VAR_RE,
        isGodot: (token) => isGodotCommand(token, path.posix.basename(token)),
      });
    if (refusal) return deny(refusal);
    if (queue && bareGodot) {
      return deny(
        `Refused: a godot call without its own save folder writes to the live saves. Put XDG_DATA_HOME="$PWD/artifacts/local/h/data" in front of it (text for a file is better written with the Write tool).`,
      );
    }

    if (askReason) return ask(askReason);
    if (NPM_PKG_MUTATE.test(cmd)) {
      return ask(
        "Dependency mutations (npm install/uninstall/update/pkg) require explicit user approval. Use npm ci for lockfile installs.",
      );
    }
    if (mayChangeGitHub(cmd)) {
      return ask("Confirm before running GitHub repo/API mutations (gh repo / gh api).");
    }
    return allow();
  }

  return allow();
}

function main() {
  const raw = readFileSync(0, "utf8");
  let payload;
  try {
    payload = JSON.parse(raw);
  } catch {
    process.stdout.write(
      JSON.stringify(ask("PreToolUse safety hook could not parse JSON stdin; confirm manually.")) +
        "\n",
    );
    return;
  }
  const result = evaluateHook(payload, { queue: queueHere() });
  const formatted = formatHookOutput(payload, result);
  if (formatted !== null) {
    process.stdout.write(JSON.stringify(formatted) + "\n");
  }
}

if (
  process.argv[1] &&
  realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))
) {
  main();
}
