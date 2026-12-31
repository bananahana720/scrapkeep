export const OLD_MAP_RULE = "L61";

const OLD_TABLE = `(?:""|&?"(?:default|alpha|slice)"|null\\b|(?:\\w+\\.)?(?:StageDefs|AlphaDefs|SliceDefs)\\b)`;
const OLD_TABLE_START_RE = new RegExp(`^${OLD_TABLE}`);
const REASON = /#\s*old map:\s*\S.{7,}/;
const GAME_FILE = String.raw`(?:preload|load)\("res://src/game\.gd"\)`;
const NAMED_GAME_RE = new RegExp(
  `${GAME_FILE}(?!\\.)(?<=\\b(\\w+)\\s*(?::\\s*\\w+\\s*)?:?=\\s*${GAME_FILE})`,
  "g",
);
const GAME_CLASS_RE =
  /^([ \t]*)class (\w+)\s+extends\s+("res:\/\/src\/game\.gd"|\w+)[^\n]*\n((?:\1[ \t]+[^\n]*\n|[ \t]*\n)*)/gm;
const DIRECT_GAME_NEW_RE = new RegExp(`${GAME_FILE}\\.new\\(`);
const HOLDER_RE = /(\w+)\s*(?::\s*\w+\s*)?:?=(?!=)[^=]*\.new\(/;
const COMMENT_START_RE = /^\s*(?:#|\/\/)/;
const LEADING_WS_RE = /^\s*/;
const NON_WS_START_RE = /^\S/;
const PARENT_RE = /^extends "res:\/\/((?:tests|tools)\/[^"]+\.gd)"/m;
const CHILD_RE = /["'`](?:res:\/\/)?((?:tests|tools)\/[\w/]+\.gd)["'`]/;
const COMMENT_LINE_RE = /^\s*#.*/;
const GAME_CALL_SUFFIX = '("res://src/game.gd")';
const LOOK_AHEAD = 14;
const CHILD_ARGS_AHEAD = 6;

const startsComment = (line) => COMMENT_START_RE.test(line);
const reasoned = (lines, at) =>
  REASON.test(lines[at]) || (at > 0 && startsComment(lines[at - 1]) && REASON.test(lines[at - 1]));

function isWordCode(code) {
  return (
    (code >= 97 && code <= 122) ||
    (code >= 65 && code <= 90) ||
    (code >= 48 && code <= 57) ||
    code === 95
  );
}

function isWhitespaceCode(code) {
  return code === 32 || code === 9 || code === 10 || code === 13 || code === 12 || code === 11;
}

function assignedNameBefore(text, callStart) {
  let k = callStart - 1;
  while (k >= 0 && isWhitespaceCode(text.charCodeAt(k))) k -= 1;
  if (k >= 0 && text.charCodeAt(k) > 127) return undefined;
  if (k < 0 || text.charCodeAt(k) !== 61) return null;
  k -= 1;
  if (k >= 0 && text.charCodeAt(k) === 58) k -= 1;
  while (k >= 0 && isWhitespaceCode(text.charCodeAt(k))) k -= 1;
  if (k >= 0 && text.charCodeAt(k) > 127) return undefined;
  const end = k + 1;
  while (k >= 0 && isWordCode(text.charCodeAt(k))) k -= 1;
  const start = k + 1;
  if (start === end) return null;
  let before = k;
  while (before >= 0 && isWhitespaceCode(text.charCodeAt(before))) before -= 1;
  if (before >= 0 && text.charCodeAt(before) > 127) return undefined;
  if (before >= 0 && text.charCodeAt(before) === 58) {
    before -= 1;
    while (before >= 0 && isWhitespaceCode(text.charCodeAt(before))) before -= 1;
    if (before >= 0 && text.charCodeAt(before) > 127) return undefined;
    const typeEnd = before + 1;
    while (before >= 0 && isWordCode(text.charCodeAt(before))) before -= 1;
    const typeStart = before + 1;
    if (typeStart < typeEnd) return text.slice(typeStart, typeEnd);
  }
  return text.slice(start, end);
}

function gameNames(text) {
  const names = new Set();
  let pos = 0;
  let fallback = false;
  while ((pos = text.indexOf(GAME_CALL_SUFFIX, pos)) !== -1) {
    const after = pos + GAME_CALL_SUFFIX.length;
    if (after >= text.length || text.charCodeAt(after) !== 46) {
      let callStart = -1;
      if (text.endsWith("preload", pos)) callStart = pos - 7;
      else if (text.endsWith("load", pos)) callStart = pos - 4;
      if (callStart >= 0) {
        const name = assignedNameBefore(text, callStart);
        if (name === undefined) {
          fallback = true;
          break;
        }
        if (name !== null) names.add(name);
      }
    }
    pos = after;
  }
  if (fallback) {
    names.clear();
    for (const match of text.matchAll(NAMED_GAME_RE)) names.add(match[1]);
  }
  if (text.includes("class ")) {
    const own = new Set();
    for (const [, , name, parent, body] of text.matchAll(GAME_CLASS_RE)) {
      if (!parent.includes("game.gd") && !names.has(parent) && !own.has(parent)) continue;
      if (own.has(parent) || body.includes("func _chosen_table(")) own.add(name);
      else names.add(name);
    }
  }
  return names;
}

function functionEnd(lines, at) {
  const indent = LEADING_WS_RE.exec(lines[at])[0].length;
  if (indent === 0) return at + 1;
  let end = at + 1;
  while (end < lines.length && !NON_WS_START_RE.test(lines[end])) end += 1;
  return end;
}

function tableSet(lines, from, to, holder) {
  let set = null;
  let reassigned = null;
  for (let i = from; i < to; i += 1) {
    const line = lines[i];
    if (startsComment(line)) continue;
    if (i > from && holder && line.includes(".new()") && line.includes(holder)) {
      reassigned ??= new RegExp(`\\b${holder}\\s*(?::\\s*\\w+\\s*)?:?=[^=].*\\.new\\(\\)`);
      if (reassigned.test(line)) return null;
    }
    if (!line.includes("table") || (holder && !line.includes(holder))) continue;
    set ??= new RegExp(
      `${holder ? `\\b${holder}` : String.raw`\b\w+`}(?:\\.table\\s*=(?!=)|\\.set\\(&?"table",)\\s*(.+)`,
    );
    const value = set.exec(line)?.[1];
    if (value) return OLD_TABLE_START_RE.test(value) ? "old" : "named";
  }
  return null;
}

function directStarts(text, getLines) {
  let pos = text.indexOf(".new(");
  if (pos === -1) return [];
  const names = [...gameNames(text)];
  const singleName = names.length === 1 ? names[0] : null;
  const start = names.length
    ? new RegExp(`${GAME_FILE}\\.new\\(|(?<![\\w.])(?:${names.join("|")})\\.new\\(`)
    : DIRECT_GAME_NEW_RE;
  const found = [];
  let lineNo = 0;
  let lastScan = 0;
  while (pos !== -1) {
    let candidate = false;
    if (pos > 0) {
      const prev = text.charCodeAt(pos - 1);
      if (prev === 41) {
        candidate = true;
      } else if (singleName !== null) {
        const prefixPos = pos - singleName.length;
        candidate =
          prefixPos >= 0 &&
          text.endsWith(singleName, pos) &&
          (prefixPos === 0 ||
            (!isWordCode(text.charCodeAt(prefixPos - 1)) && text.charCodeAt(prefixPos - 1) !== 46));
      } else if (names.length > 1) {
        candidate = true;
      }
    }
    if (!candidate) {
      pos = text.indexOf(".new(", pos + 5);
      continue;
    }
    const lineStart = text.lastIndexOf("\n", pos) + 1;
    const nextNl = text.indexOf("\n", pos + 5);
    const lineEnd = nextNl === -1 ? text.length : nextNl;
    const line = text.slice(lineStart, lineEnd);
    if (!startsComment(line) && start.test(line)) {
      let nl = text.indexOf("\n", lastScan);
      while (nl !== -1 && nl < lineStart) {
        lineNo += 1;
        lastScan = nl + 1;
        nl = text.indexOf("\n", lastScan);
      }
      const lines = getLines();
      const holder = HOLDER_RE.exec(line)?.[1] ?? null;
      const set = tableSet(
        lines,
        lineNo,
        Math.min(functionEnd(lines, lineNo), lineNo + LOOK_AHEAD),
        holder,
      );
      if (set !== "named")
        found.push({ at: lineNo, why: set === "old" ? "names an old map" : "names no table" });
      pos = nextNl === -1 ? -1 : text.indexOf(".new(", lineEnd + 1);
      continue;
    }
    pos = text.indexOf(".new(", pos + 5);
  }
  return found;
}

const OLD_DEFAULT = new RegExp(`\\bget\\(&?"table",\\s*${OLD_TABLE}`);
const OLD_ARGUMENT = /--table=(?:default|alpha|slice)\b/;

function scanTableHints(text, checkDefault) {
  let hasTableDefault = false;
  let hasTableArg = false;
  let pos = 0;
  while ((pos = text.indexOf("table", pos)) !== -1) {
    if (
      !hasTableArg &&
      pos >= 2 &&
      text.charCodeAt(pos - 1) === 45 &&
      text.charCodeAt(pos - 2) === 45 &&
      text.charCodeAt(pos + 5) === 61
    )
      hasTableArg = true;
    else if (
      checkDefault &&
      !hasTableDefault &&
      pos >= 1 &&
      text.charCodeAt(pos - 1) === 34 &&
      text.charCodeAt(pos + 5) === 34 &&
      text.charCodeAt(pos + 6) === 44
    )
      hasTableDefault = true;
    if (hasTableArg && (!checkDefault || hasTableDefault)) break;
    pos += 5;
  }
  return { hasTableDefault, hasTableArg };
}

function scanGdHints(text, isGd) {
  let hasGame = false;
  let parent;
  let childPositions = null;
  let pos = 0;
  while ((pos = text.indexOf(".gd", pos)) !== -1) {
    const after = pos + 3;
    if (!hasGame && pos >= 14 && text.startsWith("res://src/game", pos - 14)) hasGame = true;
    const q = text.charCodeAt(after);
    if (q === 34 || q === 39 || q === 96) {
      if (isGd && parent === undefined && q === 34) {
        const lineStart = text.lastIndexOf("\n", pos) + 1;
        if (text.startsWith('extends "res://', lineStart)) {
          parent = PARENT_RE.exec(text.slice(lineStart, after + 1))?.[1];
        }
      }
      let k = pos - 1;
      while (k >= 0) {
        const ch = text.charCodeAt(k);
        if (ch === 34 || ch === 39 || ch === 96 || ch === 10) break;
        k -= 1;
      }
      const pathStart = k + 1;
      if (
        text.startsWith("res://tests/", pathStart) ||
        text.startsWith("res://tools/", pathStart) ||
        text.startsWith("tests/", pathStart) ||
        text.startsWith("tools/", pathStart)
      ) {
        childPositions ??= [];
        childPositions.push(pos);
      }
    }
    pos = after;
  }
  return { hasGame, parent, childPositions };
}

function ownStartsFromHints(text, hasGame, hasTableDefault, hasTableArg) {
  const hasOldDefault = hasTableDefault && OLD_DEFAULT.test(text);
  const hasOldArgument = hasTableArg && OLD_ARGUMENT.test(text);
  const mayFallBack = hasOldDefault || hasOldArgument;
  if (!mayFallBack && !hasGame) return { items: [], lines: null };
  let lines = null;
  const getLines = () => (lines ??= text.split("\n"));
  const found = new Map();
  if (hasGame) {
    for (const item of directStarts(text, getLines)) found.set(item.at, item.why);
  }
  if (mayFallBack) {
    const ls = getLines();
    for (let at = 0; at < ls.length; at += 1) {
      const line = ls[at];
      if (found.has(at) || startsComment(line)) continue;
      if (hasOldDefault && line.includes('"table",') && OLD_DEFAULT.test(line))
        found.set(at, "falls back to an old map");
      else if (hasOldArgument && line.includes("--table=") && OLD_ARGUMENT.test(line))
        found.set(at, "asks a child game for an old map");
    }
  }
  if (found.size === 0) return { items: [], lines };
  const ls = getLines();
  const items = [...found]
    .filter(([at]) => !reasoned(ls, at))
    .sort(([a], [b]) => a - b)
    .map(([at, why]) => ({ line: at + 1, why }));
  return { items, lines };
}

export function ownStarts(text) {
  const { hasTableDefault, hasTableArg } = scanTableHints(text, true);
  return ownStartsFromHints(text, text.includes("res://src/game.gd"), hasTableDefault, hasTableArg)
    .items;
}

const READS_ONLY =
  /preload\(|\bload\(|^\s*extends\b|get_file_as_string|get_sha256|FileAccess|^\s*(?:const|import)\b[^=]*=\s*[[{]?\s*$/;

export function oldMapStarts(files) {
  const texts = new Map();
  const own = new Map();
  const parents = new Map();
  const hints = [];
  for (const { rel, text } of files) {
    const isGd = rel.endsWith(".gd");
    texts.set(rel, text);
    const { hasGame, parent, childPositions } = scanGdHints(text, isGd);
    const { hasTableDefault, hasTableArg } = scanTableHints(text, isGd);
    if (parent !== undefined) parents.set(rel, parent);
    let ownItems = [];
    let lines = null;
    if (isGd) {
      const owned = ownStartsFromHints(text, hasGame, hasTableDefault, hasTableArg);
      ownItems = owned.items;
      lines = owned.lines;
    }
    own.set(rel, ownItems);
    hints.push({ rel, text, isGd, parent, childPositions, hasTableArg, ownItems, lines });
  }
  const memo = new Map();
  const plays = (rel, seen = new Set()) => {
    if (memo.has(rel)) return memo.get(rel);
    if (seen.has(rel) || !texts.has(rel)) return false;
    seen.add(rel);
    let result = false;
    if (own.get(rel).length > 0) {
      result = true;
    } else {
      const parent = parents.get(rel);
      result =
        parent !== undefined &&
        !texts.get(rel).includes("func _chosen_table(") &&
        plays(parent, seen);
    }
    memo.set(rel, result);
    return result;
  };
  const allFound = [];
  for (const {
    rel,
    text,
    isGd,
    parent,
    childPositions,
    hasTableArg,
    ownItems,
    lines: preSplit,
  } of hints) {
    const needsExtends = parent !== undefined && ownItems.length === 0 && plays(rel);
    const mayPassOldArg = !isGd && hasTableArg && OLD_ARGUMENT.test(text);
    if (!needsExtends && !mayPassOldArg && childPositions === null) {
      for (const item of ownItems) allFound.push({ rel, ...item });
      continue;
    }
    if (mayPassOldArg) {
      const lines = preSplit ?? text.split("\n");
      const found = ownItems.map((item) => ({ rel, ...item }));
      const taken = new Set(found.map((item) => item.line));
      const add = (at, why) => {
        if (!taken.has(at + 1) && !reasoned(lines, at)) found.push({ rel, line: at + 1, why });
        taken.add(at + 1);
      };
      for (let at = 0; at < lines.length; at += 1) {
        const line = lines[at];
        const hasTable = line.includes("--table=");
        const hasGd = line.includes(".gd");
        if ((!hasGd && !hasTable) || startsComment(line)) continue;
        if (hasTable && OLD_ARGUMENT.test(line)) {
          add(at, "asks a child game for an old map");
          continue;
        }
        if (!hasGd || (!line.includes("tests/") && !line.includes("tools/"))) continue;
        const child = CHILD_RE.exec(line)?.[1];
        if (!child || child === rel || READS_ONLY.test(line) || !plays(child)) continue;
        let hasArg = false;
        const end = Math.min(lines.length, at + CHILD_ARGS_AHEAD);
        for (let j = at; j < end; j += 1) {
          if (lines[j].includes("--table=")) {
            hasArg = true;
            break;
          }
        }
        if (!hasArg) add(at, `starts ${child}, which plays an old map, and passes no --table=`);
      }
      for (const item of found) allFound.push(item);
      continue;
    }
    let lines = preSplit;
    const getLines = () => (lines ??= text.split("\n"));
    const found = ownItems.map((item) => ({ rel, ...item }));
    const taken = new Set(found.map((item) => item.line));
    const add = (at, why) => {
      const ls = getLines();
      if (!taken.has(at + 1) && !reasoned(ls, at)) found.push({ rel, line: at + 1, why });
      taken.add(at + 1);
    };
    if (needsExtends) {
      const ls = getLines();
      add(
        ls.findIndex((line) => line.startsWith("extends ")),
        `extends ${parent}, which plays an old map`,
      );
    }
    if (childPositions !== null) {
      let lineNo = 0;
      let lastScan = 0;
      let lastLineEnd = -1;
      for (const pos of childPositions) {
        if (pos <= lastLineEnd) continue;
        const lineStart = text.lastIndexOf("\n", pos) + 1;
        const nextNl = text.indexOf("\n", pos + 3);
        const lineEnd = nextNl === -1 ? text.length : nextNl;
        lastLineEnd = lineEnd;
        const line = text.slice(lineStart, lineEnd);
        if (startsComment(line)) continue;
        const child = CHILD_RE.exec(line)?.[1];
        if (!child || child === rel || READS_ONLY.test(line) || !plays(child)) continue;
        let nl = text.indexOf("\n", lastScan);
        while (nl !== -1 && nl < lineStart) {
          lineNo += 1;
          lastScan = nl + 1;
          nl = text.indexOf("\n", lastScan);
        }
        const ls = getLines();
        let hasArg = false;
        const end = Math.min(ls.length, lineNo + CHILD_ARGS_AHEAD);
        for (let j = lineNo; j < end; j += 1) {
          if (ls[j].includes("--table=")) {
            hasArg = true;
            break;
          }
        }
        if (!hasArg) add(lineNo, `starts ${child}, which plays an old map, and passes no --table=`);
      }
    }
    for (const item of found) allFound.push(item);
  }
  return allFound;
}

const RAW_WORDS = "OS\\.get_cmdline_user_args\\(\\)";
const NO_WORDS = "\\.(?:is_empty\\(\\)|size\\(\\)\\s*(?:==|>|!=)\\s*0)";
const RAW_NAMES_RE = new RegExp(`(?:var|const) (\\w+)[^\\n]*= ${RAW_WORDS}\\s*$`, "gm");

export function rawWordFilters(text) {
  if (!text.includes("OS.get_cmdline_user_args()")) return [];
  const lines = text.split("\n").map((line) => line.replace(COMMENT_LINE_RE, ""));
  const names = [...lines.join("\n").matchAll(RAW_NAMES_RE)];
  const asked = [RAW_WORDS, ...names.map(([, name]) => `\\b${name}`)].join("|");
  const filter = new RegExp(`(?:${asked})${NO_WORDS}`);
  return lines.flatMap((line, at) => (filter.test(line) ? [at + 1] : []));
}
