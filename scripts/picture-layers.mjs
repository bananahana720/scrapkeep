export const KEEPER = "src/core/picture_layers.gd";

// quirk: an instance made in the same breath is in no lamp's list yet, so its mask can be set as it is. By file, and by
// quirk: what the call names first.
export const JUST_MADE = {
  "src/combat/near_lens.gd": ["drawn"],
};

const GAP = String.raw`(?:\s|\\\n)*`;
const SETS = String.raw`${GAP}(?:<<|>>|\*\*|[-+*/%&|^])?=(?!=)`;
const named = (name) => String.raw`[&^]?["']${name}["']`;
const PROPERTY = named(String.raw`layers(?::\w+)?`);
// quirk: what a change of one view looks like, read from the script with its strings blanked.
const OF_A_VIEW = new RegExp(String.raw`\.${GAP}layers${SETS}`, "g");
const OF_ITSELF = new RegExp(String.raw`(?:^|[;:])[^\S\n]*layers${SETS}`, "gm");
const SETTER = /(?<!\bfunc\s+)\bset_layer_mask(?:_value)?\b/g;
const SERVER = new RegExp(
  String.raw`\binstance_set_layer_mask\b(?:${GAP}\(${GAP}([\w.]+)${GAP},)?`,
  "g",
);
// quirk: these read what a string says.
const SETTER_BY_NAME = new RegExp(named(String.raw`(?:instance_)?set_layer_mask(?:_value)?`), "g");
const BY_NAME = [
  String.raw`\b(?:set_group|set_group_flags|call_group|call_group_flags|call_deferred_group)\([^()]*,${GAP}${PROPERTY}`,
  String.raw`\bset(?:_deferred|_indexed|\.(?:bind|call|call_deferred))?\(${GAP}${PROPERTY}`,
  String.raw`\btween_property\((?:[^()"']|\((?:[^()]|\([^()]*\))*\))*,${GAP}${PROPERTY}`,
  String.raw`\b(?:call|call_deferred|callv|propagate_call)\(${GAP}${named("set(?:_deferred|_indexed)?")}${GAP},${GAP}\[?${GAP}${PROPERTY}`,
].map((pattern) => new RegExp(pattern, "g"));
const BY_INDEX = new RegExp(String.raw`\[${GAP}${PROPERTY}${GAP}\]${SETS}`, "g");

const FUNC = /^\s*(?:static\s+)?func\s+\w/;
const LOCAL = /\b(?:var|for)\s+layers\b/;
const MEMBER = /^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+layers\b/m;

function parameters(lines, from, at) {
  let header = lines[from].slice(lines[from].indexOf("func"));
  for (let next = from + 1; next <= at && !header.includes(")"); next++) header += lines[next];
  return header.split(")")[0];
}

// quirk: a bare `layers` is the view's own only where neither the function nor the script has a variable of that name.
function isVariable(lines, at) {
  for (let from = at; from >= 0; from--) {
    if (LOCAL.test(lines[from])) return true;
    if (!/\bfunc\b/.test(lines[from])) continue;
    if (/[(,]\s*layers\b/.test(parameters(lines, from, at))) return true;
    if (FUNC.test(lines[from])) break;
  }
  return MEMBER.test(lines.join("\n"));
}

const FINDS_A_NODE =
  /\b(?:find_child|find_children|get_child|get_children|get_node|get_node_or_null|get_parent|get_nodes_in_group|get_first_node_in_group|instantiate)\([^()]*\)(?:\[\w+\])?\s*:?\s*$/;

// quirk: "object" or "dictionary" where the script says it, null where it does not.
function kindOf(type, value = "") {
  if (type) return /^Dictionary\b/.test(type) ? "dictionary" : type === "Variant" ? null : "object";
  const cast = /\bas\s+(\w+)[^\w]*$/.exec(value)?.[1];
  if (cast) return kindOf(cast);
  if (value.startsWith("{")) return "dictionary";
  return /^(?:[$%]|[\w.]+\.new\()/.test(value) || FINDS_A_NODE.test(value) ? "object" : null;
}

function kindOfName(lines, at, name) {
  const typed = String.raw`\b${name}\b\s*(?::\s*([\w.]+)[^=]*)?`;
  const local = new RegExp(
    String.raw`\b(?:var\s+${typed}(?::?=\s*(.*))?$|for\s+${typed}\bin\s+(.*))`,
  );
  const parameter = new RegExp(String.raw`[(,]\s*${name}\b\s*(?::\s*([\w.]+))?`);
  const told = (line) => {
    const found = line.includes(name) && local.exec(line);
    return found ? { kind: kindOf(found[1] ?? found[3], found[2] ?? found[4]) } : null;
  };
  for (let from = at; from >= 0; from--) {
    const here = told(lines[from]);
    if (here) return here.kind;
    if (!/\bfunc\b/.test(lines[from])) continue;
    const given = parameter.exec(parameters(lines, from, at));
    if (given) return kindOf(given[1]);
    if (FUNC.test(lines[from])) break;
  }
  const member = lines.find((line) => /^(?:@|static\b|var\b)/.test(line) && told(line));
  return member ? told(member).kind : null;
}

// quirk: what stands right before `end`: a name, a node path, a cast or a call.
function kindBefore(text, lines, at, end) {
  const before = text.slice(0, end).trimEnd();
  if (before.endsWith(")")) {
    let depth = 0;
    for (let open = before.length - 1; open >= 0; open--) {
      if (before[open] === ")") depth += 1;
      else if (before[open] === "(" && --depth === 0) {
        const call = /\w+$/.exec(before.slice(0, open))?.[0];
        return kindOf(null, call ? `${call}()` : before.slice(open + 1, -1).trim());
      }
    }
    return null;
  }
  if (/[$%]["'\w/]+$/.test(before)) return "object";
  const name = /(?<![\w.)\]])(?:self\s*\.\s*)?(\w+)$/.exec(before)?.[1];
  if (!name) return null;
  return name === "self" ? "object" : kindOfName(lines, at, name);
}

const inBraces = (text, end) => {
  let depth = 0;
  for (let at = end - 1; at >= 0; at--) {
    if (")]}".includes(text[at])) depth += 1;
    else if ("([{".includes(text[at]) && depth-- === 0) return text[at] === "{";
  }
  return false;
};

const WHY = "Godot then forgets to take the mesh off a lamp beside it and writes into freed memory";
const PRELOAD = `const PictureLayers := preload("res://${KEEPER}")`;
const VIEW = ["changes a view's layers by itself", "PictureLayers.put(view, layers)"];
const INSTANCE = ["sets an instance's layer mask by itself", "PictureLayers.draw(view, layers)"];

function changes(rel, text, mask) {
  const masked = mask(text);
  const lines = masked.split("\n");
  // quirk: the mask cuts comments off, so the strings are read from lines cut at the same place.
  const code = text
    .split("\n")
    .map((line, at) => line.slice(0, lines[at].length))
    .join("\n");
  const found = new Map();
  const note = (index, says) => {
    const at = masked.slice(0, index).split("\n").length - 1;
    if (!found.has(at)) found.set(at, says);
  };
  for (const match of masked.matchAll(SERVER))
    if (!JUST_MADE[rel]?.includes(match[1])) note(match.index, INSTANCE);
  for (const pattern of [OF_A_VIEW, SETTER])
    for (const match of masked.matchAll(pattern)) note(match.index, VIEW);
  for (const match of masked.matchAll(OF_ITSELF)) {
    const at = match.index + match[0].indexOf("layers");
    const line = masked.slice(0, at).split("\n").length - 1;
    if (!isVariable(lines, line) && !inBraces(masked, at)) note(at, VIEW);
  }
  // quirk: what a longer string says about them is blank in the masked script.
  const spoken = (match) => {
    const head = /^[^"']*["']?/.exec(match[0])[0];
    return masked.startsWith(head, match.index);
  };
  const lineOf = (index) => masked.slice(0, index).split("\n").length - 1;
  for (const match of code.matchAll(SETTER_BY_NAME))
    if (spoken(match)) note(match.index, match[0].includes("instance") ? INSTANCE : VIEW);
  for (const pattern of BY_NAME)
    for (const match of code.matchAll(pattern)) {
      const before = masked.slice(0, match.index).trimEnd();
      const owner = before.endsWith(".")
        ? kindBefore(masked, lines, lineOf(match.index), before.length - 1)
        : null;
      if (spoken(match) && owner !== "dictionary") note(match.index, VIEW);
    }
  for (const match of code.matchAll(BY_INDEX))
    if (spoken(match) && kindBefore(masked, lines, lineOf(match.index), match.index) === "object")
      note(match.index, VIEW);
  return [...found].sort(([a], [b]) => a - b);
}

export function lintPictureLayers(rels, read, mask) {
  return rels
    .filter((rel) => /^(?:src|tools|tests)\/.*\.gd$/.test(rel) && rel !== KEEPER)
    .flatMap((rel) => {
      const text = read(rel);
      if (!/\blayers\b|set_layer_mask/.test(text)) return [];
      return changes(rel, text, mask).map(([at, [what, instead]]) => ({
        rule: "L82",
        rel,
        line: at + 1,
        message: `${what}: ${WHY}. Write ${instead}, with ${PRELOAD}`,
        unconditional: true,
      }));
    });
}
