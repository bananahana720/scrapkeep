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
const AUX_META_SKIP = new Set([
  "schema",
  "ball_radius_m",
  "glbs",
  "limit_m",
  "measured",
  "split_h_m",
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
const GD_STRING_LINE_RE = /"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'/g;
const HASH_COMMENT_RE = /#[^\n]*/g;
const ANCHORED_BRACKET_RE =
  /(?:\[[ \t]*["']([a-zA-Z_]\w*)["'][ \t]*\]|\.(?:get|has|erase|has_key|get_or_add)\([ \t]*["']([a-zA-Z_]\w*)["'])/g;
const MAY_READ_BRACKET = /[[(][ \t]*["'][a-zA-Z_]/;
const REFLECT_CALL_RE =
  /(?:Callable\([^,\n]+,[ \t]*|call(?:_deferred)?\([ \t]*|connect\([^,\n]+,[ \t]*)["']([a-zA-Z_]\w*)["']/g;
const CONNECT_HANDLER_RE = /\.connect\([ \t]*(?:self[ \t]*\.[ \t]*)?([A-Za-z_]\w*)\b/g;
const QUOTE_RE = /["']([a-zA-Z_]\w*)["']/g;
const IDENT_RE = /\b[a-zA-Z_]\w*\b/g;
const FUNC_RE = /^(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(/;
const TOP_LEVEL_CLOSE_RE = /^(?:const|var|static\s+var|signal|enum|class\s)/;
const PRELOAD_RE = /preload\([ \t]*["']res:\/\/([^"'\n]+)["'][ \t]*\)/;
const EMPTY_SET = new Set();

function extractLineRange(text, startLine, endLine, out) {
  let lineNo = 1;
  let pos = 0;
  const len = text.length;
  while (lineNo < startLine && pos < len) {
    const nl = text.indexOf("\n", pos);
    if (nl < 0) return;
    pos = nl + 1;
    lineNo += 1;
  }
  while (lineNo < endLine && pos <= len) {
    const nl = text.indexOf("\n", pos);
    const lineEnd = nl < 0 ? len : nl;
    const code = stripComment(text.slice(pos, lineEnd));
    if (firstNonSpace(code) >= 0) out.push(code);
    if (nl < 0) break;
    pos = nl + 1;
    lineNo += 1;
  }
}

class GdScope {
  constructor(rawText, name, rel, line, endLine, lineSpans) {
    if (name !== null) {
      this.name = name;
      this.rel = rel;
    }
    this.line = line;
    this.reads = EMPTY_SET;
    this.optionGate = null;
    this.rawText = rawText;
    this.endLine = endLine;
    this.lineSpans = lineSpans;
    this.cachedLines = null;
  }

  get lines() {
    if (this.cachedLines === null) {
      const out = [];
      if (this.lineSpans !== null) {
        for (let s = 0; s < this.lineSpans.length; s += 2) {
          extractLineRange(this.rawText, this.lineSpans[s], this.lineSpans[s + 1], out);
        }
      } else {
        extractLineRange(this.rawText, this.line, this.endLine, out);
      }
      this.cachedLines = out;
    }
    return this.cachedLines;
  }
}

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
  mooring_rows: ["mooring_rows", "mooring_swing", "mooring_yard", "mooring_view", "MooringYard"],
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
  return line.replace(GD_STRING_RE, " ");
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

function fileHasIdentLine(file, name) {
  const text = file.text;
  const len = text.length;
  for (let at = text.indexOf(name); at >= 0;) {
    const start = text.lastIndexOf("\n", at) + 1;
    const end = text.indexOf("\n", at);
    const code = stripComment(text.slice(start, end < 0 ? len : end));
    if (code.includes(name) && lineHasIdent(code, name)) return true;
    at = end < 0 ? -1 : text.indexOf(name, end + 1);
  }
  return false;
}

// quirk: one search per script for all the names the tables ask for costs far less than one per name.
function namesIn(file, names) {
  if (!names.size) return names;
  const word = file.askedRe ?? new RegExp(`\\b(?:${[...names].join("|")})\\b`, "g");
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
      (mayHold(file, name) && fileHasIdentLine(file, name));
    file.identCache.set(name, found);
  }
  return found;
}

const isAlpha = (code) => (code >= 97 && code <= 122) || (code >= 65 && code <= 90) || code === 95;
const isWord = (code) => isAlpha(code) || (code >= 48 && code <= 57);
const isSpace = (code) =>
  code === 32 || code === 9 || ((code < 32 || code > 127) && /\s/.test(String.fromCharCode(code)));
const isLineSpace = (code) => code === 32 || code === 9 || code === 13;

function firstNonSpace(line) {
  for (let i = 0; i < line.length; i += 1) {
    if (!isSpace(line.charCodeAt(i))) return i;
  }
  return -1;
}

function stripChunkComments(chunk) {
  let out = "";
  let prev = 0;
  const len = chunk.length;
  for (let h = chunk.indexOf("#"); h >= 0;) {
    const start = chunk.lastIndexOf("\n", h) + 1;
    const end = chunk.indexOf("\n", h);
    const lineEnd = end < 0 ? len : end;
    out += chunk.slice(prev, start) + stripComment(chunk.slice(start, lineEnd));
    prev = lineEnd;
    h = end < 0 ? -1 : chunk.indexOf("#", end + 1);
  }
  return prev === 0 ? chunk : out + chunk.slice(prev);
}

function hashForward(str) {
  let h = 2166136261;
  for (let i = 0; i < str.length; i += 1) {
    h = Math.imul(h ^ str.charCodeAt(i), 16777619);
  }
  return h;
}

function hashBackward(str) {
  let h = 2166136261;
  for (let i = str.length - 1; i >= 0; i -= 1) {
    h = Math.imul(h ^ str.charCodeAt(i), 16777619);
  }
  return h;
}

function nextPow2(n) {
  let size = 32;
  while (size < n) size <<= 1;
  return size;
}

function eqSlice(text, start, len, target) {
  if (target.length !== len) return false;
  for (let i = 0; i < len; i += 1) {
    if (text.charCodeAt(start + i) !== target.charCodeAt(i)) return false;
  }
  return true;
}

function buildSliceTable(names, hashFn, skipSet = null) {
  const size = nextPow2(names.length * 3);
  const mask = size - 1;
  const ids = new Int32Array(size).fill(-1);
  const hashes = new Int32Array(size);
  for (let id = 0; id < names.length; id += 1) {
    const name = names[id];
    if (skipSet?.has(name)) continue;
    const h = hashFn(name);
    let slot = h & mask;
    while (ids[slot] !== -1) slot = (slot + 1) & mask;
    ids[slot] = id;
    hashes[slot] = h;
  }
  return { names, ids, hashes, mask };
}

function lookupSlice(table, text, start, len, h) {
  const { names, ids, hashes, mask } = table;
  let slot = h & mask;
  while (true) {
    const id = ids[slot];
    if (id === -1) return -1;
    if (hashes[slot] === h && eqSlice(text, start, len, names[id])) return id;
    slot = (slot + 1) & mask;
  }
}

function buildWantedFilter(wantedKeys) {
  if (!wantedKeys) return null;
  const rhsSet = new Set();
  const rhsToId = new Map();
  const rhsNames = [];
  const dotMap = new Map();
  for (const key of wantedKeys) {
    if (!key) continue;
    const dot = key.indexOf(".");
    const rhs = dot >= 0 ? key.slice(dot + 1) : key;
    if (!rhs) continue;
    if (!rhsToId.has(rhs)) {
      rhsToId.set(rhs, rhsNames.length);
      rhsNames.push(rhs);
      rhsSet.add(rhs);
    }
    if (dot >= 0) {
      const lhs = key.slice(0, dot);
      let parents = dotMap.get(rhs);
      if (!parents) {
        parents = new Map();
        dotMap.set(rhs, parents);
      }
      parents.set(lhs, key);
    }
  }
  const rhsIsWanted = new Uint8Array(rhsNames.length);
  const rhsDotParents = new Array(rhsNames.length);
  for (let i = 0; i < rhsNames.length; i += 1) {
    const name = rhsNames[i];
    if (wantedKeys.has(name)) rhsIsWanted[i] = 1;
    rhsDotParents[i] = dotMap.get(name) ?? null;
  }
  const rhsTable = buildSliceTable(rhsNames, hashForward);
  return { keys: wantedKeys, rhsSet, dotMap, rhsTable, rhsNames, rhsIsWanted, rhsDotParents };
}

function addRead(scope, key) {
  if (scope.reads === EMPTY_SET) scope.reads = new Set();
  scope.reads.add(key);
}

function recordRead(scope, rhs, lhs, filter) {
  if (!filter) {
    addRead(scope, rhs);
    if (lhs) addRead(scope, `${lhs}.${rhs}`);
    return;
  }
  if (filter.keys.has(rhs)) addRead(scope, rhs);
  if (lhs) {
    const full = filter.dotMap.get(rhs)?.get(lhs);
    if (full) addRead(scope, full);
  }
}

function recordCallEdgeById(calleeId, scopeId, graph) {
  if (scopeId < 0) {
    graph.pinnedAlive[calleeId] = 1;
    return;
  }
  if (calleeId === scopeId || graph.pinnedAlive[calleeId]) return;
  let callees = graph.calleesOf[scopeId];
  if (!callees) {
    graph.calleesOf[scopeId] = [calleeId];
    graph.inDegree[calleeId] += 1;
    return;
  }
  if (Array.isArray(callees)) {
    if (callees.includes(calleeId)) return;
    if (callees.length < 16) {
      callees.push(calleeId);
    } else {
      callees = new Set(callees);
      callees.add(calleeId);
      graph.calleesOf[scopeId] = callees;
    }
    graph.inDegree[calleeId] += 1;
  } else if (!callees.has(calleeId)) {
    callees.add(calleeId);
    graph.inDegree[calleeId] += 1;
  }
}

function recordCallEdge(calleeName, scopeId, graph) {
  const calleeId = graph.nameToId.get(calleeName);
  if (calleeId !== undefined) recordCallEdgeById(calleeId, scopeId, graph);
}

function lhsBefore(masked, dot, minPos) {
  let lEnd = dot;
  while (lEnd > minPos && isLineSpace(masked.charCodeAt(lEnd - 1))) lEnd -= 1;
  let lStart = lEnd;
  while (lStart > minPos && isWord(masked.charCodeAt(lStart - 1))) lStart -= 1;
  while (lStart < lEnd && !isAlpha(masked.charCodeAt(lStart))) lStart += 1;
  if (lStart < lEnd && (lStart === 0 || !isAlpha(masked.charCodeAt(lStart - 1)))) {
    return masked.slice(lStart, lEnd);
  }
  return "";
}

function lhsWordBefore(code, at) {
  let lEnd = at;
  while (lEnd > 0 && isLineSpace(code.charCodeAt(lEnd - 1))) lEnd -= 1;
  let lStart = lEnd;
  while (lStart > 0 && isWord(code.charCodeAt(lStart - 1))) lStart -= 1;
  if (lStart < lEnd && isAlpha(code.charCodeAt(lStart))) return code.slice(lStart, lEnd);
  return "";
}

function recordFilteredDotRead(scope, id, lhs, filter) {
  if (filter.rhsIsWanted[id]) addRead(scope, filter.rhsNames[id]);
  if (lhs) {
    const full = filter.rhsDotParents[id].get(lhs);
    if (full) addRead(scope, full);
  }
}

// quirk: matches the exact non-overlapping 3-part, 2-part, and leading-dot semantics of the original dot-read scan.
function scanFileDotReads(masked, scopeEnds, scopeObjs, filter) {
  const len = masked.length;
  const rhsTable = filter ? filter.rhsTable : null;
  let pos = 0;
  let si = 0;
  let curEnd = scopeEnds[0];
  let scope = scopeObjs[0];
  while (pos < len) {
    const dot = masked.indexOf(".", pos);
    if (dot < 0) break;
    while (dot >= curEnd) {
      si += 1;
      curEnd = scopeEnds[si];
      scope = scopeObjs[si];
    }
    let r1Start = dot + 1;
    while (r1Start < len && isLineSpace(masked.charCodeAt(r1Start))) r1Start += 1;
    if (r1Start >= len) break;
    const c1 = masked.charCodeAt(r1Start);
    if (!isAlpha(c1)) {
      pos = dot + 1;
      continue;
    }
    let r1End = r1Start + 1;
    let h1 = Math.imul(2166136261 ^ c1, 16777619);
    while (r1End < len) {
      const c = masked.charCodeAt(r1End);
      if (!isWord(c)) break;
      h1 = Math.imul(h1 ^ c, 16777619);
      r1End += 1;
    }
    let after1 = r1End;
    while (after1 < len && isLineSpace(masked.charCodeAt(after1))) after1 += 1;
    const r1IsCall = after1 < len && masked.charCodeAt(after1) === 40;
    if (r1Start === dot + 1 && after1 < len && masked.charCodeAt(after1) === 46) {
      let r2Start = after1 + 1;
      while (r2Start < len && isLineSpace(masked.charCodeAt(r2Start))) r2Start += 1;
      if (r2Start < len) {
        const c2 = masked.charCodeAt(r2Start);
        if (isAlpha(c2)) {
          let r2End = r2Start + 1;
          let h2 = Math.imul(2166136261 ^ c2, 16777619);
          while (r2End < len) {
            const c = masked.charCodeAt(r2End);
            if (!isWord(c)) break;
            h2 = Math.imul(h2 ^ c, 16777619);
            r2End += 1;
          }
          let after2 = r2End;
          while (after2 < len && isLineSpace(masked.charCodeAt(after2))) after2 += 1;
          if (after2 >= len || masked.charCodeAt(after2) !== 40) {
            if (rhsTable) {
              const id = lookupSlice(rhsTable, masked, r2Start, r2End - r2Start, h2);
              if (id >= 0) {
                const lhs = filter.rhsDotParents[id] !== null ? masked.slice(r1Start, r1End) : "";
                recordFilteredDotRead(scope, id, lhs, filter);
              }
            } else {
              recordRead(scope, masked.slice(r2Start, r2End), masked.slice(r1Start, r1End), null);
            }
            pos = r2End;
            continue;
          }
        }
      }
    }
    if (r1Start === dot + 1) {
      if (!r1IsCall) {
        if (rhsTable) {
          const id = lookupSlice(rhsTable, masked, r1Start, r1End - r1Start, h1);
          if (id >= 0) {
            const lhs = filter.rhsDotParents[id] !== null ? lhsBefore(masked, dot, pos) : "";
            recordFilteredDotRead(scope, id, lhs, filter);
          }
        } else {
          recordRead(scope, masked.slice(r1Start, r1End), lhsBefore(masked, dot, pos), null);
        }
      }
      pos = r1End;
    } else {
      const lhs = lhsBefore(masked, dot, pos);
      if (lhs) {
        if (!r1IsCall) {
          if (rhsTable) {
            const id = lookupSlice(rhsTable, masked, r1Start, r1End - r1Start, h1);
            if (id >= 0) {
              recordFilteredDotRead(
                scope,
                id,
                filter.rhsDotParents[id] !== null ? lhs : "",
                filter,
              );
            }
          } else {
            recordRead(scope, masked.slice(r1Start, r1End), lhs, null);
          }
        }
        pos = r1End;
      } else {
        pos = dot + 1;
      }
    }
  }
}

function makeLineTracker(text, scopeLines) {
  let cursor = 0;
  let lineNo = 1;
  let si = 0;
  const lastScope = scopeLines.length - 1;
  return (offset) => {
    while (cursor < offset) {
      const nl = text.indexOf("\n", cursor);
      if (nl < 0 || nl >= offset) {
        cursor = offset;
        break;
      }
      lineNo += 1;
      cursor = nl + 1;
    }
    while (si < lastScope && lineNo >= scopeLines[si + 1]) si += 1;
    return si;
  };
}

function collectFileScopes(masked, nameToId, idToName) {
  const len = masked.length;
  const names = [];
  const ends = [];
  const ids = [];
  const lines = [];
  let pos = 0;
  let lineNo = 1;
  let inFunc = false;
  let curStart = 0;
  let curName = null;
  let curId = -1;
  let curLine = 1;
  while (pos < len) {
    const c0 = masked.charCodeAt(pos);
    if (c0 === 102 || c0 === 115 || (inFunc && (c0 === 99 || c0 === 118 || c0 === 101))) {
      const nl = masked.indexOf("\n", pos);
      const lineEnd = nl < 0 ? len : nl;
      const raw = masked.slice(pos, lineEnd);
      if (c0 === 102 || c0 === 115) {
        const m = FUNC_RE.exec(raw);
        if (m) {
          if (pos > curStart || curName !== null) {
            names.push(curName);
            ends.push(pos);
            ids.push(curId);
            lines.push(curLine);
          }
          curName = m[1];
          curStart = pos;
          curLine = lineNo;
          inFunc = true;
          if (GODOT_VIRTUALS.has(curName)) {
            curId = -1;
          } else {
            let id = nameToId.get(curName);
            if (id === undefined) {
              id = idToName.length;
              nameToId.set(curName, id);
              idToName.push(curName);
            }
            curId = id;
          }
          if (nl < 0) break;
          pos = nl + 1;
          lineNo += 1;
          continue;
        }
      }
      if (inFunc && TOP_LEVEL_CLOSE_RE.test(raw)) {
        names.push(curName);
        ends.push(pos);
        ids.push(curId);
        lines.push(curLine);
        curName = null;
        curStart = pos;
        curLine = lineNo;
        curId = -1;
        inFunc = false;
      }
      if (nl < 0) break;
      pos = nl + 1;
      lineNo += 1;
    } else {
      const nl = masked.indexOf("\n", pos);
      if (nl < 0) break;
      pos = nl + 1;
      lineNo += 1;
    }
  }
  if (len > curStart || curName !== null || names.length === 0) {
    names.push(curName);
    ends.push(len);
    ids.push(curId);
    lines.push(curLine);
  }
  return { names, ends, ids, lines };
}

function parseGdFile(rel, rawText, code, masked, hasQuote, scopes, offOptionChecks, filter, graph) {
  const { names, ends, ids, lines } = scopes;
  const scopeCount = names.length;
  const preambleLineSpans = [];
  const preamble = new GdScope(rawText, null, rel, 1, 0, preambleLineSpans);
  const funcs = [];
  const scopeObjs = new Array(scopeCount);
  for (let i = 0; i < scopeCount; i += 1) {
    const startLine = lines[i];
    const endLine = i + 1 < scopeCount ? lines[i + 1] : Number.MAX_SAFE_INTEGER;
    if (names[i] === null) {
      preambleLineSpans.push(startLine, endLine);
      scopeObjs[i] = preamble;
    } else {
      const fn = new GdScope(rawText, names[i], rel, startLine, endLine, null);
      funcs.push(fn);
      scopeObjs[i] = fn;
    }
  }
  const preloadSet = new Set();
  const firstParen = masked.indexOf("(");
  if (firstParen >= 0) {
    const fnTable = graph.fnTable;
    let si = 0;
    let curEnd = ends[0];
    let scopeId = ids[0];
    for (let at = firstParen; at >= 0; at = masked.indexOf("(", at + 1)) {
      while (at >= curEnd) {
        si += 1;
        curEnd = ends[si];
        scopeId = ids[si];
      }
      let end = at;
      while (end > 0 && isLineSpace(masked.charCodeAt(end - 1))) end -= 1;
      let start = end;
      let h = 2166136261;
      while (start > 0) {
        const c = masked.charCodeAt(start - 1);
        if (!isWord(c)) break;
        h = Math.imul(h ^ c, 16777619);
        start -= 1;
      }
      if (start < end) {
        const ch = masked.charCodeAt(start);
        if (ch < 48 || ch > 57) {
          const calleeId = lookupSlice(fnTable, masked, start, end - start, h);
          if (calleeId >= 0) recordCallEdgeById(calleeId, scopeId, graph);
        }
      }
    }
    if (masked.includes(".connect(")) {
      let si2 = 0;
      let curEnd2 = ends[0];
      CONNECT_HANDLER_RE.lastIndex = 0;
      let h;
      while ((h = CONNECT_HANDLER_RE.exec(masked)) !== null) {
        while (h.index >= curEnd2) {
          si2 += 1;
          curEnd2 = ends[si2];
        }
        recordCallEdge(h[1], ids[si2], graph);
      }
    }
    if (
      hasQuote &&
      (code.includes("connect(") ||
        code.includes("call(") ||
        code.includes("call_deferred(") ||
        code.includes("Callable("))
    ) {
      const scopeAt = makeLineTracker(code, lines);
      REFLECT_CALL_RE.lastIndex = 0;
      let r;
      while ((r = REFLECT_CALL_RE.exec(code)) !== null) {
        recordCallEdge(r[1], ids[scopeAt(r.index)], graph);
      }
    }
    if (hasQuote && code.includes("preload(")) {
      const scopeAt = makeLineTracker(code, lines);
      for (let at = code.indexOf("preload("); at >= 0;) {
        const siPre = scopeAt(at);
        const nl = code.indexOf("\n", at);
        if (names[siPre] === null) {
          const lineStart = code.lastIndexOf("\n", at) + 1;
          const pm = PRELOAD_RE.exec(code.slice(lineStart, nl < 0 ? code.length : nl));
          if (pm) preloadSet.add(pm[1]);
        }
        at = nl < 0 ? -1 : code.indexOf("preload(", nl + 1);
      }
    }
    if (hasQuote && offOptionChecks.length > 0 && code.includes("option(")) {
      const scopeAt = makeLineTracker(code, lines);
      for (let at = code.indexOf("option("); at >= 0;) {
        const siOpt = scopeAt(at);
        const nl = code.indexOf("\n", at);
        const target = scopeObjs[siOpt];
        if (names[siOpt] !== null && !target.optionGate) {
          const lineStart = code.lastIndexOf("\n", at) + 1;
          const line = code.slice(lineStart, nl < 0 ? code.length : nl);
          for (const check of offOptionChecks) {
            if (line.includes(check.a) || line.includes(check.b) || line.includes(check.c)) {
              target.optionGate = check.opt;
              break;
            }
          }
        }
        at = nl < 0 ? -1 : code.indexOf("option(", nl + 1);
      }
    }
  }
  scanFileDotReads(masked, ends, scopeObjs, filter);
  if (
    hasQuote &&
    (code.includes("[") ||
      (firstParen >= 0 &&
        (code.includes(".get(") || code.includes(".has(") || code.includes(".erase(")))) &&
    MAY_READ_BRACKET.test(code)
  ) {
    const scopeAt = makeLineTracker(code, lines);
    ANCHORED_BRACKET_RE.lastIndex = 0;
    let b;
    while ((b = ANCHORED_BRACKET_RE.exec(code)) !== null) {
      const k = b[1] ?? b[2];
      if (!k) continue;
      if (filter && !filter.rhsSet.has(k)) continue;
      if (b[0].startsWith(".get_or_add(") || b[0].startsWith(".has_key(")) {
        const lineStart = code.lastIndexOf("\n", b.index) + 1;
        const nl = code.indexOf("\n", b.index);
        const ln = code.slice(lineStart, nl < 0 ? code.length : nl);
        if (
          !ln.includes("[") &&
          !ln.includes(".get(") &&
          !ln.includes(".has(") &&
          !ln.includes(".erase(")
        ) {
          continue;
        }
      }
      const lhs = !filter || filter.dotMap.has(k) ? lhsWordBefore(code, b.index) : "";
      recordRead(scopeObjs[scopeAt(b.index)], k, lhs, filter);
    }
  }
  const allReads = preamble.reads.size > 0 ? new Set(preamble.reads) : new Set();
  for (const fn of funcs) {
    if (fn.reads.size > 0) for (const r of fn.reads) allReads.add(r);
  }
  return { rel, text: rawText, preamble, funcs, preloadSet, allReads, identCache: new Map() };
}

function finalizeDeadFuncs(graph) {
  const { idToName, pinnedAlive, inDegree, calleesOf } = graph;
  const count = idToName.length;
  // quirk: Kahn's in-degree decrement preserves mutually recursive cycles just like the greatest fixed point.
  const queue = [];
  for (let id = 0; id < count; id += 1) {
    if (!pinnedAlive[id] && inDegree[id] === 0) queue.push(id);
  }
  for (let q = 0; q < queue.length; q += 1) {
    const callees = calleesOf[queue[q]];
    if (!callees) continue;
    for (const v of callees) {
      inDegree[v] -= 1;
      if (inDegree[v] === 0 && !pinnedAlive[v]) queue.push(v);
    }
  }
  const deadFuncs = new Set();
  for (const id of queue) deadFuncs.add(idToName[id]);
  return deadFuncs;
}

export function indexGdSource(sketchDir, texts = new Map(), wantedKeys = null) {
  const srcDir = path.join(sketchDir, "src");
  const tuningRel = "src/movement/tuning.gd";
  const tuningPath = path.join(srcDir, "movement", "tuning.gd");
  const tuningText =
    texts.get(tuningRel) ?? (existsSync(tuningPath) ? readFileSync(tuningPath, "utf8") : null);
  const offOptions = tuningText !== null ? parseOffDefaultOptions(tuningText) : new Set();
  const files = [];
  if (!existsSync(srcDir)) return { files, offOptions, deadFuncs: new Set(), readIndex: new Map() };
  const rawFiles = [];
  const nameToId = new Map();
  const idToName = [];
  for (const entry of walkEntries(srcDir)) {
    if (entry.dir || path.extname(entry.rel) !== ".gd") continue;
    const rel = `src/${entry.rel.split(path.sep).join("/")}`;
    if (VALIDATOR_FILES.has(rel) || rel.startsWith("src/dev/")) continue;
    const text = texts.get(rel) ?? readFileSync(entry.full, "utf8");
    const hasHash = text.includes("#");
    const hasRawQuote = text.includes('"') || text.includes("'");
    let code;
    if (!hasHash) code = text;
    else if (!hasRawQuote) code = text.replace(HASH_COMMENT_RE, "");
    else code = stripChunkComments(text);
    const hasQuote = hasRawQuote && (code === text || code.includes('"') || code.includes("'"));
    const masked = hasQuote ? code.replace(GD_STRING_LINE_RE, " ") : code;
    const scopes = collectFileScopes(masked, nameToId, idToName);
    rawFiles.push({ rel, text, code, masked, hasQuote, scopes });
  }
  const fnCount = idToName.length;
  const graph = {
    nameToId,
    idToName,
    fnTable: buildSliceTable(idToName, hashBackward, GD_KEYWORDS),
    pinnedAlive: new Uint8Array(fnCount),
    inDegree: new Int32Array(fnCount),
    calleesOf: new Array(fnCount),
  };
  const offOptionChecks = [...offOptions].map((opt) => ({
    opt,
    a: `option("${opt}") != "on"`,
    b: `option('${opt}') != 'on'`,
    c: `option("${opt}") == "off"`,
  }));
  const filter = buildWantedFilter(wantedKeys);
  for (let i = 0; i < rawFiles.length; i += 1) {
    const { rel, text, code, masked, hasQuote, scopes } = rawFiles[i];
    rawFiles[i] = null;
    files.push(
      parseGdFile(rel, text, code, masked, hasQuote, scopes, offOptionChecks, filter, graph),
    );
  }
  const deadFuncs = finalizeDeadFuncs(graph);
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
  for (const name of aliases) if (file.allReads.has(name)) return true;
  for (const name of aliases) if (hasIdent(file, name)) return true;
  return false;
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

function hasAliasFast(file, aliases) {
  for (const name of aliases) if (file.allReads.has(name)) return true;
  if (file.held !== undefined) {
    for (const name of aliases) if (file.held.has(name) && hasIdent(file, name)) return true;
  }
  return false;
}

function fileHasLiveReader(file, key, dot, parentKey, requireParent, index) {
  if (!requireParent && (file.preamble.reads.has(key) || (dot && file.preamble.reads.has(dot)))) {
    return { file: file.rel, fn: "<preamble>", line: 1 };
  }
  for (const fn of file.funcs) {
    const hasDot = Boolean(dot && fn.reads.has(dot));
    if (!hasDot && !fn.reads.has(key)) continue;
    if (requireParent && parentKey && !hasDot && !parentLineHasKey(fn.lines, parentKey, key))
      continue;
    if (!index.deadFuncs.has(fn.name) && !fn.optionGate) {
      return { file: file.rel, fn: fn.name, line: fn.line };
    }
  }
  return null;
}

function classifyReaders({
  key,
  parentKey,
  aliases,
  index,
  excludeRel,
  requireAlias = true,
  requireParent = false,
  stopOnLive = false,
}) {
  const live = [];
  const dead = [];
  const gated = [];
  const dot = parentKey ? `${parentKey}.${key}` : "";
  const keyFiles = index.readIndex.get(key) ?? [];
  const dotFiles = dot ? (index.readIndex.get(dot) ?? []) : [];
  let cands = keyFiles;
  if (dotFiles.length > 0) {
    cands = new Set(keyFiles);
    for (const f of dotFiles) cands.add(f);
  }
  if (stopOnLive && requireAlias && aliases.length > 0) {
    for (const file of cands) {
      if (excludeRel && file.rel === excludeRel) continue;
      if (!hasAliasFast(file, aliases) && !(excludeRel && file.preloadSet.has(excludeRel)))
        continue;
      const hit = fileHasLiveReader(file, key, dot, parentKey, requireParent, index);
      if (hit) return { live: [hit], dead, gated };
    }
  }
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
      if (stopOnLive) return { live, dead, gated };
    }
    for (const fn of file.funcs) {
      const hasDot = Boolean(dot && fn.reads.has(dot));
      if (!hasDot && !fn.reads.has(key)) continue;
      if (requireParent && parentKey && !hasDot && !parentLineHasKey(fn.lines, parentKey, key))
        continue;
      const ref = { file: file.rel, fn: fn.name, line: fn.line };
      if (index.deadFuncs.has(fn.name)) dead.push(ref);
      else if (fn.optionGate) gated.push({ ...ref, option: fn.optionGate });
      else {
        live.push(ref);
        if (stopOnLive) return { live, dead, gated };
      }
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
      stopOnLive: entry.key !== "route_change" && !isWeatherPassthrough,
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
        stopOnLive: true,
      });
      const currentReads = classifyReaders({
        key: "current",
        parentKey: "weather",
        aliases: ["weather"],
        index,
        requireParent: true,
        stopOnLive: true,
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
  for (const grp of auxGroups) {
    for (const entry of [...grp.keys.values()].sort((a, b) => a.path.localeCompare(b.path))) {
      if (NOTES_KEYS.has(entry.key) || AUX_META_SKIP.has(entry.key)) continue;
      if (AUX_META_SKIP.has(entry.path.split(".")[0])) continue;
      if (grp.label.includes("props/") && (entry.key === "pin" || entry.path === "spots[].near"))
        continue;
      const res = classifyReaders({
        key: entry.key,
        parentKey: "",
        aliases: grp.aliases,
        index,
        stopOnLive: true,
      });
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
    stopOnLive: true,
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
          stopOnLive: true,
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
        stopOnLive: true,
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
        stopOnLive: true,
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

export function collectWantedKeys(tables) {
  const wanted = new Set([
    "current",
    "weather.current",
    "weather.sound",
    "weather.music_layer",
    "shortcut",
    "free_roll",
    "ENDING",
    "weather",
    "weather_rows",
    "destructible_rows",
    "destructibles",
    "lore_rows",
    "LoreRows",
    ...Object.values(PARK_TABLE_ALIASES).flat(),
  ]);
  for (const entry of tables.parkKeys.values()) {
    const rootTable = entry.path.split(/[.[]/)[0];
    wanted.add(rootTable);
    if (
      NOTES_KEYS.has(entry.key) ||
      (entry.path.startsWith("landmark.") && entry.path.endsWith(".fragment")) ||
      entry.path === "district_rows[].id"
    ) {
      continue;
    }
    wanted.add(entry.key);
    if (entry.parent) {
      const parent = entry.parent.split(".").at(-1).replace(/\[\]$/, "");
      if (parent) wanted.add(`${parent}.${entry.key}`);
    }
  }
  for (const grp of tables.auxGroups) {
    for (const alias of grp.aliases) wanted.add(alias);
    for (const entry of grp.keys.values()) {
      if (
        NOTES_KEYS.has(entry.key) ||
        AUX_META_SKIP.has(entry.key) ||
        AUX_META_SKIP.has(entry.path.split(".")[0])
      ) {
        continue;
      }
      wanted.add(entry.key);
    }
  }
  for (const table of tables.coreTables) {
    wanted.add(table.name);
    const minCount = table.isArray ? 1 : 2;
    for (const [key, count] of table.keyCounts) {
      if (count < minCount || NOTES_KEYS.has(key) || CORE_SKIP_KEYS.has(key)) continue;
      wanted.add(key);
    }
    for (const n of table.nestedKeys) {
      if (NOTES_KEYS.has(n.key)) continue;
      wanted.add(n.key);
      if (n.parent) wanted.add(`${n.parent}.${n.key}`);
    }
  }
  return wanted;
}

export function checkPromises(sketchDir, texts, { useWantedKeys = true } = {}) {
  const tables = collectTables(sketchDir);
  const index = indexGdSource(sketchDir, texts, useWantedKeys ? collectWantedKeys(tables) : null);
  const asked = new Set(
    [
      ...Object.values(PARK_TABLE_ALIASES).flat(),
      ...[...tables.parkKeys.keys()].map((key) => key.split(/[.[]/)[0]),
      ...tables.auxGroups.flatMap((group) => group.aliases),
    ].filter((name) => /^\w+$/.test(name)),
  );
  const askedRe = asked.size ? new RegExp(`\\b(?:${[...asked].join("|")})\\b`, "g") : null;
  for (const file of index.files) {
    file.asked = asked;
    file.askedRe = askedRe;
  }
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
