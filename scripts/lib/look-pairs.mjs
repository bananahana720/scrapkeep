import { BLOCK, blocks, HIGH, WIDE } from "./film-pops.mjs";

export const LEVELS = 3;
export const APART_M = 2;

const distance = (a, b) => Math.hypot(...a.map((v, i) => v - b[i]));

const FAILED = {
  moved: "the ball stood still",
  broke: "nothing broke",
  struck: "the blow did not land",
  lifted: "the machine did not come up",
};

export function sameMoment(old, now) {
  if (!old) return "the old version has no such moment";
  if (!now) return "the new version has no such moment";
  if (old.pictures.length !== now.pictures.length)
    return `${old.pictures.length} pictures against ${now.pictures.length}`;
  if (old.pictures.length === 0) return "no pictures on either side";
  const off = distance(old.pictures[0].ball, now.pictures[0].ball);
  if (off > APART_M) return `the ball starts ${off.toFixed(1)} m apart`;
  for (const fact of Object.keys({ ...old.facts, ...now.facts }))
    if (old.facts[fact] !== now.facts[fact])
      return `${fact}: ${old.facts[fact]} against ${now.facts[fact]}`;
  const dud = Object.keys(FAILED).find((fact) => now.facts[fact] === false);
  return dud ? `${FAILED[dud]} on both sides` : "";
}

export function changed(old, now) {
  return Math.max(...old.map((grey, i) => Math.max(...blocks(grey, now[i]))));
}

export function paired(old, now) {
  const byId = (film) =>
    new Map(film.flatMap((part) => part.moments.map((m) => [`${part.id} ${m.id}`, m])));
  const [a, b] = [byId(old), byId(now)];
  return [...new Set([...a.keys(), ...b.keys()])].map((name) => ({
    name,
    old: a.get(name),
    now: b.get(name),
    apart: sameMoment(a.get(name), b.get(name)),
  }));
}

export function answers(text) {
  const out = new Map();
  for (const line of text.split("\n")) {
    const row = /^\s*(\d{3})\s*\|\s*(same|left|right|both|differs)\s*\|\s*(.*)$/i.exec(line);
    if (row) out.set(row[1], { worse: row[2].toLowerCase(), what: row[3].trim() });
  }
  return out;
}

export function verdicts(key, given) {
  return key.map((row) => {
    const said = given.get(row.pair);
    if (!said) return { ...row, verdict: "missing", what: "the judge did not answer" };
    const side = { left: row.left, right: row.left === "old" ? "now" : "old" }[said.worse];
    return {
      ...row,
      verdict: side === "now" ? "worse" : side === "old" ? "better" : said.worse,
      what: said.what,
    };
  });
}

export { BLOCK, HIGH, WIDE };
