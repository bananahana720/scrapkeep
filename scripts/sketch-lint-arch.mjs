import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { walkEntries } from "./lib/fs-walk.mjs";

export const ARCH_LIST_RULES = ["L11a"];
export const ARCH_COUNT_RULES = ["L11b", "L12", "L25"];

export const GODOT_VIRTUALS = new Set([
  "_init",
  "_ready",
  "_enter_tree",
  "_exit_tree",
  "_process",
  "_physics_process",
  "_input",
  "_unhandled_input",
  "_unhandled_key_input",
  "_shortcut_input",
  "_gui_input",
  "_draw",
  "_notification",
  "_integrate_forces",
  "_get",
  "_set",
  "_get_property_list",
  "_to_string",
  "_validate_property",
  "_make_custom_tooltip",
  "_has_point",
  "_get_minimum_size",
  "_structured_text_parser",
  "_can_drop_data",
  "_drop_data",
  "_get_drag_data",
]);

const BOOT_ALLOWED_TARGETS = new Set([
  "src/core/app_shell.gd",
  "src/core/build_stamp.gd",
  "src/ui/wordmark.gd",
  "main.tscn",
]);

const LAYER_ALLOW = {
  core: new Set(["core"]),
  movement: new Set(["core", "movement"]),
  build: new Set(["core", "movement", "build"]),
  combat: new Set(["core", "movement", "build", "combat"]),
  boss: new Set(["core", "movement", "build", "combat", "boss"]),
  world: new Set(["core", "movement", "build", "combat", "world"]),
  presentation: new Set(["core", "movement", "build", "combat", "boss", "world", "presentation"]),
  ui: new Set(["core", "movement", "build", "combat", "boss", "world", "presentation", "ui"]),
  experimental: new Set([
    "core",
    "movement",
    "build",
    "combat",
    "boss",
    "world",
    "presentation",
    "ui",
    "experimental",
  ]),
  game: new Set([
    "core",
    "movement",
    "build",
    "combat",
    "boss",
    "world",
    "presentation",
    "ui",
    "experimental",
    "game",
  ]),
  dev: new Set([
    "core",
    "movement",
    "build",
    "combat",
    "boss",
    "world",
    "presentation",
    "ui",
    "experimental",
    "game",
    "dev",
  ]),
};

const INDIRECT_PATH_FILES = new Set(["src/core/worlds.gd"]);
const INDIRECT_PATH_PREFIXES = ["src/combat/roster"];

const finding = (rule, file, line, message, extra = {}) => ({
  rule,
  path: file,
  line,
  message,
  ...extra,
});

export function stripGdLineComment(rawLine) {
  if (!rawLine.includes("#")) return rawLine;
  let quote = null;
  for (let i = 0; i < rawLine.length; i += 1) {
    const ch = rawLine[i];
    if (quote) {
      if (ch === "\\" && i + 1 < rawLine.length) {
        i += 1;
        continue;
      }
      if (rawLine.startsWith(quote, i)) {
        i += quote.length - 1;
        quote = null;
      }
      continue;
    }
    if (ch === '"' || ch === "'") {
      const triple = ch.repeat(3);
      quote = rawLine.startsWith(triple, i) ? triple : ch;
      i += quote.length - 1;
      continue;
    }
    if (ch === "#") return rawLine.slice(0, i);
  }
  return rawLine;
}

function blankGdStrings(codeLine) {
  if (!codeLine.includes('"') && !codeLine.includes("'")) return codeLine;
  let out = "";
  let segStart = 0;
  let quote = null;
  let strStart = 0;
  for (let i = 0; i < codeLine.length; i += 1) {
    const ch = codeLine[i];
    if (quote) {
      if (ch === "\\" && i + 1 < codeLine.length) {
        i += 1;
        continue;
      }
      if (ch === quote) {
        out += " ".repeat(i - strStart + 1);
        quote = null;
        segStart = i + 1;
      }
      continue;
    }
    if (ch === '"' || ch === "'") {
      if (i > segStart) out += codeLine.slice(segStart, i);
      quote = ch;
      strStart = i;
    }
  }
  if (quote) out += " ".repeat(codeLine.length - strStart);
  else if (segStart < codeLine.length) out += codeLine.slice(segStart);
  return out;
}

export function moduleOf(rel) {
  if (rel === "src/game.gd") return "game";
  if (rel === "main.tscn") return "main";
  if (rel.startsWith("src/")) {
    const parts = rel.split("/");
    return parts.length >= 3 ? parts[1] : "src";
  }
  if (rel.startsWith("tools/")) return "tools";
  if (rel.startsWith("tests/")) return "tests";
  return "other";
}

function normalizeResTarget(raw) {
  if (!raw.startsWith("res://")) return null;
  const target = path.posix.normalize(raw.slice("res://".length));
  if (target.endsWith(".gd") || target.endsWith(".tscn")) return target;
  return null;
}

const CLASS_NAME_DECL_RE = /^[ \t]*class_name[ \t]+([A-Za-z_][A-Za-z0-9_]*)\b/gm;
const SHADOW_DECL_RE =
  /^[ \t]*(?:@[^\n]+[ \t]+)*(?:static[ \t]+)?(?:const|class|enum|class_name|var|func)[ \t]+([A-Za-z_][A-Za-z0-9_]*)\b/gm;
const OWN_PRIVATE_LINE_RE =
  /^[ \t]*(?:@[^\n]+[ \t]+)*(?:static[ \t]+)?(?:func|var|const|signal|enum|class)[ \t]+(_[A-Za-z0-9_]+)\b/;

export function collectClassNames(files) {
  const map = new Map();
  for (const file of files) {
    if (!file.rel.endsWith(".gd") || !file.text.includes("class_name")) continue;
    CLASS_NAME_DECL_RE.lastIndex = 0;
    const match = CLASS_NAME_DECL_RE.exec(file.text);
    if (match) map.set(match[1], file.rel);
  }
  return map;
}

function collectShadowedNames(text) {
  const shadowed = new Set();
  for (const match of text.matchAll(SHADOW_DECL_RE)) shadowed.add(match[1]);
  return shadowed;
}

const PRELOAD_RE = /\bpreload\s*\(\s*["'](res:\/\/[^"']+)["']\s*\)/g;
const LOAD_RE =
  /(?:\bResourceLoader\s*\.\s*|\b)load(?:_threaded_request)?\s*\(\s*["'](res:\/\/[^"']+)["']/g;
const EXTENDS_RE = /(?:^|\s)extends\s+["'](res:\/\/[^"']+)["']/g;
const TSCN_EXT_RE = /\[ext_resource\b[^\]]*\bpath="(res:\/\/[^"]+)"/g;
const INDIRECT_SCRIPT_RE = /["'](res:\/\/(?:src|tools|tests)\/[^"']+\.(?:gd|tscn))["']/g;
const RESOURCE_PATH_CHECK_RE = /\bresource_path\s*(?:==|!=)/;
const FILE_LOAD_CALL_RE = /(?:\bResourceLoader\s*\.\s*|\b)load(?:_threaded_request)?\s*\(/;

export function extractGdEdges(files) {
  const classNames = collectClassNames(files);
  const classNameKeys = [...classNames.keys()];
  const classNameRegex =
    classNameKeys.length > 0
      ? new RegExp(`(?<![.\\w])\\b(${classNameKeys.join("|")})\\b`, "g")
      : null;
  const classNameTestRegex =
    classNameKeys.length > 0 ? new RegExp(`(?<![.\\w])\\b(?:${classNameKeys.join("|")})\\b`) : null;
  const edges = [];

  for (const file of files) {
    if (file.rel.endsWith(".tscn")) {
      if (!file.text.includes("res://")) continue;
      const lines = file.text.split("\n");
      lines.forEach((rawLine, index) => {
        if (!rawLine.includes("res://")) return;
        for (const match of rawLine.matchAll(TSCN_EXT_RE)) {
          const to = normalizeResTarget(match[1]);
          if (to && to !== file.rel) {
            edges.push({
              from: file.rel,
              to,
              line: index + 1,
              kind: "tscn",
              compileTime: true,
            });
          }
        }
      });
      continue;
    }

    if (!file.rel.endsWith(".gd")) continue;
    const mayHaveRes = file.text.includes("res://");
    const mayHaveClassRef = Boolean(classNameTestRegex && classNameTestRegex.test(file.text));
    if (!mayHaveRes && !mayHaveClassRef) continue;
    let shadowed = null;
    const hasLoadCall =
      mayHaveRes &&
      (INDIRECT_PATH_FILES.has(file.rel) ||
        INDIRECT_PATH_PREFIXES.some((prefix) => file.rel.startsWith(prefix)) ||
        FILE_LOAD_CALL_RE.test(file.text));

    const lines = file.text.split("\n");
    lines.forEach((rawLine, index) => {
      const lineHasRes = mayHaveRes && rawLine.includes("res://");
      const lineMayHaveClassRef = mayHaveClassRef && classNameTestRegex.test(rawLine);
      if (!lineHasRes && !lineMayHaveClassRef) return;
      const code = stripGdLineComment(rawLine);
      if (!code.trim()) return;
      const lineNumber = index + 1;
      const seenOnLine = new Set();
      const push = (to, kind, compileTime) => {
        if (!to || to === file.rel) return;
        const key = `${to}|${compileTime ? 1 : 0}`;
        if (seenOnLine.has(key)) return;
        seenOnLine.add(key);
        edges.push({ from: file.rel, to, line: lineNumber, kind, compileTime });
      };

      if (lineHasRes && code.includes("res://")) {
        for (const match of code.matchAll(PRELOAD_RE)) {
          push(normalizeResTarget(match[1]), "preload", true);
        }
        for (const match of code.matchAll(EXTENDS_RE)) {
          push(normalizeResTarget(match[1]), "extends", true);
        }
        for (const match of code.matchAll(LOAD_RE)) {
          push(normalizeResTarget(match[1]), "load", false);
        }
        if (hasLoadCall && !RESOURCE_PATH_CHECK_RE.test(code)) {
          for (const match of code.matchAll(INDIRECT_SCRIPT_RE)) {
            const target = normalizeResTarget(match[1]);
            if (!target) continue;
            if (seenOnLine.has(`${target}|1`) || seenOnLine.has(`${target}|0`)) continue;
            push(target, "indirect-load", false);
          }
        }
      }
      if (lineMayHaveClassRef) {
        const stripped = blankGdStrings(code);
        for (const match of stripped.matchAll(classNameRegex)) {
          const name = match[1];
          const target = classNames.get(name);
          if (!target || target === file.rel) continue;
          shadowed ??= collectShadowedNames(file.text);
          if (shadowed.has(name)) continue;
          push(target, "class_name", true);
        }
      }
    });
  }
  return edges;
}

export function tarjanSccs(nodes, adjacency) {
  let index = 0;
  const indices = new Map();
  const lowlink = new Map();
  const onStack = new Set();
  const stack = [];
  const sccs = [];

  function strongConnect(v) {
    indices.set(v, index);
    lowlink.set(v, index);
    index += 1;
    stack.push(v);
    onStack.add(v);

    for (const w of adjacency.get(v) ?? []) {
      if (!indices.has(w)) {
        strongConnect(w);
        lowlink.set(v, Math.min(lowlink.get(v), lowlink.get(w)));
      } else if (onStack.has(w)) {
        lowlink.set(v, Math.min(lowlink.get(v), indices.get(w)));
      }
    }

    if (lowlink.get(v) === indices.get(v)) {
      const component = [];
      let w;
      do {
        w = stack.pop();
        onStack.delete(w);
        component.push(w);
      } while (w !== v);
      if (component.length >= 2) {
        sccs.push(component.sort());
      }
    }
  }

  for (const node of [...nodes].sort()) {
    if (!indices.has(node)) strongConnect(node);
  }
  return sccs.sort((a, b) => a[0].localeCompare(b[0]));
}

export function lintL11a(edges, prefix = "sketches/core-loop") {
  const nodes = new Set();
  const adjacency = new Map();
  for (const edge of edges) {
    if (!edge.compileTime) continue;
    if (!edge.from.startsWith("src/") && edge.from !== "main.tscn") continue;
    if (!edge.to.startsWith("src/") && edge.to !== "main.tscn") continue;
    nodes.add(edge.from);
    nodes.add(edge.to);
    if (!adjacency.has(edge.from)) adjacency.set(edge.from, new Set());
    adjacency.get(edge.from).add(edge.to);
  }
  const sccs = tarjanSccs(nodes, adjacency);
  return sccs.map((members) => {
    const key = members.map((rel) => `${prefix}/${rel}`).join(" <-> ");
    return finding(
      "L11a",
      key,
      1,
      `compile-time circular dependency SCC (${members.length} files): ${members.join(" <-> ")}`,
    );
  });
}

export function isAllowedLayerEdge(fromRel, toRel, compileTime = true) {
  const fromMod = moduleOf(fromRel);
  const toMod = moduleOf(toRel);

  if (toMod === "tests") return false;
  if (fromMod === "tools") return toMod !== "tests";
  if (fromMod === "main") return true;
  if (fromMod === "boot") {
    return toMod === "boot" || BOOT_ALLOWED_TARGETS.has(toRel);
  }
  if (toMod === "tools") return true;
  if (fromMod === "game" && toMod === "dev" && !compileTime) return true;
  const allowed = LAYER_ALLOW[fromMod];
  if (!allowed) return true;
  return allowed.has(toMod);
}

export function lintL11b(edges, prefix = "sketches/core-loop") {
  const findings = [];
  for (const edge of edges) {
    const fromMod = moduleOf(edge.from);
    const toMod = moduleOf(edge.to);
    if (toMod === "tests" && (fromMod === "tools" || edge.from.startsWith("src/"))) {
      findings.push(
        finding(
          "L11b",
          `${prefix}/${edge.from}`,
          edge.line,
          `forbidden test-script import from ${fromMod} to ${edge.to} (${edge.kind}); move shared support under tools/support/ or src/`,
          { unconditional: true },
        ),
      );
      continue;
    }
    if (!edge.from.startsWith("src/")) continue;
    if (!edge.to.startsWith("src/") && edge.to !== "main.tscn") continue;
    if (!isAllowedLayerEdge(edge.from, edge.to, edge.compileTime)) {
      findings.push(
        finding(
          "L11b",
          `${prefix}/${edge.from}`,
          edge.line,
          `upward/disallowed layer import: ${fromMod} -> ${toMod} (${edge.to}, ${edge.kind})`,
        ),
      );
    }
  }
  return findings;
}

function collectOwnPrivateMembers(lines) {
  const own = new Set();
  for (let i = 0; i < lines.length; i += 1) {
    const line = lines[i];
    if (!line.includes(" _") && !line.includes("\t_")) continue;
    const match = OWN_PRIVATE_LINE_RE.exec(line);
    if (match) own.add(match[1]);
  }
  return own;
}

const DOT_PRIVATE_RE = /([A-Za-z_][A-Za-z0-9_]*|\)|\]|\})\s*\.\s*(_[A-Za-z][A-Za-z0-9_]*)\b/g;
const REFLECT_PRIVATE_RE =
  /([A-Za-z_][A-Za-z0-9_]*|\)|\]|\})\s*\.\s*(get|set|call|call_deferred|has_method)\s*\(\s*["'](_[A-Za-z][A-Za-z0-9_]*)["']/g;
const PRIVATE_REACH_HINT_RE = /\.\s*_|["']_/;

function lintPrivateReachIn(filePath, text, rule) {
  if (!text.includes("_") || !text.includes(".") || !PRIVATE_REACH_HINT_RE.test(text)) return [];
  let ownPrivates = null;
  const findings = [];
  const lines = text.split("\n");
  const scopePrefix = rule === "L25" ? "test " : "";
  const fixAdvice =
    rule === "L25"
      ? "assert via public API instead"
      : "add a narrow public method on the owning module";

  for (let index = 0; index < lines.length; index += 1) {
    const rawLine = lines[index];
    if (!rawLine.includes("_") || !rawLine.includes(".") || !PRIVATE_REACH_HINT_RE.test(rawLine))
      continue;
    const code = stripGdLineComment(rawLine);
    if (!code.includes("_") || !code.includes(".") || !PRIVATE_REACH_HINT_RE.test(code)) continue;
    const lineNumber = index + 1;

    const stripped = blankGdStrings(code);
    if (stripped.includes("_")) {
      for (const match of stripped.matchAll(DOT_PRIVATE_RE)) {
        const receiver = match[1];
        const member = match[2];
        if (receiver === "self" || receiver === "super") continue;
        if (GODOT_VIRTUALS.has(member)) continue;
        ownPrivates ??= collectOwnPrivateMembers(lines);
        if (ownPrivates.has(member)) continue;
        const label =
          receiver === ")" || receiver === "]" || receiver === "}" ? `...${receiver}` : receiver;
        findings.push(
          finding(
            rule,
            filePath,
            lineNumber,
            `${scopePrefix}cross-file private reach-in (${label}.${member}); ${fixAdvice}`,
          ),
        );
      }
    }

    if (code.includes('"_') || code.includes("'_")) {
      for (const match of code.matchAll(REFLECT_PRIVATE_RE)) {
        const receiver = match[1];
        const method = match[2];
        const member = match[3];
        if (receiver === "self" || receiver === "super") continue;
        if (GODOT_VIRTUALS.has(member)) continue;
        ownPrivates ??= collectOwnPrivateMembers(lines);
        if (ownPrivates.has(member)) continue;
        const label =
          receiver === ")" || receiver === "]" || receiver === "}" ? `...${receiver}` : receiver;
        findings.push(
          finding(
            rule,
            filePath,
            lineNumber,
            `${scopePrefix}cross-file reflected private reach-in (${label}.${method}("${member}")); ${fixAdvice}`,
          ),
        );
      }
    }
  }
  return findings;
}

export function lintL12File(filePath, text) {
  return lintPrivateReachIn(filePath, text, "L12");
}

export function lintL25File(filePath, text) {
  return lintPrivateReachIn(filePath, text, "L25");
}

export function lintArch({ sketchDir, prefix = "sketches/core-loop", preloadedFiles = null }) {
  const files = preloadedFiles ? [...preloadedFiles] : [];
  if (!preloadedFiles) {
    for (const subdir of ["src", "tools"]) {
      const abs = path.join(sketchDir, subdir);
      if (!existsSync(abs)) continue;
      for (const entry of walkEntries(abs)) {
        if (entry.dir) continue;
        const ext = path.extname(entry.rel);
        if (ext !== ".gd" && ext !== ".tscn") continue;
        const rel = `${subdir}/${entry.rel}`;
        files.push({
          rel,
          path: `${prefix}/${rel}`,
          text: readFileSync(entry.full, "utf8"),
        });
      }
    }
    const mainTscn = path.join(sketchDir, "main.tscn");
    if (existsSync(mainTscn)) {
      files.push({
        rel: "main.tscn",
        path: `${prefix}/main.tscn`,
        text: readFileSync(mainTscn, "utf8"),
      });
    }
  }

  const edges = extractGdEdges(files);
  const findings = [...lintL11a(edges, prefix), ...lintL11b(edges, prefix)];
  for (const file of files) {
    if (!file.rel.endsWith(".gd")) continue;
    findings.push(...lintL12File(file.path, file.text));
  }
  return { findings, filesCount: files.length, edgesCount: edges.length };
}

export function parseSccMembers(key) {
  return new Set(
    String(key)
      .split(" <-> ")
      .map((s) => s.trim())
      .filter(Boolean),
  );
}

export function isSccSubsetOfAny(sccKey, baselineKeys) {
  const members = parseSccMembers(sccKey);
  if (members.size === 0) return false;
  for (const oldKey of baselineKeys) {
    const oldMembers = parseSccMembers(oldKey);
    let allIn = true;
    for (const m of members) {
      if (!oldMembers.has(m)) {
        allIn = false;
        break;
      }
    }
    if (allIn) return true;
  }
  return false;
}
