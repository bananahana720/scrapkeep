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
  "notes",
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
  "size_m",
  "play_rect",
  "waymarks",
  "routes",
  "spawn",
  "atlas",
  "landmark",
]);
const MAP_CONTAINER_KEYS = new Set(["event_odds", "templates", "fits", "glbs", "pilots", "maps"]);
const CORE_SKIP_KEYS = new Set(["id", "category", "world", "stage", "zone", "owner"]);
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
const WEATHER_PASSTHROUGH_KEYS = new Set(["sound", "music_layer"]);
const AUX_SPECS = [
  { rel: "src/world/park/anchors/anchor_fit.json", aliases: ["anchor_fit", "anchor_fit_table"] },
  { rel: "src/world/reach_routes.json", aliases: ["reach_routes", "ROUTES", "set_dressing"] },
  { rel: "src/boss/arena_regions.json", aliases: ["arena_regions", "regions"] },
  { rel: "src/presentation/work_machine_rows.json", aliases: ["work_machine_rows", "ROWS_PATH"] },
];
const GD_STRING_RE = /"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'/g;
const DOT_READ_RE =
  /(?:(?<![a-zA-Z_])|(?=\.))(?:([a-zA-Z_]\w*)\s*\.)?\.?([a-zA-Z_]\w*)\s*\.\s*([a-zA-Z_]\w*)\b(?!\s*\()|\.([a-zA-Z_]\w*)\b(?!\s*\()/g;
const BRACKET_READ_RE =
  /(?:\b([a-zA-Z_]\w*)\s*)?(?:\[\s*["']([a-zA-Z_]\w*)["']\s*\]|\.(?:get|has|erase|has_key|get_or_add)\(\s*["']([a-zA-Z_]\w*)["'])/g;
const MAY_READ_BRACKET = /[[(]\s*["'][a-zA-Z_]/;
const REFLECT_CALL_RE =
  /(?:Callable\([^,]+,\s*|call(?:_deferred)?\(\s*|connect\([^,]+,\s*)["']([a-zA-Z_]\w*)["']/g;
const CONNECT_HANDLER_RE = /\.connect\(\s*(?:self\s*\.\s*)?([A-Za-z_]\w*)\b/g;
const QUOTE_RE = /["']([a-zA-Z_]\w*)["']/g;
const IDENT_RE = /\b[a-zA-Z_]\w*\b/g;

const PARK_TABLE_ALIASES = {
  survival_rows: ["survival_rows", "survival_sites"],
  home_rows: ["home_rows", "homes", "home"],
  rescue_rows: ["rescue_rows", "rescue_sites"],
  activity_rows: ["activity_rows", "activity_sites", "alts", "variant"],
  contraption_rows: [
    "contraption_rows",
    "contraptions",
    "codex",
    "water_tube",
    "catch_wall",
    "tram_car",
  ],
  destructible_rows: ["destructible_rows", "destructibles", "DestructibleVisuals"],
  weather_rows: ["weather_rows", "weather"],
  event_rows: ["event_rows", "_park_states", "natural_footprint", "NaturalFootprint"],
  park_rows: [
    "park_rows",
    "ParkSites",
    "in_clear_view",
    "LANDFORM_SURFACE",
    "talus_mesa",
    "park_lay",
  ],
  wear_rows: ["wear_rows"],
  heat_rows: ["heat_rows", "heat_works", "HeatWorks"],
  sunk_rows: ["sunk_rows"],
  cable_rows: ["cable_rows"],
  chute_rows: ["chute_rows", "flume_chute", "trough"],
  domino_rows: ["domino_rows", "domino_fall", "domino_run", "domino_view"],
  district_rows: ["district_rows", "DistrictGrade"],
  pipe_rows: [
    "pipe_rows",
    "PipeWorks",
    "PipeSweep",
    "GantryCrane",
    "pipe_works",
    "gantry_crane",
    "pipe_sweep",
  ],
  approach: ["approach", "far_card"],
};
const CORE_ROW_TABLES = {
  "src/core/worlds.gd": ["ENDING"],
  "src/core/alpha_defs.gd": ["DEFS", "PRESSURE"],
  "src/core/park_defs.gd": ["PRESSURE"],
  "src/core/slice_defs.gd": ["DEFS"],
  "src/core/secrets.gd": ["ROOMS", "STAGE_ROOMS"],
  "src/core/stage_beats.gd": ["WORLD_TWO_BEATS", "WORLD_THREE_BEATS"],
  "src/core/lore_rows.gd": ["ROWS", "WORLD_TWO_COLD_OPEN", "WORLD_THREE_COLD_OPEN"],
  "src/core/pilot_story.gd": ["CHAPTERS"],
  "src/core/event_kinds.gd": ["LOOT_ROWS"],
};

function stripComment(line) {
  const hash = line.indexOf("#");
  if (hash === -1) return line;
  if (!line.includes('"') && !line.includes("'")) return line.slice(0, hash);
  let quote = null;
  for (let i = 0; i < line.length; i += 1) {
    const ch = line[i];
    if (quote) {
      if (ch === "\\") i += 1;
      else if (ch === quote) quote = null;
    } else if (ch === '"' || ch === "'") quote = ch;
    else if (ch === "#") return line.slice(0, i);
  }
  return line;
}

function maskLineStrings(line) {
  if (!line.includes('"') && !line.includes("'")) return line;
  return line.replace(GD_STRING_RE, (m) => " ".repeat(m.length));
}

function extractBalanced(text, openIdx) {
  const open = text[openIdx];
  const close = open === "[" ? "]" : "}";
  let depth = 0;
  let quote = null;
  for (let i = openIdx; i < text.length; i += 1) {
    const ch = text[i];
    if (quote) {
      if (ch === "\\") i += 1;
      else if (ch === quote) quote = null;
    } else if (ch === '"' || ch === "'") quote = ch;
    else if (ch === "#") {
      const nl = text.indexOf("\n", i);
      if (nl === -1) break;
      i = nl;
    } else if (ch === open) depth += 1;
    else if (ch === close) {
      depth -= 1;
      if (depth === 0) return text.slice(openIdx, i + 1);
    }
  }
  return "";
}

export function parseOffDefaultOptions(tuningText) {
  const off = new Set();
  for (const m of tuningText.matchAll(/\{"key":\s*"([^"]+)"[^\n]*}/g)) {
    const val = m[0].match(/"value":\s*(-?\d+(?:\.\d+)?)/);
    if (
      val &&
      Number(val[1]) === 0 &&
      (/"options":\s*\[\s*"off"/.test(m[0]) || /"toggle":\s*true/.test(m[0]))
    ) {
      off.add(m[1]);
    }
  }
  return off;
}

function lineHasIdent(line, name) {
  for (const quoted of line.matchAll(QUOTE_RE)) if (quoted[1] === name) return true;
  for (const ident of maskLineStrings(line).matchAll(IDENT_RE)) if (ident[0] === name) return true;
  return false;
}

function linesWith(file, name) {
  const code = (file.code ??= [file.preamble, ...file.funcs]
    .flatMap((scope) => scope.lines)
    .join("\n"));
  const lines = [];
  for (let at = code.indexOf(name); at >= 0;) {
    const end = code.indexOf("\n", at);
    lines.push(code.slice(code.lastIndexOf("\n", at) + 1, end < 0 ? undefined : end));
    at = end < 0 ? -1 : code.indexOf(name, end + 1);
  }
  return lines;
}

// quirk: one search per script for all the names the tables ask for costs far less than one per name.
function namesIn(file, names) {
  if (!names.size) return names;
  const word = new RegExp(`\\b(?:${[...names].join("|")})\\b`, "g");
  return new Set(file.text.match(word) ?? []);
}

function mayHold(file, name) {
  if (!file.asked?.has(name)) return file.text.includes(name);
  file.held ??= namesIn(file, file.asked);
  return file.held.has(name);
}

function hasIdent(file, name) {
  if (!name) return false;
  let found = file.identCache.get(name);
  if (found === undefined) {
    found =
      name === path.basename(file.rel, ".gd") ||
      (mayHold(file, name) && linesWith(file, name).some((line) => lineHasIdent(line, name)));
    file.identCache.set(name, found);
  }
  return found;
}

const isWord = (code) =>
  (code >= 97 && code <= 122) ||
  (code >= 65 && code <= 90) ||
  code === 95 ||
  (code >= 48 && code <= 57);
const isSpace = (code) =>
  code === 32 || code === 9 || ((code < 32 || code > 127) && /\s/.test(String.fromCharCode(code)));

function wordBefore(line, at) {
  let from = at;
  while (from > 0 && isSpace(line.charCodeAt(from - 1))) from -= 1;
  while (from > 0 && isWord(line.charCodeAt(from - 1))) from -= 1;
  return from;
}

// quirk: one sign more than the last read, because a bracket behind it makes the read a call.
function afterLastRead(line) {
  let to = line.lastIndexOf(".") + 1;
  while (to < line.length && isSpace(line.charCodeAt(to))) to += 1;
  while (to < line.length && isWord(line.charCodeAt(to))) to += 1;
  while (to < line.length && isSpace(line.charCodeAt(to))) to += 1;
  return to + 1;
}

function scanLineInto(rawLine, scope) {
  const line = stripComment(rawLine);
  if (!line.trim()) return "";
  const masked = maskLineStrings(line);
  if (line.includes("(")) {
    for (let at = masked.indexOf("("); at >= 0; at = masked.indexOf("(", at + 1)) {
      const called = masked.slice(wordBefore(masked, at), at).trimEnd();
      if (called && !/^\d/.test(called) && !GD_KEYWORDS.has(called)) scope.calls.add(called);
    }
    if (
      line.includes("call(") ||
      line.includes("call_deferred(") ||
      line.includes("Callable(") ||
      line.includes("connect(")
    ) {
      REFLECT_CALL_RE.lastIndex = 0;
      let r;
      while ((r = REFLECT_CALL_RE.exec(line)) !== null) scope.calls.add(r[1]);
      if (line.includes(".connect(")) {
        CONNECT_HANDLER_RE.lastIndex = 0;
        let h;
        while ((h = CONNECT_HANDLER_RE.exec(masked)) !== null) scope.calls.add(h[1]);
      }
    }
  }
  const dot = masked.indexOf(".");
  if (dot >= 0) {
    const reads = masked.slice(0, afterLastRead(masked));
    DOT_READ_RE.lastIndex = wordBefore(masked, dot);
    let d;
    while ((d = DOT_READ_RE.exec(reads)) !== null) {
      if (d[2] && d[3]) {
        scope.reads.add(`${d[2]}.${d[3]}`);
        scope.reads.add(d[3]);
      } else if (d[4]) scope.reads.add(d[4]);
    }
  }
  if (
    (line.includes("[") ||
      line.includes(".get(") ||
      line.includes(".has(") ||
      line.includes(".erase(")) &&
    MAY_READ_BRACKET.test(line)
  ) {
    BRACKET_READ_RE.lastIndex = 0;
    let b;
    while ((b = BRACKET_READ_RE.exec(line)) !== null) {
      const k = b[2] ?? b[3];
      if (!k) continue;
      scope.reads.add(k);
      if (b[1]) scope.reads.add(`${b[1]}.${k}`);
    }
  }
  return line;
}

function makeScope() {
  return { reads: new Set(), calls: new Set(), lines: [], optionGate: null };
}

const FUNC_RE = /^(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(/;

function parseGdFile(rel, rawText, offOptions) {
  const rawLines = rawText.split("\n");
  const preamble = makeScope();
  const funcs = [];
  const preloadSet = new Set();
  let cur = null;
  for (let i = 0; i < rawLines.length; i += 1) {
    const raw = rawLines[i];
    const header = FUNC_RE.exec(raw);
    if (header) {
      cur = { name: header[1], rel, line: i + 1, ...makeScope() };
      funcs.push(cur);
      const code = scanLineInto(raw, cur);
      if (code) cur.lines.push(code);
      continue;
    }
    if (
      cur &&
      raw.trim() !== "" &&
      !/^[ \t]/.test(raw) &&
      /^(?:const|var|static\s+var|signal|enum|class\s)/.test(raw)
    ) {
      cur = null;
    }
    const target = cur ?? preamble;
    const code = scanLineInto(raw, target);
    if (!code) continue;
    target.lines.push(code);
    if (!cur && code.includes("preload(")) {
      const pm = code.match(/preload\(\s*["']res:\/\/([^"']+)["']\s*\)/);
      if (pm) preloadSet.add(pm[1]);
    }
    if (cur && !cur.optionGate && offOptions.size > 0 && code.includes("option(")) {
      for (const opt of offOptions) {
        if (
          code.includes(`option("${opt}") != "on"`) ||
          code.includes(`option('${opt}') != 'on'`) ||
          code.includes(`option("${opt}") == "off"`)
        ) {
          cur.optionGate = opt;
          break;
        }
      }
    }
  }
  const allReads = new Set(preamble.reads);
  for (const fn of funcs) {
    fn.calls.delete(fn.name);
    for (const r of fn.reads) allReads.add(r);
  }
  return { rel, text: rawText, preamble, funcs, preloadSet, allReads, identCache: new Map() };
}

function calledAlive(callers, deadFuncs) {
  for (const name of callers) if (name === "<preamble>" || !deadFuncs.has(name)) return true;
  return false;
}

export function indexGdSource(sketchDir, texts = new Map()) {
  const srcDir = path.join(sketchDir, "src");
  const tuningPath = path.join(srcDir, "movement", "tuning.gd");
  const offOptions = existsSync(tuningPath)
    ? parseOffDefaultOptions(readFileSync(tuningPath, "utf8"))
    : new Set();
  const files = [];
  if (!existsSync(srcDir)) return { files, offOptions, deadFuncs: new Set(), readIndex: new Map() };
  for (const entry of walkEntries(srcDir)) {
    if (entry.dir || path.extname(entry.rel) !== ".gd") continue;
    const rel = `src/${entry.rel.split(path.sep).join("/")}`;
    if (VALIDATOR_FILES.has(rel) || rel.startsWith("src/dev/")) continue;
    files.push(parseGdFile(rel, texts.get(rel) ?? readFileSync(entry.full, "utf8"), offOptions));
  }
  const callersByName = new Map();
  const addCaller = (callee, caller) => {
    let s = callersByName.get(callee);
    if (!s) {
      s = new Set();
      callersByName.set(callee, s);
    }
    s.add(caller);
  };
  const allNames = new Set();
  for (const file of files) {
    for (const c of file.preamble.calls) addCaller(c, "<preamble>");
    for (const fn of file.funcs) {
      allNames.add(fn.name);
      for (const c of fn.calls) addCaller(c, fn.name);
    }
  }
  const deadFuncs = new Set();
  for (const name of allNames) {
    if (!GODOT_VIRTUALS.has(name) && !callersByName.has(name)) deadFuncs.add(name);
  }
  let changed = true;
  while (changed) {
    changed = false;
    for (const name of allNames) {
      if (deadFuncs.has(name) || GODOT_VIRTUALS.has(name)) continue;
      const callers = callersByName.get(name);
      if (callers && !calledAlive(callers, deadFuncs)) {
        deadFuncs.add(name);
        changed = true;
      }
    }
  }
  const readIndex = new Map();
  for (const file of files) {
    for (const r of file.allReads) {
      let arr = readIndex.get(r);
      if (!arr) {
        arr = [];
        readIndex.set(r, arr);
      }
      arr.push(file);
    }
  }
  return { files, offOptions, deadFuncs, readIndex };
}

function collectJsonKeys(prefix, value, file, map, depth = 0, metaSkip = null) {
  if (depth > 4) return;
  if (Array.isArray(value)) {
    for (const item of value) {
      if (item && typeof item === "object" && !Array.isArray(item)) {
        collectJsonKeys(`${prefix}[]`, item, file, map, depth + 1, metaSkip);
      }
    }
    return;
  }
  if (!value || typeof value !== "object") return;
  for (const [k, v] of Object.entries(value)) {
    if (GEOM_KEYS.has(k) && prefix !== "") continue;
    if (prefix === "" && metaSkip?.has(k)) continue;
    if (MAP_CONTAINER_KEYS.has(prefix.split(".").at(-1)) || MAP_CONTAINER_KEYS.has(prefix))
      continue;
    const full = prefix ? `${prefix}.${k}` : k;
    let entry = map.get(full);
    if (!entry) {
      entry = { path: full, key: k, parent: prefix, count: 0, files: new Set() };
      map.set(full, entry);
    }
    entry.count += 1;
    entry.files.add(file);
    if (
      v &&
      typeof v === "object" &&
      !MAP_CONTAINER_KEYS.has(k) &&
      (Array.isArray(v) ? typeof v[0] === "object" : Object.keys(v).length <= 20)
    ) {
      collectJsonKeys(full, v, file, map, depth + 1, metaSkip);
    }
  }
}

export function collectTables(sketchDir) {
  const parkDir = path.join(sketchDir, "src", "world", "park");
  const parkFiles = existsSync(parkDir)
    ? readdirSync(parkDir)
        .filter((n) => /^park_.*\.json$/.test(n) && n !== "park_test.json")
        .sort()
        .map((n) => ({
          rel: `src/world/park/${n}`,
          data: JSON.parse(readFileSync(path.join(parkDir, n), "utf8")),
        }))
    : [];
  const parkKeys = new Map();
  for (const pf of parkFiles) collectJsonKeys("", pf.data, pf.rel, parkKeys, 0, TOP_PARK_META_SKIP);

  const auxGroups = [];
  for (const spec of AUX_SPECS) {
    const abs = path.join(sketchDir, spec.rel);
    if (!existsSync(abs)) continue;
    const keys = new Map();
    collectJsonKeys("", JSON.parse(readFileSync(abs, "utf8")), spec.rel, keys);
    auxGroups.push({ label: spec.rel, aliases: spec.aliases, keys });
  }
  const propsDir = path.join(sketchDir, "src", "world", "park", "props");
  if (existsSync(propsDir)) {
    const keys = new Map();
    for (const n of readdirSync(propsDir)
      .filter((f) => f.endsWith(".json"))
      .sort()) {
      collectJsonKeys(
        "",
        JSON.parse(readFileSync(path.join(propsDir, n), "utf8")),
        `src/world/park/props/${n}`,
        keys,
      );
    }
    if (keys.size > 0)
      auxGroups.push({
        label: "src/world/park/props/park_*.json",
        aliases: ["park_props", "FILE_DIR"],
        keys,
      });
  }
  const pocketsDir = path.join(sketchDir, "src", "world", "pockets");
  if (existsSync(pocketsDir)) {
    const keys = new Map();
    for (const e of walkEntries(pocketsDir)) {
      if (!e.dir && e.rel.endsWith(".json")) {
        collectJsonKeys(
          "",
          JSON.parse(readFileSync(e.full, "utf8")),
          `src/world/pockets/${e.rel}`,
          keys,
        );
      }
    }
    if (keys.size > 0)
      auxGroups.push({
        label: "src/world/pockets/*/*.json",
        aliases: ["interior", "pocket_library", "pocket_draw", "Library"],
        keys,
      });
  }

  const coreTables = [];
  for (const [rel, tableNames] of Object.entries(CORE_ROW_TABLES)) {
    const abs = path.join(sketchDir, rel);
    if (!existsSync(abs)) continue;
    const text = readFileSync(abs, "utf8");
    const wanted = new Set(tableNames);
    for (const m of text.matchAll(/^const\s+([A-Z][A-Z0-9_]*)\s*(?::[^=\n]*)?=\s*([[{])/gm)) {
      if (!wanted.has(m[1])) continue;
      const block = extractBalanced(text, m.index + m[0].length - 1);
      if (!block) continue;
      const keyCounts = new Map();
      const nestedKeys = [];
      for (const km of block.matchAll(/["']([a-z][a-z0-9_]{2,})["']\s*:\s*([[{]?)/g)) {
        keyCounts.set(km[1], (keyCounts.get(km[1]) ?? 0) + 1);
        if (km[2] === "{") {
          const sub = extractBalanced(block, km.index + km[0].length - 1);
          if (sub && sub.length < 400) {
            for (const sk of sub.matchAll(/["']([a-z][a-z0-9_]{2,})["']\s*:/g)) {
              nestedKeys.push({ parent: km[1], key: sk[1] });
            }
          }
        }
      }
      coreTables.push({ rel, name: m[1], isArray: m[2] === "[", keyCounts, nestedKeys });
    }
  }
  return { parkFiles, parkKeys, auxGroups, coreTables };
}

function hasAlias(file, aliases) {
  return aliases.some((name) => file.allReads.has(name) || hasIdent(file, name));
}

function parentLineHasKey(lines, pKey, k) {
  for (const ln of lines) {
    if (
      ln.includes(pKey) &&
      (ln.includes(`["${k}"]`) ||
        ln.includes(`['${k}']`) ||
        ln.includes(`.get("${k}"`) ||
        ln.includes(`.has("${k}"`) ||
        ln.includes(`.${k}`))
    ) {
      return true;
    }
  }
  return false;
}

function classifyReaders({
  key,
  parentKey,
  aliases,
  index,
  excludeRel,
  requireAlias = true,
  requireParent = false,
}) {
  const live = [];
  const dead = [];
  const gated = [];
  const dot = parentKey ? `${parentKey}.${key}` : "";
  const cands = new Set(index.readIndex.get(key) ?? []);
  if (dot) for (const f of index.readIndex.get(dot) ?? []) cands.add(f);
  for (const file of cands) {
    if (excludeRel && file.rel === excludeRel) continue;
    const fileOk =
      !aliases.length || hasAlias(file, aliases) || (excludeRel && file.preloadSet.has(excludeRel));
    if (requireAlias && !fileOk) continue;
    if (
      !requireParent &&
      fileOk &&
      (file.preamble.reads.has(key) || (dot && file.preamble.reads.has(dot)))
    ) {
      live.push({ file: file.rel, fn: "<preamble>", line: 1 });
    }
    for (const fn of file.funcs) {
      const hasDot = Boolean(dot && fn.reads.has(dot));
      if (!hasDot && !fn.reads.has(key)) continue;
      if (requireParent && parentKey && !hasDot && !parentLineHasKey(fn.lines, parentKey, key))
        continue;
      const ref = { file: file.rel, fn: fn.name, line: fn.line };
      if (index.deadFuncs.has(fn.name)) dead.push(ref);
      else if (fn.optionGate) gated.push({ ...ref, option: fn.optionGate });
      else live.push(ref);
    }
  }
  return { live, dead, gated };
}

function formatKeyIssue(id, pathLabel, entry, res, overrideDetail = "") {
  const base = {
    id,
    path: pathLabel,
    key: entry.path,
    count: entry.count,
    files: entry.files.size,
  };
  if (overrideDetail) return { ...base, kind: "dead-func", detail: overrideDetail };
  if (res.gated.length > 0) {
    return {
      ...base,
      kind: "option-gated",
      detail: `only read behind off-by-default option "${res.gated[0].option}" (${res.gated[0].file}:${res.gated[0].line} ${res.gated[0].fn})`,
    };
  }
  if (res.dead.length > 0) {
    return {
      ...base,
      kind: "dead-func",
      detail: `only read in uncalled function ${res.dead[0].file}:${res.dead[0].line} ${res.dead[0].fn}()`,
    };
  }
  return { ...base, kind: "unread-key", detail: "no runtime reader in src/" };
}

function checkParkAndAuxKeys(parkKeys, auxGroups, index, skipIds) {
  const findings = [];
  for (const entry of [...parkKeys.values()].sort((a, b) => a.path.localeCompare(b.path))) {
    const id = `park:${entry.path}`;
    if (
      skipIds.has(id) ||
      NOTES_KEYS.has(entry.key) ||
      (entry.path.startsWith("landmark.") && entry.path.endsWith(".fragment")) ||
      entry.path === "district_rows[].id"
    ) {
      continue;
    }
    const rootTable = entry.path.split(/[.[]/)[0];
    const aliases = PARK_TABLE_ALIASES[rootTable] ?? [rootTable];
    const parent = entry.parent ? entry.parent.split(".").at(-1).replace(/\[\]$/, "") : "";
    if (entry.parent === "") {
      const res = classifyReaders({ key: entry.key, parentKey: "", aliases, index });
      const realLive = res.live.filter(
        (r) =>
          !(r.file === "src/world/park/park_map.gd" && r.fn === "_fill" && aliases.length > 1) &&
          r.fn !== "keep_clear",
      );
      if (realLive.length === 0 && aliases.length > 1) {
        for (const a of aliases.slice(1)) {
          const ar = classifyReaders({ key: a, parentKey: "", aliases: [a], index });
          realLive.push(
            ...ar.live.filter(
              (r) =>
                !(r.file === "src/world/park/park_map.gd" && r.fn === "_fill") &&
                r.fn !== "keep_clear",
            ),
          );
          res.gated.push(...ar.gated);
          res.dead.push(...ar.dead);
        }
      }
      if (realLive.length === 0 && (res.gated.length > 0 || res.live.length === 0)) {
        findings.push(
          formatKeyIssue(id, "sketches/core-loop/src/world/park/park_*.json", entry, res),
        );
      }
      continue;
    }
    const isWeatherPassthrough =
      rootTable === "weather_rows" && WEATHER_PASSTHROUGH_KEYS.has(entry.key);
    const res = classifyReaders({
      key: entry.key,
      parentKey: parent,
      aliases: isWeatherPassthrough ? [...aliases, "weather"] : aliases,
      index,
      requireParent:
        parent === "break" ||
        parent === "reinforce" ||
        parent === "effect" ||
        parent === "route_change",
    });
    if (
      entry.key === "route_change" &&
      !res.live.some((r) => r.file !== "src/world/event_director.gd")
    ) {
      findings.push(
        formatKeyIssue(
          id,
          "sketches/core-loop/src/world/park/park_*.json",
          entry,
          res,
          "only used in event_director.gd scheduling checks; route_open() has no callers in src/",
        ),
      );
      continue;
    }
    if (isWeatherPassthrough) {
      const extReads = classifyReaders({
        key: entry.key,
        parentKey: "weather",
        aliases: ["weather", "weather_rows"],
        index,
        excludeRel: "src/world/events/weather.gd",
        requireParent: true,
      });
      const currentReads = classifyReaders({
        key: "current",
        parentKey: "weather",
        aliases: ["weather"],
        index,
        requireParent: true,
      });
      if (extReads.live.length === 0 && currentReads.live.length === 0) {
        findings.push(
          formatKeyIssue(
            id,
            "sketches/core-loop/src/world/park/park_*.json",
            entry,
            res,
            `copied into weather.current by weather.gd; nothing in src/ reads weather.current or weather ${entry.key}`,
          ),
        );
      }
      continue;
    }
    if (res.live.length === 0) {
      findings.push(
        formatKeyIssue(id, "sketches/core-loop/src/world/park/park_*.json", entry, res),
      );
    }
  }
  const AUX_META_SKIP = new Set([
    "schema",
    "ball_radius_m",
    "glbs",
    "limit_m",
    "measured",
    "split_h_m",
  ]);
  for (const grp of auxGroups) {
    for (const entry of [...grp.keys.values()].sort((a, b) => a.path.localeCompare(b.path))) {
      if (NOTES_KEYS.has(entry.key) || AUX_META_SKIP.has(entry.key)) continue;
      if (AUX_META_SKIP.has(entry.path.split(".")[0])) continue;
      if (grp.label.includes("props/") && (entry.key === "pin" || entry.path === "spots[].near"))
        continue;
      const res = classifyReaders({ key: entry.key, parentKey: "", aliases: grp.aliases, index });
      if (res.live.length === 0) {
        findings.push(
          formatKeyIssue(
            `aux:${grp.label}:${entry.path}`,
            `sketches/core-loop/${grp.label}`,
            entry,
            res,
          ),
        );
      }
    }
  }
  return findings;
}

function checkInteractive(parkFiles, index) {
  const findings = [];
  const scReads = classifyReaders({
    key: "shortcut",
    parentKey: "",
    aliases: ["destructible_rows", "destructibles"],
    index,
  });
  let scCount = 0;
  const scParks = new Set();
  for (const pf of parkFiles) {
    const mapId = String(pf.data.map ?? path.basename(pf.rel, ".json"));
    const p = `sketches/core-loop/${pf.rel}`;
    for (const row of pf.data.contraption_rows ?? []) {
      const hasCache = Boolean(
        row.cache && typeof row.cache === "object" && Array.isArray(row.cache.at),
      );
      if (row.kind === "valve" && row.vent == null && !hasCache) {
        findings.push({
          id: `interactive:valve:${mapId}:${row.id}`,
          kind: "no-payoff",
          path: p,
          key: `contraption_rows[valve:${row.id}]`,
          count: 1,
          files: 1,
          detail: "valve has vent: null and no cache; sinks its door and pays nothing",
        });
      } else if (row.kind === "cracked_wall" && !hasCache) {
        findings.push({
          id: `interactive:cracked_wall:${mapId}:${row.id}`,
          kind: "no-payoff",
          path: p,
          key: `contraption_rows[cracked_wall:${row.id}]`,
          count: 1,
          files: 1,
          detail: "cracked_wall has no cache; crumbles and only grants a codex note",
        });
      } else if (row.kind === "glaze" && !row.sheen) {
        findings.push({
          id: `interactive:glaze:${mapId}:${row.id}`,
          kind: "invisible",
          path: p,
          key: `contraption_rows[glaze:${row.id}]`,
          count: 1,
          files: 1,
          detail: "glaze row has no sheen; pushes the ball and draws nothing",
        });
      } else if (
        row.kind === "launcher" &&
        !(Array.isArray(row.target) && row.target.length >= 2)
      ) {
        findings.push({
          id: `interactive:launcher:${mapId}:${row.id}`,
          kind: "no-payoff",
          path: p,
          key: `contraption_rows[launcher:${row.id}]`,
          count: 1,
          files: 1,
          detail: "launcher has no target coordinate",
        });
      } else if (
        row.kind === "cable" &&
        !(
          Array.isArray(row.from) &&
          Array.isArray(row.to) &&
          (row.from[0] !== row.to[0] || row.from[1] !== row.to[1])
        )
      ) {
        findings.push({
          id: `interactive:cable:${mapId}:${row.id}`,
          kind: "no-payoff",
          path: p,
          key: `contraption_rows[cable:${row.id}]`,
          count: 1,
          files: 1,
          detail: "cable missing distinct from/to endpoints",
        });
      } else if (row.kind === "lift" && !(Number(row.rise) > 0)) {
        findings.push({
          id: `interactive:lift:${mapId}:${row.id}`,
          kind: "no-payoff",
          path: p,
          key: `contraption_rows[lift:${row.id}]`,
          count: 1,
          files: 1,
          detail: "lift has no positive rise",
        });
      }
    }
    for (const row of pf.data.event_rows ?? []) {
      if (row.kind === "sluice_surge") continue;
      const eff = row.effect && typeof row.effect === "object" ? row.effect : {};
      if (!Object.keys(eff).some((k) => LIVE_EVENT_EFFECT_KEYS.has(k))) {
        findings.push({
          id: `interactive:event:${mapId}:${row.id}`,
          kind: "no-payoff",
          path: p,
          key: `event_rows[${row.id}]`,
          count: 1,
          files: 1,
          detail: "event effect has no live gameplay key",
        });
      }
    }
    for (const row of pf.data.destructible_rows ?? []) {
      if (row.shortcut) {
        scCount += 1;
        scParks.add(mapId);
      }
    }
  }
  if (scCount > 0 && scReads.live.length === 0) {
    findings.push({
      id: "park:destructible_rows[].shortcut",
      kind: "unread-key",
      path: "sketches/core-loop/src/world/park/park_*.json",
      key: "destructible_rows[].shortcut",
      count: scCount,
      files: scParks.size,
      detail: "marked as shortcut but nothing in destructibles.gd or src/ opens a shortcut route",
    });
  }
  return findings;
}

function checkCore(coreTables, index) {
  const findings = [];
  for (const table of coreTables) {
    const fileObj = index.files.find((f) => f.rel === table.rel);
    const selfReads = new Set(fileObj ? fileObj.preamble.reads : []);
    if (fileObj) {
      for (const fn of fileObj.funcs)
        if (!index.deadFuncs.has(fn.name)) for (const r of fn.reads) selfReads.add(r);
    }
    if (table.rel === "src/core/worlds.gd" && table.name === "ENDING") {
      for (const n of table.nestedKeys) {
        if (n.parent !== "free_roll" || NOTES_KEYS.has(n.key)) continue;
        const res = classifyReaders({
          key: n.key,
          parentKey: "free_roll",
          aliases: ["free_roll", "ENDING"],
          index,
          excludeRel: table.rel,
          requireParent: true,
        });
        if (res.live.length === 0 && !selfReads.has(`free_roll.${n.key}`)) {
          findings.push({
            id: `core:${table.rel}:ENDING.free_roll.${n.key}`,
            kind: res.dead.length > 0 ? "dead-func" : "unread-key",
            path: `sketches/core-loop/${table.rel}`,
            key: `ENDING.free_roll.${n.key}`,
            count: 1,
            files: 1,
            detail: `no runtime reader references free_roll.${n.key}`,
          });
        }
      }
      continue;
    }
    const minCount = table.isArray ? 1 : 2;
    const isScopedTable = table.rel === "src/core/lore_rows.gd";
    const wholeTableDead =
      (table.name === "WORLD_TWO_BEATS" || table.name === "WORLD_THREE_BEATS") &&
      classifyReaders({
        key: table.name,
        parentKey: "",
        aliases: [],
        index,
        excludeRel: table.rel,
        requireAlias: false,
      }).live.length === 0;
    for (const [key, count] of table.keyCounts) {
      if (count < minCount || NOTES_KEYS.has(key) || CORE_SKIP_KEYS.has(key)) continue;
      if (wholeTableDead) {
        findings.push({
          id: `core:${table.rel}:${table.name}.${key}`,
          kind: "unread-key",
          path: `sketches/core-loop/${table.rel}`,
          key: `${table.name}.${key}`,
          count,
          files: 1,
          detail: `table ${table.name} has no runtime callers outside ${path.basename(table.rel)}`,
        });
        continue;
      }
      const res = classifyReaders({
        key,
        parentKey: "",
        aliases: isScopedTable ? [table.name, "lore_rows", "LoreRows"] : [],
        index,
        excludeRel: table.rel,
        requireAlias: isScopedTable,
      });
      if (res.live.length === 0 && !selfReads.has(key)) {
        findings.push({
          id: `core:${table.rel}:${table.name}.${key}`,
          kind: res.dead.length > 0 ? "dead-func" : "unread-key",
          path: `sketches/core-loop/${table.rel}`,
          key: `${table.name}.${key}`,
          count,
          files: 1,
          detail:
            res.dead.length > 0
              ? `only read in uncalled function ${res.dead[0].fn}()`
              : "no runtime reader in src/",
        });
      }
    }
  }
  const unique = new Map();
  for (const f of findings) unique.set(f.id, f);
  return [...unique.values()];
}

export function checkPromises(sketchDir, texts) {
  const index = indexGdSource(sketchDir, texts);
  const tables = collectTables(sketchDir);
  const asked = new Set(
    [
      ...Object.values(PARK_TABLE_ALIASES).flat(),
      ...[...tables.parkKeys.keys()].map((key) => key.split(/[.[]/)[0]),
      ...tables.auxGroups.flatMap((group) => group.aliases),
    ].filter((name) => /^\w+$/.test(name)),
  );
  for (const file of index.files) file.asked = asked;
  const interactive = checkInteractive(tables.parkFiles, index);
  const findings = [
    ...interactive,
    ...checkParkAndAuxKeys(
      tables.parkKeys,
      tables.auxGroups,
      index,
      new Set(interactive.map((f) => f.id)),
    ),
    ...checkCore(tables.coreTables, index),
  ].sort((a, b) => a.id.localeCompare(b.id));
  return {
    findings,
    stats: {
      parkFiles: tables.parkFiles.length,
      parkKeys: tables.parkKeys.size,
      auxGroups: tables.auxGroups.length,
      coreTables: tables.coreTables.length,
      runtimeFiles: index.files.length,
      deadFuncs: index.deadFuncs.size,
      offOptions: [...index.offOptions].sort(),
    },
  };
}

export function formatPromiseFinding(item) {
  return `PROMISE ${item.id} [${item.kind}] ${item.path}${item.key ? ` (${item.key})` : ""}: ${item.detail}`;
}

export function applyPromiseBaseline(findings, baselineEntries = []) {
  const byId = new Set(baselineEntries.map((e) => e.id));
  const seen = new Set();
  const active = [];
  for (const item of findings) {
    seen.add(item.id);
    if (!byId.has(item.id)) active.push(item);
  }
  const stale = baselineEntries
    .filter((e) => !seen.has(e.id))
    .map((e) => ({
      id: e.id,
      kind: "stale-baseline",
      path: e.path ?? "scripts/promise-check.baseline.json",
      key: e.key ?? e.id,
      detail:
        "promise is no longer dead or row was removed; remove from promise-check.baseline.json",
    }));
  return { active, stale, findings: [...active, ...stale] };
}

export function runPromiseCheck({
  sketchDir = path.join(REPO_ROOT, "sketches", "core-loop"),
  baselinePath = BASELINE_FILE,
  texts,
} = {}) {
  const result = checkPromises(sketchDir, texts);
  const baselineEntries =
    baselinePath && existsSync(baselinePath)
      ? (JSON.parse(readFileSync(baselinePath, "utf8")).entries ?? [])
      : [];
  return {
    ...result,
    rawFindings: result.findings,
    baselineCount: baselineEntries.length,
    ...applyPromiseBaseline(result.findings, baselineEntries),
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
  if (args.values["write-baseline"]) {
    const raw = checkPromises(sketchDir);
    writeJsonAtomic(baselinePath, {
      entries: raw.findings.map((f) => ({
        id: f.id,
        kind: f.kind,
        path: f.path,
        key: f.key,
        reason: f.detail,
      })),
    });
    console.log(
      `promise-check: wrote ${raw.findings.length} baseline entries (${Date.now() - started}ms)`,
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
    `promise-check ${res.findings.length === 0 ? "pass" : "fail"}: ${res.active.length} new, ${res.stale.length} stale, ${res.baselineCount} baselined (${res.stats.parkFiles} parks, ${res.stats.parkKeys} keys, ${res.stats.auxGroups} aux groups, ${res.stats.coreTables} core tables, ${res.stats.runtimeFiles} src files, ${Date.now() - started}ms)`,
  );
  process.exit(res.findings.length === 0 ? 0 : 1);
}

if (isMain(import.meta.url)) main();
