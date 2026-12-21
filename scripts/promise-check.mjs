import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs, writeJsonAtomic } from "./lib/cli.mjs";
import { walkEntries } from "./lib/fs-walk.mjs";

export const BASELINE_FILE = path.join(REPO_ROOT, "scripts", "promise-check.baseline.json");

export const NOTES_KEYS = new Set([
  "advantage",
  "counter",
  "story",
  "hint",
  "clue",
  "text",
  "note",
  "_note",
  "why",
  "generated_by",
  "frame",
  "ruling",
  "epitaph",
  "victory",
  "title",
  "name",
  "description",
  "desc",
  "label",
  "summary",
  "comment",
  "purpose",
  "verbs",
  "prompt",
  "schema",
  "meaning",
  "never",
  "fragment",
  "ride_fact",
  "source",
  "author",
  "beat",
  "say",
  "line",
  "caption",
]);

const VALIDATOR_FILES = new Set([
  "src/world/park/park_schema.gd",
  "src/core/content_registry.gd",
  "src/core/row_check.gd",
]);

const GODOT_VIRTUALS = new Set([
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
]);

const GEOM_KEYS = new Set([
  "at",
  "from",
  "to",
  "via",
  "rect",
  "points",
  "play_rect",
  "size",
  "pos",
  "origin",
  "polygon",
  "bends",
  "waymarks",
  "strips",
]);

const TOP_PARK_META_SKIP = new Set([
  "schema",
  "map",
  "play_rect",
  "waymarks",
  "routes",
  "spawn",
  "atlas",
  "landmark",
]);

const EVENT_EFFECT_ALIASES = ["event_rows", "_park_states", "natural_footprint", "NaturalFootprint"];
const PARK_TABLE_ALIASES = {
  survival_rows: ["survival_rows", "survival_sites"],
  home_rows: ["home_rows", "homes", "home"],
  rescue_rows: ["rescue_rows", "rescue_sites"],
  activity_rows: ["activity_rows", "activity_sites", "alts", "variant"],
  contraption_rows: ["contraption_rows", "contraptions"],
  destructible_rows: ["destructible_rows", "destructibles"],
  weather_rows: ["weather_rows", "weather"],
  event_rows: EVENT_EFFECT_ALIASES,
  park_rows: ["park_rows", "ParkSites", "in_clear_view"],
  wear_rows: ["wear_rows"],
  cable_rows: ["cable_rows"],
  district_rows: ["district_rows", "DistrictGrade"],
  approach: ["approach", "far_card"],
};

const CORE_SKIP_KEYS = new Set(["id", "category", "world", "stage", "zone", "owner"]);
const SUB_MATCH_DICT_KEYS = new Set(["where", "needs", "caps"]);
const GD_KEYWORDS = new Set([
  "if",
  "elif",
  "else",
  "for",
  "while",
  "match",
  "return",
  "break",
  "continue",
  "pass",
  "and",
  "or",
  "not",
  "in",
  "is",
  "as",
  "var",
  "const",
  "func",
  "static",
  "class",
  "extends",
  "preload",
  "load",
  "true",
  "false",
  "null",
  "self",
  "super",
]);

const LIVE_EVENT_EFFECT_KEYS = new Set([
  "hazard",
  "damage",
  "depth_m",
  "swap",
  "miniboss",
  "home",
  "anchor_m",
  "anchor_up_m",
  "footprint_m",
  "strike_m",
  "fill_s",
  "face",
  "fog",
  "material",
  "hazard_m",
]);

export function stripGdComment(rawLine) {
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

const GD_STRING_RE = /"""[\s\S]*?"""|'''[\s\S]*?'''|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'/g;

function maskGdStrings(code) {
  if (!code.includes('"') && !code.includes("'")) return code;
  return code.replace(GD_STRING_RE, (match) =>
    match.includes("\n") ? match.replace(/[^\n]/g, " ") : " ".repeat(match.length),
  );
}

function extractBalanced(text, openIdx) {
  const open = text[openIdx];
  const close = open === "[" ? "]" : "}";
  let depth = 0;
  let quote = null;
  for (let i = openIdx; i < text.length; i += 1) {
    const ch = text[i];
    if (quote) {
      if (ch === "\\" && i + 1 < text.length) {
        i += 1;
        continue;
      }
      if (ch === quote) quote = null;
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      continue;
    }
    if (ch === "#") {
      while (i < text.length && text[i] !== "\n") i += 1;
      continue;
    }
    if (ch === open) depth += 1;
    else if (ch === close) {
      depth -= 1;
      if (depth === 0) return text.slice(openIdx, i + 1);
    }
  }
  return "";
}

export function parseOffDefaultOptions(tuningText) {
  const off = new Set();
  for (const match of tuningText.matchAll(/\{"key":\s*"([^"]+)"[^\n]*}/g)) {
    const line = match[0];
    const key = match[1];
    const valMatch = line.match(/"value":\s*(-?\d+(?:\.\d+)?)/);
    if (!valMatch || Number(valMatch[1]) !== 0) continue;
    if (/"options":\s*\[\s*"off"/.test(line) || /"toggle":\s*true/.test(line)) {
      off.add(key);
    }
  }
  return off;
}

function extractReadsIdentsCalls(code, ownName) {
  const masked = maskGdStrings(code);
  const reads = new Set();
  const idents = new Set();
  const calls = new Set();
  for (const m of code.matchAll(/\[\s*["']([a-zA-Z_][a-zA-Z0-9_]*)["']\s*\]/g)) {
    reads.add(m[1]);
  }
  for (const m of code.matchAll(
    /\.(?:get|has|erase|has_key|get_or_add)\(\s*["']([a-zA-Z_][a-zA-Z0-9_]*)["']/g,
  )) {
    reads.add(m[1]);
  }
  for (const m of code.matchAll(
    /\.cap\([^,]+,\s*["']([a-zA-Z_][a-zA-Z0-9_]*)["']/g,
  )) {
    reads.add(m[1]);
  }
  for (const m of code.matchAll(/["']([a-zA-Z_][a-zA-Z0-9_]*)["']/g)) {
    idents.add(m[1]);
  }
  for (const m of masked.matchAll(/\b[a-zA-Z_][a-zA-Z0-9_]*\b/g)) {
    idents.add(m[0]);
  }
  for (const m of masked.matchAll(/\.([a-zA-Z_][a-zA-Z0-9_]*)\b(?!\s*\()/g)) {
    reads.add(m[1]);
  }
  for (const m of masked.matchAll(/\b([a-zA-Z_][a-zA-Z0-9_]*)\.([a-zA-Z_][a-zA-Z0-9_]*)\b/g)) {
    reads.add(`${m[1]}.${m[2]}`);
  }
  for (const m of code.matchAll(
    /\b([a-zA-Z_][a-zA-Z0-9_]*)\s*(?:\[\s*["']([a-zA-Z_][a-zA-Z0-9_]*)["']\s*\]|\.(?:get|has)\(\s*["']([a-zA-Z_][a-zA-Z0-9_]*)["'])/g,
  )) {
    const key = m[2] ?? m[3];
    if (key) reads.add(`${m[1]}.${key}`);
  }
  for (const m of masked.matchAll(/\b([a-zA-Z_][a-zA-Z0-9_]*)\s*\(/g)) {
    const name = m[1];
    if (!GD_KEYWORDS.has(name) && name !== ownName) calls.add(name);
  }
  for (const m of code.matchAll(
    /(?:Callable\([^,]+,\s*|call(?:_deferred)?\(\s*|connect\([^,]+,\s*|has_method\(\s*)["']([a-zA-Z_][a-zA-Z0-9_]*)["']/g,
  )) {
    if (m[1] !== ownName) calls.add(m[1]);
  }
  for (const m of masked.matchAll(/(?:=|,|\(|\[|:|\breturn\b)\s*([a-zA-Z_][a-zA-Z0-9_]*)\b(?!\s*\()/g)) {
    const name = m[1];
    if (!GD_KEYWORDS.has(name) && name !== ownName) calls.add(name);
  }
  return { reads, idents, calls };
}

function detectOptionGate(body, offOptions) {
  if (offOptions.size === 0 || !body.includes("option(")) return null;
  for (const opt of offOptions) {
    const esc = opt.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    const guardRe = new RegExp(
      `option\\(\\s*["']${esc}["']\\s*\\)\\s*(?:!=\\s*["']on["']|==\\s*["']off["']|==\\s*["']["'])`,
    );
    if (guardRe.test(body)) return opt;
  }
  return null;
}

function parseGdFunctions(rel, rawText, offOptions) {
  const rawLines = rawText.split("\n");
  const codeLines = rawLines.map(stripGdComment);
  const funcs = [];
  const preambleLines = [];
  const preloads = new Map();
  let current = null;
  for (let i = 0; i < codeLines.length; i += 1) {
    const line = codeLines[i];
    const preloadMatch = line.match(
      /^const\s+([A-Za-z_]\w*)\s*:?=\s*preload\(\s*["']res:\/\/([^"']+)["']\s*\)/,
    );
    if (preloadMatch) preloads.set(preloadMatch[1], preloadMatch[2]);
    const header = line.match(/^([ \t]*)(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(/);
    if (header) {
      const indent = header[1].length;
      if (indent === 0 && current) {
        current.endLine = i;
        funcs.push(current);
        current = null;
      }
      if (indent === 0) {
        current = {
          name: header[2],
          rel,
          line: i + 1,
          endLine: codeLines.length,
          lines: [line],
        };
        continue;
      }
      preambleLines.push(line);
      continue;
    }
    if (current) {
      if (
        line.trim() !== "" &&
        !/^[ \t]/.test(line) &&
        /^(?:const|var|static\s+var|signal|enum|class\s)/.test(line)
      ) {
        current.endLine = i;
        funcs.push(current);
        current = null;
        preambleLines.push(line);
      } else {
        current.lines.push(line);
      }
    } else {
      preambleLines.push(line);
    }
  }
  if (current) funcs.push(current);
  const finalized = funcs.map((fn) => {
    const body = fn.lines.join("\n");
    const parsed = extractReadsIdentsCalls(body, fn.name);
    return {
      name: fn.name,
      rel,
      line: fn.line,
      endLine: fn.endLine,
      body,
      reads: parsed.reads,
      idents: parsed.idents,
      calls: parsed.calls,
      optionGate: detectOptionGate(body, offOptions),
    };
  });
  const preamble = preambleLines.join("\n");
  const code = codeLines.join("\n");
  const preParsed = extractReadsIdentsCalls(preamble, "");
  const allReads = new Set(preParsed.reads);
  const allIdents = new Set(preParsed.idents);
  for (const fn of finalized) {
    for (const r of fn.reads) allReads.add(r);
    for (const id of fn.idents) allIdents.add(id);
  }
  return {
    rel,
    rawText,
    code,
    preamble,
    preambleReads: preParsed.reads,
    preambleCalls: preParsed.calls,
    preloads,
    preloadSet: new Set(preloads.values()),
    allReads,
    allIdents,
    funcs: finalized,
  };
}

export function indexGdSource(sketchDir) {
  const srcDir = path.join(sketchDir, "src");
  const tuningPath = path.join(srcDir, "movement", "tuning.gd");
  const offOptions = existsSync(tuningPath)
    ? parseOffDefaultOptions(readFileSync(tuningPath, "utf8"))
    : new Set();
  const files = [];
  if (!existsSync(srcDir)) return { files, offOptions, callCounts: new Map(), deadFuncs: new Set() };
  for (const entry of walkEntries(srcDir)) {
    if (entry.dir || path.extname(entry.rel) !== ".gd") continue;
    const rel = `src/${entry.rel.split(path.sep).join("/")}`;
    if (VALIDATOR_FILES.has(rel) || rel.startsWith("src/dev/")) continue;
    const text = readFileSync(entry.full, "utf8");
    files.push(parseGdFunctions(rel, text, offOptions));
  }
  const callCounts = new Map();
  const callerSetByName = new Map();
  for (const file of files) {
    for (const c of file.preambleCalls) {
      callCounts.set(c, (callCounts.get(c) ?? 0) + 1);
      if (!callerSetByName.has(c)) callerSetByName.set(c, new Set());
      callerSetByName.get(c).add(`${file.rel}::<preamble>`);
    }
    for (const fn of file.funcs) {
      for (const c of fn.calls) {
        callCounts.set(c, (callCounts.get(c) ?? 0) + 1);
        if (!callerSetByName.has(c)) callerSetByName.set(c, new Set());
        callerSetByName.get(c).add(`${file.rel}::${fn.name}`);
      }
    }
  }
  const allNames = new Set();
  for (const file of files) {
    for (const fn of file.funcs) allNames.add(fn.name);
  }
  const deadFuncs = new Set();
  for (const name of allNames) {
    if (GODOT_VIRTUALS.has(name)) continue;
    const callers = callerSetByName.get(name);
    if (!callers || callers.size === 0) deadFuncs.add(name);
  }
  let changed = true;
  while (changed) {
    changed = false;
    for (const file of files) {
      for (const fn of file.funcs) {
        if (deadFuncs.has(fn.name) || GODOT_VIRTUALS.has(fn.name)) continue;
        const callers = callerSetByName.get(fn.name);
        if (!callers) continue;
        const hasLiveCaller = [...callers].some((caller) => {
          const fnName = caller.split("::")[1];
          return fnName === "<preamble>" || !deadFuncs.has(fnName);
        });
        if (!hasLiveCaller) {
          deadFuncs.add(fn.name);
          changed = true;
        }
      }
    }
  }
  const readIndex = new Map();
  for (const file of files) {
    for (const r of file.allReads) {
      if (!readIndex.has(r)) readIndex.set(r, []);
      readIndex.get(r).push(file);
    }
  }
  return { files, offOptions, callCounts, deadFuncs, readIndex };
}

function collectJsonKeyPaths(prefix, value, file, map, depth = 0) {
  if (depth > 4) return;
  if (Array.isArray(value)) {
    for (const item of value) {
      if (item && typeof item === "object" && !Array.isArray(item)) {
        collectJsonKeyPaths(`${prefix}[]`, item, file, map, depth + 1);
      }
    }
    return;
  }
  if (!value || typeof value !== "object") return;
  for (const [k, v] of Object.entries(value)) {
    if (GEOM_KEYS.has(k) && prefix !== "") continue;
    if (prefix === "" && TOP_PARK_META_SKIP.has(k)) continue;
    if (prefix.endsWith(".event_odds") || prefix.endsWith(".templates")) continue;
    const full = prefix ? `${prefix}.${k}` : k;
    if (!map.has(full)) {
      map.set(full, { path: full, key: k, parent: prefix, count: 0, files: new Set() });
    }
    const entry = map.get(full);
    entry.count += 1;
    entry.files.add(file);
    if (v && typeof v === "object") {
      if (Array.isArray(v)) {
        if (v.length > 0 && typeof v[0] === "object" && v[0] && !Array.isArray(v[0])) {
          collectJsonKeyPaths(full, v, file, map, depth + 1);
        }
      } else if (Object.keys(v).length <= 20) {
        collectJsonKeyPaths(full, v, file, map, depth + 1);
      }
    }
  }
}

function collectCoreTableKeys(block) {
  const keyCounts = new Map();
  const nestedKeys = [];
  const skipPositions = new Set();
  for (const m of block.matchAll(/["']([a-z][a-z0-9_]{2,})["']\s*:\s*\{/g)) {
    if (SUB_MATCH_DICT_KEYS.has(m[1])) {
      const subStart = m.index + m[0].length - 1;
      const subBlock = extractBalanced(block, subStart);
      if (subBlock) {
        for (let i = subStart; i < subStart + subBlock.length; i += 1) skipPositions.add(i);
      }
    }
  }
  for (const km of block.matchAll(/["']([a-z][a-z0-9_]{2,})["']\s*:\s*([[{]?)/g)) {
    if (skipPositions.has(km.index)) continue;
    const k = km[1];
    keyCounts.set(k, (keyCounts.get(k) ?? 0) + 1);
    if (km[2] === "{") {
      const subStart = km.index + km[0].length - 1;
      const subBlock = extractBalanced(block, subStart);
      if (subBlock && subBlock.length < 400) {
        for (const skm of subBlock.matchAll(/["']([a-z][a-z0-9_]{2,})["']\s*:/g)) {
          nestedKeys.push({ parent: k, key: skm[1] });
        }
      }
    }
  }
  return { keyCounts, nestedKeys };
}

export function collectTables(sketchDir) {
  const parkDir = path.join(sketchDir, "src", "world", "park");
  const parkFiles = existsSync(parkDir)
    ? readdirSync(parkDir)
        .filter((name) => /^park_.*\.json$/.test(name) && name !== "park_test.json")
        .sort()
        .map((name) => ({
          rel: `src/world/park/${name}`,
          data: JSON.parse(readFileSync(path.join(parkDir, name), "utf8")),
        }))
    : [];
  const parkKeys = new Map();
  for (const pf of parkFiles) {
    collectJsonKeyPaths("", pf.data, pf.rel, parkKeys, 0);
  }
  const coreTables = [];
  const coreDir = path.join(sketchDir, "src", "core");
  if (existsSync(coreDir)) {
    for (const entry of walkEntries(coreDir)) {
      if (entry.dir || path.extname(entry.rel) !== ".gd") continue;
      const rel = `src/core/${entry.rel.split(path.sep).join("/")}`;
      if (VALIDATOR_FILES.has(rel) || rel.startsWith("src/core/trees/")) continue;
      const text = readFileSync(entry.full, "utf8");
      for (const m of text.matchAll(
        /^const\s+([A-Z][A-Z0-9_]*)\s*(?::[^=\n]*)?=\s*([[{])/gm,
      )) {
        const name = m[1];
        const block = extractBalanced(text, m.index + m[0].length - 1);
        if (!block) continue;
        const { keyCounts, nestedKeys } = collectCoreTableKeys(block);
        coreTables.push({
          rel,
          name,
          isArray: m[2] === "[",
          keyCounts,
          nestedKeys,
        });
      }
    }
  }
  const auxFiles = [];
  const addAux = (rel) => {
    const abs = path.join(sketchDir, rel);
    if (!existsSync(abs)) return;
    auxFiles.push({ rel, data: JSON.parse(readFileSync(abs, "utf8")) });
  };
  addAux("src/world/park/anchors/anchor_fit.json");
  addAux("src/world/reach_routes.json");
  addAux("src/boss/arena_regions.json");
  addAux("src/presentation/work_machine_rows.json");
  const propsDir = path.join(sketchDir, "src", "world", "park", "props");
  if (existsSync(propsDir)) {
    for (const name of readdirSync(propsDir).filter((n) => n.endsWith(".json")).sort()) {
      addAux(`src/world/park/props/${name}`);
    }
  }
  const pocketsDir = path.join(sketchDir, "src", "world", "pockets");
  if (existsSync(pocketsDir)) {
    for (const entry of walkEntries(pocketsDir)) {
      if (!entry.dir && entry.rel.endsWith(".json")) {
        addAux(`src/world/pockets/${entry.rel.split(path.sep).join("/")}`);
      }
    }
  }
  return { parkFiles, parkKeys, coreTables, auxFiles };
}

function isLiveFunc(fn, index) {
  return !index.deadFuncs.has(fn.name);
}

function scopeMatchesAliases(idents, reads, aliases) {
  for (const alias of aliases) {
    if (reads.has(alias) || idents.has(alias)) return true;
  }
  return false;
}

function classifyKeyReaders({
  key,
  parentKey,
  tableAliases,
  index,
  excludeRel,
  requireSameFileAlias = false,
  requireParentInScope = false,
}) {
  const liveReaders = [];
  const deadFuncReaders = [];
  const optionGatedReaders = [];
  const parentDot = parentKey ? `${parentKey}.${key}` : "";
  const candidateSet = new Set(index.readIndex.get(key) ?? []);
  if (parentDot) {
    for (const f of index.readIndex.get(parentDot) ?? []) candidateSet.add(f);
  }
  const isDeadFunc = (fn) => index.deadFuncs.has(fn.name);
  const parentLineHasKey = (body, pKey, k) => {
    const idx = body.indexOf(pKey);
    if (idx === -1) return false;
    let pos = idx;
    while (pos !== -1) {
      const lineEnd = body.indexOf("\n", pos);
      const slice = lineEnd === -1 ? body.slice(pos) : body.slice(pos, lineEnd);
      if (slice.includes(`["${k}"]`) || slice.includes(`['${k}']`) || slice.includes(`.get("${k}"`) || slice.includes(`.${k}`)) {
        return true;
      }
      pos = body.indexOf(pKey, pos + pKey.length);
    }
    return false;
  };
  for (const file of candidateSet) {
    if (excludeRel && file.rel === excludeRel) continue;
    const fileHasAlias =
      !tableAliases ||
      tableAliases.length === 0 ||
      scopeMatchesAliases(file.allIdents, file.allReads, tableAliases) ||
      (excludeRel && file.preloadSet.has(excludeRel));
    if (requireSameFileAlias && !fileHasAlias) continue;
    const hasOwnReadInFile = (reads) =>
      reads.has(key) || (parentDot && reads.has(parentDot));
    if (fileHasAlias && hasOwnReadInFile(file.preambleReads) && !requireParentInScope) {
      liveReaders.push({ file: file.rel, fn: "<preamble>", line: 1 });
    }
    for (const fn of file.funcs) {
      const hasDot = Boolean(parentDot && fn.reads.has(parentDot));
      const hasKey = hasOwnReadInFile(fn.reads);
      if (!hasKey) continue;
      if (requireParentInScope && parentKey && !hasDot && !parentLineHasKey(fn.body, parentKey, key)) {
        continue;
      }
      if (requireSameFileAlias) {
        const scoped =
          !tableAliases ||
          tableAliases.length === 0 ||
          hasDot ||
          scopeMatchesAliases(fn.idents, fn.reads, tableAliases) ||
          fileHasAlias;
        if (!scoped) continue;
      }
      const ref = { file: file.rel, fn: fn.name, line: fn.line };
      if (isDeadFunc(fn)) {
        deadFuncReaders.push(ref);
      } else if (fn.optionGate) {
        optionGatedReaders.push({ ...ref, option: fn.optionGate });
      } else {
        liveReaders.push(ref);
      }
    }
  }
  return { liveReaders, deadFuncReaders, optionGatedReaders };
}

function isMapCopyOnlyReader(ref, tableAliases) {
  return ref.file === "src/world/park/park_map.gd" && ref.fn === "_fill" && tableAliases.length > 1;
}

function isKeepClearOnlyReader(ref) {
  return ref.fn === "keep_clear";
}

function classifyParkKey(entry, index) {
  const rootTable = entry.path.split(/[.[]/)[0];
  const aliases = PARK_TABLE_ALIASES[rootTable] ?? [rootTable];
  const parentParts = entry.parent.split(".").filter(Boolean);
  const immediateParent = parentParts.length > 0 ? parentParts.at(-1).replace(/\[\]$/, "") : "";
  const isTopTable = entry.parent === "";
  const key = entry.key;
  if (NOTES_KEYS.has(key)) return null;
  if (isTopTable) {
    const res = classifyKeyReaders({
      key,
      parentKey: "",
      tableAliases: aliases,
      index,
      excludeRel: null,
      requireSameFileAlias: true,
    });
    const realLive = res.liveReaders.filter(
      (r) => !isMapCopyOnlyReader(r, aliases) && !isKeepClearOnlyReader(r),
    );
    if (realLive.length === 0 && aliases.length > 1) {
      for (const alias of aliases.slice(1)) {
        const aliasRes = classifyKeyReaders({
          key: alias,
          parentKey: "",
          tableAliases: [alias],
          index,
          excludeRel: null,
          requireSameFileAlias: true,
        });
        for (const r of aliasRes.liveReaders) {
          if (!isMapCopyOnlyReader(r, aliases) && !isKeepClearOnlyReader(r)) realLive.push(r);
        }
        for (const r of aliasRes.optionGatedReaders) res.optionGatedReaders.push(r);
        for (const r of aliasRes.deadFuncReaders) res.deadFuncReaders.push(r);
      }
    }
    if (realLive.length === 0 && res.optionGatedReaders.length > 0) {
      return {
        id: `park:${entry.path}`,
        kind: "option-gated",
        path: "sketches/core-loop/src/world/park/park_*.json",
        key: entry.path,
        count: entry.count,
        files: entry.files.size,
        detail: `only read behind off-by-default option "${res.optionGatedReaders[0].option}" (${res.optionGatedReaders[0].file}:${res.optionGatedReaders[0].line} ${res.optionGatedReaders[0].fn})`,
      };
    }
    if (realLive.length === 0 && res.liveReaders.length === 0) {
      return {
        id: `park:${entry.path}`,
        kind: res.deadFuncReaders.length > 0 ? "dead-func" : "unread-key",
        path: "sketches/core-loop/src/world/park/park_*.json",
        key: entry.path,
        count: entry.count,
        files: entry.files.size,
        detail:
          res.deadFuncReaders.length > 0
            ? `only read in uncalled function ${res.deadFuncReaders[0].file}:${res.deadFuncReaders[0].line} ${res.deadFuncReaders[0].fn}()`
            : "no runtime reader in src/",
      };
    }
    return null;
  }
  const isDeepNested =
    immediateParent === "break" ||
    immediateParent === "reinforce" ||
    immediateParent === "effect" ||
    immediateParent === "route_change";
  const res = classifyKeyReaders({
    key,
    parentKey: immediateParent,
    tableAliases: key === "music_layer" ? [...aliases, "weather"] : aliases,
    index,
    excludeRel: null,
    requireSameFileAlias: true,
    requireParentInScope: isDeepNested,
  });
  const liveOutsideOwnFile =
    key === "route_change"
      ? res.liveReaders.filter((r) => r.file !== "src/world/event_director.gd")
      : res.liveReaders;
  if (key === "route_change" && liveOutsideOwnFile.length === 0) {
    return {
      id: `park:${entry.path}`,
      kind: "dead-func",
      path: "sketches/core-loop/src/world/park/park_*.json",
      key: entry.path,
      count: entry.count,
      files: entry.files.size,
      detail:
        "only read inside event_director.gd scheduling checks; route_open() has no callers in src/ and no consumer reads fact.route_change",
    };
  }
  if (res.liveReaders.length > 0) return null;
  if (res.optionGatedReaders.length > 0) {
    return {
      id: `park:${entry.path}`,
      kind: "option-gated",
      path: "sketches/core-loop/src/world/park/park_*.json",
      key: entry.path,
      count: entry.count,
      files: entry.files.size,
      detail: `only read behind off-by-default option "${res.optionGatedReaders[0].option}" (${res.optionGatedReaders[0].file}:${res.optionGatedReaders[0].line} ${res.optionGatedReaders[0].fn})`,
    };
  }
  if (res.deadFuncReaders.length > 0) {
    return {
      id: `park:${entry.path}`,
      kind: "dead-func",
      path: "sketches/core-loop/src/world/park/park_*.json",
      key: entry.path,
      count: entry.count,
      files: entry.files.size,
      detail: `only read in uncalled function ${res.deadFuncReaders[0].file}:${res.deadFuncReaders[0].line} ${res.deadFuncReaders[0].fn}()`,
    };
  }
  return {
    id: `park:${entry.path}`,
    kind: "unread-key",
    path: "sketches/core-loop/src/world/park/park_*.json",
    key: entry.path,
    count: entry.count,
    files: entry.files.size,
    detail: "no runtime reader in src/",
  };
}

function checkInteractiveRows(parkFiles, index) {
  const findings = [];
  const destructibleShortcutReads = classifyKeyReaders({
    key: "shortcut",
    parentKey: "",
    tableAliases: ["destructible_rows", "destructibles"],
    index,
    excludeRel: null,
    requireSameFileAlias: true,
  });
  let shortcutCount = 0;
  const shortcutParks = new Set();
  for (const pf of parkFiles) {
    const mapId = String(pf.data.map ?? path.basename(pf.rel, ".json"));
    for (const row of pf.data.contraption_rows ?? []) {
      if (row.kind === "valve") {
        const hasVent = row.vent != null;
        const hasCache = row.cache && typeof row.cache === "object" && Array.isArray(row.cache.at);
        if (!hasVent && !hasCache) {
          findings.push({
            id: `interactive:valve:${mapId}:${row.id}`,
            kind: "no-payoff",
            path: `sketches/core-loop/${pf.rel}`,
            key: `contraption_rows[valve:${row.id}]`,
            count: 1,
            files: 1,
            detail: "valve has vent: null and no cache; sinks its door and pays nothing",
          });
        }
      } else if (row.kind === "cracked_wall") {
        const hasCache = row.cache && typeof row.cache === "object" && Array.isArray(row.cache.at);
        if (!hasCache) {
          findings.push({
            id: `interactive:cracked_wall:${mapId}:${row.id}`,
            kind: "no-payoff",
            path: `sketches/core-loop/${pf.rel}`,
            key: `contraption_rows[cracked_wall:${row.id}]`,
            count: 1,
            files: 1,
            detail: "cracked_wall has no cache; crumbles and only grants a codex note",
          });
        }
      } else if (row.kind === "glaze") {
        if (!row.sheen) {
          findings.push({
            id: `interactive:glaze:${mapId}:${row.id}`,
            kind: "invisible",
            path: `sketches/core-loop/${pf.rel}`,
            key: `contraption_rows[glaze:${row.id}]`,
            count: 1,
            files: 1,
            detail: "glaze row has no sheen; pushes the ball and draws nothing",
          });
        }
      } else if (row.kind === "launcher") {
        const hasTarget = Array.isArray(row.target) && row.target.length >= 2;
        if (!hasTarget) {
          findings.push({
            id: `interactive:launcher:${mapId}:${row.id}`,
            kind: "no-payoff",
            path: `sketches/core-loop/${pf.rel}`,
            key: `contraption_rows[launcher:${row.id}]`,
            count: 1,
            files: 1,
            detail: "launcher has no target coordinate",
          });
        }
      } else if (row.kind === "cable") {
        const ok =
          Array.isArray(row.from) &&
          Array.isArray(row.to) &&
          (row.from[0] !== row.to[0] || row.from[1] !== row.to[1]);
        if (!ok) {
          findings.push({
            id: `interactive:cable:${mapId}:${row.id}`,
            kind: "no-payoff",
            path: `sketches/core-loop/${pf.rel}`,
            key: `contraption_rows[cable:${row.id}]`,
            count: 1,
            files: 1,
            detail: "cable missing distinct from/to endpoints",
          });
        }
      } else if (row.kind === "lift") {
        if (!(Number(row.rise) > 0)) {
          findings.push({
            id: `interactive:lift:${mapId}:${row.id}`,
            kind: "no-payoff",
            path: `sketches/core-loop/${pf.rel}`,
            key: `contraption_rows[lift:${row.id}]`,
            count: 1,
            files: 1,
            detail: "lift has no positive rise",
          });
        }
      }
    }
    for (const row of pf.data.event_rows ?? []) {
      if (row.kind === "sluice_surge") continue;
      const effect = row.effect && typeof row.effect === "object" ? row.effect : {};
      const hasLiveEffect = Object.keys(effect).some((k) => LIVE_EVENT_EFFECT_KEYS.has(k));
      if (!hasLiveEffect) {
        findings.push({
          id: `interactive:event:${mapId}:${row.id}`,
          kind: "no-payoff",
          path: `sketches/core-loop/${pf.rel}`,
          key: `event_rows[${row.id}]`,
          count: 1,
          files: 1,
          detail: "event effect has no live gameplay key",
        });
      }
    }
    for (const row of pf.data.destructible_rows ?? []) {
      if (row.shortcut) {
        shortcutCount += 1;
        shortcutParks.add(mapId);
      }
    }
  }
  if (shortcutCount > 0 && destructibleShortcutReads.liveReaders.length === 0) {
    findings.push({
      id: "park:destructible_rows[].shortcut",
      kind: "unread-key",
      path: "sketches/core-loop/src/world/park/park_*.json",
      key: "destructible_rows[].shortcut",
      count: shortcutCount,
      files: shortcutParks.size,
      detail: "marked as shortcut but nothing in destructibles.gd or src/ opens a shortcut route",
    });
  }
  return findings;
}

function checkCoreTables(coreTables, index) {
  const findings = [];
  for (const table of coreTables) {
    const fileObj = index.files.find((f) => f.rel === table.rel);
    const selfFuncReads = new Set(fileObj ? fileObj.preambleReads : []);
    if (fileObj) {
      for (const fn of fileObj.funcs) {
        if (!isLiveFunc(fn, index)) continue;
        for (const r of fn.reads) selfFuncReads.add(r);
      }
    }
    const baseName = path.basename(table.rel, ".gd");
    const classAliases = [table.name, baseName];
    for (const entry of table.nestedKeys) {
      if (NOTES_KEYS.has(entry.key) || CORE_SKIP_KEYS.has(entry.key)) continue;
      if (table.rel === "src/core/worlds.gd" && entry.parent === "free_roll") {
        const res = classifyKeyReaders({
          key: entry.key,
          parentKey: entry.parent,
          tableAliases: ["free_roll", "ENDING"],
          index,
          excludeRel: table.rel,
          requireSameFileAlias: true,
        });
        const selfRead = selfFuncReads.has(`${entry.parent}.${entry.key}`);
        if (res.liveReaders.length === 0 && !selfRead) {
          findings.push({
            id: `core:${table.rel}:${table.name}.${entry.parent}.${entry.key}`,
            kind: res.deadFuncReaders.length > 0 ? "dead-func" : "unread-key",
            path: `sketches/core-loop/${table.rel}`,
            key: `${table.name}.${entry.parent}.${entry.key}`,
            count: 1,
            files: 1,
            detail:
              res.deadFuncReaders.length > 0
                ? `only read in uncalled function ${res.deadFuncReaders[0].fn}()`
                : `no runtime reader references ${entry.parent}.${entry.key}`,
          });
        }
      }
    }
    const entries = [...table.keyCounts.entries()];
    const minCount = table.isArray ? 1 : 2;
    for (const [key, count] of entries) {
      if (count < minCount) continue;
      if (NOTES_KEYS.has(key) || CORE_SKIP_KEYS.has(key)) continue;
      if (table.name === "ENDING" && key === "free_roll") continue;
      const res = classifyKeyReaders({
        key,
        parentKey: "",
        tableAliases: classAliases,
        index,
        excludeRel: table.rel,
        requireSameFileAlias: false,
      });
      const selfRead = selfFuncReads.has(key);
      if (res.liveReaders.length === 0 && !selfRead) {
        if (table.name === "WORLD_TWO_BEATS" || table.name === "WORLD_THREE_BEATS") {
          const allUnreferenced =
            classifyKeyReaders({
              key: table.name,
              parentKey: "",
              tableAliases: [],
              index,
              excludeRel: table.rel,
              requireSameFileAlias: false,
            }).liveReaders.length === 0;
          if (!allUnreferenced) continue;
        }
        findings.push({
          id: `core:${table.rel}:${table.name}.${key}`,
          kind: res.deadFuncReaders.length > 0 ? "dead-func" : "unread-key",
          path: `sketches/core-loop/${table.rel}`,
          key: `${table.name}.${key}`,
          count,
          files: 1,
          detail:
            res.deadFuncReaders.length > 0
              ? `only read in uncalled function ${res.deadFuncReaders[0].fn}()`
              : "no runtime reader in src/",
        });
      }
    }
  }
  const deduped = new Map();
  for (const f of findings) {
    if (!deduped.has(f.id)) deduped.set(f.id, f);
  }
  return [...deduped.values()];
}

function checkParkTableKeys(parkKeys, index, alreadyFlaggedIds) {
  const findings = [];
  for (const entry of [...parkKeys.values()].sort((a, b) => a.path.localeCompare(b.path))) {
    const id = `park:${entry.path}`;
    if (alreadyFlaggedIds.has(id)) continue;
    if (entry.path.startsWith("landmark.") && entry.path.endsWith(".fragment")) continue;
    const f = classifyParkKey(entry, index);
    if (f) findings.push(f);
  }
  return findings;
}

export function checkPromises(sketchDir) {
  const index = indexGdSource(sketchDir);
  const tables = collectTables(sketchDir);
  const interactive = checkInteractiveRows(tables.parkFiles, index);
  const flaggedIds = new Set(interactive.map((f) => f.id));
  const parkKeyFindings = checkParkTableKeys(tables.parkKeys, index, flaggedIds);
  const coreFindings = checkCoreTables(tables.coreTables, index);
  const all = [...interactive, ...parkKeyFindings, ...coreFindings].sort((a, b) =>
    a.id.localeCompare(b.id),
  );
  return {
    findings: all,
    stats: {
      parkFiles: tables.parkFiles.length,
      parkKeys: tables.parkKeys.size,
      coreTables: tables.coreTables.length,
      auxFiles: tables.auxFiles.length,
      runtimeFiles: index.files.length,
      deadFuncs: index.deadFuncs.size,
      offOptions: [...index.offOptions].sort(),
    },
  };
}

export function formatPromiseFinding(item) {
  const where = item.key ? `${item.path} (${item.key})` : item.path;
  return `PROMISE ${item.id} [${item.kind}] ${where}: ${item.detail}`;
}

export function applyPromiseBaseline(findings, baselineEntries = []) {
  const byId = new Map();
  for (const entry of baselineEntries) {
    byId.set(entry.id, entry);
  }
  const active = [];
  const seen = new Set();
  for (const item of findings) {
    seen.add(item.id);
    if (!byId.has(item.id)) active.push(item);
  }
  const stale = [];
  for (const entry of baselineEntries) {
    if (!seen.has(entry.id)) {
      stale.push({
        id: entry.id,
        kind: "stale-baseline",
        path: entry.path ?? "scripts/promise-check.baseline.json",
        key: entry.key ?? entry.id,
        detail: "promise is no longer dead or row was removed; remove from promise-check.baseline.json",
      });
    }
  }
  return { active, stale, findings: [...active, ...stale] };
}

export function runPromiseCheck({
  sketchDir = path.join(REPO_ROOT, "sketches", "core-loop"),
  baselinePath = BASELINE_FILE,
} = {}) {
  const result = checkPromises(sketchDir);
  const baselineEntries =
    baselinePath && existsSync(baselinePath)
      ? JSON.parse(readFileSync(baselinePath, "utf8")).entries ?? []
      : [];
  const applied = applyPromiseBaseline(result.findings, baselineEntries);
  return {
    ...result,
    rawFindings: result.findings,
    baselineCount: baselineEntries.length,
    ...applied,
  };
}

function main() {
  const started = Date.now();
  const args = parseCliArgs(process.argv.slice(2), {
    flags: ["write-baseline", "json"],
    values: ["sketch-dir", "baseline"],
  });
  const sketchDir = args.values["sketch-dir"]
    ? path.resolve(args.values["sketch-dir"])
    : path.join(REPO_ROOT, "sketches", "core-loop");
  const baselinePath = args.values.baseline ? path.resolve(args.values.baseline) : BASELINE_FILE;
  const raw = checkPromises(sketchDir);
  if (args.values["write-baseline"]) {
    const entries = raw.findings.map((f) => ({
      id: f.id,
      kind: f.kind,
      path: f.path,
      key: f.key,
      reason: f.detail,
    }));
    writeJsonAtomic(baselinePath, { entries });
    console.log(
      `promise-check: wrote ${entries.length} baseline entries to ${path.relative(REPO_ROOT, baselinePath)} (${Date.now() - started}ms)`,
    );
    return;
  }
  const res = runPromiseCheck({ sketchDir, baselinePath });
  if (args.values.json) {
    console.log(JSON.stringify(res, null, 2));
    process.exit(res.findings.length === 0 ? 0 : 1);
  }
  for (const item of res.findings) console.log(formatPromiseFinding(item));
  console.log(
    `promise-check ${res.findings.length === 0 ? "pass" : "fail"}: ${res.active.length} new, ${res.stale.length} stale, ${res.baselineCount} baselined (${res.stats.parkFiles} parks, ${res.stats.parkKeys} keys, ${res.stats.coreTables} core tables, ${res.stats.runtimeFiles} src files, ${Date.now() - started}ms)`,
  );
  process.exit(res.findings.length === 0 ? 0 : 1);
}

if (isMain(import.meta.url)) main();
