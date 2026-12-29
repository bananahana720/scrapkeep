import { existsSync, readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import { readGround } from "./lib/linings.mjs";
import { isMatchInCommentOrString } from "./symbol-integrity-check.mjs";

const GID = "get_instance_id()";
const ID_OP = "(?:%|\\*|/|\\+|-(?!>)|<=|>=|<|>|(?<!&)&(?!&)|(?<!\\|)\\|(?!\\|)|\\^)";
const NUMERIC_CALLS = new Set([
  "float",
  "int",
  "posmod",
  "fposmod",
  "hash",
  "seed",
  "abs",
  "absf",
  "absi",
  "sign",
  "signf",
  "signi",
  "sin",
  "cos",
  "roundi",
  "floori",
  "ceili",
  "min",
  "max",
  "mini",
  "maxi",
  "minf",
  "maxf",
  "pow",
  "sqrt",
  "clampf",
  "clampi",
  "wrapf",
  "wrapi",
  "randi_range",
  "randf_range",
  "lerpf",
  "remap",
]);
const KEY_CALLS = new Set(["has", "get", "erase", "find"]);
export const IDENTITY_EXEMPT = [
  'res://src/combat/drill_crew.gd|bore_fact = {"breached": true, "kind": "drill_crew", "id": "drill_%d" % get_instance_id(),',
];
const IDENTITY_EXEMPT_SET = new Set(IDENTITY_EXEMPT);

const ID_ASSIGN = /^\s*(?:var\s+)?([A-Za-z_]\w*)\s*(?::\s*\w+)?\s*:?=\s*(.*)$/d;
const ID_RECEIVER = /[A-Za-z_]\w*(?:\.\w+)*\.\s*$/;
const ID_RIGHT_OP = new RegExp(`^\\s*${ID_OP}`);
const ID_LEFT_OP = new RegExp(`${ID_OP}\\s*$`);
const ID_EQ_LEFT = /(?:==|!=)\s*$/;
const ID_EQ_RIGHT = /^\s*(?:==|!=)/;
const ID_FORMAT_LEFT = /["']\s*%\s*$/;
const ID_FORMAT_ANY = /["']\s*%/;
const ID_CONCAT_LEFT = /["']\s*\+\s*$/;
const ID_CONCAT_RIGHT = /^\s*\+\s*["']/;
const ID_KEY_LHS = /^\s*(?:var\s+)?\w*key\s*(?::\s*\w+)?\s*:?=/;
const ID_SEED_LHS = /^\s*(?:[\w.]+\.)?seed\s*=(?!=)/;
const ID_FUNC_START_GLOBAL = /^\t*(?:static\s+)?func\s/gm;
const ID_ENDS_IDENT = /[\w)\]]\s*$/;
const ID_WORD_CH = /^\w$/;

const RAND_PREFILTER_RE =
  /(?<![A-Za-z0-9_.])(?:randf|randi|randf_range|randi_range|randfn|shuffle|pick_random|seed|randomize)\s*\(|\.(?:shuffle|pick_random)\s*\(/;
const RAND_BARE_RE =
  /(?<![A-Za-z0-9_.])(?:randf|randi|randf_range|randi_range|randfn|shuffle|pick_random)\s*\(/;
const RAND_ARRAY_RE = /\.(?:shuffle|pick_random)\s*\(/;
const RAND_RESEED_RE = /(?<![A-Za-z0-9_.])(?:seed|randomize)\s*\(/;
const SESSION_SEED_SITES = new Set(["src/game.gd", "src/core/run_state.gd"]);

const WORLD_COST_HOMES = new Set([
  "src/core/worlds.gd",
  "src/core/alpha_defs.gd",
  "src/core/park_defs.gd",
  "src/core/slice_defs.gd",
  "src/core/stage_defs.gd",
]);
const WORLD_COST_PATTERNS = [
  [
    "world_cmp",
    /(?<![.\w])(?:_?world(?:_id|_index|_n)?[ \t]*(?:(?:==|!=|<=|>)[ \t]*[1-9]|(?:>=|<)[ \t]*[2-9])(?![.\w])|(?:[1-9][ \t]*(?:==|!=|<|>=)|[2-9][ \t]*(?:<=|>))[ \t]*_?world(?:_id|_index|_n)?\b)/g,
  ],
  ["world_list", /in[ \t]*\[[ \t]*1[ \t]*,[ \t]*2[ \t]*,[ \t]*3[ \t]*\]/g],
  ["world_match", /\bmatch[ \t]+\w*world\w*[ \t]*:/g],
  ["world_map", /\b[1-9][ \t]*:[ \t]*["'](spillway|reach|dig|highdraft)["']/g],
  [
    "boss_cmp",
    /(==|!=)[ \t]*["'](mind|brindle|waking)["']|["'](mind|brindle|waking)["'][ \t]*(==|!=)/g,
  ],
  [
    "map_id",
    /["'](park_dam|park_flume|park_pit|park_sinkhole|park_islands|park_crown|spillway|gorge)["']/g,
  ],
  [
    "legacy_map_cmp",
    /(==|!=)[ \t]*["'](reach|dig|dig_deep|highdraft|highdraft_crown)["']|["'](reach|dig|dig_deep|highdraft|highdraft_crown)["'][ \t]*(==|!=|in\b)|\[[ \t]*["'](reach|dig|dig_deep|highdraft|highdraft_crown)["'][ \t]*,/g,
  ],
];

const RIDGE_BAR_M = 12.0;
const NARROW_M = 4.0;
const ELLIPSES = new Set(["butte", "spire", "bowl", "crater", "sinkhole"]);

function codeOfLine(line) {
  const hashIdx = line.indexOf("#");
  if (hashIdx < 0) return line;
  if (!line.includes('"') && !line.includes("'")) return line.slice(0, hashIdx);
  let quote = "";
  let i = 0;
  while (i < line.length) {
    const c = line[i];
    if (quote) {
      if (c === "\\") {
        i += 2;
        continue;
      }
      if (c === quote) quote = "";
    } else if (c === '"' || c === "'") {
      quote = c;
    } else if (c === "#") {
      return line.slice(0, i);
    }
    i++;
  }
  return line;
}

function codeWithoutStrings(line) {
  if (!line.includes('"') && !line.includes("'")) {
    const hashIdx = line.indexOf("#");
    return hashIdx >= 0 ? line.slice(0, hashIdx) : line;
  }
  let out = "";
  let quote = "";
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (quote) {
      if (c === "\\" && i + 1 < line.length) {
        out += "  ";
        i++;
        continue;
      }
      if (c === quote) quote = "";
      out += " ";
    } else if (c === '"' || c === "'") {
      quote = c;
      out += " ";
    } else if (c === "#") {
      break;
    } else {
      out += c;
    }
  }
  return out;
}

function stripCommentsPreserveNewlines(text) {
  const out = [];
  let i = 0;
  const n = text.length;
  while (i < n) {
    const ch = text[i];
    if (ch === "#") {
      const end = text.indexOf("\n", i);
      const to = end < 0 ? n : end;
      out.push(" ".repeat(to - i));
      i = to;
      continue;
    }
    if (ch === '"' || ch === "'") {
      const start = i;
      const isRaw = i > 0 && text[i - 1] === "r" && (i === 1 || !/[A-Za-z0-9_]/.test(text[i - 2]));
      const triple = text[i + 1] === ch && text[i + 2] === ch;
      const quote = triple ? ch + ch + ch : ch;
      i += quote.length;
      while (i < n) {
        if (!isRaw && text[i] === "\\" && i + 1 < n) {
          i += 2;
          continue;
        }
        if (triple ? text.startsWith(quote, i) : text[i] === ch) {
          i += quote.length;
          break;
        }
        if (!triple && text[i] === "\n") break;
        i++;
      }
      out.push(text.slice(start, i));
      continue;
    }
    const nextHash = text.indexOf("#", i);
    const nextDq = text.indexOf('"', i);
    const nextSq = text.indexOf("'", i);
    let stop = n;
    if (nextHash >= 0 && nextHash < stop) stop = nextHash;
    if (nextDq >= 0 && nextDq < stop) stop = nextDq;
    if (nextSq >= 0 && nextSq < stop) stop = nextSq;
    out.push(text.slice(i, stop));
    i = stop;
  }
  return out.join("");
}

function lineNumberAt(text, idx) {
  let line = 1;
  for (let i = text.indexOf("\n"); i >= 0 && i < idx; i = text.indexOf("\n", i + 1)) line++;
  return line;
}

export function lintRegexBackslashB(file, text) {
  if (!text.includes("\\b")) return [];
  if (!text.includes("compile(") && !text.includes("create_from_string(")) return [];
  const stripped = stripCommentsPreserveNewlines(text);
  const findings = [];
  const callRe = /\b(?:compile|create_from_string)\s*\(/g;
  for (const m of stripped.matchAll(callRe)) {
    if (isMatchInCommentOrString(stripped, m.index)) continue;
    let i = m.index + m[0].length;
    let depth = 1;
    let flaggedCall = false;
    while (i < stripped.length && depth > 0) {
      const ch = stripped[i];
      if (ch === "(") {
        depth++;
        i++;
        continue;
      }
      if (ch === ")") {
        depth--;
        i++;
        continue;
      }
      if (ch === '"' || ch === "'") {
        const isRaw =
          i > 0 && stripped[i - 1] === "r" && (i === 1 || !/[A-Za-z0-9_]/.test(stripped[i - 2]));
        const triple = stripped[i + 1] === ch && stripped[i + 2] === ch;
        const quote = triple ? ch + ch + ch : ch;
        const strStart = i;
        i += quote.length;
        while (i < stripped.length) {
          if (triple ? stripped.startsWith(quote, i) : stripped[i] === ch) {
            i += quote.length;
            break;
          }
          if (!isRaw && stripped[i] === "\\" && i + 1 < stripped.length) {
            if (stripped[i + 1] === "b" && !flaggedCall) {
              flaggedCall = true;
              findings.push({
                rule: "L65",
                path: file,
                line: lineNumberAt(stripped, strStart),
                message:
                  'unescaped \\b in RegEx pattern string parses as ASCII backspace in GDScript; write \\\\b or r"..."',
                unconditional: true,
              });
            }
            i += 2;
            continue;
          }
          if (!triple && stripped[i] === "\n") break;
          i++;
        }
        continue;
      }
      i++;
    }
  }
  return findings;
}

function innermostUnclosed(left, openCh, closeCh) {
  let depth = 0;
  for (let i = left.length - 1; i >= 0; i--) {
    const c = left[i];
    if (c === closeCh) depth++;
    else if (c === openCh) {
      if (depth === 0) return i;
      depth--;
    }
  }
  return -1;
}

function callNameAt(left, paren) {
  let j = paren;
  while (j > 0 && ID_WORD_CH.test(left[j - 1])) j--;
  return left.slice(j, paren);
}

function classifyIdentityUse(code, start, end, keyLhs) {
  let left = code.slice(0, start);
  const recv = ID_RECEIVER.exec(left);
  if (recv) left = left.slice(0, recv.index);
  const right = code.slice(end);
  if (ID_EQ_LEFT.test(left) || ID_EQ_RIGHT.test(right)) return "key";
  const open = innermostUnclosed(left, "[", "]");
  const paren = innermostUnclosed(left, "(", ")");
  const subscript = open >= 0 && ID_ENDS_IDENT.test(left.slice(0, open));
  const inFormatList = open >= 0 && !subscript && ID_FORMAT_LEFT.test(left.slice(0, open));
  const call = paren > open ? callNameAt(left, paren) : "";
  if (
    ID_FORMAT_LEFT.test(left) ||
    inFormatList ||
    call === "str" ||
    ID_CONCAT_LEFT.test(left) ||
    ID_CONCAT_RIGHT.test(right)
  ) {
    return keyLhs || subscript ? "key" : "hit";
  }
  if (ID_RIGHT_OP.test(right) || ID_LEFT_OP.test(left)) return "hit";
  if (NUMERIC_CALLS.has(call)) return "hit";
  if (KEY_CALLS.has(call) || subscript) return "key";
  return "value";
}

function nameRegex(name, cache) {
  let re = cache.get(name);
  if (!re) {
    re = new RegExp(`(?<![\\w.])${name}(?!\\w)`, "g");
    cache.set(name, re);
  }
  return re;
}

function identityOccurrences(code, tainted, cache) {
  const found = [];
  const keyLhs = ID_KEY_LHS.test(code);
  const lhs = ID_ASSIGN.exec(code);
  const lhsStart = lhs ? lhs.indices[1][0] : -1;
  let at = 0;
  while (true) {
    const idx = code.indexOf(GID, at);
    if (idx < 0) break;
    at = idx + GID.length;
    found.push({ start: idx, cls: classifyIdentityUse(code, idx, at, keyLhs) });
  }
  for (const name of tainted) {
    const re = nameRegex(name, cache);
    re.lastIndex = 0;
    let m;
    while ((m = re.exec(code)) !== null) {
      if (m.index !== lhsStart) {
        found.push({
          start: m.index,
          cls: classifyIdentityUse(code, m.index, m.index + m[0].length, keyLhs),
        });
      }
    }
  }
  return found;
}

function taintsLhs(code, tainted, cache) {
  const m = ID_ASSIGN.exec(code);
  if (!m) return false;
  const rhsStart = m.indices[2][0];
  if (ID_FORMAT_ANY.test(code.slice(rhsStart))) return false;
  for (const occ of identityOccurrences(code, tainted, cache)) {
    if (occ.start >= rhsStart && occ.cls !== "key") return true;
  }
  return false;
}

function scanIdentityBlock(codes, from, to) {
  const tainted = new Set();
  const cache = new Map();
  let changed = true;
  let rounds = 0;
  while (changed && rounds < 10) {
    changed = false;
    rounds++;
    for (let i = from; i < to; i++) {
      const code = codes[i];
      const m = ID_ASSIGN.exec(code);
      if (!m || tainted.has(m[1])) continue;
      if (taintsLhs(code, tainted, cache)) {
        tainted.add(m[1]);
        changed = true;
      }
    }
  }
  const hits = [];
  for (let i = from; i < to; i++) {
    const code = codes[i];
    const occs = identityOccurrences(code, tainted, cache);
    const seedHit = ID_SEED_LHS.test(code) && occs.length > 0;
    if (seedHit || occs.some((occ) => occ.cls === "hit")) {
      hits.push({ line: i + 1 });
    }
  }
  return hits;
}

export function scanIdentityValue(text) {
  let first = text.indexOf(GID);
  if (first < 0) return [];
  const hits = [];
  ID_FUNC_START_GLOBAL.lastIndex = 0;
  const starts = [0];
  let m;
  while ((m = ID_FUNC_START_GLOBAL.exec(text)) !== null) {
    if (m.index > 0) starts.push(m.index);
  }
  starts.push(text.length);
  let pos = first;
  let segIdx = 0;
  let lineOffset = 0;
  let lastOffset = 0;
  const lineAtOffset = (off) => {
    let p = text.indexOf("\n", lastOffset);
    while (p >= 0 && p < off) {
      lineOffset++;
      lastOffset = p + 1;
      p = text.indexOf("\n", lastOffset);
    }
    return lineOffset;
  };
  while (pos >= 0) {
    while (segIdx + 1 < starts.length && starts[segIdx + 1] <= pos) segIdx++;
    const segStart = starts[segIdx];
    const segEnd = starts[segIdx + 1];
    const baseLine = lineAtOffset(segStart);
    const codes = text.slice(segStart, segEnd).split("\n").map(codeOfLine);
    for (const hit of scanIdentityBlock(codes, 0, codes.length)) {
      hits.push({ line: baseLine + hit.line });
    }
    pos = text.indexOf(GID, segEnd);
  }
  return hits;
}

export function lintIdentityValue(
  srcFiles,
  { checkExemptions = true, exempt = IDENTITY_EXEMPT_SET, relative = "sketches/core-loop" } = {},
) {
  const findings = [];
  const matched = new Set();
  for (const file of srcFiles) {
    if (!file.text.includes(GID)) continue;
    const raws = file.text.split("\n");
    const resPath = `res://${file.rel}`;
    for (const hit of scanIdentityValue(file.text)) {
      const lineText = (raws[hit.line - 1] ?? "").trim();
      const key = `${resPath}|${lineText}`;
      if (exempt.has(key)) {
        matched.add(key);
      } else {
        findings.push({
          rule: "L65",
          path: file.path,
          line: hit.line,
          message:
            "object identity (get_instance_id()) flows into ordering, arithmetic, seed, or non-key formatting (non-deterministic across runs)",
          unconditional: true,
        });
      }
    }
  }
  if (checkExemptions) {
    for (const entry of exempt) {
      if (!matched.has(entry)) {
        const resPath = entry.split("|")[0];
        const relPath = resPath.startsWith("res://") ? resPath.slice("res://".length) : resPath;
        findings.push({
          rule: "L65",
          path: `${relative}/${relPath}`,
          line: 1,
          message: `stale IDENTITY_EXEMPT entry no longer matches: ${entry}`,
          unconditional: true,
        });
      }
    }
  }
  return findings;
}

export function lintPresentationRandom(
  srcFiles,
  { checkSessionSeedCount = true, relative = "sketches/core-loop" } = {},
) {
  const findings = [];
  let sessionSeeds = 0;
  for (const file of srcFiles) {
    const text = file.text;
    if (
      !text.includes("rand") &&
      !text.includes("shuffle") &&
      !text.includes("seed") &&
      !text.includes("randomize")
    ) {
      continue;
    }
    if (!RAND_PREFILTER_RE.test(text)) continue;
    const lines = text.split("\n");
    for (let i = 0; i < lines.length; i++) {
      const raw = lines[i];
      const code = codeWithoutStrings(raw);
      if (
        RAND_RESEED_RE.test(code) &&
        !(file.rel === "src/build/build.gd" && raw.endsWith("# lint: route seed"))
      ) {
        findings.push({
          rule: "L65",
          path: file.path,
          line: i + 1,
          message: "global seed()/randomize() call outside annotated route seed site",
          unconditional: true,
        });
      }
      if (RAND_BARE_RE.test(code) || RAND_ARRAY_RE.test(code)) {
        if (SESSION_SEED_SITES.has(file.rel) && raw.endsWith("# lint: session seed")) {
          sessionSeeds++;
        } else {
          findings.push({
            rule: "L65",
            path: file.path,
            line: i + 1,
            message:
              "bare global RNG draw or unseeded array shuffle/pick_random; use a private RandomNumberGenerator stream",
            unconditional: true,
          });
        }
      }
    }
  }
  if (checkSessionSeedCount && sessionSeeds !== 2) {
    findings.push({
      rule: "L65",
      path: `${relative}/src/game.gd`,
      line: 1,
      message: `expected exactly 2 '# lint: session seed' draws in src/game.gd and src/core/run_state.gd, found ${sessionSeeds}`,
      unconditional: true,
    });
  }
  return findings;
}

function parseGdConstLiteral(text, constName) {
  const re = new RegExp(`^const\\s+${constName}\\s*:?=\\s*`, "m");
  const m = re.exec(text);
  if (!m) return null;
  let i = m.index + m[0].length;
  while (i < text.length && /\s/.test(text[i])) i++;
  const open = text[i];
  const close = open === "{" ? "}" : open === "[" ? "]" : null;
  if (!close) return null;
  let depth = 0;
  let inStr = false;
  let end = -1;
  for (let j = i; j < text.length; j++) {
    const ch = text[j];
    if (inStr) {
      if (ch === "\\") {
        j++;
        continue;
      }
      if (ch === '"') inStr = false;
      continue;
    }
    if (ch === "#") {
      const nl = text.indexOf("\n", j);
      j = nl < 0 ? text.length : nl;
      continue;
    }
    if (ch === '"') {
      inStr = true;
      continue;
    }
    if (ch === open) depth++;
    else if (ch === close) {
      depth--;
      if (depth === 0) {
        end = j + 1;
        break;
      }
    }
  }
  if (end < 0) return null;
  const raw = stripCommentsPreserveNewlines(text.slice(i, end)).replace(/,(\s*[}\]])/g, "$1");
  return JSON.parse(raw);
}

function stripDoubleQuotedComments(text) {
  return text
    .split("\n")
    .map((line) => {
      let quoted = false;
      for (let i = 0; i < line.length; i++) {
        if (line[i] === '"') quoted = !quoted;
        else if (line[i] === "#" && !quoted) return line.slice(0, i);
      }
      return line;
    })
    .join("\n");
}

export function lintColourMeanings(srcFiles, { relative = "sketches/core-loop" } = {}) {
  const byRes = new Map(srcFiles.map((f) => [`res://${f.rel}`, f]));
  const paletteFile = byRes.get("res://src/core/palette.gd");
  const meaningsFile = byRes.get("res://src/core/colour_meanings.gd");
  if (!paletteFile || !meaningsFile) return [];

  const palette = new Map();
  for (const m of paletteFile.text.matchAll(
    /^const\s+([A-Z][A-Z0-9_]*)\s*:?=\s*Color\("([0-9a-fA-F]{6})"\)/gm,
  )) {
    palette.set(m[1], m[2].toLowerCase());
  }

  const meanings = parseGdConstLiteral(meaningsFile.text, "MEANINGS") ?? {};
  const rewardRungs = parseGdConstLiteral(meaningsFile.text, "REWARD_RUNGS") ?? {};
  const reserved = parseGdConstLiteral(meaningsFile.text, "RESERVED") ?? {};
  const domainsSpec = parseGdConstLiteral(meaningsFile.text, "DOMAINS") ?? {};
  const knownRows = parseGdConstLiteral(meaningsFile.text, "KNOWN") ?? [];

  const findings = [];
  const meaningsPath = meaningsFile.path;

  for (const [meaning, colour] of Object.entries(meanings)) {
    if (!palette.has(colour)) {
      findings.push({
        rule: "L65",
        path: meaningsPath,
        line: 1,
        message: `colour_meanings MEANINGS["${meaning}"] references unknown Palette color "${colour}"`,
        unconditional: true,
      });
    }
  }
  for (const [rung, colour] of Object.entries(rewardRungs)) {
    if (!palette.has(colour)) {
      findings.push({
        rule: "L65",
        path: meaningsPath,
        line: 1,
        message: `colour_meanings REWARD_RUNGS["${rung}"] references unknown Palette color "${colour}"`,
        unconditional: true,
      });
    }
  }
  for (const [colour, row] of Object.entries(reserved)) {
    if (!palette.has(colour)) {
      findings.push({
        rule: "L65",
        path: meaningsPath,
        line: 1,
        message: `colour_meanings RESERVED["${colour}"] is not a Palette color`,
        unconditional: true,
      });
    }
    if (!(row.meaning in meanings) && row.meaning !== "reward") {
      findings.push({
        rule: "L65",
        path: meaningsPath,
        line: 1,
        message: `colour_meanings RESERVED["${colour}"] has unknown meaning "${row.meaning}"`,
        unconditional: true,
      });
    }
    for (const domain of row.never ?? []) {
      if (!(domain in domainsSpec)) {
        findings.push({
          rule: "L65",
          path: meaningsPath,
          line: 1,
          message: `colour_meanings RESERVED["${colour}"] references unknown domain "${domain}"`,
          unconditional: true,
        });
      }
    }
  }
  const validKinds = new Set(["overload", "ruled"]);
  for (const row of knownRows) {
    if (!validKinds.has(row.kind) || !String(row.why ?? "") || !palette.has(row.colour)) {
      findings.push({
        rule: "L65",
        path: meaningsPath,
        line: 1,
        message: `colour_meanings KNOWN row (${row.path} ${row.colour}) needs valid kind, non-empty why, and Palette colour`,
        unconditional: true,
      });
    }
  }

  const extendsMap = new Map();
  const extendsRe = /^extends\s+"(res:\/\/[^"]+)"/m;
  for (const [resPath, file] of byRes) {
    const m = extendsRe.exec(file.text);
    if (m) extendsMap.set(resPath, m[1]);
  }

  const reaches = (resPath, bases) => {
    if (!bases?.length) return false;
    const baseSet = new Set(bases);
    let cur = extendsMap.get(resPath) ?? "";
    for (let g = 0; cur && g < 16; g++) {
      if (baseSet.has(cur)) return true;
      cur = extendsMap.get(cur) ?? "";
    }
    return false;
  };

  const domains = new Map();
  for (const [domain, spec] of Object.entries(domainsSpec)) {
    const members = new Set();
    const specFiles = new Set(spec.files ?? []);
    const specDirs = spec.dirs ?? [];
    for (const reqFile of specFiles) {
      if (!byRes.has(reqFile)) {
        findings.push({
          rule: "L65",
          path: meaningsPath,
          line: 1,
          message: `colour_meanings DOMAINS["${domain}"] lists missing file "${reqFile}"`,
          unconditional: true,
        });
      }
    }
    for (const resPath of byRes.keys()) {
      if (
        specFiles.has(resPath) ||
        specDirs.some((d) => resPath.startsWith(d)) ||
        reaches(resPath, spec.extends)
      ) {
        members.add(resPath);
      }
    }
    if (members.size === 0) {
      findings.push({
        rule: "L65",
        path: meaningsPath,
        line: 1,
        message: `colour_meanings DOMAINS["${domain}"] matched 0 scripts`,
        unconditional: true,
      });
    }
    domains.set(domain, members);
  }

  const aliasRe =
    /const\s+(\w+)\s*(?::\s*[\w.]+\s*)?:?=\s*preload\s*\(\s*["']res:\/\/src\/core\/palette\.gd["']\s*\)/g;
  const aliasCache = new Map();
  const aliasesOf = (resPath) => {
    if (aliasCache.has(resPath)) return aliasCache.get(resPath);
    const out = [];
    let cur = resPath;
    for (let g = 0; cur && g < 16; g++) {
      const f = byRes.get(cur);
      if (f) {
        for (const m of f.text.matchAll(aliasRe)) out.push(m[1]);
      }
      cur = extendsMap.get(cur) ?? "";
    }
    aliasCache.set(resPath, out);
    return out;
  };

  const codeCache = new Map();
  const regexCache = new Map();
  const cachedRe = (key, pattern) => {
    let re = regexCache.get(key);
    if (!re) {
      re = new RegExp(pattern);
      regexCache.set(key, re);
    }
    return re;
  };
  const meaningsByColour = new Map();
  for (const [meaning, colour] of Object.entries(meanings)) {
    if (!meaningsByColour.has(colour)) meaningsByColour.set(colour, []);
    meaningsByColour.get(colour).push(meaning);
  }

  const coloursIn = (resPath, colours) => {
    const f = byRes.get(resPath);
    if (!f) return [];
    let codeEntry = codeCache.get(resPath);
    if (!codeEntry) {
      const code = stripDoubleQuotedComments(f.text);
      codeEntry = { code, lower: code.toLowerCase() };
      codeCache.set(resPath, codeEntry);
    }
    const { code, lower } = codeEntry;
    const aliases = aliasesOf(resPath);
    const out = [];
    for (const colour of colours) {
      const hex = palette.get(colour);
      if (!hex) continue;
      let hit = lower.includes(hex) || code.includes(`"${colour}"`);
      if (!hit) {
        for (const meaning of meaningsByColour.get(colour) ?? []) {
          if (code.includes(`.of("${meaning}"`)) {
            hit = true;
            break;
          }
        }
      }
      if (!hit) {
        for (const alias of aliases) {
          if (cachedRe(`c:${alias}.${colour}`, `\\b${alias}\\.${colour}\\b`).test(code)) {
            hit = true;
            break;
          }
          if (colour === "ARC" && cachedRe(`live:${alias}`, `\\b${alias}\\.live\\(`).test(code)) {
            hit = true;
            break;
          }
        }
      }
      if (hit) out.push(colour);
    }
    return out;
  };

  const knownSet = new Set(knownRows.map((row) => `${row.path}:${row.colour}`));
  const reservedColours = Object.keys(reserved);
  const forbiddenDomainFiles = new Set();
  for (const row of Object.values(reserved)) {
    for (const domain of row.never ?? []) {
      for (const resPath of domains.get(domain) ?? []) forbiddenDomainFiles.add(resPath);
    }
  }

  for (const resPath of forbiddenDomainFiles) {
    if (
      resPath === "res://src/core/colour_meanings.gd" ||
      resPath === "res://src/core/palette.gd"
    ) {
      continue;
    }
    const used = coloursIn(resPath, reservedColours);
    const file = byRes.get(resPath);
    for (const colour of used) {
      for (const domain of reserved[colour].never ?? []) {
        if (!domains.get(domain)?.has(resPath)) continue;
        if (!knownSet.has(`${resPath}:${colour}`)) {
          findings.push({
            rule: "L65",
            path: file.path,
            line: 1,
            message: `${resPath} draws ${colour} (reserved for ${reserved[colour].meaning}) in forbidden ${domain} domain without a KNOWN row in colour_meanings.gd`,
            unconditional: true,
          });
        }
      }
    }
  }

  for (const row of knownRows) {
    if (!byRes.has(row.path)) {
      findings.push({
        rule: "L65",
        path: meaningsPath,
        line: 1,
        message: `colour_meanings KNOWN row references missing file ${row.path}; delete the row`,
        unconditional: true,
      });
    } else if (!coloursIn(row.path, [row.colour]).includes(row.colour)) {
      const relPath = row.path.startsWith("res://") ? row.path.slice("res://".length) : row.path;
      findings.push({
        rule: "L65",
        path: `${relative}/${relPath}`,
        line: 1,
        message: `colour_meanings KNOWN row (${row.colour}) fixed: delete its KNOWN row in colour_meanings.gd`,
        unconditional: true,
      });
    }
  }

  return findings;
}

export function buildNarrowMask(parkJson, side = 801, step = 2.0, half = 800.0) {
  const out = new Uint8Array(side * side);
  const rows = parkJson?.park_rows;
  if (!Array.isArray(rows)) return out;
  for (const row of rows) {
    const stamp = String(row.stamp ?? "");
    if (!stamp || stamp === "lay") continue;
    const size = row.size;
    if (!Array.isArray(size) || size.length < 3) continue;
    const length = Math.max(Number(size[0]), 0.001);
    const width = Math.max(Number(size[2]), 0.001);
    if (Math.min(length, width) > NARROW_M) continue;
    const yawRad = (Number(row.yaw_deg ?? 0) * Math.PI) / 180;
    const alongX = Math.sin(yawRad);
    const alongZ = Math.cos(yawRad);
    const acrossX = Math.cos(yawRad);
    const acrossZ = -Math.sin(yawRad);
    const atX = Number(row.at[0]);
    const atZ = Number(row.at[1]);
    const ex = Math.abs(alongX * length * 0.5) + Math.abs(acrossX * width * 0.5);
    const ez = Math.abs(alongZ * length * 0.5) + Math.abs(acrossZ * width * 0.5);
    const jMin = Math.max(0, Math.ceil((atZ - ez + half) / step));
    const jMax = Math.min(side - 1, Math.floor((atZ + ez + half) / step));
    const iMin = Math.max(0, Math.ceil((atX - ex + half) / step));
    const iMax = Math.min(side - 1, Math.floor((atX + ex + half) / step));
    const ellipse = ELLIPSES.has(stamp);
    for (let j = jMin; j <= jMax; j++) {
      const z = -half + step * j;
      const dz = z - atZ;
      for (let i = iMin; i <= iMax; i++) {
        const x = -half + step * i;
        const dx = x - atX;
        const px = (dx * alongX + dz * alongZ) / length;
        const py = (dx * acrossX + dz * acrossZ) / width;
        const inside = ellipse
          ? 4.0 * (px * px + py * py) <= 1.0
          : Math.abs(px) <= 0.5 && Math.abs(py) <= 0.5;
        if (inside) out[j * side + i] = 1;
      }
    }
  }
  return out;
}

function excessAt(h, k, d) {
  const v = h[k];
  const a = h[k - d];
  const b = h[k + d];
  const rise = v - (a > b ? a : b);
  const sA = a + (a - h[k - 2 * d]);
  const sB = b + (b - h[k + 2 * d]);
  const slope = v - (sA > sB ? sA : sB);
  return rise < slope ? rise : slope;
}

function isDeckTooth(h, k, d, netY, side) {
  if (h[k - d] >= netY || h[k + d] >= netY) return false;
  const across = d === 1 ? side : 1;
  for (const beside of [k - across, k + across]) {
    if (
      h[beside] >= netY &&
      Math.abs(h[beside] - h[k]) < RIDGE_BAR_M * 0.25 &&
      excessAt(h, beside, d) <= RIDGE_BAR_M
    ) {
      return true;
    }
  }
  return false;
}

export function scanGroundGrid(
  h,
  { side = 801, step = 2.0, half = 800.0, exempt = null, netY = -Infinity, caveBox = null } = {},
) {
  const outside = [];
  const insideCave = [];
  const hasNet = Number.isFinite(netY);
  let resolvedExempt = typeof exempt === "function" ? undefined : exempt;
  const limit = side - 2;
  for (let j = 2; j < limit; j++) {
    const row = j * side;
    const z = -half + step * j;
    let ax = h[row + 1];
    let v = h[row + 2];
    for (let i = 2; i < limit; i++) {
      const k = row + i;
      const bx = h[k + 1];
      const rx = v - (ax > bx ? ax : bx);
      if (rx <= RIDGE_BAR_M) {
        const az = h[k - side];
        const bz = h[k + side];
        const rz = v - (az > bz ? az : bz);
        if (rz <= RIDGE_BAR_M) {
          ax = v;
          v = bx;
          continue;
        }
        const szA = az + (az - h[k - 2 * side]);
        const szB = bz + (bz - h[k + 2 * side]);
        const sz = v - (szA > szB ? szA : szB);
        const ez = rz < sz ? rz : sz;
        if (ez <= RIDGE_BAR_M) {
          ax = v;
          v = bx;
          continue;
        }
        if (hasNet && isDeckTooth(h, k, side, netY, side)) {
          ax = v;
          v = bx;
          continue;
        }
        if (resolvedExempt === undefined) resolvedExempt = exempt();
        if (resolvedExempt && resolvedExempt[k] === 1) {
          ax = v;
          v = bx;
          continue;
        }
        const x = -half + step * i;
        const hit = { x, z, excess: ez, axis: "z" };
        if (caveBox && x >= caveBox.x0 && x <= caveBox.x1 && z >= caveBox.z0 && z <= caveBox.z1) {
          insideCave.push(hit);
        } else {
          outside.push(hit);
        }
        ax = v;
        v = bx;
        continue;
      }

      const az = h[k - side];
      const bz = h[k + side];
      const rz = v - (az > bz ? az : bz);
      let ez = -Infinity;
      if (rz > RIDGE_BAR_M) {
        const szA = az + (az - h[k - 2 * side]);
        const szB = bz + (bz - h[k + 2 * side]);
        const sz = v - (szA > szB ? szA : szB);
        ez = rz < sz ? rz : sz;
      }
      const sxA = ax + (ax - h[k - 2]);
      const sxB = bx + (bx - h[k + 2]);
      const sx = v - (sxA > sxB ? sxA : sxB);
      const ex = rx < sx ? rx : sx;
      const e = ez > ex ? ez : ex;
      if (e <= RIDGE_BAR_M) {
        ax = v;
        v = bx;
        continue;
      }
      if (
        hasNet &&
        (ez <= RIDGE_BAR_M || isDeckTooth(h, k, side, netY, side)) &&
        (ex <= RIDGE_BAR_M || isDeckTooth(h, k, 1, netY, side))
      ) {
        ax = v;
        v = bx;
        continue;
      }
      if (resolvedExempt === undefined) resolvedExempt = exempt();
      if (resolvedExempt && resolvedExempt[k] === 1) {
        ax = v;
        v = bx;
        continue;
      }

      const x = -half + step * i;
      const hit = { x, z, excess: e, axis: ez >= ex ? "z" : "x" };
      if (caveBox && x >= caveBox.x0 && x <= caveBox.x1 && z >= caveBox.z0 && z <= caveBox.z1) {
        insideCave.push(hit);
      } else {
        outside.push(hit);
      }
      ax = v;
      v = bx;
    }
  }
  return { outside, insideCave };
}

function extractBalancedBraceBlock(text, openIdx) {
  let depth = 0;
  let quote = "";
  for (let i = openIdx; i < text.length; i++) {
    const ch = text[i];
    if (quote) {
      if (ch === "\\" && i + 1 < text.length) {
        i++;
        continue;
      }
      if (ch === quote) quote = "";
      continue;
    }
    if (ch === "#") {
      const nl = text.indexOf("\n", i);
      if (nl < 0) return text.slice(openIdx);
      i = nl;
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      continue;
    }
    if (ch === "{") depth++;
    else if (ch === "}") {
      depth--;
      if (depth === 0) return text.slice(openIdx, i + 1);
    }
  }
  return text.slice(openIdx);
}

const CAVE_BOX_RE =
  /"box"\s*:\s*Rect2\(\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*\)/;

export function parseCaveVaultBoxes(caveVaultText) {
  const boxes = new Map();
  const parksIdx = caveVaultText.indexOf("const PARKS");
  if (parksIdx < 0) return boxes;
  const parksOpen = caveVaultText.indexOf("{", parksIdx);
  if (parksOpen < 0) return boxes;
  const parksBlock = extractBalancedBraceBlock(caveVaultText, parksOpen);
  const entryRe = /"(park_\w+)"\s*:\s*\{/g;
  let m;
  while ((m = entryRe.exec(parksBlock)) !== null) {
    const braceOpen = m.index + m[0].length - 1;
    const entryBlock = extractBalancedBraceBlock(parksBlock, braceOpen);
    const boxMatch = CAVE_BOX_RE.exec(entryBlock);
    if (boxMatch) {
      const x0 = Number(boxMatch[1]);
      const z0 = Number(boxMatch[2]);
      const w = Number(boxMatch[3]);
      const h = Number(boxMatch[4]);
      boxes.set(m[1], { x0, z0, x1: x0 + w, z1: z0 + h });
    }
    entryRe.lastIndex = braceOpen + entryBlock.length;
  }
  return boxes;
}

export function lintParkBakeSpikes(directory, relative, { groundCache } = {}) {
  const parkAssets = path.join(directory, "assets", "park");
  if (!existsSync(parkAssets)) return [];
  const cavePath = path.join(directory, "src", "presentation", "cave_vault.gd");
  const caveBoxes = existsSync(cavePath)
    ? parseCaveVaultBoxes(readFileSync(cavePath, "utf8"))
    : new Map();
  const maps = readdirSync(parkAssets, { withFileTypes: true })
    .filter((d) => d.isDirectory() && existsSync(path.join(parkAssets, d.name, "ground.bin")))
    .map((d) => d.name)
    .sort();
  const findings = [];
  for (const mapId of maps) {
    const groundPath = path.join(parkAssets, mapId, "ground.bin");
    let h = groundCache?.get(groundPath);
    if (!h) {
      h = readGround(groundPath);
      groundCache?.set(groundPath, h);
    }
    const layoutPath = path.join(directory, "src", "world", "park", `${mapId}.json`);
    const layoutText = existsSync(layoutPath) ? readFileSync(layoutPath, "utf8") : null;
    const exempt = layoutText ? () => buildNarrowMask(JSON.parse(layoutText)) : null;
    const netMatch = layoutText ? /"net_y"\s*:\s*(-?\d+(?:\.\d+)?)/.exec(layoutText) : null;
    const netY = netMatch ? Number(netMatch[1]) : -Infinity;
    const caveBox = caveBoxes.get(mapId) ?? null;
    const { outside, insideCave } = scanGroundGrid(h, { exempt, netY, caveBox });
    const filePath = `${relative}/assets/park/${mapId}/ground.bin`;
    for (const pt of outside) {
      findings.push({
        rule: "L65",
        path: filePath,
        line: 1,
        message: `${mapId} ground.bin one-cell spike ${pt.excess.toFixed(3)} m > ${RIDGE_BAR_M.toFixed(1)} m at (${pt.x}, ${pt.z}) across ${pt.axis}`,
        unconditional: true,
      });
    }
    for (const pt of insideCave) {
      findings.push({
        rule: "L65b",
        path: filePath,
        line: 1,
        message: `${mapId} ground.bin cave-box spike ${pt.excess.toFixed(3)} m > ${RIDGE_BAR_M.toFixed(1)} m at (${pt.x}, ${pt.z}) across ${pt.axis}`,
      });
    }
  }
  return findings;
}

const WORLD_QUOTED_PREFILTER_RE =
  /["'](?:park_|spillway|gorge|reach|dig|highdraft|mind|brindle|waking)/;

function scanWorldCostLinesByNeedle(file, text, needle, kind, pattern, findings) {
  let pos = text.indexOf(needle);
  let lastLineStart = -1;
  while (pos >= 0) {
    const lineStart = text.lastIndexOf("\n", pos - 1) + 1;
    const lineEnd = text.indexOf("\n", pos);
    if (lineStart !== lastLineStart) {
      lastLineStart = lineStart;
      const raw = text.slice(lineStart, lineEnd < 0 ? text.length : lineEnd);
      if (!raw.trimStart().startsWith("#")) {
        const code = raw.includes("#") ? codeOfLine(raw) : raw;
        pattern.lastIndex = 0;
        let m;
        let lineNum = 0;
        while ((m = pattern.exec(code)) !== null) {
          lineNum ||= lineNumberAt(text, lineStart);
          findings.push({
            rule: "L65w",
            path: file,
            line: lineNum,
            message: `hardcoded world/map/boss reference (${kind}: ${m[0]}); encode in worlds/park_defs/stage_defs row instead`,
          });
        }
      }
    }
    pos = lineEnd < 0 ? -1 : text.indexOf(needle, lineEnd + 1);
  }
}

function scanWorldCostPattern(file, text, kind, pattern, findings) {
  pattern.lastIndex = 0;
  let m;
  let lastLineStart = -1;
  let lastCodeLen = 0;
  let lastLineNum = 0;
  while ((m = pattern.exec(text)) !== null) {
    const lineStart = text.lastIndexOf("\n", m.index - 1) + 1;
    if (lineStart !== lastLineStart) {
      lastLineStart = lineStart;
      const lineEnd = text.indexOf("\n", m.index);
      const raw = text.slice(lineStart, lineEnd < 0 ? text.length : lineEnd);
      if (raw.trimStart().startsWith("#")) {
        lastCodeLen = -1;
        lastLineNum = 0;
      } else {
        lastCodeLen = raw.includes("#") ? codeOfLine(raw).length : raw.length;
        lastLineNum = 0;
      }
    }
    if (lastCodeLen < 0 || m.index - lineStart >= lastCodeLen) continue;
    lastLineNum ||= lineNumberAt(text, lineStart);
    findings.push({
      rule: "L65w",
      path: file,
      line: lastLineNum,
      message: `hardcoded world/map/boss reference (${kind}: ${m[0]}); encode in worlds/park_defs/stage_defs row instead`,
    });
  }
}

export function lintNewWorldCost(file, rel, text) {
  if (!rel.startsWith("src/") || WORLD_COST_HOMES.has(rel)) return [];
  const findings = [];
  if (text.includes("world")) {
    if (text.includes("==") || text.includes("!=") || text.includes("<") || text.includes(">")) {
      scanWorldCostLinesByNeedle(
        file,
        text,
        "world",
        "world_cmp",
        WORLD_COST_PATTERNS[0][1],
        findings,
      );
    }
    if (text.includes("match ")) {
      scanWorldCostLinesByNeedle(
        file,
        text,
        "match ",
        "world_match",
        WORLD_COST_PATTERNS[2][1],
        findings,
      );
    }
  }
  if (text.includes("in [") || text.includes("in[")) {
    if (text.includes("1") && text.includes("2") && text.includes("3")) {
      scanWorldCostPattern(file, text, "world_list", WORLD_COST_PATTERNS[1][1], findings);
    }
  }
  if (WORLD_QUOTED_PREFILTER_RE.test(text)) {
    if (
      text.includes("spillway") ||
      text.includes("reach") ||
      text.includes("dig") ||
      text.includes("highdraft")
    ) {
      scanWorldCostPattern(file, text, "world_map", WORLD_COST_PATTERNS[3][1], findings);
    }
    if (
      (text.includes("==") || text.includes("!=")) &&
      (text.includes("mind") || text.includes("brindle") || text.includes("waking"))
    ) {
      scanWorldCostPattern(file, text, "boss_cmp", WORLD_COST_PATTERNS[4][1], findings);
    }
    if (text.includes("park_") || text.includes("spillway") || text.includes("gorge")) {
      scanWorldCostPattern(file, text, "map_id", WORLD_COST_PATTERNS[5][1], findings);
    }
    if (
      (text.includes("==") || text.includes("!=") || text.includes("in") || text.includes("[")) &&
      (text.includes("reach") || text.includes("dig") || text.includes("highdraft"))
    ) {
      scanWorldCostPattern(file, text, "legacy_map_cmp", WORLD_COST_PATTERNS[6][1], findings);
    }
  }
  if (findings.length > 1) findings.sort((a, b) => a.line - b.line);
  return findings;
}
