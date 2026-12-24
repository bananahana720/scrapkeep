export const METHODS_FILE = "scripts/sketch-lint-methods.mjs";

// quirk: has_method on a name nobody defines is false for ever, so what stands behind it never runs and nothing goes red.
export const ENGINE_METHODS = new Set(["get_faces", "set_camera", "set_physics_process"]);

export const ASKED_ON_PURPOSE = {
  extend_cloak: "an item held back by its needs field",
  set_vault_charges: "an item held back by its needs field",
  set_vault_cooldown_scale: "an item held back by its needs field",
  _batch_process: "an optional hook of a batched test",
  _batch_physics_process: "an optional hook of a batched test",
  chaser_hp: "a test asserts that it is gone",
  lobber_hp: "a test asserts that it is gone",
  hotwire_fit: "a test asserts that it is gone",
  hotwire_screen: "a test asserts that it is gone",
  reroll_offer: "a test asserts that it is gone",
};

// quirk: dead branches that wait for their owner as file, name, how often the file asks. A row only ever goes down.
export const WAITING = [
  ["src/combat/combat.gd", "set_shred", 1, "Player lead"],
  ["src/combat/consumables_runtime.gd", "cancel_attack", 4, "Player lead"],
  ["src/combat/ultimate.gd", "in_bay", 3, "Player lead"],
  ["src/combat/special_cues.gd", "rammed_at_ground", 1, "Player lead"],
  ["src/combat/warden.gd", "rest_floor", 1, "World 1"],
];

const DEFINITION = /[ \t]*(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?func\s+(\w+)/y;
const SPANNING = /^[ \t]*(?:@\w+(?:\([^)\n]*\))?[ \t]+)*@\w+\([^)\n]*$/m;
const EVERY_DEFINITION = new RegExp("^" + DEFINITION.source, "gm");
const ASKED = /\bhas_method\(/g;
const LITERAL = /^\s*&?"(\w+)"/;

export function definedMethods(files) {
  const names = new Set();
  for (const { text } of files) {
    // quirk: brackets of an annotation can span lines and hold any text, so only the whole pattern reads such a file.
    if (SPANNING.test(text)) {
      for (const match of text.matchAll(EVERY_DEFINITION)) names.add(match[1]);
      continue;
    }
    for (let at = text.indexOf("func"); at !== -1; at = text.indexOf("func", at + 4)) {
      DEFINITION.lastIndex = text.lastIndexOf("\n", at) + 1;
      const name = DEFINITION.exec(text)?.[1];
      if (name) names.add(name);
    }
  }
  return names;
}

// quirk: `mask` blanks strings and drops comments of one line, so a call that is only written about is not one.
export function askedMethods(text, mask) {
  if (!text.includes("has_method")) return [];
  return text.split("\n").flatMap((raw, index) => {
    if (!raw.includes("has_method")) return [];
    return [...mask(raw).matchAll(ASKED)].flatMap((match) => {
      const literal = LITERAL.exec(raw.slice(match.index + match[0].length));
      return literal ? [{ name: literal[1], line: index + 1 }] : [];
    });
  });
}

export function methodFindings(
  files,
  defined,
  mask,
  { engine = ENGINE_METHODS, onPurpose = ASKED_ON_PURPOSE, waiting = WAITING } = {},
) {
  const askedNames = new Set();
  const unknown = new Map();
  for (const file of files) {
    for (const { name, line } of askedMethods(file.text, mask)) {
      askedNames.add(name);
      if (defined.has(name) || engine.has(name) || Object.hasOwn(onPurpose, name)) continue;
      const key = `${file.rel} ${name}`;
      if (!unknown.has(key)) unknown.set(key, []);
      unknown.get(key).push({ file: file.path, name, line });
    }
  }
  const findings = [];
  const listed = new Set();
  for (const [rel, name, sites, owner] of waiting) {
    const key = `${rel} ${name}`;
    listed.add(key);
    const now = unknown.get(key)?.length ?? 0;
    if (now < sites)
      findings.push({
        file: METHODS_FILE,
        line: 1,
        message: `WAITING lists has_method("${name}") ${sites} times in ${rel} (${owner}) and ${now} are left: ${now === 0 ? "take the row out" : `lower it to ${now}`}`,
      });
  }
  for (const [key, sites] of unknown) {
    const allowed = waiting.find((row) => `${row[0]} ${row[1]}` === key)?.[2] ?? 0;
    if (sites.length <= allowed) continue;
    for (const { file, name, line } of sites)
      findings.push({
        file,
        line,
        message: `no func "${name}" anywhere in the sketch, so has_method is false for ever and this branch never runs. Call what the object has, or take the branch out (an engine method goes into ENGINE_METHODS in ${METHODS_FILE})${listed.has(key) ? ` (${sites.length} here, ${allowed} listed)` : ""}`,
      });
  }
  for (const name of Object.keys(onPurpose)) {
    if (askedNames.has(name) && !defined.has(name)) continue;
    findings.push({
      file: METHODS_FILE,
      line: 1,
      message: `ASKED_ON_PURPOSE lists "${name}", which ${defined.has(name) ? "is defined now" : "nothing asks for any more"}: take the row out`,
    });
  }
  return findings;
}
