export const CONTEXT_FILE = "src/core/context.gd";

const NAME = "(?:host_ctx|_ctx|ctx)";
// quirk: every object answers these, whatever its script declares.
const BUILT_IN = new Set(
  `get set has_method call callv call_deferred set_deferred get_script set_script get_class is_class
   get_instance_id connect disconnect is_connected emit_signal has_signal get_property_list
   get_method_list has_meta get_meta set_meta remove_meta notification free to_string
   get_reference_count reference unreference is_queued_for_deletion`.split(/\s+/),
);
const HOLDS_CONTEXT = new Set(["Context", "ContextScript", "RefCounted", "Object", "Variant"]);
const FROM_CONTEXT = new RegExp(
  `^(?:[\\w.]+\\.)?(?:${NAME}|context|ctx_ref|ctx_in)(?:\\s+if\\s.+)?$|\\.get\\(&?"ctx"\\)|^Context\\w*\\.new\\(|CONTEXT_PATH`,
);

export function contextNames(text) {
  const declared =
    /^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?(?:var|func|const|signal|enum)\s+(\w+)/gm;
  return new Set([...text.matchAll(declared)].map((match) => match[1]));
}

// quirk: null says nothing about what a variable is for, so another assignment has to.
function kindOfValue(value) {
  const rhs = value.trim();
  if (!rhs || rhs === "null") return null;
  return FROM_CONTEXT.test(rhs) ? "context" : "other";
}

function kindOfDeclaration(type, value) {
  if (type && !HOLDS_CONTEXT.has(type)) return "other";
  return (
    kindOfValue(value ?? "") ?? (type === "RefCounted" || type === "Context" ? "context" : null)
  );
}

function parameterType(lines, funcAt, name) {
  let header = "";
  for (let at = funcAt; at < lines.length && at < funcAt + 8; at++) {
    header += `${lines[at]} `;
    if (/\)\s*(->\s*[\w.[\]]+\s*)?:\s*$/.test(lines[at]) || /\)\s*(->[^:]+)?:\s/.test(lines[at]))
      break;
  }
  const found = new RegExp(`[(,]\\s*${name}\\b\\s*(?::\\s*([\\w.]+))?`).exec(header);
  return found ? { type: found[1] } : null;
}

function declaration(line, name) {
  if (!line.includes(name) || !line.includes("var")) return null;
  return new RegExp(`\\bvar\\s+${name}\\b\\s*(?::\\s*([\\w.[\\]]+))?\\s*(?::?=\\s*(.*))?$`).exec(
    line,
  );
}

const indent = (line) => line.length - line.trimStart().length;

// quirk: nothing shows what a lambda is called with, so only a written type makes it the context.
function lambdaParameter(lines, at, from, name) {
  if (!lines[from].includes("func")) return null;
  const header = /\bfunc\s*\(([^)]*)\)/.exec(lines[from]);
  if (!header || (from !== at && indent(lines[from]) >= indent(lines[at]))) return null;
  const found = new RegExp(`(?:^|,)\\s*${name}\\b\\s*(?::\\s*([\\w.]+))?`).exec(header[1]);
  return found ? HOLDS_CONTEXT.has(found[1]) : null;
}

function localValue(lines, at, name) {
  for (let from = at; from >= 0; from--) {
    const lambda = lambdaParameter(lines, at, from, name);
    if (lambda !== null) return lambda;
    if (/^\s*(?:static\s+)?func\s+\w/.test(lines[from])) {
      const parameter = parameterType(lines, from, name);
      return parameter ? !parameter.type || HOLDS_CONTEXT.has(parameter.type) : null;
    }
    const local = /^\s/.test(lines[from]) && declaration(lines[from], name);
    if (local) return kindOfDeclaration(local[1], local[2]) !== "other";
  }
  return null;
}

function isContext(lines, at, name, members) {
  // quirk: host_ctx is only ever the game's own, however the file came by it.
  if (name === "host_ctx") return true;
  const local = localValue(lines, at, name);
  if (local !== null) return local;
  if (!members.has(name)) members.set(name, memberIsContext(lines, name));
  return members.get(name);
}

function memberIsContext(lines, name) {
  const member = lines.find(
    (line) => /^(?:@\w+\s+|static\s+)?var\s/.test(line) && declaration(line, name),
  );
  if (!member) return true;
  const [, type, value] = declaration(member, name);
  const declared = kindOfDeclaration(type, value);
  if (declared) return declared === "context";
  const assigned = new RegExp(`^\\s+(?:self\\.)?${name}\\s*=\\s*(.+)$`);
  const kinds = lines.map((line) => kindOfValue(assigned.exec(line)?.[1] ?? "")).filter(Boolean);
  return !kinds.length || kinds.includes("context");
}

export function contextReads(masked, raw) {
  const lines = masked.split("\n");
  const source = raw.split("\n");
  const receiver = `(?<![A-Za-z0-9_])(${NAME})`;
  const member = new RegExp(`${receiver}\\.([A-Za-z_]\\w*)`, "g");
  const asked = new RegExp(`${receiver}\\.(?:get|set)\\(\\s*&?"`, "g");
  const within = new RegExp(
    `(["'])_*\\1\\s+(?:not\\s+)?in\\s+(?:[A-Za-z_]\\w*\\.)*${receiver}(?![\\w.\\[(])`,
    "g",
  );
  // quirk: a helper that takes the name first reads it from the context it holds itself.
  const helper = /(?<![A-Za-z0-9_])_?ctx_(?:field|get)\(\s*&?"/g;
  const reads = [];
  const members = new Map();
  lines.forEach((line, at) => {
    if (!line.includes("ctx")) return;
    // quirk: a context reached through another object is the game's; a bare one may be anything.
    const note = (start, name, read) => {
      const before = line.slice(0, start);
      const reached = before.endsWith(".") && !/\bself\.$/.test(before);
      if (!read || reads.some((seen) => seen.line === at + 1 && seen.name === read)) return;
      if (reached || isContext(lines, at, name, members)) reads.push({ line: at + 1, name: read });
    };
    for (const match of line.matchAll(helper)) {
      const read = /^\w+/.exec(source[at].slice(match.index + match[0].length))?.[0];
      if (read && !reads.some((seen) => seen.line === at + 1 && seen.name === read))
        reads.push({ line: at + 1, name: read });
    }
    for (const match of line.matchAll(member))
      if (!BUILT_IN.has(match[2])) note(match.index, match[1], match[2]);
    for (const match of line.matchAll(asked)) {
      const quoted = /^\w+/.exec(source[at].slice(match.index + match[0].length));
      note(match.index, match[1], quoted?.[0]);
    }
    for (const match of line.matchAll(within)) {
      const quoted = /^["'](\w+)["']/.exec(source[at].slice(match.index));
      const start = match.index + match[0].length - match[2].length;
      note(start, match[2], quoted?.[1]);
    }
  });
  return reads;
}
