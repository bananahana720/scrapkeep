export const KINDS = Object.freeze([".gd", ".gdshader", ".gdshaderinc", ".mjs"]);

export const MACHINE_PREFIXES = Object.freeze([
  {
    prefix: "#!",
    kinds: [".mjs"],
    pattern: /^#!/,
    head: 1,
    reader: "scripts/token-diff.mjs",
    fn: "lexJsLike",
    needle: 'text.startsWith("#!")',
  },
  {
    prefix: "# smoke:",
    kinds: [".gd"],
    pattern: /^#\s*smoke:/,
    head: 5,
    reader: "scripts/lib/godot-test-runner.mjs",
    fn: "isBot",
    needle: "/^#\\s*smoke:",
  },
  {
    prefix: "# lint:",
    kinds: [".gd"],
    pattern: /^#\s*lint:/,
    reader: "sketches/core-loop/tests/presentation_random_lint_test.gd",
    fn: "_initialize",
    needle: 'ends_with("# lint: ',
  },
  {
    prefix: "# fast-lane sources:",
    kinds: [".gd"],
    pattern: /^# fast-lane sources:/,
    reader: "scripts/sketch-fast.mjs",
    fn: "namesOf",
    needle: 'text.indexOf("res://")',
  },
  {
    prefix: "# --- P-C",
    kinds: [".gd"],
    pattern: /^# --- .*P-C/,
    reader: "sketches/core-loop/tests/support/pilot_blocks.gd",
    fn: "ids",
    needle: 's.begins_with("# --- ") and "P-C" in s',
  },
  {
    prefix: "# --- end",
    kinds: [".gd"],
    pattern: /^# --- end /,
    reader: "sketches/core-loop/tests/support/pilot_blocks.gd",
    fn: "ids",
    needle: 's.begins_with("# --- end ")',
  },
  {
    prefix: "// oxlint-disable",
    kinds: [".mjs"],
    pattern: /^\/\/ oxlint-disable/,
    reader: "package.json",
    fn: "lint:js",
    needle: '"lint:js": "oxlint ',
  },
]);

const QUIRK_TAG = {
  ".gd": /^# quirk: \S/,
  ".gdshader": /^\/\/ quirk: \S/,
  ".gdshaderinc": /^\/\/ quirk: \S/,
  ".mjs": /^\/\/ quirk: \S/,
};

const REGEX_AFTER_WORDS = new Set([
  "return",
  "throw",
  "case",
  "default",
  "delete",
  "void",
  "typeof",
  "await",
  "yield",
  "in",
  "instanceof",
  "of",
  "new",
  "else",
  "do",
  "export",
]);
const CONDITION_WORDS = new Set(["if", "while", "for", "with"]);

class Refusal extends Error {}

function lineEnd(text, from) {
  const end = text.indexOf("\n", from);
  return end === -1 ? text.length : end;
}

function quotedEnd(text, open, { triple = false, escapedNewline = false } = {}) {
  const quote = text[open];
  const close = triple ? quote.repeat(3) : quote;
  let i = open + close.length;
  while (i < text.length) {
    const ch = text[i];
    if (ch === "\\") {
      if (i + 1 >= text.length) break;
      if (text[i + 1] === "\n" && !triple && !escapedNewline)
        throw new Refusal(`a backslash ends the line inside a string on line ${lineOf(text, i)}`);
      i += 2;
      continue;
    }
    if (text.startsWith(close, i)) return i + close.length;
    if (ch === "\n" && !triple) break;
    i++;
  }
  throw new Refusal(`an unclosed string from line ${lineOf(text, open)}`);
}

function blockEnd(text, open) {
  const close = text.indexOf("*/", open + 2);
  if (close === -1) throw new Refusal(`an unclosed /* comment from line ${lineOf(text, open)}`);
  return close + 2;
}

function lineOf(text, at) {
  let line = 1;
  for (let i = text.indexOf("\n"); i !== -1 && i < at; i = text.indexOf("\n", i + 1)) line++;
  return line;
}

function scanGd(text) {
  const spans = [];
  let i = 0;
  while (i < text.length) {
    const ch = text[i];
    if (ch === "#") {
      const end = lineEnd(text, i);
      spans.push([i, end]);
      i = end;
    } else if (ch === '"' || ch === "'") {
      i = quotedEnd(text, i, { triple: text.startsWith(ch.repeat(3), i) });
    } else i++;
  }
  return spans;
}

function scanShader(text) {
  const spans = [];
  let i = 0;
  while (i < text.length) {
    const ch = text[i];
    if (ch === "/" && text[i + 1] === "/") {
      const end = lineEnd(text, i);
      spans.push([i, end]);
      i = end;
    } else if (ch === "/" && text[i + 1] === "*") {
      const end = blockEnd(text, i);
      spans.push([i, end]);
      i = end;
    } else if (ch === '"') i = quotedEnd(text, i);
    else i++;
  }
  return spans;
}

function templateEnd(text, from) {
  let i = from;
  while (i < text.length) {
    if (text[i] === "\\") i += 2;
    else if (text[i] === "`") return { end: i + 1, open: false };
    else if (text[i] === "$" && text[i + 1] === "{") return { end: i + 2, open: true };
    else i++;
  }
  throw new Refusal(`an unclosed template literal from line ${lineOf(text, from - 1)}`);
}

function regexEnd(text, open) {
  let inClass = false;
  for (let i = open + 1; i < text.length && text[i] !== "\n"; i++) {
    const ch = text[i];
    if (ch === "\\" && text[i + 1] === "\n") break;
    if (ch === "\\") i++;
    else if (ch === "[") inClass = true;
    else if (ch === "]") inClass = false;
    else if (ch === "/" && !inClass) {
      do i++;
      while (/[a-z]/i.test(text[i] ?? ""));
      return i;
    }
  }
  throw new Refusal(`an unclosed regular expression on line ${lineOf(text, open)}`);
}

function scanJs(text) {
  const spans = [];
  const templates = [];
  const parens = [];
  let prev = "";
  let i = 0;
  const enterTemplate = (from) => {
    const part = templateEnd(text, from);
    if (part.open) templates.push(0);
    prev = part.open ? "op" : "value";
    i = part.end;
  };
  if (text.startsWith("#!")) {
    i = lineEnd(text, 0);
    spans.push([0, i]);
  }
  while (i < text.length) {
    const ch = text[i];
    const next = text[i + 1];
    if (ch === "/" && next === "/") {
      const end = lineEnd(text, i);
      spans.push([i, end]);
      i = end;
    } else if (ch === "/" && next === "*") {
      const end = blockEnd(text, i);
      spans.push([i, end]);
      i = end;
    } else if (/\s/.test(ch)) i++;
    else if (ch === '"' || ch === "'") {
      i = quotedEnd(text, i, { escapedNewline: true });
      prev = "value";
    } else if (ch === "`") enterTemplate(i + 1);
    else if (ch === "}" && templates.length > 0 && templates.at(-1) === 0) {
      templates.pop();
      enterTemplate(i + 1);
    } else if (ch === "/") {
      const regex = prev === "" || prev === "op" || REGEX_AFTER_WORDS.has(prev.slice(5));
      i = regex ? regexEnd(text, i) : i + 1;
      prev = regex ? "value" : "op";
    } else if (/[\w$]/.test(ch)) {
      const word = /[\w$]+/y;
      word.lastIndex = i;
      const found = word.exec(text)[0];
      prev = `word:${found}`;
      i += found.length;
    } else {
      if (ch === "{" && templates.length > 0) templates[templates.length - 1]++;
      if (ch === "}" && templates.length > 0) templates[templates.length - 1]--;
      if (ch === "(") parens.push(CONDITION_WORDS.has(prev.slice(5)));
      const close = ch === "]" || ch === "}" || (ch === ")" && !parens.pop());
      const postfix = (ch === "+" || ch === "-") && next === ch;
      prev = close || postfix ? "value" : "op";
      i += postfix ? 2 : 1;
    }
  }
  if (templates.length > 0) throw new Refusal("an unclosed ${ in a template literal");
  return spans;
}

const SCANNERS = {
  ".gd": scanGd,
  ".gdshader": scanShader,
  ".gdshaderinc": scanShader,
  ".mjs": scanJs,
};

function classify(kind, body, line, column, previous) {
  if (QUIRK_TAG[kind].test(body)) return { class: "quirk" };
  const row = MACHINE_PREFIXES.find(
    (entry) =>
      entry.kinds.includes(kind) &&
      entry.pattern.test(body) &&
      (!entry.head || (line <= entry.head && column === 0)),
  );
  if (row) return { class: "machine", reader: row };
  if (
    previous?.class === "quirk" &&
    previous.place === "whole-line" &&
    !/[.!?]$/.test(previous.text.trimEnd())
  )
    return { class: "quirk" };
  return { class: "other" };
}

export function readComments(text, kind) {
  if (!KINDS.includes(kind))
    throw new Error(`comment-lines: no judge for ${kind}; it reads ${KINDS.join(", ")}`);
  if (typeof text !== "string") throw new TypeError("comment-lines: text must be a string");
  if (text === "") return { comments: [], refused: "the file is empty" };
  if (text.includes("\r")) return { comments: [], refused: "the file holds a carriage return" };
  let spans;
  try {
    spans = SCANNERS[kind](text);
  } catch (error) {
    if (error instanceof Refusal) return { comments: [], refused: error.message };
    throw error;
  }
  const starts = [0];
  for (let n = text.indexOf("\n"); n !== -1; n = text.indexOf("\n", n + 1)) starts.push(n + 1);
  let row = 0;
  const lineAt = (at) => {
    while (row + 1 < starts.length && starts[row + 1] <= at) row++;
    return row + 1;
  };
  const comments = [];
  for (const [start, end] of spans) {
    const line = lineAt(start);
    const before = text.slice(starts[line - 1], start);
    const after = text.slice(end, lineEnd(text, end));
    const place = after.trim() !== "" ? "inline" : before.trim() !== "" ? "trailing" : "whole-line";
    const previous = comments.at(-1);
    const follows =
      previous && previous.endLine === line - 1 && previous.column === before.length
        ? previous
        : null;
    const body = text.slice(start, end);
    comments.push({
      line,
      endLine: lineAt(end),
      column: before.length,
      start,
      end,
      text: body,
      place,
      ...classify(kind, body, line, before.length, place === "whole-line" ? follows : null),
    });
  }
  return { comments, refused: null };
}

export function judgedKind(file) {
  if (typeof file !== "string" || file === "")
    throw new TypeError("comment-lines: a file path must be a non-empty string");
  const parts = file.split(/[\\/]/);
  const kind = /\.[^.]+$/.exec(parts.at(-1))?.[0].toLowerCase() ?? null;
  return KINDS.includes(kind) && !parts.includes("addons") ? kind : null;
}

export function codeOf(text, kind, where = "the text") {
  const { comments, refused } = readComments(text, kind);
  if (text === "") return text;
  if (refused) throw new Error(`comment-lines: cannot judge the comments of ${where}: ${refused}`);
  let code = "";
  let at = 0;
  for (const comment of comments) {
    if (comment.class === "machine") continue;
    const gap = comment.place === "inline" ? " " : "";
    code += text.slice(at, comment.start) + comment.text.replace(/[^\n]+/g, gap);
    at = comment.end;
  }
  return code + text.slice(at);
}
