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
  ["src/combat/consumables_runtime.gd", "cancel_attack", 4, "Player lead"],
];

export const SIGNALS_ASKED_ON_PURPOSE = {
  hotwire_offered: "a test asserts that it is gone",
};

const SIGNAL =
  /^[ \t]*(?:@\w+(?:\([^)]*\))?\s+)*signal\s+(\w+)|\badd_user_signal\(\s*&?"(\w+)"/gm;
const ASKED_SIGNAL = /\bhas_(?:user_)?signal\(/g;
const DEFINITION = /^[ \t]*(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?func\s+(\w+)/gm;
const ASKED = /\bhas_method\(/g;
const LITERAL = /^\s*&?"(\w+)"/;

export function definedMethods(files) {
  return new Set(
    files.flatMap((file) => [...file.text.matchAll(DEFINITION)].map((match) => match[1])),
  );
}

// quirk: `mask` blanks strings and drops comments of one line, so a call that is only written about is not one.
export function askedMethods(text, mask, asked = ASKED) {
  return text.split("\n").flatMap((raw, index) => {
    if (!raw.includes("has_")) return [];
    return [...mask(raw).matchAll(asked)].flatMap((match) => {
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

export function definedSignals(files) {
  return new Set(
    files.flatMap((file) => [...file.text.matchAll(SIGNAL)].map((match) => match[1] ?? match[2])),
  );
}

export function signalFindings(files, defined, mask, onPurpose = SIGNALS_ASKED_ON_PURPOSE) {
  const asked = files.flatMap((file) =>
    askedMethods(file.text, mask, ASKED_SIGNAL).map((site) => ({ ...site, file: file.path })),
  );
  const names = new Set(asked.map((site) => site.name));
  return [
    ...asked
      .filter(({ name }) => !defined.has(name) && !Object.hasOwn(onPurpose, name))
      .map(({ file, name, line }) => ({
        file,
        line,
        message: `no signal "${name}" anywhere in the sketch, so has_signal is false for ever and this branch never runs. Use a signal the object has, or take the branch out`,
      })),
    ...Object.keys(onPurpose)
      .filter((name) => defined.has(name) || !names.has(name))
      .map((name) => ({
        file: METHODS_FILE,
        line: 1,
        message: `SIGNALS_ASKED_ON_PURPOSE lists "${name}", which ${defined.has(name) ? "is declared now" : "nothing asks for any more"}: take the row out`,
      })),
  ];
}
