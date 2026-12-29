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
  const hash = rawLine.indexOf("#");
  if (hash < 0) return rawLine;
  const opens = rawLine.search(/["']/);
  if (opens < 0 || opens > hash) return rawLine.slice(0, hash);
  let quote = null;
  for (let i = opens; i < rawLine.length; i += 1) {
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
  let quote = null;
  for (let i = 0; i < codeLine.length; i += 1) {
    const ch = codeLine[i];
    if (quote) {
      if (ch === "\\" && i + 1 < codeLine.length) {
        out += "  ";
        i += 1;
        continue;
      }
      if (ch === quote) {
        quote = null;
        out += " ";
        continue;
      }
      out += " ";
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      out += " ";
      continue;
    }
    out += ch;
  }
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
const OWN_PRIVATE_DECL_LINE_RE =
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
  const initials = [...new Set([...classNames.keys()].map((name) => name[0]))].join("");
  const word = initials ? new RegExp(`(?<![.\\w])[${initials}]\\w*`, "g") : null;
  const classRefs = (code) =>
    word ? (code.match(word) ?? []).filter((name) => classNames.has(name)) : [];
  const edges = [];

  for (const file of files) {
    if (file.rel.endsWith(".tscn")) {
      if (!file.text.includes("res://")) continue;
      file.text.split("\n").forEach((rawLine, index) => {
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
    const text = file.text;
    const mayHaveRes = text.includes("res://");
    const places = [];
    let mayHaveClassRef = false;
    if (word) {
      word.lastIndex = 0;
      let wm;
      while ((wm = word.exec(text)) !== null) {
        if (classNames.has(wm[0])) {
          mayHaveClassRef = true;
          places.push(wm.index);
        }
      }
    }
    if (!mayHaveRes && !mayHaveClassRef) continue;
    if (mayHaveRes) {
      let rp = text.indexOf("res://");
      while (rp >= 0) {
        places.push(rp);
        rp = text.indexOf("res://", rp + 6);
      }
      if (mayHaveClassRef) places.sort((a, b) => a - b);
    }
    const shadowed = mayHaveClassRef ? collectShadowedNames(text) : null;
    const hasLoadCall =
      mayHaveRes &&
      (INDIRECT_PATH_FILES.has(file.rel) ||
        INDIRECT_PATH_PREFIXES.some((prefix) => file.rel.startsWith(prefix)) ||
        FILE_LOAD_CALL_RE.test(text));

    let cursor = 0;
    let lineNo = 1;
    let lastLineStart = -1;
    for (let pi = 0; pi < places.length; pi++) {
      const idx = places[pi];
      const lineStart = text.lastIndexOf("\n", idx - 1) + 1;
      if (lineStart === lastLineStart) continue;
      lastLineStart = lineStart;
      while (cursor < lineStart) {
        const nl = text.indexOf("\n", cursor);
        if (nl < 0 || nl >= lineStart) {
          cursor = lineStart;
          break;
        }
        lineNo += 1;
        cursor = nl + 1;
      }
      const lineEnd = text.indexOf("\n", idx);
      const rawLine = text.slice(lineStart, lineEnd < 0 ? text.length : lineEnd);
      const lineHasRes = mayHaveRes && rawLine.includes("res://");
      const code = rawLine.includes("#") ? stripGdLineComment(rawLine) : rawLine;
      if (!code.trim()) continue;
      const seenOnLine = new Set();
      const push = (to, kind, compileTime) => {
        if (!to || to === file.rel) return;
        const key = `${to}|${compileTime ? 1 : 0}`;
        if (seenOnLine.has(key)) return;
        seenOnLine.add(key);
        edges.push({ from: file.rel, to, line: lineNo, kind, compileTime });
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
      if (mayHaveClassRef) {
        for (const name of classRefs(blankGdStrings(code))) {
          if (shadowed.has(name)) continue;
          const target = classNames.get(name);
          if (target && target !== file.rel) {
            push(target, "class_name", true);
          }
        }
      }
    }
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

function collectOwnPrivateMembers(text) {
  const own = new Set();
  const len = text.length;
  let pos = 0;
  while (pos < len) {
    const nl = text.indexOf("\n", pos);
    const lineEnd = nl < 0 ? len : nl;
    let s = pos;
    while (s < lineEnd && (text.charCodeAt(s) === 32 || text.charCodeAt(s) === 9)) s++;
    if (s < lineEnd) {
      const c0 = text.charCodeAt(s);
      if (c0 === 64 || c0 === 102 || c0 === 118 || c0 === 99 || c0 === 115 || c0 === 101) {
        const line = text.slice(s, lineEnd);
        if (line.includes(" _") || line.includes("\t_")) {
          const match = OWN_PRIVATE_DECL_LINE_RE.exec(line);
          if (match) own.add(match[1]);
        }
      }
    }
    if (nl < 0) break;
    pos = nl + 1;
  }
  return own;
}

const DOT_PRIVATE_RE = /([A-Za-z_][A-Za-z0-9_]*|\)|\]|\})\s*\.\s*(_[A-Za-z][A-Za-z0-9_]*)\b/g;
const PRIVATE_MEMBER_RE = /\.\s*_[A-Za-z]/;
const REFLECT_PRIVATE_RE =
  /([A-Za-z_][A-Za-z0-9_]*|\)|\]|\})\s*\.\s*(get|set|call|call_deferred|has_method)\s*\(\s*["'](_[A-Za-z][A-Za-z0-9_]*)["']/g;

// quirk: looser than the two rules below. A blanked string counts as space, so .  _x may hide behind a quote.
const MAY_REACH_IN = /\.[^\S\n]*(?:_[A-Za-z]|["'])|["']_/g;

function lintPrivateReachIn(filePath, text, rule) {
  if (!text.includes(".") || !text.includes("_")) return [];
  MAY_REACH_IN.lastIndex = 0;
  let m = MAY_REACH_IN.exec(text);
  if (!m) return [];
  let ownPrivates;
  const isOwn = (member) => {
    ownPrivates ??= collectOwnPrivateMembers(text);
    return ownPrivates.has(member);
  };
  const findings = [];
  const scopePrefix = rule === "L25" ? "test " : "";
  const fixAdvice =
    rule === "L25"
      ? "assert via public API instead"
      : "add a narrow public method on the owning module";

  let cursor = 0;
  let lineNo = 1;
  let lastLineStart = -1;
  while (m !== null) {
    const idx = m.index;
    const lineStart = text.lastIndexOf("\n", idx - 1) + 1;
    if (lineStart !== lastLineStart) {
      lastLineStart = lineStart;
      while (cursor < lineStart) {
        const nextNl = text.indexOf("\n", cursor);
        if (nextNl < 0 || nextNl >= lineStart) {
          cursor = lineStart;
          break;
        }
        lineNo += 1;
        cursor = nextNl + 1;
      }
      const lineEnd = text.indexOf("\n", idx);
      const rawLine = text.slice(lineStart, lineEnd < 0 ? text.length : lineEnd);
      const code = rawLine.includes("#") ? stripGdLineComment(rawLine) : rawLine;
      if (code.includes(".") && code.includes("_")) {
        const stripped = code.includes('"') || code.includes("'") ? blankGdStrings(code) : code;
        if (PRIVATE_MEMBER_RE.test(stripped)) {
          DOT_PRIVATE_RE.lastIndex = 0;
          let match;
          while ((match = DOT_PRIVATE_RE.exec(stripped)) !== null) {
            const receiver = match[1];
            const member = match[2];
            if (receiver === "self" || receiver === "super") continue;
            if (GODOT_VIRTUALS.has(member) || isOwn(member)) continue;
            const label =
              receiver === ")" || receiver === "]" || receiver === "}"
                ? `...${receiver}`
                : receiver;
            findings.push(
              finding(
                rule,
                filePath,
                lineNo,
                `${scopePrefix}cross-file private reach-in (${label}.${member}); ${fixAdvice}`,
              ),
            );
          }
        }

        if (code.includes('"_') || code.includes("'_")) {
          REFLECT_PRIVATE_RE.lastIndex = 0;
          let match;
          while ((match = REFLECT_PRIVATE_RE.exec(code)) !== null) {
            const receiver = match[1];
            const method = match[2];
            const member = match[3];
            if (receiver === "self" || receiver === "super") continue;
            if (GODOT_VIRTUALS.has(member) || isOwn(member)) continue;
            const label =
              receiver === ")" || receiver === "]" || receiver === "}"
                ? `...${receiver}`
                : receiver;
            findings.push(
              finding(
                rule,
                filePath,
                lineNo,
                `${scopePrefix}cross-file reflected private reach-in (${label}.${method}("${member}")); ${fixAdvice}`,
              ),
            );
          }
        }
      }
      if (lineEnd >= 0) MAY_REACH_IN.lastIndex = lineEnd + 1;
      else break;
    }
    m = MAY_REACH_IN.exec(text);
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
