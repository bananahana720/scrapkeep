// quirk: a test whose own words do not lead to the function it guards says so: "# guards: src/boss/mind.gd mount_offset".

const WORD_RE = /[A-Za-z_]\w{3,}/g;
const FUNC_RE = /^(?:static\s+)?func\s+(\w+)/;
const HUNK_RE = /^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@/;
const GUARDS_RE = /^# guards: (\S+)((?: \w+)+)$/gm;
const NAME_WEIGHT = 3;
const FILE_WEIGHT = 2;
const BODY_WEIGHT = 1 / 3;
const GUARDS_WEIGHT = 1000;

export const wordsOf = (text) => new Set(text.replace(/#.*$/gm, "").match(WORD_RE) ?? []);

export function guardsOf(text) {
  if (!text.includes("# guards: ")) return [];
  return [...text.matchAll(GUARDS_RE)].flatMap(([, rel, names]) =>
    names
      .trim()
      .split(" ")
      .map((name) => ({ rel, name })),
  );
}

export function functionsOf(text) {
  const found = [{ name: "", from: 0, lines: [] }];
  text.split("\n").forEach((line, at) => {
    const name = FUNC_RE.exec(line)?.[1];
    if (name) found.push({ name, from: at, lines: [] });
    found.at(-1).lines.push(line);
  });
  return found;
}

// quirk: with -U0 a side of a hunk that has no lines names the line before the cut, so it still points at the function.
export function hunksOf(diff) {
  const old = [];
  const now = [];
  for (const line of diff.split("\n")) {
    const hunk = HUNK_RE.exec(line);
    if (!hunk) continue;
    const [, oldAt, oldCount = "1", nowAt, nowCount = "1"] = hunk;
    old.push([oldAt - 1, oldAt - 1 + Math.max(1, Number(oldCount))]);
    now.push([nowAt - 1, nowAt - 1 + Math.max(1, Number(nowCount))]);
  }
  return { old, now };
}

function touched(text, spans) {
  const lines = text.split("\n");
  const parts = [];
  for (const { name, from, lines: body } of functionsOf(text)) {
    const inside = spans.filter(([a, b]) => a < from + body.length && b > from);
    if (inside.length === 0) continue;
    // quirk: outside a function only the changed lines speak for the change, not the whole head of the script.
    const said = name ? body : inside.flatMap(([a, b]) => lines.slice(a, Math.min(b, body.length)));
    parts.push({ name, text: said.join("\n") });
  }
  return parts;
}

export function changedParts(changes) {
  const parts = new Map();
  for (const { rel, diff, old = "", now = "" } of changes) {
    const { old: cut, now: added } = hunksOf(diff);
    for (const part of [...touched(old, cut), ...touched(now, added)]) {
      const key = `${rel}:${part.name}`;
      const row = parts.get(key) ?? { rel, name: part.name, words: new Set() };
      for (const word of wordsOf(part.text)) row.words.add(word);
      parts.set(key, row);
    }
  }
  return [...parts.values()];
}

export function readTests(tests) {
  const users = new Map();
  const rows = [...tests].map(([test, text], at) => {
    for (const word of wordsOf(text)) {
      if (!users.has(word)) users.set(word, []);
      users.get(word).push(at);
    }
    return { test, text, guards: guardsOf(text) };
  });
  return { rows, users };
}

export function rankTests({ rows, users }, parts) {
  const scores = new Float64Array(rows.length);
  const rare = (count) => Math.log(rows.length / count);
  const weights = new Map();
  for (const { words } of parts) for (const word of words) weights.set(word, BODY_WEIGHT);
  for (const { name } of parts) weights.set(name, NAME_WEIGHT);
  for (const [word, weight] of weights) {
    const at = users.get(word);
    if (at) for (const i of at) scores[i] += weight * rare(at.length);
  }
  for (const rel of new Set(parts.map((part) => part.rel))) {
    const at = rows.flatMap((row, i) => (row.text.includes(`res://${rel}`) ? [i] : []));
    for (const i of at) scores[i] += FILE_WEIGHT * rare(at.length);
  }
  rows.forEach(({ guards }, i) => {
    if (guards.some((one) => parts.some(({ rel, name }) => rel === one.rel && name === one.name)))
      scores[i] += GUARDS_WEIGHT;
  });
  return rows
    .map(({ test }, i) => ({ test, score: scores[i] }))
    .filter((row) => row.score > 0)
    .sort((a, b) => b.score - a.score || a.test.localeCompare(b.test));
}

export function deadGuards(tests, sourceOf) {
  const dead = [];
  for (const [test, text] of tests)
    for (const { rel, name } of guardsOf(text)) {
      const source = sourceOf(rel);
      if (source === undefined || !functionsOf(source).some((one) => one.name === name))
        dead.push({ test, rel, name });
    }
  return dead;
}

export function unfoundTests(known, changes, { added, edited, places }) {
  const own = new Set([...added, ...edited]);
  if (own.size === 0 || changes.length === 0) return [];
  const found = new Set(known.rows.filter((row) => row.guards.length > 0).map((row) => row.test));
  for (const change of changes)
    for (const { test } of rankTests(known, changedParts([change])).slice(0, places))
      found.add(test);
  const lost = (tests) => tests.filter((test) => !found.has(test));
  if (added.length > 0) return lost(added);
  return edited.some((test) => found.has(test)) ? [] : lost(edited);
}
