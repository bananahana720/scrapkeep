// A test game that names no table silently plays the old StageDefs maps (src/game.gd, _chosen_table),
// which no player gets. Every game start in tests/ and tools/ names a park table, takes the table from
// its caller, or says why it needs an old map: `# old map: <reason>` on its line or the one above.
export const OLD_MAP_RULE = "L61";

const OLD_TABLE = `(?:""|&?"(?:default|alpha|slice)"|null\\b|(?:\\w+\\.)?(?:StageDefs|AlphaDefs|SliceDefs)\\b)`;
const REASON = /#\s*old map:\s*\S.{7,}/;
const GAME_FILE = String.raw`(?:preload|load)\("res://src/game\.gd"\)`;
const LOOK_AHEAD = 14;
const CHILD_ARGS_AHEAD = 6;

const startsComment = (line) => /^\s*(?:#|\/\/)/.test(line);
const reasoned = (lines, at) =>
  REASON.test(lines[at]) || (at > 0 && startsComment(lines[at - 1]) && REASON.test(lines[at - 1]));

function gameNames(text) {
  const names = new Set(
    [
      ...text.matchAll(
        new RegExp(`\\b(\\w+)\\s*(?::\\s*\\w+\\s*)?:?=\\s*${GAME_FILE}(?!\\.)`, "g"),
      ),
    ].map((match) => match[1]),
  );
  const own = new Set();
  const classes = [
    ...text.matchAll(
      /^([ \t]*)class (\w+)\s+extends\s+("res:\/\/src\/game\.gd"|\w+)[^\n]*\n((?:\1[ \t]+[^\n]*\n|[ \t]*\n)*)/gm,
    ),
  ];
  for (const [, , name, parent, body] of classes) {
    if (!parent.includes("game.gd") && !names.has(parent) && !own.has(parent)) continue;
    if (own.has(parent) || /func _chosen_table\(/.test(body)) own.add(name);
    else names.add(name);
  }
  return names;
}

function functionEnd(lines, at) {
  const indent = /^\s*/.exec(lines[at])[0].length;
  if (indent === 0) return at + 1;
  let end = at + 1;
  while (end < lines.length && !/^\S/.test(lines[end])) end += 1;
  return end;
}

// "named" for a park or a caller's choice, "old" for an old table, null when no table is set there.
function tableSet(lines, from, to, holder) {
  const target = holder ? `\\b${holder}` : String.raw`\b\w+`;
  const set = new RegExp(`${target}(?:\\.table\\s*=(?!=)|\\.set\\(&?"table",)\\s*(.+)`);
  for (let i = from; i < to; i += 1) {
    if (startsComment(lines[i])) continue;
    if (
      i > from &&
      holder &&
      new RegExp(`\\b${holder}\\s*(?::\\s*\\w+\\s*)?:?=[^=].*\\.new\\(\\)`).test(lines[i])
    )
      return null;
    const value = set.exec(lines[i])?.[1];
    if (value) return new RegExp(`^${OLD_TABLE}`).test(value) ? "old" : "named";
  }
  return null;
}

function directStarts(text, lines) {
  const names = [...gameNames(text)];
  const made = [
    `${GAME_FILE}\\.new\\(`,
    ...(names.length ? [`(?<![\\w.])(?:${names.join("|")})\\.new\\(`] : []),
  ];
  const start = new RegExp(made.join("|"));
  return lines.flatMap((line, at) => {
    if (startsComment(line) || !start.test(line)) return [];
    const holder = /(\w+)\s*(?::\s*\w+\s*)?:?=(?!=)[^=]*\.new\(/.exec(line)?.[1] ?? null;
    const set = tableSet(lines, at, Math.min(functionEnd(lines, at), at + LOOK_AHEAD), holder);
    return set === "named"
      ? []
      : [{ at, why: set === "old" ? "names an old map" : "names no table" }];
  });
}

const OLD_DEFAULT = new RegExp(`\\bget\\(&?"table",\\s*${OLD_TABLE}`);
const OLD_ARGUMENT = /--table=(?:default|alpha|slice)\b/;

export function ownStarts(text) {
  const lines = text.split("\n");
  const found = new Map(directStarts(text, lines).map((item) => [item.at, item.why]));
  lines.forEach((line, at) => {
    if (startsComment(line) || found.has(at)) return;
    if (OLD_DEFAULT.test(line)) found.set(at, "falls back to an old map");
    else if (OLD_ARGUMENT.test(line)) found.set(at, "asks a child game for an old map");
  });
  return [...found]
    .filter(([at]) => !reasoned(lines, at))
    .sort(([a], [b]) => a - b)
    .map(([at, why]) => ({ line: at + 1, why }));
}

const parentOf = (text) => /^extends "res:\/\/((?:tests|tools)\/[^"]+\.gd)"/m.exec(text)?.[1];
const READS_ONLY =
  /preload\(|\bload\(|^\s*extends\b|get_file_as_string|get_sha256|FileAccess|^\s*(?:const|import)\b[^=]*=\s*[[{]?\s*$/;

// `files` is every script that may start a game: { rel, text }, rel from the sketch for its own files.
export function oldMapStarts(files) {
  const texts = new Map(files.map(({ rel, text }) => [rel, text]));
  const own = new Map(
    files.map(({ rel, text }) => [rel, rel.endsWith(".gd") ? ownStarts(text) : []]),
  );
  const plays = (rel, seen = new Set()) => {
    if (seen.has(rel) || !texts.has(rel)) return false;
    seen.add(rel);
    if (own.get(rel).length > 0) return true;
    const text = texts.get(rel);
    const parent = rel.endsWith(".gd") ? parentOf(text) : undefined;
    return parent !== undefined && !/func _chosen_table\(/.test(text) && plays(parent, seen);
  };
  return files.flatMap(({ rel, text }) => {
    const lines = text.split("\n");
    const found = own.get(rel).map((item) => ({ rel, ...item }));
    const taken = new Set(found.map((item) => item.line));
    const add = (at, why) => {
      if (!taken.has(at + 1) && !reasoned(lines, at)) found.push({ rel, line: at + 1, why });
      taken.add(at + 1);
    };
    const parent = rel.endsWith(".gd") ? parentOf(text) : undefined;
    if (parent && own.get(rel).length === 0 && plays(rel))
      add(
        lines.findIndex((line) => line.startsWith("extends ")),
        `extends ${parent}, which plays an old map`,
      );
    lines.forEach((line, at) => {
      if (startsComment(line)) return;
      if (!rel.endsWith(".gd") && OLD_ARGUMENT.test(line))
        return add(at, "asks a child game for an old map");
      const child = /["'`](?:res:\/\/)?((?:tests|tools)\/[\w/]+\.gd)["'`]/.exec(line)?.[1];
      if (!child || child === rel || READS_ONLY.test(line) || !plays(child)) return;
      const call = lines.slice(at, at + CHILD_ARGS_AHEAD).join("\n");
      if (!/--table=/.test(call))
        add(at, `starts ${child}, which plays an old map, and passes no --table=`);
    });
    return found;
  });
}

const RAW_WORDS = "OS\\.get_cmdline_user_args\\(\\)";
const NO_WORDS = "\\.(?:is_empty\\(\\)|size\\(\\)\\s*(?:==|>|!=)\\s*0)";

// Lines where a test asks "was I given no word?" of all the words, the game's own included. With --table=park added such
// a test looks for a part of that name, runs none of its parts and used to pass.
export function rawWordFilters(text) {
  const lines = text.split("\n").map((line) => line.replace(/^\s*#.*/, ""));
  const names = [
    ...lines
      .join("\n")
      .matchAll(new RegExp(`(?:var|const) (\\w+)[^\\n]*= ${RAW_WORDS}\\s*$`, "gm")),
  ];
  const asked = [RAW_WORDS, ...names.map(([, name]) => `\\b${name}`)].join("|");
  const filter = new RegExp(`(?:${asked})${NO_WORDS}`);
  return lines.flatMap((line, at) => (filter.test(line) ? [at + 1] : []));
}
