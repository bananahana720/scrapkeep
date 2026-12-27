const OUTLINE = "src/presentation/ink_outline.gd";
const WORD = "src/presentation/world_fx/world_fx_word.gd";

let last = { text: null };

// quirk: the three rules and their line numbers read the same file one after another.
function code(text) {
  if (last.text !== text) last = { text, code: text.replace(/(^|\s)#[^\n"]*$/gm, "$1") };
  return last.code;
}

const lineAt = (text, at) => text.slice(0, at).split("\n").length;

function aliases(text, target) {
  if (!text.includes(target)) return [];
  const load = `(?:preload|load)\\("res://${target.replaceAll(".", "\\.")}"\\)`;
  return [...text.matchAll(new RegExp(`\\b(\\w+)\\s*:?=\\s*${load}`, "g"))].map((m) => m[1]);
}

function calls(text, target, method) {
  const names = aliases(text, target);
  if (!names.length) return [];
  const call = new RegExp(`\\b(?:${names.join("|")})\\.(?:${method})\\(`, "g");
  return [...text.matchAll(call)].map((m) => m.index);
}

export function outlineUses(text) {
  if (!text.includes(OUTLINE)) return [];
  return calls(code(text), OUTLINE, "apply|ink|hull|rider_material");
}

export function wordStamps(text, rel = "") {
  if (!text.includes(WORD) && !text.includes('"word"')) return [];
  const src = code(text);
  const rows = rel.startsWith("src/ui/")
    ? []
    : [...src.matchAll(/"word"\s*:\s*"[A-Z][A-Z !?'.-]+"/g)].map((m) => m.index);
  return [...calls(src, WORD, "stamp"), ...rows];
}

export function flatMaterials(text) {
  if (!text.includes("StandardMaterial3D.new()")) return [];
  const src = code(text);
  return [...src.matchAll(/(?:\b(\w+)\s*(?::\s*\w+\s*)?:?=\s*)?\bStandardMaterial3D\.new\(\)/g)]
    .filter((match) => {
      if (!match[1]) return true;
      const rest = src.slice(match.index).split(/^(?:static )?func /m)[0];
      return !new RegExp(`\\b${match[1]}\\.\\w*texture\\w*\\s*=`).test(rest);
    })
    .map((match) => match.index);
}

const RULES = [
  [
    "L45",
    outlineUses,
    "draws the ink outline on a new part, so it looks pasted on beside everything else. Leave the outline off",
  ],
  [
    "L46",
    flatMaterials,
    "makes a material of one flat colour, so the part looks pasted on. Give it a scanned surface (ORM and normal textures) or reuse a material that has one",
  ],
  [
    "L47",
    wordStamps,
    "puts a comic word into the world. Say it with a shape, a movement, a mark or a sound",
  ],
];

export function lintOldLook(rels, read) {
  return rels
    .filter((rel) => rel.endsWith(".gd") && /^(?:src|assets)\//.test(rel))
    .flatMap((rel) => {
      const text = read(rel);
      return RULES.flatMap(([rule, find, message]) =>
        find(text, rel).map((at) => ({ rule, rel, line: lineAt(code(text), at), message })),
      );
    });
}
